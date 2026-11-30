import Toybox.Lang;
import Toybox.System;
import Toybox.WatchUi;

// Buttons on a gauge (fenix 7):
//   UP / DOWN       - switch display: RSX -> IS300 -> IS F -> GT-R -> Digital
//                     (Digital only while m/s or km/min is selected)
//   START           - settings menu (units, display, reset max)
//   hold UP (MENU)  - same menu
//   BACK            - back to the home screen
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
        openSettingsMenu(_model);
        return true;
    }

    function onMenu() as Boolean {
        openSettingsMenu(_model);
        return true;
    }

    // Back to the home screen (the app keeps running, GPS stays on).
    function onBack() as Boolean {
        WatchUi.popView(WatchUi.SLIDE_RIGHT);
        return true;
    }
}

// Settings menu, shared by the home screen and the gauges.
function openSettingsMenu(model as SpeedModel) as Void {
    var menu = new WatchUi.Menu2({ :title => "Speedo" });
    menu.addItem(new WatchUi.MenuItem("Units", model.unitMenuLabel(), :units, null));
    menu.addItem(new WatchUi.MenuItem("Display", model.faceMenuLabel(), :face, null));
    menu.addItem(new WatchUi.MenuItem("Reset max speed", null, :reset, null));
    WatchUi.pushView(menu, new SpeedoMenuDelegate(model, menu), WatchUi.SLIDE_UP);
}

// Asks "Exit Speedo?" before closing, so a stray press doesn't quit.
function confirmExit() as Void {
    WatchUi.pushView(
        new WatchUi.Confirmation("Exit Speedo?"),
        new ExitConfirmDelegate(),
        WatchUi.SLIDE_IMMEDIATE
    );
}

class SpeedoMenuDelegate extends WatchUi.Menu2InputDelegate {
    private var _model as SpeedModel;
    private var _menu as WatchUi.Menu2;

    function initialize(model as SpeedModel, menu as WatchUi.Menu2) {
        Menu2InputDelegate.initialize();
        _model = model;
        _menu = menu;
    }

    function onSelect(item as WatchUi.MenuItem) as Void {
        var id = item.getId();
        if (id == :units) {
            _model.cycleUnits(1);
            item.setSubLabel(_model.unitMenuLabel());
            // the display may have switched to Digital
            var faceItem = _menu.getItem(1);
            if (faceItem != null) {
                faceItem.setSubLabel(_model.faceMenuLabel());
            }
        } else if (id == :face) {
            _model.cycleFace(1);
            item.setSubLabel(_model.faceMenuLabel());
        } else if (id == :reset) {
            _model.resetMax();
            WatchUi.popView(WatchUi.SLIDE_DOWN);
        }
        WatchUi.requestUpdate();
    }
}

class ExitConfirmDelegate extends WatchUi.ConfirmationDelegate {
    function initialize() {
        ConfirmationDelegate.initialize();
    }

    function onResponse(response as WatchUi.Confirm) as Boolean {
        if (response == WatchUi.CONFIRM_YES) {
            System.exit();
        }
        return true;
    }
}
