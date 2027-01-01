"""A town brass band playing Beethoven's "Ode to Joy" as a march, and a telephone ringing, both made from nothing with numpy.

    python tools/band.py        writes assets/audio/band.wav and assets/audio/telephone.wav
"""
import os
import wave

import numpy as np

SR = 22050
HERE = os.path.dirname(os.path.abspath(__file__))
rng = np.random.default_rng(3)
BEAT = 60 / 116


def save(name, x):
    with wave.open(os.path.join(HERE, "..", "assets", "audio", name), "wb") as w:
        w.setnchannels(1), w.setsampwidth(2), w.setframerate(SR)
        w.writeframes((x / np.abs(x).max() * .8 * 32767).astype("<i2").tobytes())
    print(name, round(len(x) / SR, 2), "s")


def brass(midi, secs, loud=1.0, bright=1.0):
    """One player: the harder it is blown the brighter it is, so the high partials come after the low ones and go first."""
    n = int(SR * (secs + .12))
    t = np.arange(n) / SR
    f = 440 * 2 ** ((midi - 69 + rng.normal(0, .035)) / 12)
    blow = np.clip(t / rng.uniform(.035, .055), 0, 1) * (.78 + .22 * np.exp(-t * 7)) * np.clip((secs - t) / .07 + 1, 0, 1)
    wob = .0035 * np.sin(2 * np.pi * rng.uniform(4.8, 5.6) * t + rng.uniform(0, 6)) * np.clip((t - .25) / .3, 0, 1)
    ph = 2 * np.pi * np.cumsum(f * (1 + wob - .012 * np.exp(-t * 45))) / SR
    x = np.zeros(n)
    for k in range(1, 22):
        if f * k > SR * .46:
            break
        hz = f * k
        a = np.exp(-((np.log2(hz / 900)) ** 2) / (4.5 if hz < 900 else 2.2)) / k ** .35       # the bell's own resonance
        x += a * blow ** (1 + .38 * k / bright) * np.sin(k * ph + rng.uniform(0, .6))
    return loud * x


def main():
    beats = 64
    total = np.zeros(int(SR * (beats * BEAT + 2.0)))

    def put(x, beat, gain):
        at = max(0, int(SR * (beat * BEAT + rng.normal(0, .007) + .03)))
        m = min(len(x), len(total) - at)
        total[at:at + m] += gain * x[:m]

    C, D, E, F, G, LOW = 72, 74, 76, 77, 79, 67
    a = [(E, 1), (E, 1), (F, 1), (G, 1), (G, 1), (F, 1), (E, 1), (D, 1), (C, 1), (C, 1), (D, 1), (E, 1)]
    one, two = a + [(E, 1.5), (D, .5), (D, 2)], a + [(D, 1.5), (C, .5), (C, 2)]
    mid = [(D, 1), (D, 1), (E, 1), (C, 1), (D, 1), (E, .5), (F, .5), (E, 1), (C, 1), (D, 1), (E, .5), (F, .5), (E, 1), (D, 1), (C, 1), (D, 1), (LOW, 2)]
    at = 0
    for midi, long in one + two + mid + two:
        for k, g in ((0, .42), (0, .38), (0, .3)):
            put(brass(midi - 2, long * BEAT * .9), at, g)
        under = {E: C, F: D, G: E, D: 71, C: 67, LOW: 62}[midi]
        put(brass(under - 2, long * BEAT * .88, bright=.8), at, .36)
        put(brass(under - 14, long * BEAT * .9, bright=1.1), at, .34)             # trombone
        at += long
    home, other = (48, (60, 64, 67)), (43, (59, 62, 67))
    bars = [home, home, home, other] * 2 + [other, other, other, other] + [home, home, other, home]
    for b in range(16):
        root, notes = bars[b]
        if b in (7, 15):
            root, notes = (43, (59, 62, 65))
        for q in range(4):
            last = b in (7, 15) and q >= 2
            low, hi = (48, (60, 64, 67)) if last else (root, notes)
            if q % 2 == 0:
                put(brass(low - 2 - (5 if q == 2 and not last else 0), BEAT * .6, bright=.7), b * 4 + q, .62)
                n = int(SR * .35)
                t = np.arange(n) / SR                                                # the big drum
                put(np.sin(2 * np.pi * (58 * t + 2.2 * (1 - np.exp(-t * 30)))) * np.exp(-t * 11), b * 4 + q, 1.5)
            else:
                for h in hi:
                    put(brass(h - 2, BEAT * .3, bright=.6), b * 4 + q, .17)
                n = int(SR * .5)
                t = np.arange(n) / SR
                put(np.diff(rng.standard_normal(n + 1)) * np.exp(-t * 14) * .5, b * 4 + q, .1)
    # the open air and the roof of the bandstand
    out = total.copy()
    for ms, g in ((11, .3), (17, .24), (29, .17), (43, .12), (71, .08), (113, .05)):
        d = int(SR * ms / 1000)
        out[d:] += g * total[:-d]
    save("band.wav", np.tanh(out / np.abs(out).max() * 1.25))

    n = int(SR * 2.9)                            # two rings of .4 s, and the gongs dying away
    x = np.zeros(n)
    m = int(SR * .5)
    t = np.arange(m) / SR
    gongs = [sum(g * np.exp(-t * d) * np.sin(2 * np.pi * f * k * t) for k, g, d in ((1, 1, 9), (2.71, .5, 14), (5.1, .22, 24))) for f in (1180, 1420)]
    for start in (0, .6):
        for k in range(20):
            i = int(SR * (start + k / 50))
            x[i:i + m] += gongs[k % 2] * rng.uniform(.8, 1)
    save("telephone.wav", x)


main()
