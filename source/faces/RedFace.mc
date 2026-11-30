import Toybox.Graphics;
import Toybox.Lang;

// "RSX": silver dial with red-lit markings. North American dials:
// dial_red.png (Canada, 0-220 km/h) and dial_red_mph.png (US, 0-160 MPH).
// The needle rests pointing straight down at 0 and sweeps 270
// degrees clockwise; a large dark hub covers its base.
class RedFace extends GaugeFace {
    const CX = 140;
    const CY = 140;
    const HUB_R = 36;          // LIVE: RS_HUB_R
    const NEEDLE_LEN = 117;    // LIVE: RS_NEEDLE_LEN

    function initialize() {
        GaugeFace.initialize();
        startDeg = -90.0;      // LIVE: RS_START
        sweepDeg = 270.0;      // LIVE: RS_SWEEP
        maxKmh = 220.0;        // LIVE: RS_MAX["metric"]
        maxMph = 160.0;        // LIVE: RS_MAX["us"]
    }

    function dialId(mph as Boolean) {
        return mph ? Rez.Drawables.DialRedMph : Rez.Drawables.DialRed;
    }

    function drawLive(dc as Graphics.Dc, model as SpeedModel, shownMs as Float) as Void {
        // Amber "GPS" warning lamp in the empty lower-right area
        if (model.isStale()) {
            var lx = px(CX, 66, -52.0);
            var ly = py(CY, 66, -52.0);
            dc.setColor(Graphics.COLOR_BLACK, Graphics.COLOR_TRANSPARENT);
            dc.fillRectangle(lx - 15, ly - 8, 30, 16);
            dc.setColor(0xFFAA00, Graphics.COLOR_TRANSPARENT);
            centeredText(dc, lx, ly, Graphics.FONT_XTINY, "GPS");
        }

        // Lit needle: dark red edge, red body, bright centre line
        var a = needleAngle(shownMs, model.gaugesInMph());
        dc.setColor(0xAA0000, Graphics.COLOR_TRANSPARENT);
        needle(dc, CX, CY, a, NEEDLE_LEN, 0, 5.0, 2.0);
        dc.setColor(0xFF0000, Graphics.COLOR_TRANSPARENT);
        needle(dc, CX, CY, a, NEEDLE_LEN - 1, 0, 3.6, 1.2);
        dc.setColor(0xFF5555, Graphics.COLOR_TRANSPARENT);
        needle(dc, CX, CY, a, NEEDLE_LEN - 6, 0, 1.0, 0.5);

        // Big dark hub with a highlight along its top edge
        dc.setColor(Graphics.COLOR_BLACK, Graphics.COLOR_TRANSPARENT);
        dc.fillCircle(CX, CY, HUB_R + 2);
        dc.setColor(0x555555, Graphics.COLOR_TRANSPARENT);
        dc.fillCircle(CX, CY, HUB_R);
        dc.setColor(0xAAAAAA, Graphics.COLOR_TRANSPARENT);
        dc.setPenWidth(2);
        dc.drawArc(CX, CY, HUB_R - 2, Graphics.ARC_CLOCKWISE, 160, 20);
        dc.setColor(Graphics.COLOR_BLACK, Graphics.COLOR_TRANSPARENT);
        dc.drawCircle(CX, CY, 24);
    }
}
