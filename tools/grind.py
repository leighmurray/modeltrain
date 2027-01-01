"""The sound of grindstones on a rail, made from nothing: a harsh hiss of grit, the rail ringing at pitches that wander a little,
and the flutter of stones that are never quite round. Needs only numpy.

    python tools/grind.py        writes assets/audio/grind.wav, which loops
"""
import os
import wave

import numpy as np

SR, SECS = 44100, 5
OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "assets", "audio", "grind.wav")
rng = np.random.default_rng(12)
n = SR * SECS
t = np.arange(n) / SR
hz = np.fft.rfftfreq(n, 1 / SR)


def hiss(shape):
    """Noise of a given colour. Made from its spectrum, so that the end runs into the beginning."""
    x = np.fft.irfft(np.fft.rfft(rng.standard_normal(n)) * shape, n)
    return x / x.std()


def slow(f, much):
    return 1 + much * hiss(hz < f)


band = lambda f, w: np.exp(-((hz - f) / w) ** 2)
grit = hiss((hz > 700) * (hz / 2500) ** .5 / (1 + (hz / 6500) ** 4))
x = .8 * grit * np.clip(slow(9, .22), .2, 2)
for f, w, much in ((640, 22, .35), (1180, 26, .62), (1910, 30, .55), (2870, 42, .5), (4120, 60, .38), (5900, 90, .2)):
    x += much * hiss(band(f, w)) * np.clip(slow(5, .4), 0, 2.5)          # the rail sings
for turns, much in ((47, .20), (53, .16)):                               # two sets of stones, a little out of step
    x *= 1 + much * np.sin(2 * np.pi * turns * t + .6 * np.sin(2 * np.pi * t / SECS))
x += .55 * hiss(band(95, 30)) + .3 * np.sin(2 * np.pi * 94 * t)            # the motors that drive them
x = np.tanh(.42 * x)
with wave.open(OUT, "wb") as w:
    w.setnchannels(1), w.setsampwidth(2), w.setframerate(SR)
    w.writeframes((x / np.abs(x).max() * .6 * 32767).astype("<i2").tobytes())
print("grind.wav", SECS, "s")
