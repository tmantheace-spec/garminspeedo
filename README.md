# Speedo – GPS speedometer for Garmin fenix 7

A Connect IQ watch app that shows your speed straight from the watch's GPS, in one of
three styles.

## Display styles (UP / DOWN to switch)

- **Red Sport** – silver dial with red-lit numerals, ticks and needle. The needle rests
  pointing down at 0 and sweeps 280° clockwise under a big dark hub. A "GPS" warning lamp
  lights in the lower right when there's no fix.
- **Chrono** – watch-style dial: charcoal bezel with big white numerals, a smaller orange
  second scale (m/s when the main unit is km/h, km/h otherwise), ribbed silver ring, cream
  centre and three dark sub-dials:
  - top: GPS signal strength
  - right: watch battery
  - bottom: time of day
- **Digital** – big number, units, max speed, GPS bars and clock.

The analog styles show speed with the needle only; there's no number in the middle.
Between GPS updates (one per second) the needle eases to the new value at 10 frames/s,
so it sweeps instead of jumping. With no fix, the needle drops to 0.

## Units

km/h (default), m/s and km/min. Change them in the menu (START). The gauge scales adjust
to the unit you pick:

| Unit | Red Sport | Chrono |
| --- | --- | --- |
| km/h | 0–180 | 0–240 |
| m/s | 0–50 | 0–70 |
| km/min | 0–3 | 0–4 |

## Controls

| Button | Action |
| --- | --- |
| UP / DOWN (or swipe) | Switch display style (remembered) |
| START (or hold UP) | Menu: Units, Display, Reset max speed |
| BACK | Exit (GPS turns off) |

## Why it's accurate

- **Doppler speed, not position math.** Speed comes from the GNSS chip's Doppler
  measurement (`Position.Info.speed`), which is good to roughly 0.1 m/s.
- **Best satellite mode the watch supports.** Multi-band (L1 + L5) with all constellations
  on fenix 7 Pro / Sapphire; otherwise all-systems L1, falling back to GPS + Galileo / GLONASS.
- **Light filtering.** A little smoothing, a filter that drops impossible jumps (> ~1.2 g),
  and anything under ~1 km/h reads as 0 so it doesn't wander at a stop.

## Build and install

1. Install [VS Code](https://code.visualstudio.com/) (not Visual Studio) and the
   **Monkey C** extension by Garmin.
2. Install the [Connect IQ SDK Manager](https://developer.garmin.com/connect-iq/sdk/),
   sign in, download the latest SDK and your **fenix 7** device.
3. In VS Code: Ctrl+Shift+P → **Monkey C: Verify Installation**, then
   **Monkey C: Generate a Developer Key**.
4. Open this folder in VS Code (File → Open Folder).
5. **Simulator:** Run → Run Without Debugging, pick your fenix 7 model. Feed it speed with
   *Simulation → Activity Data* (or *Simulation → Set Position* / play back a FIT/GPX file).
6. **On the watch:** Ctrl+Shift+P → **Monkey C: Build for Device**, pick your model, then
   copy the `.prg` file into `GARMIN/APPS/` on the watch over USB.

| Your watch | Device |
| --- | --- |
| fenix 7 / 7S / 7X | `fenix7` / `fenix7s` / `fenix7x` |
| fenix 7 Pro / 7S Pro / 7X Pro | `fenix7pro` / `fenix7spro` / `fenix7xpro` |

## Battery

Multi-band all-systems GPS uses about as much power as a GPS activity while the app is
open. GPS shuts off when you exit.

## Project layout

```
manifest.xml                  app id, supported devices, Positioning permission
source/SpeedoApp.mc           app entry; starts/stops GPS
source/SpeedModel.mc          GPS handling, filtering, units, settings
source/SpeedoView.mc          picks the face, animates the needle
source/SpeedoDelegate.mc      buttons and menu
source/faces/GaugeFace.mc     shared analog-gauge drawing (cached dial, needles)
source/faces/RedFace.mc       Red Sport style
source/faces/ChronoFace.mc    Chrono style
source/faces/DigitalFace.mc   Digital style
```
