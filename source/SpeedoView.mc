import Toybox.Graphics;
import Toybox.Lang;
import Toybox.Timer;
import Toybox.WatchUi;

// Hosts the three display styles and animates the gauge needles.
//
// GPS speed arrives once a second; between updates the needle eases toward
// the new value at 10 frames/s so it sweeps like a real gauge instead of
// jumping.
class SpeedoView extends WatchUi.View {
    private var _model as SpeedModel;
    private var _faces as Array;
    private var _timer as Timer.Timer?;
    private var _shown as Float = 0.0;     // needle position, m/s
    private var _idleTicks as Number = 0;
    private var _lastFace as Number = -1;

    function initialize(model as SpeedModel) {
        View.initialize();
        _model = model;
        // order matches FACE_RED, FACE_CHRONO, FACE_ISF, FACE_GTR, FACE_DIGITAL
        _faces = [new RedFace(), new ChronoFace(), new IsfFace(), new GtrFace(), new DigitalFace()];
    }

    function onShow() as Void {
        var t = new Timer.Timer();
        t.start(method(:onTick), 100, true);
        _timer = t;
    }

    function onHide() as Void {
        var t = _timer;
        if (t != null) {
            t.stop();
            _timer = null;
        }
    }

    function onTick() as Void {
        var target = _model.needleTarget();
        var diff = target - _shown;
        var mag = diff < 0 ? -diff : diff;
        if (mag > 0.02) {
            _shown += diff * 0.35;
            _idleTicks = 0;
            WatchUi.requestUpdate();
        } else {
            _shown = target;
            // Still refresh once a second for the clock / GPS status.
            _idleTicks++;
            if (_idleTicks >= 10) {
                _idleTicks = 0;
                WatchUi.requestUpdate();
            }
        }
    }

    function onUpdate(dc as Graphics.Dc) as Void {
        var f = _model.face;
        if (f != _lastFace) {
            // Drop the old face's cached dial to save memory.
            if (_lastFace >= 0) {
                _faces[_lastFace].release();
            }
            _lastFace = f;
        }
        _faces[f].draw(dc, _model, _shown);
    }
}
