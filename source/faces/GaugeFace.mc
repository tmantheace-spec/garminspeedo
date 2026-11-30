import Toybox.Graphics;
import Toybox.Lang;
import Toybox.Math;

// Base for the analog faces. The static dial (ticks, numerals, rings) is
// drawn once into an off-screen bitmap and reused every frame; only the
// needles and live bits are redrawn.
//
// Angles use math convention: 0 = 3 o'clock, 90 = 12 o'clock, and the
// needle moves clockwise (decreasing angle) as speed rises.
class GaugeFace {
    var startDeg as Float = 225.0;   // angle at 0
    var sweepDeg as Float = 270.0;   // clockwise degrees from 0 to full scale

    private var _bg = null;          // BufferedBitmap or BufferedBitmapReference
    private var _bgKey as String = "";

    function initialize() {
    }

    // ---- implemented by each face ----
    function scaleMax(model as SpeedModel) as Float { return 1.0; }
    function drawDial(dc as Graphics.Dc, model as SpeedModel) as Void {}
    function drawLive(dc as Graphics.Dc, model as SpeedModel, shownMs as Float) as Void {}

    function draw(dc as Graphics.Dc, model as SpeedModel, shownMs as Float) as Void {
        var w = dc.getWidth();
        var h = dc.getHeight();
        var key = w + "x" + h + "u" + model.units;

        var bmp = null;
        if (_bg != null && key.equals(_bgKey)) {
            bmp = (_bg has :get) ? _bg.get() : _bg;
        }
        if (bmp == null) {
            bmp = renderDial(w, h, model);
            _bgKey = key;
        }

        if (bmp != null) {
            dc.drawBitmap(0, 0, bmp);
        } else {
            // No room for an off-screen buffer: draw the dial directly.
            smooth(dc);
            drawDial(dc, model);
        }
        smooth(dc);
        drawLive(dc, model, shownMs);
    }

    // Free the cached dial (called when switching to another face).
    function release() as Void {
        _bg = null;
        _bgKey = "";
    }

    private function renderDial(w as Number, h as Number, model as SpeedModel) {
        var opts = { :width => w, :height => h };
        var ref = null;
        if (Graphics has :createBufferedBitmap) {
            ref = Graphics.createBufferedBitmap(opts);
        } else if (Graphics has :BufferedBitmap) {
            ref = new Graphics.BufferedBitmap(opts);
        }
        _bg = ref;
        if (ref == null) {
            return null;
        }
        var bmp = (ref has :get) ? ref.get() : ref;
        if (bmp == null) {
            return null;
        }
        var bdc = bmp.getDc();
        smooth(bdc);
        drawDial(bdc, model);
        return bmp;
    }

    // ---------------- geometry helpers ----------------

    function smooth(dc as Graphics.Dc) as Void {
        if (dc has :setAntiAlias) {
            dc.setAntiAlias(true);
        }
    }

    function radius(dc as Graphics.Dc) as Number {
        var w = dc.getWidth();
        var h = dc.getHeight();
        return (w < h ? w : h) / 2;
    }

    // Needle angle for a value on a 0..max scale (pegs at both ends).
    function angleFor(v as Float, max as Float) as Float {
        var f = v / max;
        if (f < 0.0) {
            f = 0.0;
        } else if (f > 1.0) {
            f = 1.0;
        }
        return startDeg - f * sweepDeg;
    }

    function px(cx as Numeric, r as Numeric, deg as Float) as Float {
        return cx + r * Math.cos(deg * Math.PI / 180.0);
    }

    function py(cy as Numeric, r as Numeric, deg as Float) as Float {
        return cy - r * Math.sin(deg * Math.PI / 180.0);
    }

    // Radial line between two radii at an angle.
    function radial(dc as Graphics.Dc, cx as Numeric, cy as Numeric,
                    r1 as Numeric, r2 as Numeric, deg as Float) as Void {
        dc.drawLine(px(cx, r1, deg), py(cy, r1, deg), px(cx, r2, deg), py(cy, r2, deg));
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

    // How many whole `step`s fit in `span` (robust to float rounding).
    function count(span as Float, step as Float) as Number {
        return Math.round(span / step).toNumber();
    }

    // Angle normalised to 0..359 for drawArc.
    function norm(deg as Float) as Number {
        return ((deg.toNumber() % 360) + 360) % 360;
    }

    // Draw the scale arc between 0 and full scale.
    function scaleArc(dc as Graphics.Dc, cx as Number, cy as Number, r as Number) as Void {
        dc.drawArc(cx, cy, r, Graphics.ARC_CLOCKWISE, norm(startDeg), norm(startDeg - sweepDeg));
    }

    function centeredText(dc as Graphics.Dc, x as Numeric, y as Numeric, font, text as String) as Void {
        dc.drawText(x, y, font, text, Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER);
    }
}
