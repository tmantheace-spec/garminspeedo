import Toybox.Graphics;
import Toybox.Lang;
import Toybox.System;
import Toybox.Timer;
import Toybox.WatchUi;

// Needle animation. GPS gives one speed a second; to make the needle move
// smoothly rather than in steps:
//   1. each new reading is ramped in linearly over the next second, so the
//      needle's goal moves continuously instead of jumping, and
//   2. the needle follows that goal like a real gauge needle on a
//      critically damped spring: no overshoot, and no sudden changes of pace.
// Frames run at 20/s (the fastest Connect IQ timer) while the needle moves,
// and drop to one redraw a second (clock, sub-dials) once it settles.
const FRAME_MS = 50;
const RAMP_MS = 1000;
const SPRING_W = 9.0;      // spring stiffness, rad/s

// Hosts the display styles and animates the gauge needles.
class SpeedoView extends WatchUi.View {
    private var _model as SpeedModel;
    private var _faces as Array;
    private var _timer as Timer.Timer?;
    private var _lastFace as Number = -1;

    private var _x as Float = 0.0;          // needle position, m/s
    private var _v as Float = 0.0;          // needle velocity
    private var _from as Float = 0.0;       // ramp start value
    private var _to as Float = 0.0;         // ramp end value (latest reading)
    private var _rampStart as Number = 0;
    private var _lastTick as Number = 0;
    private var _idleTicks as Number = 0;

    function initialize(model as SpeedModel) {
        View.initialize();
        _model = model;
        // order matches FACE_RED, FACE_CHRONO, FACE_ISF, FACE_GTR, FACE_DIGITAL
        _faces = [new RedFace(), new ChronoFace(), new IsfFace(), new GtrFace(), new DigitalFace()];
    }

    function onShow() as Void {
        _lastTick = System.getTimer();
        var t = new Timer.Timer();
        t.start(method(:onTick), FRAME_MS, true);
        _timer = t;
    }

    function onHide() as Void {
        var t = _timer;
        if (t != null) {
            t.stop();
            _timer = null;
        }
        // Back on the home screen: free the dial bitmap.
        if (_lastFace >= 0) {
            _faces[_lastFace].release();
            _lastFace = -1;
        }
    }

    // Where the needle is heading at time `now`: partway along the ramp from
    // the previous goal to the latest reading.
    private function goalAt(now as Number) as Float {
        var f = (now - _rampStart).toFloat() / RAMP_MS;
        if (f >= 1.0) {
            return _to;
        }
        if (f < 0.0) {
            f = 0.0;
        }
        return _from + (_to - _from) * f;
    }

    function onTick() as Void {
        var now = System.getTimer();
        var dt = (now - _lastTick) / 1000.0;
        _lastTick = now;
        if (dt <= 0.0 || dt > 0.25) {
            dt = FRAME_MS / 1000.0;
        }

        // A new reading (or loss of fix): start a fresh ramp from wherever
        // the goal is now, so the motion stays continuous.
        var target = _model.needleTarget();
        if (target != _to) {
            _from = goalAt(now);
            _to = target;
            _rampStart = now;
        }
        var goal = goalAt(now);

        // Critically damped spring towards the goal
        var acc = SPRING_W * SPRING_W * (goal - _x) - 2.0 * SPRING_W * _v;
        _v += acc * dt;
        _x += _v * dt;
        if (_x < 0.0) {
            _x = 0.0;
            if (_v < 0.0) {
                _v = 0.0;
            }
        }

        var gap = goal - _x;
        if (gap < 0.0) {
            gap = -gap;
        }
        var vel = _v < 0.0 ? -_v : _v;
        if (gap > 0.005 || vel > 0.005 || (now - _rampStart) < RAMP_MS) {
            _idleTicks = 0;
            WatchUi.requestUpdate();
        } else {
            _x = goal;
            _v = 0.0;
            // Settled: still refresh once a second for the clock and sub-dials.
            _idleTicks++;
            if (_idleTicks >= 1000 / FRAME_MS) {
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
        _faces[f].draw(dc, _model, _x);
    }
}
