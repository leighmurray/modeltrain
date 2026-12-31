"""Paints the billowing puffs that make up steam and smoke.

Four clouds are built as lumpy volumes, then each is lit from the right, the top and the left by
measuring how much cloud the light has to pass through. The game blends those three views by where
the sun is, so every puff is shaded as a solid thing. Red = right, green = top, blue = left,
alpha = how thick the cloud is.
"""
import os

import numpy as np
from PIL import Image
from scipy.ndimage import gaussian_filter, zoom

OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "assets", "textures")
N = 112


def fbm(rng, octaves):
    v = np.zeros((N, N, N), np.float32)
    amp = 1.0
    for k in octaves:
        g = rng.standard_normal((k + 3,) * 3).astype(np.float32)
        z = zoom(g, (N + 24) / (k + 3), order=3)
        o = (z.shape[0] - N) // 2
        v += amp * z[o:o + N, o:o + N, o:o + N]
        amp *= .55
    return v


def cloud(seed):
    rng = np.random.default_rng(seed)
    ax = np.linspace(-1, 1, N, dtype=np.float32)
    z, y, x = np.meshgrid(ax, ax, ax, indexing="ij")
    field = np.full((N, N, N), -9.0, np.float32)
    for i in range(26):  # florets crowded round a core
        d = rng.normal(size=3)
        d /= np.linalg.norm(d)
        r = rng.uniform(.16, .34) if i else .5
        c = d * (rng.uniform(.2, .62) if i else 0)
        c *= (1 - r * .55)
        s = r - np.sqrt((x - c[0]) ** 2 + (y - c[1]) ** 2 + (z - c[2]) ** 2)
        field = np.maximum(field, s)
    field = field + .085 * fbm(rng, (5, 10, 20, 34))
    edge = 1 - np.clip((np.sqrt(x * x + y * y + z * z) - .60) / .38, 0, 1) ** 1.4
    return np.clip(field * 5 + .30, 0, 1) * edge


def lit(d, axis, back):
    v = np.flip(d, axis) if back else d
    t = np.cumsum(v, axis) - v
    t = np.flip(t, axis) if back else t
    return np.exp(-gaussian_filter(t, 1.2) * 10.5 / N) * .90 + np.exp(-gaussian_filter(t, 3) * 1.8 / N) * .10


def paint(seed):
    d = cloud(seed)
    s = d * 11 / N
    through = np.exp(-(np.cumsum(s, 0) - s))  # looking along +z from the front
    w = through * (1 - np.exp(-s))
    a = w.sum(0)
    out = [(w * lit(d, ax, b)).sum(0) / np.maximum(a, 1e-3) for ax, b in ((2, True), (1, False), (2, False))]
    a = np.clip(a, 0, 1) * np.clip(d.sum(0) / N * 3.6, 0, 1) ** .9
    img = np.stack(out + [a], -1)
    return np.asarray(Image.fromarray((np.clip(img, 0, 1) * 255).astype(np.uint8), "RGBA").resize((256, 256), Image.BICUBIC))


if __name__ == "__main__":
    from concurrent.futures import ProcessPoolExecutor
    with ProcessPoolExecutor(4) as ex:
        t = list(ex.map(paint, (3, 8, 21, 34)))
    Image.fromarray(np.concatenate([np.concatenate(t[:2], 1), np.concatenate(t[2:], 1)], 0)).save(f"{OUT}/puffs.png")
