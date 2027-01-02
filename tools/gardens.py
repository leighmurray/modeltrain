"""The gardens' sounds, cut from recordings (see tools/recordings/CREDITS.md): the switchback, the fountain, the gong, the rowing, the trumpet and the applause.

    python tools/gardens.py
"""
import os
import subprocess

import numpy as np

from diesel import SR, save

REC = os.path.join(os.path.dirname(os.path.abspath(__file__)), "recordings")


def load(name, a=0.0, b=None, low=0, high=20000):
    """Seconds a to b of a recording, with what lies outside low to high Hz taken away, at an even loudness."""
    raw = subprocess.run(["ffmpeg", "-v", "error", "-i", os.path.join(REC, name + ".mp3"), "-ac", "1", "-ar", str(SR), "-f", "f32le", "-"], capture_output=True, check=True).stdout
    x = np.frombuffer(raw, np.float32).astype(float)[int(a * SR):None if b is None else int(b * SR)]
    f = np.fft.rfftfreq(len(x), 1 / SR)
    gain = 1 / (1 + (low / np.maximum(f, .1)) ** 6) / (1 + (f / high) ** 6)
    x = np.fft.irfft(np.fft.rfft(x) * np.sqrt(gain), len(x))
    return x / x.std()


def fade(x, a, b):
    t = np.arange(len(x)) / SR
    return x * np.clip(t / a, 0, 1) * np.clip((len(x) / SR - t) / b, 0, 1)


def longer(x, secs, over=.5):
    """The same again and again, one end melting into the other, until it lasts."""
    k = int(over * SR)
    up = np.sqrt(np.linspace(0, 1, k))
    out = x.copy()
    while len(out) < secs * SR:
        out = np.concatenate([out[:-k], out[-k:] * up[::-1] + x[:k] * up, x[k:]])
    return out[:int(secs * SR)]


def put(out, x, at):
    i = int(at * SR)
    x = x[:len(out) - i]
    out[i:i + len(x)] += x


def shout(a, b):
    return fade(load("coaster_screams_marcy13", a, b, 300, 9000), .12, .5)


def main():
    # The switchback. Its train is over the top 13.5 s after the click, at the bottom of its drops at 17, 20, 23, 26 and 28, and home at 32.
    wood = "wooden_coaster_burbank"
    out = np.zeros(int(32.6 * SR))
    put(out, fade(longer(load(wood, 48.3, 59.3, 250), 13.2), .5, .6) * .5, .3)
    t = np.arange(int(19 * SR)) / SR + 13.3
    fast = np.interp(t, [13.3, 14.6, 16.8, 18, 19.7, 21, 23, 24.3, 26, 26.9, 28.5, 29.4, 31, 32.2], [.1, .25, 1, .6, .9, .65, 1, .7, 1, .75, 1, .5, .15, 0])
    put(out, longer(load("coaster_ride_robo9418", 1.2, 5.8, 50), 19) * fast * .55, 13.3)
    for peak, at in ((96, 16.8), (108, 19.8), (126, 23), (96.5, 26), (109, 28.3)):      # trains going by, on the same old wooden line
        x = load(wood, peak - 2, peak + 3, 60)
        loud = np.sqrt(np.convolve(x[::100] ** 2, np.ones(132) / 132, "same")).argmax() * 100 / SR
        put(out, fade(x, .8, 1.5) * .8, at - loud)
    for a, b, at, much in ((.3, 2.6, 15.0, .5), (3.1, 4.7, 19.0, .35), (5.1, 7.0, 22.1, .45), (.3, 1.9, 25.3, .35), (3.1, 4.7, 27.5, .4)):
        put(out, shout(a, b) * much, at)
    save("coaster", out, -23)
    save("shrieks", shout(.3, 4.7), -24)                         # for when it is clicked on its way round

    save("applause", fade(load("applause_nervousneal", 3.0, 7.9, 150), .25, .5), -25)
    save("fanfare", fade(load("trumpet_fanfare_joepayne", .55, 4.3, 150), .02, .6), -20)

    # The jets: it is the same swell as in _run_garden_fountain.
    t = np.arange(int(10.6 * SR)) / SR
    swell = .5 + .5 * np.sin(2.6 * t)
    bright, soft = load("fountain_laspaziale", 1, 11.6, 1400), load("fountain_laspaziale", 9, 19.6, 120, 1400)
    save("fountain", fade(bright * (.35 + .65 * swell) + soft * (.75 - .25 * swell), .5, 1.5), -27)

    # A great tam-tam, half as high again, for a smaller gong.
    x = load("tam_tam_laopengyou", 0, 15, 45)
    x = np.interp(np.arange(0, len(x) - 1, 1.5), np.arange(len(x)), x)
    save("gong", fade(x[:int(9 * SR)], .002, 5), -22)

    save("oars", fade(load("rowing_fenodyrie", 21.3, 29.9, 70), .3, .8), -27)


if __name__ == "__main__":
    main()
