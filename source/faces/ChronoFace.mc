import Toybox.Graphics;
import Toybox.Lang;
import Toybox.Math;
import Toybox.Position;
import Toybox.System;

// "Chrono": watch-style dial. Charcoal outer bezel with big white numerals
// (selected unit) and a smaller orange second scale, a ribbed silver ring,
// a cream centre and three dark sub-dials:
//   top    - GPS signal (0..4)
//   right  - watch battery (0..100%)
//   bottom - time of day
// Main needle sweeps 270 degrees from 7:30 round to 4:30.
class ChronoFace extends GaugeFace {
    const BEZEL = 0x555555;
    const SILVER = 0xAAAAAA;
    const CREAM = 0xFFFFAA;
    const SUBDIAL = 0x555555;
    const ORANGE = 0xFFAA00;
    const NEEDLE = 0xFF0000;

    // Per unit (km/h, m/s, km/min): full scale, numbered step, dot step.
    const MAX = [240.0, 70.0, 4.0];
    const LABEL = [20.0, 10.0, 0.5];
    const MINOR = [10.0, 5.0, 0.25];

    function initialize() {
        GaugeFace.initialize();
        startDeg = 225.0;
        sweepDeg = 270.0;
    }

    function scaleMax(model as SpeedModel) as Float {
        return MAX[model.units] as Float;
    }

    // Orange inner scale: m/s when the main unit is km/h, otherwise km/h.
    private function secondaryUnit(model as SpeedModel) as Number {
        return model.units == UNITS_KMH ? UNITS_MS : UNITS_KMH;
    }

    // ---- sub-dial positions (relative to radius) ----
    private function subR(r as Number) as Number { return (r * 0.20).toNumber(); }
    private function topX(cx as Number, r as Number) as Number { return cx + (r * 0.03).toNumber(); }
    private function topY(cy as Number, r as Number) as Number { return cy - (r * 0.29).toNumber(); }
    private function rightX(cx as Number, r as Number) as Number { return cx + (r * 0.30).toNumber(); }
    private function rightY(cy as Number, r as Number) as Number { return cy + (r * 0.03).toNumber(); }
    private function bottomX(cx as Number, r as Number) as Number { return cx; }
    private function bottomY(cy as Number, r as Number) as Number { return cy + (r * 0.31).toNumber(); }

    function drawDial(dc as Graphics.Dc, model as SpeedModel) as Void {
        var cx = dc.getWidth() / 2;
        var cy = dc.getHeight() / 2;
        var r = radius(dc);
        var max = scaleMax(model);
        var label = LABEL[model.units] as Float;
        var minor = MINOR[model.units] as Float;

        dc.setColor(Graphics.COLOR_BLACK, Graphics.COLOR_BLACK);
        dc.clear();

        // Charcoal bezel with a thin silver edge
        dc.setColor(SILVER, Graphics.COLOR_TRANSPARENT);
        dc.fillCircle(cx, cy, r - 1);
        dc.setColor(BEZEL, Graphics.COLOR_TRANSPARENT);
        dc.fillCircle(cx, cy, r - 3);

        // Primary scale: white numerals with white dots between
        var outerR = r * 0.83;
        dc.setColor(Graphics.COLOR_WHITE, Graphics.COLOR_TRANSPARENT);
        var n = count(max, minor);
        var perLabel = count(label, minor);
        for (var i = 0; i <= n; i++) {
            var v = i * minor;
            var a = angleFor(v, max);
            if (i % perLabel == 0) {
                centeredText(dc, px(cx, outerR, a), py(cy, outerR, a), Graphics.FONT_TINY, model.formatScale(v));
            } else {
                dc.fillCircle(px(cx, outerR, a), py(cy, outerR, a), 2);
            }
        }

        // Secondary scale: small orange numerals with orange dots between
        var sec = secondaryUnit(model);
        var secLabel = sec == UNITS_KMH ? 20.0 : 10.0;
        var secMinor = secLabel / 2.0;
        var toPrimary = (UNIT_FACTORS[model.units] as Float) / (UNIT_FACTORS[sec] as Float);
        var innerR = r * 0.67;
        var perSecLabel = count(secLabel, secMinor);
        dc.setColor(ORANGE, Graphics.COLOR_TRANSPARENT);
        for (var i = 1; i * secMinor * toPrimary <= max + 0.001; i++) {
            var v = i * secMinor;
            var a = angleFor(v * toPrimary, max);
            if (i % perSecLabel == 0) {
                centeredText(dc, px(cx, innerR, a), py(cy, innerR, a), Graphics.FONT_XTINY, v.toNumber().format("%d"));
            } else {
                dc.fillCircle(px(cx, innerR, a), py(cy, innerR, a), 1);
            }
        }

        // Unit names at the end of the scale, like "MPH" / "km/h" on the original
        var endA = startDeg - sweepDeg - 22.0;
        dc.setColor(Graphics.COLOR_WHITE, Graphics.COLOR_TRANSPARENT);
        centeredText(dc, px(cx, outerR, endA), py(cy, outerR, endA), Graphics.FONT_XTINY, model.unitLabel());
        dc.setColor(ORANGE, Graphics.COLOR_TRANSPARENT);
        var secA = endA + 10.0;
        centeredText(dc, px(cx, innerR - 2, secA), py(cy, innerR - 2, secA), Graphics.FONT_XTINY,
            UNIT_LABELS[sec] as String);

        // Ribbed silver ring
        var ringOut = (r * 0.58).toNumber();
        var ringIn = (r * 0.54).toNumber();
        dc.setColor(SILVER, Graphics.COLOR_TRANSPARENT);
        dc.fillCircle(cx, cy, ringOut);
        dc.setColor(BEZEL, Graphics.COLOR_TRANSPARENT);
        dc.setPenWidth(1);
        for (var d = 0; d < 360; d += 3) {
            radial(dc, cx, cy, ringIn, ringOut, d.toFloat());
        }

        // Cream centre
        dc.setColor(CREAM, Graphics.COLOR_TRANSPARENT);
        dc.fillCircle(cx, cy, ringIn);

        // Sub-dial faces
        var sr = subR(r);
        halfSubDial(dc, topX(cx, r), topY(cy, r), sr);
        halfSubDial(dc, rightX(cx, r), rightY(cy, r), sr);
        clockSubDial(dc, bottomX(cx, r), bottomY(cy, r), sr);

        // Small icons on the right half of the gauge sub-dials
        signalIcon(dc, topX(cx, r) + sr / 3, topY(cy, r));
        batteryIcon(dc, rightX(cx, r) + sr / 3, rightY(cy, r));
    }

    // Dark sub-dial whose needle sweeps the left half: 6 o'clock (min)
    // through 9 to 12 o'clock (max), like the fuel-economy and volt dials.
    private function halfSubDial(dc as Graphics.Dc, x as Number, y as Number, sr as Number) as Void {
        subDialFace(dc, x, y, sr);
        dc.setColor(Graphics.COLOR_WHITE, Graphics.COLOR_TRANSPARENT);
        for (var i = 0; i <= 8; i++) {
            var a = 270.0 - i * 22.5;
            var a2 = a < 0 ? a + 360.0 : a;
            if (i % 4 == 0) {
                dc.setPenWidth(2);
                radial(dc, x, y, sr - 2, sr - 8, a2);
            } else {
                dc.setPenWidth(1);
                radial(dc, x, y, sr - 2, sr - 5, a2);
            }
        }
    }

    private function clockSubDial(dc as Graphics.Dc, x as Number, y as Number, sr as Number) as Void {
        subDialFace(dc, x, y, sr);
        dc.setColor(Graphics.COLOR_WHITE, Graphics.COLOR_TRANSPARENT);
        for (var i = 0; i < 12; i++) {
            var a = 90.0 - i * 30.0;
            if (i % 3 == 0) {
                dc.setPenWidth(2);
                radial(dc, x, y, sr - 2, sr - 7, a);
            } else {
                dc.setPenWidth(1);
                radial(dc, x, y, sr - 2, sr - 5, a);
            }
        }
    }

    private function subDialFace(dc as Graphics.Dc, x as Number, y as Number, sr as Number) as Void {
        dc.setColor(SILVER, Graphics.COLOR_TRANSPARENT);
        dc.fillCircle(x, y, sr + 1);
        dc.setColor(SUBDIAL, Graphics.COLOR_TRANSPARENT);
        dc.fillCircle(x, y, sr);
    }

    private function batteryIcon(dc as Graphics.Dc, x as Number, y as Number) as Void {
        dc.setColor(Graphics.COLOR_WHITE, Graphics.COLOR_TRANSPARENT);
        dc.setPenWidth(1);
        dc.drawRectangle(x, y + 4, 10, 6);
        dc.fillRectangle(x + 10, y + 6, 2, 2);
    }

    private function signalIcon(dc as Graphics.Dc, x as Number, y as Number) as Void {
        dc.setColor(Graphics.COLOR_WHITE, Graphics.COLOR_TRANSPARENT);
        for (var i = 0; i < 3; i++) {
            var bh = 3 + i * 2;
            dc.fillRectangle(x + i * 3, y + 10 - bh, 2, bh);
        }
    }

    // White sub-dial needle for a 0..1 fraction on a half dial.
    private function halfNeedle(dc as Graphics.Dc, x as Number, y as Number, sr as Number, f as Float) as Void {
        if (f < 0.0) { f = 0.0; }
        if (f > 1.0) { f = 1.0; }
        var a = 270.0 - f * 180.0;
        dc.setColor(Graphics.COLOR_WHITE, Graphics.COLOR_TRANSPARENT);
        needle(dc, x, y, a, sr - 4, 3, 1.5, 0.7);
        dc.fillCircle(x, y, 2);
    }

    function drawLive(dc as Graphics.Dc, model as SpeedModel, shownMs as Float) as Void {
        var cx = dc.getWidth() / 2;
        var cy = dc.getHeight() / 2;
        var r = radius(dc);
        var sr = subR(r);
        var max = scaleMax(model);

        // GPS signal sub-dial (top)
        var q = model.isStale() ? 0 : model.quality;
        halfNeedle(dc, topX(cx, r), topY(cy, r), sr, q / 4.0);

        // Battery sub-dial (right)
        var batt = System.getSystemStats().battery;
        halfNeedle(dc, rightX(cx, r), rightY(cy, r), sr, batt / 100.0);

        // Clock sub-dial (bottom)
        var bx = bottomX(cx, r);
        var by = bottomY(cy, r);
        var t = System.getClockTime();
        var hourA = 90.0 - ((t.hour % 12) + t.min / 60.0) * 30.0;
        var minA = 90.0 - t.min * 6.0;
        dc.setColor(Graphics.COLOR_WHITE, Graphics.COLOR_TRANSPARENT);
        needle(dc, bx, by, hourA, sr * 0.55, 2, 1.8, 1.0);
        needle(dc, bx, by, minA, sr - 4, 2, 1.4, 0.6);
        dc.fillCircle(bx, by, 2);

        // No-fix warning where the maker's badge would sit
        if (model.isStale()) {
            dc.setColor(NEEDLE, Graphics.COLOR_TRANSPARENT);
            centeredText(dc, cx - (r * 0.32).toNumber(), cy, Graphics.FONT_XTINY, "GPS");
        }

        // Long thin red main needle with a short tail
        var a = angleFor(model.toDisplay(shownMs), max);
        dc.setColor(NEEDLE, Graphics.COLOR_TRANSPARENT);
        needle(dc, cx, cy, a, r * 0.90, r * 0.14, 2.8, 1.0);

        // Black centre cap with a silver ring
        var hr = (r * 0.065).toNumber();
        dc.setColor(SILVER, Graphics.COLOR_TRANSPARENT);
        dc.fillCircle(cx, cy, hr + 2);
        dc.setColor(Graphics.COLOR_BLACK, Graphics.COLOR_TRANSPARENT);
        dc.fillCircle(cx, cy, hr);
    }
}
