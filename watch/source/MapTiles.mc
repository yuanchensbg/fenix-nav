import Toybox.Communications;
import Toybox.Graphics;
import Toybox.Lang;
import Toybox.Math;
import Toybox.System;
import Toybox.WatchUi;

// Web-Mercator map tiles (256 px) around the current position and ahead on the route.
// Faster loading:
//   * the phone sends tiles JPG-compressed to the watch (much less Bluetooth traffic)
//   * two tiles are loaded at the same time
//   * tiles along the route ahead are loaded in advance
//   * while a tile is missing (e.g. after zooming), the matching part of the
//     next coarser or finer zoom level is shown enlarged / reduced
class MapTiles {
    const TS = 256.0;
    const MAX = 18;             // cached tiles
    const SLOTS = 2;            // parallel requests

    var type = 0;               // 0 map light, 1 map dark, 2 satellite
    var lastErr = 0;            // last tile error (HTTP / Connect IQ code), 0 = fine
    hidden var cache = {};      // "a0/z/x/y" -> bitmap
    hidden var order = [];      // keys, oldest first
    hidden var slot = [null, null];   // key being loaded per slot
    hidden var failed = {};     // key -> time of the last failure
    hidden var amap = false;    // AMap static maps (China) instead of TomTom tiles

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

    hidden function busy(key) as Boolean {
        for (var i = 0; i < SLOTS; i++) { if (key.equals(slot[i])) { return true; } }
        return false;
    }

    // Requests missing tiles: first around the position, then around the points ahead
    // (ahead = [[lat, lon], ...] on the route, may be empty).
    function load(lat, lon, z, ahead as Array) {
        src(lat, lon);
        if ((amap ? Amap.key() : Tom.key()).length() == 0) { return; }
        if (!(Communications has :makeImageRequest)) { return; }
        var want = around(lat, lon, z);
        for (var a = 0; a < ahead.size(); a++) {
            var t = around(ahead[a][0], ahead[a][1], z);
            for (var j = 0; j < 4; j++) { want.add(t[j]); }
        }
        var now = System.getTimer();
        for (var s = 0; s < SLOTS; s++) {
            if (slot[s] != null) { continue; }
            for (var i = 0; i < want.size(); i++) {
                var key = k(z, want[i][0], want[i][1]);
                if (cache[key] != null || busy(key)) { continue; }
                // a tile that just failed waits 20 s, so the other tiles still get their turn
                var f = failed[key];
                if (f != null && now - f < 20000) { continue; }
                request(s, key, z, want[i][0], want[i][1]);
                break;
            }
        }
    }

    hidden function request(s, key, z, x, y) {
        slot[s] = key;
        var url = amap ? Amap.tileUrl(z, x, y) : Tom.tileUrl(type, z, x, y);
        var opt = {:maxWidth => TS.toNumber(), :maxHeight => TS.toNumber()};
        if (Communications has :PACKING_FORMAT_JPG) { opt[:packingFormat] = Communications.PACKING_FORMAT_JPG; }
        Communications.makeImageRequest(url, null, opt, (s == 0) ? method(:onTile0) : method(:onTile1));
    }

    function onTile0(code as Lang.Number, data as Graphics.BitmapReference or WatchUi.BitmapResource or Null) as Void { got(0, code, data); }
    function onTile1(code as Lang.Number, data as Graphics.BitmapReference or WatchUi.BitmapResource or Null) as Void { got(1, code, data); }

    hidden function got(s, code, data) {
        var key = slot[s];
        slot[s] = null;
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
        if (cache[key] == null) { order.add(key); }
        cache[key] = data;
        while (order.size() > MAX) {
            cache.remove(order[0]);
            order = order.slice(1, null);
        }
        WatchUi.requestUpdate();
    }

    function loading() as Boolean { return slot[0] != null || slot[1] != null; }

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

    // Draws one cached bitmap covering `size` z-pixels with its top-left at (ox, oy) relative to the position.
    hidden function put(dc, bmp, ox, oy, size, cx, cy, rot, sc, tilt) as Boolean {
        var b = bmp;
        if (b has :get) { b = b.get(); }
        if (b == null || !(b has :getWidth)) { return false; }
        var m = new Graphics.AffineTransform();
        m.translate(cx, cy);
        if (tilt < 1.0) { m.scale(1.0, tilt); }
        m.rotate(rot);
        m.scale(sc, sc);
        m.translate(ox, oy);
        m.scale(size / b.getWidth(), size / b.getHeight());
        dc.drawBitmap2(0, 0, bmp, {:transform => m});
        return true;
    }

    // Draws the tiles so that the position sits at (cx, cy); rot in radians,
    // sc = screen px per tile px, tilt = vertical squash for the slanted view (1 = flat).
    function draw(dc, lat, lon, z, cx, cy, rot, sc, tilt) {
        if (!(dc has :drawBitmap2)) { return; }
        src(lat, lon);
        var X = tx(lon, z) * TS;
        var Y = ty(lat, z) * TS;
        var t = around(lat, lon, z);
        var missing = [];
        for (var i = 0; i < t.size(); i++) {
            if (cache[k(z, t[i][0], t[i][1])] == null) { missing.add(t[i]); }
        }
        // stand-ins for missing tiles first (the real tiles are drawn over them):
        // the coarser tile enlarged, or the four finer tiles reduced
        var done = {};
        for (var i = 0; i < missing.size(); i++) {
            var x = missing[i][0];
            var y = missing[i][1];
            var pk = k(z - 1, x / 2, y / 2);
            var p = cache[pk];
            if (p != null) {
                if (done[pk] == null) {
                    done[pk] = true;
                    put(dc, p, (x / 2) * 2 * TS - X, (y / 2) * 2 * TS - Y, 2 * TS, cx, cy, rot, sc, tilt);
                }
                continue;
            }
            for (var c = 0; c < 4; c++) {
                var qx = x * 2 + (c % 2);
                var qy = y * 2 + (c / 2);
                var q = cache[k(z + 1, qx, qy)];
                if (q != null) { put(dc, q, qx * TS / 2 - X, qy * TS / 2 - Y, TS / 2, cx, cy, rot, sc, tilt); }
            }
        }
        for (var i = 0; i < t.size(); i++) {
            var bmp = cache[k(z, t[i][0], t[i][1])];
            if (bmp != null) { put(dc, bmp, t[i][0] * TS - X, t[i][1] * TS - Y, TS, cx, cy, rot, sc, tilt); }
        }
    }
}
