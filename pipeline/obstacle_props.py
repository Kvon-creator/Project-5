#!/usr/bin/env python3
"""Cut the room obstacles that are not tome walls out of the painted
references, the same way pipeline/cutout_refs.py cuts the characters.

    python pipeline/obstacle_props.py

Writes assets/sprites/refs/candle.png: the great guttering candle from the
top-left of docs/reference/room-painted-interior.png, used by layouts as a
"candle" fixture (a fixed obstacle, like a tome wall). The candle is not the
explosive barrel - that is the caged lamp - so it is wax and flame with no
cage, and sits on its own pool of wax.

Masking: the wall's warm glow sits too close to the wax shadows for the
colour key cutout_refs.py uses on its own, so the silhouette starts as a
hand-traced polygon (CANDLE_OUTLINE) plus a teardrop for the flame, and a
colour-key flood from outside that polygon then takes away any wall the
trace let in (the ink outline stops it at the wax). Needs Pillow + numpy.
"""
import os
import sys

from collections import deque

import numpy as np
from PIL import Image, ImageDraw, ImageFilter

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
REF = os.path.join(ROOT, "docs", "reference")
OUT = os.path.join(ROOT, "assets", "sprites", "refs")

CANDLE_SRC = "room-painted-interior.png"
CANDLE_BOX = (182, 0, 298, 116)       # source pixels, 1024 x 572
CANDLE_HEIGHT = 66                    # game px; a tome wall is 52
WORK_SCALE = 4


# The candle's silhouette in source pixels, traced by hand: the wall's warm
# glow is too close to the wax shadows for a colour key to separate them.
CANDLE_OUTLINE = [
    (193, 15), (204, 13), (215, 16), (224, 20), (236, 20), (247, 20), (256, 22),
    (257, 40), (256, 62), (261, 79), (270, 93), (285, 104), (287, 110),
    (272, 114), (245, 114), (215, 114), (196, 113), (189, 104), (193, 86),
    (194, 60), (192, 35),
]
# The flame: a teardrop above the wick, without the halo.
CANDLE_FLAME = (229.5, 11.0, 4.5, 10.5)   # centre x, y, half width, half height


def candle():
    src = Image.open(os.path.join(REF, CANDLE_SRC)).convert("RGB")
    k = WORK_SCALE
    x0, y0, x1, y1 = CANDLE_BOX
    im = src.crop(CANDLE_BOX).resize(((x1 - x0) * k, (y1 - y0) * k), Image.LANCZOS)
    mask = Image.new("L", im.size, 0)
    d = ImageDraw.Draw(mask)
    d.polygon([((x - x0) * k, (y - y0) * k) for x, y in CANDLE_OUTLINE], fill=255)
    cx, cy, hw, hh = CANDLE_FLAME
    d.ellipse(((cx - hw - x0) * k, (cy - hh - y0) * k, (cx + hw - x0) * k, (cy + hh - y0) * k), fill=255)
    # Wall that the trace let in: flood from outside the polygon through
    # wall-coloured pixels. The ink outline stops it at the wax.
    rgb = np.asarray(im).astype(np.int16)
    val = rgb.sum(-1) // 3
    sat = rgb.max(-1) - rgb.min(-1)
    wall = (val > 40) & (val < 112) & (sat < 75)
    inside = np.asarray(mask) > 0
    seen = ~inside
    h, w = inside.shape
    q = deque(zip(*np.nonzero(~inside)))
    while q:
        y, x = q.popleft()
        for ny, nx in ((y - 1, x), (y + 1, x), (y, x - 1), (y, x + 1)):
            if 0 <= ny < h and 0 <= nx < w and not seen[ny, nx] and wall[ny, nx]:
                seen[ny, nx] = True
                q.append((ny, nx))
    keep = inside & ~seen
    mask = Image.fromarray((keep * 255).astype(np.uint8)).filter(ImageFilter.GaussianBlur(1.5 * k / 4))
    rgba = im.convert("RGBA")
    rgba.putalpha(mask)
    rgba = rgba.crop(rgba.getbbox())
    s = CANDLE_HEIGHT / rgba.height
    out = rgba.resize((max(1, round(rgba.width * s)), CANDLE_HEIGHT), Image.LANCZOS)
    path = os.path.join(OUT, "candle.png")
    out.save(path)
    print(f"  candle     {out.width} x {out.height} <- {CANDLE_SRC} {CANDLE_BOX}")


def main():
    os.makedirs(OUT, exist_ok=True)
    candle()


if __name__ == "__main__":
    sys.exit(main())
