import Toybox.Graphics;
import Toybox.Lang;
import Toybox.Position;
import Toybox.System;

// "Digital": big number, units, max speed, GPS bars and clock.
class DigitalFace {
    function initialize() {
    }

    function release() as Void {
    }

    function draw(dc as Graphics.Dc, model as SpeedModel, shownMs as Float) as Void {
        var w = dc.getWidth();
        var h = dc.getHeight();
        var cx = w / 2;

        dc.setColor(Graphics.COLOR_BLACK, Graphics.COLOR_BLACK);
        dc.clear();
        if (dc has :setAntiAlias) {
            dc.setAntiAlias(true);
        }

        dc.setColor(Graphics.COLOR_LT_GRAY, Graphics.COLOR_TRANSPARENT);
        dc.drawText(cx, (h * 0.06).toNumber(), Graphics.FONT_XTINY, clockText(), Graphics.TEXT_JUSTIFY_CENTER);

        drawGps(dc, model, cx, (h * 0.21).toNumber());

        // Main speed readout (raw smoothed GPS speed, no needle animation)
        var stale = model.isStale();
        var text = stale ? "--" : model.formatDigital(model.toDisplay(model.speed));
        var font = Graphics.FONT_NUMBER_THAI_HOT;
        if (dc.getTextWidthInPixels(text, font) > w * 0.88) {
            font = Graphics.FONT_NUMBER_HOT;
        }
        dc.setColor(stale ? Graphics.COLOR_DK_GRAY : Graphics.COLOR_WHITE, Graphics.COLOR_TRANSPARENT);
        dc.drawText(cx, (h * 0.46).toNumber(), font, text, Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER);

        dc.setColor(Graphics.COLOR_LT_GRAY, Graphics.COLOR_TRANSPARENT);
        dc.drawText(cx, (h * 0.64).toNumber(), Graphics.FONT_SMALL, model.unitLabel(), Graphics.TEXT_JUSTIFY_CENTER);

        var maxText = "MAX " + model.formatDigital(model.toDisplay(model.maxSpeed));
        dc.setColor(Graphics.COLOR_ORANGE, Graphics.COLOR_TRANSPARENT);
        dc.drawText(cx, (h * 0.79).toNumber(), Graphics.FONT_TINY, maxText, Graphics.TEXT_JUSTIFY_CENTER);
    }

    // Signal bars + label centred on (cx, y). Green = good fix,
    // yellow = usable, red = searching / poor.
    private function drawGps(dc as Graphics.Dc, model as SpeedModel, cx as Number, y as Number) as Void {
        var stale = model.isStale();
        var q = stale ? 0 : model.quality;
        var color = Graphics.COLOR_RED;
        if (q >= Position.QUALITY_GOOD) {
            color = Graphics.COLOR_GREEN;
        } else if (q >= Position.QUALITY_USABLE) {
            color = Graphics.COLOR_YELLOW;
        }
        var label = stale ? "SEARCHING" : "GPS";

        var barW = 4;
        var gap = 2;
        var barsW = 4 * barW + 3 * gap;
        var labelW = dc.getTextWidthInPixels(label, Graphics.FONT_XTINY);
        var x = cx - (barsW + 6 + labelW) / 2;
        var base = y + 7;

        for (var i = 0; i < 4; i++) {
            var bh = 4 + i * 3;
            dc.setColor(q > i ? color : Graphics.COLOR_DK_GRAY, Graphics.COLOR_TRANSPARENT);
            dc.fillRectangle(x + i * (barW + gap), base - bh, barW, bh);
        }

        dc.setColor(color, Graphics.COLOR_TRANSPARENT);
        dc.drawText(x + barsW + 6, y, Graphics.FONT_XTINY, label,
            Graphics.TEXT_JUSTIFY_LEFT | Graphics.TEXT_JUSTIFY_VCENTER);
    }
}
