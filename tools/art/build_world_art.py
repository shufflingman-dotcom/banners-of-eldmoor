"""Bakes Ollie's painted world-map art into game assets.

  art_src/map/world/tiles/world_r<row>_c<col>.png   8 painted sections, 2048 x 2560 each
      -> assets/map/terrain_hd.jpg                  whole map, 4096 x 2048 (2 px per unit across, 1.6 down; powers of two for iPhone),
                                                    always loaded, used when zoomed out
      -> assets/map/hd/hd_r<1-4>_c<1-8>.jpg         full size, cut in 32 pieces of 1024 x 1280
                                                    (4 px per map unit). HiResLayer loads only the
                                                    pieces on screen when zoomed in, so the iPhone
                                                    never holds the whole 8192 x 5120 painting.
  art_src/map/world/overlays/{mountain,hill,forest}_N.png
      -> assets/map/overlays/                       painted terrain pieces at half size
  art_src/ui/map_frame/map_parchment_frame.png, map_label_<faction>.png
      -> assets/ui/map/                             frame at half size, name tabs at 384 px

Run from the repo root: python3 tools/art/build_world_art.py
"""
import glob
import os

from PIL import Image

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
SRC = os.path.join(ROOT, "art_src")
OUT = os.path.join(ROOT, "assets")

TILE_COLS, TILE_ROWS = 4, 2
SPLIT = 2  # each painted section is cut 2 x 2 for the close-up pieces


def world():
    tiles = [[Image.open(os.path.join(SRC, "map/world/tiles", f"world_r{r + 1}_c{c + 1}.png")).convert("RGB")
              for c in range(TILE_COLS)] for r in range(TILE_ROWS)]
    tw, th = tiles[0][0].size
    full = Image.new("RGB", (tw * TILE_COLS, th * TILE_ROWS))
    for r in range(TILE_ROWS):
        for c in range(TILE_COLS):
            full.paste(tiles[r][c], (c * tw, r * th))
    full.resize((4096, 2048), Image.LANCZOS).save(os.path.join(OUT, "map/terrain_hd.jpg"), quality=92, optimize=True)
    hd = os.path.join(OUT, "map/hd")
    os.makedirs(hd, exist_ok=True)
    pw, ph = tw // SPLIT, th // SPLIT
    for r in range(TILE_ROWS * SPLIT):
        for c in range(TILE_COLS * SPLIT):
            piece = full.crop((c * pw, r * ph, (c + 1) * pw, (r + 1) * ph))
            piece.save(os.path.join(hd, f"hd_r{r + 1}_c{c + 1}.jpg"), quality=90, optimize=True)
    print("world map", full.size, "->", TILE_ROWS * SPLIT * TILE_COLS * SPLIT, "pieces of", (pw, ph))


def overlays():
    out = os.path.join(OUT, "map/overlays")
    os.makedirs(out, exist_ok=True)
    n = 0
    for path in sorted(glob.glob(os.path.join(SRC, "map/world/overlays/*.png"))):
        name = os.path.basename(path)
        if not name.split("_")[0] in ("mountain", "hill", "forest"):
            continue  # shoreline pieces are kept as sources only
        im = Image.open(path).convert("RGBA")
        im.resize((im.width // 2, im.height // 2), Image.LANCZOS).save(os.path.join(out, name), optimize=True)
        n += 1
    print("overlays", n)


def ui():
    out = os.path.join(OUT, "ui/map")
    os.makedirs(out, exist_ok=True)
    src = os.path.join(SRC, "ui/map_frame")
    fr = Image.open(os.path.join(src, "map_parchment_frame.png")).convert("RGBA")
    fr.resize((fr.width // 2, fr.height // 2), Image.LANCZOS).save(os.path.join(out, "frame.png"), optimize=True)
    for path in sorted(glob.glob(os.path.join(src, "map_label_*.png"))):
        im = Image.open(path).convert("RGBA")
        name = os.path.basename(path).replace("map_label_", "label_")
        im.resize((384, 88), Image.LANCZOS).save(os.path.join(out, name), optimize=True)
    print("frame and labels")


if __name__ == "__main__":
    world()
    overlays()
    ui()
