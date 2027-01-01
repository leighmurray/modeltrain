"""The sound of a small aeroplane engine of the 1930s, made from nothing: six cylinders firing in turn through stub exhausts,
never quite evenly, with the beat of a two-bladed propeller over it. Needs only numpy.

    python tools/aero.py        writes assets/audio/aero.wav, which loops
"""
import os
import wave

import numpy as np

SR = 44100
OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "assets", "audio", "aero.wav")
rng = np.random.default_rng(7)


def ring(f, q, n):
    t = np.arange(n) / SR
    return np.exp(-np.pi * f / q * t) * np.sin(2 * np.pi * f * t)


secs, rpm = 4.0, 1950
turns = round(secs * rpm / 60 / 2) * 2
n = int(SR * turns / (rpm / 60))
x = np.zeros(n)
m = int(.05 * SR)
pipe = ring(112, 3.0, m) + .7 * ring(236, 4, m) + .42 * ring(415, 5, m) + .25 * ring(760, 5, m) + .12 * ring(1500, 5, m)
pipe += .25 * rng.standard_normal(m) * np.exp(-np.arange(m) / SR / .006)
each = rng.uniform(.82, 1.12, 6)               # no two cylinders sound alike
fires = turns * 3
for k in range(fires):
    at = int(n * (k + .012 * rng.standard_normal()) / fires) % n
    idx = (at + np.arange(m)) % n                 # wraps round, so that the end meets the beginning
    x[idx] += pipe * each[k % 6] * rng.uniform(.93, 1.07)
# the propeller: a soft thump twice a turn, and the rush of air that it chops
t = np.arange(n) / n
beat = .5 + .5 * np.cos(2 * np.pi * turns * 2 * t)
f = np.fft.rfft(rng.standard_normal(n))
hz = np.fft.rfftfreq(n, 1 / SR)
air = np.fft.irfft(f * (hz > 180) / (1 + (hz / 900) ** 2), n)
x = x / np.abs(x).max() + .5 * air / np.abs(air).max() * (.35 + .65 * beat ** 2) + .22 * np.sin(2 * np.pi * turns * 2 * t)
f = np.fft.rfft(x)
x = np.fft.irfft(f * (hz > 45) / (1 + (hz / 3800) ** 4), n)
x = np.tanh(1.3 * x / np.abs(x).max())
with wave.open(OUT, "wb") as w:
    w.setnchannels(1), w.setsampwidth(2), w.setframerate(SR)
    w.writeframes((x / np.abs(x).max() * .7 * 32767).astype("<i2").tobytes())
print("aero.wav", round(n / SR, 2), "s")
