import Toybox.Graphics;
import Toybox.Lang;
import Toybox.Math;
import Toybox.System;
import Toybox.Time;
import Toybox.Time.Gregorian;
import Toybox.WatchUi;

module Txt {
    var cache = {};
    function t(id) {
        var v = cache[id];
        if (v == null) {
            v = WatchUi.loadResource(id);
            cache[id] = v;
        }
        return v;
    }
}

// Two screens, switched with UP/DOWN:
//   mode 0  turn view  - big maneuver icon, distance, street, lanes, ETA line
//   mode 1  map view   - rotating Google map image, green instruction banner, ETA footer
class NavView extends WatchUi.View {

    const C = Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER;
    const L = Graphics.TEXT_JUSTIFY_LEFT | Graphics.TEXT_JUSTIFY_VCENTER;
    const TR = Graphics.COLOR_TRANSPARENT;

    hidden var md;
    hidden var gd;
    hidden var tiles;

    function initialize(model, guide, mapTiles) {
        View.initialize();
        md = model;
        gd = guide;
        tiles = mapTiles;
    }

    function onUpdate(dc) {
        var w = dc.getWidth();
        var h = dc.getHeight();
        dc.setColor(Graphics.COLOR_BLACK, Graphics.COLOR_BLACK);
        dc.clear();
        if (dc has :setAntiAlias) { dc.setAntiAlias(true); }
        if (!md.active) {
            if (md.mode == 1) { drawMap(dc, w, h); } else { drawIdle(dc, w, h); }
        } else if (md.navState == 3) {
            drawArrived(dc, w, h);
        } else if (md.navState == 2 && gd.route == null && !md.demo) {
            drawWait(dc, w, h);
        } else if (md.mode == 1) {
            drawMap(dc, w, h);
        } else {
            drawTurn(dc, w, h);
        }
        if (gd.offer != null) { drawOffer(dc, w, h); }
    }

    // "Schnellere Route - 7 min sparen - START = ja"
    hidden function drawOffer(dc, w, h) {
        var cx = w / 2;
        var y0 = h * 0.30;
        var bh = h * 0.40;
        dc.setColor(0x0D5A3A, TR);
        dc.fillRoundedRectangle(w * 0.08, y0, w * 0.84, bh, w * 0.05);
        dc.setColor(Graphics.COLOR_WHITE, TR);
        dc.drawText(cx, y0 + bh * 0.22, Graphics.FONT_SMALL, Txt.t(Rez.Strings.Faster), C);
        dc.drawText(cx, y0 + bh * 0.50, Graphics.FONT_MEDIUM,
            Lang.format(Txt.t(Rez.Strings.Saves), [minutes(gd.offer[1])]), C);
        dc.setColor(0xBFE3CF, TR);
        dc.drawText(cx, y0 + bh * 0.78, Graphics.FONT_XTINY, Txt.t(Rez.Strings.OfferKeys), C);
    }

    // Route is being calculated (or GPS / connection problem).
    hidden function drawWait(dc, w, h) {
        var cx = w / 2;
        dc.setColor(0x9A9A9A, TR);
        dc.drawText(cx, h * 0.14, Graphics.FONT_XTINY, clock(), C);
        Icons.drawPin(dc, cx, h * 0.33, w * 0.1, Icons.BLUE, Graphics.COLOR_BLACK);
        dc.setColor(Graphics.COLOR_WHITE, TR);
        dc.drawText(cx, h * 0.53, Graphics.FONT_SMALL, fit(dc, md.street, Graphics.FONT_SMALL, w * 0.8), C);
        var s = md.status.length() > 0 ? md.status : Txt.t(Rez.Strings.Routing);
        dc.setColor(0xF9AB00, TR);
        dc.drawText(cx, h * 0.66, Graphics.FONT_XTINY, fit(dc, s, Graphics.FONT_XTINY, w * 0.8), C);
        dc.setColor(0x9A9A9A, TR);
        dc.drawText(cx, h * 0.80, Graphics.FONT_XTINY, Txt.t(Rez.Strings.BackHint), C);
    }

    // ------------------------------------------------------------ text helpers
    hidden function clock() {
        var c = System.getClockTime();
        return c.hour.format("%02d") + ":" + c.min.format("%02d");
    }

    hidden function etaClock(sec) {
        var i = Gregorian.info(Time.now().add(new Time.Duration(sec)), Time.FORMAT_SHORT);
        return i.hour.format("%02d") + ":" + i.min.format("%02d");
    }

    hidden function minutes(sec) {
        var mins = (sec + 30) / 60;
        if (mins < 1) { mins = 1; }
        if (mins >= 60) {
            return (mins / 60).toString() + " h " + (mins % 60).toString() + " min";
        }
        return mins.toString() + " min";
    }

    // [number, unit] - metres rounded like Google (10 m steps, 50 m steps above 300 m)
    hidden function distParts(m) {
        if (m >= 1000) {
            var km = m / 1000.0;
            var s = km < 10 ? km.format("%.1f") : km.toNumber().toString();
            var i = s.find(".");
            if (i != null) { s = s.substring(0, i) + "," + s.substring(i + 1, s.length()); }
            return [s, "km"];
        }
        var r = m >= 300 ? ((m + 25) / 50) * 50 : ((m + 5) / 10) * 10;
        return [r.toString(), "m"];
    }

    hidden function distText(m) {
        var p = distParts(m);
        return p[0] + " " + p[1];
    }

    hidden function fit(dc, s, font, maxW) {
        if (dc.getTextWidthInPixels(s, font) <= maxW) { return s; }
        while (s.length() > 2 && dc.getTextWidthInPixels(s + "...", font) > maxW) {
            s = s.substring(0, s.length() - 1);
        }
        return s + "...";
    }

    hidden function manText() {
        var m = md.m;
        var left = md.sd == 1;
        if (m == Icons.M_TURN) { return Txt.t(left ? Rez.Strings.Left : Rez.Strings.Right); }
        if (m == Icons.M_SLIGHT) { return Txt.t(left ? Rez.Strings.SlightLeft : Rez.Strings.SlightRight); }
        if (m == Icons.M_SHARP) { return Txt.t(left ? Rez.Strings.SharpLeft : Rez.Strings.SharpRight); }
        if (m == Icons.M_UTURN) { return Txt.t(Rez.Strings.UTurn); }
        if (m == Icons.M_FORK) { return Txt.t(left ? Rez.Strings.KeepLeft : Rez.Strings.KeepRight); }
        if (m == Icons.M_RAMP_OFF) { return Txt.t(Rez.Strings.Exit); }
        if (m == Icons.M_RAMP_ON) { return Txt.t(Rez.Strings.OnRamp); }
        if (m == Icons.M_MERGE) { return Txt.t(Rez.Strings.Merge); }
        if (m == Icons.M_ROUNDABOUT) {
            if (md.rx > 0) { return Lang.format(Txt.t(Rez.Strings.RbExit), [md.rx]); }
            return Txt.t(Rez.Strings.Roundabout);
        }
        if (m == Icons.M_DEST) { return Txt.t(Rez.Strings.Dest); }
        return Txt.t(Rez.Strings.Straight);
    }

    hidden function trafficColor(dark) {
        if (md.traffic >= 3) { return dark ? 0xC5221F : 0xF28B82; }
        if (md.traffic == 2) { return dark ? 0xB06000 : 0xF9AB00; }
        return dark ? 0x188038 : 0x81C995;
    }

    hidden function icon(dc, cx, cy, s, route, other, fg) {
        Icons.draw(dc, md.m, md.sd, md.ra, md.rs, md.cw, md.rx, cx, cy, s, route, other, true, fg);
    }

    // ------------------------------------------------------------ screens
    hidden function drawIdle(dc, w, h) {
        var cx = w / 2;
        dc.setColor(0x9A9A9A, TR);
        dc.drawText(cx, h * 0.14, Graphics.FONT_XTINY, clock(), C);
        Icons.draw(dc, Icons.M_STRAIGHT, 0, 0, 0, 0, 0, cx, h * 0.34, w * 0.11, Icons.BLUE, Icons.GRAY, true, Graphics.COLOR_WHITE);
        dc.setColor(Graphics.COLOR_WHITE, TR);
        dc.drawText(cx, h * 0.56, Graphics.FONT_SMALL, Txt.t(Rez.Strings.WaitTitle), C);
        var hint = Txt.t(Rez.Strings.WaitHint);
        var col = 0x9A9A9A;
        if (Prov.key(md.lat, md.lon).length() == 0) {
            hint = Prov.amap(md.lat, md.lon) ? Txt.t(Rez.Strings.NoAmapKey) : Txt.t(Rez.Strings.NoKey);
            col = 0xF9AB00;
        }
        else if (md.status.length() > 0) { hint = md.status; col = 0xF28B82; }
        dc.setColor(col, TR);
        dc.drawText(cx, h * 0.70, Graphics.FONT_XTINY, fit(dc, hint, Graphics.FONT_XTINY, w * 0.8), C);
        var gs = Rez.Strings.GpsWait;
        var gc = 0x9A9A9A;
        if (md.hasFix && md.approx) { gs = Rez.Strings.GpsRough; gc = 0xF9AB00; }
        else if (md.hasFix) { gs = Rez.Strings.GpsOk; gc = 0x81C995; }
        dc.setColor(gc, TR);
        dc.drawText(cx, h * 0.82, Graphics.FONT_XTINY, Txt.t(gs), C);
    }

    hidden function drawArrived(dc, w, h) {
        var cx = w / 2;
        Icons.drawPin(dc, cx, h * 0.34, w * 0.12, Icons.BLUE, Graphics.COLOR_BLACK);
        dc.setColor(Graphics.COLOR_WHITE, TR);
        dc.drawText(cx, h * 0.58, Graphics.FONT_MEDIUM, Txt.t(Rez.Strings.Arrived), C);
        dc.setColor(0xCFCFCF, TR);
        dc.drawText(cx, h * 0.70, Graphics.FONT_SMALL, fit(dc, md.street, Graphics.FONT_SMALL, w * 0.75), C);
    }

    // Design 1: clock, big blue arrow, "300 m", street, lane arrows, "2 min · 1,0 km · 14:23"
    hidden function drawTurn(dc, w, h) {
        var cx = w / 2;

        var top = clock();
        var topCol = 0x9A9A9A;
        if (md.navState == 2) { top = Txt.t(Rez.Strings.Reroute); topCol = 0xF9AB00; }
        else if (md.status.length() > 0) { top = md.status; topCol = 0xF28B82; }
        top = fit(dc, top, Graphics.FONT_XTINY, w * 0.5);
        dc.setColor(topCol, TR);
        dc.drawText(cx, h * 0.12, Graphics.FONT_XTINY, top, C);

        icon(dc, cx, h * 0.33, w * 0.13, Icons.BLUE, Icons.GRAY, Graphics.COLOR_WHITE);

        // distance: number in the big number font, unit smaller next to it
        var y = h * 0.555;
        dc.setColor(Graphics.COLOR_WHITE, TR);
        if (md.dist <= 15) {
            dc.drawText(cx, y, Graphics.FONT_LARGE, Txt.t(Rez.Strings.Now), C);
        } else {
            var p = distParts(md.dist);
            var fn = p[1].equals("m") ? Graphics.FONT_NUMBER_MEDIUM : Graphics.FONT_LARGE;
            var fu = Graphics.FONT_MEDIUM;
            var gap = w * 0.02;
            var wn = dc.getTextWidthInPixels(p[0], fn);
            var wu = dc.getTextWidthInPixels(p[1], fu);
            var x0 = cx - (wn + gap + wu) / 2;
            dc.drawText(x0, y, fn, p[0], L);
            var dy = (dc.getFontHeight(fn) - dc.getFontHeight(fu)) * 0.18;
            dc.drawText(x0 + wn + gap, y + dy, fu, p[1], L);
        }

        dc.setColor(0xCFCFCF, TR);
        dc.drawText(cx, h * 0.675, Graphics.FONT_SMALL, fit(dc, md.street, Graphics.FONT_SMALL, w * 0.78), C);

        Icons.drawLanes(dc, md.lanes, cx, h * 0.765, w * 0.038, Graphics.COLOR_WHITE, Icons.GRAY);

        // ETA line, minutes coloured by traffic
        var a = minutes(md.te);
        var b = " · " + distText(md.de) + " · " + etaClock(md.te);
        var f = Graphics.FONT_XTINY;
        var wa = dc.getTextWidthInPixels(a, f);
        var wb = dc.getTextWidthInPixels(b, f);
        var x = cx - (wa + wb) / 2;
        var ye = h * 0.865;
        dc.setColor(trafficColor(false), TR);
        dc.drawText(x, ye, f, a, L);
        dc.setColor(Graphics.COLOR_WHITE, TR);
        dc.drawText(x + wa, ye, f, b, L);
    }

    // Route ahead as a thick line on top of the tiles; jams in orange/red.
    hidden function drawRoute(dc, z, px, py, rot, sc, tilt, w) {
        var r = gd.route;
        if (r == null) { return; }
        var n = r.lat.size();
        var Xc = tiles.tx(md.lon, z) * 256.0;
        var Yc = tiles.ty(md.lat, z) * 256.0;
        var c = Math.cos(rot);
        var s = Math.sin(rot);
        var lim = 900.0 / sc;
        dc.setPenWidth((w * 0.028).toNumber());
        var ox = px;
        var oy = py;
        var cnt = 0;
        for (var i = gd.seg + 1; i < n && cnt < 400; i++) {
            var X = tiles.tx(r.lon[i], z) * 256.0 - Xc;
            var Y = tiles.ty(r.lat[i], z) * 256.0 - Yc;
            var x = px + (X * c - Y * s) * sc;
            var y = py + (X * s + Y * c) * sc * tilt;
            var jam = gd.jamAt(i - 1);
            dc.setColor(jam >= 3 ? 0xD93025 : (jam >= 1 ? 0xF29900 : 0x4C8DF6), TR);
            dc.drawLine(ox, oy, x, y);
            ox = x;
            oy = y;
            cnt++;
            if (X.abs() > lim || Y.abs() > lim) { break; }
        }
        dc.setPenWidth(1);
    }

    // Design 2: rotating map, green banner "300 m · rechts", white footer with ETA
    hidden function drawMap(dc, w, h) {
        var cx = w / 2;
        var px = w / 2.0;
        var py = h * (md.tilt ? 0.66 : 0.58);
        var hd = md.headingDeg();
        var rot = Math.toRadians(md.headUp ? -hd : 0.0);
        var tilt = md.tilt ? 0.6 : 1.0;
        var dark = tiles.type != 0;
        var z = md.zoom();
        if (z > 17 && tiles.type != 2 && Prov.amap(md.lat, md.lon)) { z = 17; }    // AMap maps end at zoom 17
        var sc = 1.1;

        dc.setColor(dark ? 0x1F2329 : 0xE8EAED, dark ? 0x1F2329 : 0xE8EAED);
        dc.clear();
        if (md.demo || !md.hasFix) {
            if (!md.active) {
                dc.setColor(0x5F6368, TR);
                dc.drawText(cx, h * 0.5, Graphics.FONT_SMALL, Txt.t(Rez.Strings.GpsWait), C);
                return;
            }
            // demo / no GPS yet: junction schematic in map colours
            icon(dc, cx, h * 0.47, w * 0.2, 0x1A73E8, Graphics.COLOR_WHITE, 0x202124);
        } else {
            tiles.draw(dc, md.lat, md.lon, z, px, py, rot, sc, tilt);
            // preload the route ahead: points about 1.5 and 3 tile widths further on
            var tileM = (40075016.0 * Math.cos(Math.toRadians(md.lat)) / Math.pow(2, z)).toFloat();
            tiles.load(md.lat, md.lon, z, gd.ahead(tileM * 1.5, 2));
            drawRoute(dc, z, px, py, rot, sc, tilt, w);
            if (System.getTimer() - md.zoomShownAt < 2500) {
                dc.setColor(dark ? Graphics.COLOR_WHITE : 0x202124, TR);
                dc.drawText(cx, h * 0.74, Graphics.FONT_XTINY, Lang.format(Txt.t(Rez.Strings.ZoomLvl), [z]), C);
            } else if (tiles.errText().length() > 0) {
                dc.setColor(0xD93025, TR);
                dc.drawText(cx, h * 0.74, Graphics.FONT_XTINY, tiles.errText(), C);
            } else if (tiles.loading()) {
                dc.setColor(0x5F6368, TR);
                dc.drawText(cx, h * 0.74, Graphics.FONT_XTINY, Txt.t(Rez.Strings.MapWait), C);
            }
        }

        // position marker (with a grey halo while the position is only rough)
        var r = w * 0.045;
        if (md.approx) {
            dc.setColor(0x9AA0A6, TR);
            dc.setPenWidth(3);
            dc.drawCircle(px, py, r * 2.6);
            dc.setPenWidth(1);
        }
        dc.setColor(Graphics.COLOR_WHITE, TR);
        dc.fillCircle(px, py, r);
        var a = Math.toRadians(md.headUp ? 0.0 : hd);
        var ca = Math.cos(a);
        var sa = Math.sin(a);
        var pts = [[0.0, -0.75], [0.55, 0.55], [0.0, 0.25], [-0.55, 0.55]];
        var poly = [];
        for (var i = 0; i < pts.size(); i++) {
            var x = pts[i][0] * r;
            var y = pts[i][1] * r;
            poly.add([px + x * ca - y * sa, py + x * sa + y * ca]);
        }
        dc.setColor(0x1A73E8, TR);
        dc.fillPolygon(poly);

        if (!md.active) {
            // free map (no navigation): just the clock on a dark strip
            dc.setColor(Graphics.COLOR_BLACK, TR);
            dc.fillRectangle(0, 0, w, h * 0.17);
            dc.setColor(Graphics.COLOR_WHITE, TR);
            dc.drawText(cx, h * 0.10, Graphics.FONT_XTINY, clock(), C);
            return;
        }

        // green banner
        dc.setColor(0x0D5A3A, TR);
        dc.fillRectangle(0, 0, w, h * 0.27);
        var txt = (md.dist <= 15 ? Txt.t(Rez.Strings.Now) : distText(md.dist)) + " · " + manText();
        var f = Graphics.FONT_SMALL;
        txt = fit(dc, txt, f, w * 0.6);
        var tw = dc.getTextWidthInPixels(txt, f);
        var isz = w * 0.04;
        var gap = w * 0.03;
        var x0 = cx - (tw + gap + 2 * isz) / 2;
        var yb = h * 0.19;
        Icons.draw(dc, md.m, md.sd, md.ra, md.rs, md.cw, 0, x0 + isz, yb, isz, Graphics.COLOR_WHITE, 0x7FA88F, true, Graphics.COLOR_WHITE);
        dc.setColor(Graphics.COLOR_WHITE, TR);
        dc.drawText(x0 + 2 * isz + gap, yb, f, txt, L);

        // white footer
        dc.setColor(Graphics.COLOR_WHITE, TR);
        dc.fillRectangle(0, h * 0.80, w, h * 0.20);
        var fx = Graphics.FONT_XTINY;
        var a1 = minutes(md.te);
        var b1 = " (" + distText(md.de) + ")";
        var w1 = dc.getTextWidthInPixels(a1, fx);
        var w2 = dc.getTextWidthInPixels(b1, fx);
        var xf = cx - (w1 + w2) / 2;
        dc.setColor(trafficColor(true), TR);
        dc.drawText(xf, h * 0.85, fx, a1, L);
        dc.setColor(0x202124, TR);
        dc.drawText(xf + w1, h * 0.85, fx, b1, L);
        dc.drawText(cx, h * 0.92, fx, Lang.format(Txt.t(Rez.Strings.Arrival), [etaClock(md.te)]), C);
    }
}
