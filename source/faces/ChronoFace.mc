import Toybox.Graphics;
import Toybox.Lang;
import Toybox.System;

// "Chrono": watch-style dial (dial bitmap: dial_chrono.png). 0-260 km/h,
// 270 degree sweep from 7:30 round to 4:30. Three sub-dials:
//   top    - GPS signal (0..4)
//   right  - watch battery (0..100%)
//   bottom - time of day
// The two gauge sub-dials sweep their left half, 6 -> 9 -> 12 o'clock.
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
        maxKmh = 260.0;            // LIVE: CH_MAX
    }

    function dialId() {
        return Rez.Drawables.DialChrono;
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

        // Battery (right)
        halfHand(dc, RIGHT_X, RIGHT_Y, System.getSystemStats().battery / 100.0);

        // Clock (bottom)
        var t = System.getClockTime();
        var hourA = 90.0 - ((t.hour % 12) + t.min / 60.0) * 30.0;
        var minA = 90.0 - t.min * 6.0;
        dc.setColor(Graphics.COLOR_WHITE, Graphics.COLOR_TRANSPARENT);
        needle(dc, BOTTOM_X, BOTTOM_Y, hourA, SUB_R * 0.55, 3, 1.8, 0.9);
        needle(dc, BOTTOM_X, BOTTOM_Y, minA, SUB_R - 5, 4, 1.4, 0.6);
        subCap(dc, BOTTOM_X, BOTTOM_Y);

        // No-fix warning where the maker's badge would sit
        if (stale) {
            dc.setColor(0xFF0000, Graphics.COLOR_TRANSPARENT);
            centeredText(dc, CX - 44, CY, Graphics.FONT_XTINY, "GPS");
        }

        // Long thin red needle with a white line down the middle
        var a = angleFor(kmh(shownMs));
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
