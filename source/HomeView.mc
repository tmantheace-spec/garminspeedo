import Toybox.Graphics;
import Toybox.Lang;
import Toybox.Math;
import Toybox.Timer;
import Toybox.WatchUi;

// Home screen: pick a gauge, see whether GPS is ready.
//
//   SPEEDO
//   * GPS ready            (green; amber "Finding GPS" until there's a fix)
//   [ picture of the selected gauge ]
//   Acura RSX
//   2002-06 / km/h
//
// Page dots on the right show which style is selected; a small arrow sits
// beside the START button. Pictures come from tools/make_dials.py and follow
// the units setting (km/h or MPH dials).

const HOME_TITLES = ["Acura RSX", "Lexus IS300", "Lexus IS F", "Nissan GT-R", "Digital"];   // LIVE
const HOME_SUBTITLES = ["2002-06", "Flight", "2008-10", "R35", "Speed + max"];              // LIVE
const THUMB = 140;          // LIVE: thumbnail size in tools/make_dials.py

class HomeView extends WatchUi.View {
    private var _model as SpeedModel;
    private var _timer as Timer.Timer?;
    private var _thumb = null;
    private var _thumbKey as Number = -1;

    function initialize(model as SpeedModel) {
        View.initialize();
        _model = model;
    }

    // Refresh once a second so the GPS status stays current.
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
        _thumb = null;      // free the picture while a gauge is open
        _thumbKey = -1;
    }

    function onTick() as Void {
        WatchUi.requestUpdate();
    }

    // Order matches FACE_RED, FACE_CHRONO, FACE_ISF, FACE_GTR, FACE_DIGITAL.
    private function thumbId(face as Number, mph as Boolean) {
        var ids = mph
            ? [Rez.Drawables.ThumbRedMph, Rez.Drawables.ThumbChronoMph, Rez.Drawables.ThumbIsfMph,
               Rez.Drawables.ThumbGtrMph, Rez.Drawables.ThumbDigitalMph]
            : [Rez.Drawables.ThumbRed, Rez.Drawables.ThumbChrono, Rez.Drawables.ThumbIsf,
               Rez.Drawables.ThumbGtr, Rez.Drawables.ThumbDigital];
        return ids[face];
    }

    function onUpdate(dc as Graphics.Dc) as Void {
        var w = dc.getWidth();
        var h = dc.getHeight();
        var cx = w / 2;
        var cy = h / 2;
        var face = _model.face;
        var mph = _model.gaugesInMph();

        dc.setColor(Graphics.COLOR_BLACK, Graphics.COLOR_BLACK);
        dc.clear();
        if (dc has :setAntiAlias) {
            dc.setAntiAlias(true);
        }

        // Title
        dc.setColor(0xAAAAAA, Graphics.COLOR_TRANSPARENT);
        dc.drawText(cx, 22, Graphics.FONT_XTINY, "SPEEDO",
            Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER);

        // GPS status: dot + label, centred as a pair
        var ok = !_model.isStale();
        var col = ok ? 0x00FF00 : 0xFFAA00;
        var label = ok ? "GPS ready" : "Finding GPS";
        var tw = dc.getTextWidthInPixels(label, Graphics.FONT_XTINY);
        var left = cx - (8 + 5 + tw) / 2;
        dc.setColor(col, Graphics.COLOR_TRANSPARENT);
        dc.fillCircle(left + 4, 45, 4);
        dc.drawText(left + 13, 45, Graphics.FONT_XTINY, label,
            Graphics.TEXT_JUSTIFY_LEFT | Graphics.TEXT_JUSTIFY_VCENTER);

        // Picture of the selected style
        var key = face * 2 + (mph ? 1 : 0);
        if (_thumb == null || key != _thumbKey) {
            _thumb = null;
            _thumb = WatchUi.loadResource(thumbId(face, mph));
            _thumbKey = key;
        }
        dc.drawBitmap(cx - THUMB / 2, 62, _thumb);

        // Name and details
        dc.setColor(Graphics.COLOR_WHITE, Graphics.COLOR_TRANSPARENT);
        dc.drawText(cx, 218, Graphics.FONT_SMALL, HOME_TITLES[face] as String,
            Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER);
        dc.setColor(0xAAAAAA, Graphics.COLOR_TRANSPARENT);
        dc.drawText(cx, 246, Graphics.FONT_XTINY,
            (HOME_SUBTITLES[face] as String) + " / " + _model.unitLabel(),
            Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER);

        // Page dots down the right edge (gauges greyed out while a
        // digital-only unit is selected)
        var digitalOnly = _model.digitalOnly();
        for (var i = 0; i < FACE_COUNT; i++) {
            var y = cy - 24 + i * 12;
            if (i == face) {
                dc.setColor(Graphics.COLOR_WHITE, Graphics.COLOR_TRANSPARENT);
                dc.fillCircle(w - 18, y, 4);
            } else {
                dc.setColor(digitalOnly && i != FACE_DIGITAL ? 0x000000 : 0x555555, Graphics.COLOR_TRANSPARENT);
                dc.fillCircle(w - 18, y, 2);
                if (digitalOnly && i != FACE_DIGITAL) {
                    dc.setColor(0x555555, Graphics.COLOR_TRANSPARENT);
                    dc.drawCircle(w - 18, y, 2);
                }
            }
        }

        // Small arrow beside the START button (about 2 o'clock)
        var a = 30.0 * Math.PI / 180.0;
        var r = cx - 18;
        var tx = cx + r * Math.cos(a);
        var ty = cy - r * Math.sin(a);
        dc.setColor(Graphics.COLOR_WHITE, Graphics.COLOR_TRANSPARENT);
        dc.fillPolygon([[tx - 4, ty - 6], [tx + 5, ty], [tx - 4, ty + 6]]);
    }
}

// Home screen buttons:
//   UP / DOWN       - browse styles
//   START (or tap)  - open the selected gauge
//   hold UP (MENU)  - settings (units, display, reset max)
//   BACK            - asks "Exit Speedo?"
class HomeDelegate extends WatchUi.BehaviorDelegate {
    private var _model as SpeedModel;

    function initialize(model as SpeedModel) {
        BehaviorDelegate.initialize();
        _model = model;
    }

    function onNextPage() as Boolean {
        _model.cycleFace(1);
        WatchUi.requestUpdate();
        return true;
    }

    function onPreviousPage() as Boolean {
        _model.cycleFace(-1);
        WatchUi.requestUpdate();
        return true;
    }

    function onSelect() as Boolean {
        WatchUi.pushView(new SpeedoView(_model), new SpeedoDelegate(_model), WatchUi.SLIDE_LEFT);
        return true;
    }

    function onMenu() as Boolean {
        openSettingsMenu(_model);
        return true;
    }

    function onBack() as Boolean {
        confirmExit();
        return true;
    }
}
