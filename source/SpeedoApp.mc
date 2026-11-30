import Toybox.Application;
import Toybox.Lang;
import Toybox.WatchUi;

class SpeedoApp extends Application.AppBase {
    private var _model as SpeedModel;

    function initialize() {
        AppBase.initialize();
        _model = new SpeedModel();
    }

    function onStart(state as Dictionary?) as Void {
        _model.start();
    }

    function onStop(state as Dictionary?) as Void {
        _model.stop();
    }

    // Opens on the home screen; GPS is already starting, so it can get a
    // fix while you choose a gauge.
    function getInitialView() {
        return [new HomeView(_model), new HomeDelegate(_model)];
    }
}
