"""Generates stand-in seamless ground tiles for the close-up map (assets/map/ground_gen/).
Painted tiles dropped into assets/map/ground/ with the same names replace these.
Run: python3 tools/art/ground_gen.py   (needs numpy, pillow)
"""
import os
import numpy as np
from PIL import Image, ImageDraw, ImageFilter

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
OUT = os.path.join(ROOT, "assets", "map", "ground_gen")
N = 512
rng = np.random.default_rng(7341)


def noise(scale, power=2.0):
    """Periodic (seamless) fractal noise in 0..1 made by filtering white noise in frequency space."""
    f = np.fft.fftfreq(N)
    fx, fy = np.meshgrid(f, f)
    r = np.sqrt(fx ** 2 + fy ** 2) + 1e-6
    amp = 1.0 / (r * N / scale + 1.0) ** power
    ph = np.fft.fft2(rng.standard_normal((N, N)))
    n = np.real(np.fft.ifft2(ph * amp))
    n = (n - n.min()) / (n.max() - n.min())
    return n


def ramp(n, cols):
    cols = np.array(cols, dtype=float) / 255.0
    x = np.clip(n, 0, 1) * (len(cols) - 1)
    i = np.clip(x.astype(int), 0, len(cols) - 2)
    t = (x - i)[..., None]
    return cols[i] * (1 - t) + cols[i + 1] * t


def strokes(img, count, colours, length, width, angle_jitter=0.5, base_angle=-np.pi / 2):
    """Short painted strokes (grass blades, straw), wrapped so the tile stays seamless."""
    d = ImageDraw.Draw(img, "RGBA")
    for _ in range(count):
        x, y = rng.uniform(0, N, 2)
        a = base_angle + rng.uniform(-angle_jitter, angle_jitter)
        ln = length * rng.uniform(0.6, 1.3)
        c = colours[rng.integers(len(colours))]
        for ox in (-N, 0, N):
            for oy in (-N, 0, N):
                x0, y0 = x + ox, y + oy
                if -40 < x0 < N + 40 and -40 < y0 < N + 40:
                    d.line([(x0, y0), (x0 + np.cos(a) * ln, y0 + np.sin(a) * ln)], fill=c, width=width)


def dots(img, count, colours, rad):
    d = ImageDraw.Draw(img, "RGBA")
    for _ in range(count):
        x, y = rng.uniform(0, N, 2)
        r = rad * rng.uniform(0.6, 1.3)
        c = colours[rng.integers(len(colours))]
        for ox in (-N, 0, N):
            for oy in (-N, 0, N):
                d.ellipse([x + ox - r, y + oy - r, x + ox + r, y + oy + r], fill=c)


def to_img(arr):
    return Image.fromarray((np.clip(arr, 0, 1) * 255).astype(np.uint8), "RGB").convert("RGBA")


def shade(arr, n, amt):
    return arr * (1.0 - amt / 2 + amt * n[..., None])


def save(img, name):
    os.makedirs(OUT, exist_ok=True)
    img.convert("RGB").save(os.path.join(OUT, name + ".png"), optimize=True)
    print("built", name)


def grass(name, base, blades, flowers, nflowers):
    n = noise(6) * 0.6 + noise(40) * 0.4
    img = to_img(shade(ramp(n, base), noise(90), 0.25))
    strokes(img, 9000, blades, 7, 1, 0.6)
    img = img.filter(ImageFilter.GaussianBlur(0.4))
    strokes(img, 3500, [tuple(int(c * 1.15) for c in b[:3]) + (b[3],) for b in blades], 5, 1, 0.5)
    if nflowers:
        dots(img, nflowers, flowers, 1.6)
    save(img, name)


def main():
    g = [(78, 112, 38), (98, 136, 46), (122, 156, 58), (146, 170, 70)]
    blades = [(70, 104, 34, 150), (110, 146, 52, 150), (150, 176, 76, 140), (58, 88, 30, 150)]
    fl = [(240, 214, 80, 230), (250, 250, 240, 220), (186, 120, 200, 220), (240, 170, 60, 220)]
    grass("ground_grass", g, blades, fl, 160)
    grass("ground_meadow", [(96, 130, 44), (128, 160, 60), (158, 178, 74), (178, 186, 90)], blades, fl, 1300)
    grass("ground_forest", [(40, 62, 26), (56, 80, 32), (74, 96, 40), (92, 92, 50)],
          [(44, 70, 28, 160), (72, 96, 38, 150), (96, 80, 44, 140)], [(140, 100, 50, 200), (120, 70, 40, 200)], 600)
    # Hills: grass broken by stony patches.
    n = noise(5)
    stone = noise(10)
    arr = ramp(noise(6) * 0.6 + noise(40) * 0.4, [(96, 122, 50), (122, 146, 60), (146, 158, 80)])
    rock = ramp(noise(30), [(120, 112, 96), (150, 142, 124), (178, 170, 150)])
    m = np.clip((stone - 0.62) * 6, 0, 1)[..., None]
    img = to_img(shade(arr * (1 - m) + rock * m, n, 0.3))
    strokes(img, 6000, blades, 6, 1, 0.6)
    save(img.filter(ImageFilter.GaussianBlur(0.3)), "ground_hills")
    # Mountains: rock and scree.
    arr = ramp(noise(8) * 0.5 + noise(50) * 0.5, [(92, 86, 78), (124, 116, 104), (152, 144, 130), (182, 176, 162)])
    img = to_img(shade(arr, noise(20), 0.5))
    dots(img, 2500, [(80, 74, 66, 200), (190, 182, 168, 200), (120, 114, 104, 200)], 2.2)
    strokes(img, 1200, [(90, 110, 50, 150)], 4, 1, 0.6)
    save(img.filter(ImageFilter.GaussianBlur(0.5)), "ground_rock")
    # Marsh: dark wet grass with pools.
    arr = ramp(noise(8), [(52, 70, 34), (70, 90, 42), (92, 104, 54)])
    pools = np.clip((noise(6) - 0.66) * 8, 0, 1)[..., None]
    water = np.array([64, 86, 84]) / 255.0
    img = to_img(shade(arr * (1 - pools) + water * pools, noise(40), 0.3))
    strokes(img, 7000, [(70, 96, 40, 150), (110, 120, 60, 150), (60, 80, 36, 150)], 8, 1, 0.3)
    save(img, "ground_marsh")
    # Sand with pebbles.
    arr = ramp(noise(10) * 0.6 + noise(60) * 0.4, [(196, 172, 128), (216, 194, 148), (232, 214, 172)])
    img = to_img(shade(arr, noise(120), 0.15))
    dots(img, 900, [(160, 140, 110, 200), (120, 110, 96, 200), (236, 228, 210, 200)], 1.5)
    save(img.filter(ImageFilter.GaussianBlur(0.4)), "ground_sand")
    # Wheat: dense golden straw.
    arr = ramp(noise(20), [(176, 132, 52), (204, 162, 70), (226, 190, 96)])
    img = to_img(arr)
    strokes(img, 14000, [(236, 200, 110, 170), (190, 140, 56, 170), (246, 222, 150, 150), (160, 116, 46, 150)], 9, 1, 0.35, -np.pi / 2 + 0.2)
    save(img.filter(ImageFilter.GaussianBlur(0.3)), "ground_wheat")
    # Crops in rows.
    y = np.arange(N)[:, None] * np.ones((1, N))
    rows = (0.5 + 0.5 * np.cos(y / N * np.pi * 2 * 24)) ** 2
    arr = ramp(noise(15), [(80, 118, 40), (104, 142, 52), (130, 166, 64)])
    soil = np.array([110, 84, 54]) / 255.0
    img = to_img(arr * rows[..., None] + soil * (1 - rows[..., None]))
    dots(img, 2500, [(96, 140, 50, 200), (136, 176, 70, 180)], 2.0)
    save(img.filter(ImageFilter.GaussianBlur(0.5)), "ground_crops")
    # Ploughed furrows.
    fur = (0.5 + 0.5 * np.cos(y / N * np.pi * 2 * 28 + noise(30) * 2)) ** 1.5
    arr = ramp(noise(10) * 0.7 + fur * 0.3, [(86, 62, 40), (116, 86, 56), (142, 108, 72)])
    img = to_img(shade(arr, fur, 0.5))
    save(img.filter(ImageFilter.GaussianBlur(0.4)), "ground_ploughed")


if __name__ == "__main__":
    main()
