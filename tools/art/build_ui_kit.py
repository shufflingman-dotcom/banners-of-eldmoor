"""Bakes small copies of Ollie's Title Menu Source Kit textures for the in-game UI.

UIKit's StyleBoxTexture 9-slices draw texture pixels 1:1 in UI units, so the
full-size kit (879x1100 panel, 760x229 planks) would give huge brass corners on
a phone. These copies keep the painting but shrink it to dialog size:
- assets/ui/kit/panel.webp   parchment with brass corners (25%)
- assets/ui/kit/btn_<state>.webp  wooden plank buttons (30%)
- assets/ui/kit/btn_small_<state>.webp  the same planks with the rivets cut out
  (edges spliced to a slice of the middle), so tiny buttons like "+10" keep their
  text clear of the brass studs

They are not powers of two, so their .import files keep mipmaps off (iPhone
draws nothing otherwise; see tools/art/pot_guard.py).

Run: python3 tools/art/build_ui_kit.py   (needs pillow)
"""
import os
from PIL import Image

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
SRC = os.path.join(ROOT, "assets", "ui", "title")
OUT = os.path.join(ROOT, "assets", "ui", "kit")


def bake(name: str, out: str, scale: float) -> None:
    im = Image.open(os.path.join(SRC, name)).convert("RGBA")
    w, h = round(im.width * scale), round(im.height * scale)
    im.resize((w, h), Image.LANCZOS).save(os.path.join(OUT, out), "WEBP", quality=92, method=6)
    print(out, w, h)


def bake_small(name: str, out: str, scale: float, edge: int = 52, mid: int = 260) -> None:
    im = Image.open(os.path.join(SRC, name)).convert("RGBA")
    w, h = im.size
    c = w // 2
    small = Image.new("RGBA", (edge * 2 + mid, h))
    small.paste(im.crop((0, 0, edge, h)), (0, 0))
    small.paste(im.crop((c - mid // 2, 0, c + mid // 2, h)), (edge, 0))
    small.paste(im.crop((w - edge, 0, w, h)), (edge + mid, 0))
    sw, sh = round(small.width * scale), round(h * scale)
    small.resize((sw, sh), Image.LANCZOS).save(os.path.join(OUT, out), "WEBP", quality=92, method=6)
    print(out, sw, sh)


def main() -> None:
    os.makedirs(OUT, exist_ok=True)
    bake("panel.webp", "panel.webp", 0.25)
    for s in ("normal", "hover", "pressed"):
        bake(s + ".webp", "btn_%s.webp" % s, 0.30)
        bake_small(s + ".webp", "btn_small_%s.webp" % s, 0.30)


if __name__ == "__main__":
    main()
