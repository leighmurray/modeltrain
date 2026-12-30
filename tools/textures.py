"""Generates the tileable PBR maps (albedo, normal, roughness/height) in assets/textures."""
import os
import numpy as np
from PIL import Image
from scipy.ndimage import gaussian_filter
from scipy.spatial import cKDTree

OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "assets", "textures")
os.makedirs(OUT, exist_ok=True)


def spectral(n, power, seed, stretch=(1, 1), lo=1):
    """Tileable fractal noise in 0..1; `stretch` > 1 makes it vary slower on that axis (y, x)."""
    r = np.random.default_rng(seed)
    fy = np.fft.fftfreq(n)[:, None] * n * stretch[0]
    fx = np.fft.rfftfreq(n)[None, :] * n * stretch[1]
    f = np.hypot(fx, fy)
    f[0, 0] = 1
    spec = np.fft.rfft2(r.standard_normal((n, n))) * f ** -power * (f >= lo)
    spec[0, 0] = 0
    v = np.fft.irfft2(spec, s=(n, n))
    a, b = np.percentile(v, (1, 99))
    return np.clip((v - a) / (b - a), 0, 1)


def worley(n, count, seed):
    r = np.random.default_rng(seed)
    p = r.random((count, 2)) * n
    t = cKDTree(p, boxsize=n)
    y, x = np.mgrid[0:n, 0:n] + .5
    d, i = t.query(np.stack([x.ravel(), y.ravel()], 1) % n, k=2, workers=-1)
    return d[:, 0].reshape(n, n), d[:, 1].reshape(n, n), i[:, 0].reshape(n, n)


def ramp(v, *stops):
    pos = [s[0] for s in stops]
    cols = np.array([[int(s[1][i:i + 2], 16) / 255 for i in (0, 2, 4)] for s in stops])
    return np.stack([np.interp(v, pos, cols[:, k]) for k in range(3)], -1)


def save(name, albedo, height, rough, strength):
    dy = (np.roll(height, -1, 0) - np.roll(height, 1, 0)) * strength
    dx = (np.roll(height, -1, 1) - np.roll(height, 1, 1)) * strength
    nrm = np.stack([-dx, dy, np.ones_like(dx)], -1)
    nrm /= np.linalg.norm(nrm, axis=-1, keepdims=True)
    # Painted at double size, then halved, which keeps fine joints free of aliasing.
    img = lambda a: Image.fromarray((np.clip(a, 0, 1) * 255 + .5).astype(np.uint8)).reduce(2)
    img(albedo).save(f"{OUT}/{name}_albedo.webp", quality=90)
    img(nrm * .5 + .5).save(f"{OUT}/{name}_normal.webp", quality=93)
    cavity = np.clip(.5 + (height - gaussian_filter(height, 6, mode="wrap")) * 2.5, 0, 1)
    img(np.stack([cavity, rough, height], -1)).save(f"{OUT}/{name}_orm.webp", quality=88)


def blocks(n, cols, rows, joint, seed, jitter=0.0):
    """Running-bond blocks: (mask 0 in joint .. 1 on face, id)."""
    y, x = np.mgrid[0:n, 0:n] / n
    wob = (spectral(n, 1.4, seed + 5, lo=8) - .5) * jitter
    v = (y * rows + wob) % rows
    row = np.floor(v).astype(int)
    u = (x * cols + (row % 2) * .5 + wob * cols / rows) % cols
    col = np.floor(u).astype(int)
    w, h = n / cols, n / rows
    du = np.minimum(u % 1, 1 - u % 1) * w
    dv = np.minimum(v % 1, 1 - v % 1) * h
    return np.clip(np.minimum(du, dv) / joint - .5, 0, 1), row * cols + col


def brick(n=2048):
    r = np.random.default_rng(1)
    m, i = blocks(n, 20, 58, 3.2, 1, .12)
    fine, big = spectral(n, 1.0, 2, lo=20), spectral(n, 1.7, 3)
    tone = r.random(i.max() + 1)[i]
    face = ramp(np.clip(tone * .75 + fine * .25, 0, 1), (0, "4d2a22"), (.25, "7c4030"), (.6, "95503a"), (.85, "a9654a"), (1, "b98262"))
    face *= (.78 + .3 * big)[..., None]
    mortar = ramp(fine, (0, "7d766a"), (1, "aaa294")) * (.8 + .25 * big)[..., None]
    h = m * (.75 + .1 * tone) + fine * .16
    save("brick", mortar * (1 - m[..., None]) + face * m[..., None], h, .82 + .14 * fine, 5)


def slate(n=1024):
    r = np.random.default_rng(4)
    y, x = np.mgrid[0:n, 0:n] / n
    m, i = blocks(n, 16, 20, 2.0, 7)
    tone = r.random(i.max() + 1)[i]
    fine, moss = spectral(n, 1.1, 5, (1, .5), 10), spectral(n, 1.8, 6)
    c = ramp(np.clip(tone * .7 + fine * .3, 0, 1), (0, "2f353b"), (.5, "4b525a"), (1, "6a6d70")) * (.35 + .65 * m)[..., None]
    k = np.clip((moss - .7) * 4, 0, .55)[..., None]
    c = c * (1 - k) + ramp(fine, (0, "4b5034"), (1, "7c7b52")) * k
    save("slate", c, ((y * 20) % 1) * .8 * m + fine * .12 + tone * .1, .62 + .25 * fine, 4)


def stone(n=2048):
    r = np.random.default_rng(8)
    m, i = blocks(n, 7, 13, 9, 9, .3)
    tone = r.random(i.max() + 1)[i]
    fine, big = spectral(n, 1.25, 10, lo=6), spectral(n, 1.8, 11)
    c = ramp(np.clip(tone * .5 + fine * .5, 0, 1), (0, "5c564b"), (.5, "8a8272"), (1, "ada590")) * (.62 + .5 * big)[..., None]
    soot = np.clip((spectral(n, 1.9, 12, (.3, 1)) - .5) * 1.4, 0, .5)[..., None]
    c = c * (.4 + .6 * m)[..., None] * (1 - soot * .7)
    save("stone", c, m * .6 + fine * .5, .85 + .12 * fine, 7)


def wood(n=2048):
    warp = spectral(n, 2.2, 14)
    grain = spectral(n, .75, 15, (.12, 6), 3)
    pores = spectral(n, .35, 16, (.3, 14), 30)
    rings = .5 + .5 * np.sin((np.mgrid[0:n, 0:n][0] / n * 14 + warp * 5) * 2 * np.pi)
    v = np.clip(.45 * grain + .3 * rings + .25 * pores, 0, 1)
    save("wood", ramp(v, (0, "4f3f31"), (.45, "8a725a"), (1, "b8a085")), v, .62 + .25 * pores, 5)


def ground(n=2048):
    d1, d2, i = worley(n, 16000, 17)
    r = np.random.default_rng(18)
    tone = r.random(i.max() + 1)[i]
    grit = np.clip((d2 - d1) / 6, 0, 1)
    fine, big = spectral(n, .9, 19, lo=8), spectral(n, 1.8, 20)
    v = np.clip(tone * .35 + fine * .4 + big * .25, 0, 1)
    c = ramp(v, (0, "2f2419"), (.4, "57442f"), (.75, "7d674a"), (1, "a08c6b")) * (.6 + .4 * grit)[..., None]
    save("ground", c, grit * .4 * tone + fine * .5 + big * .2, .9 + .08 * fine, 6)


def rock(n=2048):
    strata = spectral(n, 1.5, 22, (.35, 1.6))
    d1, d2, i = worley(n, 260, 23)
    crack = np.clip((d2 - d1) / 14, 0, 1) ** .5
    fine = spectral(n, 1.2, 24, lo=5)
    v = np.clip(.5 * strata + .5 * fine, 0, 1)
    c = ramp(v, (0, "3c3831"), (.5, "726a5c"), (1, "a39a87")) * (.55 + .45 * crack)[..., None]
    save("rock", c, crack * .5 + strata * .6 + fine * .35, .86 + .1 * fine, 9)


def coal(n=1024):
    d1, d2, i = worley(n, 900, 25)
    r = np.random.default_rng(26)
    a = r.standard_normal((900, 2))[i]
    y, x = np.mgrid[0:n, 0:n] / n
    h = np.clip((d2 - d1) / 14, 0, 1) * .6 + r.random(900)[i] * .4
    f = spectral(n, 1, 27)
    save("coal", ramp(f, (0, "0c0c0e"), (1, "26262a")), h, .25 + .45 * f, 8)


def noise(n=1024):
    """Grime, fine speckle, streaks and scratches packed for the surface shader."""
    a = spectral(n, 1.7, 30)
    b = spectral(n, .9, 31, lo=12)
    c = spectral(n, 1.3, 32, (.25, 3), 2)
    s = np.zeros((n, n))
    r = np.random.default_rng(33)
    for _ in range(900):
        x, y, t, l = r.random() * n, r.random() * n, r.normal(0, .5) + (r.random() < .5) * np.pi / 2, r.integers(20, 140)
        k = np.arange(l)
        s[((y + k * np.sin(t)) % n).astype(int), ((x + k * np.cos(t)) % n).astype(int)] += r.random()
    s = np.clip(gaussian_filter(s, .7, mode="wrap") * 1.6, 0, 1)
    Image.fromarray((np.stack([a, b, c, s], -1) * 255).astype(np.uint8)).save(f"{OUT}/noise.png")


if __name__ == "__main__":
    from concurrent.futures import ProcessPoolExecutor
    with ProcessPoolExecutor(4) as ex:
        for j in [ex.submit(f) for f in (brick, slate, stone, wood, ground, rock, coal, noise)]:
            j.result()
