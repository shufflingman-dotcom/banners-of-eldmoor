#!/usr/bin/env python3
"""Keeps every picture the game draws visible on iPhone.

iPhone browsers (WebKit's WebGL on Metal) draw nothing for a texture that has mipmaps when its
width or height is not a power of two: the 4096 x 2560 painted map, the map frame and the name
tabs all vanished on Ollie's iPhone while desktop browsers showed them fine. So a texture that
is imported with mipmaps must be a power of two on both sides.

    python3 tools/art/pot_guard.py          # list offenders, exit 1 if any (CI runs this)
    python3 tools/art/pot_guard.py --fix    # turn mipmaps off for them in their .import files

Big map pictures that need mipmaps should be resized to powers of two in their build script
instead (terrain_hd.jpg is 4096 x 2048, castle sprites 512 x 512, atlas pages 2048 wide).
"""
import glob
import os
import struct
import sys

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
SKIP = ("art_src/", ".godot/", "build/")


def size_of(path):
    """Width and height of a PNG, JPEG or WebP file (no Pillow needed, so CI can run it)."""
    with open(path, "rb") as f:
        data = f.read()
    if data[:8] == b"\x89PNG\r\n\x1a\n":
        return struct.unpack(">II", data[16:24])
    if data[:4] == b"RIFF" and data[8:12] == b"WEBP":
        kind = data[12:16]
        if kind == b"VP8X":
            return 1 + int.from_bytes(data[24:27], "little"), 1 + int.from_bytes(data[27:30], "little")
        if kind == b"VP8L":
            b = int.from_bytes(data[21:25], "little")
            return (b & 0x3FFF) + 1, ((b >> 14) & 0x3FFF) + 1
        w, h = struct.unpack("<HH", data[26:30])
        return w & 0x3FFF, h & 0x3FFF
    if data[:2] == b"\xff\xd8":
        i = 2
        while i < len(data):
            while data[i] == 0xFF:
                i += 1
            m = data[i]
            i += 1
            n = struct.unpack(">H", data[i:i + 2])[0]
            if m in (0xC0, 0xC1, 0xC2, 0xC3, 0xC5, 0xC6, 0xC7, 0xC9, 0xCA, 0xCB, 0xCD, 0xCE, 0xCF):
                h, w = struct.unpack(">HH", data[i + 3:i + 7])
                return w, h
            i += n
    raise ValueError("unknown picture format")


def pot(n):
    return n > 0 and n & (n - 1) == 0


def main():
    fix = "--fix" in sys.argv
    bad = []
    for imp in sorted(glob.glob(os.path.join(ROOT, "**", "*.import"), recursive=True)):
        rel = os.path.relpath(imp, ROOT)
        if rel.startswith(SKIP):
            continue
        with open(imp) as f:
            text = f.read()
        if 'importer="texture"' not in text or "mipmaps/generate=true" not in text:
            continue
        try:
            w, h = size_of(imp[: -len(".import")])
        except Exception:
            continue
        if pot(w) and pot(h):
            continue
        bad.append("%s (%dx%d)" % (rel[: -len(".import")], w, h))
        if fix:
            with open(imp, "w") as f:
                f.write(text.replace("mipmaps/generate=true", "mipmaps/generate=false"))
    for b in bad:
        print(("fixed: " if fix else "mipmaps on a non power-of-two picture: ") + b)
    if bad and not fix:
        print("These draw as nothing on iPhone. Run: python3 tools/art/pot_guard.py --fix")
        sys.exit(1)
    print("pot_guard: %d picture(s) %s" % (len(bad), "fixed" if fix else "ok"))


if __name__ == "__main__":
    main()
