import Toybox.Lang;
import Toybox.WatchUi;

// Buttons (fenix 7):
//   UP / DOWN  - switch units (mph -> km/h -> knots)
//   START      - reset max speed (asks first)
//   BACK       - exit (GPS turns off)
class SpeedoDelegate extends WatchUi.BehaviorDelegate {
    private var _model as SpeedModel;

    function initialize(model as SpeedModel) {
        BehaviorDelegate.initialize();
        _model = model;
    }

    function onNextPage() as Boolean {
        _model.cycleUnits(1);
        WatchUi.requestUpdate();
        return true;
    }

    function onPreviousPage() as Boolean {
        _model.cycleUnits(-1);
        WatchUi.requestUpdate();
        return true;
    }

    function onSelect() as Boolean {
        WatchUi.pushView(
            new WatchUi.Confirmation("Reset max speed?"),
            new ResetMaxDelegate(_model),
            WatchUi.SLIDE_IMMEDIATE
        );
        return true;
    }
}

class ResetMaxDelegate extends WatchUi.ConfirmationDelegate {
    private var _model as SpeedModel;

    function initialize(model as SpeedModel) {
        ConfirmationDelegate.initialize();
        _model = model;
    }

    function onResponse(response as WatchUi.Confirm) as Boolean {
        if (response == WatchUi.CONFIRM_YES) {
            _model.resetMax();
        }
        return true;
    }
}
