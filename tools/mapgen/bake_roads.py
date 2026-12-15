#!/usr/bin/env python3
"""Bakes the painted roads and bridges between towns into data/roads.json.

Roads join the towns (province centres) of neighbouring lands. To keep the network tidy, a
road is left out when a third town sits between the two (a "relative neighbourhood" graph),
so every town gets two to four roads rather than a tangle. Each road bends gently, keeps off
the sea and lakes, and where it crosses a river painted in Ollie's world map it gets a
bridge. Rivers are found by colour in assets/map/terrain_hd.jpg, the same test the map
shader uses to make them shimmer.

Run after tools/mapgen/gen.py or a new world painting:
    python3 tools/mapgen/bake_roads.py
"""
import json
import math
import os

import numpy as np
from PIL import Image

ROOT = os.path.join(os.path.dirname(__file__), "..", "..")
MAP = os.path.join(ROOT, "assets", "map")
STEP = 4.0          # map units between path points
MAX_RIVER = 14.0    # longest stretch of water a bridge may cross
MIN_BRIDGE = 1.0    # shorter wet bits are just fords in the painting
CLEAR_TOWN = 16.0   # a road may not pass this close to a third town
SPARSE = 1.12       # how much the relative-neighbourhood test thins the roads


def load():
    with open(os.path.join(ROOT, "data", "provinces.json")) as f:
        d = json.load(f)
    ids = np.asarray(Image.open(os.path.join(MAP, "province_ids.png")))[..., 0].astype(int) - 1
    w, h = d["width"], d["height"]
    # The painting is 4096 x 2048 (powers of two for iPhone), not a whole multiple of the map.
    hd = Image.open(os.path.join(MAP, "terrain_hd.jpg")).convert("RGB").resize((w, h), Image.BOX)
    hd = np.asarray(hd).astype(np.float32) / 255.0
    r, g, b = hd[..., 0], hd[..., 1], hd[..., 2]
    river = (b - r > 0.07) & (b - g > -0.07)
    sea = ids < 0
    return d, ids, river, sea


def bezier(a, b, bend):
    """Points from a to b along a gentle curve bowed sideways by `bend` (fraction of length)."""
    ax, ay = a
    bx, by = b
    dx, dy = bx - ax, by - ay
    length = math.hypot(dx, dy)
    nx, ny = -dy / length, dx / length
    cx = (ax + bx) / 2 + nx * bend * length
    cy = (ay + by) / 2 + ny * bend * length
    n = max(2, int(length / STEP))
    pts = []
    for i in range(n + 1):
        t = i / n
        x = (1 - t) ** 2 * ax + 2 * (1 - t) * t * cx + t * t * bx
        y = (1 - t) ** 2 * ay + 2 * (1 - t) * t * cy + t * t * by
        # A slow wander on top, fading to nothing at the towns.
        wob = math.sin(t * math.pi * 3.0 + length * 0.37) * min(4.0, length * 0.03) * math.sin(t * math.pi)
        pts.append((x + nx * wob, y + ny * wob))
    return pts


def judge(pts, pa, pb, ids, river, sea, centres):
    """Returns (cost, bridges) for a path, or None when it cannot be a road."""
    h, w = ids.shape
    wet = []
    other = 0
    for (x, y) in pts:
        xi, yi = int(x), int(y)
        if xi < 0 or yi < 0 or xi >= w or yi >= h or sea[yi, xi]:
            return None
        pid = ids[yi, xi]
        if pid not in (pa, pb):
            other += 1
        wet.append(bool(river[yi, xi]))
    if other > len(pts) * 0.15:
        return None
    for c in centres:
        for (x, y) in pts[3:-3]:
            if math.hypot(x - c[0], y - c[1]) < CLEAR_TOWN:
                return None
    bridges = []
    i = 0
    while i < len(pts):
        if not wet[i]:
            i += 1
            continue
        j = i
        while j + 1 < len(pts) and wet[j + 1]:
            j += 1
        run = (j - i + 1) * STEP
        if run > MAX_RIVER:
            return None
        if run >= MIN_BRIDGE:
            a = pts[max(i - 1, 0)]
            b = pts[min(j + 1, len(pts) - 1)]
            ang = math.atan2(b[1] - a[1], b[0] - a[0])
            mx, my = (a[0] + b[0]) / 2, (a[1] + b[1]) / 2
            bridges.append({"x": round(mx, 1), "y": round(my, 1), "angle": round(ang, 3),
                            "len": round(math.hypot(b[0] - a[0], b[1] - a[1]) + 7.0, 1)})
        i = j + 1
    return other + len(bridges) * 6, bridges


def main():
    d, ids, river, sea = load()
    provs = {p["id"]: p for p in d["provinces"]}
    centre = {pid: tuple(p["center"]) for pid, p in provs.items()}
    pairs = set()
    for p in d["provinces"]:
        for q in p["neighbors"]:
            if q in provs:
                pairs.add((min(p["id"], q), max(p["id"], q)))
    def build(a, b):
        ca, cb = centre[a], centre[b]
        others = [centre[c] for c in centre if c not in (a, b)]
        best = None
        seed = (a * 92821 + b * 68917) % 1000 / 1000.0
        for bend in (0.08 * (seed - 0.5) * 2, 0.12, -0.12, 0.22, -0.22, 0.0):
            pts = bezier(ca, cb, bend)
            res = judge(pts, a, b, ids, river, sea, others)
            if res is not None and (best is None or res[0] < best[0]):
                best = (res[0], res[1], pts)
                if res[0] == 0:
                    break
        if best is None:
            return None
        return {"a": a, "b": b, "pts": [[round(x, 1), round(y, 1)] for (x, y) in best[2]]}, best[1]

    roads, bridges = [], []
    skipped = []
    for (a, b) in sorted(pairs):
        ca, cb = centre[a], centre[b]
        dab = math.dist(ca, cb)
        if dab > 230:
            continue
        # Relative neighbourhood: skip if some town is nearer to both ends than they are to each other.
        # (SPARSE > 1 thins it a little more.)
        if any(max(math.dist(ca, centre[c]), math.dist(cb, centre[c])) < dab * SPARSE
               for c in centre if c not in (a, b) and (c in provs[a]["neighbors"] or c in provs[b]["neighbors"])):
            skipped.append((dab, a, b))
            continue
        made = build(a, b)
        if made:
            roads.append(made[0])
            bridges.extend(made[1])
    # Join up any towns the thinning cut off, with the shortest roads that can be built.
    group = {pid: pid for pid in provs}

    def top(x):
        while group[x] != x:
            x = group[x]
        return x
    for r in roads:
        group[top(r["a"])] = top(r["b"])
    for (dab, a, b) in sorted(skipped):
        if top(a) == top(b):
            continue
        made = build(a, b)
        if made:
            roads.append(made[0])
            bridges.extend(made[1])
            group[top(a)] = top(b)
    with open(os.path.join(ROOT, "data", "roads.json"), "w") as f:
        json.dump({"roads": roads, "bridges": bridges}, f, separators=(",", ":"))
    linked = {r["a"] for r in roads} | {r["b"] for r in roads}
    print("roads %d, bridges %d, towns linked %d of %d" % (len(roads), len(bridges), len(linked), len(provs)))


if __name__ == "__main__":
    main()
