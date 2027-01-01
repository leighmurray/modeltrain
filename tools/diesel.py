"""The sounds of the diesels, made from nothing. An engine is a row of cylinders firing in turn, no two quite alike: each gives a
thump in the exhaust, a knock in the iron and a click from its valves, and those ring in the pipe and the casing. The shunter's
horn is a reed blown by air, rich in overtones. The railcar's is a recording of a real one. Needs numpy, and ffmpeg to read that.

    python tools/diesel.py        writes gardner_*, aec_* and horn_* in assets/audio; all but horn_tail loop
"""
import os
import subprocess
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


def two_tone():
    """The railcar's: both notes as they were recorded, the low one then held for as long as it is wanted, and the echo of it
    afterwards by itself. The game has to know where the held part begins: HOLD in sounds.gd."""
    take = os.path.join(os.path.dirname(os.path.abspath(__file__)), "recordings", "class_142_horn_ambiosis.flac")
    raw = subprocess.run(["ffmpeg", "-v", "error", "-i", take, "-ac", "1", "-ar", str(SR), "-f", "f32le", "-"], capture_output=True, check=True).stdout
    x = np.frombuffer(raw, np.float32).astype(float)
    whole = int(1.05 * SR)
    low = x[int(.80 * SR):int(1.10 * SR)]
    size, lap, held = int(.16 * SR), int(.06 * SR), int(3.0 * SR)
    rng = np.random.default_rng(3)
    fade = .5 - .5 * np.cos(np.pi * np.arange(lap) / lap)

    def follow(end, goes):                    # the piece of the low note that best carries on from this end
        fits = [np.dot(end, low[k:k + lap]) / np.linalg.norm(low[k:k + lap]) for k in goes]
        return goes[int(np.argmax(fits))]

    out = x[:whole].copy()
    level = low.std()
    while len(out) < whole + held + size:
        k = follow(out[-lap:], rng.integers(0, len(low) - size - 1, 400))
        bit = low[k:k + size] * level / low[k:k + size].std()
        out = np.concatenate([out[:-lap], out[-lap:] * (1 - fade) + bit[:lap] * fade, bit[lap:]])
    # the end of the held part runs into its beginning
    begin = out[whole - lap:whole]
    ends = range(whole + held, whole + held + size - 1)
    end = max(ends, key=lambda k: np.dot(out[k - lap:k], begin) / np.linalg.norm(out[k - lap:k]))
    out[end - lap:end] = out[end - lap:end] * (1 - fade) + begin * fade
    loud = 10 ** (-15.5 / 20) / level
    save("horn_two", out[:end], 20 * np.log10(out[:end].std() * loud))
    tail = x[int(1.12 * SR):int(3.7 * SR)].copy()
    n = int(.05 * SR)
    tail[:n] *= np.linspace(0, 1, n)
    tail[-n * 6:] *= np.linspace(1, 0, n * 6)
    save("horn_tail", tail, 20 * np.log10(tail.std() * loud))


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
    two_tone()
