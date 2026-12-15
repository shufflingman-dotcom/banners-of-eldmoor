#!/usr/bin/env python3
"""Packs the map's village sprites into atlas pages so the map draws them in few draw calls.

Each village is drawn from dozens of small painted sprites (houses, trees, animals, fences,
props). Drawn as separate pictures, every change of picture is a separate draw call: about
1,500 a frame when zoomed in, which is what slows an iPhone most. Packed onto shared pages, the
engine can draw long runs of them at once.

Reads assets/map/sprites/*.png (castles stay separate: the overlay draws them one at a time
anyway) and writes assets/map/atlas/sprites_<n>.png plus assets/map/atlas/atlas.json
({name: [page, x, y, w, h]}). MapArt uses the atlas when it is there. The terrain pieces in
assets/map/overlays go the same way into terrain_<n>.png and terrain.json (TerrainOverlay), and
the map's name tabs (assets/ui/map/label_*.png) into labels_<n>.png and labels.json.

Every page is a power of two on both sides: iPhone browsers show nothing at all for a picture
with mipmaps whose sides are not powers of two (see tools/art/pot_guard.py).

Run after tools/art/build_map_art.py:
    python3 tools/art/build_sprite_atlas.py
"""
import glob
import json
import os

from PIL import Image

ROOT = os.path.join(os.path.dirname(__file__), "..", "..")
SRC = os.path.join(ROOT, "assets", "map", "sprites")
OUT = os.path.join(ROOT, "assets", "map", "atlas")
PAGE = 2048
PAD = 12  # transparent gap kept round every sprite so the small mipmap levels never mix two


def main():
    sprites = [f for f in sorted(glob.glob(os.path.join(SRC, "*.png")))
               if not os.path.basename(f).startswith("castle_")]
    pack(sprites, "sprites", "atlas.json")
    # Ollie's painted mountains, hills and woods (TerrainOverlay) get their own page(s).
    pack(sorted(glob.glob(os.path.join(ROOT, "assets", "map", "overlays", "*.png"))), "terrain", "terrain.json")
    # The name and count tabs over each province (MapLabel), one shared page.
    pack(sorted(glob.glob(os.path.join(ROOT, "assets", "ui", "map", "label_*.png"))), "labels", "labels.json")
    fields()


def fields():
    """The three field crops and a white patch (field edges) on one 1024 page (MapArt.field_sheet)."""
    names = ["ground_wheat", "ground_crops", "ground_ploughed"]
    sheet = Image.new("RGBA", (1024, 1024), (255, 255, 255, 255))
    table = {}
    for i, n in enumerate(names):
        im = Image.open(os.path.join(ROOT, "assets", "map", "ground", n + ".png")).convert("RGBA").resize((512, 512))
        at = ((i % 2) * 512, (i // 2) * 512)
        sheet.paste(im, at)
        table[n] = [0, at[0], at[1], 512, 512]
    table["white"] = [0, 640, 640, 256, 256]
    sheet.convert("RGB").save(os.path.join(OUT, "fields_0.png"), optimize=True)
    with open(os.path.join(OUT, "fields.json"), "w") as f:
        json.dump(table, f, indent=0, sort_keys=True)
    print("packed field crops")


def pack(files, prefix, table_name):
    items = []
    for f in files:
        name = os.path.splitext(os.path.basename(f))[0]
        im = Image.open(f).convert("RGBA")
        items.append((name, im))
    # Tallest first, packed in shelves.
    items.sort(key=lambda t: (-t[1].size[1], -t[1].size[0], t[0]))
    pages = []
    table = {}
    x = y = shelf = 0
    page = None
    for name, im in items:
        w, h = im.size
        if w + PAD * 2 > PAGE or h + PAD * 2 > PAGE:
            raise SystemExit("%s is too big for a page" % name)
        if page is None or x + w + PAD * 2 > PAGE:
            x = 0
            y += shelf
            shelf = 0
        if page is None or y + h + PAD * 2 > PAGE:
            page = Image.new("RGBA", (PAGE, PAGE), (0, 0, 0, 0))
            pages.append(page)
            x = y = shelf = 0
        page.paste(im, (x + PAD, y + PAD))
        table[name] = [len(pages) - 1, x + PAD, y + PAD, w, h]
        x += w + PAD * 2
        shelf = max(shelf, h + PAD * 2)
    os.makedirs(OUT, exist_ok=True)
    for old in glob.glob(os.path.join(OUT, prefix + "_*.png")):
        os.remove(old)
    for i, p in enumerate(pages):
        # Trim unused rows at the bottom of the last page (kept a power of two high).
        bbox = p.getbbox()
        hgt = PAGE
        if bbox:
            while hgt > 256 and bbox[3] + PAD <= hgt // 2:
                hgt //= 2
        p.crop((0, 0, PAGE, hgt)).save(os.path.join(OUT, "%s_%d.png" % (prefix, i)), optimize=True)
    with open(os.path.join(OUT, table_name), "w") as f:
        json.dump(table, f, indent=0, sort_keys=True)
    print("packed %d %s onto %d page(s)" % (len(table), prefix, len(pages)))


if __name__ == "__main__":
    main()
