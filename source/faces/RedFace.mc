import Toybox.Graphics;
import Toybox.Lang;

// "Red Sport": silver dial with red-lit numerals, ticks and needle.
// Needle rests pointing straight down at 0 and sweeps 280 degrees
// clockwise; a large dark hub covers the needle's base.
class RedFace extends GaugeFace {
    const RED = 0xFF0000;
    const RED_DIM = 0xAA0000;
    const SILVER = 0xAAAAAA;
    const HUB = 0x555555;

    // Per unit (km/h, m/s, km/min): full scale, numbered step, medium step.
    const MAX = [180.0, 50.0, 3.0];
    const LABEL = [20.0, 5.0, 0.5];
    const MINOR = [10.0, 2.5, 0.25];

    function initialize() {
        GaugeFace.initialize();
        startDeg = -90.0;
        sweepDeg = 280.0;
    }

    function scaleMax(model as SpeedModel) as Float {
        return MAX[model.units] as Float;
    }

    function drawDial(dc as Graphics.Dc, model as SpeedModel) as Void {
        var cx = dc.getWidth() / 2;
        var cy = dc.getHeight() / 2;
        var r = radius(dc);
        var max = scaleMax(model);
        var label = LABEL[model.units] as Float;
        var minor = MINOR[model.units] as Float;

        dc.setColor(Graphics.COLOR_BLACK, Graphics.COLOR_BLACK);
        dc.clear();

        // Silver dial face with a dark rim
        dc.setColor(SILVER, Graphics.COLOR_TRANSPARENT);
        dc.fillCircle(cx, cy, r - 3);
        dc.setColor(HUB, Graphics.COLOR_TRANSPARENT);
        dc.setPenWidth(2);
        dc.drawCircle(cx, cy, r - 3);

        // Thin red ring along the outside of the scale
        dc.setColor(RED, Graphics.COLOR_TRANSPARENT);
        dc.setPenWidth(2);
        scaleArc(dc, cx, cy, r - 9);

        // Ticks: thick at numbered steps, thinner in between
        var n = count(max, minor);
        var perLabel = count(label, minor);
        for (var i = 0; i <= n; i++) {
            var a = angleFor(i * minor, max);
            if (i % perLabel == 0) {
                dc.setPenWidth(4);
                radial(dc, cx, cy, r - 9, r - 22, a);
            } else {
                dc.setPenWidth(2);
                radial(dc, cx, cy, r - 9, r - 16, a);
            }
        }

        // Bold red numerals inside the ticks
        var labels = count(max, label);
        var font = labels <= 9 ? Graphics.FONT_SMALL : Graphics.FONT_TINY;
        var nr = r * 0.66;
        for (var i = 0; i <= labels; i++) {
            var v = i * label;
            var a = angleFor(v, max);
            if (i == 0) {
                a += 11.0;  // "0" sits just right of the resting needle
            }
            var lr = (i == 0) ? r * 0.70 : nr;
            var x = px(cx, lr, a);
            var y = py(cy, lr, a);
            var text = model.formatScale(v);
            centeredText(dc, x, y, font, text);
            centeredText(dc, x + 1, y, font, text);   // double-strike = bolder
        }

        // Unit label sits just under the top number, like the original
        var endA = angleFor(max, max);
        var ux = px(cx, nr, endA);
        var uy = py(cy, nr, endA) + dc.getFontHeight(font) * 0.75;
        centeredText(dc, ux, uy, Graphics.FONT_XTINY, model.unitLabel());

        // Needle stop pin: the resting needle leans against it
        dc.setColor(Graphics.COLOR_BLACK, Graphics.COLOR_TRANSPARENT);
        var pa = startDeg + 4.0;
        dc.fillCircle(px(cx, r * 0.52, pa), py(cy, r * 0.52, pa), 3);
    }

    function drawLive(dc as Graphics.Dc, model as SpeedModel, shownMs as Float) as Void {
        var cx = dc.getWidth() / 2;
        var cy = dc.getHeight() / 2;
        var r = radius(dc);
        var max = scaleMax(model);

        // "GPS" warning lamp in the empty lower-right quadrant
        if (model.isStale()) {
            var lx = px(cx, r * 0.47, -55.0);
            var ly = py(cy, r * 0.47, -55.0);
            var lw = dc.getTextWidthInPixels("GPS", Graphics.FONT_XTINY) + 8;
            var lh = dc.getFontHeight(Graphics.FONT_XTINY);
            dc.setColor(Graphics.COLOR_BLACK, Graphics.COLOR_TRANSPARENT);
            dc.fillRoundedRectangle(lx - lw / 2, ly - lh / 2, lw, lh, 4);
            dc.setColor(0xFFAA00, Graphics.COLOR_TRANSPARENT);
            centeredText(dc, lx, ly, Graphics.FONT_XTINY, "GPS");
        }

        // Glowing red needle: dark red edge, bright core
        var a = angleFor(model.toDisplay(shownMs), max);
        var len = r - 15;
        dc.setColor(RED_DIM, Graphics.COLOR_TRANSPARENT);
        needle(dc, cx, cy, a, len, 0, 5.0, 2.2);
        dc.setColor(RED, Graphics.COLOR_TRANSPARENT);
        needle(dc, cx, cy, a, len - 1, 0, 3.5, 1.2);

        // Big dark hub over the needle base
        var hr = (r * 0.24).toNumber();
        dc.setColor(HUB, Graphics.COLOR_TRANSPARENT);
        dc.fillCircle(cx, cy, hr);
        dc.setColor(Graphics.COLOR_BLACK, Graphics.COLOR_TRANSPARENT);
        dc.setPenWidth(2);
        dc.drawCircle(cx, cy, hr);
        dc.drawCircle(cx, cy, (r * 0.15).toNumber());
    }
}
