import Toybox.Communications;
import Toybox.Graphics;
import Toybox.Lang;
import Toybox.Math;
import Toybox.System;
import Toybox.WatchUi;

// Web-Mercator map tiles (TomTom, 256 px) around the current position.
// Keeps the 2x2 tiles nearest to the position plus a few spares, loads one at a time.
class MapTiles {
    const TS = 256.0;
    const MAX = 12;

    var type = 0;               // 0 map light, 1 map dark, 2 satellite
    hidden var cache = {};      // "type/z/x/y" -> bitmap
    hidden var order = [];      // keys, oldest first
    hidden var pendKey = null;

    function initialize() {}

    // Fractional tile coordinates of a position at zoom z.
    function tx(lon, z) as Float { return ((lon + 180.0) / 360.0 * Math.pow(2, z)).toFloat(); }
    function ty(lat, z) as Float {
        var r = Math.toRadians(lat);
        return ((1.0 - Math.ln(Math.tan(r) + 1.0 / Math.cos(r)) / Math.PI) / 2.0 * Math.pow(2, z)).toFloat();
    }

    hidden function k(z, x, y) as String {
        return (amap ? "a" : "t") + type.toString() + "/" + z.toString() + "/" + x.toString() + "/" + y.toString();
    }

    // AMap static maps in China (no satellite there -> TomTom satellite), TomTom tiles elsewhere.
    hidden var amap = false;
    hidden function src(lat, lon) { amap = (type != 2) && Prov.amap(lat, lon); }

    function clear() {
        cache = {};
        order = [];
        failed = {};
        lastErr = 0;
    }

    // The 3x3 tiles around the position (own tile first, then the nearer neighbours),
    // so the screen is covered whatever the rotation.
    function around(lat, lon, z) as Array {
        var X = tx(lon, z);
        var Y = ty(lat, z);
        var ix = X.toNumber();
        var iy = Y.toNumber();
        var dx = (X - ix < 0.5) ? -1 : 1;
        var dy = (Y - iy < 0.5) ? -1 : 1;
        return [[ix, iy], [ix + dx, iy], [ix, iy + dy], [ix + dx, iy + dy],
                [ix - dx, iy], [ix, iy - dy], [ix - dx, iy - dy], [ix + dx, iy - dy], [ix - dx, iy + dy]];
    }

    // Requests the next missing tile, if any.
    function load(lat, lon, z) {
        if (pendKey != null) { return; }
        src(lat, lon);
        if ((amap ? Amap.key() : Tom.key()).length() == 0) { return; }
        if (!(Communications has :makeImageRequest)) { return; }
        var t = around(lat, lon, z);
        for (var i = 0; i < t.size(); i++) {
            var key = k(z, t[i][0], t[i][1]);
            if (cache[key] == null) {
                // a tile that just failed waits 20 s, so the other tiles still get their turn
                var f = failed[key];
                if (f != null && System.getTimer() - f < 20000) { continue; }
                pendKey = key;
                var url = amap ? Amap.tileUrl(z, t[i][0], t[i][1]) : Tom.tileUrl(type, z, t[i][0], t[i][1]);
                Communications.makeImageRequest(url, null,
                    {:maxWidth => TS.toNumber(), :maxHeight => TS.toNumber()}, method(:onTile));
                return;
            }
        }
    }

    function onTile(code as Lang.Number, data as Graphics.BitmapReference or WatchUi.BitmapResource or Null) as Void {
        var key = pendKey;
        pendKey = null;
        if (key == null) { return; }
        if (code != 200 || data == null) {
            if (failed.size() > 30) { failed = {}; }
            failed[key] = System.getTimer();
            lastErr = (code == 200) ? -1 : code;
            WatchUi.requestUpdate();
            return;
        }
        failed.remove(key);
        lastErr = 0;
        cache[key] = data;
        order.add(key);
        while (order.size() > MAX) {
            cache.remove(order[0]);
            order = order.slice(1, null);
        }
        WatchUi.requestUpdate();
    }

    function loading() as Boolean { return pendKey != null; }

    hidden var failed = {};     // key -> time of the last failure
    var lastErr = 0;            // last tile error (HTTP / Connect IQ code), 0 = fine

    // Short reason for the map footer, "" = no problem.
    function errText() as String {
        if (lastErr == 0) { return ""; }
        if (lastErr == 401 || lastErr == 403) {
            return (type == 2) ? "Satellit: Schlüssel ohne Freigabe" : "Karte: Schlüssel ungültig";
        }
        if (lastErr == 429) { return "Karte: Tageslimit erreicht"; }
        if (lastErr == -104 || lastErr == -2 || lastErr == -300) { return "Karte: keine Verbindung"; }
        return "Kartenfehler " + lastErr.toString();
    }

    // Draws the tiles so that the position sits at (cx, cy); rot in radians,
    // sc = screen px per tile px, tilt = vertical squash for the slanted view (1 = flat).
    function draw(dc, lat, lon, z, cx, cy, rot, sc, tilt) {
        if (!(dc has :drawBitmap2)) { return; }
        src(lat, lon);
        var X = tx(lon, z) * TS;
        var Y = ty(lat, z) * TS;
        var t = around(lat, lon, z);
        for (var i = 0; i < t.size(); i++) {
            var bmp = cache[k(z, t[i][0], t[i][1])];
            if (bmp == null) { continue; }
            var b = bmp;
            if (b has :get) { b = b.get(); }
            if (b == null || !(b has :getWidth)) { continue; }
            var bw = b.getWidth();
            var bh = b.getHeight();
            var m = new Graphics.AffineTransform();
            m.translate(cx, cy);
            if (tilt < 1.0) { m.scale(1.0, tilt); }
            m.rotate(rot);
            m.scale(sc, sc);
            m.translate(t[i][0] * TS - X, t[i][1] * TS - Y);
            m.scale(TS / bw, TS / bh);
            dc.drawBitmap2(0, 0, bmp, {:transform => m});
        }
    }
}
