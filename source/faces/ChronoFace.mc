import Toybox.Graphics;
import Toybox.Lang;
import Toybox.Math;

// "IS300": watch-style dial, set up for flying. Dials: dial_chrono.png
// (0-260 km/h) and dial_chrono_mph.png (US: 0-160 MPH with an orange km/h
// inner scale). 270 degree sweep from 7:30 round to 4:30. Sub-dials:
//   top    - GPS signal (0..4), sweeps the left half like the original
//   right  - three-pointer altimeter in feet, read like a Cessna's
//   bottom - compass, N up, needle points the direction of travel
class ChronoFace extends GaugeFace {
    const CX = 140;
    const CY = 140;
    const SUB_R = 27;              // LIVE: CH_SUB_R
    const TOP_X = 144;             // LIVE: CH_SUBS["top"]
    const TOP_Y = 101;
    const RIGHT_X = 182;           // LIVE: CH_SUBS["right"]
    const RIGHT_Y = 146;
    const BOTTOM_X = 140;          // LIVE: CH_SUBS["bottom"]
    const BOTTOM_Y = 182;
    const NEEDLE_LEN = 114;        // LIVE: CH_NEEDLE_LEN
    const NEEDLE_TAIL = 20;        // LIVE: CH_NEEDLE_TAIL

    function initialize() {
        GaugeFace.initialize();
        startDeg = 225.0;          // LIVE: CH_START
        sweepDeg = 270.0;          // LIVE: CH_SWEEP
        maxKmh = 260.0;            // LIVE: CH_MAX["metric"]
        maxMph = 160.0;            // LIVE: CH_MAX["us"]
    }

    function dialId(mph as Boolean) {
        return mph ? Rez.Drawables.DialChronoMph : Rez.Drawables.DialChrono;
    }

    // White sub-dial hand for a 0..1 fraction on a left-half dial.
    private function halfHand(dc as Graphics.Dc, x as Number, y as Number, f as Float) as Void {
        if (f < 0.0) {
            f = 0.0;
        } else if (f > 1.0) {
            f = 1.0;
        }
        dc.setColor(Graphics.COLOR_WHITE, Graphics.COLOR_TRANSPARENT);
        needle(dc, x, y, 270.0 - f * 180.0, SUB_R - 5, 5, 1.6, 0.6);
        subCap(dc, x, y);
    }

    // v modulo m for floats, result in 0..m
    private function wrap(v as Float, m as Float) as Float {
        return v - Math.floor(v / m) * m;
    }

    private function subCap(dc as Graphics.Dc, x as Number, y as Number) as Void {
        dc.setColor(Graphics.COLOR_BLACK, Graphics.COLOR_TRANSPARENT);
        dc.fillCircle(x, y, 3);
        dc.setColor(0xAAAAAA, Graphics.COLOR_TRANSPARENT);
        dc.fillCircle(x, y, 1);
    }

    function drawLive(dc as Graphics.Dc, model as SpeedModel, shownMs as Float) as Void {
        var stale = model.isStale();

        // GPS signal (top)
        var q = stale ? 0 : model.quality;
        halfHand(dc, TOP_X, TOP_Y, q / 4.0);

        // Altimeter (right), three-pointer in feet like a Cessna's:
        //   thin pointer with a triangle at the rim - 10,000s (100,000 ft/turn)
        //   short wide hand                         - 1,000s  (10,000 ft/turn)
        //   long hand                               - 100s    (1,000 ft/turn)
        var alt = model.altitude();
        if (alt != null) {
            var ft = alt * 3.28084;
            var a100k = 90.0 - wrap(ft, 100000.0) / 100000.0 * 360.0;
            var a10k = 90.0 - wrap(ft, 10000.0) / 10000.0 * 360.0;
            var a1k = 90.0 - wrap(ft, 1000.0) / 1000.0 * 360.0;
            dc.setColor(Graphics.COLOR_WHITE, Graphics.COLOR_TRANSPARENT);
            needle(dc, RIGHT_X, RIGHT_Y, a100k, SUB_R - 4, 0, 0.5, 0.5);
            var tx = px(RIGHT_X, SUB_R - 3, a100k);
            var ty = py(RIGHT_Y, SUB_R - 3, a100k);
            needle(dc, tx, ty, a100k + 180.0, 4, 0, 2.2, 0.1);
            needle(dc, RIGHT_X, RIGHT_Y, a10k, SUB_R * 0.55, 3, 2.2, 1.2);
            needle(dc, RIGHT_X, RIGHT_Y, a1k, SUB_R - 5, 4, 1.4, 0.6);
        }
        subCap(dc, RIGHT_X, RIGHT_Y);

        // Compass (bottom): white needle with a red tip, pointing the heading
        var hdg = model.headingDeg();
        if (hdg != null) {
            var ha = 90.0 - hdg;
            dc.setColor(Graphics.COLOR_WHITE, Graphics.COLOR_TRANSPARENT);
            needle(dc, BOTTOM_X, BOTTOM_Y, ha, SUB_R - 5, 4, 1.6, 0.6);
            dc.setColor(0xFF0000, Graphics.COLOR_TRANSPARENT);
            needle(dc, BOTTOM_X, BOTTOM_Y, ha, SUB_R - 5, -(SUB_R - 13), 1.1, 0.6);
        }
        subCap(dc, BOTTOM_X, BOTTOM_Y);

        // No-fix warning where the maker's badge would sit
        if (stale) {
            dc.setColor(0xFF0000, Graphics.COLOR_TRANSPARENT);
            centeredText(dc, CX - 44, CY, Graphics.FONT_XTINY, "GPS");
        }

        // Long thin red needle with a white line down the middle
        var a = needleAngle(shownMs, model.gaugesInMph());
        dc.setColor(0xFF0000, Graphics.COLOR_TRANSPARENT);
        needle(dc, CX, CY, a, NEEDLE_LEN, NEEDLE_TAIL, 3.0, 1.1);
        dc.setColor(Graphics.COLOR_WHITE, Graphics.COLOR_TRANSPARENT);
        needle(dc, CX, CY, a, NEEDLE_LEN - 8, 0, 0.8, 0.5);

        // Centre cap: chrome ring, black cap
        dc.setColor(0xAAAAAA, Graphics.COLOR_TRANSPARENT);
        dc.fillCircle(CX, CY, 10);
        dc.setColor(Graphics.COLOR_BLACK, Graphics.COLOR_TRANSPARENT);
        dc.fillCircle(CX, CY, 8);
        dc.setColor(0x555555, Graphics.COLOR_TRANSPARENT);
        dc.fillCircle(CX, CY, 2);
    }
}
