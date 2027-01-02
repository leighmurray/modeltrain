"""The sounds of the forest, made from nothing: a circular saw going through a log, and a tall tree coming down. Needs only numpy.

    python tools/timber.py        writes saw_cut and tree_fall in assets/audio
"""
import numpy as np

from diesel import SR, save


def noise(n, lo, hi, rng):
    f = np.fft.rfftfreq(n, 1 / SR)
    return np.fft.irfft(np.fft.rfft(rng.standard_normal(n)) / (1 + (lo / np.maximum(f, 1)) ** 4) / (1 + (f / hi) ** 4), n)


def saw_cut(rng):
    """It sings by itself, drops in pitch as it meets the wood, labours through, and rings on afterwards."""
    n = int(4.0 * SR)
    t = np.arange(n) / SR
    bite = np.clip((t - .25) / .35, 0, 1) * np.clip((3.3 - t) / .15, 0, 1)
    wander = np.interp(t, np.linspace(0, 4, 60), rng.normal(0, .004, 60))
    pitch = 940 * (1 - .17 * bite + wander)                                  # teeth going by in a second
    phase = 2 * np.pi * np.cumsum(pitch) / SR
    ring = sum(a * np.sin(phase * k + k) for k, a in ((1, 1), (2, .55), (3, .4), (4, .2), (5.4, .16), (7.1, .1)))
    tear = noise(n, 900, 5200, rng)
    tear = tear / tear.std() * (.55 + .45 * np.sin(phase)) * np.interp(t, np.linspace(0, 4, 90), rng.uniform(.6, 1.2, 90))
    out = ring * (.22 + .25 * bite) + tear * .8 * bite
    save("saw_cut", out * np.clip(t / .2, 0, 1) * np.clip((4 - t) / .7, 0, 1) ** 2, -20)


def tree_fall(rng):
    """Fibres giving way one by one, then all together, and a rush of branches through the air."""
    n = int(4.1 * SR)
    t = np.arange(n) / SR
    out = np.zeros(n)
    at = .05
    while at < 2.6:
        m = int(SR * rng.uniform(.02, .07))
        i = int(at * SR)
        u = np.arange(m) / SR
        crack = rng.standard_normal(m) * np.exp(-u / .006) + np.sin(2 * np.pi * rng.uniform(260, 900) * u) * np.exp(-u / .014)
        out[i:i + m] += crack * rng.uniform(.3, 1.0) * (.5 + at * .5)
        at += rng.exponential(.16 / (.35 + at))
    groan = np.sin(2 * np.pi * np.cumsum(95 + 45 * np.clip(t / 2, 0, 1) + 9 * np.sin(t * 21)) / SR)
    out += .35 * np.sign(groan) * np.abs(groan) ** .4 * np.clip(t / .5, 0, 1) * np.clip((2.4 - t) / .6, 0, 1) * noise(n, 2, 30, rng) * 14
    rush = noise(n, 500, 4200, rng)
    out += rush / rush.std() * .5 * np.clip((t - .9) / 2.6, 0, 1) ** 2
    save("tree_fall", out * np.clip((4.1 - t) / .25, 0, 1), -19)


if __name__ == "__main__":
    saw_cut(np.random.default_rng(12))
    tree_fall(np.random.default_rng(13))
