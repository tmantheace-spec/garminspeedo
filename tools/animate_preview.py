#!/usr/bin/env python3
"""Animated preview of the four gauges during a simulated drive.

Reproduces the watch: one GPS speed per second, the SpeedModel smoothing
(70 % newest sample), and SpeedoView's needle motion at 20 frames/s -- each
reading ramped in over a second and followed by a critically damped spring.
Writes docs/drive.gif at the same 20 frames/s.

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
STOP_KMH = 0.3 * 3.6   # SpeedModel.STOP_THRESHOLD
FRAME_MS = 50          # SpeedoView.FRAME_MS
RAMP_MS = 1000         # SpeedoView.RAMP_MS
SPRING_W = 9.0         # SpeedoView.SPRING_W


def needle_track():
    """Needle position (km/h) every frame, as SpeedoView.onTick computes it."""
    speed = 0.0
    x = v = 0.0
    frm = to = 0.0
    ramp_start = 0
    out = []
    dt = FRAME_MS / 1000.0

    def goal_at(t):
        f = (t - ramp_start) / RAMP_MS
        return to if f >= 1.0 else frm + (to - frm) * max(f, 0.0)

    t = 0
    for s in DRIVE:
        speed = SMOOTHING * s + (1 - SMOOTHING) * speed
        target = speed if speed >= STOP_KMH else 0.0
        for _ in range(1000 // FRAME_MS):
            if target != to:
                frm, to, ramp_start = goal_at(t), target, t
            g = goal_at(t)
            acc = SPRING_W ** 2 * (g - x) - 2 * SPRING_W * v
            v += acc * dt
            x = max(0.0, x + v * dt)
            out.append(x)
            t += FRAME_MS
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
    for kmh in track:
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
    frames[0].save(out, save_all=True, append_images=frames[1:], duration=FRAME_MS, loop=0, optimize=True)
    print("wrote", out, len(frames), "frames")


if __name__ == "__main__":
    main()
