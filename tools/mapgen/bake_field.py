#!/usr/bin/env python3
"""Bakes border distance fields for the map shader from assets/map/province_ids.png.

The shader used to find province borders, realm borders and the coast by sampling the id map
dozens of times per pixel, every frame. Province shapes never change, so all of that is worked
out once here and the shader reads it back with a couple of lookups:

  province_field.png  (read with linear filtering, so lines stay smooth at any zoom)
      R = signed distance to the border with the nearest other region, 0.5 = on the border
          (+-SIGNED_RANGE map px). Positive on the side of whichever of the two regions has
          the lower id, so the value runs smoothly through zero across the border and the
          shader can tell which side of the smoothed line a pixel is really on.
      G = distance to the second nearest other region   (0..DIST_RANGE map px)
      B = signed distance to the coast, 0.5 = shoreline, land above (+-COAST_RANGE map px)
  province_near.png   (read with nearest filtering)
      R = id value of the nearest other region, G = id value of the second nearest
      (same encoding as province_ids.png: 0 = sea, province id + 1 otherwise)
  noise.png           seamless noise used for water glints, cloud shadows and ground variation

Run after tools/mapgen/gen.py whenever the province layout changes:
    python3 tools/mapgen/bake_field.py
"""
import os
import numpy as np
from PIL import Image
from scipy import ndimage
from scipy.special import ndtri

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..")
MAP = os.path.join(ROOT, "assets", "map")
DIST_RANGE = 12.0
SIGNED_RANGE = 8.0
COAST_RANGE = 8.0
SIGMA = 1.2
PAD = 16


def smooth_distance(own, other, edt):
    """Distance to a border that follows the smoothed outline instead of the pixel staircase."""
    frac = np.clip((own - other + 1.0) * 0.5, 1e-4, 1.0 - 1e-4)
    smooth = SIGMA * ndtri(frac)
    w = np.clip((edt - 1.5) / 1.5, 0.0, 1.0)
    return smooth * (1.0 - w) + edt * w


def bake_field():
    ids = np.array(Image.open(os.path.join(MAP, "province_ids.png")).convert("RGB"))[:, :, 0].astype(np.int32)
    H, W = ids.shape
    big = 1e9
    d1 = np.full((H, W), big, np.float32)
    d2 = np.full((H, W), big, np.float32)
    n1 = ids.copy()
    n2 = ids.copy()
    b1 = np.zeros((H, W), np.float32)   # smoothed coverage of the nearest other region
    own = np.zeros((H, W), np.float32)  # smoothed coverage of the pixel's own region
    slices = ndimage.find_objects(ids + 1)
    for r in range(int(ids.max()) + 1):
        sl = slices[r] if r < len(slices) else None
        if sl is None:
            continue
        y0, y1 = max(sl[0].start - PAD, 0), min(sl[0].stop + PAD, H)
        x0, x1 = max(sl[1].start - PAD, 0), min(sl[1].stop + PAD, W)
        crop = ids[y0:y1, x0:x1]
        mask = crop == r
        edt = ndimage.distance_transform_edt(~mask).astype(np.float32) - 0.5
        blur = ndimage.gaussian_filter(mask.astype(np.float32), SIGMA)
        own[y0:y1, x0:x1][mask] = blur[mask]
        cand = (~mask) & (edt < DIST_RANGE + 1.0)
        v_d1, v_d2 = d1[y0:y1, x0:x1], d2[y0:y1, x0:x1]
        v_n1, v_n2 = n1[y0:y1, x0:x1], n2[y0:y1, x0:x1]
        v_b1 = b1[y0:y1, x0:x1]
        first = cand & (edt < v_d1)
        second = cand & ~first & (edt < v_d2)
        # The old nearest becomes second nearest where this region is now nearest.
        v_d2[first] = v_d1[first]
        v_n2[first] = v_n1[first]
        v_d1[first] = edt[first]
        v_n1[first] = r
        v_b1[first] = blur[first]
        v_d2[second] = edt[second]
        v_n2[second] = r
    has1 = d1 < big
    d1s = np.where(has1, smooth_distance(own, b1, np.minimum(d1, DIST_RANGE)), DIST_RANGE)
    d2c = np.where(d2 < big, d2, DIST_RANGE)
    n2 = np.where(d2 < big, n2, ids)

    land = ids > 0
    to_water = ndimage.distance_transform_edt(land) - 0.5
    to_land = ndimage.distance_transform_edt(~land) - 0.5
    signed = np.where(land, to_water, -to_land)
    frac = np.clip(ndimage.gaussian_filter(land.astype(np.float32), SIGMA), 1e-4, 1.0 - 1e-4)
    w = np.clip((np.abs(signed) - 1.5) / 1.5, 0.0, 1.0)
    coast = SIGMA * ndtri(frac) * (1.0 - w) + signed * w

    field = np.zeros((H, W, 3), np.uint8)
    side = np.where(ids < n1, 1.0, -1.0)
    signed1 = np.clip(d1s, -SIGNED_RANGE, SIGNED_RANGE) * side
    field[:, :, 0] = np.clip((signed1 / SIGNED_RANGE * 0.5 + 0.5) * 255.0 + 0.5, 0, 255)
    field[:, :, 1] = np.clip(d2c / DIST_RANGE * 255.0 + 0.5, 0, 255)
    field[:, :, 2] = np.clip((coast / COAST_RANGE * 0.5 + 0.5) * 255.0 + 0.5, 0, 255)
    Image.fromarray(field).save(os.path.join(MAP, "province_field.png"), optimize=True)
    near = np.zeros((H, W, 3), np.uint8)
    near[:, :, 0] = n1
    near[:, :, 1] = n2
    Image.fromarray(near).save(os.path.join(MAP, "province_near.png"), optimize=True)
    print("baked province_field.png and province_near.png", (W, H))


def tile_noise(size, cells, rng):
    """Seamless value noise: a random grid of `cells` x `cells`, smoothly interpolated."""
    g = rng.random((cells, cells)).astype(np.float32)
    t = np.arange(size, dtype=np.float32) * cells / size
    i0 = np.floor(t).astype(int) % cells
    i1 = (i0 + 1) % cells
    f = t - np.floor(t)
    f = f * f * (3.0 - 2.0 * f)
    top = g[i0][:, i0] * (1 - f)[None, :] + g[i0][:, i1] * f[None, :]
    bot = g[i1][:, i0] * (1 - f)[None, :] + g[i1][:, i1] * f[None, :]
    return top * (1 - f)[:, None] + bot * f[:, None]


def bake_noise():
    rng = np.random.default_rng(7341)
    size = 256
    out = np.zeros((size, size, 3), np.float32)
    # R: plain value noise (32 cells), G: a second plain layer, B: soft fractal noise for clouds.
    out[:, :, 0] = tile_noise(size, 32, rng)
    out[:, :, 1] = tile_noise(size, 32, rng)
    out[:, :, 2] = (tile_noise(size, 4, rng) * 0.5 + tile_noise(size, 8, rng) * 0.3 + tile_noise(size, 16, rng) * 0.2)
    Image.fromarray(np.clip(out * 255.0, 0, 255).astype(np.uint8)).save(os.path.join(MAP, "noise.png"), optimize=True)
    print("baked noise.png")


if __name__ == "__main__":
    bake_field()
    bake_noise()
