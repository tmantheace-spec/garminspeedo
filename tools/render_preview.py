#!/usr/bin/env python3
"""Approximate previews of the three Speedo faces at fenix 7X Pro size.

This mirrors the drawing code in source/faces/*.mc closely enough to judge
layout and colour, but it is NOT the real renderer: fonts are stand-ins for
Garmin's system fonts, so text widths/heights will differ a little.
The Connect IQ simulator is the source of truth.

Usage:  python3 tools/render_preview.py [speed_kmh]   -> docs/preview-*.png
"""
import math
import os
import sys
import time

from PIL import Image, ImageDraw, ImageFont

W = H = 280          # fenix 7X Pro
SS = 4               # supersampling for smooth edges
OUT = os.path.join(os.path.dirname(__file__), "..", "docs")

FONT_PATH = "/usr/share/fonts/truetype/liberation/LiberationSans-Bold.ttf"
# Rough stand-ins for Garmin font sizes on a 280 px fenix (pixel size, line height)
FONTS = {"XTINY": (19, 26), "TINY": (22, 29), "SMALL": (25, 32), "NUMBER_THAI_HOT": (96, 100)}

UNIT_FACTORS = [3.6, 1.0, 0.06]
UNIT_LABELS = ["km/h", "m/s", "km/min"]


def font(name):
    return ImageFont.truetype(FONT_PATH, FONTS[name][0] * SS)


def font_height(name):
    return FONTS[name][1]


def hexc(c):
    return ((c >> 16) & 255, (c >> 8) & 255, c & 255)


class Dc:
    def __init__(self):
        self.img = Image.new("RGB", (W * SS, H * SS), (0, 0, 0))
        self.d = ImageDraw.Draw(self.img)
        self.color = (255, 255, 255)
        self.pen = 1

    def set_color(self, c):
        self.color = hexc(c)

    def clear(self, c=0):
        self.d.rectangle([0, 0, W * SS, H * SS], fill=hexc(c))

    def fill_circle(self, x, y, r):
        self.d.ellipse([(x - r) * SS, (y - r) * SS, (x + r) * SS, (y + r) * SS], fill=self.color)

    def draw_circle(self, x, y, r):
        w = self.pen * SS
        self.d.ellipse([(x - r) * SS - w / 2, (y - r) * SS - w / 2, (x + r) * SS + w / 2, (y + r) * SS + w / 2],
                       outline=self.color, width=int(w))

    def line(self, x1, y1, x2, y2):
        self.d.line([x1 * SS, y1 * SS, x2 * SS, y2 * SS], fill=self.color, width=int(self.pen * SS))

    def polygon(self, pts):
        self.d.polygon([(x * SS, y * SS) for x, y in pts], fill=self.color)

    def rect(self, x, y, w, h, fill=True):
        if fill:
            self.d.rectangle([x * SS, y * SS, (x + w) * SS, (y + h) * SS], fill=self.color)
        else:
            self.d.rectangle([x * SS, y * SS, (x + w) * SS, (y + h) * SS], outline=self.color, width=SS)

    # Garmin drawArc ARC_CLOCKWISE from a to b (math degrees)
    def arc_cw(self, x, y, r, a_start, a_end):
        # PIL angles: degrees clockwise from 3 o'clock
        s = -a_start
        e = -a_end
        while e < s:
            e += 360
        w = self.pen * SS
        self.d.arc([(x - r) * SS - w / 2, (y - r) * SS - w / 2, (x + r) * SS + w / 2, (y + r) * SS + w / 2],
                   s, e, fill=self.color, width=int(w))

    def text(self, x, y, fname, s, justify="center"):
        f = font(fname)
        anchor = "mm" if justify == "center" else "lm"
        self.d.text((x * SS, y * SS), s, font=f, fill=self.color, anchor=anchor)

    def text_width(self, s, fname):
        return font(fname).getlength(s) / SS

    def save(self, path):
        # Round mask like the watch, downsample, quantise to the 64-colour MIP palette
        img = self.img.resize((W, H), Image.LANCZOS)
        px = img.load()
        for j in range(H):
            for i in range(W):
                r, g, b = px[i, j]
                q = lambda v: min(255, int(round(v / 85.0)) * 85)
                px[i, j] = (q(r), q(g), q(b))
        mask = Image.new("L", (W, H), 0)
        ImageDraw.Draw(mask).ellipse([0, 0, W - 1, H - 1], fill=255)
        out = Image.new("RGB", (W + 40, H + 40), (24, 24, 24))
        out.paste(img, (20, 20), mask)
        out = out.resize(((W + 40) * 2, (H + 40) * 2), Image.NEAREST)
        out.save(path)


# ---------- shared gauge helpers (GaugeFace.mc) ----------

def px(cx, r, deg):
    return cx + r * math.cos(math.radians(deg))


def py(cy, r, deg):
    return cy - r * math.sin(math.radians(deg))


def radial(dc, cx, cy, r1, r2, deg):
    dc.line(px(cx, r1, deg), py(cy, r1, deg), px(cx, r2, deg), py(cy, r2, deg))


def needle(dc, cx, cy, deg, length, tail, base_half, tip_half):
    a = math.radians(deg)
    c, s = math.cos(a), math.sin(a)
    tx, ty = cx + c * length, cy - s * length
    bx, by = cx - c * tail, cy + s * tail
    dc.polygon([(bx + s * base_half, by + c * base_half), (tx + s * tip_half, ty + c * tip_half),
                (tx - s * tip_half, ty - c * tip_half), (bx - s * base_half, by - c * base_half)])


def count(span, step):
    return int(round(span / step))


def format_scale(v):
    whole = int(v + 0.001)
    return "%.1f" % v if v - whole > 0.01 else "%d" % whole


class Gauge:
    start = 225.0
    sweep = 270.0

    def angle(self, v, mx):
        f = max(0.0, min(1.0, v / mx))
        return self.start - f * self.sweep


# ---------- Red Sport (RedFace.mc) ----------

class Red(Gauge):
    start, sweep = -90.0, 280.0
    MAX = [180.0, 50.0, 3.0]
    LABEL = [20.0, 5.0, 0.5]
    MINOR = [10.0, 2.5, 0.25]

    def draw(self, dc, units, speed_ms, stale):
        cx = cy = W // 2
        r = W // 2
        mx, label, minor = self.MAX[units], self.LABEL[units], self.MINOR[units]
        dc.clear(0)
        dc.set_color(0xAAAAAA); dc.fill_circle(cx, cy, r - 3)
        dc.set_color(0x555555); dc.pen = 2; dc.draw_circle(cx, cy, r - 3)
        dc.set_color(0xFF0000); dc.pen = 2
        dc.arc_cw(cx, cy, r - 9, self.start, self.start - self.sweep)
        n, per = count(mx, minor), count(label, minor)
        for i in range(n + 1):
            a = self.angle(i * minor, mx)
            if i % per == 0:
                dc.pen = 4; radial(dc, cx, cy, r - 9, r - 22, a)
            else:
                dc.pen = 2; radial(dc, cx, cy, r - 9, r - 16, a)
        labels = count(mx, label)
        f = "SMALL" if labels <= 9 else "TINY"
        nr = r * 0.66
        for i in range(labels + 1):
            v = i * label
            a = self.angle(v, mx) + (11.0 if i == 0 else 0.0)
            lr = r * 0.70 if i == 0 else nr
            x, y = px(cx, lr, a), py(cy, lr, a)
            dc.text(x, y, f, format_scale(v)); dc.text(x + 1, y, f, format_scale(v))
        end = self.angle(mx, mx)
        dc.text(px(cx, nr, end), py(cy, nr, end) + font_height(f) * 0.75, "XTINY", UNIT_LABELS[units])
        dc.set_color(0x000000)
        pa = self.start + 4
        dc.fill_circle(px(cx, r * 0.52, pa), py(cy, r * 0.52, pa), 3)
        # live
        if stale:
            lx, ly = px(cx, r * 0.47, -55), py(cy, r * 0.47, -55)
            lw, lh = dc.text_width("GPS", "XTINY") + 8, font_height("XTINY")
            dc.set_color(0x000000); dc.rect(lx - lw / 2, ly - lh / 2, lw, lh)
            dc.set_color(0xFFAA00)
            dc.text(lx, ly, "XTINY", "GPS")
        v = speed_ms * UNIT_FACTORS[units]
        a = self.angle(v, mx)
        ln = r - 15
        dc.set_color(0xAA0000); needle(dc, cx, cy, a, ln, 0, 5.0, 2.2)
        dc.set_color(0xFF0000); needle(dc, cx, cy, a, ln - 1, 0, 3.5, 1.2)
        hr = int(r * 0.24)
        dc.set_color(0x555555); dc.fill_circle(cx, cy, hr)
        dc.set_color(0x000000); dc.pen = 2
        dc.draw_circle(cx, cy, hr); dc.draw_circle(cx, cy, int(r * 0.15))


# ---------- Chrono (ChronoFace.mc) ----------

class Chrono(Gauge):
    start, sweep = 225.0, 270.0
    MAX = [240.0, 70.0, 4.0]
    LABEL = [20.0, 10.0, 0.5]
    MINOR = [10.0, 5.0, 0.25]

    def draw(self, dc, units, speed_ms, stale, batt=72, quality=4, clock=(10, 42)):
        cx = cy = W // 2
        r = W // 2
        mx, label, minor = self.MAX[units], self.LABEL[units], self.MINOR[units]
        dc.clear(0)
        dc.set_color(0xAAAAAA); dc.fill_circle(cx, cy, r - 1)
        dc.set_color(0x555555); dc.fill_circle(cx, cy, r - 3)
        outer = r * 0.83
        dc.set_color(0xFFFFFF)
        n, per = count(mx, minor), count(label, minor)
        for i in range(n + 1):
            v = i * minor
            a = self.angle(v, mx)
            if i % per == 0:
                dc.text(px(cx, outer, a), py(cy, outer, a), "TINY", format_scale(v))
            else:
                dc.fill_circle(px(cx, outer, a), py(cy, outer, a), 2)
        sec = 1 if units == 0 else 0
        sec_label = 20.0 if sec == 0 else 10.0
        sec_minor = sec_label / 2
        to_primary = UNIT_FACTORS[units] / UNIT_FACTORS[sec]
        inner = r * 0.67
        per_sec = count(sec_label, sec_minor)
        dc.set_color(0xFFAA00)
        i = 1
        while i * sec_minor * to_primary <= mx + 0.001:
            v = i * sec_minor
            a = self.angle(v * to_primary, mx)
            if i % per_sec == 0:
                dc.text(px(cx, inner, a), py(cy, inner, a), "XTINY", "%d" % v)
            else:
                dc.fill_circle(px(cx, inner, a), py(cy, inner, a), 1)
            i += 1
        end_a = self.start - self.sweep - 22
        dc.set_color(0xFFFFFF)
        dc.text(px(cx, outer, end_a), py(cy, outer, end_a), "XTINY", UNIT_LABELS[units])
        dc.set_color(0xFFAA00)
        sa = end_a + 10
        dc.text(px(cx, inner - 2, sa), py(cy, inner - 2, sa), "XTINY", UNIT_LABELS[sec])
        ring_out, ring_in = int(r * 0.58), int(r * 0.54)
        dc.set_color(0xAAAAAA); dc.fill_circle(cx, cy, ring_out)
        dc.set_color(0x555555); dc.pen = 1
        for d in range(0, 360, 3):
            radial(dc, cx, cy, ring_in, ring_out, float(d))
        dc.set_color(0xFFFFAA); dc.fill_circle(cx, cy, ring_in)

        sr = int(r * 0.20)
        top = (cx + int(r * 0.03), cy - int(r * 0.29))
        right = (cx + int(r * 0.30), cy + int(r * 0.03))
        bottom = (cx, cy + int(r * 0.31))

        def face(x, y):
            dc.set_color(0xAAAAAA); dc.fill_circle(x, y, sr + 1)
            dc.set_color(0x555555); dc.fill_circle(x, y, sr)

        def half(x, y):
            face(x, y)
            dc.set_color(0xFFFFFF)
            for k in range(9):
                a = 270.0 - k * 22.5
                if k % 4 == 0:
                    dc.pen = 2; radial(dc, x, y, sr - 2, sr - 8, a)
                else:
                    dc.pen = 1; radial(dc, x, y, sr - 2, sr - 5, a)

        half(*top); half(*right)
        face(*bottom)
        dc.set_color(0xFFFFFF)
        for k in range(12):
            a = 90.0 - k * 30
            if k % 3 == 0:
                dc.pen = 2; radial(dc, bottom[0], bottom[1], sr - 2, sr - 7, a)
            else:
                dc.pen = 1; radial(dc, bottom[0], bottom[1], sr - 2, sr - 5, a)
        # icons
        x, y = top[0] + sr // 3, top[1]
        for k in range(3):
            bh = 3 + k * 2
            dc.rect(x + k * 3, y + 10 - bh, 2, bh)
        x, y = right[0] + sr // 3, right[1]
        dc.rect(x, y + 4, 10, 6, fill=False); dc.rect(x + 10, y + 6, 2, 2)

        def hneedle(x, y, f):
            f = max(0.0, min(1.0, f))
            dc.set_color(0xFFFFFF)
            needle(dc, x, y, 270.0 - f * 180.0, sr - 4, 3, 1.5, 0.7)
            dc.fill_circle(x, y, 2)

        hneedle(*top, 0 if stale else quality / 4.0)
        hneedle(*right, batt / 100.0)
        h, m = clock
        dc.set_color(0xFFFFFF)
        needle(dc, bottom[0], bottom[1], 90.0 - ((h % 12) + m / 60.0) * 30.0, sr * 0.55, 2, 1.8, 1.0)
        needle(dc, bottom[0], bottom[1], 90.0 - m * 6.0, sr - 4, 2, 1.4, 0.6)
        dc.fill_circle(bottom[0], bottom[1], 2)
        if stale:
            dc.set_color(0xFF0000)
            dc.text(cx - int(r * 0.32), cy, "XTINY", "GPS")
        a = self.angle(speed_ms * UNIT_FACTORS[units], mx)
        dc.set_color(0xFF0000); needle(dc, cx, cy, a, r * 0.90, r * 0.14, 2.8, 1.0)
        hr = int(r * 0.065)
        dc.set_color(0xAAAAAA); dc.fill_circle(cx, cy, hr + 2)
        dc.set_color(0x000000); dc.fill_circle(cx, cy, hr)


# ---------- Digital (DigitalFace.mc) ----------

def digital(dc, units, speed_ms, max_ms, clock="10:42"):
    cx = W // 2
    dc.clear(0)
    dc.set_color(0xAAAAAA)
    dc.text(cx, H * 0.06 + font_height("XTINY") / 2, "XTINY", clock)
    # GPS bars (good fix)
    y = int(H * 0.21)
    label = "GPS"
    bars_w = 4 * 4 + 3 * 2
    lw = dc.text_width(label, "XTINY")
    x = cx - (bars_w + 6 + lw) / 2
    for i in range(4):
        bh = 4 + i * 3
        dc.set_color(0x00FF00); dc.rect(x + i * 6, y + 7 - bh, 4, bh)
    dc.text(x + bars_w + 6, y, "XTINY", label, justify="left")
    v = speed_ms * UNIT_FACTORS[units]
    s = "%.2f" % v if units == 2 else ("%.1f" % v if v < 99.95 else "%d" % round(v))
    dc.set_color(0xFFFFFF)
    dc.text(cx, H * 0.46, "NUMBER_THAI_HOT", s)
    dc.set_color(0xAAAAAA)
    dc.text(cx, H * 0.64 + font_height("SMALL") / 2, "SMALL", UNIT_LABELS[units])
    m = max_ms * UNIT_FACTORS[units]
    ms = "%.2f" % m if units == 2 else ("%.1f" % m if m < 99.95 else "%d" % round(m))
    dc.set_color(0xFF5500)
    dc.text(cx, H * 0.79 + font_height("TINY") / 2, "TINY", "MAX " + ms)


def main():
    kmh = float(sys.argv[1]) if len(sys.argv) > 1 else 87.0
    ms = kmh / 3.6
    os.makedirs(OUT, exist_ok=True)
    jobs = [
        ("preview-red.png", lambda dc: Red().draw(dc, 0, ms, False)),
        ("preview-red-nogps.png", lambda dc: Red().draw(dc, 0, 0.0, True)),
        ("preview-chrono.png", lambda dc: Chrono().draw(dc, 0, ms, False)),
        ("preview-chrono-nogps.png", lambda dc: Chrono().draw(dc, 0, 0.0, True)),
        ("preview-digital.png", lambda dc: digital(dc, 0, ms, 112 / 3.6)),
    ]
    for name, fn in jobs:
        dc = Dc()
        fn(dc)
        dc.save(os.path.join(OUT, name))
        print("wrote", name)


if __name__ == "__main__":
    main()
