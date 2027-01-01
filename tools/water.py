"""Something landing in the water: a slap, then bubbles. Made from nothing but noise and numpy.

    python tools/water.py        writes assets/audio/splash.wav
"""
import os
import wave

import numpy as np

SR = 44100
rng = np.random.default_rng(5)


def noise(n, lo, hi):
    f = np.fft.rfft(rng.standard_normal(n))
    k = np.fft.rfftfreq(n, 1 / SR)
    f *= np.exp(-(np.log(np.maximum(k, 1) / np.sqrt(lo * hi)) / np.log(hi / lo) * 1.6) ** 2)
    y = np.fft.irfft(f, n)
    return y / np.abs(y).max()


n = int(SR * 1.3)
t = np.arange(n) / SR
out = noise(n, 300, 2400) * np.exp(-t * 16) * (1 - np.exp(-t * 900))
out += .5 * noise(n, 1500, 7000) * np.exp(-((t - .11) / .09) ** 2)      # the spray
out += .22 * noise(n, 900, 5000) * np.exp(-t * 4.5) * (.6 + .4 * np.sin(t * 61) * np.sin(t * 23))
for _ in range(26):                                                     # and the bubbles
    at, f, d = rng.uniform(.06, .8), rng.uniform(380, 1500), rng.uniform(.012, .045)
    q = np.maximum(t - at, 0)
    out += (t > at) * .16 * rng.uniform(.3, 1) * np.exp(-at * 2) * np.sin(2 * np.pi * (f * q + f * 5 * q * q)) * np.exp(-q / d)
out *= .7 / np.abs(out).max() * np.minimum(1, (t[-1] - t) / .1)
with wave.open(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "assets", "audio", "splash.wav"), "wb") as w:
    w.setnchannels(1), w.setsampwidth(2), w.setframerate(SR)
    w.writeframes((out * 32767).astype("<i2").tobytes())
