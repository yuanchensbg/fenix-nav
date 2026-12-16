import Toybox.Graphics;
import Toybox.Math;

// Vector maneuver icons in the Google navigation style.
// Shapes are defined for the RIGHT-hand variant in unit space (-1..1, y down)
// and mirrored for left variants. The taken branch is drawn in the route colour
// with an arrow head; branches you do not take (other side of a fork, main road
// at an exit, roundabout ring and spokes) are drawn in the "other" colour.
module Icons {

    const BLUE = 0x4C8DF6;
    const GRAY = 0x5F6368;

    // Maneuver base codes (see docs/protocol.md)
    const M_UNKNOWN = 0;
    const M_STRAIGHT = 1;
    const M_TURN = 2;
    const M_SLIGHT = 3;
    const M_SHARP = 4;
    const M_UTURN = 5;
    const M_FORK = 6;
    const M_RAMP_OFF = 7;
    const M_RAMP_ON = 8;
    const M_MERGE = 9;
    const M_ROUNDABOUT = 10;
    const M_DEST = 11;
    const M_FERRY = 12;
    const M_DEPART = 13;

    const RB_Y = -0.05;  // roundabout centre (unit space)
    const RB_R = 0.44;   // roundabout ring radius

    // Quadratic bezier p0 -> p2 with control p1, appended to out (p0 excluded).
    function bez(out, p0, p1, p2, n) {
        for (var i = 1; i <= n; i++) {
            var t = i.toFloat() / n;
            var u = 1.0 - t;
            out.add([u * u * p0[0] + 2 * u * t * p1[0] + t * t * p2[0],
                     u * u * p0[1] + 2 * u * t * p1[1] + t * t * p2[1]]);
        }
        return out;
    }

    // Arc in math orientation (degrees, counter-clockwise positive, y up), appended to out.
    function arc(out, cx, cy, r, a0, a1, n) {
        for (var i = 0; i <= n; i++) {
            var a = Math.toRadians(a0 + (a1 - a0) * i.toFloat() / n);
            out.add([cx + r * Math.cos(a), cy - r * Math.sin(a)]);
        }
        return out;
    }

    // Exit angle for a counter-clockwise roundabout, entering from the bottom (-90 deg).
    function exitAngle(ra, rs) {
        if (ra == M_SHARP) { return rs == 1 ? 210 : -25; }
        if (ra == M_TURN) { return rs == 1 ? 180 : 0; }
        if (ra == M_SLIGHT) { return rs == 1 ? 135 : 45; }
        if (ra == M_UTURN) { return 250; }
        return 90;
    }

    // Returns [bluePolyline, [grayPolylines...]] for the right-hand variant.
    function shape(m, ra, rs) {
        var blue = [];
        var gray = [];
        if (m == M_TURN) {
            blue = [[-0.35, 0.95], [-0.35, 0.05]];
            bez(blue, [-0.35, 0.05], [-0.35, -0.35], [0.05, -0.35], 6);
            blue.add([0.42, -0.35]);
        } else if (m == M_SLIGHT) {
            gray.add([[-0.2, 0.15], [-0.2, -0.9]]);
            blue = [[-0.2, 0.95], [-0.2, 0.15]];
            bez(blue, [-0.2, 0.15], [-0.2, -0.15], [0.22, -0.45], 6);
        } else if (m == M_SHARP) {
            gray.add([[-0.35, -0.3], [-0.35, -0.9]]);
            blue = [[-0.35, 0.95], [-0.35, -0.3]];
            bez(blue, [-0.35, -0.3], [-0.35, -0.75], [0.0, -0.5], 6);
            blue.add([0.25, -0.12]);
        } else if (m == M_UTURN) {
            blue = [[-0.3, 0.95], [-0.3, -0.2]];
            arc(blue, 0.0, -0.2, 0.3, 180, 0, 8);
            blue.add([0.3, 0.2]);
        } else if (m == M_FORK) {
            var g = [[0.0, 0.25]];
            bez(g, [0.0, 0.25], [0.0, -0.15], [-0.5, -0.62], 6);
            gray.add(g);
            blue = [[0.0, 0.95], [0.0, 0.25]];
            bez(blue, [0.0, 0.25], [0.0, -0.15], [0.42, -0.52], 6);
        } else if (m == M_RAMP_OFF) {
            gray.add([[-0.25, 0.95], [-0.25, -0.92]]);
            blue = [[-0.25, 0.95], [-0.25, 0.35]];
            bez(blue, [-0.25, 0.35], [-0.25, -0.05], [0.2, -0.4], 6);
        } else if (m == M_RAMP_ON || m == M_MERGE) {
            gray.add([[0.3, 0.95], [0.3, -0.92]]);
            blue = [[-0.35, 0.95], [-0.35, 0.45]];
            bez(blue, [-0.35, 0.45], [-0.35, 0.05], [0.3, -0.2], 6);
            blue.add([0.3, -0.45]);
        } else if (m == M_ROUNDABOUT) {
            var t = exitAngle(ra, rs);
            gray.add(arc([], 0.0, RB_Y, RB_R, 0, 360, 24));
            var spokes = [0, 90, 180];
            for (var i = 0; i < spokes.size(); i++) {
                var a = spokes[i];
                if ((a - t).abs() > 25) {
                    var rad = Math.toRadians(a);
                    gray.add([[RB_R * Math.cos(rad), RB_Y - RB_R * Math.sin(rad)],
                              [0.95 * Math.cos(rad), RB_Y - 0.95 * Math.sin(rad)]]);
                }
            }
            blue = [[0.0, 0.95], [0.0, RB_Y + RB_R]];
            arc(blue, 0.0, RB_Y, RB_R, -90, t, ((t + 90) / 15).toNumber() + 2);
            var tr = Math.toRadians(t);
            blue.add([0.6 * Math.cos(tr), RB_Y - 0.6 * Math.sin(tr)]);
        } else {
            blue = [[0.0, 0.95], [0.0, -0.5]];
        }
        return [blue, gray];
    }

    function poly(dc, pts, cx, cy, s, mir, w) {
        var px = null;
        var py = null;
        for (var i = 0; i < pts.size(); i++) {
            var x = cx + (mir ? -pts[i][0] : pts[i][0]) * s;
            var y = cy + pts[i][1] * s;
            if (px != null) {
                dc.drawLine(px, py, x, y);
            }
            dc.fillCircle(x, y, w / 2.0);
            px = x;
            py = y;
        }
    }

    function head(dc, pts, cx, cy, s, mir) {
        var n = pts.size();
        var x1 = cx + (mir ? -pts[n - 2][0] : pts[n - 2][0]) * s;
        var y1 = cy + pts[n - 2][1] * s;
        var x2 = cx + (mir ? -pts[n - 1][0] : pts[n - 1][0]) * s;
        var y2 = cy + pts[n - 1][1] * s;
        var dx = x2 - x1;
        var dy = y2 - y1;
        var len = Math.sqrt(dx * dx + dy * dy);
        if (len < 0.001) { return; }
        var ux = dx / len;
        var uy = dy / len;
        var l = s * 0.42;
        var hw = s * 0.32;
        dc.fillPolygon([[x2 + ux * l, y2 + uy * l],
                        [x2 - uy * hw, y2 + ux * hw],
                        [x2 + uy * hw, y2 - ux * hw]]);
    }

    function drawPin(dc, cx, cy, s, col, hole) {
        dc.setColor(col, Graphics.COLOR_TRANSPARENT);
        dc.fillCircle(cx, cy - 0.25 * s, 0.45 * s);
        dc.fillPolygon([[cx - 0.39 * s, cy - 0.03 * s], [cx + 0.39 * s, cy - 0.03 * s], [cx, cy + 0.85 * s]]);
        dc.setColor(hole, Graphics.COLOR_TRANSPARENT);
        dc.fillCircle(cx, cy - 0.25 * s, 0.16 * s);
    }

    // Draws a maneuver icon centred at (cx, cy); s = half size in px.
    // route/other = colours; withOther = draw the branches you don't take;
    // fg = colour of the roundabout exit number and the pin hole.
    function draw(dc, m, sd, ra, rs, cw, rx, cx, cy, s, route, other, withOther, fg) {
        if (m == M_DEST) {
            drawPin(dc, cx, cy, s, route, fg);
            return;
        }
        var mir = (sd == 1);
        if (m == M_ROUNDABOUT) {
            mir = (cw == 1);
            if (cw == 1) { rs = 1 - rs; }
        }
        var sh = shape(m, ra, rs);
        var w = (s * (m == M_ROUNDABOUT ? 0.18 : 0.24)).toNumber();
        if (w < 2) { w = 2; }
        dc.setPenWidth(w);
        if (withOther) {
            dc.setColor(other, Graphics.COLOR_TRANSPARENT);
            var gs = sh[1];
            for (var i = 0; i < gs.size(); i++) {
                poly(dc, gs[i], cx, cy, s, mir, w);
            }
        }
        dc.setColor(route, Graphics.COLOR_TRANSPARENT);
        poly(dc, sh[0], cx, cy, s, mir, w);
        head(dc, sh[0], cx, cy, s, mir);
        dc.setPenWidth(1);
        if (m == M_ROUNDABOUT && rx > 0 && withOther) {
            dc.setColor(fg, Graphics.COLOR_TRANSPARENT);
            dc.drawText(cx, cy + RB_Y * s, Graphics.FONT_XTINY, rx.toString(),
                        Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER);
        }
    }

    // Lane char -> [maneuver, side]
    function laneMan(code) {
        if (code == 108) { return [M_TURN, 1]; }    // l
        if (code == 114) { return [M_TURN, 0]; }    // r
        if (code == 97)  { return [M_SLIGHT, 1]; }  // a
        if (code == 98)  { return [M_SLIGHT, 0]; }  // b
        if (code == 120) { return [M_SHARP, 1]; }   // x
        if (code == 121) { return [M_SHARP, 0]; }   // y
        if (code == 117) { return [M_UTURN, 1]; }   // u
        if (code == 118) { return [M_UTURN, 0]; }   // v
        return [M_STRAIGHT, 0];                     // s
    }

    // Lane strip: lanes = array of strings (see protocol), s = half size of one lane icon.
    function drawLanes(dc, lanes, cx, cy, s, on, off) {
        var n = lanes.size();
        if (n == 0) { return; }
        var step = s * 2.5;
        var x0 = cx - step * (n - 1) / 2.0;
        for (var pass = 0; pass < 2; pass++) {
            for (var i = 0; i < n; i++) {
                var chars = lanes[i].toString().toCharArray();
                for (var j = 0; j < chars.size(); j++) {
                    var code = chars[j].toNumber();
                    var up = (code >= 65 && code <= 90);
                    if (up) { code += 32; }
                    if ((pass == 1) == up) {
                        var lm = laneMan(code);
                        draw(dc, lm[0], lm[1], 0, 0, 0, 0, x0 + i * step, cy, s, up ? on : off, off, false, on);
                    }
                }
            }
        }
    }
}
