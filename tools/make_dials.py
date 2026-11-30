#!/usr/bin/env python3
"""Render the static gauge dials as watch-ready bitmaps, plus previews.

The analog faces are drawn here, not on the watch, so they can use real
typefaces, rotated numerals, glow and dithered colours. The watch draws the
dial bitmap and then only the moving parts (needles, hubs, sub-dial hands).

Outputs
  resources/drawables/dial_red.png        RSX dial, km/h (fenix 7X Pro, 280x280)
  resources/drawables/dial_red_mph.png    RSX dial, US MPH
  resources/drawables/dial_chrono.png     IS300 dial, km/h
  resources/drawables/dial_chrono_mph.png IS300 dial, US MPH
  docs/preview-*.png, docs/previews.png dial + needles, as the watch shows them

Geometry constants marked "LIVE" are mirrored in source/faces/*.mc. Change
them in both places.

Requires Pillow. Fonts (SIL OFL) live in tools/fonts/.
Usage:  python3 tools/make_dials.py [speed_kmh]
"""
import math
import os
import sys

from PIL import Image, ImageDraw, ImageFilter, ImageFont

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), ".."))
FONTS = os.path.join(ROOT, "tools", "fonts")
DRAW_OUT = os.path.join(ROOT, "resources", "drawables")
DOC_OUT = os.path.join(ROOT, "docs")

N = 280            # fenix 7X Pro screen
C = N / 2          # centre
SS = 4             # supersampling


def font(name, px):
    return ImageFont.truetype(os.path.join(FONTS, name), int(px * SS))


MICHROMA = "michroma-latin-400-normal.ttf"
SAIRA_SC = "saira-semi-condensed-latin-600-normal.ttf"
SAIRA_SC_M = "saira-semi-condensed-latin-500-normal.ttf"
SAIRA = "saira-latin-600-normal.ttf"
BARLOW = "barlow-latin-600-normal.ttf"
BARLOW_M = "barlow-latin-500-normal.ttf"


# ---------------------------------------------------------------- canvas

class Canvas:
    """Supersampled drawing surface in watch pixel coordinates."""

    def __init__(self, bg=(0, 0, 0, 255)):
        self.img = Image.new("RGBA", (N * SS, N * SS), bg)
        self.d = ImageDraw.Draw(self.img)

    @staticmethod
    def new_layer():
        return Canvas(bg=(0, 0, 0, 0))

    def disc(self, x, y, r, fill):
        self.d.ellipse([(x - r) * SS, (y - r) * SS, (x + r) * SS, (y + r) * SS], fill=fill)

    def ring(self, x, y, r, width, fill):
        """Ring centred on radius r."""
        r0, r1 = r - width / 2, r + width / 2
        self.d.ellipse([(x - r1) * SS, (y - r1) * SS, (x + r1) * SS, (y + r1) * SS], outline=fill,
                       width=max(1, int(round(width * SS))))

    def arc(self, x, y, r, width, a_from, a_to, fill):
        """Arc clockwise from math angle a_from to a_to (degrees)."""
        s, e = -a_from, -a_to
        while e < s:
            e += 360
        r1 = r + width / 2
        self.d.arc([(x - r1) * SS, (y - r1) * SS, (x + r1) * SS, (y + r1) * SS], s, e, fill=fill,
                   width=max(1, int(round(width * SS))))

    def line(self, x1, y1, x2, y2, width, fill):
        self.d.line([x1 * SS, y1 * SS, x2 * SS, y2 * SS], fill=fill, width=max(1, int(round(width * SS))))

    def bar(self, cx, cy, r1, r2, deg, width, fill):
        """Radial bar with square ends between radii r1 and r2."""
        a = math.radians(deg)
        c, s = math.cos(a), math.sin(a)
        h = width / 2
        x1, y1 = cx + c * r1, cy - s * r1
        x2, y2 = cx + c * r2, cy - s * r2
        self.poly([(x1 + s * h, y1 + c * h), (x2 + s * h, y2 + c * h),
                   (x2 - s * h, y2 - c * h), (x1 - s * h, y1 - c * h)], fill)

    def poly(self, pts, fill):
        self.d.polygon([(x * SS, y * SS) for x, y in pts], fill=fill)

    def rect(self, x, y, w, h, fill=None, outline=None, width=1):
        self.d.rectangle([x * SS, y * SS, (x + w) * SS, (y + h) * SS], fill=fill, outline=outline,
                         width=int(width * SS))

    def text(self, x, y, s, fnt, fill, rot=0.0, stroke=0.0):
        """Text whose ink box is centred on (x, y), rotated rot degrees CCW."""
        sw = int(round(stroke * SS))
        l, t, r, b = fnt.getbbox(s, stroke_width=sw)
        w, h = r - l, b - t
        pad = 4 * SS
        tmp = Image.new("RGBA", (w + 2 * pad, h + 2 * pad), (0, 0, 0, 0))
        ImageDraw.Draw(tmp).text((pad - l, pad - t), s, font=fnt, fill=fill, stroke_width=sw, stroke_fill=fill)
        if rot:
            tmp = tmp.rotate(rot, resample=Image.BICUBIC, expand=True)
        self.img.alpha_composite(tmp, (int(x * SS - tmp.width / 2), int(y * SS - tmp.height / 2)))

    def over(self, other):
        self.img.alpha_composite(other.img)

    def glow_from(self, layer, radius, strength, color):
        """Soft glow: blurred copy of layer's alpha, tinted, composited here."""
        a = layer.img.split()[3].filter(ImageFilter.GaussianBlur(radius * SS))
        a = a.point(lambda v: int(v * strength))
        g = Image.new("RGBA", self.img.size, color + (0,))
        g.putalpha(a)
        self.img.alpha_composite(g)

    def to_watch(self, dither_mask=None):
        small = self.img.resize((N, N), Image.LANCZOS).convert("RGB")
        return quantize(small, dither_mask)


# 4x4 Bayer matrix, thresholds in 0..1
BAYER = [[0, 8, 2, 10], [12, 4, 14, 6], [3, 11, 1, 9], [15, 7, 13, 5]]


def quantize(img, dither_mask=None):
    """Map to the 64-colour MIP palette (each channel 0/85/170/255).

    Inside dither_mask (an "L" image, 255 = dither) colours between palette
    entries become a fine ordered-dither texture, with one shared threshold
    per pixel so there is no colour speckle. Elsewhere each pixel snaps to the
    nearest palette colour, which keeps text and edges clean.
    """
    px = img.load()
    m = dither_mask.load() if dither_mask is not None else None
    w, h = img.size
    for y in range(h):
        for x in range(w):
            dith = m is not None and m[x, y] > 127
            t = (BAYER[y & 3][x & 3] + 0.5) / 16.0 if dith else 0.5
            out = []
            for v in px[x, y]:
                lo = int(v // 85)
                frac = v / 85.0 - lo
                if lo >= 3:
                    out.append(255)
                    continue
                out.append((lo + (1 if frac >= t else 0)) * 85)
            px[x, y] = tuple(out)
    return img


def pol(cx, cy, r, deg):
    a = math.radians(deg)
    return cx + r * math.cos(a), cy - r * math.sin(a)


def needle(cv, cx, cy, deg, length, tail, base_half, tip_half, fill):
    a = math.radians(deg)
    c, s = math.cos(a), math.sin(a)
    tx, ty = cx + c * length, cy - s * length
    bx, by = cx - c * tail, cy + s * tail
    cv.poly([(bx + s * base_half, by + c * base_half), (tx + s * tip_half, ty + c * tip_half),
             (tx - s * tip_half, ty - c * tip_half), (bx - s * base_half, by - c * base_half)], fill)


RED = (255, 0, 0, 255)
DKRED = (170, 0, 0, 255)
BLACK = (0, 0, 0, 255)
WHITE = (255, 255, 255, 255)
SILVER = (170, 170, 170, 255)
GRAPHITE = (85, 85, 85, 255)
ORANGE = (255, 170, 0, 255)
BLUE = (0, 85, 255, 255)
AZURE = (0, 170, 255, 255)
ICE = (85, 255, 255, 255)
AMBER = (255, 170, 0, 255)


def clamp01(f):
    return max(0.0, min(1.0, f))


def inset_radius(fnt, s, deg, r_edge, stroke=0.0):
    """Radius at which upright text s, at angle deg, has its outer edge on
    r_edge -- keeps wide numbers at 3 and 9 o'clock off the ticks."""
    l, t, r, b = fnt.getbbox(s, stroke_width=int(round(stroke * SS)))
    hw, hh = (r - l) / SS / 2, (b - t) / SS / 2
    a = math.radians(deg)
    return r_edge - (hw * abs(math.cos(a)) + hh * abs(math.sin(a)))


# ================================================================ RED SPORT
# Silver face, red-lit markings. 0 at 6 o'clock, 270 deg clockwise sweep.
# North American dials: Canada 0-220 km/h, US 0-160 MPH.

RS_START, RS_SWEEP = -90.0, 270.0                    # LIVE (RedFace.mc)
RS_MAX = {"metric": 220.0, "us": 160.0}              # LIVE: North American dials
RS_UNIT = {"metric": "km/h", "us": "MPH"}
RS_FACE_R = 137
RS_RING_R = 126.5          # thin red ring along the outside of the scale
RS_MAJOR = (126.5, 111.0, 4.5)   # outer r, inner r, width  (every 20)
RS_MINOR = (126.5, 118.0, 2.5)   # every 10
RS_FINE = (126.5, 122.0, 1.3)    # every 2
RS_NUM_GAP = 5.0          # gap between numerals and the major ticks
RS_NUM_PX = 15.0           # Michroma size (it is a very wide face)
RS_HUB_R = 36              # LIVE
RS_NEEDLE_LEN = 117        # LIVE
RS_PIN = (5.0, 74.0)       # deg past 0, radius


def rs_angle(v, mx):
    return RS_START - max(0.0, min(1.0, v / mx)) * RS_SWEEP


def red_dial(kind="metric"):
    mx = RS_MAX[kind]
    cv = Canvas()
    cv.disc(C, C, RS_FACE_R + 2.5, GRAPHITE)        # dark rim
    cv.disc(C, C, RS_FACE_R, SILVER)                # silver face

    red = Canvas.new_layer()
    red.arc(C, C, RS_RING_R, 1.6, RS_START, RS_START - RS_SWEEP, RED)
    # long ticks every 20, medium every 10, fine every 2 (km/h or MPH)
    for i in range(0, int(mx / 2) + 1):
        v = i * 2
        a = rs_angle(v, mx)
        if v % 20 == 0:
            o, n, w = RS_MAJOR
        elif v % 10 == 0:
            o, n, w = RS_MINOR
        else:
            o, n, w = RS_FINE
        red.bar(C, C, n, o, a, w, RED)
    # 12 numerals on the 220 km/h dial need a slightly smaller size than 9
    f = font(MICHROMA, RS_NUM_PX if mx / 20 <= 8 else 13.2)
    last = None
    for i in range(0, int(mx / 20) + 1):
        v = i * 20
        s = "%d" % v
        a = rs_angle(v, mx)
        if i == 0:
            a += 12.0          # "0" sits beside the resting needle
        # Keep each number's outer edge a fixed gap inside the major ticks,
        # so wide numbers at 3 and 9 o'clock don't run into them.
        l, t, r_, b = f.getbbox(s, stroke_width=int(0.6 * SS))
        hw, hh = (r_ - l) / SS / 2, (b - t) / SS / 2
        reach = hw * abs(math.cos(math.radians(a))) + hh * abs(math.sin(math.radians(a)))
        r = RS_MAJOR[1] - RS_NUM_GAP - reach
        x, y = pol(C, C, r, a)
        red.text(x, y, s, f, RED, stroke=0.6)
        last = (x, y)
    # unit tucked under the top number, like the original
    x, y = last
    red.text(x, y + 15, RS_UNIT[kind], font(MICHROMA, 9.5), RED, stroke=0.3)

    cv.glow_from(red, radius=2.0, strength=0.45, color=(255, 40, 40))
    cv.over(red)

    # needle stop pin
    px_, py_ = pol(C, C, RS_PIN[1], RS_START + RS_PIN[0])
    cv.disc(px_, py_, 2.6, BLACK)
    return cv


def red_live(cv, value, mx, stale):
    """Mirror of RedFace.drawLive (approximate, for previews)."""
    if stale:
        x, y = pol(C, C, 66, -52)
        f = font(SAIRA_SC, 11)
        cv.rect(x - 15, y - 8, 30, 16, fill=BLACK)
        cv.text(x, y, "GPS", f, ORANGE)
    a = rs_angle(value, mx)
    needle(cv, C, C, a, RS_NEEDLE_LEN, 0, 5.0, 2.0, DKRED)
    needle(cv, C, C, a, RS_NEEDLE_LEN - 1, 0, 3.6, 1.2, RED)
    needle(cv, C, C, a, RS_NEEDLE_LEN - 6, 0, 1.0, 0.5, (255, 85, 85, 255))
    cv.disc(C, C, RS_HUB_R + 2, BLACK)
    cv.disc(C, C, RS_HUB_R, GRAPHITE)
    cv.arc(C, C, RS_HUB_R - 2, 2, 160, 20, SILVER)
    cv.ring(C, C, 24, 2, BLACK)


# ================================================================ CHRONO
# Near-black bezel with rotated white numerals, orange track, ribbed silver
# ring, silver-white centre, three grey sub-dials (GPS, altimeter, compass). 270 deg sweep, 7:30 -> 4:30.
# Drawn in two passes: solid fills (dithered to reach colours the screen
# lacks), then everything else on top with clean, undithered edges.

CH_START, CH_SWEEP = 225.0, 270.0                  # LIVE (ChronoFace.mc)
CH_MAX = {"metric": 260.0, "us": 160.0}            # LIVE
KMH_PER_MPH = 1.609344
CH_NUM_R = 118.0
CH_NUM_PX = 19.0
CH_TRACK_R = 100.0
CH_BEZEL_IN = 89.5
CH_RIB_OUT, CH_RIB_IN = 88.5, 80.0
CH_SUB_R = 27              # LIVE
CH_SUBS = {                # LIVE: centres of the sub-dials
    "top": (144, 101),     # GPS signal
    "right": (182, 146),   # altimeter
    "bottom": (140, 182),  # compass
}
CH_NEEDLE_LEN = 114        # LIVE
CH_NEEDLE_TAIL = 20        # LIVE
FACE = (228, 228, 228, 255)        # silver-white centre (dithered)
BEZEL = (40, 40, 40, 255)          # near-black charcoal bezel (dithered)
SUBDIAL = (85, 85, 85, 255)        # sub-dials: lighter grey than the bezel


def ch_angle(v, mx, clamp=True):
    f = v / mx
    if clamp:
        f = max(0.0, min(1.0, f))
    return CH_START - f * CH_SWEEP


def chrono_dial(kind="metric"):
    mx = CH_MAX[kind]
    base = Canvas()
    base.disc(C, C, 139.5, SILVER)                   # chrome edge
    base.disc(C, C, 137.5, BEZEL)                    # bezel
    base.disc(C, C, CH_RIB_IN - 1, FACE)             # centre

    cv = Canvas.new_layer()

    # white numerals every 20, rotated along the bezel; dots at the 10s
    f = font(SAIRA_SC, CH_NUM_PX)
    for i in range(0, int(mx / 10) + 1):
        v = i * 10
        a = ch_angle(v, mx)
        x, y = pol(C, C, CH_NUM_R, a)
        if i % 2 == 0:
            cv.text(x, y, "%d" % v, f, WHITE, rot=a - 90.0)
        else:
            cv.disc(x, y, 1.7, WHITE)
    # unit after the last number, as "MPH" sits on the original
    a = ch_angle(mx, mx) - 17.0
    x, y = pol(C, C, CH_NUM_R + 1, a)
    cv.text(x, y, "MPH" if kind == "us" else "km/h", font(SAIRA_SC, 13), WHITE, rot=a - 90.0)

    # orange inner track: dots only (the gauge shows just the chosen unit).
    # km/h dial: every 10, bigger at 20s.  MPH dial: every 5, bigger at 10s.
    step = 5 if kind == "us" else 10
    for i in range(0, int(mx / step) + 1):
        x, y = pol(C, C, CH_TRACK_R, ch_angle(i * step, mx))
        cv.disc(x, y, 2.0 if i % 2 == 0 else 1.3, ORANGE)

    # thin silver line at the bezel's inner edge, then the ribbed chrome ring
    cv.ring(C, C, CH_BEZEL_IN, 1.0, SILVER)
    cv.ring(C, C, (CH_RIB_IN + CH_RIB_OUT) / 2, CH_RIB_OUT - CH_RIB_IN, SILVER)
    for k in range(0, 180):
        cv.bar(C, C, CH_RIB_IN + 0.5, CH_RIB_OUT - 1.0, k * 2.0 + 1.0, 0.55, GRAPHITE)
    cv.ring(C, C, CH_RIB_OUT - 0.3, 0.8, WHITE)
    cv.ring(C, C, CH_RIB_IN - 0.5, 1.0, GRAPHITE)

    sub_half(cv, *CH_SUBS["top"], labels=("0", "2", "4"), caption="GPS")
    sub_altimeter(cv, *CH_SUBS["right"])
    sub_compass(cv, *CH_SUBS["bottom"])
    return base, cv


def sub_face(cv, x, y):
    r = CH_SUB_R
    cv.disc(x, y, r + 1.8, SILVER)
    cv.disc(x, y, r, SUBDIAL)


def sub_half(cv, x, y, labels, caption=None):
    """Left-half sub-dial: needle sweeps 6 -> 9 -> 12 o'clock, like the
    fuel-economy and volt dials on the original."""
    r = CH_SUB_R
    sub_face(cv, x, y)
    for k in range(9):
        a = 270.0 - k * 22.5
        if k % 4 == 0:
            cv.bar(x, y, r - 6.5, r - 1.5, a, 1.4, WHITE)
        else:
            cv.bar(x, y, r - 4.0, r - 1.5, a, 0.9, WHITE)
    f = font(SAIRA_SC_M, 9.5)
    for k, s in enumerate(labels):
        a = 270.0 - k * 90.0
        lx, ly = pol(x, y, r - 12.5, a)
        if k == 1:
            lx += 1
        cv.text(lx, ly, s, f, WHITE)
    if caption:
        cv.text(x + 12, y + 1, caption, font(SAIRA_SC_M, 9), WHITE)



def sub_altimeter(cv, x, y):
    """Three-pointer altimeter, as in a Cessna: digits 0-9, 50 ticks of
    20 ft. Hands: 100s of ft (long), 1,000s (short, wide), 10,000s (thin,
    triangle at the rim)."""
    r = CH_SUB_R
    sub_face(cv, x, y)
    for k in range(50):
        a = 90.0 - k * 7.2
        if k % 5 == 0:
            cv.bar(x, y, r - 5.0, r - 1.5, a, 1.3, WHITE)
        else:
            cv.bar(x, y, r - 2.8, r - 1.5, a, 0.6, WHITE)
    f = font(SAIRA_SC_M, 8)
    for k in range(10):
        lx, ly = pol(x, y, r - 10.5, 90.0 - k * 36.0)
        cv.text(lx, ly, "%d" % k, f, WHITE)
    cv.text(x, y - 6.5, "ALT", font(SAIRA_SC_M, 6.5), WHITE)
    cv.text(x, y + 7.5, "FEET", font(SAIRA_SC_M, 6.0), WHITE)


def sub_compass(cv, x, y):
    """Compass rose: N up, needle points the way you're heading."""
    r = CH_SUB_R
    sub_face(cv, x, y)
    for k in range(36):
        a = 90.0 - k * 10.0
        if k % 9 == 0:
            continue                       # letters sit at the cardinals
        if k % 3 == 0:
            cv.bar(x, y, r - 5.0, r - 1.5, a, 1.2, WHITE)
        else:
            cv.bar(x, y, r - 3.0, r - 1.5, a, 0.6, WHITE)
    f = font(SAIRA_SC, 9)
    for k, s in enumerate("NESW"):
        lx, ly = pol(x, y, r - 5.5, 90.0 - k * 90.0)
        cv.text(lx, ly, s, f, RED if s == "N" else WHITE)


def chrono_live(cv, value, mx, stale, gps_q=4, alt_m=3500.0, heading_deg=62.0):
    """Mirror of ChronoFace.drawLive (approximate, for previews)."""
    r = CH_SUB_R

    def half_hand(xy, frac):
        x, y = xy
        frac = max(0.0, min(1.0, frac))
        needle(cv, x, y, 270.0 - frac * 180.0, r - 5, 5, 1.6, 0.6, WHITE)
        cv.disc(x, y, 2.6, BLACK)
        cv.disc(x, y, 1.3, SILVER)

    half_hand(CH_SUBS["top"], 0 if stale else gps_q / 4.0)

    # altimeter (feet): 10,000s pointer, 1,000s short hand, 100s long hand
    x, y = CH_SUBS["right"]
    ft = alt_m * 3.28084
    a100k = 90.0 - (ft % 100000.0) / 100000.0 * 360.0
    a10k = 90.0 - (ft % 10000.0) / 10000.0 * 360.0
    a1k = 90.0 - (ft % 1000.0) / 1000.0 * 360.0
    needle(cv, x, y, a100k, r - 4, 0, 0.5, 0.5, WHITE)
    tx, ty = pol(x, y, r - 3, a100k)
    needle(cv, tx, ty, a100k + 180.0, 4, 0, 2.2, 0.1, WHITE)
    needle(cv, x, y, a10k, r * 0.55, 3, 2.2, 1.2, WHITE)
    needle(cv, x, y, a1k, r - 5, 4, 1.4, 0.6, WHITE)
    cv.disc(x, y, 2.6, BLACK)
    cv.disc(x, y, 1.3, SILVER)

    # compass: white needle with a red tip, pointing the heading
    x, y = CH_SUBS["bottom"]
    if heading_deg is not None:
        a = 90.0 - heading_deg
        needle(cv, x, y, a, r - 5, 4, 1.6, 0.6, WHITE)
        needle(cv, x, y, a, r - 5, -(r - 13), 1.1, 0.6, RED)
    cv.disc(x, y, 2.6, BLACK)
    cv.disc(x, y, 1.3, SILVER)

    if stale:
        cv.text(C - 44, C, "GPS", font(SAIRA_SC, 11), RED)

    a = ch_angle(value, mx)
    needle(cv, C, C, a, CH_NEEDLE_LEN, CH_NEEDLE_TAIL, 3.0, 1.1, RED)
    needle(cv, C, C, a, CH_NEEDLE_LEN - 8, 0, 0.8, 0.5, WHITE)
    cv.disc(C, C, 9.5, SILVER)
    cv.disc(C, C, 7.5, BLACK)
    cv.disc(C, C, 2.0, GRAPHITE)



# ================================================================ IS F
# 2008-10 Lexus IS F, North American dials (US 0-200 MPH, Canada 0-320 km/h).
# Black face, chrome ring, dense white ticks, big numerals (km/h: big and
# small alternating), Optitron-blue needle, and the fuel gauge set into the
# bottom of the dial -- here it shows your Garmin Body Battery (E-F = 0-100).
# 240 deg sweep: 0 at 8 o'clock, full scale at 4 o'clock.

ISF_START, ISF_SWEEP = 210.0, 240.0             # LIVE (IsfFace.mc)
ISF_MAX = {"metric": 320.0, "us": 200.0}        # LIVE
ISF_TICK_OUT = 131.0
ISF_MAJOR_LEN = 11.0
ISF_FUEL = (140, 194)                           # LIVE: fuel pivot
ISF_FUEL_R = 56                                 # LIVE: fuel scale radius
ISF_FUEL_E, ISF_FUEL_SWEEP = 222.0, 96.0        # LIVE: E lower-left -> F lower-right, anticlockwise
ISF_NEEDLE_LEN = 125                            # LIVE


def isf_angle(v, mx):
    return ISF_START - clamp01(v / mx) * ISF_SWEEP


def isf_dial(kind="metric"):
    mx = ISF_MAX[kind]
    metric = kind == "metric"
    cv = Canvas()
    # chrome bezel: bright outer lip, darker inner step, then the black face
    cv.disc(C, C, 139.5, SILVER)
    cv.ring(C, C, 138.6, 0.9, WHITE)
    cv.disc(C, C, 136.0, GRAPHITE)
    cv.disc(C, C, 134.6, BLACK)

    # ticks: km/h every 5 (10s and 20s longer); MPH every 2 (10s and 20s longer)
    fine = 5 if metric else 2
    for i in range(int(mx / fine) + 1):
        v = i * fine
        a = isf_angle(v, mx)
        if v % 20 == 0:
            cv.bar(C, C, ISF_TICK_OUT - ISF_MAJOR_LEN, ISF_TICK_OUT, a, 2.6, WHITE)
        elif v % 10 == 0:
            cv.bar(C, C, ISF_TICK_OUT - 7.0, ISF_TICK_OUT, a, 1.7, WHITE)
        else:
            cv.bar(C, C, ISF_TICK_OUT - 4.0, ISF_TICK_OUT, a, 1.0, WHITE)

    # numerals (no "0": the resting needle sits on it, as on the car)
    big = font(SAIRA, 16)
    small = font(SAIRA, 11)
    edge = ISF_TICK_OUT - ISF_MAJOR_LEN - 4.0
    for v in range(20, int(mx) + 1, 20):
        a = isf_angle(v, mx)
        f = big if (not metric or v % 40 == 20) else small
        sv = "%d" % v
        # small km/h numerals share the ring with the big ones, a touch inside
        r = inset_radius(f, sv, a, edge if f is big else edge - 3.0)
        x, y = pol(C, C, r, a)
        cv.text(x, y, sv, f, WHITE)

    # unit legend, low on the right like the original
    x, y = pol(C, C, 92, -52.0)
    cv.text(x, y, "km/h" if metric else "MPH", font(SAIRA, 11), WHITE)

    # fuel gauge (battery): arc of ticks below its pivot, E and F, icon
    px_, py_ = ISF_FUEL
    for k in range(17):
        a = ISF_FUEL_E + k * ISF_FUEL_SWEEP / 16.0
        if k % 8 == 0:
            cv.bar(px_, py_, ISF_FUEL_R - 7.0, ISF_FUEL_R, a, 1.7, WHITE)
        else:
            cv.bar(px_, py_, ISF_FUEL_R - 3.5, ISF_FUEL_R, a, 1.0, WHITE)
    fl = font(SAIRA, 10)
    x, y = pol(px_, py_, ISF_FUEL_R - 14, ISF_FUEL_E + 6)
    cv.text(x, y, "E", fl, WHITE)
    x, y = pol(px_, py_, ISF_FUEL_R - 14, ISF_FUEL_E + ISF_FUEL_SWEEP - 6)
    cv.text(x, y, "F", fl, WHITE)
    # Body Battery icon: battery outline with a lightning bolt
    bx, by = px_ - 7, py_ + ISF_FUEL_R - 25
    cv.rect(bx, by, 13, 7.5, outline=WHITE, width=1)
    cv.rect(bx + 13, by + 2.2, 1.6, 3.2, fill=WHITE)
    cv.poly([(bx + 7.6, by + 1.0), (bx + 4.2, by + 4.2), (bx + 6.4, by + 4.2),
             (bx + 5.2, by + 6.6), (bx + 8.8, by + 3.2), (bx + 6.6, by + 3.2)], WHITE)
    return cv


def isf_live(cv, value, mx, stale, batt=68):  # batt = Body Battery 0-100
    """Mirror of IsfFace.drawLive (approximate, for previews)."""
    if stale:
        cv.text(C, C - 44, "GPS", font(SAIRA, 11), AMBER)
    px_, py_ = ISF_FUEL
    a = ISF_FUEL_E + clamp01(batt / 100.0) * ISF_FUEL_SWEEP
    needle(cv, px_, py_, a, ISF_FUEL_R - 6, 2, 1.8, 0.7, WHITE)
    cv.disc(px_, py_, 3.5, GRAPHITE)
    cv.disc(px_, py_, 2.0, BLACK)

    a = isf_angle(value, mx)
    needle(cv, C, C, a, ISF_NEEDLE_LEN, 0, 3.2, 1.3, BLUE)
    needle(cv, C, C, a, ISF_NEEDLE_LEN - 2, 0, 2.0, 0.8, AZURE)
    needle(cv, C, C, a, ISF_NEEDLE_LEN - 10, 0, 0.6, 0.4, ICE)
    cv.disc(C, C, 12, GRAPHITE)
    cv.disc(C, C, 10.5, BLACK)


# ================================================================ GT-R
# R35 Nissan GT-R (standard car). Plain black face out to a thin dark bezel,
# white wedge ticks, white numerals, small dark hub with a bright rim,
# glowing orange-red needle. 0 at 4 o'clock, 286 deg clockwise.
# JDM km/h dial: 0-340, numerals evenly spaced but the scale steps 20s to 100
# then 30s to 340, so it is not linear. US dial: 0-220 MPH.

GTR_START, GTR_SWEEP = -30.0, 286.0             # LIVE (GtrFace.mc)
GTR_MAX = {"metric": 340.0, "us": 220.0}        # LIVE
GTR_FACE_R = 132.0         # carbon face out to here, then the bezel
GTR_TICK_OUT = 130.0
GTR_MAJOR_IN = 116.0
GTR_MINOR_IN = 123.0
GTR_HUB_R = 15                                  # LIVE
GTR_NEEDLE_LEN = 118                            # LIVE
GTR_KMH_LABELS = [0, 20, 40, 60, 80, 100, 130, 160, 190, 220, 250, 280, 310, 340]
GTR_KMH_BIG = {20, 60, 100, 160, 220, 280, 340}


def gtr_frac(v, kind):
    """0..1 along the dial. LIVE (GtrFace.fraction)."""
    if kind == "metric":
        v = max(0.0, min(340.0, v))
        if v <= 100.0:
            return v / 100.0 * 5.0 / 13.0
        return 5.0 / 13.0 + (v - 100.0) / 240.0 * 8.0 / 13.0
    return clamp01(v / 220.0)


def gtr_angle(v, kind):
    return GTR_START - gtr_frac(v, kind) * GTR_SWEEP


def carbon(img, cx, cy, r):
    """2x2 twill carbon fibre on the pure-black pixels of a disc: 4 px tows
    whose direction steps one cell per row, giving the diagonal weave."""
    px = img.load()
    for y in range(int(cy - r), int(cy + r) + 1):
        for x in range(int(cx - r), int(cx + r) + 1):
            if (x - cx) ** 2 + (y - cy) ** 2 > r * r:
                continue
            if px[x, y] != (0, 0, 0):
                continue
            bx, by = x // 4, y // 4
            horiz = ((bx + by) % 4) < 2
            band = (y % 4 in (1, 2)) if horiz else (x % 4 in (1, 2))
            if band:
                px[x, y] = (85, 85, 85)
    return img


def wedge(cv, cx, cy, r_in, r_out, deg, w_in, w_out, fill):
    """Tapered radial tick: w_in wide at r_in, w_out wide at r_out."""
    a = math.radians(deg)
    c, s_ = math.cos(a), math.sin(a)
    def pt(r, h):
        return (cx + c * r + s_ * h, cy - s_ * r + c * h)
    cv.poly([pt(r_in, w_in / 2), pt(r_out, w_out / 2), pt(r_out, -w_out / 2), pt(r_in, -w_in / 2)], fill)


def gtr_dial(kind="metric"):
    metric = kind == "metric"
    cv = Canvas()
    # thin dark bezel with a faint lit edge, then the carbon face
    cv.disc(C, C, 139.5, GRAPHITE)
    cv.ring(C, C, 136.0, 3.0, BLACK)
    cv.disc(C, C, GTR_FACE_R + 1.2, GRAPHITE)
    cv.disc(C, C, GTR_FACE_R, BLACK)

    labels = GTR_KMH_LABELS if metric else list(range(0, 221, 20))
    for v0, v1 in zip(labels, labels[1:]):
        wedge(cv, C, C, GTR_MINOR_IN, GTR_TICK_OUT, gtr_angle((v0 + v1) / 2.0, kind), 1.4, 2.6, WHITE)
    for v in labels:
        wedge(cv, C, C, GTR_MAJOR_IN, GTR_TICK_OUT, gtr_angle(v, kind), 2.0, 4.6, WHITE)

    big = font(BARLOW, 20)
    small = font(BARLOW, 14.5)
    edge = GTR_MAJOR_IN - 5.0
    unit_at = None
    for v in labels:
        a = gtr_angle(v, kind)
        isbig = (v in GTR_KMH_BIG) if metric else v > 0
        f = big if isbig else small
        sv = "%d" % v
        r = inset_radius(f, sv, a, edge if isbig else edge - 1.0)
        x, y = pol(C, C, r, a)
        # thin black outline keeps the numerals clear of the carbon weave
        cv.text(x, y, sv, f, BLACK, stroke=1.6)
        cv.text(x, y, sv, f, WHITE)
        if v == (280 if metric else 180):
            unit_at = (x, y)
    x, y = unit_at
    unit = "km/h" if metric else "MPH"
    cv.text(x, y + 15, unit, font(BARLOW_M, 10), BLACK, stroke=1.4)
    cv.text(x, y + 15, unit, font(BARLOW_M, 10), WHITE)
    return cv


def gtr_to_watch(cv):
    # Plain dark face, as on the standard car. carbon() above is kept for
    # reference (it's the NISMO / later-model look) but not used.
    return cv.to_watch()


def gtr_live(cv, value, kind, stale):
    """Mirror of GtrFace.drawLive (approximate, for previews)."""
    if stale:
        cv.rect(C + 50 - 15, C + 16 - 8, 30, 16, fill=BLACK)
        cv.text(C + 50, C + 16, "GPS", font(BARLOW, 12), AMBER)
    a = gtr_angle(value, kind)
    # glowing orange-red needle: red edge, orange body, pale core
    needle(cv, C, C, a, GTR_NEEDLE_LEN, 0, 4.2, 1.5, RED)
    needle(cv, C, C, a, GTR_NEEDLE_LEN - 1, 0, 3.0, 1.0, (255, 85, 0, 255))
    needle(cv, C, C, a, GTR_NEEDLE_LEN - 8, 0, 0.8, 0.5, (255, 170, 85, 255))
    # small dark hub with a bright rim
    cv.disc(C, C, GTR_HUB_R + 1.6, SILVER)
    cv.disc(C, C, GTR_HUB_R, BLACK)
    cv.ring(C, C, GTR_HUB_R - 5, 1.0, GRAPHITE)


# ================================================================ DIGITAL
# Approximation of DigitalFace.mc for the preview sheet only (the watch uses
# its own system fonts, so sizes here are close, not exact).

def digital_raw(value, unit, max_value):
    sysf = "/usr/share/fonts/truetype/liberation/LiberationSans-Bold.ttf"
    def f(px):
        return ImageFont.truetype(sysf, int(px * SS))
    cv = Canvas()
    cv.text(C, 25, "10:42", f(19), SILVER)
    # GPS bars + label
    x0 = C - 30
    for i in range(4):
        bh = 4 + i * 3
        cv.rect(x0 + i * 6, 66 - bh, 4, bh, fill=(0, 255, 0, 255))
    cv.text(C + 14, 60, "GPS", f(19), (0, 255, 0, 255))
    cv.text(C, 129, "%.1f" % value, f(96), WHITE)
    cv.text(C, 190, unit, f(25), SILVER)
    cv.text(C, 231, "MAX %.1f" % max_value if max_value < 99.95 else "MAX %d" % round(max_value), f(22), (255, 85, 0, 255))
    return cv.to_watch()


def digital_preview(value, unit, max_value):
    return framed(digital_raw(value, unit, max_value))


# ================================================================ output

def two_pass(base, overlay):
    """Dither the solid fills, then lay the artwork over them and snap that
    to the nearest palette colour, so text and edges stay crisp."""
    img = base.to_watch(Image.new("L", (N, N), 255)).convert("RGBA")
    top = overlay.img.convert("RGBa").resize((N, N), Image.LANCZOS).convert("RGBA")
    img.alpha_composite(top)
    return quantize(img.convert("RGB"))


def save_resource(cv, name):
    if isinstance(cv, Image.Image):
        img = cv
    elif isinstance(cv, tuple):
        img = two_pass(*cv)
    else:
        img = cv.to_watch()
    path = os.path.join(DRAW_OUT, name)
    img.save(path)
    return img


def framed(img):
    """Round-mask a 280px image on a dark card and upscale 2x for viewing."""
    mask = Image.new("L", (N, N), 0)
    ImageDraw.Draw(mask).ellipse([0, 0, N - 1, N - 1], fill=255)
    out = Image.new("RGB", (N + 40, N + 40), (24, 24, 24))
    out.paste(img, (20, 20), mask)
    return out.resize(((N + 40) * 2, (N + 40) * 2), Image.NEAREST)


def composite(dial_img, live_fn):
    """Dial bitmap plus the live parts, as the watch shows it (280 px)."""
    cv = Canvas()
    cv.img = dial_img.convert("RGBA").resize((N * SS, N * SS), Image.NEAREST)
    cv.d = ImageDraw.Draw(cv.img)
    live_fn(cv)
    return cv.to_watch()


def preview(dial_img, live_fn):
    return framed(composite(dial_img, live_fn))


# ---------------------------------------------------------------- home screen
THUMB = 140                # LIVE: HomeView thumbnail size


def thumbnail(img280, name):
    """Small round picture of a style for the home screen carousel."""
    t = quantize(img280.resize((THUMB, THUMB), Image.LANCZOS))
    mask = Image.new("L", (THUMB, THUMB), 0)
    ImageDraw.Draw(mask).ellipse([0, 0, THUMB - 1, THUMB - 1], fill=255)
    out = Image.new("RGB", (THUMB, THUMB), (0, 0, 0))
    out.paste(t, (0, 0), mask)
    out.save(os.path.join(DRAW_OUT, name))
    return out


HOME_TITLES = ["Acura RSX", "Lexus IS300", "Lexus IS F", "Nissan GT-R", "Digital"]   # LIVE
HOME_SUBTITLES = ["2002-06", "Flight", "2008-10", "R35", "Speed + max"]              # LIVE


def home_preview(thumb, index, unit, gps_ok=True):
    """Approximation of HomeView.mc (system fonts are stand-ins)."""
    sysf = "/usr/share/fonts/truetype/liberation/LiberationSans-Bold.ttf"
    def f(px):
        return ImageFont.truetype(sysf, int(px * SS))
    cv = Canvas()
    cv.text(C, 22, "SPEEDO", f(15), SILVER)
    col = (0, 255, 0, 255) if gps_ok else AMBER
    label = "GPS ready" if gps_ok else "Finding GPS"
    tw = f(15).getlength(label) / SS
    total = 8 + 5 + tw                       # dot, gap, text (LIVE: HomeView)
    cv.disc(C - total / 2 + 4, 45, 4, col)
    cv.text(C - total / 2 + 13 + tw / 2, 45, label, f(15), col)
    cv.img.paste(thumb.resize((THUMB * SS, THUMB * SS), Image.NEAREST), (int((C - THUMB / 2) * SS), 62 * SS))
    cv.text(C, 218, HOME_TITLES[index], f(22), WHITE)
    cv.text(C, 246, HOME_SUBTITLES[index] + " / " + unit, f(15), SILVER)
    for i in range(5):
        y = C - 24 + i * 12
        if i == index:
            cv.disc(N - 18, y, 4, WHITE)
        else:
            cv.disc(N - 18, y, 2.5, GRAPHITE)
    # START hint next to the START button (about 2 o'clock)
    tx, ty = pol(C, C, 122, 30.0)
    cv.poly([(tx - 4, ty - 6), (tx + 5, ty), (tx - 4, ty + 6)], WHITE)
    return framed(cv.to_watch())


def main():
    kmh = float(sys.argv[1]) if len(sys.argv) > 1 else 87.0
    mph = kmh / KMH_PER_MPH
    os.makedirs(DRAW_OUT, exist_ok=True)
    os.makedirs(DOC_OUT, exist_ok=True)

    dials = {
        "red": save_resource(red_dial("metric"), "dial_red.png"),
        "red_mph": save_resource(red_dial("us"), "dial_red_mph.png"),
        "chrono": save_resource(chrono_dial("metric"), "dial_chrono.png"),
        "chrono_mph": save_resource(chrono_dial("us"), "dial_chrono_mph.png"),
        "isf": save_resource(isf_dial("metric"), "dial_isf.png"),
        "isf_mph": save_resource(isf_dial("us"), "dial_isf_mph.png"),
        "gtr": save_resource(gtr_to_watch(gtr_dial("metric")), "dial_gtr.png"),
        "gtr_mph": save_resource(gtr_to_watch(gtr_dial("us")), "dial_gtr_mph.png"),
    }

    shots = [
        ("preview-red.png", "red", lambda cv: red_live(cv, kmh, RS_MAX["metric"], False)),
        ("preview-chrono.png", "chrono", lambda cv: chrono_live(cv, kmh, CH_MAX["metric"], False)),
        ("preview-isf.png", "isf", lambda cv: isf_live(cv, kmh, ISF_MAX["metric"], False)),
        ("preview-gtr.png", "gtr", lambda cv: gtr_live(cv, kmh, "metric", False)),
        ("preview-red-mph.png", "red_mph", lambda cv: red_live(cv, mph, RS_MAX["us"], False)),
        ("preview-chrono-mph.png", "chrono_mph", lambda cv: chrono_live(cv, mph, CH_MAX["us"], False)),
        ("preview-isf-mph.png", "isf_mph", lambda cv: isf_live(cv, mph, ISF_MAX["us"], False)),
        ("preview-gtr-mph.png", "gtr_mph", lambda cv: gtr_live(cv, mph, "us", False)),
    ]
    imgs = []
    for name, key, fn in shots:
        img = preview(dials[key], fn)
        img.save(os.path.join(DOC_OUT, name))
        imgs.append(img)

    # home-screen thumbnails: every style in both units, needle mid-scale
    thumbs = [
        thumbnail(composite(dials["red"], lambda cv: red_live(cv, kmh, RS_MAX["metric"], False)), "thumb_red.png"),
        thumbnail(composite(dials["chrono"], lambda cv: chrono_live(cv, kmh, CH_MAX["metric"], False)), "thumb_chrono.png"),
        thumbnail(composite(dials["isf"], lambda cv: isf_live(cv, kmh, ISF_MAX["metric"], False)), "thumb_isf.png"),
        thumbnail(composite(dials["gtr"], lambda cv: gtr_live(cv, kmh, "metric", False)), "thumb_gtr.png"),
        thumbnail(digital_raw(kmh, "km/h", 112.0), "thumb_digital.png"),
    ]
    thumbnail(composite(dials["red_mph"], lambda cv: red_live(cv, mph, RS_MAX["us"], False)), "thumb_red_mph.png")
    thumbnail(composite(dials["chrono_mph"], lambda cv: chrono_live(cv, mph, CH_MAX["us"], False)), "thumb_chrono_mph.png")
    thumbnail(composite(dials["isf_mph"], lambda cv: isf_live(cv, mph, ISF_MAX["us"], False)), "thumb_isf_mph.png")
    thumbnail(composite(dials["gtr_mph"], lambda cv: gtr_live(cv, mph, "us", False)), "thumb_gtr_mph.png")
    thumbnail(digital_raw(mph, "mph", 112.0 / KMH_PER_MPH), "thumb_digital_mph.png")
    homes = [home_preview(t, i, "km/h", gps_ok=(i != 0)) for i, t in enumerate(thumbs)]
    hw, hh = homes[0].size
    hsheet = Image.new("RGB", (hw * 5, hh), (24, 24, 24))
    for i, img in enumerate(homes):
        hsheet.paste(img, (i * hw, 0))
    hsheet.save(os.path.join(DOC_OUT, "home.png"))

    dig = digital_preview(kmh, "km/h", 112.0)
    dig_us = digital_preview(mph, "mph", 112.0 / KMH_PER_MPH)
    dig.save(os.path.join(DOC_OUT, "preview-digital.png"))
    dig_us.save(os.path.join(DOC_OUT, "preview-digital-mph.png"))
    imgs = imgs[:4] + [dig] + imgs[4:] + [dig_us]

    # sheet: km/h on top, US MPH below; RSX, IS300, IS F, GT-R, Digital
    w, h = imgs[0].size
    sheet = Image.new("RGB", (w * 5, h * 2), (24, 24, 24))
    for i, img in enumerate(imgs):
        sheet.paste(img, ((i % 5) * w, (i // 5) * h))
    sheet.save(os.path.join(DOC_OUT, "previews.png"))
    print("dials + previews written")


if __name__ == "__main__":
    main()
