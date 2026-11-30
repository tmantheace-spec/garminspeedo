#!/usr/bin/env python3
"""Animated preview of the four gauges during a simulated drive.

Reproduces the watch's timing: one GPS speed per second, the SpeedModel
smoothing (70 % newest sample), and SpeedoView's needle easing (35 % of the
remaining gap every 100 ms). Writes docs/drive.gif.

Usage:  python3 tools/animate_preview.py
"""
import os
import sys

from PIL import Image

sys.path.insert(0, os.path.dirname(__file__))
import make_dials as md  # noqa: E402

# GPS speed once a second (km/h): pull away, cruise, brake to a stop
DRIVE = [0, 0, 6, 18, 32, 46, 59, 71, 83, 94, 104, 113, 120, 125, 127, 128,
         127, 128, 126, 112, 92, 70, 48, 28, 12, 3, 0, 0, 0]

SMOOTHING = 0.7        # SpeedModel.SMOOTHING
EASE = 0.35            # SpeedoView.onTick
STOP_KMH = 0.3 * 3.6   # SpeedModel.STOP_THRESHOLD


def needle_track():
    """Needle position (km/h) every 100 ms, as the watch would show it."""
    speed = 0.0
    shown = 0.0
    out = []
    for s in DRIVE:
        speed = SMOOTHING * s + (1 - SMOOTHING) * speed
        target = speed if speed >= STOP_KMH else 0.0
        for _ in range(10):
            diff = target - shown
            shown = target if abs(diff) <= 0.02 * 3.6 else shown + diff * EASE
            out.append(shown)
    return out


def main():
    dials = {
        "red": Image.open(os.path.join(md.DRAW_OUT, "dial_red.png")).convert("RGB"),
        "chrono": Image.open(os.path.join(md.DRAW_OUT, "dial_chrono.png")).convert("RGB"),
        "isf": Image.open(os.path.join(md.DRAW_OUT, "dial_isf.png")).convert("RGB"),
        "gtr": Image.open(os.path.join(md.DRAW_OUT, "dial_gtr.png")).convert("RGB"),
    }
    track = needle_track()
    frames = []
    for i, kmh in enumerate(track):
        if i % 2:          # 5 fps in the GIF keeps the file small
            continue
        tiles = [
            md.preview(dials["red"], lambda cv: md.red_live(cv, kmh, md.RS_MAX["metric"], False)),
            md.preview(dials["chrono"], lambda cv: md.chrono_live(cv, kmh, md.CH_MAX["metric"], False)),
            md.preview(dials["isf"], lambda cv: md.isf_live(cv, kmh, md.ISF_MAX["metric"], False)),
            md.preview(dials["gtr"], lambda cv: md.gtr_live(cv, kmh, "metric", False)),
        ]
        w, h = tiles[0].size[0] // 2, tiles[0].size[1] // 2
        frame = Image.new("RGB", (w * 2, h * 2), (24, 24, 24))
        for k, t in enumerate(tiles):
            frame.paste(t.resize((w, h), Image.NEAREST), ((k % 2) * w, (k // 2) * h))
        frames.append(frame.convert("P", palette=Image.ADAPTIVE, colors=64))
    out = os.path.join(md.DOC_OUT, "drive.gif")
    frames[0].save(out, save_all=True, append_images=frames[1:], duration=200, loop=0, optimize=True)
    print("wrote", out, len(frames), "frames")


if __name__ == "__main__":
    main()
