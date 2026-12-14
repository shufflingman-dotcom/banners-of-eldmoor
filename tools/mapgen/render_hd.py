"""Paints the HD world map (assets/map/terrain_hd.jpg, 2 px per map unit) out of Ollie's
painted art: ground tiles blended by terrain, relief shading, painted trees, rocks, bushes
and reeds stamped across the land, sandy coasts and painted water.

Painted world-map pieces in art_src/map/world/ are used when present:
  mountain_1.png ...  big painted peaks, stamped across mountain provinces
  hill_1.png ...      rolling hills, stamped across hill provinces
  forest_1.png ...    painted forest canopy clumps, stamped through forests
Without them, mountains and hills are painted from relief shading and rock texture.

Run from tools/mapgen:  ELDMOOR_HD=1 python3 gen.py <out dir>
"""
import glob, os
import numpy as np
from scipy import ndimage
from PIL import Image

S = 2  # HD pixels per map unit
ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
GROUND = os.path.join(ROOT, "art_src", "map", "ground")
SPRITES = os.path.join(ROOT, "art_src", "map", "sprites")
WORLD = os.path.join(ROOT, "art_src", "map", "world")
KINDS = ["plains", "forest", "hills", "mountains", "marsh"]


def tile_tex(name, size, H2, W2):
    """A seamless ground tile scaled to `size` px and repeated over the whole map (float RGB)."""
    a = np.asarray(Image.open(os.path.join(GROUND, name + ".png")).convert("RGB"))
    if np.array_equal(a[:, 0], a[:, -1]):
        a = a[:, :-1]
    if np.array_equal(a[0], a[-1]):
        a = a[:-1]
    big = Image.fromarray(np.tile(a, (3, 3, 1))).resize((size * 3, size * 3), Image.LANCZOS)
    t = np.asarray(big.crop((size, size, size * 2, size * 2))).astype(np.float32) / 255.0
    reps = (H2 // size + 1, W2 // size + 1, 1)
    return np.tile(t, reps)[:H2, :W2]


def noise(H2, W2, scales, weights, rng):
    f = np.zeros((H2, W2), np.float32)
    for s, w in zip(scales, weights):
        small = rng.standard_normal((H2 // s + 3, W2 // s + 3))
        small = ndimage.gaussian_filter(small, 1.0)
        f += w * ndimage.zoom(small, s, order=3)[:H2, :W2]
    f -= f.mean()
    f /= f.std()
    return f


class Stamps:
    """Painted sprites, cached at the sizes they are stamped at."""

    def __init__(self):
        self.cache = {}

    def names(self, folder, prefix):
        return sorted(glob.glob(os.path.join(folder, prefix + "_[0-9]*.png")))

    def get(self, path, width):
        key = (path, width)
        if key not in self.cache:
            im = Image.open(path).convert("RGBA")
            h = max(1, round(im.height * width / im.width))
            self.cache[key] = im.resize((width, h), Image.LANCZOS)
        return self.cache[key]


TILE_COLS, TILE_ROWS = 4, 2  # painted sections: 4 x 2 tiles of 1024 x 1280 px


def painted_tiles(W2, H2):
    """Ollie's hand-painted map sections (art_src/map/world/tiles/world_r<row>_c<col>.png),
    stitched into the whole map, or None until all eight are there."""
    tw, th = W2 // TILE_COLS, H2 // TILE_ROWS
    out = Image.new("RGB", (W2, H2))
    for r in range(TILE_ROWS):
        for c in range(TILE_COLS):
            path = os.path.join(WORLD, "tiles", f"world_r{r + 1}_c{c + 1}.png")
            if not os.path.exists(path):
                return None
            out.paste(Image.open(path).convert("RGB").resize((tw, th), Image.LANCZOS), (c * tw, r * th))
    return out


def render_hd(OUT, W, H, land, pid, kinds, elev, moist, dist_coast, riv):
    rng = np.random.default_rng(4242)
    H2, W2 = H * S, W * S
    tiles = painted_tiles(W2, H2)
    if tiles is not None:
        tiles.save(f"{OUT}/assets/map/terrain_hd.jpg", quality=92, optimize=True)
        print("hd map from painted sections")
        return
    up = lambda a, order=1: ndimage.zoom(a.astype(np.float32), S, order=order)[:H2, :W2]

    landf = ndimage.gaussian_filter(up(land), 1.0)
    landm = landf > 0.5
    dist_c = ndimage.distance_transform_edt(landm).astype(np.float32)
    depth = ndimage.distance_transform_edt(~landm).astype(np.float32)
    kind_idx = np.array([KINDS.index(k) for k in kinds] + [0])[pid]
    kind_idx = np.where(land, kind_idx, -1)

    # ---------------- painted ground, blended softly between terrains
    tex = {
        0: tile_tex("ground_grass", 192, H2, W2),
        1: tile_tex("ground_forest", 192, H2, W2),
        2: tile_tex("ground_hills", 192, H2, W2),
        3: tile_tex("ground_rock", 192, H2, W2),
        4: tile_tex("ground_marsh", 192, H2, W2),
    }
    meadow = tile_tex("ground_meadow", 192, H2, W2)
    mix = np.clip((noise(H2, W2, [160, 60], [1, .5], rng) - 0.4) * 1.5, 0, 1)[..., None]
    tex[0] = tex[0] * (1 - mix) + meadow * mix
    col = np.zeros((H2, W2, 3), np.float32)
    wsum = np.zeros((H2, W2), np.float32)
    for k in range(5):
        wk = up(ndimage.gaussian_filter((kind_idx == k).astype(np.float32), 6))
        col += tex[k] * wk[..., None]
        wsum += wk
    col /= np.maximum(wsum, 1e-4)[..., None]
    del tex, meadow

    # ---------------- relief: hillshade from elevation plus ridged detail in high ground
    relief_amt = np.array([0.12, 0.2, 0.9, 2.4, 0.08], np.float32)[np.clip(kind_idx, 0, 4)]
    relief_amt = up(ndimage.gaussian_filter(relief_amt * land, 8))
    ridged = 1 - np.abs(noise(H2, W2, [90, 40, 16, 6], [1, .6, .35, .2], rng))
    hgt = up(ndimage.gaussian_filter(elev, 6)) * 0.5 + (ridged * 0.9 + noise(H2, W2, [24, 8], [1, .5], rng) * 0.15) * relief_amt
    gx = ndimage.sobel(hgt, axis=1)
    gy = ndimage.sobel(hgt, axis=0)
    shade = np.clip(1 + (-gx * 0.75 - gy * 0.75) * 1.3, 0.45, 1.5)
    col *= shade[..., None]
    # Snow on the highest peaks of the mountain ranges.
    mtn_w = up(ndimage.gaussian_filter((kind_idx == 3).astype(np.float32), 4))
    hm = hgt * mtn_w
    thr = np.quantile(hm[mtn_w > 0.6], 0.72) if (mtn_w > 0.6).any() else 1e9
    snow = np.clip((hm - thr) * 2.5, 0, 1)[..., None]
    # A light dusting only: thick snow reads as white paint from above.
    col = col * (1 - snow * 0.35) + np.array([0.9, 0.9, 0.92], np.float32) * shade[..., None] * snow * 0.35

    # ---------------- coast: sand, wet edge, then painted water
    sand = tile_tex("ground_sand", 160, H2, W2)
    beach = np.clip((14 - dist_c) / 8.0, 0, 1)[..., None]
    col = col * (1 - beach) + sand * shade[..., None] * beach
    del sand
    sea = tile_tex("water_sea", 384, H2, W2)
    shallow = np.array([0.24, 0.62, 0.64], np.float32)
    midc = np.array([0.08, 0.38, 0.56], np.float32)
    deep = np.array([0.03, 0.17, 0.36], np.float32)
    t1 = np.clip(depth / 56.0, 0, 1)[..., None]
    t2 = np.clip((depth - 56) / 280.0, 0, 1)[..., None]
    water = (shallow * (1 - t1) + midc * t1) * (1 - t2) + deep * t2
    sea_l = sea.mean(axis=2, keepdims=True)
    water = water * (0.75 + 0.5 * sea_l / max(float(sea_l.mean()), 1e-3)) * 0.85 + sea * 0.15
    foam = np.clip(1 - depth / 5.0, 0, 1)[..., None] * (~landm)[..., None]
    water = water * (1 - foam * 0.6) + np.array([0.92, 0.95, 0.95], np.float32) * foam * 0.6
    a = np.clip(landf, 0, 1)[..., None]
    a = np.clip((a - 0.4) * 5, 0, 1)
    img = col * a + water * (1 - a)
    del col

    # ---------------- rivers in painted water
    rv = np.clip(ndimage.gaussian_filter(ndimage.grey_dilation(up(riv), size=3), 0.8) * 1.2, 0, 1)
    bank = np.clip(ndimage.gaussian_filter(rv, 3) * 2.5, 0, 1) * landm
    img *= (1 - 0.22 * bank)[..., None]
    rc = (np.array([0.16, 0.42, 0.5], np.float32) * 0.8 + sea * 0.2)
    img = img * (1 - rv[..., None]) + rc * rv[..., None]
    del sea, rc

    base = Image.fromarray((np.clip(img, 0, 1) * 255).astype(np.uint8)).convert("RGBA")
    del img

    # ---------------- painted sprites across the land
    st = Stamps()
    pines = st.names(SPRITES, "tree_pine")
    oaks = st.names(SPRITES, "tree_oak") + st.names(SPRITES, "tree_small")
    rocks = st.names(SPRITES, "rock")
    bushes = st.names(SPRITES, "bush")
    reeds = st.names(SPRITES, "reeds")
    mountains = st.names(WORLD, "mountain")
    hills = st.names(WORLD, "hill")
    forests = st.names(WORLD, "forest")
    river_any = rv > 0.2
    kind_hd = np.where(landm, up(np.where(kind_idx < 0, 0, kind_idx), 0).astype(int), -1)

    occupied = np.zeros((H2 // 8 + 1, W2 // 8 + 1), bool)

    def occupy(x, y, r):
        occupied[max(0, (y - r) // 8):(y + r) // 8 + 1, max(0, (x - r) // 8):(x + r) // 8 + 1] = True

    def free(x, y, r):
        return not occupied[max(0, (y - r) // 8):(y + r) // 8 + 1, max(0, (x - r) // 8):(x + r) // 8 + 1].any()

    # Keep province centres clear for castles, banners and labels.
    for k in range(pid.max() + 1):
        ys, xs = np.nonzero(pid == k)
        cy, cx = int(ys.mean()), int(xs.mean())
        j = ((xs - cx) ** 2 + (ys - cy) ** 2).argmin()
        occupy(int(xs[j]) * S, int(ys[j]) * S - 10, 34)

    def ok(x, y, margin):
        return 0 <= x < W2 and 0 <= y < H2 and landm[y, x] and dist_c[y, x] > margin and not river_any[y, x]

    stamps = []  # (y, path, width, x)

    def scatter(count, kinds_ok, pool, wmin, wmax, gap, margin=6, cond=None, claim=True):
        if not pool:
            return 0
        mask = np.isin(kind_hd, kinds_ok)
        ys, xs = np.nonzero(mask[::2, ::2])
        if len(xs) == 0:
            return 0
        pick = rng.integers(0, len(xs), size=count * 6)
        pts = np.column_stack([xs[pick] * 2 + rng.integers(0, 2, len(pick)), ys[pick] * 2 + rng.integers(0, 2, len(pick))])
        placed = 0
        for x, y in pts:
            if placed >= count:
                break
            if kind_hd[y, x] in kinds_ok and ok(x, y, margin) and (cond is None or cond(x, y)) and free(x, y, gap):
                if claim:
                    occupy(x, y, max(1, gap - 2))
                stamps.append((y, pool[rng.integers(len(pool))], int(rng.uniform(wmin, wmax)), x))
                placed += 1
        return placed

    copse = noise(H2, W2, [70], [1], rng) > 0.9
    if mountains:
        scatter(900, (3,), mountains, 70, 120, 26, 30)
        scatter(500, (2,), mountains, 46, 64, 22, 24)
    if hills:
        scatter(1400, (2,), hills, 40, 60, 16, 16)
    scatter(1200, (3, 2), rocks, 10, 18, 7, 8)
    if forests:
        scatter(2600, (1,), forests, 40, 64, 14, 10)
    scatter(30000, (1,), pines + oaks[:4], 11, 17, 4, 8)
    scatter(9000, (0, 4), oaks + pines[:2], 12, 18, 5, 8, cond=lambda x, y: copse[y, x])
    scatter(3000, (2,), pines + oaks, 11, 16, 5, 8)
    scatter(2500, (0, 2), bushes, 6, 9, 4, 6)
    scatter(3500, (4,), reeds, 6, 9, 3, 6, claim=False)
    stamps.sort(key=lambda s: s[0])
    for y, path, w, x in stamps:
        spr = st.get(path, w)
        # Sprites stand on their ground point at 15/16 of their height.
        px, py = x - spr.width // 2, y - int(spr.height * 15 / 16)
        if px < 0 or py < 0 or px + spr.width > W2 or py + spr.height > H2:
            continue
        base.alpha_composite(spr, dest=(int(px), int(py)))
    print("hd stamps", len(stamps))

    # ---------------- warm late-afternoon grade and a soft vignette
    arr = np.asarray(base.convert("RGB")).astype(np.float32)
    arr *= np.array([1.05, 1.0, 0.9], np.float32)
    yy, xx = np.mgrid[0:H2, 0:W2]
    vig = np.clip(1.12 - 0.3 * (((xx - W2 / 2) / (W2 / 2)) ** 2 + ((yy - H2 / 2) / (H2 / 2)) ** 2), 0.72, 1.0)
    arr *= vig[..., None].astype(np.float32)
    final = Image.fromarray(np.clip(arr, 0, 255).astype(np.uint8))
    final.save(f"{OUT}/assets/map/terrain_hd.jpg", quality=90, optimize=True)
    print("hd map", W2, "x", H2)
    guides = os.environ.get("ELDMOOR_GUIDES")
    if guides:
        write_guides(guides, final, landm, kind_hd, rv, pid)


def write_guides(folder, final, landm, kind_hd, rv, pid):
    """Guide images for painting the map by hand, one pair per section:
    *_layout.png  flat colours: sea, terrain zones, rivers; red dots = keep clear for castles
    *_current.png the current game map for that section, to paint over"""
    os.makedirs(folder, exist_ok=True)
    H2, W2 = landm.shape
    pal = np.array([[150, 196, 96], [40, 96, 44], [196, 170, 110], [130, 126, 122], [90, 140, 120]], np.uint8)
    lay = np.where(landm[..., None], pal[np.clip(kind_hd, 0, 4)], np.array([40, 90, 160], np.uint8))
    lay[rv > 0.3] = (60, 140, 220)
    img = Image.fromarray(lay.astype(np.uint8))
    from PIL import ImageDraw
    d = ImageDraw.Draw(img)
    for k in range(pid.max() + 1):
        ys, xs = np.nonzero(pid == k)
        cy, cx = ys.mean(), xs.mean()
        j = ((xs - cx) ** 2 + (ys - cy) ** 2).argmin()
        x, y = xs[j] * S, ys[j] * S
        d.ellipse([x - 14, y - 34, x + 14, y + 6], outline=(220, 30, 30), width=4)
    img.resize((W2 // 4, H2 // 4), Image.LANCZOS).save(os.path.join(folder, "world_overview_layout.png"))
    final.resize((W2 // 4, H2 // 4), Image.LANCZOS).save(os.path.join(folder, "world_overview_current.png"))
    tw, th = W2 // TILE_COLS, H2 // TILE_ROWS
    for r in range(TILE_ROWS):
        for c in range(TILE_COLS):
            box = (c * tw, r * th, (c + 1) * tw, (r + 1) * th)
            img.crop(box).save(os.path.join(folder, f"world_r{r + 1}_c{c + 1}_layout.png"))
            final.crop(box).save(os.path.join(folder, f"world_r{r + 1}_c{c + 1}_current.jpg"), quality=88)
    print("guides in", folder)
