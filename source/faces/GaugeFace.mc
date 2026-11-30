import Toybox.Graphics;
import Toybox.Lang;
import Toybox.Math;
import Toybox.WatchUi;

// Base for the analog faces.
//
// The static dial (ticks, numerals, rings, sub-dial faces) is a pre-rendered
// bitmap made by tools/make_dials.py, so it can use the real typefaces and
// rotated numerals. Here we only draw it and then the moving parts.
//
// Geometry is in fenix 7X Pro pixels (280 x 280) and must match the LIVE
// constants in tools/make_dials.py.
//
// Angles use math convention: 0 = 3 o'clock, 90 = 12 o'clock; the needle
// moves clockwise (decreasing angle) as speed rises.
//
// Each face has two dials: km/h (metric car) and MPH (US car). The MPH one
// is used when the units setting is mph; otherwise km/h.
class GaugeFace {
    var startDeg as Float = 225.0;   // angle at 0
    var sweepDeg as Float = 270.0;   // clockwise degrees from 0 to full scale
    var maxKmh as Float = 260.0;     // full scale of the km/h dial
    var maxMph as Float = 160.0;     // full scale of the MPH dial

    private var _dial = null;
    private var _dialMph as Boolean = false;

    function initialize() {
    }

    // ---- implemented by each face ----
    function dialId(mph as Boolean) {
        return null;
    }

    function drawLive(dc as Graphics.Dc, model as SpeedModel, shownMs as Float) as Void {
    }

    function draw(dc as Graphics.Dc, model as SpeedModel, shownMs as Float) as Void {
        var mph = model.gaugesInMph();
        if (_dial == null || mph != _dialMph) {
            _dial = null;   // free the old bitmap before loading the other
            _dial = WatchUi.loadResource(dialId(mph));
            _dialMph = mph;
        }
        dc.setColor(Graphics.COLOR_BLACK, Graphics.COLOR_BLACK);
        dc.clear();
        dc.drawBitmap(0, 0, _dial);
        if (dc has :setAntiAlias) {
            dc.setAntiAlias(true);
        }
        drawLive(dc, model, shownMs);
    }

    // Free the dial bitmap (called when switching to another face).
    function release() as Void {
        _dial = null;
    }

    // ---------------- helpers ----------------

    // Needle angle for a speed in m/s on the current dial (km/h or MPH);
    // pegs at both ends of the scale.
    function needleAngle(metersPerSec as Float, mph as Boolean) as Float {
        var v = 0.0;
        if (metersPerSec >= STOP_THRESHOLD) {
            v = mph ? metersPerSec * 2.2369363 : metersPerSec * 3.6;
        }
        var f = fraction(v, mph);
        if (f < 0.0) {
            f = 0.0;
        } else if (f > 1.0) {
            f = 1.0;
        }
        return startDeg - f * sweepDeg;
    }

    // Position along the dial, 0..1, for a reading in the dial's unit.
    // Linear by default; a face with a non-linear scale overrides this.
    function fraction(v as Float, mph as Boolean) as Float {
        return v / (mph ? maxMph : maxKmh);
    }

    function px(cx as Numeric, r as Numeric, deg as Float) as Numeric {
        return cx + r * Math.cos(deg * Math.PI / 180.0);
    }

    function py(cy as Numeric, r as Numeric, deg as Float) as Numeric {
        return cy - r * Math.sin(deg * Math.PI / 180.0);
    }

    // Tapered needle from `tail` behind the pivot to `len` in front.
    function needle(dc as Graphics.Dc, cx as Numeric, cy as Numeric, deg as Float,
                    len as Numeric, tail as Numeric, baseHalf as Float, tipHalf as Float) as Void {
        var a = deg * Math.PI / 180.0;
        var c = Math.cos(a);
        var s = Math.sin(a);
        var tx = cx + c * len;
        var ty = cy - s * len;
        var bx = cx - c * tail;
        var by = cy + s * tail;
        dc.fillPolygon([
            [bx + s * baseHalf, by + c * baseHalf],
            [tx + s * tipHalf, ty + c * tipHalf],
            [tx - s * tipHalf, ty - c * tipHalf],
            [bx - s * baseHalf, by - c * baseHalf]
        ]);
    }

    function centeredText(dc as Graphics.Dc, x as Numeric, y as Numeric, font, text as String) as Void {
        dc.drawText(x, y, font, text, Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER);
    }
}
