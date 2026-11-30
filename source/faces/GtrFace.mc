import Toybox.Graphics;
import Toybox.Lang;

// "GT-R": R35 Nissan GT-R. Dials: dial_gtr.png (JDM, 0-340 km/h) and
// dial_gtr_mph.png (US, 0-220 MPH). Plain black face out to a thin dark bezel,
// white wedge ticks, small dark hub with a bright rim, glowing orange-red
// needle. 0 at 4 o'clock, 286 degrees clockwise to full scale.
//
// The km/h dial is not linear: its numerals are evenly spaced, but they go
// up in 20s to 100 and in 30s from 100 to 340.
class GtrFace extends GaugeFace {
    const CX = 140;
    const CY = 140;
    const HUB_R = 15;              // LIVE: GTR_HUB_R
    const NEEDLE_LEN = 118;        // LIVE: GTR_NEEDLE_LEN

    function initialize() {
        GaugeFace.initialize();
        startDeg = -30.0;          // LIVE: GTR_START
        sweepDeg = 286.0;          // LIVE: GTR_SWEEP
        maxKmh = 340.0;            // LIVE: GTR_MAX["metric"]
        maxMph = 220.0;            // LIVE: GTR_MAX["us"]
    }

    function dialId(mph as Boolean) {
        return mph ? Rez.Drawables.DialGtrMph : Rez.Drawables.DialGtr;
    }

    // LIVE: gtr_frac. 13 equal steps: 5 of 20 km/h, then 8 of 30 km/h.
    function fraction(v as Float, mph as Boolean) as Float {
        if (mph) {
            return v / maxMph;
        }
        if (v <= 100.0) {
            return v / 100.0 * 5.0 / 13.0;
        }
        return 5.0 / 13.0 + (v - 100.0) / 240.0 * 8.0 / 13.0;
    }

    function drawLive(dc as Graphics.Dc, model as SpeedModel, shownMs as Float) as Void {
        // Amber "GPS" warning on a dark plate, in the empty right-hand gap
        if (model.isStale()) {
            dc.setColor(Graphics.COLOR_BLACK, Graphics.COLOR_TRANSPARENT);
            dc.fillRectangle(CX + 35, CY + 8, 30, 16);
            dc.setColor(0xFFAA00, Graphics.COLOR_TRANSPARENT);
            centeredText(dc, CX + 50, CY + 16, Graphics.FONT_XTINY, "GPS");
        }

        // Glowing orange-red needle: red edge, orange body, pale core
        var a = needleAngle(shownMs, model.gaugesInMph());
        dc.setColor(0xFF0000, Graphics.COLOR_TRANSPARENT);
        needle(dc, CX, CY, a, NEEDLE_LEN, 0, 4.2, 1.5);
        dc.setColor(0xFF5500, Graphics.COLOR_TRANSPARENT);
        needle(dc, CX, CY, a, NEEDLE_LEN - 1, 0, 3.0, 1.0);
        dc.setColor(0xFFAA55, Graphics.COLOR_TRANSPARENT);
        needle(dc, CX, CY, a, NEEDLE_LEN - 8, 0, 0.8, 0.5);

        // Small dark hub with a bright rim
        dc.setColor(0xAAAAAA, Graphics.COLOR_TRANSPARENT);
        dc.fillCircle(CX, CY, HUB_R + 2);
        dc.setColor(Graphics.COLOR_BLACK, Graphics.COLOR_TRANSPARENT);
        dc.fillCircle(CX, CY, HUB_R);
        dc.setColor(0x555555, Graphics.COLOR_TRANSPARENT);
        dc.setPenWidth(1);
        dc.drawCircle(CX, CY, HUB_R - 5);
    }
}
