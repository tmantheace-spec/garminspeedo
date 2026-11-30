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

    function getInitialView() {
        return [new SpeedoView(_model), new SpeedoDelegate(_model)];
    }
}
