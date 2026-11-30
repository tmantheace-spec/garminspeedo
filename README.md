# Speedo – GPS speedometer for Garmin fenix 7X Pro

A personal Connect IQ watch app that shows your speed straight from the watch's GPS, in one of
three styles.

## Display styles (UP / DOWN to switch)

![Previews](docs/previews.png)

*Previews at 87 km/h / 54 mph: km/h dials on top, US MPH dials below (made by `tools/make_dials.py`).*

- **RSX** (after the 2002–06 RSX / DC5 cluster), for the ground – speed only. silver face, red-lit numerals in a
  wide square-cut typeface (Michroma), long red ticks every 20, short every 10, thin red ring
  around the scale. 0–180 km/h; the needle rests straight down at 0 against a stop pin and
  sweeps 270° clockwise under a big dark hub. An amber "GPS" lamp lights when there's no fix.
- **IS300** (after the 2001–05 IS300 km/h cluster), set up for flying – near-black bezel
  with white numerals every 20 km/h set along the ring (upside down at the bottom, like the
  original), white dots at the 10s, an orange dotted track, thin silver edge, ribbed chrome
  ring, silver-white centre and grey sub-dials. 0–260 km/h, 270° sweep from 7:30 to 4:30,
  long thin red needle with a white centre line. Sub-dials:
  - top: GPS signal strength (0–4), sweeping the left half like the original
  - right: three-pointer altimeter in feet, read like a Cessna's – digits 0–9, ticks every
    20 ft; long hand = hundreds (1,000 ft per turn), short wide hand = thousands (10,000 ft
    per turn), thin pointer with a triangle at the rim = ten-thousands (100,000 ft per turn).
    Uses GPS altitude when there's a fix (an airliner's pressurised cabin fools the
    barometer), otherwise the watch's barometric altitude.
  - bottom: compass, N up, needle (red tip) points your direction of travel. Above walking
    pace it uses GPS course over ground (not upset by the metal around you in a car or
    plane); slower, the watch's compass.
- **Digital** – big number, units, max speed, GPS bars and clock.

Each analog gauge has a km/h dial and a US MPH dial: pick mph in the menu and both switch
to the American version (RSX 0–160 MPH, IS300 0–160 MPH). Each dial shows only the selected unit. m/s and km/min only apply to the Digital display: choosing either switches to Digital,
and the gauges can't be selected until you go back to km/h or mph. The gauges show speed with the needle only. Between GPS
updates (one per second) the needle eases to the new value at 10 frames/s, so it sweeps
instead of jumping. With no fix, the needle drops to 0.

### How the dials are made

The static dial artwork (ticks, numerals, rings, sub-dial faces) is pre-rendered by
`tools/make_dials.py` into `resources/drawables/dial_*.png`, already reduced to the
watch's 64-colour palette. That allows real typefaces, rotated numerals and dithered
fills for colours the screen doesn't have (the IS300's dark bezel and silver-white face). The watch draws the bitmap, then only the moving parts (needles, hubs,
sub-dial hands). After changing the script:

```
python3 tools/make_dials.py [km/h]
```

Geometry marked `LIVE` in the script is mirrored in `source/faces/*.mc`.
Fonts: Michroma and Saira Semi Condensed (SIL Open Font License, in `tools/fonts/`).

## Units

km/h (default), mph, m/s and km/min – START → Units.

| Unit | RSX | IS300 | Digital |
| --- | --- | --- | --- |
| km/h | 0–180 km/h dial | 0–260 km/h dial | ✓ |
| mph | US 0–160 MPH dial | US 0–160 MPH dial | ✓ |
| m/s | – (switches to Digital) | – (switches to Digital) | ✓ |
| km/min | – (switches to Digital) | – (switches to Digital) | ✓ |

## Controls

| Button | Action |
| --- | --- |
| UP / DOWN (or swipe) | Switch display style (remembered); Digital only while m/s or km/min is selected |
| START (or hold UP) | Menu: Units, Display, Reset max speed |
| BACK | Asks "Exit Speedo?", then exits (GPS turns off) |

## Why it's accurate

- **Doppler speed, not position math.** Speed comes from the GNSS chip's Doppler
  measurement (`Position.Info.speed`), which is good to roughly 0.1 m/s.
- **Best satellite mode the watch supports.** On the fenix 7X Pro Sapphire Solar that's
  multi-band (L1 + L5) with all constellations.
- **Light filtering.** A little smoothing, a filter that drops impossible jumps (> ~1.2 g),
  and anything under ~1 km/h reads as 0 so it doesn't wander at a stop.

## Build and install

1. Install [VS Code](https://code.visualstudio.com/) (not Visual Studio) and the
   **Monkey C** extension by Garmin.
2. Install the [Connect IQ SDK Manager](https://developer.garmin.com/connect-iq/sdk/),
   sign in, download the latest SDK and the **fenix 7X Pro** device.
3. In VS Code: Ctrl+Shift+P → **Monkey C: Verify Installation**, then
   **Monkey C: Generate a Developer Key**.
4. Open this folder in VS Code (File → Open Folder).
5. **Simulator:** Run → Run Without Debugging, pick **fenix 7X Pro**. Feed it speed with
   *Simulation → Activity Data* (or *Simulation → Set Position* / play back a FIT/GPX file).
6. **On the watch:** Ctrl+Shift+P → **Monkey C: Build for Device**, pick `fenix7xpro`, then
   copy the `.prg` file into `GARMIN/APPS/` on the watch over USB.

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
source/faces/GaugeFace.mc     shared analog-gauge code (dial bitmap, needles)
source/faces/RedFace.mc       RSX style
source/faces/ChronoFace.mc    IS300 style
source/faces/DigitalFace.mc   Digital style
tools/make_dials.py           renders the dial bitmaps and previews (Python + Pillow)
resources/drawables/          launcher icon and dial bitmaps
```
