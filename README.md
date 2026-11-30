# Speedo – GPS speedometer for Garmin fenix 7

A single-screen Connect IQ watch app that shows your current speed, big and readable,
straight from the watch's GPS.

```
        10:42
      ▂▄▆█ GPS
       57.3
        mph
      MAX 64.8
```

## Why it's more accurate than a phone app

- **Doppler speed, not position math.** Speed comes from the GNSS chip's Doppler
  measurement (`Position.Info.speed`), which is good to roughly 0.1 m/s. Many phone apps
  derive speed from the distance between successive fixes, which jumps around.
- **Best satellite mode the watch supports.** On fenix 7 Pro / Sapphire models it turns on
  multi-band (L1 + L5) with all constellations; otherwise all-systems L1, falling back to
  GPS + Galileo / GLONASS.
- **Light touch on filtering.** A small amount of smoothing, a glitch filter that drops
  impossible jumps (> ~1.2 g), and readings under ~0.7 mph shown as 0 so it doesn't
  wander at a stop.
- **Honest when it doesn't know.** With no usable fix for 3 s, the number turns to `--`
  and the GPS indicator reads SEARCHING, instead of freezing on an old speed.

## Controls

| Button | Action |
| --- | --- |
| UP / DOWN | Switch units: mph → km/h → knots (remembered) |
| START | Reset max speed (asks to confirm) |
| BACK | Exit (GPS turns off) |

Units default to your watch's distance setting the first time you open it.

GPS indicator: green = good fix, yellow = usable, red = searching / poor. Give it
30–60 s outdoors with a view of the sky on first launch.

## Build and install

You need the Garmin Connect IQ SDK on your computer.

1. Install [VS Code](https://code.visualstudio.com/) and the **Monkey C** extension
   (by Garmin).
2. In VS Code run **Monkey C: Verify Installation**. It walks you through installing the
   Connect IQ SDK Manager; in the SDK Manager, install the latest SDK and the
   **fenix 7** device(s) you own.
3. Run **Monkey C: Generate a Developer Key** (one-time).
4. Open this folder in VS Code.
5. **Try it in the simulator:** Run → Run Without Debugging, pick your fenix 7 model.
   In the simulator use *Simulation → Activity Data* or load a GPX/FIT track to feed it
   GPS speed.
6. **Put it on your watch:**
   - Run **Monkey C: Build for Device** and pick your model. This makes a `.prg` file.
   - Plug the watch into your computer by USB.
   - Copy the `.prg` into `GARMIN/APPS/` on the watch.
   - Unplug. The app shows up as **Speedo** in your activities/apps list.

### Which device to pick

| Your watch | Device ID |
| --- | --- |
| fenix 7 / 7S / 7X | `fenix7` / `fenix7s` / `fenix7x` |
| fenix 7 Pro / 7S Pro / 7X Pro | `fenix7pro` / `fenix7spro` / `fenix7xpro` |

## Battery

Multi-band all-systems GPS draws more power than the watch's default mode. Expect it to
use battery like a GPS activity does while the app is open; it shuts GPS off when you exit.

## Project layout

```
manifest.xml               app id, supported devices, Positioning permission
monkey.jungle              build config
source/SpeedoApp.mc        app entry; starts/stops GPS
source/SpeedModel.mc       GPS handling, filtering, units, max speed
source/SpeedoView.mc       screen drawing
source/SpeedoDelegate.mc   button handling
resources/                 app name and launcher icon
```
