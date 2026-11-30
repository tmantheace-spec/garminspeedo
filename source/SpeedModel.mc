import Toybox.Application;
import Toybox.Lang;
import Toybox.Position;
import Toybox.System;
import Toybox.WatchUi;

// Display units, cycled with the UP/DOWN buttons.
const UNITS_MPH = 0;
const UNITS_KMH = 1;
const UNITS_KNOTS = 2;
const UNITS_COUNT = 3;

// m/s -> display unit
const UNIT_FACTORS = [2.2369363, 3.6, 1.9438445];
const UNIT_LABELS = ["mph", "km/h", "knots"];

// Doppler speed below this (m/s, ~0.7 mph / 1.1 km/h) is shown as 0 so the
// reading doesn't wander while you're stopped.
const STOP_THRESHOLD = 0.3;

// Weight given to the newest GPS sample (1.0 = no smoothing). The chipset's
// Doppler speed is already clean, so this only takes the edge off jitter.
const SMOOTHING = 0.7;

// A change faster than this (m/s^2, ~1.2 g) is treated as a GPS glitch.
// Cars, bikes and runners don't accelerate this hard.
const MAX_ACCEL = 12.0;

// No usable fix for this long -> show "--" instead of a stale number.
const STALE_MS = 3000;

class SpeedModel {
    var speed as Float = 0.0;       // smoothed, m/s
    var maxSpeed as Float = 0.0;    // m/s
    var quality as Number = 0;      // Position.QUALITY_*
    var units as Number = UNITS_MPH;

    private var _hasFix as Boolean = false;
    private var _lastFixMs as Number = 0;
    private var _lastRaw as Float = 0.0;
    private var _rejects as Number = 0;

    function initialize() {
        var saved = Application.Storage.getValue("units");
        if (saved instanceof Number && saved >= 0 && saved < UNITS_COUNT) {
            units = saved;
        } else if (System.getDeviceSettings().distanceUnits == System.UNIT_STATUTE) {
            units = UNITS_MPH;
        } else {
            units = UNITS_KMH;
        }
    }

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

    function isStale() as Boolean {
        return !_hasFix || (System.getTimer() - _lastFixMs) > STALE_MS;
    }

    function toDisplay(metersPerSec as Float) as Float {
        if (metersPerSec < STOP_THRESHOLD) {
            return 0.0;
        }
        return metersPerSec * (UNIT_FACTORS[units] as Float);
    }

    function unitLabel() as String {
        return UNIT_LABELS[units] as String;
    }

    function cycleUnits(step as Number) as Void {
        units = (units + step + UNITS_COUNT) % UNITS_COUNT;
        Application.Storage.setValue("units", units);
    }

    function resetMax() as Void {
        maxSpeed = 0.0;
    }
}
