import Toybox.Application;
import Toybox.Communications;
import Toybox.Lang;
import Toybox.Math;

// TomTom web services: place search, routing with live traffic, map tiles.
// All requests go through the Garmin Connect app on the phone (its internet).
module Tom {

    const BASE = "https://api.tomtom.com";

    function key() as String {
        var k = Application.Properties.getValue("apiKey");
        return (k == null) ? "" : k.toString();
    }

    function fmt(v) as String {
        return v.toFloat().format("%.6f");
    }

    // Free-text search (addresses and places such as "Hofer Salzburg"), biased to the current position.
    // typeahead: the last word may be incomplete ("Getreideg 9", "Hofer Salz").
    function searchUrl(q as String, lat, lon) as String {
        var u = BASE + "/search/2/search/" + q + ".json?key=" + key() + "&limit=6&typeahead=true&language=de-DE";
        if (lat != 0.0 || lon != 0.0) { u += "&lat=" + fmt(lat) + "&lon=" + fmt(lon); }
        return Communications.encodeURL(u);
    }

    // Route request URL. headingDeg < 0 = unknown.
    // refresh = the POST variant that re-checks the current route (supportingPoints in the body)
    // and returns faster alternatives only if there are any (alternativeType=betterRoute).
    function routeUrl(fLat, fLon, tLat, tLon, headingDeg, refresh as Boolean, walk as Boolean) as String {
        if (walk) {
            return BASE + "/routing/1/calculateRoute/" + fmt(fLat) + "," + fmt(fLon) + ":" + fmt(tLat) + "," + fmt(tLon)
                + "/json?key=" + key() + "&travelMode=pedestrian&instructionsType=coded&routeRepresentation=encodedPolyline";
        }
        var u = BASE + "/routing/1/calculateRoute/" + fmt(fLat) + "," + fmt(fLon) + ":" + fmt(tLat) + "," + fmt(tLon)
            + "/json?key=" + key()
            + "&traffic=true&travelMode=car&instructionsType=coded"
            + "&sectionType=lanes&sectionType=traffic&routeRepresentation=encodedPolyline";
        if (headingDeg >= 0 && !refresh) { u += "&vehicleHeading=" + headingDeg.toNumber().toString(); }
        if (refresh) { u += "&supportingPointIndexOfOrigin=0&maxAlternatives=1&alternativeType=betterRoute"; }
        return u;
    }

    // Map tile URL. type 0 = map (light), 1 = map (dark), 2 = satellite.
    function tileUrl(type as Number, z as Number, x as Number, y as Number) as String {
        var p = z.toString() + "/" + x.toString() + "/" + y.toString();
        if (type == 2) { return BASE + "/map/1/tile/sat/main/" + p + ".jpg?key=" + key(); }
        var style = (type == 1) ? "night" : "main";
        return BASE + "/map/1/tile/basic/" + style + "/" + p + ".png?key=" + key() + "&tileSize=256&view=Unified";
    }

    // Human-readable reason for a failed request.
    function errText(code as Number) as String {
        if (code == 401 || code == 403) { return "TomTom-Schlüssel ungültig"; }
        if (code == 429) { return "Tageslimit erreicht"; }
        if (code == 400) { return "Route nicht möglich"; }
        if (code == -104 || code == -2 || code == -300 || code == -1001) { return "Keine Verbindung zum iPhone"; }
        if (code == -403 || code == -402) { return "Route zu lang für die Uhr"; }
        return "Fehler " + code.toString();
    }

    // ---------------------------------------------------------------- maneuvers

    // Lane direction name -> lane char of the icon engine (see Icons.laneMan).
    function laneChar(d) as String {
        if (d == null) { return "s"; }
        if (d.equals("SLIGHT_RIGHT")) { return "b"; }
        if (d.equals("RIGHT")) { return "r"; }
        if (d.equals("SHARP_RIGHT")) { return "y"; }
        if (d.equals("RIGHT_U_TURN")) { return "v"; }
        if (d.equals("SLIGHT_LEFT")) { return "a"; }
        if (d.equals("LEFT")) { return "l"; }
        if (d.equals("SHARP_LEFT")) { return "x"; }
        if (d.equals("LEFT_U_TURN")) { return "u"; }
        return "s";
    }

    // One string per lane, recommended direction in upper case (e.g. ["s", "sR", "R"]).
    function lanes(sec) as Array {
        var out = [];
        var ls = sec["lanes"];
        if (!(ls instanceof Lang.Array)) { return out; }
        for (var i = 0; i < ls.size(); i++) {
            var l = ls[i];
            var dirs = l["directions"];
            var fol = l["follow"];
            var s = "";
            if (dirs instanceof Lang.Array) {
                for (var j = 0; j < dirs.size(); j++) {
                    var c = laneChar(dirs[j]);
                    if (fol != null && dirs[j] != null && dirs[j].equals(fol)) { c = c.toUpper(); }
                    s += c;
                }
            }
            if (s.length() == 0) { s = "s"; }
            out.add(s);
        }
        return out;
    }

    // Turn angle (degrees, right positive) -> [maneuver class, side].
    function byAngle(a) as Array {
        var side = (a < 0) ? 1 : 0;
        var x = a.abs();
        if (x < 25) { return [Icons.M_STRAIGHT, side]; }
        if (x < 60) { return [Icons.M_SLIGHT, side]; }
        if (x < 125) { return [Icons.M_TURN, side]; }
        if (x < 165) { return [Icons.M_SHARP, side]; }
        return [Icons.M_UTURN, side];
    }

    // Instruction -> step [pointIndex, m, sd, rx, ra, rs, cw, street, lanes]; null = skip.
    function step(ins) {
        var man = ins["maneuver"];
        if (man == null) { return null; }
        var pi = ins["pointIndex"];
        if (pi == null) { return null; }
        var ang = ins["turnAngleInDecimalDegrees"];
        var a = (ang == null) ? 0.0 : ang.toFloat();
        var right = a >= 0;
        var m = Icons.M_STRAIGHT;
        var sd = 0;
        var rx = 0;
        var ra = 0;
        var rs = 0;
        var cw = 0;

        if (man.equals("DEPART") || man.equals("FOLLOW") || man.equals("WAYPOINT_REACHED")) { return null; }
        if (man.find("ARRIVE") == 0) { m = Icons.M_DEST; }
        else if (man.equals("STRAIGHT")) { m = Icons.M_STRAIGHT; }
        else if (man.equals("KEEP_RIGHT")) { m = Icons.M_FORK; }
        else if (man.equals("KEEP_LEFT")) { m = Icons.M_FORK; sd = 1; }
        else if (man.equals("BEAR_RIGHT")) { m = Icons.M_SLIGHT; }
        else if (man.equals("BEAR_LEFT")) { m = Icons.M_SLIGHT; sd = 1; }
        else if (man.equals("TURN_RIGHT")) { m = Icons.M_TURN; }
        else if (man.equals("TURN_LEFT")) { m = Icons.M_TURN; sd = 1; }
        else if (man.equals("SHARP_RIGHT")) { m = Icons.M_SHARP; }
        else if (man.equals("SHARP_LEFT")) { m = Icons.M_SHARP; sd = 1; }
        else if (man.equals("MAKE_UTURN") || man.equals("TRY_MAKE_UTURN")) {
            m = Icons.M_UTURN;
            sd = "LEFT".equals(ins["drivingSide"]) ? 0 : 1;
        }
        else if (man.equals("MOTORWAY_EXIT_RIGHT")) { m = Icons.M_RAMP_OFF; }
        else if (man.equals("MOTORWAY_EXIT_LEFT")) { m = Icons.M_RAMP_OFF; sd = 1; }
        else if (man.equals("TAKE_EXIT")) { m = Icons.M_RAMP_OFF; sd = right ? 0 : 1; }
        else if (man.find("ENTER_") == 0 || man.equals("ENTRANCE_RAMP")) { m = Icons.M_RAMP_ON; sd = right ? 0 : 1; }
        else if (man.equals("SWITCH_PARALLEL_ROAD") || man.equals("SWITCH_MAIN_ROAD")) { m = Icons.M_FORK; sd = right ? 0 : 1; }
        else if (man.equals("TAKE_FERRY")) { m = Icons.M_FERRY; }
        else if (man.find("ROUNDABOUT") == 0) {
            m = Icons.M_ROUNDABOUT;
            cw = "LEFT".equals(ins["drivingSide"]) ? 1 : 0;
            var n = ins["roundaboutExitNumber"];
            rx = (n == null) ? 0 : n.toNumber();
            if (ang != null) {
                var c = byAngle(a);
                ra = c[0];
                rs = c[1];
            } else if (man.equals("ROUNDABOUT_RIGHT")) { ra = Icons.M_TURN; rs = 0; }
            else if (man.equals("ROUNDABOUT_LEFT")) { ra = Icons.M_TURN; rs = 1; }
            else if (man.equals("ROUNDABOUT_BACK")) { ra = Icons.M_UTURN; rs = 1; }
            else { ra = Icons.M_STRAIGHT; }
        }
        else if (man.find("WAYPOINT") == 0) { return null; }

        // Street text like Google: exits show road number + signpost, otherwise the street name.
        var st = ins["street"];
        var sign = ins["signpostText"];
        var nums = ins["roadNumbers"];
        var num = (nums instanceof Lang.Array && nums.size() > 0) ? nums[0].toString() : "";
        var exitNo = ins["exitNumber"];
        var txt = "";
        if ((m == Icons.M_RAMP_OFF || m == Icons.M_FORK || m == Icons.M_RAMP_ON) && sign != null) {
            txt = (num.length() > 0 ? num + " " : "") + sign.toString();
            if (m == Icons.M_RAMP_OFF && exitNo != null) { txt = "Ausfahrt " + exitNo.toString() + " " + txt; }
        } else if (st != null) {
            txt = st.toString();
            if (num.length() > 0 && txt.find(num) == null) { txt = num + " " + txt; }
        } else if (num.length() > 0) {
            txt = num;
        } else if (sign != null) {
            txt = sign.toString();
        }
        return [pi.toNumber(), m, sd, rx, ra, rs, cw, txt, null];
    }

    // Collects everything except the geometry from one route of the response.
    // Returns {"steps", "jams", "len", "time", "delay", "poly", "prec"}.
    function meta(r) {
        var sum = r["summary"];
        var out = {
            "len" => 0, "time" => 0, "delay" => 0,
            "steps" => [], "jams" => [], "poly" => "", "prec" => 5
        };
        if (sum != null) {
            out["len"] = num(sum, "lengthInMeters");
            out["time"] = num(sum, "travelTimeInSeconds");
            out["delay"] = num(sum, "trafficDelayInSeconds");
        }
        var legs = r["legs"];
        var poly = "";
        if (legs instanceof Lang.Array) {
            for (var i = 0; i < legs.size(); i++) {
                var p = legs[i]["encodedPolyline"];
                if (p != null) { poly = poly + p.toString(); }
                var pr = legs[i]["encodedPolylinePrecision"];
                if (pr != null) { out["prec"] = pr.toNumber(); }
            }
        }
        out["poly"] = poly;

        var steps = [];
        var g = r["guidance"];
        var ins = (g != null) ? g["instructions"] : null;
        if (ins instanceof Lang.Array) {
            for (var i = 0; i < ins.size(); i++) {
                var s = step(ins[i]);
                if (s != null) { steps.add(s); }
            }
        }
        var secs = r["sections"];
        var jams = [];
        if (secs instanceof Lang.Array) {
            for (var i = 0; i < secs.size(); i++) {
                var sec = secs[i];
                var t = sec["sectionType"];
                if (t == null) { continue; }
                var a = num(sec, "startPointIndex");
                var b = num(sec, "endPointIndex");
                if (t.equals("LANES")) {
                    // attach the lane picture to the maneuver at the end of the lane section
                    for (var k = 0; k < steps.size(); k++) {
                        var p = steps[k][0];
                        if (p >= a && p <= b + 3) {
                            if (steps[k][8] == null) { steps[k][8] = lanes(sec); }
                            break;
                        }
                    }
                } else if (t.equals("TRAFFIC")) {
                    var mag = num(sec, "magnitudeOfDelay");
                    jams.add([a, b, mag, num(sec, "delayInSeconds")]);
                }
            }
        }
        out["steps"] = steps;
        out["jams"] = jams;
        return out;
    }

    function num(d, k) as Number {
        var v = d[k];
        return (v == null) ? 0 : v.toNumber();
    }
}
