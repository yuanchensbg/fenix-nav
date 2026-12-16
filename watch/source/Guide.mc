import Toybox.Application;
import Toybox.Communications;
import Toybox.Lang;
import Toybox.Math;
import Toybox.System;
import Toybox.Timer;
import Toybox.WatchUi;

// One calculated route: thinned geometry + maneuvers + traffic.
class Route {
    var lat = [];       // degrees
    var lon = [];
    var cum = [];       // metres from the start to each point
    var steps = [];     // [pointIndex, m, sd, rx, ra, rs, cw, street, lanes]
    var jams = [];      // [startIndex, endIndex, magnitude 0..4, delay s]
    var len = 0;        // metres
    var time = 0;       // seconds incl. traffic
    var delay = 0;      // seconds of traffic delay
    function initialize() {}
}

// Decodes the encoded polyline in small slices (a long route would trip the
// watchdog if decoded in one go) and drops points closer than MIN_GAP metres.
class Decoder {
    const MIN_GAP = 12.0;
    const SLICE = 900;

    hidden var poly;
    hidden var div;
    hidden var meta;
    hidden var done;        // callback(route)
    hidden var r;
    hidden var pos = 0;
    hidden var orig = 0;
    hidden var la = 0l;
    hidden var lo = 0l;
    hidden var need = [];   // original indices that must be kept (sorted)
    hidden var ni = 0;
    hidden var map = {};    // original index -> new index
    hidden var lastLa = 0.0;
    hidden var lastLo = 0.0;
    hidden var last = null;
    hidden var timer;

    function initialize(m, cb) {
        meta = m;
        done = cb;
        poly = m["poly"];
        div = Math.pow(10, m["prec"]).toDouble();
        r = new Route();
        r.len = m["len"];
        r.time = m["time"];
        r.delay = m["delay"];
        var tmp = {};
        var st = m["steps"];
        for (var i = 0; i < st.size(); i++) { tmp[st[i][0]] = true; }
        var jm = m["jams"];
        for (var i = 0; i < jm.size(); i++) { tmp[jm[i][0]] = true; tmp[jm[i][1]] = true; }
        need = tmp.keys();
        sortNums(need);
        timer = new Timer.Timer();
        timer.start(method(:slice), 30, true);
    }

    hidden function sortNums(a) {
        for (var i = 1; i < a.size(); i++) {
            var v = a[i];
            var j = i - 1;
            while (j >= 0 && a[j] > v) { a[j + 1] = a[j]; j--; }
            a[j + 1] = v;
        }
    }

    function cancel() { if (timer != null) { timer.stop(); timer = null; } }

    hidden function keep(fla, flo) {
        var n = r.lat.size();
        var d = 0.0;
        if (n > 0) { d = Geo.dist(lastLa, lastLo, fla, flo); }
        r.lat.add(fla);
        r.lon.add(flo);
        r.cum.add(n == 0 ? 0.0 : r.cum[n - 1] + d);
        lastLa = fla;
        lastLo = flo;
        return n;
    }

    function slice() as Void {
        var n = poly.length();
        var end = pos + SLICE;
        if (end > n) { end = n; }
        var b = poly.substring(pos, end).toUtf8Array();
        var j = 0;
        var cnt = b.size();
        while (j < cnt) {
            var start = j;
            var v = [0l, 0l];
            var ok = true;
            for (var k = 0; k < 2 && ok; k++) {
                var res = 0l;
                var sh = 0;
                var c = 0x20;
                while (c >= 0x20) {
                    if (j >= cnt) { ok = false; break; }
                    c = b[j] - 63;
                    j++;
                    res = res | ((c & 0x1f).toLong() << sh);
                    sh += 5;
                }
                if (ok) { v[k] = ((res & 1l) != 0l) ? ~(res >> 1) : (res >> 1); }
            }
            if (!ok) {
                if (end >= n) { j = cnt; } else { j = start; }
                break;
            }
            la += v[0];
            lo += v[1];
            var fla = (la.toDouble() / div).toFloat();
            var flo = (lo.toDouble() / div).toFloat();
            var must = (ni < need.size() && need[ni] == orig);
            if (r.lat.size() == 0 || must || Geo.dist(lastLa, lastLo, fla, flo) >= MIN_GAP) {
                var idx = keep(fla, flo);
                if (must) { map[orig] = idx; ni++; }
                last = null;
            } else {
                last = [fla, flo];
            }
            while (ni < need.size() && need[ni] < orig) { ni++; }
            orig++;
        }
        pos += j;
        if (pos < n && j > 0) { return; }
        // finished
        cancel();
        if (last != null) { keep(last[0], last[1]); }
        var lastIdx = r.lat.size() - 1;
        var st = meta["steps"];
        for (var i = 0; i < st.size(); i++) {
            var ix = map[st[i][0]];
            st[i][0] = (ix == null) ? lastIdx : ix;
        }
        r.steps = st;
        var jm = meta["jams"];
        for (var i = 0; i < jm.size(); i++) {
            var a = map[jm[i][0]];
            var e = map[jm[i][1]];
            jm[i][0] = (a == null) ? 0 : a;
            jm[i][1] = (e == null) ? lastIdx : e;
        }
        r.jams = jm;
        if (r.len <= 0 && lastIdx >= 0) { r.len = r.cum[lastIdx].toNumber(); }
        poly = null;
        meta = null;
        done.invoke(r);
    }
}

// List of search suggestions; selecting one starts the navigation.
class SuggestDelegate extends WatchUi.Menu2InputDelegate {
    hidden var gd;
    hidden var q;
    hidden var list;

    function initialize(guide, query, items) {
        Menu2InputDelegate.initialize();
        gd = guide;
        q = query;
        list = items;
    }

    function onSelect(item) {
        var i = item.getId();
        WatchUi.popView(WatchUi.SLIDE_DOWN);
        if (i instanceof Lang.Number && i < list.size()) { gd.pick(q, list[i]); }
        WatchUi.requestUpdate();
    }
}

module Geo {
    const R = 6371000.0;
    // Fast equirectangular distance in metres (fine for the short hops we use).
    function dist(la1, lo1, la2, lo2) as Float {
        var x = Math.toRadians(lo2 - lo1) * Math.cos(Math.toRadians((la1 + la2) / 2.0));
        var y = Math.toRadians(la2 - la1);
        return (Math.sqrt(x * x + y * y) * R).toFloat();
    }
}

// Turn-by-turn guidance on the watch: matches GPS fixes to the route, picks the
// next maneuver, re-routes when off the route and re-checks traffic every few minutes.
class Guide {
    const REFRESH_MS = 180000;   // traffic check every 3 minutes
    const REROUTE_GAP_MS = 12000;
    const OFFER_MS = 20000;      // a faster-route offer disappears after 20 s

    var md;
    var route = null;
    var dest = null;          // [name, lat, lon]
    var offer = null;         // [route, seconds saved]
    var offerAt = 0;
    var busy = false;
    var routeGen = 0;         // bumps on every new route (map cache)
    var seg = 0;              // current route segment
    var along = 0.0;          // metres driven along the route
    var curStep = 0;

    hidden var noPost = false;      // route check by POST refused -> use plain requests
    hidden var pendingStart = false;
    hidden var refreshReq = false;
    hidden var off = 0;
    hidden var lastReroute = 0;
    hidden var lastRefresh = 0;
    hidden var decoder = null;
    hidden var searchFor = null;
    hidden var queued = null;   // routes waiting for decoding
    hidden var searchA = false; // last search went to AMap
    hidden var routeA = false;  // last route request went to AMap

    function initialize(model) { md = model; }

    // ------------------------------------------------------------ start / stop

    // Search a free-text destination (address or place), then navigate there.
    function startQuery(q as String) {
        q = q.toString();
        if (q.length() == 0) { return; }
        if (Prov.key(md.lat, md.lon).length() == 0) { md.status = Prov.missingKey(md.lat, md.lon); md.active = false; return; }
        var c = Application.Storage.getValue("geo:" + q);
        if (c instanceof Lang.Array && c.size() == 3) { start(c[0], c[1], c[2]); return; }
        searchFor = q;
        md.status = "Suche " + q + " ...";
        var opt = {:method => Communications.HTTP_REQUEST_METHOD_GET,
                   :responseType => Communications.HTTP_RESPONSE_CONTENT_TYPE_JSON};
        searchA = Prov.amap(md.lat, md.lon);
        if (searchA) {
            Communications.makeWebRequest(Amap.searchUrl(), Amap.searchParams(q, md.lat, md.lon), opt, method(:onSearch));
        } else {
            Communications.makeWebRequest(Tom.searchUrl(q, md.lat, md.lon), null, opt, method(:onSearch));
        }
    }

    function onSearch(code as Lang.Number, data as Lang.Dictionary or Lang.String or Null) as Void {
        var q = searchFor;
        searchFor = null;
        if (code != 200 || !(data instanceof Lang.Dictionary)) { md.status = Tom.errText(code); WatchUi.requestUpdate(); return; }
        if (searchA && Amap.failed(data)) { md.status = Amap.errText(data); WatchUi.requestUpdate(); return; }
        var res = searchA ? data["tips"] : data["results"];
        if (!(res instanceof Lang.Array) || res.size() == 0) { md.status = "Ziel nicht gefunden"; WatchUi.requestUpdate(); return; }
        // up to 6 suggestions: [title, subtitle, lat, lon]
        var list = [];
        for (var i = 0; i < res.size() && list.size() < 6; i++) {
            var it = searchA ? Amap.suggestion(res[i], md.lat, md.lon) : suggestion(res[i]);
            if (it != null) { list.add(it); }
        }
        res = null;
        data = null;
        if (list.size() == 0) { md.status = "Ziel nicht gefunden"; WatchUi.requestUpdate(); return; }
        md.status = "";
        if (list.size() == 1) { pick(q, list[0]); return; }
        var menu = new WatchUi.Menu2({:title => "Vorschläge"});
        for (var i = 0; i < list.size(); i++) {
            menu.addItem(new WatchUi.MenuItem(list[i][0], list[i][1], i, null));
        }
        WatchUi.pushView(menu, new SuggestDelegate(self, q, list), WatchUi.SLIDE_UP);
        WatchUi.requestUpdate();
    }

    // Search hit -> [title, "street, town · 3,2 km", lat, lon]
    hidden function suggestion(r) {
        var p = r["position"];
        if (p == null || p["lat"] == null || p["lon"] == null) { return null; }
        var poi = r["poi"];
        var adr = r["address"];
        var title = "";
        var sub = "";
        var town = "";
        var street = "";
        if (adr != null) {
            if (adr["municipality"] != null) { town = adr["municipality"].toString(); }
            if (adr["streetName"] != null) {
                street = adr["streetName"].toString();
                if (adr["streetNumber"] != null) { street += " " + adr["streetNumber"].toString(); }
            }
        }
        if (poi != null && poi["name"] != null) {
            title = poi["name"].toString();
            sub = street.length() > 0 ? street + ", " + town : town;
        } else if (street.length() > 0) {
            title = street;
            sub = town;
        } else if (adr != null && adr["freeformAddress"] != null) {
            title = adr["freeformAddress"].toString();
        }
        if (title.length() == 0) { return null; }
        var d = r["dist"];
        if (d != null) {
            var km = d.toFloat() / 1000.0;
            var ks = km < 10 ? km.format("%.1f") : km.toNumber().toString();
            var dot = ks.find(".");
            if (dot != null) { ks = ks.substring(0, dot) + "," + ks.substring(dot + 1, ks.length()); }
            sub = (sub.length() > 0 ? sub + " · " : "") + ks + " km";
        }
        return [title, sub, p["lat"].toFloat(), p["lon"].toFloat()];
    }

    // Chosen suggestion: remember it for this search text, then navigate.
    function pick(q, it) {
        if (q != null) { Application.Storage.setValue("geo:" + q, [it[0], it[2], it[3]]); }
        start(it[0], it[2], it[3]);
    }

    // Demo drive on a real route, driven automatically:
    // Salzburg with TomTom, or Shanghai with AMap (works from anywhere, for testing).
    function startSim(china as Boolean) {
        var la = china ? 31.2304 : 47.8058;     // People's Square / Mirabellplatz
        var lo = china ? 121.4737 : 13.0420;
        if (Prov.key(la, lo).length() == 0) { md.status = Prov.missingKey(la, lo); return; }
        md.lat = la;
        md.lon = lo;
        md.hasFix = true;
        md.approx = false;
        md.speed = 0.0;
        md.heading = 90.0;
        if (china) { start("Demo: Oriental Pearl Tower", 31.2397, 121.4998); }
        else { start("Demo: Flughafen Salzburg", 47.7933, 13.0043); }
        md.sim = true;
    }

    // Moves the demo position 14 m/s (~50 km/h) along the route.
    hidden function simStep() {
        var n = route.lat.size();
        var s = along + 14.0;
        var i = seg;
        while (i < n - 2 && route.cum[i + 1] < s) { i++; }
        var a = route.cum[i];
        var b = route.cum[i + 1];
        var t = (b > a) ? (s - a) / (b - a) : 1.0;
        if (t > 1.0) { t = 1.0; }
        var la = route.lat[i] + (route.lat[i + 1] - route.lat[i]) * t;
        var lo = route.lon[i] + (route.lon[i + 1] - route.lon[i]) * t;
        var dy = route.lat[i + 1] - route.lat[i];
        var dx = (route.lon[i + 1] - route.lon[i]) * Math.cos(Math.toRadians(la));
        if (dx != 0.0 || dy != 0.0) {
            var h = Math.toDegrees(Math.atan2(dx, dy));
            md.heading = h < 0 ? h + 360 : h;
        }
        md.lat = la;
        md.lon = lo;
        md.speed = 14.0;
        md.accuracy = 5.0;
        onPosition();
    }

    function start(name, la, lo) {
        md.sim = false;
        stop();
        dest = [name, la, lo];
        md.demo = false;
        md.active = true;
        md.navState = 2;
        md.street = name;
        md.status = "";
        remember(name, la, lo);
        pendingStart = true;
        off = 0;
        tryStart();
    }

    hidden function tryStart() {
        if (!pendingStart) { return; }
        if (!md.hasFix) { md.status = "GPS wird gesucht ..."; return; }
        pendingStart = false;
        request(false);
    }

    function stop() {
        if (decoder != null) { decoder.cancel(); decoder = null; }
        route = null;
        dest = null;
        offer = null;
        busy = false;
        pendingStart = false;
        md.active = false;
        md.navState = 0;
        md.status = "";
        routeGen++;
    }

    // Recent destinations (max 5) for the menu.
    hidden function remember(name, la, lo) {
        var rec = Application.Storage.getValue("recent");
        if (!(rec instanceof Lang.Array)) { rec = []; }
        var out = [[name, la, lo]];
        for (var i = 0; i < (rec as Lang.Array).size() && out.size() < 5; i++) {
            var e = (rec as Lang.Array)[i] as Lang.Array;
            if (!name.equals(e[0])) { out.add(e); }
        }
        Application.Storage.setValue("recent", out);
    }

    // ------------------------------------------------------------ requests

    hidden function request(refresh as Boolean) {
        if (dest == null || busy) { return; }
        busy = true;
        refreshReq = refresh;
        routeA = Prov.amap(md.lat, md.lon);
        if (!refresh) { lastReroute = System.getTimer(); }
        lastRefresh = System.getTimer();
        if (routeA) {
            // AMap: always a fresh best route from here (also the traffic check)
            Communications.makeWebRequest(Amap.routeUrl(md.walk), Amap.routeParams(md.lat, md.lon, dest[1], dest[2], md.walk),
                {:method => Communications.HTTP_REQUEST_METHOD_GET,
                 :responseType => Communications.HTTP_RESPONSE_CONTENT_TYPE_JSON}, method(:onRoute));
            return;
        }
        var hd = (md.speed > 3.0) ? md.heading : -1.0;
        var url = Tom.routeUrl(md.lat, md.lon, dest[1], dest[2], hd, refresh, md.walk);
        var opt = {:responseType => Communications.HTTP_RESPONSE_CONTENT_TYPE_JSON};
        var body = null;
        if (refresh && route != null && !noPost) {
            opt[:method] = Communications.HTTP_REQUEST_METHOD_POST;
            opt[:headers] = {"Content-Type" => Communications.REQUEST_CONTENT_TYPE_JSON};
            body = {"supportingPoints" => supportPoints()};
        } else {
            // plain request: new best route from here (also the fallback if the
            // route check with supportingPoints is refused)
            opt[:method] = Communications.HTTP_REQUEST_METHOD_GET;
            url = Tom.routeUrl(md.lat, md.lon, dest[1], dest[2], hd, false, md.walk);
        }
        Communications.makeWebRequest(url, body, opt, method(:onRoute));
    }

    // Current position + the rest of the route, at most ~250 points.
    hidden function supportPoints() as Array {
        var out = [{"latitude" => md.lat, "longitude" => md.lon}];
        var n = route.lat.size();
        var from = seg + 1;
        var stepN = ((n - from) / 250) + 1;
        for (var i = from; i < n; i += stepN) {
            out.add({"latitude" => route.lat[i], "longitude" => route.lon[i]});
        }
        if (n > 0 && (n - 1 - from) % stepN != 0) {
            out.add({"latitude" => route.lat[n - 1], "longitude" => route.lon[n - 1]});
        }
        return out;
    }

    function onRoute(code as Lang.Number, data as Lang.Dictionary or Lang.String or Null) as Void {
        busy = false;
        if (dest == null) { return; }
        if (code != 200 || !(data instanceof Lang.Dictionary)) {
            if (refreshReq) {                    // keep the current route, try again later
                if (code == 400) { noPost = true; }
                return;
            }
            md.status = Tom.errText(code);
            if (route == null) { md.navState = 2; }
            WatchUi.requestUpdate();
            return;
        }
        if (routeA) { onAmapRoute(data); return; }
        var rs = data["routes"];
        if (!(rs instanceof Lang.Array) || rs.size() == 0) {
            if (!refreshReq) { md.status = "Keine Route gefunden"; WatchUi.requestUpdate(); }
            return;
        }
        var m0 = Tom.meta(rs[0]);
        var m1 = (refreshReq && rs.size() > 1) ? Tom.meta(rs[1]) : null;
        data = null;
        rs = null;
        if (m1 != null && (m0["time"] - m1["time"]) >= 120) {
            // faster alternative: decode it, then offer it (current route keeps running)
            queued = [m0, m1];
        } else {
            queued = [m0, null];
        }
        nextDecode();
    }

    // AMap answer: one best route from the current position. On a traffic check it either
    // silently replaces the current route (same way, new traffic/ETA) or is offered if it
    // is a different way that saves at least 2 minutes.
    hidden function onAmapRoute(data) {
        if (Amap.failed(data)) {
            if (!refreshReq) {
                md.status = Amap.errText(data);
                if (route == null) { md.navState = 2; }
                WatchUi.requestUpdate();
            }
            return;
        }
        var rt = data["route"];
        var ps = (rt instanceof Lang.Dictionary) ? rt["paths"] : null;
        if (!(ps instanceof Lang.Array) || ps.size() == 0) {
            if (!refreshReq) { md.status = "Keine Route gefunden"; WatchUi.requestUpdate(); }
            return;
        }
        var m0 = Amap.meta(ps[0]);
        data = null;
        ps = null;
        rt = null;
        queued = [m0, null];
        if (refreshReq && route != null) {
            var save = remainingTime() - m0["time"];
            var remLen = remainingLen();
            var diff = (m0["len"] - remLen).abs();
            if (save >= 120 && diff > remLen * 0.03) { queued = [null, m0]; }
        }
        nextDecode();
    }

    hidden function remainingLen() as Float {
        if (route == null || route.cum.size() == 0) { return 0.0; }
        var total = route.cum[route.cum.size() - 1];
        var de = total - along;
        return de < 0 ? 0.0 : de;
    }

    hidden function remainingTime() as Number {
        if (route == null || route.cum.size() == 0) { return 0; }
        var total = route.cum[route.cum.size() - 1];
        return (total > 0) ? (route.time * remainingLen() / total).toNumber() : route.time;
    }

    hidden function nextDecode() {
        if (queued == null) { return; }
        var m = queued[0];
        if (m == null) {
            m = queued[1];
            queued = null;
            if (m == null) { return; }
            decoder = (m["amap"] != null) ? new AmapDecoder(m, method(:onAlt)) : new Decoder(m, method(:onAlt));
            return;
        }
        queued[0] = null;
        decoder = (m["amap"] != null) ? new AmapDecoder(m, method(:onMain)) : new Decoder(m, method(:onMain));
    }

    function onMain(r as Route) as Void {
        decoder = null;
        if (dest == null) { return; }
        if (r.lat.size() < 2) {
            queued = null;
            if (route == null) { md.status = "Route unvollständig"; WatchUi.requestUpdate(); }
            return;
        }
        var wasRefresh = refreshReq && route != null;
        adopt(r, wasRefresh);
        nextDecode();
    }

    function onAlt(r as Route) as Void {
        decoder = null;
        if (dest == null || route == null) { return; }
        var save = remainingTime() - r.time;
        if (save >= 120) {
            offer = [r, save];
            offerAt = System.getTimer();
            md.buzz(false);
            WatchUi.requestUpdate();
        }
    }

    // keepTime: refresh of the same route - only traffic/ETA change.
    hidden function adopt(r as Route, keepTime as Boolean) {
        route = r;
        routeGen++;
        seg = 0;
        along = 0.0;
        curStep = 0;
        off = 0;
        md.navState = 1;
        md.status = "";
        match();
        update();
        WatchUi.requestUpdate();
    }

    function acceptOffer() {
        if (offer == null) { return; }
        var r = offer[0];
        offer = null;
        adopt(r, false);
    }

    function declineOffer() { offer = null; }

    // ------------------------------------------------------------ GPS

    function onPosition() {
        if (pendingStart) { tryStart(); }
        if (route == null) { return; }
        match();
        update();
    }

    // Snap the position onto the route near the last matched segment.
    hidden function match() {
        var n = route.lat.size();
        if (n < 2) { return; }
        var lat0 = md.lat;
        var lon0 = md.lon;
        var kx = Math.cos(Math.toRadians(lat0)) * 111320.0;
        var ky = 110540.0;
        var best = -1;
        var bestD = 1.0e12;
        var bestT = 0.0;
        var a = seg - 3;
        if (a < 0) { a = 0; }
        var b = seg + 120;
        if (b > n - 2) { b = n - 2; }
        for (var i = a; i <= b; i++) {
            var x1 = (route.lon[i] - lon0) * kx;
            var y1 = (route.lat[i] - lat0) * ky;
            var x2 = (route.lon[i + 1] - lon0) * kx;
            var y2 = (route.lat[i + 1] - lat0) * ky;
            var dx = x2 - x1;
            var dy = y2 - y1;
            var l2 = dx * dx + dy * dy;
            var t = 0.0;
            if (l2 > 0.01) {
                t = -(x1 * dx + y1 * dy) / l2;
                if (t < 0.0) { t = 0.0; } else if (t > 1.0) { t = 1.0; }
            }
            var px = x1 + t * dx;
            var py = y1 + t * dy;
            var d = px * px + py * py;
            if (d < bestD) { bestD = d; best = i; bestT = t; }
        }
        if (best < 0) { return; }
        var dist = Math.sqrt(bestD);
        var thr = md.accuracy * 1.5;
        if (thr < 40.0) { thr = 40.0; }
        if (dist > thr) {
            if (md.approx) { return; }      // rough indoor position: don't re-route on it
            off++;
            if (off >= 3 && !busy && System.getTimer() - lastReroute > REROUTE_GAP_MS) {
                md.navState = 2;
                offer = null;
                request(false);
            }
            return;
        }
        off = 0;
        if (md.navState == 2 && route != null && !busy) { md.navState = 1; }
        seg = best;
        along = route.cum[best] + bestT * (route.cum[best + 1] - route.cum[best]);
    }

    // Push the next maneuver, distances and ETA into the model.
    hidden function update() {
        var st = route.steps;
        while (curStep < st.size() && route.cum[st[curStep][0]] < along + 8.0) { curStep++; }
        var total = route.cum[route.cum.size() - 1];
        var de = total - along;
        if (de < 0) { de = 0.0; }
        if (curStep >= st.size() || de < 25.0) {
            if (md.navState != 3) {
                md.navState = 3;
                md.m = Icons.M_DEST;
                md.street = dest[0];
                md.buzz(true);
            }
            md.dist = 0;
            md.de = 0;
            md.te = 0;
            return;
        }
        var s = st[curStep];
        md.m = s[1];
        md.sd = s[2];
        md.rx = s[3];
        md.ra = s[4];
        md.rs = s[5];
        md.cw = s[6];
        md.street = (s[1] == Icons.M_DEST) ? dest[0] : s[7];
        md.lanes = (s[8] == null) ? [] : s[8];
        md.dist = (route.cum[s[0]] - along).toNumber();
        md.de = de.toNumber();
        md.te = (total > 0) ? (route.time * de / total).toNumber() : 0;
        md.traffic = trafficLevel();
        md.checkVibe();
    }

    // 0 free .. 3 heavy, from the delay of the remaining route.
    hidden function trafficLevel() as Number {
        var mag = 0;
        for (var i = 0; i < route.jams.size(); i++) {
            var j = route.jams[i];
            if (j[1] >= seg && j[2] > mag) { mag = j[2]; }
        }
        if (route.time > 0) {
            var q = route.delay.toFloat() / route.time;
            if (q > 0.25) { return 3; }
            if (q > 0.10) { return mag >= 2 ? 3 : 2; }
        }
        if (mag >= 3) { return 2; }
        return (mag >= 1) ? 1 : 0;
    }

    // ------------------------------------------------------------ timer (1 s)

    function tick() {
        var now = System.getTimer();
        if (offer != null && now - offerAt > OFFER_MS) { offer = null; }
        if (pendingStart) { tryStart(); }
        if (md.sim && route != null && md.navState == 1 && decoder == null) { simStep(); }
        if (route != null && !md.walk && md.navState != 3 && !busy && decoder == null && now - lastRefresh > REFRESH_MS) {
            request(true);
        }
    }

    // Is a map point in a traffic jam? (for the red/orange route line)
    // Route points `step`, 2*`step` ... metres ahead (for loading map tiles in advance).
    function ahead(step as Float, count as Number) as Array {
        var out = [];
        if (route == null || md.navState != 1) { return out; }
        var n = route.lat.size();
        var i = seg;
        for (var c = 1; c <= count; c++) {
            var s = along + step * c;
            while (i < n - 1 && route.cum[i] < s) { i++; }
            out.add([route.lat[i], route.lon[i]]);
            if (i >= n - 1) { break; }
        }
        return out;
    }

    function jamAt(i as Number) as Number {
        for (var k = 0; k < route.jams.size(); k++) {
            var j = route.jams[k];
            if (i >= j[0] && i < j[1]) { return j[2]; }
        }
        return -1;
    }
}
