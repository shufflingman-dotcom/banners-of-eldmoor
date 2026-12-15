"""Bakes Ollie's painted map art (art_src/map) into the sizes the game ships (assets/map).

Sprites are halved: still sharp at the closest zoom on a retina phone, a quarter of the memory.
Ground tiles go to 512 x 512 with a wrap-aware resize so they stay seamless.
Run: python3 tools/art/build_map_art.py   (needs pillow, numpy)
"""
import glob, os
import numpy as np
from PIL import Image

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
SRC = os.path.join(ROOT, "art_src", "map")
OUT = os.path.join(ROOT, "assets", "map")
GROUND_PX = 512


def seamless_resize(im: Image.Image, size: int) -> Image.Image:
    a = np.asarray(im.convert("RGB"))
    # Some tiles repeat their first row/column at the far edge; drop it so the period is exact.
    if np.array_equal(a[:, 0], a[:, -1]):
        a = a[:, :-1]
    if np.array_equal(a[0], a[-1]):
        a = a[:-1]
    h, w = a.shape[:2]
    big = Image.fromarray(np.tile(a, (3, 3, 1)))
    big = big.resize((size * 3, size * 3), Image.LANCZOS)
    return big.crop((size, size, size * 2, size * 2))


def main() -> None:
    os.makedirs(os.path.join(OUT, "sprites"), exist_ok=True)
    os.makedirs(os.path.join(OUT, "ground"), exist_ok=True)
    for f in sorted(glob.glob(os.path.join(SRC, "sprites", "*.png"))):
        im = Image.open(f).convert("RGBA")
        out = im.resize((max(1, round(im.width / 2)), max(1, round(im.height / 2))), Image.LANCZOS)
        if os.path.basename(f).startswith("castle_") and out.width == out.height:
            # Castles are loaded one by one with mipmaps, so they must be a power of two
            # (iPhone draws nothing otherwise; see tools/art/pot_guard.py).
            side = 1 << (out.width.bit_length() - 1)
            out = out.resize((side, side), Image.LANCZOS)
        out.save(os.path.join(OUT, "sprites", os.path.basename(f)), optimize=True)
    for f in sorted(glob.glob(os.path.join(SRC, "ground", "*.png"))):
        seamless_resize(Image.open(f), GROUND_PX).save(os.path.join(OUT, "ground", os.path.basename(f)), optimize=True)
    print("built", len(glob.glob(os.path.join(OUT, "sprites", "*.png"))), "sprites,",
          len(glob.glob(os.path.join(OUT, "ground", "*.png"))), "ground tiles")


if __name__ == "__main__":
    main()
