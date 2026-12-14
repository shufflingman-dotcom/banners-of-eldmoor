"""Paints the Eldmoor terrain art: blended biomes, hillshade, rivers, coasts,
mountains and forests drawn as small sprites with shadows."""
import numpy as np
from scipy import ndimage
from PIL import Image, ImageDraw, ImageFilter

def render_terrain(OUT, W, H, land, pid, kinds, elev, moist, dist_coast, fractal):
    rng = np.random.default_rng(99)
    yy, xx = np.mgrid[0:H, 0:W]
    kind_names = ["plains", "forest", "hills", "mountains", "marsh"]
    kind_idx = np.array([kind_names.index(k) for k in kinds] + [0])[pid]
    kind_idx = np.where(land, kind_idx, -1)

    # ---------------- water
    depth = ndimage.distance_transform_edt(~land)
    wn = fractal([96, 32, 12], [1, .5, .25])
    shallow = np.array([0.22, 0.64, 0.66]); mid = np.array([0.07, 0.38, 0.58]); deep = np.array([0.03, 0.16, 0.36])
    t1 = np.clip(depth / 28.0, 0, 1)[..., None]
    t2 = np.clip((depth - 28) / 140.0, 0, 1)[..., None]
    water = shallow * (1 - t1) + mid * t1
    water = water * (1 - t2) + deep * t2
    water *= (1 + 0.05 * wn[..., None])
    # contour rings near the coast, like an old chart
    ring = (np.abs(((depth + wn * 3) % 18) - 9) < 0.7) & (depth > 6) & (depth < 70)
    water[ring] = water[ring] * 0.85 + np.array([0.75, 0.85, 0.9]) * 0.15

    # ---------------- land biomes (blended across borders)
    pal = np.array([
        [0.46, 0.63, 0.26],  # plains
        [0.20, 0.38, 0.18],  # forest
        [0.56, 0.54, 0.34],  # hills
        [0.50, 0.45, 0.38],  # mountains
        [0.36, 0.45, 0.33],  # marsh
    ])
    col = np.zeros((H, W, 3))
    for c in range(3):
        ch = np.where(land, pal[np.clip(kind_idx, 0, 4), c], np.nan)
        # soften borders between biomes: blur with normalised convolution
        filled = np.nan_to_num(ch)
        wgt = ndimage.gaussian_filter(land.astype(float), 14)
        col[..., c] = ndimage.gaussian_filter(filled, 14) / np.maximum(wgt, 1e-4)
    # moisture and noise variation
    mvar = ndimage.gaussian_filter(moist, 6)
    col[..., 0] -= 0.05 * mvar
    col[..., 2] += 0.02 * mvar
    grain = fractal([24, 6, 2], [0.6, 0.3, 0.2])
    col *= (1 + 0.06 * grain[..., None])
    # dry, golden fields on plains

    # ---------------- relief / hillshade
    relief_amt = np.array([0.15, 0.25, 0.8, 1.6, 0.1])[np.clip(kind_idx, 0, 4)]
    relief_amt = ndimage.gaussian_filter(relief_amt * land, 10)
    rough = fractal([48, 16, 6], [1, .5, .3])
    h = ndimage.gaussian_filter(elev, 8) * 0.5 + rough * 0.45 * relief_amt
    h = h * (0.4 + relief_amt)
    gx = ndimage.sobel(h, axis=1); gy = ndimage.sobel(h, axis=0)
    # light from top-left
    shade = (-gx * 0.7 - gy * 0.7)
    shade = np.clip(1 + shade * 1.1, 0.7, 1.3)
    col *= shade[..., None]
    # high ground gets rockier and paler
    rock = np.clip((h - np.quantile(h[land], 0.9)) * 0.8, 0, 1)[..., None] * (relief_amt > 0.6)[..., None]
    col = col * (1 - rock * 0.5) + np.array([0.62, 0.58, 0.54]) * rock * 0.5

    img = np.where(land[..., None], col, water)

    # ---------------- coast: beach, foam, inner shadow
    beach = land & (dist_coast < 4)
    img[beach] = img[beach] * 0.35 + np.array([0.86, 0.80, 0.60]) * 0.65
    foam = (~land) & (depth < 3)
    img[foam] = img[foam] * 0.4 + np.array([0.92, 0.95, 0.95]) * 0.6
    cliff = land & (dist_coast < 7) & (dist_coast >= 4)
    img[cliff] *= 0.88

    # ---------------- rivers (traced downhill on a coarse grid)
    S = 4
    he = ndimage.gaussian_filter(elev + dist_coast / 300.0, 4)[::S, ::S]
    lw = land[::S, ::S]
    h_, w_ = he.shape
    import heapq
    filled = np.full_like(he, np.inf); done = np.zeros_like(lw)
    heap = []
    for (y, x) in np.argwhere(~lw):
        filled[y, x] = he[y, x]; done[y, x] = True
    edge = np.argwhere(~lw & ndimage.binary_dilation(lw))
    for y, x in edge:
        heapq.heappush(heap, (he[y, x], int(y), int(x)))
    while heap:
        v, y, x = heapq.heappop(heap)
        for dy in (-1, 0, 1):
            for dx in (-1, 0, 1):
                ny, nx = y + dy, x + dx
                if 0 <= ny < h_ and 0 <= nx < w_ and not done[ny, nx]:
                    done[ny, nx] = True
                    filled[ny, nx] = max(he[ny, nx], v + 1e-5)
                    heapq.heappush(heap, (filled[ny, nx], ny, nx))
    he = np.where(np.isfinite(filled), filled, he)
    river_mask = np.zeros_like(lw, dtype=np.int32)
    cand = np.argwhere(lw & (he > np.quantile(he[lw], 0.80)))
    rng.shuffle(cand)
    sources = []
    for c in cand:
        if all((c[0] - s[0]) ** 2 + (c[1] - s[1]) ** 2 > 45 ** 2 for s in sources):
            sources.append(c)
        if len(sources) >= 16:
            break
    paths = []
    nbr = [(-1, -1), (-1, 0), (-1, 1), (0, -1), (0, 1), (1, -1), (1, 0), (1, 1)]
    for s in sources:
        y, x = int(s[0]), int(s[1])
        path = [(y, x)]; seen = {(y, x)}; ok = False
        for _ in range(900):
            best = None
            for dy, dx in nbr:
                ny, nx = y + dy, x + dx
                if 0 <= ny < h_ and 0 <= nx < w_ and (ny, nx) not in seen:
                    v = he[ny, nx] + rng.random() * 0.002
                    if best is None or v < best[0]:
                        best = (v, ny, nx)
            if best is None:
                break
            y, x = best[1], best[2]
            seen.add((y, x)); path.append((y, x))
            if not lw[y, x] or river_mask[y, x]:
                ok = True
                break
        if ok and len(path) > 25:
            for p in path:
                river_mask[p] += 1
            paths.append(path)
    riv = Image.new("L", (W, H), 0)
    rd = ImageDraw.Draw(riv)
    for path in paths:
        pts = [(x * S + S / 2, y * S + S / 2) for y, x in path]
        # Chaikin smoothing
        for _ in range(3):
            np_ = [pts[0]]
            for a, b in zip(pts, pts[1:]):
                np_ += [(0.75 * a[0] + 0.25 * b[0], 0.75 * a[1] + 0.25 * b[1]), (0.25 * a[0] + 0.75 * b[0], 0.25 * a[1] + 0.75 * b[1])]
            np_.append(pts[-1]); pts = np_
        n = len(pts)
        for i in range(n - 1):
            wdt = 1.5 + 4.5 * (i / n) ** 1.3
            rd.line([pts[i], pts[i + 1]], fill=255, width=max(1, int(round(wdt))))
    riv = np.array(riv.filter(ImageFilter.GaussianBlur(0.8))) / 255.0
    bank = np.clip(ndimage.gaussian_filter(riv, 2.5) * 2.5, 0, 1) * land
    img = img * (1 - 0.25 * bank[..., None])
    rcol = np.array([0.26, 0.50, 0.66])
    img = img * (1 - riv[..., None]) + rcol * riv[..., None]
    print("rivers", len(paths))

    base = Image.fromarray((np.clip(img, 0, 1) * 255).astype(np.uint8)).convert("RGBA")
    river_any = riv > 0.2

    # ---------------- sprites: mountains, hills, trees, reeds (sorted by y)
    sprites = []
    occupied = np.zeros((H // 8 + 1, W // 8 + 1), bool)
    def free(x, y, r):
        gy0, gx0 = max(0, (y - r) // 8), max(0, (x - r) // 8)
        return not occupied[gy0:(y + r) // 8 + 1, gx0:(x + r) // 8 + 1].any()
    def occupy(x, y, r):
        occupied[max(0, (y - r) // 8):(y + r) // 8 + 1, max(0, (x - r) // 8):(x + r) // 8 + 1] = True

    # keep province centres clear for castles and counters
    for k in range(pid.max() + 1):
        ys, xs = np.nonzero(pid == k)
        cy, cx = int(ys.mean()), int(xs.mean())
        d = (xs - cx) ** 2 + (ys - cy) ** 2
        j = d.argmin()
        occupy(int(xs[j]), int(ys[j]) - 8, 12)
        occupy(int(xs[j]), int(ys[j]) + 20, 6)

    tree_grid = np.zeros((H // 3 + 1, W // 3 + 1), bool)
    def tree_free(x, y):
        if occupied[y // 8, x // 8]:
            return False
        return not tree_grid[max(0, y // 3 - 1):y // 3 + 2, max(0, x // 3 - 1):x // 3 + 2].any()

    def ok_spot(x, y, margin):
        return 0 <= x < W and 0 <= y < H and land[y, x] and dist_coast[y, x] > margin and not river_any[y, x]

    # mountains: big to small so the large peaks claim space first
    for size, count, kset in [(34, 700, (3,)), (24, 2200, (3,)), (16, 2600, (2, 3))]:
        pts = rng.integers(0, [W, H], size=(count * 6, 2))
        placed = 0
        for x, y in pts:
            if placed >= count: break
            if kind_idx[y, x] in kset and ok_spot(x, y, size * 0.7) and free(x, y, int(size * 0.55)):
                occupy(x, y, int(size * 0.45)); placed += 1
                sprites.append((y, "mtn", x, size * rng.uniform(0.8, 1.15)))
    for count, kset in [(3500, (2,)), (900, (0,))]:
        pts = rng.integers(0, [W, H], size=(count * 4, 2)); placed = 0
        for x, y in pts:
            if placed >= count: break
            if kind_idx[y, x] in kset and ok_spot(x, y, 8) and free(x, y, 7):
                occupy(x, y, 5); placed += 1
                sprites.append((y, "hill", x, rng.uniform(9, 14)))
    # forests: dense, plus scattered copses
    copse = fractal([30], [1]) > 0.8
    for count, cond, rr in [(16000, lambda k, x, y: k == 1, 4), (5000, lambda k, x, y: k in (0, 4) and copse[y, x], 4), (1200, lambda k, x, y: k == 2, 5)]:
        pts = rng.integers(0, [W, H], size=(count * 8, 2)); placed = 0
        for x, y in pts:
            if placed >= count: break
            if cond(kind_idx[y, x], x, y) and ok_spot(x, y, 6) and tree_free(x, y):
                tree_grid[y // 3, x // 3] = True; placed += 1
                sprites.append((y, "conifer" if (moist[y, x] + rng.normal(0, .5)) > 0.2 else "oak", x, rng.uniform(0.8, 1.25)))
    pts = rng.integers(0, [W, H], size=(12000, 2)); placed = 0
    for x, y in pts:
        if placed >= 2500: break
        if kind_idx[y, x] == 4 and ok_spot(x, y, 5):
            placed += 1; sprites.append((y, "reed", x, 1.0))
    from collections import Counter; print("sprites", Counter(k for _,k,_,_ in sprites))
    sprites.sort(key=lambda s: s[0])

    layer = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    shadow = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    d = ImageDraw.Draw(layer); ds = ImageDraw.Draw(shadow)
    def tint(c, f):
        return tuple(int(max(0, min(255, v * f))) for v in c) + (255,)
    for y, kind, x, s in sprites:
        y = int(y); x = int(x)
        if kind == "mtn":
            hgt = s; half = s * rng.uniform(0.75, 0.95)
            px = x + rng.uniform(-0.15, 0.15) * half
            peak = (px, y - hgt)
            ds.polygon([(x - half, y), (x + half * 1.6, y + 2), peak], fill=(0, 0, 0, 70))
            rockc = (126, 112, 98) if rng.random() < 0.5 else (116, 106, 96)
            d.polygon([(x - half, y), peak, (px + 1, y)], fill=tint(rockc, 1.25))
            d.polygon([(px, y), peak, (x + half, y)], fill=tint(rockc, 0.72))
            # ridge detail
            d.line([peak, (px - half * 0.35, y - hgt * 0.35)], fill=tint(rockc, 0.95), width=1)
            # snow cap with jagged edge
            if s > 18:
                sh = hgt * 0.36
                sl = half * 0.36
                snow = [peak, (px - sl, y - hgt + sh), (px - sl * 0.4, y - hgt + sh * 0.75), (px, y - hgt + sh * 1.05), (px + sl * 0.5, y - hgt + sh * 0.7), (px + sl, y - hgt + sh)]
                d.polygon(snow, fill=(240, 242, 246, 255))
                d.polygon([peak, (px, y - hgt + sh * 1.05), (px + sl * 0.5, y - hgt + sh * 0.7), (px + sl, y - hgt + sh)], fill=(196, 204, 216, 255))
            d.line([(x - half, y), peak, (x + half, y)], fill=(60, 50, 42, 200), width=1)
        elif kind == "hill":
            w = s; hh = s * 0.55
            ds.ellipse([x - w + 3, y - hh + 3, x + w + 3, y + hh * 0.4 + 3], fill=(0, 0, 0, 50))
            d.pieslice([x - w, y - hh * 2, x + w, y + hh * 0.2 * 0], 180, 360, fill=(150, 140, 92, 255))
            d.pieslice([x - w * 0.2, y - hh * 1.7, x + w, y], 270, 360, fill=(116, 108, 70, 255))
            d.arc([x - w, y - hh * 2, x + w, y], 180, 360, fill=(80, 72, 46, 220), width=1)
        elif kind == "conifer":
            hgt = 11 * s; wdt = 4.2 * s
            ds.ellipse([x - 2, y - 1, x + wdt + 5, y + 3], fill=(0, 0, 0, 80))
            dark = (34, 66, 40); light = (58, 98, 52)
            for tier in range(3):
                ty = y - tier * hgt * 0.28
                tw = wdt * (1 - tier * 0.22)
                d.polygon([(x - tw, ty), (x, ty - hgt * 0.55), (x + tw, ty)], fill=dark + (255,))
                d.polygon([(x - tw, ty), (x, ty - hgt * 0.55), (x - tw * 0.1, ty)], fill=light + (255,))
            d.line([(x, y), (x, y + 2)], fill=(70, 45, 25, 255), width=1)
        elif kind == "oak":
            r = 4.2 * s
            ds.ellipse([x - r + 3, y - r * 0.5 + 2, x + r + 4, y + r * 0.5 + 3], fill=(0, 0, 0, 80))
            d.line([(x, y), (x, y - r)], fill=(80, 55, 30, 255), width=2)
            d.ellipse([x - r, y - r * 2.3, x + r, y - r * 0.3], fill=(52, 92, 44, 255))
            d.ellipse([x - r * 0.75, y - r * 2.2, x + r * 0.2, y - r * 1.2], fill=(84, 128, 62, 255))
        elif kind == "reed":
            for k in range(3):
                ox = rng.uniform(-3, 3)
                d.line([(x + ox, y), (x + ox + rng.uniform(-1.5, 1.5), y - rng.uniform(4, 8))], fill=(70, 96, 60, 230), width=1)
            if rng.random() < 0.3:
                d.ellipse([x - 4, y - 1, x + 4, y + 2], fill=(70, 110, 120, 200))
    shadow = shadow.filter(ImageFilter.GaussianBlur(1.5))
    out = Image.alpha_composite(base, shadow)
    out = Image.alpha_composite(out, layer)
    # gentle vignette towards the map edge
    vig = np.clip(1.15 - 0.35 * (((xx - W / 2) / (W / 2)) ** 2 + ((yy - H / 2) / (H / 2)) ** 2), 0.7, 1.0)
    arr = np.array(out.convert("RGB")).astype(float) * vig[..., None]
    Image.fromarray(np.clip(arr, 0, 255).astype(np.uint8)).save(f"{OUT}/assets/map/terrain.png", optimize=True)
    return {"riv": riv}
