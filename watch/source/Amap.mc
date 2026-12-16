import Toybox.Application;
import Toybox.Lang;
import Toybox.Math;
import Toybox.Timer;

// Which routing/map service to use: TomTom everywhere, AMap (Gaode) in mainland China.
// Setting "provider": 0 = automatic (by position), 1 = always TomTom, 2 = always AMap.
module Prov {
    function amap(lat, lon) as Boolean {
        var p = Application.Properties.getValue("provider");
        var v = (p instanceof Lang.Number) ? p : 0;
        if (v == 2) { return true; }
        if (v == 1) { return false; }
        return Amap.inChina(lat, lon);
    }

    function key(lat, lon) as String {
        return amap(lat, lon) ? Amap.key() : Tom.key();
    }

    function missingKey(lat, lon) as String {
        return amap(lat, lon) ? "AMap-Schlüssel fehlt" : "TomTom-Schlüssel fehlt";
    }
}

// AMap (高德) web services: input tips, driving route 2.0 with live traffic, static map images.
// AMap works in GCJ-02 ("Mars") coordinates; the watch GPS is WGS-84, so every coordinate is converted.
module Amap {

    const BASE = "https://restapi.amap.com";

    // Rough outline of mainland China (lon, lat pairs), good enough to pick the service.
    const CN = [
        134.7, 48.3, 133.0, 45.8, 132.5, 45.0, 131.2, 44.4, 130.6, 42.3, 128.1, 41.9, 126.2, 41.1,
        124.3, 39.8, 123.0, 39.0, 122.9, 37.4, 122.6, 30.5, 120.5, 27.0, 119.6, 25.4, 117.5, 23.5,
        114.6, 22.5, 113.4, 21.9, 111.4, 19.7, 110.2, 17.9, 108.5, 18.2, 108.1, 21.5, 106.7, 22.0,
        105.5, 23.2, 104.0, 22.6, 102.5, 22.4, 101.8, 21.2, 101.1, 21.1, 100.1, 21.6, 99.2, 22.1,
        98.7, 23.9, 97.6, 24.0, 97.8, 25.3, 98.7, 27.5, 97.5, 28.3, 96.0, 29.4, 93.8, 28.0,
        91.6, 27.9, 89.0, 27.3, 88.0, 27.9, 86.0, 28.0, 84.0, 28.6, 82.0, 30.2, 81.0, 30.2,
        78.7, 31.8, 79.0, 33.0, 78.0, 35.5, 77.8, 35.6, 75.5, 36.8, 74.6, 37.2, 75.0, 38.5,
        73.7, 39.4, 73.9, 39.6, 76.0, 40.4, 78.6, 41.3, 80.2, 42.1, 80.3, 43.0, 80.7, 45.1,
        82.5, 45.3, 83.0, 47.2, 85.6, 47.1, 87.3, 49.1, 88.8, 48.0, 90.8, 45.3, 93.5, 44.9,
        95.4, 44.3, 96.4, 42.7, 100.8, 42.6, 105.0, 41.6, 107.5, 42.4, 110.4, 42.6, 111.9, 43.7,
        113.6, 44.7, 116.0, 45.7, 117.4, 46.6, 119.7, 47.0, 117.8, 48.0, 117.4, 49.6, 119.5, 50.6,
        121.0, 52.3, 122.5, 53.3, 125.0, 53.2, 127.5, 50.2, 130.6, 48.9, 132.5, 47.7
    ];

    function key() as String {
        var k = Application.Properties.getValue("amapKey");
        return (k == null) ? "" : k.toString();
    }

    // Mainland China (without Hong Kong, Macau and Taiwan)?
    function inChina(lat, lon) as Boolean {
        if (lat == null || lon == null) { return false; }
        if (lat < 17.5 || lat > 53.7 || lon < 73.4 || lon > 135.2) { return false; }
        if (lat > 22.15 && lat < 22.53 && lon > 113.83 && lon < 114.45) { return false; }   // Hong Kong
        if (lat > 22.1 && lat < 22.22 && lon > 113.52 && lon < 113.6) { return false; }     // Macau
        var inside = false;
        var n = CN.size() / 2;
        var j = n - 1;
        for (var i = 0; i < n; i++) {
            var xi = CN[2 * i];
            var yi = CN[2 * i + 1];
            var xj = CN[2 * j];
            var yj = CN[2 * j + 1];
            if (((yi > lat) != (yj > lat)) && (lon < (xj - xi) * (lat - yi) / (yj - yi) + xi)) { inside = !inside; }
            j = i;
        }
        return inside;
    }

    // ---------------------------------------------------------------- WGS-84 <-> GCJ-02

    function tLat(x, y) {
        var p = Math.PI;
        var r = -100.0 + 2.0 * x + 3.0 * y + 0.2 * y * y + 0.1 * x * y + 0.2 * Math.sqrt(x.abs());
        r += (20.0 * Math.sin(6.0 * x * p) + 20.0 * Math.sin(2.0 * x * p)) * 2.0 / 3.0;
        r += (20.0 * Math.sin(y * p) + 40.0 * Math.sin(y / 3.0 * p)) * 2.0 / 3.0;
        r += (160.0 * Math.sin(y / 12.0 * p) + 320.0 * Math.sin(y * p / 30.0)) * 2.0 / 3.0;
        return r;
    }

    function tLon(x, y) {
        var p = Math.PI;
        var r = 300.0 + x + 2.0 * y + 0.1 * x * x + 0.1 * x * y + 0.1 * Math.sqrt(x.abs());
        r += (20.0 * Math.sin(6.0 * x * p) + 20.0 * Math.sin(2.0 * x * p)) * 2.0 / 3.0;
        r += (20.0 * Math.sin(x * p) + 40.0 * Math.sin(x / 3.0 * p)) * 2.0 / 3.0;
        r += (150.0 * Math.sin(x / 12.0 * p) + 300.0 * Math.sin(x / 30.0 * p)) * 2.0 / 3.0;
        return r;
    }

    // Offset [dLat, dLon] of GCJ-02 against WGS-84 at a WGS-84 position.
    function delta(lat, lon) as Array {
        var a = 6378245.0d;
        var ee = 0.00669342162296594323d;
        var la = lat.toDouble();
        var lo = lon.toDouble();
        var dLat = tLat(lo - 105.0d, la - 35.0d);
        var dLon = tLon(lo - 105.0d, la - 35.0d);
        var rad = la / 180.0d * Math.PI;
        var m = Math.sin(rad);
        m = 1.0d - ee * m * m;
        var sm = Math.sqrt(m);
        dLat = (dLat * 180.0d) / ((a * (1.0d - ee)) / (m * sm) * Math.PI);
        dLon = (dLon * 180.0d) / (a / sm * Math.cos(rad) * Math.PI);
        return [dLat, dLon];
    }

    function toGcj(lat, lon) as Array {
        var d = delta(lat, lon);
        return [lat.toDouble() + d[0], lon.toDouble() + d[1]];
    }

    // Inverse by one correction step (error about a metre - plenty for driving).
    function toWgs(lat, lon) as Array {
        var d = delta(lat, lon);
        return [lat.toDouble() - d[0], lon.toDouble() - d[1]];
    }

    // "lon,lat" in GCJ-02 for a WGS-84 position.
    function ll(lat, lon) as String {
        var g = toGcj(lat, lon);
        return g[1].format("%.6f") + "," + g[0].format("%.6f");
    }

    // ---------------------------------------------------------------- requests

    function searchUrl() as String { return BASE + "/v3/assistant/inputtips"; }

    function searchParams(q as String, lat, lon) as Dictionary {
        var p = {"key" => key(), "keywords" => q, "datatype" => "all"};
        if (lat != 0.0 || lon != 0.0) { p["location"] = ll(lat, lon); }
        return p;
    }

    function routeUrl(walk as Boolean) as String { return BASE + (walk ? "/v5/direction/walking" : "/v5/direction/driving"); }

    function routeParams(fLat, fLon, tLat, tLon, walk as Boolean) as Dictionary {
        if (walk) {
            return {"key" => key(), "origin" => ll(fLat, fLon), "destination" => ll(tLat, tLon), "show_fields" => "cost,navi,polyline"};
        }
        return {
            "key" => key(),
            "origin" => ll(fLat, fLon),
            "destination" => ll(tLat, tLon),
            "strategy" => "32",
            "show_fields" => "cost,navi,tmcs,polyline"
        };
    }

    // Static map image centred on the middle of the Web-Mercator tile x/y/z,
    // so it can be drawn exactly like a 256 px tile (AMap zoom 1..17).
    function tileUrl(z as Number, x as Number, y as Number) as String {
        var n = Math.pow(2, z).toDouble();
        var lon = (x + 0.5d) / n * 360.0d - 180.0d;
        var t = Math.PI * (1.0d - 2.0d * (y + 0.5d) / n);
        var lat = Math.toDegrees(Math.atan((Math.pow(Math.E, t) - Math.pow(Math.E, -t)) / 2.0d));
        return BASE + "/v3/staticmap?key=" + key() + "&location=" + ll(lat, lon)
            + "&zoom=" + z.toString() + "&size=256*256&scale=1";
    }

    // AMap answers HTTP 200 with status "0" and an infocode on errors.
    function failed(data) as Boolean {
        if (!(data instanceof Lang.Dictionary)) { return true; }
        var s = data["status"];
        return s == null || !s.toString().equals("1");
    }

    function errText(data) as String {
        var c = (data instanceof Lang.Dictionary) ? data["infocode"] : null;
        var s = (c == null) ? "" : c.toString();
        if (s.equals("10001") || s.equals("10009") || s.equals("10013")) { return "AMap-Schlüssel ungültig"; }
        if (s.equals("10002") || s.equals("10012")) { return "AMap-Dienst nicht freigeschaltet"; }
        if (s.equals("10003") || s.equals("10044") || s.equals("40000")) { return "AMap-Tageslimit erreicht"; }
        if (s.equals("10004") || s.equals("10014") || s.equals("10019") || s.equals("10020") || s.equals("10021")) { return "AMap überlastet, gleich nochmal"; }
        if (s.equals("20800")) { return "Ziel außerhalb Chinas"; }
        if (s.equals("20801") || s.equals("20802") || s.equals("20803")) { return "Route nicht möglich"; }
        return "AMap-Fehler " + s;
    }

    // ---------------------------------------------------------------- search

    // Input tip -> [title, "district address · 3,2 km", lat, lon] (WGS-84); null = unusable.
    function suggestion(t, myLat, myLon) {
        var loc = t["location"];
        if (!(loc instanceof Lang.String)) { return null; }
        var c = loc.find(",");
        if (c == null) { return null; }
        var lo = loc.substring(0, c).toFloat();
        var la = loc.substring(c + 1, loc.length()).toFloat();
        if (lo == null || la == null) { return null; }
        var w = toWgs(la, lo);
        var name = t["name"];
        if (!(name instanceof Lang.String) || name.length() == 0) { return null; }
        var sub = "";
        if (t["district"] instanceof Lang.String) { sub = t["district"]; }
        if (t["address"] instanceof Lang.String) { sub += t["address"]; }
        if (myLat != 0.0 || myLon != 0.0) {
            var km = Geo.dist(myLat, myLon, w[0], w[1]) / 1000.0;
            var ks = km < 10 ? km.format("%.1f") : km.toNumber().toString();
            var dot = ks.find(".");
            if (dot != null) { ks = ks.substring(0, dot) + "," + ks.substring(dot + 1, ks.length()); }
            sub = (sub.length() > 0 ? sub + " · " : "") + ks + " km";
        }
        return [name, sub, w[0].toFloat(), w[1].toFloat()];
    }

    // ---------------------------------------------------------------- maneuvers

    // Chinese numeral or digits after "第" (e.g. "在第2出口离开" / "第三出口") -> exit number.
    function exitNo(ins as String) as Number {
        var i = ins.find("第");
        if (i == null || i + 1 >= ins.length()) { return 0; }
        var cn = "一二三四五六七八九";
        var n = 0;
        var k = i + 1;
        while (k < ins.length()) {
            var ch = ins.substring(k, k + 1);
            var d = "0123456789".find(ch);
            if (d != null) { n = n * 10 + d; k++; continue; }
            var c = cn.find(ch);
            if (c != null && n == 0) { return c + 1; }
            break;
        }
        return n;
    }

    function contains(s, part) as Boolean { return s.find(part) != null; }

    // AMap step -> [stepIndex, m, sd, rx, ra, rs, cw, street, lanes]; null = no maneuver.
    // The maneuver happens at the END of the step; the street is the road of the next step.
    function step(s, i as Number, next) {
        var navi = s["navi"];
        var act = "";
        var ast = "";
        if (navi instanceof Lang.Dictionary) {
            if (navi["action"] instanceof Lang.String) { act = navi["action"]; }
            if (navi["assistant_action"] instanceof Lang.String) { ast = navi["assistant_action"]; }
        }
        var ins = (s["instruction"] instanceof Lang.String) ? s["instruction"] : "";
        var left = contains(act, "左") || (act.length() == 0 && contains(ast, "左"));
        var sd = left ? 1 : 0;
        var m = -1;
        var rx = 0;
        var cw = 0;

        if (contains(ast, "到达")) { m = Icons.M_DEST; }
        else if (contains(act, "环岛") || contains(ins, "环岛")) {
            m = Icons.M_ROUNDABOUT;
            rx = exitNo(ins);
            sd = 0;
        }
        else if (contains(ast, "渡") || contains(act, "渡")) { m = Icons.M_FERRY; }
        else if (contains(act, "调头")) { m = Icons.M_UTURN; sd = contains(act, "右") ? 0 : 1; }
        else if ((contains(ast, "出") || contains(ast, "离开")) && (contains(ast, "高速") || contains(ast, "匝道") || contains(ast, "主路"))) { m = Icons.M_RAMP_OFF; }
        else if ((contains(ast, "进入") || contains(ast, "驶入")) && (contains(ast, "高速") || contains(ast, "匝道") || contains(ast, "主路"))) { m = Icons.M_RAMP_ON; }
        else if (contains(ast, "辅路")) { m = Icons.M_FORK; }
        else if (contains(act, "后方")) { m = Icons.M_SHARP; }
        else if (contains(act, "前方")) { m = Icons.M_SLIGHT; }
        else if (contains(act, "靠")) { m = Icons.M_FORK; }
        else if (contains(act, "左转") || contains(act, "右转")) { m = Icons.M_TURN; }
        else if (contains(act, "直行") && i > 0) { m = Icons.M_STRAIGHT; }
        if (m < 0) { return null; }

        var st = "";
        if (next != null && next["road_name"] instanceof Lang.String) { st = next["road_name"]; }
        return [i, m, sd, rx, (m == Icons.M_ROUNDABOUT) ? Icons.M_STRAIGHT : 0, 0, cw, st, null];
    }

    function tmcMag(s) as Number {
        if (!(s instanceof Lang.String)) { return 0; }
        if (s.equals("严重拥堵")) { return 4; }
        if (s.equals("拥堵")) { return 3; }
        if (s.equals("缓行")) { return 1; }
        return 0;
    }

    // One path of the response -> meta for AmapDecoder:
    // {"amap", "len", "time", "delay", "polys" [per step], "steps", "jams" [[step, fromM, toM, mag]]}
    function meta(p) {
        var out = {"amap" => true, "len" => 0, "time" => 0, "delay" => 0, "polys" => [], "steps" => [], "jams" => []};
        if (p["distance"] != null) { out["len"] = p["distance"].toNumber(); }
        var time = 0;
        var c = p["cost"];
        if (c instanceof Lang.Dictionary && c["duration"] != null) { time = c["duration"].toNumber(); }
        var ss = p["steps"];
        if (!(ss instanceof Lang.Array)) { return out; }
        var polys = [];
        var steps = [];
        var jams = [];
        var sum = 0;
        for (var i = 0; i < ss.size(); i++) {
            var s = ss[i];
            var pl = s["polyline"];
            polys.add((pl instanceof Lang.String) ? pl : "");
            var sc = s["cost"];
            if (sc instanceof Lang.Dictionary && sc["duration"] != null) { sum += sc["duration"].toNumber(); }
            var st = step(s, i, (i + 1 < ss.size()) ? ss[i + 1] : null);
            if (st != null) { steps.add(st); }
            var tm = s["tmcs"];
            if (tm instanceof Lang.Array) {
                var d = 0;
                for (var k = 0; k < tm.size(); k++) {
                    var len = (tm[k]["tmc_distance"] == null) ? 0 : tm[k]["tmc_distance"].toNumber();
                    var mag = tmcMag(tm[k]["tmc_status"]);
                    if (mag > 0) {
                        var n = jams.size();
                        // join with the previous jam of the same strength
                        if (n > 0 && jams[n - 1][0] == i && jams[n - 1][2] == d && jams[n - 1][3] == mag) { jams[n - 1][2] = d + len; }
                        else { jams.add([i, d, d + len, mag]); }
                    }
                    d += len;
                }
            }
        }
        if (time <= 0) { time = sum; }
        out["time"] = time;
        var last = ss.size() - 1;
        if (steps.size() == 0 || steps[steps.size() - 1][1] != Icons.M_DEST) {
            steps.add([last, Icons.M_DEST, 0, 0, 0, 0, 0, "", null]);
        }
        out["polys"] = polys;
        out["steps"] = steps;
        out["jams"] = jams;
        return out;
    }
}

// Turns the per-step "lon,lat;lon,lat" strings (GCJ-02) into a Route (WGS-84), in small
// slices so a long route does not trip the watchdog. Same interface as Decoder.
class AmapDecoder {
    const MIN_GAP = 12.0;
    const SLICE = 600;

    hidden var meta;
    hidden var polys;
    hidden var done;
    hidden var r;
    hidden var si = 0;          // current step string
    hidden var pos = 0;         // position in it
    hidden var ends = [];       // route index of the last point of each step
    hidden var num = 0l;
    hidden var dec = -1;
    hidden var neg = false;
    hidden var digits = false;
    hidden var xLon = 0.0d;
    hidden var lastLa = 0.0;
    hidden var lastLo = 0.0;
    hidden var timer;

    function initialize(m, cb) {
        meta = m;
        done = cb;
        polys = m["polys"];
        r = new Route();
        r.len = m["len"];
        r.time = m["time"];
        r.delay = 0;
        timer = new Timer.Timer();
        timer.start(method(:slice), 30, true);
    }

    function cancel() { if (timer != null) { timer.stop(); timer = null; } }

    hidden function value() {
        var v = num.toDouble();
        if (dec > 0) { v = v / Math.pow(10, dec).toDouble(); }
        if (neg) { v = -v; }
        num = 0l;
        dec = -1;
        neg = false;
        digits = false;
        return v;
    }

    hidden function point(gLat, force as Boolean) {
        var w = Amap.toWgs(gLat, xLon);
        var la = w[0].toFloat();
        var lo = w[1].toFloat();
        var n = r.lat.size();
        var d = (n == 0) ? 0.0 : Geo.dist(lastLa, lastLo, la, lo);
        if (n == 0 || force || d >= MIN_GAP) {
            r.lat.add(la);
            r.lon.add(lo);
            r.cum.add(n == 0 ? 0.0 : r.cum[n - 1] + d);
            lastLa = la;
            lastLo = lo;
        }
    }

    function slice() as Void {
        var budget = SLICE;
        while (budget > 0 && si < polys.size()) {
            var s = polys[si];
            var n = s.length();
            var end = pos + budget;
            if (end > n) { end = n; }
            var b = s.substring(pos, end).toUtf8Array();
            for (var j = 0; j < b.size(); j++) {
                var c = b[j];
                if (c >= 48 && c <= 57) { num = num * 10l + (c - 48); digits = true; if (dec >= 0) { dec++; } }
                else if (c == 46) { dec = 0; }
                else if (c == 45) { neg = true; }
                else if (c == 44) { xLon = value(); }
                else if (c == 59) { if (digits) { point(value(), false); } }
            }
            budget -= (end - pos);
            pos = end;
            if (pos >= n) {
                // end of the step: keep its last point (the maneuver happens there)
                if (digits) { point(value(), true); }
                ends.add(r.lat.size() - 1);
                si++;
                pos = 0;
                num = 0l; dec = -1; neg = false; digits = false;
            }
        }
        if (si < polys.size()) { return; }
        finish();
    }

    hidden function stepStart(i) as Number {
        if (i <= 0) { return 0; }
        var v = ends[i - 1];
        return (v < 0) ? 0 : v;
    }

    // first route index at or after `metres` from the start of step i
    hidden function at(i, metres) as Number {
        var a = stepStart(i);
        var e = ends[i];
        var target = r.cum[a] + metres;
        while (a < e && r.cum[a] < target) { a++; }
        return a;
    }

    hidden function finish() {
        cancel();
        var lastIdx = r.lat.size() - 1;
        if (lastIdx < 0) { polys = null; meta = null; done.invoke(r); return; }
        var st = meta["steps"];
        for (var i = 0; i < st.size(); i++) {
            var k = st[i][0];
            st[i][0] = (k < ends.size() && ends[k] >= 0) ? ends[k] : lastIdx;
        }
        r.steps = st;
        var jm = meta["jams"];
        var out = [];
        for (var i = 0; i < jm.size(); i++) {
            var k = jm[i][0];
            if (k >= ends.size() || ends[k] < 0) { continue; }
            var a = at(k, jm[i][1]);
            var b = at(k, jm[i][2]);
            if (b > a) { out.add([a, b, jm[i][3], 0]); }
        }
        r.jams = out;
        if (r.len <= 0) { r.len = r.cum[lastIdx].toNumber(); }
        polys = null;
        meta = null;
        done.invoke(r);
    }
}
