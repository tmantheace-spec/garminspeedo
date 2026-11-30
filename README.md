# Speedo – GPS speedometer for Garmin fenix 7X Pro

A personal Connect IQ watch app that shows your speed straight from the watch's GPS, in one of
three styles.

## Display styles (UP / DOWN to switch)

![Previews](docs/previews.png)

*Previews at 87 km/h / 54 mph – km/h on top, mph below; RSX, IS300, IS F, GT-R, Digital (made by `tools/make_dials.py`).*

![Simulated drive](docs/drive.gif)

*Simulated drive (0 → 128 → 0 km/h) with the watch's real needle motion at 20 frames/s (`tools/animate_preview.py`).*

- **RSX** (after the 2002–06 North American RSX cluster), for the ground – speed only.
  Silver face, red-lit numerals in a wide square-cut typeface (Michroma), long red ticks every
  20, medium every 10, fine every 2, thin red ring around the scale. Canada 0–220 km/h / US
  0–160 MPH; the needle rests straight down at 0 against a stop pin and sweeps 270° clockwise
  under a big dark hub. An amber "GPS" lamp lights when there's no fix.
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
- **IS F** (after the 2008–10 North American Lexus IS F cluster) – black face, chrome ring,
  dense white ticks, Saira numerals (km/h: big and small alternating), Optitron-blue needle,
  240° sweep from 8 to 4 o'clock. Canada 0–320 km/h / US 0–200 MPH. The fuel gauge set into
  the bottom of the dial shows your **Body Battery** (E = 0, F = 100); its needle hides if the
  watch has no reading.
- **GT-R** (after the standard R35 Nissan GT-R cluster) – plain black face out to a thin dark bezel, white
  wedge ticks, white Barlow numerals, small dark hub with a bright rim, glowing orange-red
  needle, 286° sweep from 4 o'clock. JDM 0–340 km/h – numerals evenly spaced but
  stepping 20s to 100 then 30s to 340, as on the car – or US 0–220 MPH.
- **Digital** – big number, units, max speed, GPS bars and clock.

Each analog gauge has a km/h dial and a US MPH dial: pick mph in the menu and both switch
to the American version. Each dial shows only the selected unit. m/s and km/min only apply to the Digital display: choosing either switches to Digital,
and the gauges can't be selected until you go back to km/h or mph. The gauges show speed with the needle only.

**Needle motion.** GPS gives one speed a second. Each reading is ramped in over the following
second, and the needle follows that ramp like a real needle on a critically damped spring, at
20 frames/s, so it moves smoothly with no steps, jumps or overshoot. When it settles the app
drops back to one redraw a second. With no fix, the needle glides back to 0.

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
Fonts: Michroma, Saira, Saira Semi Condensed and Barlow (SIL Open Font License, in `tools/fonts/`).

## Units

km/h (default), mph, m/s and km/min – START → Units.

| Unit | RSX | IS300 | IS F | GT-R | Digital |
| --- | --- | --- | --- | --- | --- |
| km/h | 0–220 | 0–260 | 0–320 | 0–340 | ✓ |
| mph | 0–160 | 0–160 | 0–200 | 0–220 | ✓ |
| m/s, km/min | – | – | – | – | ✓ (switches to Digital) |

## Home screen

![Home screen](docs/home.png)

The app opens on a home screen: GPS starts straight away and the status line turns from amber
"Finding GPS" to green "GPS ready" once it has a fix. Browse the styles, then open one.

## Controls

**Home screen**

| Button | Action |
| --- | --- |
| UP / DOWN (or swipe) | Browse styles (always opens on RSX) |
| START (or tap) | Open the selected gauge |
| Hold UP | Settings: Units, Display, Reset max speed |
| BACK | Asks "Exit Speedo?", then exits (GPS turns off) |

**On a gauge**

| Button | Action |
| --- | --- |
| UP / DOWN (or swipe) | Switch style; Digital only while m/s or km/min is selected |
| START (or hold UP) | Settings: Units, Display, Reset max speed |
| BACK | Back to the home screen |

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
source/SpeedoApp.mc           app entry; starts/stops GPS, opens the home screen
source/HomeView.mc            home screen (style picker, GPS status)
source/SpeedModel.mc          GPS handling, filtering, units, settings
source/SpeedoView.mc          picks the face, animates the needle
source/SpeedoDelegate.mc      buttons and menu
source/faces/GaugeFace.mc     shared analog-gauge code (dial bitmap, needles)
source/faces/RedFace.mc       RSX style
source/faces/ChronoFace.mc    IS300 style
source/faces/IsfFace.mc       IS F style
source/faces/GtrFace.mc       GT-R style
source/faces/DigitalFace.mc   Digital style
tools/make_dials.py           renders the dial bitmaps and previews (Python + Pillow)
tools/animate_preview.py      animated drive preview (docs/drive.gif)
resources/drawables/          launcher icon and dial bitmaps
```
