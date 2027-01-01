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
    """Every beat of "Big Steam Engine", cut out whole. It is a loop of 17 beats, so the last runs on
    into the first."""
    x = load("big_steam_engine_steaq.flac")
    n = len(x)
    # rumble too deep for most loudspeakers only uses up the room for the rest
    x = band(np.tile(x, 3), 52, None)[n:2 * n]
    env = band(np.abs(np.tile(band(x, 300, 6000), 3)), None, 11)[n:2 * n]
    gap = n / 17
    # the evenly spaced comb that sits best on the beats, then each beat's own summit near it
    comb = [env[((np.arange(17) + k / 60) * gap).astype(int) % n].sum() for k in range(60)]
    at = []
    for k in range(17):
        c = int((k + int(np.argmax(comb)) / 60) * gap)
        w = np.arange(c - int(.3 * gap), c + int(.3 * gap))
        at.append(int(w[env[w % n].argmax()]))
    loud = [env[a % n] for a in at]
    print(f"17 beats, {SR / gap:.2f} a second, loudest to quietest {max(loud) / min(loud):.2f}")
    return x, at, gap


def cut(x, at, before, after):
    """One beat with soft edges, so that neighbours laid side by side add up to a whole."""
    w = np.arange(at - before, at + after) % len(x)
    y = x[w].copy()
    f = int(.03 * SR)
    y[:f] *= np.sin(np.linspace(0, np.pi / 2, f)) ** 2
    y[-f:] *= np.cos(np.linspace(0, np.pi / 2, f)) ** 2
    return y


def exhaust():
    x, at, gap = beats()
    f = np.fft.rfftfreq(WIN, 1 / SR)[:, None]
    before, after = int(gap * .42), int(gap * .70)
    whole = [cut(x, a, before, after) for a in at]
    floor = np.percentile(np.abs(spec(x)), 12, axis=1)[:, None]

    # running: the recording itself, and the same beats laid twice as close together
    peak = np.abs(x).max()
    save("run_5", x, .85)
    n = len(x)
    tight = np.zeros(n)
    for k in range(34):
        b = whole[(k * 7) % 17] * (1.0 if k % 2 else .88)
        b = b[int(gap * .12):int(gap * .85)] * np.hanning(int(gap * .85) - int(gap * .12)) ** .6
        w = (int(k * n / 34) + np.arange(len(b))) % n
        tight[w] += b
    save("run_10", tight * x.std() / tight.std(), min(.85 * np.abs(tight).max() / tight.std() * x.std() / peak, .97))

    # starting away: single beats, drawn out as the wheels turn slower. The four strokes of a turn differ.
    order = np.argsort([(b ** 2).mean() for b in whole])
    pick = [whole[order[k]] for k in (14, 6, 11, 3)]
    for q, b in enumerate(pick):
        low, high = band(b, None, 190), band(b, 190, None)
        m = np.abs(spec(high))
        m = np.sqrt(np.maximum(m ** 2 - (.8 * floor) ** 2, 0))
        for name, length, decay in (("slow", .80, 2.6), ("mid", .40, 1.6)):
            k = int(length * SR)
            t = np.arange(k) / SR
            y = from_shape(m, k)
            y *= high.std() / y.std()
            # the deep part only half as drawn out, so that it stays a thud and does not sink out of hearing
            slow = min(length / (len(b) / SR), 1.7)
            deep = np.interp(np.arange(k) / slow, np.arange(len(low)), low, right=0)
            y = y * np.exp(-decay * t) * 1.5 + deep
            y *= np.clip(t / .012, 0, 1) * np.clip((length - t) / (.3 * length), 0, 1)
            if name == "mid":
                save(f"echo_{q}", bore(y), .8)
            save(f"chuff_{name}_{q}", valley(y, .4, .16), (.88, .76, .82, .74)[q])
    # the simmer between beats comes from the quieter recording
    y = load("steam_engine_huntsville.ogg", 12, 41)
    return np.percentile(np.abs(spec(y)), 9, axis=1)[:, None]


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


def take(name, a, b, pitch=1.0, lo=70, hi=None, gate=1.6, tail=.05):
    """Cut a moment out of a recording, take the room's hum away, and play it back at `pitch`."""
    whole = load(name + ".ogg")
    k = np.abs(spec(whole))
    hum = np.percentile(k, 12, axis=1)[:, None]
    x = whole[int(a * SR):int(b * SR)]
    q = spec(np.concatenate([np.zeros(WIN), x, np.zeros(WIN)]))
    m = np.abs(q)
    q = q * np.sqrt(np.maximum(1 - (gate * hum / np.maximum(m, 1e-9)) ** 2, .0004))
    x = istft(q, SR, nperseg=WIN, noverlap=WIN - HOP)[1][WIN:WIN + len(x)]
    x = band(x, lo, hi) if hi else band(x, lo)
    if pitch != 1.0:
        n = int(len(x) / pitch)
        x = np.interp(np.linspace(0, len(x) - 1, n), np.arange(len(x)), band(x, None, min(20000, 21000 / pitch)) if pitch > 1 else x)
    n = min(int(tail * SR), len(x) // 2)
    x[:40] *= np.linspace(0, 1, 40)
    x[-n:] *= np.linspace(1, 0, n) ** 1.5
    return x


def lay(parts, secs):
    """Place cuts along a line: [(seconds, cut, level)]."""
    y = np.zeros(int(secs * SR))
    for at, x, g in parts:
        i = int(at * SR)
        n = min(len(x), len(y) - i)
        y[i:i + n] += g * x[:n] / np.abs(x).max()
    return y


def controls():
    """What the hands touch. All of it is recorded: see tools/recordings/CREDITS.md."""
    clock, card, bell, wire, anvil, shovel = "time_clock_wws", "card_catalogue_wws", "signal_bell_wws", "engine_telegraph_wws", "anvil_wws", "shovel_wws"
    # brass plates: the small release catch of a time clock
    for i, t in enumerate((2.02, 4.77, 7.75)):
        save(f"press_{i}", take(clock, t, t + .16, 1.0, 260, 9000, 2.2, .09), .55)
    # catalogue cards, thumbed over
    for i, t in enumerate((6.13, 11.13, 30.38, 33.67)):
        save(f"card_{i}", take(card, t, t + .20, .95, 180, None, 1.8, .10), .55)
    save("drawer_open", take(card, .92, 2.95, 1.0, 110, None, 1.7, .35), .5)
    save("drawer_shut", take(card, 19.38, 20.1, 1.0, 80, None, 1.7, .25), .65)
    # a point lever: the clock's main stroke slowed to the weight of a signal-box frame
    save("clunk", valley(lay([(0, take(clock, 9.50, 10.15, .62, 60, 3600, 1.6, .3), 1), (.16, take(clock, 7.75, 7.95, .55, 60, 2600, 1.8, .15), .7)], 1.15), .25, .1), .8)
    # the reverser's latch dropping into its notch, and a hand closing on a lever
    save("notch", take(clock, 10.90, 11.08, 1.22, 220, 8000, 2.0, .1), .55)
    save("grip", take(card, 15.95, 16.13, .8, 90, 3200, 1.8, .1), .4)
    # building: two taps of a hammer, a spade in the ground, a bar lifting something out
    for i, (a, b) in enumerate(((1.92, 2.53), (5.27, 5.96), (10.72, 11.26))):
        save(f"hammer_{i}", lay([(0, take(anvil, a, a + .35, .92, 120, 9000, 1.5, .25), .75), (.24, take(anvil, b, b + .4, .92, 120, 9000, 1.5, .3), 1)], .75), .55)
    for i, (a, b) in enumerate(((9.95, 10.38), (10.40, 10.85), (2.10, 2.62))):
        save(f"spade_{i}", take(shovel, a, b, .85, 110, None, 1.5, .18), .6)
    save("digging", loop(take(shovel, 9.0, 12.0, .85, 110, None, 1.5, .1), .5), .5)
    # a carriage door: a dull, padded thud of wood meeting its frame, and the latch dropping home
    n = int(.32 * SR)
    t = np.arange(n) / SR
    wood = sum(a * np.sin(2 * np.pi * f * t + k) * np.exp(-t * d) for k, (f, a, d) in enumerate(((118, 1, 26), (187, .6, 34), (296, .35, 46), (430, .18, 60))))
    puff = band(rng.standard_normal(n), 90, 900) * np.exp(-t * 48)
    thud = (wood / np.abs(wood).max() + .8 * puff / np.abs(puff).max()) * np.clip(t / .003, 0, 1) * np.clip((.32 - t) / .08, 0, 1)
    latch = take(clock, 10.90, 11.08, .95, 400, 6000, 2.0, .06)
    save("door", valley(lay([(0, thud, 1), (.035, latch, .22)], .5), .25, .08), .7)
    save("pry", take(shovel, 17.72, 18.3, .8, 100, 7000, 1.6, .3), .55)
    # a turntable: iron wheels grinding round a rail, with the bridge creaking over them
    n = int(5.6 * SR)
    sway = band(rng.standard_normal(n), None, 2.2)
    grit = band(rng.standard_normal(n), 70, 520) + .35 * band(rng.standard_normal(n), 520, 2600)
    y = grit / grit.std() * (1 + .45 * sway / np.abs(sway).max())
    creak = take(card, 17.3, 19.2, .42, 60, 1500, 1.7, .4)
    y[int(.7 * SR):int(.7 * SR) + len(creak)] += 5.5 * creak[: n - int(.7 * SR)] / np.abs(creak).max()
    save("turntable", loop(y, .6), .6)
    # coal going into a wagon, and crates or churns going into the others
    save("coal", take(shovel, 8.95, 12.1, .78, 80, 8000, 1.4, .6), .7)
    save("crate", lay([(0, take(card, 41.15, 41.6, .6, 60, 3000, 1.6, .2), .9), (.55, take(card, 42.6, 42.95, .55, 60, 2600, 1.6, .2), 1)], 1.3), .7)
    # bells: one stroke offers a job, the signal bell's double beat marks one done
    save("offer", take(wire, 14.97, 16.3, .9, 300, None, 1.4, .6), .4)
    save("chime", take(bell, 2.68, 5.05, 1.0, 180, None, 1.3, .7), .6)
    save("refuse", take(wire, 9.40, 9.72, .5, 120, 2600, 1.6, .2), .45)


def weather():
    """Rain, wind and thunder are noise by nature, so they are made from it."""
    n = int(7.3 * SR)
    t = np.arange(n) / SR
    sheet = band(rng.standard_normal(n), 900, 9000)
    drops = np.zeros(n)
    for at in rng.integers(0, n - 2000, 1500):  # single drops on slates and leaves
        k = np.arange(1400) / SR
        drops[at:at + 1400] += rng.uniform(.2, 1) ** 2 * np.sin(2 * np.pi * rng.uniform(900, 3800) * k) * np.exp(-k * rng.uniform(180, 600))
    save("rain", loop(sheet / sheet.std() * .6 + drops / drops.std() * .5, .8), .5)
    n = int(9.1 * SR)
    swell = band(rng.standard_normal(n), None, .5)
    swell = .55 + .45 * swell / np.abs(swell).max()
    low, high = band(rng.standard_normal(n), 120, 420), band(rng.standard_normal(n), 380, 900)
    save("wind", loop(low / low.std() * swell + .5 * high / high.std() * swell ** 3, 1.0), .5)
    n = int(5.2 * SR)
    t = np.arange(n) / SR
    roll = np.zeros(n)
    for at, a in ((0, 1), (.35, .7), (.9, .8), (1.7, .5), (2.5, .35)):
        k = np.clip(t - at, 0, None)
        g = band(rng.standard_normal(n), 28, 170 - 22 * at)
        roll += a * g / g.std() * np.clip(k / .07, 0, 1) * np.exp(-k * 1.25)
    crack = band(rng.standard_normal(n), 200, 1400) * np.exp(-t * 7) * np.clip(t / .02, 0, 1)
    save("thunder", (roll + .5 * crack / crack.std() * .5) * np.clip((5.2 - t) / 1.2, 0, 1), .85)


def guard_whistle():
    """The guard's whistle: one blast on a real one, without the rumble under it, and a little of the
    open air round it."""
    y = band(load("coach_whistle_connersaw8.flac"), 700, None)[int(.06 * SR):]
    n = int(.004 * SR)
    y[:n] *= np.linspace(0, 1, n)
    y[-n * 8:] *= np.linspace(1, 0, n * 8)
    save("guard_whistle", valley(np.concatenate([y, np.zeros(int(.35 * SR))]), .5, .14), .7)


def whistle():
    """A chime whistle made from three notes of a real one, blown on a traction engine."""
    y = np.zeros(int(5.4 * SR))
    for fr, a, at in ((622.3, 1, 7.62), (740.0, .85, 9.95), (932.3, .7, 13.95)):
        x = take("traction_engine_whistle_wws", at, at + 1.22, 1.0, 250, None, 1.2, .005)
        m = np.abs(np.fft.rfft(x))
        note = np.argmax(m) * SR / len(x)
        n = len(x)
        x = loop(x, .3)
        x = np.tile(x, 6)
        t = np.arange(len(y)) * fr / note
        y += a * np.interp(t, np.arange(len(x)), x) / x.std()
        # steam rushing past the lip, which slowing the note down has dulled
        g = band(np.abs(np.interp(t, np.arange(len(x)), x)), None, 20)
        air = band(rng.standard_normal(len(y)), fr * 1.5, 8500)
        y += a * .16 * air / air.std() * (g / g.mean())
    save("whistle_hold", loop(y, .5), .55)


if __name__ == "__main__":
    steam_loops(exhaust())
    wheels()
    ironwork()
    controls()
    guard_whistle()
    whistle()
    weather()
