import Toybox.Activity;
import Toybox.Application;
import Toybox.Lang;
import Toybox.Math;
import Toybox.Position;
import Toybox.Sensor;
import Toybox.SensorHistory;
import Toybox.System;
import Toybox.WatchUi;

// ---- Units (km/h is the default) ----
// The analog gauges come in two versions: km/h (metric cars) and MPH
// (US cars). m/s and km/min are for the Digital display only; with either
// selected the gauges show km/h.
const UNITS_KMH = 0;
const UNITS_MPH = 1;
const UNITS_MS = 2;
const UNITS_KMMIN = 3;
const UNITS_COUNT = 4;

// m/s -> display unit
const UNIT_FACTORS = [3.6, 2.2369363, 1.0, 0.06];
const UNIT_LABELS = ["km/h", "mph", "m/s", "km/min"];

// ---- Display styles, cycled with UP/DOWN ----
const FACE_RED = 0;
const FACE_CHRONO = 1;
const FACE_ISF = 2;
const FACE_GTR = 3;
const FACE_DIGITAL = 4;
const FACE_COUNT = 5;
const FACE_NAMES = ["RSX", "IS300", "IS F", "GT-R", "Digital"];

// Doppler speed below this (m/s, ~1.1 km/h) is shown as 0 so the reading
// doesn't wander while you're stopped.
const STOP_THRESHOLD = 0.3;

// Weight given to the newest GPS sample (1.0 = no smoothing). The chipset's
// Doppler speed is already clean, so this only takes the edge off jitter.
const SMOOTHING = 0.7;

// A change faster than this (m/s^2, ~1.2 g) is treated as a GPS glitch.
const MAX_ACCEL = 12.0;

// No usable fix for this long -> gauges drop to 0 / digital shows "--".
const STALE_MS = 3000;

class SpeedModel {
    var speed as Float = 0.0;       // smoothed, m/s
    var maxSpeed as Float = 0.0;    // m/s
    var quality as Number = 0;      // Position.QUALITY_* (0..4)
    var units as Number = UNITS_KMH;
    var face as Number = FACE_RED;

    private var _hasFix as Boolean = false;
    private var _lastFixMs as Number = 0;
    private var _lastRaw as Float = 0.0;
    private var _rejects as Number = 0;

    // Latest GPS altitude (m above sea level) and course over ground
    // (radians from true north), from fixes of usable quality.
    private var _gpsAltitude as Float? = null;
    private var _gpsHeading as Float? = null;

    // Garmin Body Battery (0-100), re-read at most once a minute.
    private var _bodyBattery as Number? = null;
    private var _bodyBatteryAt as Number = -600000;

    function initialize() {
        units = loadIndex("units", UNITS_COUNT, UNITS_KMH);
        face = loadIndex("display", FACE_COUNT, FACE_RED);
        if (digitalOnly()) {
            face = FACE_DIGITAL;
        }
    }

    private function loadIndex(key as String, count as Number, fallback as Number) as Number {
        var v = Application.Storage.getValue(key);
        if (v instanceof Number && v >= 0 && v < count) {
            return v;
        }
        return fallback;
    }

    // ---------------- GPS ----------------

    function start() as Void {
        var cfg = bestConfiguration();
        var options;
        if (cfg != null) {
            options = {
                :acquisitionType => Position.LOCATION_CONTINUOUS,
                :configuration => cfg
            };
        } else {
            options = { :acquisitionType => Position.LOCATION_CONTINUOUS };
        }
        Position.enableLocationEvents(options, method(:onPosition));
    }

    function stop() as Void {
        Position.enableLocationEvents(Position.LOCATION_DISABLE, method(:onPosition));
    }

    // Prefer the most capable satellite setup the watch supports:
    // multi-band (L1+L5) all-systems on fenix 7 Pro / Sapphire, then
    // all-systems L1, then the older two-constellation modes.
    private function bestConfiguration() {
        if (!(Position has :hasConfigurationSupport)) {
            return null;
        }
        var candidates = [];
        if (Position has :CONFIGURATION_GPS_GLONASS_GALILEO_BEIDOU_L1_L5) {
            candidates.add(Position.CONFIGURATION_GPS_GLONASS_GALILEO_BEIDOU_L1_L5);
        }
        if (Position has :CONFIGURATION_GPS_GLONASS_GALILEO_BEIDOU_L1) {
            candidates.add(Position.CONFIGURATION_GPS_GLONASS_GALILEO_BEIDOU_L1);
        }
        if (Position has :CONFIGURATION_GPS_GALILEO) {
            candidates.add(Position.CONFIGURATION_GPS_GALILEO);
        }
        if (Position has :CONFIGURATION_GPS_GLONASS) {
            candidates.add(Position.CONFIGURATION_GPS_GLONASS);
        }
        for (var i = 0; i < candidates.size(); i++) {
            if (Position.hasConfigurationSupport(candidates[i])) {
                return candidates[i];
            }
        }
        return null;
    }

    function onPosition(info as Position.Info) as Void {
        var q = info.accuracy;
        quality = (q != null) ? (q as Number) : 0;

        var raw = info.speed;
        if (raw == null || quality < Position.QUALITY_USABLE) {
            // Leave the last fix time alone so the display goes stale.
            WatchUi.requestUpdate();
            return;
        }
        var alt = info.altitude;
        if (alt != null) {
            _gpsAltitude = alt.toFloat();
        }
        var hdg = info.heading;
        if (hdg != null) {
            _gpsHeading = hdg.toFloat();
        }

        var s = raw.toFloat();
        var now = System.getTimer();

        if (_hasFix && !isStale()) {
            var dt = (now - _lastFixMs) / 1000.0;
            var delta = s - _lastRaw;
            if (delta < 0) {
                delta = -delta;
            }
            // Drop up to two implausible jumps in a row; a third means the
            // change is real (e.g. after a tunnel) and we take it.
            if (dt > 0 && delta / dt > MAX_ACCEL && _rejects < 2) {
                _rejects++;
                WatchUi.requestUpdate();
                return;
            }
            speed = SMOOTHING * s + (1.0 - SMOOTHING) * speed;
        } else {
            speed = s;
        }

        _rejects = 0;
        _lastRaw = s;
        _lastFixMs = now;
        _hasFix = true;

        if (speed > maxSpeed) {
            maxSpeed = speed;
        }
        WatchUi.requestUpdate();
    }

    // Altitude in metres, or null if unknown.
    // GPS altitude first: in an airliner the cabin is pressurised, so the
    // barometric altimeter reads cabin altitude (~2,000 m), not the plane's.
    // Without a fix, fall back to the watch's barometric altitude.
    function altitude() as Float? {
        var g = _gpsAltitude;
        if (g != null && !isStale()) {
            return g;
        }
        var ai = Activity.getActivityInfo();
        if (ai != null) {
            var a = ai.altitude;
            if (a != null) {
                return a.toFloat();
            }
        }
        return null;
    }

    // Heading in degrees clockwise from north (0..360), or null if unknown.
    // Moving faster than walking pace: GPS course over ground (accurate, and
    // not thrown off by the metal around you in a car or plane).
    // Slower or no fix: the watch's compass.
    function headingDeg() as Float? {
        var rad = null;
        var g = _gpsHeading;
        if (g != null && !isStale() && speed > 2.0) {
            rad = g;
        } else {
            var ai = Activity.getActivityInfo();
            if (ai != null) {
                rad = ai.currentHeading;
            }
            if (rad == null) {
                var si = Sensor.getInfo();
                if (si has :heading) {
                    rad = si.heading;
                }
            }
            if (rad == null && g != null && !isStale()) {
                rad = g;
            }
        }
        if (rad == null) {
            return null;
        }
        var deg = rad.toFloat() * 180.0 / Math.PI;
        while (deg < 0.0) {
            deg += 360.0;
        }
        while (deg >= 360.0) {
            deg -= 360.0;
        }
        return deg;
    }

    // Body Battery 0-100, or null if the watch has none to report.
    // Shown on the IS F's fuel gauge.
    function bodyBattery() as Number? {
        var now = System.getTimer();
        if (now - _bodyBatteryAt > 60000) {
            _bodyBatteryAt = now;
            _bodyBattery = null;
            if ((Toybox has :SensorHistory) && (SensorHistory has :getBodyBatteryHistory)) {
                var it = SensorHistory.getBodyBatteryHistory({ :period => 1 });
                if (it != null) {
                    var sample = it.next();
                    if (sample != null) {
                        var d = sample.data;
                        if (d != null) {
                            _bodyBattery = d.toNumber();
                        }
                    }
                }
            }
        }
        return _bodyBattery;
    }

    function isStale() as Boolean {
        return !_hasFix || (System.getTimer() - _lastFixMs) > STALE_MS;
    }

    // Where the gauge needle should head, in m/s.
    function needleTarget() as Float {
        if (isStale() || speed < STOP_THRESHOLD) {
            return 0.0;
        }
        return speed;
    }

    // ---------------- Units ----------------

    function toDisplay(metersPerSec as Float) as Float {
        if (metersPerSec < STOP_THRESHOLD) {
            return 0.0;
        }
        return metersPerSec * (UNIT_FACTORS[units] as Float);
    }

    function unitLabel() as String {
        return UNIT_LABELS[units] as String;
    }

    // Shown under "Units" in the menu.
    function unitMenuLabel() as String {
        if (units == UNITS_MS || units == UNITS_KMMIN) {
            return unitLabel() + " (digital only)";
        }
        return unitLabel();
    }

    // Analog gauges: US MPH dials when mph is chosen, km/h dials otherwise.
    function gaugesInMph() as Boolean {
        return units == UNITS_MPH;
    }

    // Numbers on the digital display.
    function formatDigital(v as Float) as String {
        if (units == UNITS_KMMIN) {
            return v.format("%.2f");
        }
        if (v < 99.95) {
            return v.format("%.1f");
        }
        return (v + 0.5).toNumber().format("%d");
    }

    // m/s and km/min have no gauge dials: choosing one switches to Digital.
    function cycleUnits(step as Number) as Void {
        units = (units + step + UNITS_COUNT) % UNITS_COUNT;
        Application.Storage.setValue("units", units);
        if (digitalOnly() && face != FACE_DIGITAL) {
            face = FACE_DIGITAL;
            Application.Storage.setValue("display", face);
        }
    }

    // True when the chosen unit can only be shown on the Digital display.
    function digitalOnly() as Boolean {
        return units == UNITS_MS || units == UNITS_KMMIN;
    }

    // ---------------- Faces / misc ----------------

    function faceName() as String {
        return FACE_NAMES[face] as String;
    }

    // Shown under "Display" in the menu.
    function faceMenuLabel() as String {
        if (digitalOnly()) {
            return faceName() + " (gauges: km/h, mph)";
        }
        return faceName();
    }

    // Gauges are skipped while a digital-only unit is selected.
    function cycleFace(step as Number) as Void {
        if (digitalOnly()) {
            face = FACE_DIGITAL;
        } else {
            face = (face + step + FACE_COUNT) % FACE_COUNT;
        }
        Application.Storage.setValue("display", face);
    }

    function resetMax() as Void {
        maxSpeed = 0.0;
    }
}

// "10:42", honoring the watch's 12/24-hour setting.
function clockText() as String {
    var t = System.getClockTime();
    var hour = t.hour;
    if (!System.getDeviceSettings().is24Hour) {
        hour = hour % 12;
        if (hour == 0) {
            hour = 12;
        }
    }
    return hour.format("%d") + ":" + t.min.format("%02d");
}
