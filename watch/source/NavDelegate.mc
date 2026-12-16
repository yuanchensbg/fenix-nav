import Toybox.Application;
import Toybox.Lang;
import Toybox.WatchUi;

// Buttons:
//   START   menu (or: accept the faster route that is offered)
//   BACK    map -> turn view, decline an offer, otherwise leave the app
//   UP/DOWN turn view: open the map | map: zoom in / out
//   tap     switch turn view / map
class NavDelegate extends WatchUi.BehaviorDelegate {
    hidden var md;
    hidden var gd;
    hidden var tiles;

    function initialize(model, guide, mapTiles) {
        BehaviorDelegate.initialize();
        md = model;
        gd = guide;
        tiles = mapTiles;
    }

    function onPreviousPage() { return page(1); }   // UP
    function onNextPage() { return page(-1); }      // DOWN

    hidden function page(dir) {
        if (md.mode == 1) { md.zoomBy(dir); }
        else { md.mode = 1; }
        WatchUi.requestUpdate();
        return true;
    }

    function onTap(evt) {
        md.mode = 1 - md.mode;
        WatchUi.requestUpdate();
        return true;
    }

    function onBack() {
        if (gd.offer != null) { gd.declineOffer(); WatchUi.requestUpdate(); return true; }
        if (md.mode == 1) { md.mode = 0; WatchUi.requestUpdate(); return true; }
        if (md.active && !md.demo && gd.route == null) { gd.stop(); md.sim = false; WatchUi.requestUpdate(); return true; }
        return false;
    }

    function onSelect() {
        if (gd.offer != null) { gd.acceptOffer(); WatchUi.requestUpdate(); return true; }
        return openMenu();
    }

    function onMenu() { return openMenu(); }

    hidden function typeName() {
        if (tiles.type == 1) { return Txt.t(Rez.Strings.MapDark); }
        if (tiles.type == 2) { return Txt.t(Rez.Strings.MapSat); }
        return Txt.t(Rez.Strings.MapLight);
    }

    hidden function openMenu() {
        var menu = new WatchUi.Menu2({:title => Txt.t(Rez.Strings.Menu)});
        if (md.active && !md.demo) {
            menu.addItem(new WatchUi.MenuItem(Txt.t(Rez.Strings.StopNav), md.street, :stop, null));
        }
        if (!md.active || md.demo) {
            // destinations: from the phone settings, favourites, recent
            var d = Application.Properties.getValue("dest");
            if (d != null && d.toString().length() > 0) {
                menu.addItem(new WatchUi.MenuItem(d.toString(), Txt.t(Rez.Strings.FromPhone), ["q", d.toString()], null));
            }
            for (var i = 1; i <= 6; i++) {
                var f = Application.Properties.getValue("fav" + i.toString());
                if (f == null) { continue; }
                var s = f.toString();
                if (s.length() == 0) { continue; }
                var name = s;
                var q = s;
                var eq = s.find("=");
                if (eq != null) {
                    name = trim(s.substring(0, eq));
                    q = trim(s.substring(eq + 1, s.length()));
                }
                menu.addItem(new WatchUi.MenuItem(name, Txt.t(Rez.Strings.FavSub), ["q", q], null));
            }
            var rec = Application.Storage.getValue("recent");
            if (rec instanceof Lang.Array) {
                for (var i = 0; i < (rec as Lang.Array).size(); i++) {
                    var e = (rec as Lang.Array)[i] as Lang.Array;
                    menu.addItem(new WatchUi.MenuItem(e[0].toString(), Txt.t(Rez.Strings.Recent), ["p", e], null));
                }
            }
            if (WatchUi has :TextPicker) {
                menu.addItem(new WatchUi.MenuItem(Txt.t(Rez.Strings.TypeAddr), null, :type, null));
            }
        }
        menu.addItem(new WatchUi.MenuItem(Txt.t(md.mode == 1 ? Rez.Strings.ShowTurn : Rez.Strings.ShowMap), null, :view, null));
        menu.addItem(new WatchUi.MenuItem(Txt.t(Rez.Strings.Travel), Txt.t(md.walk ? Rez.Strings.ModeWalk : Rez.Strings.ModeCar), :travel, null));
        menu.addItem(new WatchUi.MenuItem(Txt.t(Rez.Strings.MapType), typeName(), :maptype, null));
        menu.addItem(new WatchUi.MenuItem(Txt.t(Rez.Strings.Tilt), Txt.t(md.tilt ? Rez.Strings.On : Rez.Strings.Off), :tilt, null));
        menu.addItem(new WatchUi.MenuItem(Txt.t(Rez.Strings.Orient),
            Txt.t(md.headUp ? Rez.Strings.OrientHead : Rez.Strings.OrientNorth), :orient, null));
        if (md.demo) {
            menu.addItem(new WatchUi.MenuItem(Txt.t(Rez.Strings.DemoStop), null, :demo, null));
        } else if (!md.active) {
            menu.addItem(new WatchUi.MenuItem(Txt.t(Rez.Strings.SimDemo), Txt.t(Rez.Strings.SimDemoSub), :sim, null));
            menu.addItem(new WatchUi.MenuItem(Txt.t(Rez.Strings.SimChina), Txt.t(Rez.Strings.SimChinaSub), :simcn, null));
            menu.addItem(new WatchUi.MenuItem(Txt.t(Rez.Strings.Demo), Txt.t(Rez.Strings.DemoSub), :demo, null));
        }
        WatchUi.pushView(menu, new NavMenuDelegate(md, gd, tiles), WatchUi.SLIDE_UP);
        return true;
    }

    hidden function trim(s as String) as String {
        while (s.length() > 0 && s.substring(0, 1).equals(" ")) { s = s.substring(1, s.length()); }
        while (s.length() > 0 && s.substring(s.length() - 1, s.length()).equals(" ")) { s = s.substring(0, s.length() - 1); }
        return s;
    }
}

class NavMenuDelegate extends WatchUi.Menu2InputDelegate {
    hidden var md;
    hidden var gd;
    hidden var tiles;

    function initialize(model, guide, mapTiles) {
        Menu2InputDelegate.initialize();
        md = model;
        gd = guide;
        tiles = mapTiles;
    }

    function onSelect(item) {
        var id = item.getId();
        if (id == :view) {
            md.mode = 1 - md.mode;
        } else if (id == :maptype) {
            tiles.type = (tiles.type + 1) % 3;
            tiles.clear();
            Application.Storage.setValue("maptype", tiles.type);
            item.setSubLabel(tiles.type == 1 ? Txt.t(Rez.Strings.MapDark) : (tiles.type == 2 ? Txt.t(Rez.Strings.MapSat) : Txt.t(Rez.Strings.MapLight)));
            WatchUi.requestUpdate();
            return;                       // stay in the menu, select again to cycle
        } else if (id == :travel) {
            md.setWalk(!md.walk);
            Application.Storage.setValue("walk", md.walk);
            item.setSubLabel(Txt.t(md.walk ? Rez.Strings.ModeWalk : Rez.Strings.ModeCar));
            var d = gd.dest;
            if (md.active && !md.demo && !md.sim && d != null) { gd.start(d[0], d[1], d[2]); }   // new route for the new mode
            WatchUi.requestUpdate();
            return;                       // stay in the menu
        } else if (id == :tilt) {
            md.tilt = !md.tilt;
            Application.Storage.setValue("tilt", md.tilt);
        } else if (id == :orient) {
            md.headUp = !md.headUp;
        } else if (id == :demo) {
            if (md.demo) { md.stopDemo(); } else { gd.stop(); md.startDemo(); }
        } else if (id == :sim || id == :simcn) {
            md.mode = 1;                  // start on the map
            tiles.clear();
            gd.startSim(id == :simcn);
        } else if (id == :stop) {
            gd.stop();
            md.sim = false;
            md.mode = 0;
        } else if (id == :type) {
            WatchUi.popView(WatchUi.SLIDE_DOWN);
            WatchUi.pushView(new WatchUi.TextPicker(""), new AddrPickerDelegate(gd, md), WatchUi.SLIDE_UP);
            return;
        } else if (id instanceof Lang.Array) {
            if (md.demo) { md.stopDemo(); }
            md.mode = 0;
            if (id[0].equals("q")) { gd.startQuery(id[1]); }
            else { var p = id[1]; gd.start(p[0], p[1], p[2]); }
        }
        WatchUi.popView(WatchUi.SLIDE_DOWN);
        WatchUi.requestUpdate();
    }
}

class AddrPickerDelegate extends WatchUi.TextPickerDelegate {
    hidden var gd;
    hidden var md;

    function initialize(guide, model) {
        TextPickerDelegate.initialize();
        gd = guide;
        md = model;
    }

    function onTextEntered(text, changed) {
        if (text != null && text.length() > 0) {
            if (md.demo) { md.stopDemo(); }
            md.mode = 0;
            gd.startQuery(text);
        }
        return true;
    }

    function onCancel() { return true; }
}
