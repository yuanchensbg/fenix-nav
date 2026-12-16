import Toybox.Activity;
import Toybox.Attention;
import Toybox.Lang;
import Toybox.Math;
import Toybox.Position;
import Toybox.Sensor;
import Toybox.System;
import Toybox.WatchUi;

// Everything the screens show. Filled by Guide (real navigation) or by the built-in demo.
class NavModel {
    var active = false;     // guidance running
    var demo = false;
    var status = "";        // short info line ("GPS wird gesucht ...", errors)

    var m = 0;              // maneuver base code
    var sd = 0;             // side 0 right / 1 left
    var rx = 0;             // roundabout exit number
    var ra = 0;             // roundabout exit direction
    var rs = 0;             // roundabout exit side
    var cw = 0;             // clockwise roundabout
    var dist = 0;           // metres to maneuver
    var street = "";
    var lanes = [];
    var te = 0;             // seconds to destination
    var de = 0;             // metres to destination
    var traffic = 0;        // 0..3
    var navState = 0;       // 1 guiding, 2 calculating / rerouting, 3 arrived

    // GPS
    var hasFix = false;
    var lat = 0.0;
    var lon = 0.0;
    var speed = 0.0;        // m/s
    var heading = -1.0;     // GPS course in degrees, -1 = unknown
    var accuracy = 50.0;    // metres
    var approx = false;     // only a rough / last known position (indoors)
    var fixAt = 0;          // time of the last real fix
    var sim = false;        // demo drive on a real route (GPS ignored)

    // map
    var mode = 0;           // 0 = turn view, 1 = map view
    var headUp = true;
    var tilt = false;       // slanted "3D" map
    var zoomOfs = 0;        // manual zoom on top of the speed-based zoom
    var zoomShownAt = 0;

    hidden var lastKey = "";
    hidden var lastDist = 999999;
    hidden var demoStep = 0;
    hidden var demoTicks = 0;

    function initialize() {}

    // ---------------------------------------------------------------- GPS
    // Takes every position the watch has: real fixes, and indoors also the last
    // known / weak position (shown as "Standort ungefähr") so routing can start.
    function onPosition(info as Position.Info) {
        if (info == null || info.position == null) { return; }
        var q = info.accuracy;
        if (q == null || q == Position.QUALITY_NOT_AVAILABLE) { return; }
        var rough = (q == Position.QUALITY_LAST_KNOWN);
        // a fresh real fix beats a rough one
        if (rough && hasFix && !approx && System.getTimer() - fixAt < 15000) { return; }
        var d = info.position.toDegrees();
        var la = d[0].toFloat();
        var lo = d[1].toFloat();
        if (la == 0.0 && lo == 0.0) { return; }
        lat = la;
        lon = lo;
        hasFix = true;
        approx = rough;
        if (!rough) {
            fixAt = System.getTimer();
            if (info.speed != null) { speed = info.speed; }
            if (info.heading != null && speed > 1.5) {
                var h = Math.toDegrees(info.heading);
                heading = h < 0 ? h + 360 : h;
            }
        }
        accuracy = rough ? 150.0 : ((q == Position.QUALITY_GOOD) ? 10.0 : (q == Position.QUALITY_USABLE ? 25.0 : 60.0));
    }

    // Zoom level: closer when slow, wider on the motorway; UP/DOWN shift it.
    function zoom() as Number {
        var z = walk ? 18 : 17;
        if (walk) {}
        else if (speed > 25.0) { z = 15; }
        else if (speed > 14.0) { z = 16; }
        z += zoomOfs;
        if (z < 10) { z = 10; }
        if (z > 19) { z = 19; }
        return z;
    }

    function zoomBy(d) {
        zoomOfs += d;
        if (zoomOfs > 3) { zoomOfs = 3; }
        if (zoomOfs < -6) { zoomOfs = -6; }
        zoomShownAt = System.getTimer();
    }

    // Car or on foot (chosen at start).
    var walk = false;

    function setWalk(w as Boolean) {
        walk = w;
        smooth = -1.0;
    }

    // Map rotation:
    //   car     = direction of travel from GPS (keeps the last direction while standing, never the watch compass)
    //   on foot = the watch compass (where the watch points)
    function headingDeg() {
        if (!walk || demo || sim) { return heading >= 0 ? heading : 0.0; }
        var now = System.getTimer();
        if (now - smoothAt < 60 && smooth >= 0) { return smooth; }   // once per frame
        smoothAt = now;
        var c = compass();
        if (c < 0) { return smooth >= 0 ? smooth : (heading >= 0 ? heading : 0.0); }
        if (smooth < 0) { smooth = c; return c; }
        // gentle low-pass, the short way round 0/360
        var d = c - smooth;
        if (d > 180.0) { d -= 360.0; } else if (d < -180.0) { d += 360.0; }
        smooth += d * 0.4;
        if (smooth < 0.0) { smooth += 360.0; } else if (smooth >= 360.0) { smooth -= 360.0; }
        return smooth;
    }

    // Magnetic compass of the watch in degrees, -1 = not available.
    hidden function compass() as Float {
        if (Toybox has :Sensor) {
            var si = Sensor.getInfo();
            if (si != null && (si has :heading) && si.heading != null) {
                var d = Math.toDegrees(si.heading).toFloat();
                return d < 0 ? d + 360.0 : d;
            }
        }
        var info = Activity.getActivityInfo();
        if (info != null && info.currentHeading != null) {
            var d = Math.toDegrees(info.currentHeading).toFloat();
            return d < 0 ? d + 360.0 : d;
        }
        return -1.0;
    }

    hidden var smooth = -1.0;
    hidden var smoothAt = 0;

    // ---------------------------------------------------------------- vibration
    function checkVibe() {
        var key = m.toString() + "|" + street + "|" + rx.toString();
        if (!key.equals(lastKey)) {
            lastKey = key;
            lastDist = 999999;
        }
        var thr;
        if (speed < 3.0) { thr = [40]; }                 // walking
        else if (speed > 22.0) { thr = [1000, 300, 80]; } // motorway
        else { thr = [200, 50]; }                         // city
        for (var i = 0; i < thr.size(); i++) {
            if (lastDist > thr[i] && dist <= thr[i]) {
                buzz(i == thr.size() - 1);
                break;
            }
        }
        lastDist = dist;
    }

    function buzz(strong) {
        if (Attention has :vibrate) {
            if (strong) {
                Attention.vibrate([new Attention.VibeProfile(100, 500)]);
            } else {
                Attention.vibrate([new Attention.VibeProfile(70, 150),
                                   new Attention.VibeProfile(0, 120),
                                   new Attention.VibeProfile(70, 150)]);
            }
        }
        // Wake the display before a turn (AMOLED screens time out).
        if (Attention has :backlight) {
            try { Attention.backlight(true); } catch (e) {}
        }
    }

    // ---------------------------------------------------------------- demo
    hidden function demoData() {
        return [
            {"m" => 6,  "sd" => 0, "s" => "A2 Richtung Graz", "ln" => ["a", "a", "B", "B"], "tr" => 0},
            {"m" => 7,  "sd" => 0, "s" => "Ausfahrt 7 Wien-Favoriten", "ln" => ["s", "s", "sB"], "tr" => 0},
            {"m" => 10, "ra" => 1, "rs" => 0, "rx" => 2, "s" => "Triester Straße", "ln" => [], "tr" => 2},
            {"m" => 2,  "sd" => 1, "s" => "Landstraßer Hauptstraße", "ln" => ["L", "s", "s", "r"], "tr" => 2},
            {"m" => 10, "ra" => 2, "rs" => 1, "rx" => 3, "s" => "Ringstraße", "ln" => [], "tr" => 1},
            {"m" => 6,  "sd" => 1, "s" => "Linker Weg Richtung Naschmarkt", "ln" => [], "tr" => 0},
            {"m" => 11, "s" => "Naschmarkt, Wien", "ln" => [], "tr" => 0}
        ];
    }

    hidden function loadDemoStep() {
        var all = demoData();
        var s = all[demoStep];
        m = s["m"];
        sd = s["sd"] == null ? 0 : s["sd"];
        rx = s["rx"] == null ? 0 : s["rx"];
        ra = s["ra"] == null ? 0 : s["ra"];
        rs = s["rs"] == null ? 0 : s["rs"];
        cw = 0;
        street = s["s"];
        lanes = s["ln"];
        traffic = s["tr"];
        dist = 600;
        de = (all.size() - demoStep) * 600;
    }

    function startDemo() {
        demo = true;
        active = true;
        navState = 1;
        status = "";
        demoStep = 0;
        demoTicks = 0;
        speed = 18.0;
        heading = 0.0;
        loadDemoStep();
        checkVibe();
    }

    function stopDemo() {
        demo = false;
        active = false;
        navState = 0;
    }

    // Called once per second by the app timer.
    function tick() {
        if (!demo) { return; }
        if (navState == 3) {
            demoTicks++;
            if (demoTicks > 6) { stopDemo(); }
            return;
        }
        dist -= 30;
        de -= 30;
        heading = (heading + 4.0).toNumber() % 360;
        if (dist <= 0) {
            demoStep++;
            if (demoStep >= demoData().size()) {
                navState = 3;
                dist = 0;
                de = 0;
                te = 0;
                buzz(true);
                return;
            }
            loadDemoStep();
        }
        te = de / 14 + (traffic >= 2 ? 360 : 0);
        checkVibe();
    }
}
