import Toybox.Lang;
import Toybox.WatchUi;

// Buttons (fenix 7):
//   UP / DOWN       - switch display: Red Sport -> Chrono -> Digital
//   START           - settings menu (digital units, display, reset max)
//   hold UP (MENU)  - same menu
//   BACK            - exit (GPS turns off)
class SpeedoDelegate extends WatchUi.BehaviorDelegate {
    private var _model as SpeedModel;

    function initialize(model as SpeedModel) {
        BehaviorDelegate.initialize();
        _model = model;
    }

    function onNextPage() as Boolean {
        _model.cycleFace(1);
        WatchUi.requestUpdate();
        return true;
    }

    function onPreviousPage() as Boolean {
        _model.cycleFace(-1);
        WatchUi.requestUpdate();
        return true;
    }

    function onSelect() as Boolean {
        openMenu();
        return true;
    }

    function onMenu() as Boolean {
        openMenu();
        return true;
    }

    private function openMenu() as Void {
        var menu = new WatchUi.Menu2({ :title => "Speedo" });
        menu.addItem(new WatchUi.MenuItem("Digital units", _model.unitLabel(), :units, null));
        menu.addItem(new WatchUi.MenuItem("Display", _model.faceName(), :face, null));
        menu.addItem(new WatchUi.MenuItem("Reset max speed", null, :reset, null));
        WatchUi.pushView(menu, new SpeedoMenuDelegate(_model), WatchUi.SLIDE_UP);
    }
}

class SpeedoMenuDelegate extends WatchUi.Menu2InputDelegate {
    private var _model as SpeedModel;

    function initialize(model as SpeedModel) {
        Menu2InputDelegate.initialize();
        _model = model;
    }

    function onSelect(item as WatchUi.MenuItem) as Void {
        var id = item.getId();
        if (id == :units) {
            _model.cycleUnits(1);
            item.setSubLabel(_model.unitLabel());
        } else if (id == :face) {
            _model.cycleFace(1);
            item.setSubLabel(_model.faceName());
        } else if (id == :reset) {
            _model.resetMax();
            WatchUi.popView(WatchUi.SLIDE_DOWN);
        }
        WatchUi.requestUpdate();
    }
}
