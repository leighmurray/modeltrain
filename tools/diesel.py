"""The sounds of the diesels, made from nothing. An engine is a row of cylinders firing in turn, no two quite alike: each gives a
thump in the exhaust, a knock in the iron and a click from its valves, and those ring in the pipe and the casing. The horns are
reeds blown by air, rich in overtones. Needs only numpy.

    python tools/diesel.py        writes gardner_*, aec_* and horn_* in assets/audio, which all loop
"""
import os
import wave

import numpy as np

SR = 44100
OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "assets", "audio")


def save(name, x, rms):
    """At an even loudness; the peaks are rounded off rather than cut."""
    x = x / x.std() * 10 ** (rms / 20)
    x = np.where(np.abs(x) > .55, np.sign(x) * (.55 + .4 * np.tanh((np.abs(x) - .55) / .4)), x)
    with wave.open(os.path.join(OUT, name + ".wav"), "wb") as w:
        w.setnchannels(1), w.setsampwidth(2), w.setframerate(SR)
        w.writeframes((x * 32767).astype("<i2").tobytes())
    print(name, round(len(x) / SR, 2), "s")


def ring(n, modes, hiss=(), rng=None):
    """What one blow sounds like: [pitch, how long it rings in seconds, how loud], and bands of noise that die away."""
    t = np.arange(n) / SR
    out = sum(a * np.exp(-t / d) * np.sin(2 * np.pi * f * t) for f, d, a in modes)
    for lo, hi, d, a in hiss:
        f = np.fft.rfftfreq(n, 1 / SR)
        x = np.fft.irfft(np.fft.rfft(rng.standard_normal(n)) * (1 / (1 + (lo / np.maximum(f, 1)) ** 4)) / (1 + (f / hi) ** 4), n)
        out = out + a * x / x.std() * np.exp(-t / d)
    return out


def engine(name, cylinders, rpm, turns, load, exhaust, iron, seed, pair=0.0, rms=-17.0):
    """`turns` is how many times the crank goes round before it repeats; `pair` puts a second engine beside it, that much faster."""
    n = round(turns * 60 / rpm * SR)
    out = np.zeros(n)
    for k in range(2 if pair else 1):
        rng = np.random.default_rng(seed + k)
        fires = round(turns * cylinders / 2 * (1 + pair * k))
        own = 1 + rng.uniform(-.22, .22, cylinders)                     # every cylinder has its way
        thump, knock, click = np.zeros(n), np.zeros(n), np.zeros(n)
        for i in range(fires):
            at = (i + rng.normal(0, .012)) / fires * n
            hit = own[i % cylinders] * rng.uniform(.88, 1.12)
            thump[int(at) % n] += hit * (.55 + .8 * load)
            knock[int(at + .0012 * SR) % n] += own[-1 - i % cylinders] * rng.uniform(.6, 1.3) * (.5 + .7 * load)
            for j in (.37, .71):
                click[int(at + j * n / fires) % n] += rng.uniform(.5, 1.2)
        m = min(n, SR // 2)
        puffs = ring(m, exhaust, [(60, 420, .035, .22 + .3 * load)], rng)
        tap = ring(m, iron, [(700, 3200, .006, .5)], rng)
        tick = ring(m, [(2300, .003, .4), (3900, .002, .3)], [(2500, 7000, .0025, .4)], rng)
        for hits, sound, much in ((thump, puffs, 1.0), (knock, tap, .30), (click, tick, .07)):
            out += much * np.fft.irfft(np.fft.rfft(hits) * np.fft.rfft(np.pad(sound, (0, n - m))), n)
    # air drawn in, and the whir of gears and fan: quiet, and steady
    rng = np.random.default_rng(seed + 9)
    f = np.fft.rfftfreq(n, 1 / SR)
    air = np.fft.irfft(np.fft.rfft(rng.standard_normal(n)) * (f / 300) / (1 + (f / 900) ** 3), n)
    out += air / air.std() * out.std() * .10
    t = np.arange(n) / n
    for ratio, much in ((17, .03), (34, .015), (23, .02)):
        out += much * out.std() * np.sin(2 * np.pi * round(ratio * turns) * t)
    out -= out.mean()
    out = np.tanh(out / out.std() * (.35 + .35 * load))                   # an open pipe is never clean
    save(name, out, rms)


def horn(name, pitch, seed, secs=4):
    n = SR * secs
    t = np.arange(n) / SR
    rng = np.random.default_rng(seed)
    out = np.zeros(n)
    sway = .0009 * np.sin(2 * np.pi * 5 * t) / 5 * pitch * 2 * np.pi      # it never holds quite still
    for k in range(1, 26):
        f = pitch * k
        much = k ** -.75 * (1 + 1.6 * np.exp(-((f - 1150) / 420) ** 2) + .8 * np.exp(-((f - 2600) / 600) ** 2)) / (1 + (f / 4200) ** 4)
        out += much * np.sin(2 * np.pi * round(f * secs) / secs * t + k * sway + rng.uniform(0, 6.28) * .15)
    f = np.fft.rfftfreq(n, 1 / SR)
    breath = np.fft.irfft(np.fft.rfft(rng.standard_normal(n)) * np.exp(-((f - 1800) / 1400) ** 2), n)
    out = np.tanh(.5 * out / out.std()) + .05 * breath / breath.std()
    save(name, out, -15.5)


if __name__ == "__main__":
    # the shunter's: eight in line, slow and deep, up a tall pipe
    pipe = [(58, .060, 1.0), (117, .040, .7), (205, .022, .45), (330, .012, .2)]
    casing = [(620, .007, .6), (1080, .005, .5), (1750, .004, .3)]
    for tag, rpm, turns, load, rms in (("idle", 350, 24, .12, -17), ("run", 775, 52, .25, -17), ("pull", 775, 52, 1.0, -16)):
        engine("gardner_" + tag, 8, rpm, turns, load, pipe, casing, 5, 0.0, rms)
    # the railcar's: two sixes as in a London bus, lighter and quicker, not quite in step
    pipe = [(82, .040, 1.0), (164, .028, .7), (290, .016, .45), (470, .010, .25)]
    casing = [(820, .006, .6), (1420, .004, .5), (2300, .003, .3)]
    for tag, rpm, turns, load, rms in (("idle", 450, 32, .12, -17), ("run", 1125, 76, .25, -17), ("pull", 1125, 76, 1.0, -16)):
        engine("aec_" + tag, 6, rpm, turns, load, pipe, casing, 31, .0132, rms)
    horn("horn_low", 311.0, 1)
    horn("horn_high", 370.0, 2)
