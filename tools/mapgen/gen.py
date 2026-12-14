"""Generates the Eldmoor world map: terrain art, province id map and province data."""
import json, sys, random
import numpy as np
from scipy import ndimage
from scipy.spatial import cKDTree
from PIL import Image

OUT = sys.argv[1]
W, H = 2048, 1280
N_SITES = 128
SEED = 7341
rng = np.random.default_rng(SEED)
random.seed(SEED)

def fractal(scale_list, weights):
    f = np.zeros((H, W))
    for s, w in zip(scale_list, weights):
        small = rng.standard_normal((H // s + 3, W // s + 3))
        small = ndimage.gaussian_filter(small, 1.0)
        big = ndimage.zoom(small, s, order=3)[:H, :W]
        f += w * big
    f -= f.mean(); f /= f.std()
    return f

yy, xx = np.mgrid[0:H, 0:W]
nx = (xx - W / 2) / (W / 2)
ny = (yy - H / 2) / (H / 2)
falloff = np.sqrt((nx * 0.95) ** 2 + (ny * 1.05) ** 2)

base = fractal([256, 128, 64, 32, 16], [1.0, 0.7, 0.45, 0.25, 0.12])
landv = base * 0.8 - falloff ** 2 * 3.2
land = landv > np.quantile(landv, 0.55)
# keep big landmasses only
lab, n = ndimage.label(land)
sizes = ndimage.sum(land, lab, range(1, n + 1))
keep = [i + 1 for i, s in enumerate(sizes) if s > 9000]
land = np.isin(lab, keep)
# fill lakes that are tiny
water = ~land
wl, wn = ndimage.label(water)
wsz = ndimage.sum(water, wl, range(1, wn + 1))
for i, s in enumerate(wsz):
    if s < 1500:
        land[wl == i + 1] = True
# carve a few inland lakes for flavour later (keep natural ones)
print("land fraction", land.mean())

elev = fractal([128, 64, 32, 16, 8], [0.6, 1.0, 0.6, 0.3, 0.15])
# ridge: mountains along a band
ridge = 1 - np.abs(fractal([200, 100], [1.0, 0.5]))
elev = elev * 0.6 + ridge * 1.2
dist_coast = ndimage.distance_transform_edt(land)
elev = elev + np.clip(dist_coast / 120.0, 0, 1.2)
moist = fractal([160, 64, 24], [1.0, 0.6, 0.3])

# ---- sites with Lloyd relaxation
land_pts = np.column_stack(np.nonzero(land))[:, ::-1].astype(float)  # x,y
idx = rng.choice(len(land_pts), N_SITES, replace=False)
sites = land_pts[idx].copy()
sub = land_pts[rng.choice(len(land_pts), 200000, replace=False)]
for it in range(8):
    t = cKDTree(sites)
    _, a = t.query(sub)
    for k in range(len(sites)):
        m = sub[a == k]
        if len(m):
            sites[k] = m.mean(axis=0)

t = cKDTree(sites)
_, assign = t.query(land_pts)
pid = np.full((H, W), -1, dtype=np.int32)
pid[land_pts[:, 1].astype(int), land_pts[:, 0].astype(int)] = assign

# fix fragments: keep largest component per province, reassign rest to touching province
for it in range(6):
    changed = 0
    for k in range(len(sites)):
        m = pid == k
        if not m.any():
            continue
        l, nn = ndimage.label(m)
        if nn <= 1:
            continue
        sz = ndimage.sum(m, l, range(1, nn + 1))
        big = int(np.argmax(sz)) + 1
        for c in range(1, nn + 1):
            if c == big:
                continue
            frag = l == c
            ring = ndimage.binary_dilation(frag, iterations=2) & ~frag
            nb = pid[ring]
            nb = nb[(nb >= 0) & (nb != k)]
            if len(nb):
                pid[frag] = np.bincount(nb).argmax()
            else:
                pid[frag] = -1  # isolated speck -> water
                land[frag] = False
            changed += 1
    if not changed:
        break

# drop tiny provinces
for k in range(len(sites)):
    m = pid == k
    if 0 < m.sum() < 1200:
        ring = ndimage.binary_dilation(m, iterations=2) & ~m
        nb = pid[ring]; nb = nb[(nb >= 0) & (nb != k)]
        if len(nb):
            pid[m] = np.bincount(nb).argmax()
        else:
            pid[m] = -1; land[m] = False

# renumber
used = sorted(set(np.unique(pid)) - {-1})
remap = {o: i for i, o in enumerate(used)}
lut = np.full(len(sites) + 1, -1, dtype=np.int32)
for o, i in remap.items():
    lut[o] = i
pid = np.where(pid >= 0, lut[np.clip(pid, 0, None)], -1)
P = len(used)
print("provinces", P)

# adjacency (land)
adj = set()
a = pid[:, :-1]; b = pid[:, 1:]
m = (a >= 0) & (b >= 0) & (a != b)
for x, y in zip(a[m], b[m]): adj.add((min(x, y), max(x, y)))
a = pid[:-1, :]; b = pid[1:, :]
m = (a >= 0) & (b >= 0) & (a != b)
for x, y in zip(a[m], b[m]): adj.add((min(x, y), max(x, y)))
# count shared border length to drop corner-only touches
adj = {e for e in adj}

centers = []
for k in range(P):
    ys, xs = np.nonzero(pid == k)
    cx, cy = xs.mean(), ys.mean()
    # snap centre inside the province (closest pixel to centroid)
    d = (xs - cx) ** 2 + (ys - cy) ** 2
    j = d.argmin()
    # prefer interior: use distance transform max near centroid
    centers.append((float(xs[j]), float(ys[j])))

# connect separate landmasses with sea lanes
sea = set()
def components():
    parent = list(range(P))
    def f(i):
        while parent[i] != i:
            parent[i] = parent[parent[i]]; i = parent[i]
        return i
    for x, y in adj | sea:
        parent[f(x)] = f(y)
    comps = {}
    for i in range(P): comps.setdefault(f(i), []).append(i)
    return list(comps.values())
comps = components()
while len(comps) > 1:
    best = None
    c0 = comps[0]
    for c in comps[1:]:
        for i in c0:
            for j in c:
                d = (centers[i][0]-centers[j][0])**2 + (centers[i][1]-centers[j][1])**2
                if best is None or d < best[0]: best = (d, i, j)
    sea.add((min(best[1], best[2]), max(best[1], best[2])))
    comps = components()
print("sea lanes", len(sea))

# terrain per province
terr = []
for k in range(P):
    m = pid == k
    e = elev[m].mean(); mo = moist[m].mean()
    terr.append((e, mo))
es = np.array([t[0] for t in terr]); ms = np.array([t[1] for t in terr])
e_hi = np.quantile(es, 0.85); e_mid = np.quantile(es, 0.62)
m_hi = np.quantile(ms, 0.6); m_lo = np.quantile(ms, 0.12)
kinds = []
for e, mo in terr:
    if e >= e_hi: kinds.append("mountains")
    elif e >= e_mid: kinds.append("hills")
    elif mo >= m_hi: kinds.append("forest")
    elif mo <= m_lo: kinds.append("marsh")
    else: kinds.append("plains")

# ---- names (invented syllables)
pre = ["Ash","Bryn","Cor","Dun","Eld","Fal","Gar","Hal","Ith","Kel","Lor","Mar","Nor","Oak","Pel","Quen","Rav","Sel","Tor","Ul","Val","Wyn","Yr","Zan","Brae","Cald","Drum","Fen","Glen","Har","Mor","Stow","Thorn","Wold","Ost","Ard","Bel","Cal"]
mid = ["","","","a","e","i","o","en","ar","il","or"]
suf = ["mere","holt","ford","wick","stead","fell","moor","dale","crag","burn","mark","haven","reach","wood","vale","ridge","marsh","gate","barrow","fold","shaw","tor","by","ham"]
names = set(); pnames = []
while len(pnames) < P:
    n = random.choice(pre) + random.choice(mid) + random.choice(suf)
    if n not in names and len(n) <= 12:
        names.add(n); pnames.append(n)

# ---- render terrain art
img = np.zeros((H, W, 3))
# water
depth = ndimage.distance_transform_edt(~land)
shallow = np.array([70, 120, 170]) / 255; deep = np.array([28, 55, 105]) / 255
tw = np.clip(depth / 90.0, 0, 1)[..., None]
img[:] = shallow * (1 - tw) + deep * tw
waves = (np.sin(yy * 0.22 + fractal([64, 16], [1, .3]) * 4) > 0.97) & (depth > 10) & (fractal([48],[1]) > 0.3)
img[waves] = img[waves] * 0.9 + 0.1 * np.array([0.6, 0.75, 0.9])
# land colours by province terrain with per-pixel variation
pal = {"plains": (118, 150, 70), "forest": (58, 100, 48), "hills": (140, 130, 80),
       "mountains": (130, 112, 92), "marsh": (90, 115, 85)}
pcol = np.array([pal[k] for k in kinds] + [(0, 0, 0)]) / 255.0
lc = pcol[pid]  # pid -1 indexes last row
detail = fractal([16, 4], [1, .5])
lc = lc * (1 + 0.07 * detail[..., None])
# hillshade from elevation
sh = ndimage.gaussian_filter(elev, 2)
gx = np.gradient(sh, axis=1); gy = np.gradient(sh, axis=0)
shade = np.clip(1 + (-gx - gy) * 6, 0.6, 1.35)
kind_arr = np.array(kinds + ["none"])[pid]
relief = np.where(np.isin(kind_arr, ["mountains", "hills"]), 1.0, 0.35)
lc = lc * (1 + (shade[..., None] - 1) * relief[..., None])
img = np.where(land[..., None], lc, img)
# coastline sand
coast = land & (dist_coast < 3)
img[coast] = img[coast] * 0.5 + 0.5 * np.array([0.85, 0.8, 0.6])

def stamp_tree(x, y, s):
    for dy in range(-s, s + 1):
        for dx in range(-s, s + 1):
            if dx * dx + dy * dy <= s * s:
                X, Y = x + dx, y + dy
                if 0 <= X < W and 0 <= Y < H and land[Y, X]:
                    g = 0.75 if dx + dy < 0 else 0.5
                    img[Y, X] = np.array([30, 70, 30]) / 255 * (g + 0.5)
def stamp_mtn(x, y, s):
    for dy in range(0, s + 1):
        half = dy * 0.9
        for dx in range(int(-half), int(half) + 1):
            X, Y = x + dx, y - s + dy
            if 0 <= X < W and 0 <= Y < H and land[Y, X]:
                img[Y, X] = (np.array([220, 215, 205]) if dy < s * 0.3 else (np.array([150, 130, 110]) if dx < 0 else np.array([95, 80, 65]))) / 255
for k in range(P):
    ys, xs = np.nonzero(pid == k)
    kd = kinds[k]
    cnt = {"forest": len(xs) // 120, "mountains": len(xs) // 900, "hills": len(xs) // 2500, "plains": len(xs) // 3000, "marsh": 0}[kd]
    sel = rng.choice(len(xs), min(cnt, len(xs)), replace=False)
    for j in sel:
        x, y = xs[j], ys[j]
        if dist_coast[y, x] < 8: continue
        if kd == "forest" or kd == "plains": stamp_tree(x, y, 3)
        else: stamp_mtn(x, y, 14 if kd == "mountains" else 8)
    if kd == "marsh":
        for j in rng.choice(len(xs), len(xs) // 400, replace=False):
            x, y = xs[j], ys[j]
            img[y, max(0, x - 4):x + 4] = np.array([60, 90, 110]) / 255

Image.fromarray((np.clip(img, 0, 1) * 255).astype(np.uint8)).save(f"{OUT}/assets/map/terrain.png", optimize=True)
idimg = np.zeros((H, W, 3), dtype=np.uint8)
idimg[..., 0] = np.where(pid >= 0, pid + 1, 0)
Image.fromarray(idimg).save(f"{OUT}/assets/map/province_ids.png", optimize=True)

areas = [int((pid == k).sum()) for k in range(P)]
data = {"width": W, "height": H, "provinces": [], "sea_lanes": [list(map(int, e)) for e in sorted(sea)]}
nbrs = {k: set() for k in range(P)}
for x, y in adj | sea:
    nbrs[int(x)].add(int(y)); nbrs[int(y)].add(int(x))
for k in range(P):
    data["provinces"].append({"id": k, "name": pnames[k], "terrain": kinds[k],
        "center": [round(centers[k][0]), round(centers[k][1])], "area": areas[k],
        "coastal": bool((ndimage.binary_dilation(pid == k, iterations=3) & ~land).any()),
        "neighbors": sorted(nbrs[k])})
json.dump(data, open(f"{OUT}/data/provinces.json", "w"), indent=1)
print("terrain counts", {k: kinds.count(k) for k in set(kinds)})
