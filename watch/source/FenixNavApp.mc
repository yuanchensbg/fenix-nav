import Toybox.Application;
import Toybox.Lang;
import Toybox.Position;
import Toybox.Timer;
import Toybox.WatchUi;

// Stand-alone navigation: GPS on the watch, routes/traffic/map from TomTom
// through the internet of the phone (Garmin Connect app).
class FenixNavApp extends Application.AppBase {
    var model;
    var guide;
    var tiles;
    hidden var timer;
    hidden var ticks = 0;
    hidden var quarter = 0;

    function initialize() {
        AppBase.initialize();
        model = new NavModel();
        guide = new Guide(model);
        tiles = new MapTiles();
    }

    function onStart(state) {
        var t = Application.Storage.getValue("maptype");
        if (t instanceof Lang.Number) { tiles.type = t; }
        var tl = Application.Storage.getValue("tilt");
        if (tl instanceof Lang.Boolean) { model.tilt = tl; }
        // last known position at once (indoors), then all satellite systems, dual-frequency if possible
        model.onPosition(Position.getInfo());
        var opt = {:acquisitionType => Position.LOCATION_CONTINUOUS};
        if (Position has :hasConfigurationSupport) {
            if ((Position has :CONFIGURATION_GPS_GLONASS_GALILEO_BEIDOU_L1_L5)
                    && Position.hasConfigurationSupport(Position.CONFIGURATION_GPS_GLONASS_GALILEO_BEIDOU_L1_L5)) {
                opt[:configuration] = Position.CONFIGURATION_GPS_GLONASS_GALILEO_BEIDOU_L1_L5;
            } else if ((Position has :CONFIGURATION_GPS_GLONASS_GALILEO_BEIDOU_L1)
                    && Position.hasConfigurationSupport(Position.CONFIGURATION_GPS_GLONASS_GALILEO_BEIDOU_L1)) {
                opt[:configuration] = Position.CONFIGURATION_GPS_GLONASS_GALILEO_BEIDOU_L1;
            }
        }
        try {
            Position.enableLocationEvents(opt, method(:onPos));
        } catch (e) {
            Position.enableLocationEvents(Position.LOCATION_CONTINUOUS, method(:onPos));
        }
        timer = new Timer.Timer();
        timer.start(method(:onTick), 250, true);
        if (AUTO_DEMO) { model.startDemo(); }
    }

    function onStop(state) {
        if (timer != null) { timer.stop(); }
        Position.enableLocationEvents(Position.LOCATION_DISABLE, method(:onPos));
    }

    function onPos(info as Position.Info) as Void {
        if (model.sim) { return; }      // demo drive moves the position itself
        model.onPosition(info);
        guide.onPosition();
        WatchUi.requestUpdate();
    }

    // 4x per second: redraw the map so it follows the compass while standing;
    // everything else runs once per second.
    function onTick() as Void {
        quarter++;
        if (quarter % 4 != 0) {
            if (model.mode == 1 && model.headUp && model.walk) { WatchUi.requestUpdate(); }
            return;
        }
        model.tick();
        guide.tick();
        ticks++;
        if (AUTO_DEMO && ticks % 8 == 0 && model.active) { model.mode = 1 - model.mode; }
        WatchUi.requestUpdate();
    }

    // New destination typed in the Connect IQ app on the phone -> navigate right away.
    function onSettingsChanged() as Void {
        var d = Application.Properties.getValue("dest");
        var s = (d == null) ? "" : d.toString();
        var last = Application.Storage.getValue("lastDest");
        if (s.length() > 0 && !s.equals(last)) {
            Application.Storage.setValue("lastDest", s);
            if (model.demo) { model.stopDemo(); }
            model.mode = 0;
            guide.startQuery(s);
        }
        WatchUi.requestUpdate();
    }

    // First question on every start: car or on foot (last choice is pre-selected).
    function getInitialView() {
        if (AUTO_DEMO) { return [new NavView(model, guide, tiles), new NavDelegate(model, guide, tiles)]; }
        var w = Application.Storage.getValue("walk");
        var menu = new WatchUi.Menu2({:title => Txt.t(Rez.Strings.ModeTitle), :focus => (w == true) ? 1 : 0});
        menu.addItem(new WatchUi.MenuItem(Txt.t(Rez.Strings.ModeCar), Txt.t(Rez.Strings.ModeCarSub), :car, null));
        menu.addItem(new WatchUi.MenuItem(Txt.t(Rez.Strings.ModeWalk), Txt.t(Rez.Strings.ModeWalkSub), :walk, null));
        return [menu, new TravelDelegate(self)];
    }

    function begin(walk as Boolean) {
        model.setWalk(walk);
        Application.Storage.setValue("walk", walk);
        WatchUi.switchToView(new NavView(model, guide, tiles), new NavDelegate(model, guide, tiles), WatchUi.SLIDE_IMMEDIATE);
    }
}

class TravelDelegate extends WatchUi.Menu2InputDelegate {
    hidden var app;
    function initialize(a) { Menu2InputDelegate.initialize(); app = a; }
    function onSelect(item) { app.begin(item.getId() == :walk); }
}
