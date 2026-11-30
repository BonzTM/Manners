"""The Neon combat card's texture: one painting, cut square and written as a power-of-two TGA.

    python tools/make_neon_card.py           # Textures/Cards/Card_neon.tga, prints the inner square
    python tools/make_neon_card.py --check   # is the shipped file current? exit 1 if not

THE SOURCE. art/looks/neon-card/final.jpg (2048 x 2048): a square double red neon
line with its bloom on pure black. Neither the painting nor art/ ships.

WHAT IT DOES.
  1. Finds the frame's lines: along the picture's middle row and column the red
     channel runs bright (LINE_MIN or more) in two bands a side; the outermost
     edge of the outer band and the innermost edge of the inner band, averaged
     over the four sides, are the frame's outer and inner squares.
  2. Crops a square round the frame, centred on it, with MARGIN of the frame's
     width left on each side so the bloom is kept.
  3. Keeps black as black: the painting's faint floor (JPEG noise, the bloom's
     tail) is taken off and the last EDGE of the crop is faded to nothing, so the
     texture's border is exactly black. The game draws it with ADD blending, where
     black adds nothing and only the light shows. Alpha is opaque.
  4. Scales to SIZE x SIZE (a power of two) and writes the 32-bit TGA.
  5. Prints the inner square's left, top, right and bottom as fractions of the
     texture, and the outer square's: the Lua (Modules/Combat/MomentsCard.lua,
     NEON_INNER) holds the inner four, the spell's icon fills that square.

--check rebuilds the texture in memory and compares it with the file on disk and
the numbers with the ones the Lua holds. Deterministic on one machine (Pillow's
JPEG decoder and its resampling). Needs Pillow and numpy.
"""
import argparse
import io
import os
import re
import sys

import numpy as np
from PIL import Image

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
SRC = os.path.join(ROOT, "art", "looks", "neon-card", "final.jpg")
OUT = os.path.join(ROOT, "Textures", "Cards", "Card_neon.tga")
LUA = os.path.join(ROOT, "Modules", "Combat", "MomentsCard.lua")

SIZE = 256
# A red value this bright is the line's own light, not its bloom.
LINE_MIN = 200
# The bloom kept past the outer line, as a share of the frame's width.
MARGIN = 0.17
# The painting's floor taken off (of 255), and the share of the crop faded at each edge.
FLOOR = 6
EDGE = 0.06


def runs(line):
    """The [start, end] pairs where a line of red values stays at LINE_MIN or more."""
    on = line >= LINE_MIN
    out, start = [], None
    for i, v in enumerate(on):
        if v and start is None:
            start = i
        elif not v and start is not None:
            out.append((start, i - 1))
            start = None
    if start is not None:
        out.append((start, len(on) - 1))
    return out


def frame(red):
    """(outer0, outer1, inner0, inner1): the frame's squares, in picture pixels."""
    n = red.shape[0]
    mid = n // 2
    outer0, outer1, inner0, inner1 = [], [], [], []
    for line in (red[mid, :], red[:, mid]):
        r = runs(line)
        left = [x for x in r if x[1] < mid]
        right = [x for x in r if x[0] > mid]
        if len(left) < 2 or len(right) < 2:
            sys.exit("make_neon_card: no double line found along the middle of the painting")
        outer0.append(left[0][0])
        outer1.append(right[-1][1])
        inner0.append(left[-1][1] + 1)
        inner1.append(right[0][0] - 1)
    return (sum(outer0) / 2.0, sum(outer1) / 2.0, sum(inner0) / 2.0, sum(inner1) / 2.0)


def build():
    """(tga bytes, numbers): the texture and the fractions the Lua holds."""
    img = Image.open(SRC).convert("RGB")
    arr = np.asarray(img).astype(np.float64)
    o0, o1, i0, i1 = frame(arr[..., 0])
    centre = (o0 + o1) / 2.0
    half = (o1 - o0) / 2.0 + (o1 - o0) * MARGIN
    c0 = int(round(centre - half))
    c1 = int(round(centre + half))
    crop = arr[c0:c1, c0:c1, :]
    side = crop.shape[0]
    # Black stays black: the floor off, and a fade to nothing at the border.
    crop = np.clip(crop - FLOOR, 0, None) * (255.0 / (255.0 - FLOOR))
    ramp = np.ones(side)
    k = max(1, int(side * EDGE))
    t = (np.arange(k) + 0.5) / k
    t = t * t * (3 - 2 * t)
    ramp[:k] = t
    ramp[-k:] = t[::-1]
    crop = crop * ramp[:, None, None] * ramp[None, :, None]
    small = Image.fromarray(np.clip(crop + 0.5, 0, 255).astype(np.uint8), "RGB").resize(
        (SIZE, SIZE), Image.LANCZOS)
    rgba = np.dstack([np.asarray(small), np.full((SIZE, SIZE), 255, np.uint8)])
    buf = io.BytesIO()
    Image.fromarray(rgba, "RGBA").save(buf, "TGA", compression=None)
    nums = {
        "inner": ((i0 - c0) / side, (i0 - c0) / side, (i1 + 1 - c0) / side, (i1 + 1 - c0) / side),
        "outer": ((o0 - c0) / side, (o0 - c0) / side, (o1 + 1 - c0) / side, (o1 + 1 - c0) / side),
    }
    return buf.getvalue(), nums


def fmt(box):
    return "{ l = %.4f, t = %.4f, r = %.4f, b = %.4f }" % box


def main():
    ap = argparse.ArgumentParser(description=__doc__.split("\n")[0])
    ap.add_argument("--check", action="store_true", help="say whether the shipped file is current")
    args = ap.parse_args()
    data, nums = build()
    if args.check:
        bad = []
        if not os.path.exists(OUT) or open(OUT, "rb").read() != data:
            bad.append("Textures/Cards/Card_neon.tga is not what the painting makes")
        with open(LUA, encoding="utf-8") as f:
            text = f.read()
        found = re.search(r"NEON_INNER = (\{[^}]*\})", text)
        if not found or found.group(1) != fmt(nums["inner"]):
            bad.append("MomentsCard.lua's NEON_INNER is not " + fmt(nums["inner"]))
        for line in bad:
            print("stale: " + line)
        if bad:
            return 1
        print("neon card: current")
        return 0
    os.makedirs(os.path.dirname(OUT), exist_ok=True)
    with open(OUT, "wb") as f:
        f.write(data)
    print("wrote %s (%d bytes)" % (os.path.relpath(OUT, ROOT), len(data)))
    print("NEON_INNER = " + fmt(nums["inner"]))
    print("outer      = " + fmt(nums["outer"]))
    return 0


if __name__ == "__main__":
    sys.exit(main())
