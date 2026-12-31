"""Draws the enamel gauge faces and engraved brass plate used by the cab controls."""
import math
import os

import numpy as np
from PIL import Image, ImageDraw, ImageFilter, ImageFont

HERE = os.path.dirname(os.path.abspath(__file__))
OUT = os.path.join(HERE, "..", "assets", "ui")
N = 1536
INK = (24, 22, 20, 255)
RED = (166, 28, 20, 255)


def font(size, weight=600):
    f = ImageFont.truetype(os.path.join(HERE, "..", "assets", "fonts", "Cabin.ttf"), size)
    axes = [a["name"] for a in f.get_variation_axes()]
    f.set_variation_by_axes([weight if b"eight" in (a if isinstance(a, bytes) else a.encode()) else 100 for a in axes])
    return f


def dial(name, top, major, minor, title, unit, red=None, band=None):
    """A face that sweeps from -135 to +135 degrees, clockwise from straight up."""
    r = np.random.default_rng(3)
    c = N / 2
    img = Image.new("RGBA", (N, N), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)
    d.ellipse((6, 6, N - 6, N - 6), fill=(233, 226, 206, 255))
    ang = lambda v: math.radians(-135 + 270 * v / top)
    at = lambda v, q: (c + q * c * math.sin(ang(v)), c - q * c * math.cos(ang(v)))
    d.ellipse((c * .09, c * .09, N - c * .09, N - c * .09), outline=INK, width=5)
    if band:
        d.arc((c * .125, c * .125, N - c * .125, N - c * .125), -225 + 270 * band[0] / top, -225 + 270 * band[1] / top, fill=(58, 104, 66, 255), width=34)
    for i in range(round(top / minor) + 1):
        v = i * minor
        big = abs(v / major - round(v / major)) < 1e-6
        d.line([at(v, .875), at(v, .74 if big else .81)], fill=INK, width=15 if big else 6)
        if big:
            d.text(at(v, .575), str(round(v)), font=font(160), fill=INK, anchor="mm")
    if red is not None:
        d.line([at(red, .895), at(red, .66)], fill=RED, width=20)
    d.text((c, c * .72), title, font=font(96, 700), fill=INK, anchor="mm")
    d.text((c, c * 1.30), unit, font=font(62, 600), fill=INK, anchor="mm")
    # years of handling: a yellowed rim and faint mottling
    a = np.asarray(img).astype(float)
    y, x = np.mgrid[0:N, 0:N]
    q = np.hypot(x - c, y - c) / c
    blot = np.asarray(Image.fromarray((r.random((24, 24)) * 255).astype(np.uint8)).resize((N, N), Image.BICUBIC)) / 255
    k = 1 - .30 * np.clip((q - .72) / .28, 0, 1) ** 2 - .06 * blot
    a[..., 0] *= k
    a[..., 1] *= k * (1 - .02 * blot)
    a[..., 2] *= k * (1 - .10 * np.clip(q, 0, 1))
    Image.fromarray(a.clip(0, 255).astype(np.uint8)).resize((512, 512), Image.LANCZOS).save(f"{OUT}/{name}.png")


def plate():
    """Brushed brass with a raised rim and corner screws, cut as a nine-patch."""
    w, h, s = 192, 80, 4
    W, H = w * s, h * s
    r = np.random.default_rng(6)
    grain = np.asarray(Image.fromarray((r.random((H, 12)) * 255).astype(np.uint8)).resize((W, H), Image.BICUBIC)) / 255
    base = np.array([176, 134, 66])[None, None] * (.86 + .2 * grain + .16 * np.linspace(1, 0, H)[:, None])[..., None]
    img = Image.fromarray(base.clip(0, 255).astype(np.uint8)).convert("RGBA")
    d = ImageDraw.Draw(img)
    d.rounded_rectangle((5, 5, W - 6, H - 6), 26, outline=(236, 200, 122, 255), width=5)
    d.rounded_rectangle((13, 13, W - 14, H - 14), 20, outline=(84, 58, 24, 255), width=6)
    for x in (42, W - 42):
        for y in (42, H - 42):
            d.ellipse((x - 13, y - 13, x + 13, y + 13), fill=(120, 86, 38, 255), outline=(66, 44, 18, 255), width=3)
            d.line((x - 8, y - 6, x + 8, y + 6), fill=(48, 32, 14, 255), width=4)
    m = Image.new("L", (W, H), 0)
    ImageDraw.Draw(m).rounded_rectangle((3, 3, W - 4, H - 4), 28, fill=255)
    img.putalpha(m)
    img.resize((w, h), Image.LANCZOS).save(f"{OUT}/plate.png")


def timber():
    """A varnished tray with a brass edge, cut as a nine-patch."""
    n = 256
    r = np.random.default_rng(9)
    g = np.asarray(Image.fromarray((r.random((64, 5)) * 255).astype(np.uint8)).resize((n * 2, n * 2), Image.BICUBIC)) / 255
    f = np.asarray(Image.fromarray((r.random((n, 9)) * 255).astype(np.uint8)).resize((n * 2, n * 2), Image.BICUBIC)) / 255
    c = np.array([74, 40, 22])[None, None] * (.72 + .3 * g + .16 * f)[..., None]
    img = Image.fromarray(c.clip(0, 255).astype(np.uint8)).convert("RGBA")
    d = ImageDraw.Draw(img)
    d.rounded_rectangle((3, 3, 2 * n - 4, 2 * n - 4), 20, outline=(205, 158, 82, 255), width=7)
    d.rounded_rectangle((11, 11, 2 * n - 12, 2 * n - 12), 14, outline=(38, 19, 9, 255), width=4)
    m = Image.new("L", (2 * n, 2 * n), 0)
    ImageDraw.Draw(m).rounded_rectangle((1, 1, 2 * n - 2, 2 * n - 2), 21, fill=255)
    img.putalpha(m)
    img.resize((n, n), Image.LANCZOS).save(f"{OUT}/timber.png")


if __name__ == "__main__":
    os.makedirs(OUT, exist_ok=True)
    dial("dial_steam", 250, 50, 10, "BOILER", "LBS PER SQ IN", red=200)
    dial("dial_speed", 100, 20, 5, "SPEED", "KM PER HOUR")
    dial("dial_vacuum", 30, 5, 1, "VACUUM", "INCHES", band=(19, 23))
    plate()
    timber()
