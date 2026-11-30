#!/usr/bin/env python3
"""Render the static gauge dials as watch-ready bitmaps, plus previews.

The analog faces are drawn here, not on the watch, so they can use real
typefaces, rotated numerals, glow and dithered colours. The watch draws the
dial bitmap and then only the moving parts (needles, hubs, sub-dial hands).

Outputs
  resources/drawables/dial_red.png        RSX dial, km/h (fenix 7X Pro, 280x280)
  resources/drawables/dial_red_mph.png    RSX dial, US MPH
  resources/drawables/dial_chrono.png     IS300 dial, km/h
  resources/drawables/dial_chrono_mph.png IS300 dial, US MPH (with km/h inner scale)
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


# ================================================================ RED SPORT
# Silver face, red-lit markings. 0 at 6 o'clock, 270 deg clockwise sweep.
# Metric (JDM/Euro) dial 0-180 km/h; US dial 0-160 MPH.

RS_START, RS_SWEEP = -90.0, 270.0                    # LIVE (RedFace.mc)
RS_MAX = {"metric": 180.0, "us": 160.0}              # LIVE
RS_UNIT = {"metric": "km/h", "us": "MPH"}
RS_FACE_R = 137
RS_RING_R = 126.5          # thin red ring along the outside of the scale
RS_MAJOR = (126.5, 111.0, 4.5)   # outer r, inner r, width  (every 20)
RS_MINOR = (126.5, 118.0, 2.5)   # every 10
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
    for i in range(0, int(mx / 10) + 1):
        v = i * 10.0
        a = rs_angle(v, mx)
        o, n, w = RS_MAJOR if i % 2 == 0 else RS_MINOR
        red.bar(C, C, n, o, a, w, RED)
    f = font(MICHROMA, RS_NUM_PX)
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

    if kind == "us":
        # US cluster: orange km/h scale inside, numerals every 20, dots between
        fo = font(SAIRA_SC, 11)
        for i in range(1, 27):
            a = ch_angle(i * 10 / KMH_PER_MPH, mx, clamp=False)
            x, y = pol(C, C, CH_TRACK_R, a)
            if i % 2 == 0:
                cv.text(x, y, "%d" % (i * 10), fo, ORANGE, rot=a - 90.0)
            else:
                cv.disc(x, y, 1.3, ORANGE)
        a = ch_angle(260 / KMH_PER_MPH, mx, clamp=False) - 14.0
        x, y = pol(C, C, CH_TRACK_R, a)
        cv.text(x, y, "km/h", font(SAIRA_SC, 10), ORANGE, rot=a - 90.0)
    else:
        # km/h-only dial: orange track of dots, bigger at every 20
        for i in range(0, 27):
            x, y = pol(C, C, CH_TRACK_R, ch_angle(i * 10, mx))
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


# ================================================================ output

def two_pass(base, overlay):
    """Dither the solid fills, then lay the artwork over them and snap that
    to the nearest palette colour, so text and edges stay crisp."""
    img = base.to_watch(Image.new("L", (N, N), 255)).convert("RGBA")
    top = overlay.img.convert("RGBa").resize((N, N), Image.LANCZOS).convert("RGBA")
    img.alpha_composite(top)
    return quantize(img.convert("RGB"))


def save_resource(cv, name):
    img = two_pass(*cv) if isinstance(cv, tuple) else cv.to_watch()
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


def preview(dial_img, live_fn):
    cv = Canvas()
    cv.img = dial_img.convert("RGBA").resize((N * SS, N * SS), Image.NEAREST)
    cv.d = ImageDraw.Draw(cv.img)
    live_fn(cv)
    return framed(cv.to_watch())


def main():
    kmh = float(sys.argv[1]) if len(sys.argv) > 1 else 87.0
    mph = kmh / KMH_PER_MPH
    os.makedirs(DRAW_OUT, exist_ok=True)
    os.makedirs(DOC_OUT, exist_ok=True)

    red = save_resource(red_dial("metric"), "dial_red.png")
    red_us = save_resource(red_dial("us"), "dial_red_mph.png")
    chrono = save_resource(chrono_dial("metric"), "dial_chrono.png")
    chrono_us = save_resource(chrono_dial("us"), "dial_chrono_mph.png")

    shots = {
        "preview-red.png": preview(red, lambda cv: red_live(cv, kmh, RS_MAX["metric"], False)),
        "preview-chrono.png": preview(chrono, lambda cv: chrono_live(cv, kmh, CH_MAX["metric"], False)),
        "preview-red-mph.png": preview(red_us, lambda cv: red_live(cv, mph, RS_MAX["us"], False)),
        "preview-chrono-mph.png": preview(chrono_us, lambda cv: chrono_live(cv, mph, CH_MAX["us"], False)),
        "preview-red-nogps.png": preview(red, lambda cv: red_live(cv, 0, RS_MAX["metric"], True)),
        "preview-chrono-nogps.png": preview(chrono, lambda cv: chrono_live(cv, 0, CH_MAX["metric"], True)),
    }
    for name, img in shots.items():
        img.save(os.path.join(DOC_OUT, name))

    # sheet: metric on top, US (MPH) below
    w, h = shots["preview-red.png"].size
    sheet = Image.new("RGB", (w * 2, h * 2), (24, 24, 24))
    sheet.paste(shots["preview-red.png"], (0, 0))
    sheet.paste(shots["preview-chrono.png"], (w, 0))
    sheet.paste(shots["preview-red-mph.png"], (0, h))
    sheet.paste(shots["preview-chrono-mph.png"], (w, h))
    sheet.save(os.path.join(DOC_OUT, "previews.png"))
    print("dials + previews written")


if __name__ == "__main__":
    main()
