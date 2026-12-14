"""Builds game textures from the SVG sources in art_src/.

- Faction map banners -> assets/banners/<faction>.png (288x360, pole foot at 68,338)
- Sidebar kit (authored for Dark Elves) -> recoloured per race into assets/ui/<faction>/
- Race crests: the Dark Elf crest shield with each race's banner emblem inside
- Painted banner wind loops (art_src/banners/anim, 6x4 sheets of 288x336) -> assets/banners/anim/<faction>.png
  scaled to 75% (216x252 cells) plus assets/banners/anim/frames.json with pole feet

Run: python3 tools/art/build_art.py   (needs: pip install cairosvg pillow)
"""
import colorsys, os, re, sys
import cairosvg

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
SRC = os.path.join(ROOT, "art_src")
FACTIONS = {
    # game id: (banner file, hue in degrees for the sidebar trim, saturation scale)
    "darkelves": ("dark_elves", None, 1.0),
    "men": ("men", 218, 1.1),
    "elves": ("elves", 165, 1.0),
    "goblins": ("goblins", 78, 1.0),
    "barbarians": ("barbarians", 14, 1.15),
}


def recolour(svg: str, hue, sat_scale: float) -> str:
    """Rotates purple trim colours (hue 250-350) to the race hue; leaves parchment browns alone."""
    if hue is None:
        return svg
    def fix(m):
        h = m.group(0)
        hexv = h[1:]
        if len(hexv) == 3:
            hexv = "".join(c * 2 for c in hexv)
        r, g, b = (int(hexv[i:i + 2], 16) / 255 for i in (0, 2, 4))
        hh, ll, ss = colorsys.rgb_to_hls(r, g, b)
        deg = hh * 360
        if ss < 0.06 or not (250 <= deg <= 352):
            return h
        r, g, b = colorsys.hls_to_rgb(hue / 360, ll, min(1, ss * sat_scale))
        return "#%02x%02x%02x" % (int(r * 255), int(g * 255), int(b * 255))
    return re.sub(r"#[0-9a-fA-F]{6}\b|#[0-9a-fA-F]{3}\b", fix, svg)


def emblem_of(banner_svg: str) -> str:
    """The emblem comes after the lower brass rivet in each banner."""
    i = banner_svg.index('<circle cx="29" cy="97"')
    tail = banner_svg[banner_svg.index("/>", i) + 2:]
    return tail.replace("</svg>", "").strip()


def render(svg: str, out: str, w: int, h: int) -> None:
    os.makedirs(os.path.dirname(out), exist_ok=True)
    cairosvg.svg2png(bytestring=svg.encode(), write_to=out, output_width=w, output_height=h)


def main() -> None:
    crest_src = open(os.path.join(SRC, "sidebar", "crest-thorn-crescent.svg")).read()
    crest_frame = crest_src[:crest_src.index('<path d="M75 19V128')]
    crest_side = re.search(r'<path d="M15 67L22 78.*?/>', crest_src).group(0)
    for fid, (bname, hue, sat) in FACTIONS.items():
        banner = open(os.path.join(SRC, "banners", bname + ".svg")).read()
        render(banner, os.path.join(ROOT, "assets", "banners", fid + ".png"), 288, 360)
        out = os.path.join(ROOT, "assets", "ui", fid)
        for name, w, h in [("panel-dark-elf", 300, 900), ("button-normal", 500, 112), ("button-hover", 500, 112),
                           ("button-pressed", 500, 112), ("end-turn-normal", 500, 112), ("end-turn-hover", 500, 112),
                           ("end-turn-pressed", 500, 112)]:
            svg = open(os.path.join(SRC, "sidebar", name + ".svg")).read()
            if not name.startswith("end-turn"):
                svg = recolour(svg, hue, sat)
            render(svg, os.path.join(out, name.replace("-dark-elf", "") + ".png"), w, h)
        if fid == "darkelves":
            crest = crest_src
        else:
            em = emblem_of(banner)
            crest = (recolour(crest_frame, hue, sat)
                     + '<g transform="translate(75 74) scale(1.18) translate(-66 -72)">' + em + "</g>"
                     + recolour(crest_side, hue, sat) + "</svg>")
        render(crest, os.path.join(out, "crest.png"), 300, 300)
        print("built", fid)


ANIM = {"men": "Men", "goblins": "Goblins", "elves": "Elves", "barbarians": "Barbarians", "darkelves": "Dark Elves"}
ANIM_SCALE = 0.75


def build_anim() -> None:
    import json
    from PIL import Image
    src = os.path.join(SRC, "banners", "anim")
    meta = json.load(open(os.path.join(src, "banner_animation.json")))
    out = os.path.join(ROOT, "assets", "banners", "anim")
    os.makedirs(out, exist_ok=True)
    info = {}
    for fid, name in ANIM.items():
        m = meta[name]
        im = Image.open(os.path.join(src, m["sprite_sheet"])).convert("RGBA")
        cw, ch = m["cell_size"]
        im = im.resize((round(im.width * ANIM_SCALE), round(im.height * ANIM_SCALE)), Image.LANCZOS)
        im.save(os.path.join(out, fid + ".png"), optimize=True)
        fx, fy = m["pole_foot_canvas_xy"]
        info[fid] = {"columns": m["columns"], "rows": m["rows"], "frames": m["frame_count"], "fps": m["fps"],
                     "foot": [fx / cw, fy / ch], "aspect": cw / ch}
        print("built anim", fid)
    json.dump(info, open(os.path.join(out, "frames.json"), "w"), indent=1)


if __name__ == "__main__":
    build_anim()
    main()
