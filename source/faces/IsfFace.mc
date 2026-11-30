import Toybox.Graphics;
import Toybox.Lang;

// "IS F": 2008-10 Lexus IS F, North American dials: dial_isf.png (Canada,
// 0-320 km/h) and dial_isf_mph.png (US, 0-200 MPH). Black face, chrome
// ring, Optitron-blue needle, 240 degree sweep from 8 o'clock to 4 o'clock.
// The fuel gauge set into the bottom of the dial shows Body Battery (E-F).
class IsfFace extends GaugeFace {
    const CX = 140;
    const CY = 140;
    const FUEL_X = 140;            // LIVE: ISF_FUEL
    const FUEL_Y = 194;
    const FUEL_R = 56;             // LIVE: ISF_FUEL_R
    const FUEL_E = 222.0;          // LIVE: ISF_FUEL_E (E, lower left)
    const FUEL_SWEEP = 96.0;       // LIVE: ISF_FUEL_SWEEP (anticlockwise to F)
    const NEEDLE_LEN = 125;        // LIVE: ISF_NEEDLE_LEN

    function initialize() {
        GaugeFace.initialize();
        startDeg = 210.0;          // LIVE: ISF_START
        sweepDeg = 240.0;          // LIVE: ISF_SWEEP
        maxKmh = 320.0;            // LIVE: ISF_MAX["metric"]
        maxMph = 200.0;            // LIVE: ISF_MAX["us"]
    }

    function dialId(mph as Boolean) {
        return mph ? Rez.Drawables.DialIsfMph : Rez.Drawables.DialIsf;
    }

    function drawLive(dc as Graphics.Dc, model as SpeedModel, shownMs as Float) as Void {
        if (model.isStale()) {
            dc.setColor(0xFFAA00, Graphics.COLOR_TRANSPARENT);
            centeredText(dc, CX, CY - 44, Graphics.FONT_XTINY, "GPS");
        }

        // Fuel gauge = Body Battery (hidden if the watch has no reading)
        var bb = model.bodyBattery();
        if (bb != null) {
            var f = bb / 100.0;
            if (f < 0.0) {
                f = 0.0;
            } else if (f > 1.0) {
                f = 1.0;
            }
            dc.setColor(Graphics.COLOR_WHITE, Graphics.COLOR_TRANSPARENT);
            needle(dc, FUEL_X, FUEL_Y, FUEL_E + f * FUEL_SWEEP, FUEL_R - 6, 2, 1.8, 0.7);
        }
        dc.setColor(0x555555, Graphics.COLOR_TRANSPARENT);
        dc.fillCircle(FUEL_X, FUEL_Y, 4);
        dc.setColor(Graphics.COLOR_BLACK, Graphics.COLOR_TRANSPARENT);
        dc.fillCircle(FUEL_X, FUEL_Y, 2);

        // Optitron-blue needle: deep blue body, azure core, pale centre line
        var a = needleAngle(shownMs, model.gaugesInMph());
        dc.setColor(0x0055FF, Graphics.COLOR_TRANSPARENT);
        needle(dc, CX, CY, a, NEEDLE_LEN, 0, 3.2, 1.3);
        dc.setColor(0x00AAFF, Graphics.COLOR_TRANSPARENT);
        needle(dc, CX, CY, a, NEEDLE_LEN - 2, 0, 2.0, 0.8);
        dc.setColor(0x55FFFF, Graphics.COLOR_TRANSPARENT);
        needle(dc, CX, CY, a, NEEDLE_LEN - 10, 0, 0.6, 0.4);

        // Dark centre cap
        dc.setColor(0x555555, Graphics.COLOR_TRANSPARENT);
        dc.fillCircle(CX, CY, 12);
        dc.setColor(Graphics.COLOR_BLACK, Graphics.COLOR_TRANSPARENT);
        dc.fillCircle(CX, CY, 10);
    }
}
