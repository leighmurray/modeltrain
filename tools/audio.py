"""Builds the railway's sounds from recordings of real engines (see tools/recordings/CREDITS.md).

Exhaust steam is noise, so a beat is fully described by how its spectrum moves. Each beat is cut
from the recording, the steady background taken away, and the result laid back down at the length
the game needs: long and sighing at a crawl, short and crisp at speed.
"""
import os
import subprocess
import wave

import numpy as np
from scipy.signal import butter, fftconvolve, find_peaks, istft, sosfiltfilt, stft

HERE = os.path.dirname(os.path.abspath(__file__))
REC = os.path.join(HERE, "recordings")
OUT = os.path.join(HERE, "..", "assets", "audio")
SR = 44100
WIN, HOP = 1024, 256
rng = np.random.default_rng(41)


def load(name, a=0.0, b=None):
    raw = subprocess.run(["ffmpeg", "-v", "error", "-i", os.path.join(REC, name), "-ac", "1", "-ar", str(SR), "-f", "f32le", "-"], capture_output=True, check=True).stdout
    x = np.frombuffer(raw, np.float32).astype(float)
    return x[int(a * SR):None if b is None else int(b * SR)]


def band(x, lo=None, hi=None, order=2):
    if lo and hi:
        return sosfiltfilt(butter(order, (lo, hi), "bandpass", fs=SR, output="sos"), x)
    return sosfiltfilt(butter(order, lo or hi, "highpass" if lo else "lowpass", fs=SR, output="sos"), x)


def spec(x):
    return stft(x, SR, nperseg=WIN, noverlap=WIN - HOP)[2]


def from_shape(mag, n):
    """Noise whose spectrum follows `mag` (frequency x time) stretched to n samples."""
    k = spec(rng.standard_normal(n + WIN))
    t = np.linspace(0, mag.shape[1] - 1, k.shape[1])
    i = np.minimum(t.astype(int), mag.shape[1] - 2)
    f = t - i
    m = mag[:, i] * (1 - f) + mag[:, i + 1] * f
    y = istft(m * k / np.sqrt((np.abs(k) ** 2).mean()), SR, nperseg=WIN, noverlap=WIN - HOP)[1]
    return y[:n]


def smooth_freq(m, w=3):
    k = np.hanning(w * 2 + 3)[1:-1]
    return np.apply_along_axis(lambda c: np.convolve(c, k / k.sum(), "same"), 0, m)


def valley(x, tail=.5, wet=.16):
    """A little open-air reflection from cuttings and trees, fixed into the sample."""
    n = int(tail * SR)
    ir = rng.standard_normal(n) * np.exp(-np.linspace(0, 7, n))
    ir = band(ir, 180, 2600)
    ir[: int(.018 * SR)] = 0
    ir /= np.sqrt((ir ** 2).sum())
    y = np.concatenate([x, np.zeros(n)])
    return y + wet * fftconvolve(y, ir)[: len(y)]


def bore(x, tail=1.7):
    """Only the echo from inside a brick tunnel: dense, low, with flutter between the walls."""
    n = int(tail * SR)
    t = np.arange(n) / SR
    ir = band(rng.standard_normal(n), 110, 1500) * np.exp(-t * 3.6)
    ir += .5 * band(rng.standard_normal(n), 1500, 4200) * np.exp(-t * 9)
    for k in range(1, 9):
        i = int(.031 * k * SR * rng.uniform(.97, 1.03))
        ir[i:i + 60] += 5 * ir.std() * .72 ** k * np.hanning(60)
    ir[: int(.012 * SR)] = 0
    y = fftconvolve(x, ir)[: n + len(x) // 2]
    return y * np.clip(np.linspace(1, 0, len(y)) * 5, 0, 1)


def loop(x, fade=.6):
    n = int(fade * SR)
    k = np.sqrt(np.linspace(0, 1, n))
    y = x[n:].copy()
    y[-n:] = y[-n:] * k[::-1] + x[:n] * k
    return y


def save(name, x, peak):
    x = x / np.abs(x).max() * peak
    os.makedirs(OUT, exist_ok=True)
    with wave.open(os.path.join(OUT, name + ".wav"), "wb") as w:
        w.setnchannels(1), w.setsampwidth(2), w.setframerate(SR)
        w.writeframes((x * 32767).astype("<i2").tobytes())


# --- exhaust ---------------------------------------------------------------

def beats():
    x = load("steam_engine_huntsville.ogg", 12, 41)
    env = np.abs(band(x, 350, 2500))
    env = band(env, None, 14)
    peaks, _ = find_peaks(env, distance=int(.2 * SR), prominence=np.percentile(env, 70) * .35)
    gap = int(np.median(np.diff(peaks)))
    pre, post = int(gap * .34), int(gap * .66)
    cuts = [np.abs(spec(x[p - pre:p + post])) for p in peaks if p - pre > 0 and p + post < len(x)]
    n = min(c.shape[1] for c in cuts)
    cuts = np.stack([c[:, :n] for c in cuts])
    print(f"{len(cuts)} beats, {SR / gap:.2f} a second")
    floor = np.percentile(cuts, 22, axis=(0, 2))[:, None]
    out = []
    for q in range(4):  # the four strokes of a turn differ slightly; average each over the run
        m = np.sqrt((cuts[q::4] ** 2).mean(0))
        m = np.sqrt(np.maximum(m ** 2 - (1.25 * floor) ** 2, 0))
        out.append(smooth_freq(m))
    return out, floor


def exhaust():
    shapes, floor = beats()
    f = np.fft.rfftfreq(WIN, 1 / SR)[:, None]
    body = 1 + 2.1 * np.exp(-((np.log2(np.maximum(f, 1) / 175)) / .62) ** 2)  # a bigger engine than the one recorded
    air = 1 / (1 + (f / 5200) ** 2)
    keep = 1 / (1 + (62 / np.maximum(f, 1)) ** 6)
    for q, m in enumerate(shapes):
        m = m * body * keep * air
        e = np.sqrt((m ** 2).sum(0))
        a, b = 0, int(e.argmax())
        a = max(0, b - 7)
        m = m[:, a:]
        for name, length, decay, dull in (("slow", .78, 2.4, 1.0), ("mid", .42, 2.0, .95), ("fast", .22, 1.4, .8)):
            n = int(length * SR)
            y = from_shape(m * (1 / (1 + (f / (6500 * dull)) ** 2)), n)
            t = np.linspace(0, 1, n)
            rise = {"slow": .050, "mid": .028, "fast": .016}[name]
            y *= np.clip(t * length / rise, 0, 1) ** 1.3 * np.exp(-decay * t) * np.clip((1 - t) / .3, 0, 1) ** 1.2
            # the thump of the blast in the chimney
            th = np.arange(n) / SR
            thump = np.sin(2 * np.pi * (92 * th - 60 * th ** 2) + q) * np.exp(-th * (9 if name == "slow" else 16)) * np.clip(th / .02, 0, 1)
            y = y / np.abs(y).max() + .30 * thump
            if name == "mid":
                save(f"echo_{q}", bore(y), .8)
            save(f"chuff_{name}_{q}", valley(y, .45 if name != "fast" else .22, .20), (.86, .74, .80, .72)[q])
    return floor


# --- everything else -------------------------------------------------------

def steam_loops(floor):
    n = int(6.6 * SR)
    f = np.fft.rfftfreq(WIN, 1 / SR)[:, None]
    # simmer: what the recording holds between the beats, without its microphone rumble
    simmer = from_shape(np.repeat(floor * (1 / (1 + (260 / np.maximum(f, 1)) ** 4)), 2, 1), n)
    slow = band(rng.standard_normal(n), None, 2.5)
    save("simmer", loop(simmer * (1 + .25 * slow / np.abs(slow).max())), .5)
    # the open drain cocks of the P-8 as it passes the microphone
    p8 = load("p8_locomotive_wws.ogg", 15.8, 17.6)
    m = np.sqrt((np.abs(spec(p8)) ** 2).mean(1))[:, None] * (1 / (1 + (330 / np.maximum(f, 1)) ** 4))
    jet = from_shape(np.repeat(smooth_freq(m, 6), 2, 1), n)
    puls = band(rng.standard_normal(n), None, 9)
    save("jet", loop(jet * (1 + .35 * puls / np.abs(puls).max())), .6)
    roar = from_shape(np.repeat(floor * np.exp(-((np.log2(np.maximum(f, 1) / 330)) / 1.5) ** 2), 2, 1), n)
    save("roar", loop(roar), .6)


def wheels():
    n = int(8.6 * SR)
    x = np.cumsum(rng.standard_normal(n)) * .02
    low = band(x, 38, 210)
    ring = band(rng.standard_normal(n), 420, 1500)
    sway = band(rng.standard_normal(n), None, 3.0)
    sway = 1 + .4 * sway / np.abs(sway).max()
    y = low / low.std() + .13 * ring / ring.std()
    save("rolling", loop(y * sway), .6)
    for k in range(3):  # one axle over a rail joint: a dull double knock through wood and stone
        m = int(.26 * SR)
        t = np.arange(m) / SR
        y = np.zeros(m)
        for at, amp in ((0, 1), (.021, .55)):
            s = np.maximum(t - at, 0)
            on = t >= at
            for fr, d, a in ((74 + 5 * k, 26, 1), (148 + 9 * k, 34, .6), (410 + 31 * k, 60, .22), (1130 + 70 * k, 95, .07)):
                y += on * amp * a * np.sin(2 * np.pi * fr * s) * np.exp(-s * d)
            y += on * amp * .22 * band(rng.standard_normal(m), 150, 1100) * np.exp(-s * 70)
        save(f"joint_{k}", valley(y, .2, .12), .7)


def ironwork():
    def struck(modes, secs, noise, lo, hi):
        m = int(secs * SR)
        t = np.arange(m) / SR
        y = sum(a * np.sin(2 * np.pi * fr * t + i) * np.exp(-t * d) for i, (fr, d, a) in enumerate(modes))
        return (y + noise * band(rng.standard_normal(m), lo, hi) * np.exp(-t * 60)) * np.clip(t / .0015, 0, 1)
    save("notch", struck([(620, 46, .7), (1480, 60, .45), (2710, 85, .25), (230, 40, .8)], .22, 1.0, 500, 4000), .5)
    a = struck([(96, 17, 1), (215, 24, .8), (530, 30, .45), (1240, 42, .25)], .5, 1.2, 120, 2200)
    b = struck([(120, 20, .8), (330, 28, .6), (905, 35, .3)], .5, .9, 160, 2600)
    y = np.zeros(int(.8 * SR))
    y[: len(a)] += a
    y[int(.16 * SR): int(.16 * SR) + len(b)] += .8 * b
    save("clunk", valley(y, .3, .15), .75)
    # the station bell, for a job done
    t = np.arange(int(1.6 * SR)) / SR
    y = sum(a * np.sin(2 * np.pi * f * t) * np.exp(-t * d) for f, d, a in ((1046, 3.2, 1), (1052, 3.4, .5), (2093, 5, .45), (2810, 7, .3), (4180, 11, .15)))
    save("chime", valley(y * np.clip(t / .002, 0, 1), .4, .1), .6)
    # sprung buffers: a heavy knock with a short ring and the shackle dropping after it
    for k in range(2):
        a = struck([(88 + 9 * k, 15, 1), (190 + 21 * k, 20, .8), (437 + 40 * k, 13, .4), (1010 + 90 * k, 16, .22), (2230, 30, .1)], .8, 1.4, 140, 1900)
        b = struck([(760 + 70 * k, 32, .5), (1890, 40, .35), (3150, 55, .2)], .3, .5, 700, 5000)
        i = int((.11 + .03 * k) * SR)
        a[i:i + len(b)] += .28 * b
        save(f"buffers_{k}", valley(a, .4, .2), .85)
    # wreckage: sheet and frame steel, every piece ringing at its own unrelated pitch
    def steel(count, lo, hi, damp):
        return [(fr, damp * (.6 + fr / 1500) * rng.uniform(.6, 1.6), rng.uniform(.2, 1) * (lo / fr) ** .45) for fr in np.exp(rng.uniform(np.log(lo), np.log(hi), count))]
    for k in range(3):
        save(f"impact_{k}", valley(struck(steel(26, 70, 3200, 9 + 3 * k), .8, 2.6, 60, 2400), .5, .22), .85)
    y = np.zeros(int(4.2 * SR))
    for at, amp, lo, n in [(0, 1.0, 42, 60), (.06, .8, 60, 40)] + [(.18 + 2.6 * rng.random() ** 1.6, rng.uniform(.15, .55), rng.uniform(70, 260), 18) for _ in range(20)]:
        s = struck(steel(n, lo, 4200, 6), 1.2, 3.0, 50, 2600) * amp
        i = int(at * SR)
        m = min(len(s), len(y) - i)
        y[i:i + m] += s[:m]
    t = np.arange(len(y)) / SR
    y += 7 * band(rng.standard_normal(len(y)), 34, 150) * np.exp(-t * 3.2) + 1.6 * band(rng.standard_normal(len(y)), 400, 3800) * np.exp(-t * 2.4)
    save("crash", valley(np.tanh(y / np.abs(y).max() * 2.2), 1.2, .3), .93)
    n = int(4.6 * SR)
    j = band(rng.standard_normal(n), None, 24)
    g = np.clip(.35 + .5 * j / j.std(), 0, 2.2)
    y = band(rng.standard_normal(n), 160, 900) + .5 * band(rng.standard_normal(n), 900, 3600)
    for fr in (233, 571, 1290):
        y += 1.2 * band(rng.standard_normal(n), fr * .985, fr * 1.015)
    save("scrape", loop(y * g), .6)
    # iron blocks on steel tyres: a wavering cluster, not one note
    n = int(5.6 * SR)
    t = np.arange(n) / SR
    y = np.zeros(n)
    for fr, a in ((610, .5), (1385, .8), (2140, 1), (2890, .5), (3720, .35)):
        w = band(rng.standard_normal(n), None, 5)
        g = band(rng.standard_normal(n), None, 7)
        y += a * np.sin(2 * np.pi * np.cumsum(fr * (1 + .012 * w / w.std())) / SR) * np.clip(.4 + .5 * g / g.std(), 0, 2)
    grind = band(rng.standard_normal(n), 300, 2400)
    save("brakes", loop(.5 * y / y.std() + grind / grind.std()), .5)


def whistle():
    """Three bells of a chime whistle; steam noise tracks each note."""
    n = int(4.6 * SR)
    t = np.arange(n) / SR
    y = np.zeros(n)
    for fr, a in ((415.3, 1), (523.3, .85), (659.3, .7)):
        w = band(rng.standard_normal(n), None, 6)
        ph = 2 * np.pi * np.cumsum(fr * (1 + .0022 * w / w.std())) / SR
        g = band(rng.standard_normal(n), None, 18)
        g = 1 + .16 * g / g.std()
        for h, b in ((1, 1), (2, .16), (3, .22), (4, .05), (5, .06)):
            y += a * b * g * np.sin(h * ph + h)
        breath = band(rng.standard_normal(n), fr * .9, fr * 1.12)
        y += a * .28 * breath / breath.std()
    air = band(rng.standard_normal(n), 1400, 7000)
    y = y / y.std() + .20 * air / air.std()
    save("whistle_hold", loop(y, .5), .55)


if __name__ == "__main__":
    steam_loops(exhaust())
    wheels()
    ironwork()
    whistle()
