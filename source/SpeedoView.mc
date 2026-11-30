import Toybox.Graphics;
import Toybox.Lang;
import Toybox.Position;
import Toybox.System;
import Toybox.Timer;
import Toybox.WatchUi;

class SpeedoView extends WatchUi.View {
    private var _model as SpeedModel;
    private var _timer as Timer.Timer?;

    function initialize(model as SpeedModel) {
        View.initialize();
        _model = model;
    }

    // Redraw once a second even without GPS events, so the clock ticks and
    // a lost fix turns into "--" instead of freezing on the last speed.
    function onShow() as Void {
        var t = new Timer.Timer();
        t.start(method(:onTick), 1000, true);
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
        WatchUi.requestUpdate();
    }

    function onUpdate(dc as Graphics.Dc) as Void {
        var w = dc.getWidth();
        var h = dc.getHeight();
        var cx = w / 2;

        dc.setColor(Graphics.COLOR_BLACK, Graphics.COLOR_BLACK);
        dc.clear();

        drawClock(dc, cx, (h * 0.06).toNumber());
        drawGps(dc, cx, (h * 0.21).toNumber());

        // Main speed readout
        var stale = _model.isStale();
        var text = stale ? "--" : formatSpeed(_model.toDisplay(_model.speed));
        var font = Graphics.FONT_NUMBER_THAI_HOT;
        if (dc.getTextWidthInPixels(text, font) > w * 0.88) {
            font = Graphics.FONT_NUMBER_HOT;
        }
        var speedY = (h * 0.46).toNumber();
        dc.setColor(stale ? Graphics.COLOR_DK_GRAY : Graphics.COLOR_WHITE, Graphics.COLOR_TRANSPARENT);
        dc.drawText(cx, speedY, font, text, Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER);

        // Units
        dc.setColor(Graphics.COLOR_LT_GRAY, Graphics.COLOR_TRANSPARENT);
        dc.drawText(cx, (h * 0.64).toNumber(), Graphics.FONT_SMALL, _model.unitLabel(), Graphics.TEXT_JUSTIFY_CENTER);

        // Max speed
        var maxText = "MAX " + formatSpeed(_model.toDisplay(_model.maxSpeed));
        dc.setColor(Graphics.COLOR_ORANGE, Graphics.COLOR_TRANSPARENT);
        dc.drawText(cx, (h * 0.79).toNumber(), Graphics.FONT_TINY, maxText, Graphics.TEXT_JUSTIFY_CENTER);
    }

    private function drawClock(dc as Graphics.Dc, cx as Number, y as Number) as Void {
        var t = System.getClockTime();
        var hour = t.hour;
        if (!System.getDeviceSettings().is24Hour) {
            hour = hour % 12;
            if (hour == 0) {
                hour = 12;
            }
        }
        var clock = hour.format("%d") + ":" + t.min.format("%02d");
        dc.setColor(Graphics.COLOR_LT_GRAY, Graphics.COLOR_TRANSPARENT);
        dc.drawText(cx, y, Graphics.FONT_XTINY, clock, Graphics.TEXT_JUSTIFY_CENTER);
    }

    // Signal bars + label, centered on (cx, y). Green = good fix,
    // yellow = usable, red = searching / poor.
    private function drawGps(dc as Graphics.Dc, cx as Number, y as Number) as Void {
        var stale = _model.isStale();
        var q = stale ? 0 : _model.quality;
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

    // One decimal below 100 (Doppler speed is good to ~0.1 m/s),
    // whole numbers above so the digits still fit.
    private function formatSpeed(v as Float) as String {
        if (v < 99.95) {
            return v.format("%.1f");
        }
        return (v + 0.5).toNumber().format("%d");
    }
}
