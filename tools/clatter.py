"""Sounds for the little scenes that are clicked on, made from nothing, so that none of them has to borrow a train's whistle: a stone
crusher, stone running down a heap, a plank put down on others, a hand-cranked siren, a long wooden horn, a ship's deep steam whistle
and a fisherman's reed horn; and for the dock, containers, the crane that lifts them and a beeper; and the city's trains. Needs only numpy.

    python tools/clatter.py        writes them in assets/audio
"""
import numpy as np

from diesel import SR, ring, save
from timber import noise


def put(out, x, at):
    i = int(at * SR)
    n = min(len(x), len(out) - i)
    if n > 0:
        out[i:i + n] += x[:n]


def knock(rng, big):
    """One stone against another: small ones click, big ones thud."""
    f = rng.uniform(900, 2600) / big
    return ring(int(.12 * big * SR), [(f, .008 * big, 1), (f * 1.73, .005 * big, .6), (f * 2.9, .003 * big, .35)], [(f * .7, f * 4, .006 * big, .5)], rng)


def crusher(rng):
    """The jaw comes in three times a second, and the stone in it gives way in cracks; lumps knock about before it bites."""
    secs = 7.0
    out = np.zeros(int(secs * SR))
    for k in range(7):
        put(out, knock(rng, rng.uniform(2.2, 3.6)) * 1.6, .05 + k * .1 + rng.uniform(0, .05))
    at = .8
    while at < 6.1:
        put(out, ring(int(.3 * SR), [(54, .09, 2.2), (87, .06, 1.2), (143, .04, .7)], [(90, 700, .05, .8)], rng), at)
        for j in range(rng.integers(4, 11)):
            put(out, knock(rng, rng.uniform(.9, 2.6)) * rng.uniform(.3, 1.2), at + rng.uniform(0, .2))
        at += .32 + rng.normal(0, .008)
    t = np.arange(len(out)) / SR
    grit = noise(len(out), 300, 3200, rng)
    out += grit / grit.std() * .16 * np.clip((t - .8) / .4, 0, 1) * (.6 + .4 * np.sin(2 * np.pi * t / .32))
    save("crusher", out * np.clip((secs - t) / .9, 0, 1), -20)


def stone_pour(rng):
    """Some thousands of stones running down a heap, thinning out to the last few."""
    secs = 8.0
    out = np.zeros(int(secs * SR))
    for k in range(2600):
        at = rng.beta(1.5, 2.1) * 7.3
        put(out, knock(rng, rng.choice([.7, 1.0, 1.5], p=[.5, .4, .1])) * rng.exponential(.5), at)
    for k in range(14):
        put(out, knock(rng, 1.3) * .6, rng.uniform(6.2, 7.8))
    t = np.arange(len(out)) / SR
    save("stone_pour", out * np.clip(t / .3, 0, 1) * np.clip((secs - t) / .3, 0, 1), -22)


def plank(rng, k):
    """One end goes down, and then the other."""
    out = np.zeros(int(.7 * SR))
    for at, loud in ((.0, .7), (.13 + .03 * k, 1.0), (.2 + .03 * k, .25)):
        f = rng.uniform(185, 235)
        put(out, loud * ring(int(.4 * SR), [(f, .045, 1), (f * 2.7, .03, .7), (f * 5.2, .014, .5), (f * 8.1, .008, .3)], [(300, 2400, .01, .7)], rng), at)
    save("plank_%d" % k, out, -23)


def siren(rng):
    """Cranked by hand: it climbs as the handle gathers way, wavers with each turn, and sinks to a growl when it is let go."""
    secs = 6.5
    n = int(secs * SR)
    t = np.arange(n) / SR
    f = 110 + 430 * (1 - np.exp(-t / .9)) * np.where(t < 3.6, 1, np.exp(-np.maximum(t - 3.6, 0) / 1.1))
    f = f * (1 + .012 * np.sin(2 * np.pi * 1.9 * t))
    phase = 2 * np.pi * np.cumsum(f) / SR
    tone = sum(np.sin(k * phase + k) / k ** .9 for k in range(1, 9))
    air = noise(n, 500, 4000, rng)
    out = (tone + .35 * air / air.std()) * np.clip((f - 105) / 330, 0, 1) ** 1.2
    save("siren", out * np.clip(t / .1, 0, 1) * np.clip((secs - t) / .5, 0, 1), -20)


def blown(name, secs, f0, parts, breath, rms, rng, attack=.09, shake=.004, scoop=.03, more=()):
    """Something blown: partials that speak one after another, a little breath, and a pitch that is never quite still."""
    n = int(secs * SR)
    t = np.arange(n) / SR
    wander = np.interp(t, np.linspace(0, secs, 14), rng.normal(0, shake, 14))
    out = np.zeros(n)
    for f1 in (f0,) + tuple(f0 * m for m in more):
        phase = 2 * np.pi * np.cumsum(f1 * (1 + wander - scoop * np.exp(-t / .06))) / SR
        for k, a in enumerate(parts, 1):
            out += a * np.sin(k * phase + k * .7) * (1 - np.exp(-t / (attack * (.6 + .18 * k))))
    air = noise(n, f0 * 1.5, f0 * 14, rng)
    out += breath * air / air.std() * (.6 + 1.2 * np.exp(-t / .07)) * np.clip(t / .03, 0, 1)
    save(name, out * np.clip((secs - t) / .28, 0, 1) ** 1.5, rms)


def barrow(rng):
    """An iron-tyred wheel over boards and grit: a rumble with a knock at every joint, and a dry axle."""
    secs = 2.4
    n = int(secs * SR)
    t = np.arange(n) / SR
    low, grit = noise(n, 70, 420, rng), noise(n, 900, 3600, rng)
    out = low / low.std() * .5 + grit / grit.std() * .13
    at = .05
    while at < secs - .2:
        put(out, ring(int(.12 * SR), [(rng.uniform(120, 170), .03, 1.6), (rng.uniform(420, 560), .012, .8)], [(700, 3000, .006, .5)], rng), at)
        at += rng.uniform(.13, .2)
    for k in range(4):
        i = int((.25 + .55 * k) * SR)
        m = int(.13 * SR)
        u = np.arange(m) / SR
        out[i:i + m] += .22 * np.sin(2 * np.pi * (1480 * u + 900 * u * u)) * np.sin(np.pi * u / .13) ** 2
    save("barrow", out * np.clip(t / .25, 0, 1) * np.clip((secs - t) / .6, 0, 1), -25)


def milk_pump(rng):
    """A small piston pump, and the milk going round inside a big empty tank."""
    secs = 5.4
    n = int(secs * SR)
    t = np.arange(n) / SR
    fall, hum = noise(n, 250, 1500, rng), noise(n, 60, 190, rng)
    beat = .55 + .45 * np.sin(2 * np.pi * 1.43 * t)
    out = fall / fall.std() * .34 * (.5 + .5 * beat) + hum / hum.std() * .25
    for k in range(150):                                       # bubbles and gulps: each one rises a little as it closes
        i = int(rng.uniform(.3, secs - .4) * SR)
        f = rng.uniform(190, 620)
        m = int(rng.uniform(.03, .09) * SR)
        u = np.arange(m) / SR
        out[i:i + m] += rng.uniform(.3, 1.0) * np.sin(2 * np.pi * (f * u + f * 2.2 * u * u)) * np.sin(np.pi * np.arange(m) / m) ** 1.5
    for k in range(int(secs * 1.43)):
        put(out, ring(int(.2 * SR), [(88, .05, 1.1), (236, .02, .5)], [(500, 1800, .01, .4)], rng), .1 + k / 1.43)
    save("milk_pump", out * np.clip(t / .4, 0, 1) * np.clip((secs - t) / .7, 0, 1), -22)


def fuel_pump(rng):
    """An electric pump in a cupboard: its motor, the vanes, oil hissing down a hose, and the meter clicking as it counts."""
    secs = 5.4
    n = int(secs * SR)
    t = np.arange(n) / SR
    speed = np.clip(t / .5, 0, 1) ** .6 * np.where(t > secs - .6, np.clip((secs - t) / .6, 0, 1) ** .7, 1)
    ph = 2 * np.pi * np.cumsum(speed * 48.5 * (1 + .004 * np.sin(2 * np.pi * .9 * t))) / SR
    out = .5 * np.sin(ph) + .34 * np.sin(2 * ph + .4) + .2 * np.sin(5 * ph + 1) * (1 + .3 * np.sin(ph)) + .1 * np.sin(11 * ph) + .05 * np.sin(23 * ph)
    vanes, hiss = noise(n, 300, 900, rng), noise(n, 1600, 5200, rng)
    out += vanes / vanes.std() * .22 * (.6 + .4 * np.sin(3 * ph)) + hiss / hiss.std() * .09
    for k in range(int((secs - 1.0) * 6.5)):
        put(out, ring(int(.03 * SR), [(2100, .004, .5), (3400, .003, .35)], [(1800, 6000, .003, .5)], rng) * .55, .5 + k / 6.5)
    put(out, ring(int(.12 * SR), [(410, .02, 1), (1300, .01, .6)], [(600, 4000, .008, .7)], rng), .02)      # its switch
    save("fuel_pump", out * np.clip(speed, 0, 1), -23)


def anvil(rng, k):
    """A hammer on hot iron, and the anvil singing after it."""
    f = 1 + .012 * k
    x = ring(int(1.3 * SR), [(1180 * f, .16, .5), (2450 * f, .22, .8), (3920 * f, .17, .6), (5630 * f, .09, .4), (7410 * f, .05, .25), (240, .02, .9)], [(900, 8000, .004, 1.1)], rng)
    save("anvil_%d" % k, x, -24)


def creak(rng):
    """Iron rubbing on iron: it sticks and slips, faster and slower, and the wood it hangs on rings with it."""
    n = int(1.5 * SR)
    out, at = np.zeros(n), .03
    while at < 1.35:
        u = at / 1.4
        put(out, ring(int(.05 * SR), [(640 + 260 * u, .012, 1), (1310 + 420 * u, .009, .8), (2260 + 500 * u, .006, .5)], [(900, 4000, .002, .3)], rng) * rng.uniform(.5, 1) * np.sin(np.pi * u) ** .6, at)
        at += 1 / (95 + 75 * np.sin(np.pi * u) + rng.uniform(-9, 9))
    save("creak", out, -25)


def hand_bell(rng, name, f, lasts, rms):
    """A small bell: its partials lie where a founder puts them, and each is split a little, so that it beats."""
    modes = []
    for ratio, d, a in ((.5, 1.0, .35), (1, .8, .9), (1.2, .6, .6), (1.5, .45, .35), (2, .42, .8), (2.66, .25, .4), (3.01, .2, .35), (4.17, .12, .25), (5.4, .07, .2)):
        modes += [(f * ratio, d * lasts, a), (f * ratio * 1.0023, d * lasts, a * .6)]
    save(name, ring(int(2.2 * SR), modes, [(2000, 9000, .003, .6)], rng), rms)


def pump_stroke(rng):
    """One stroke of a village pump: the handle knocks, the leather sucks, and the water comes in a rush and dribbles away."""
    n = int(1.5 * SR)
    t = np.arange(n) / SR
    suck, rush = noise(n, 250, 900, rng), noise(n, 700, 4200, rng)
    out = suck / suck.std() * .35 * np.exp(-((t - .25) / .13) ** 2) + rush / rush.std() * np.clip((t - .38) / .12, 0, 1) * np.exp(-np.clip(t - .55, 0, None) / .28)
    put(out, ring(int(.2 * SR), [(330, .03, 1.5), (870, .02, 1)], [(400, 3000, .006, 1)], rng), .02)
    for k in range(26):
        f = rng.uniform(500, 1500)
        m = int(.05 * SR)
        s = np.arange(m) / SR
        put(out, np.sin(2 * np.pi * (f * s + f * 4 * s * s)) * np.exp(-s / .012) * rng.uniform(.3, .9), rng.uniform(.5, 1.4))
    save("pump_stroke", out, -24)


def bees(rng):
    """Some dozens of bees, each with its own pitch, coming and going."""
    n = int(7.0 * SR)
    t = np.arange(n) / SR
    out = np.zeros(n)
    for k in range(42):
        f = rng.normal(232, 16) * (1 + .03 * np.sin(2 * np.pi * rng.uniform(.3, 1.6) * t + rng.uniform(0, 6)))
        ph = 2 * np.pi * np.cumsum(f) / SR + rng.uniform(0, 6)
        loud = (.5 + .5 * np.sin(2 * np.pi * rng.uniform(.1, .6) * t + rng.uniform(0, 6))) ** 3
        out += loud * (np.sin(ph) + .6 * np.sin(2 * ph) + .45 * np.sin(3 * ph) + .2 * np.sin(5 * ph))
    save("bees", out * np.clip(t / 1.2, 0, 1) * np.clip((7.0 - t) / 1.8, 0, 1), -28)


def hens(rng):
    """Hens over their corn: short low clucks, in threes and fours, two or three birds talking at once."""
    n = int(4.5 * SR)
    out = np.zeros(n)
    for bird in range(4):
        at, f0 = rng.uniform(.05, .5), rng.uniform(430, 620)
        while at < 4.0:
            for j in range(rng.integers(2, 6)):
                m = int(rng.uniform(.05, .09) * SR)
                s = np.arange(m) / m
                ph = 2 * np.pi * np.cumsum(f0 * (1.15 - .4 * s) * rng.uniform(.95, 1.05)) / SR
                voice = sum(a * np.sin(h * ph) for h, a in ((1, .7), (2, 1), (3, .8), (4, .35), (5, .25)))
                breath = noise(m, 900, 2600, rng)
                put(out, (voice + .5 * breath / breath.std()) * np.sin(np.pi * s) ** .7 * np.exp(-2 * s) * rng.uniform(.4, 1), at)
                at += rng.uniform(.13, .24)
            at += rng.uniform(.25, .9)
    save("hens", out, -26)


def thump(rng, name, modes, hiss, secs, rms):
    save(name, ring(int(secs * SR), modes, hiss, rng), rms)


def mill_stones(rng):
    """Inside a windmill: the stones growl, the damsel rattles, and the great wooden cogs knock as they meet."""
    n = int(8.0 * SR)
    t = np.arange(n) / SR
    growl = noise(n, 70, 420, rng)
    out = growl / growl.std() * (.7 + .3 * np.sin(2 * np.pi * 1.1 * t))
    at = .1
    while at < 7.8:
        put(out, ring(int(.1 * SR), [(210, .02, 1.3), (540, .012, .9), (1270, .006, .4)], [(300, 2500, .005, .5)], rng) * rng.uniform(.5, 1), at)
        at += .115 + rng.normal(0, .004)
    save("mill_stones", out * np.clip(t / .8, 0, 1) * np.clip((8.0 - t) / 1.0, 0, 1), -24)


def old_engine(rng):
    """A paraffin tractor: four slow cylinders, uneven, with a governor that lets one miss now and then, and rattling iron wheels."""
    secs = 10.0
    n = int(secs * SR)
    t = np.arange(n) / SR
    out, at, k = np.zeros(n), .15, 0
    while at < secs - .5:
        u = np.clip((at - .5) / 1.2, 0, 1) * np.clip((secs - .6 - at) / 1.0, .25, 1)
        if rng.random() > .05:
            put(out, ring(int(.16 * SR), [(72, .035, 1.6), (118, .03, 1.1), (203, .018, .7), (410, .008, .35)], [(80, 900, .02, .6)], rng) * (.7 + .5 * u) * (1.15, .9, 1.05, .8)[k % 4] * rng.uniform(.85, 1.1), at)
        put(out, ring(int(.03 * SR), [(1900, .003, .3)], [(1500, 6000, .003, .22)], rng), at + .03)
        at += .105 - .058 * u + rng.normal(0, .0015)
        k += 1
    save("old_engine", out * np.clip((secs - t) / .5, 0, 1), -20)


def roller(rng):
    """Ten tons of iron going over broken stone: the stones give way under it, and the gears grumble."""
    n = int(9.0 * SR)
    t = np.arange(n) / SR
    low, mid = noise(n, 40, 190, rng), noise(n, 300, 2200, rng)
    going = .25 + .75 * np.abs(np.sin(np.pi * t / 4.5)) ** .5
    out = low / low.std() * .9 * going + mid / mid.std() * .18 * going
    for k in range(700):
        at = rng.uniform(.1, 8.8)
        put(out, knock(rng, rng.uniform(.8, 1.8)) * rng.exponential(.45) * abs(np.sin(np.pi * at / 4.5)) ** .5, at)
    save("roller", out * np.clip(t / .4, 0, 1) * np.clip((9.0 - t) / .6, 0, 1), -22)


def projector(rng):
    """Film going through the gate, heard from the foyer."""
    n = int(8.0 * SR)
    t = np.arange(n) / SR
    out = noise(n, 200, 1500, rng)
    out = out / out.std() * .1
    for k in range(int(8 * 24) - 4):
        put(out, ring(int(.035 * SR), [(930, .006, .8), (1870, .004, .5), (310, .01, .8)], [(700, 5000, .004, .5)], rng) * rng.uniform(.8, 1.05), .05 + k / 24)
    save("projector", out * np.clip(t / .5, 0, 1) * np.clip((8.0 - t) / 1.0, 0, 1), -27)


# --- the fair ----------------------------------------------------------------------------

BAR = .93                       # seconds to a bar of the waltz; fairground.gd's bandmaster beats the same
WALTZ = [                       # a tune of our own, a bar at a time: (note, beats), notes counted in semitones from middle C
    [(16, 2), (19, 1)], [(24, 2), (23, 1)], [(21, 1), (19, 1), (16, 1)], [(19, 3)],
    [(17, 2), (21, 1)], [(26, 2), (24, 1)], [(23, 1), (21, 1), (17, 1)], [(19, 3)],
    [(16, 2), (19, 1)], [(24, 2), (26, 1)], [(28, 1), (26, 1), (24, 1)], [(21, 3)],
    [(17, 1), (21, 1), (24, 1)], [(28, 1), (26, 1), (19, 1)], [(24, 2), (19, 1)], [(24, 2), (None, 1)]]
CHORDS = ["C", "C", "a", "C", "d", "d", "G", "G", "C", "C", "a", "F", "F", "G", "C", "C"]
TRIADS = {"C": (-12, (4, 7, 12)), "a": (-15, (4, 9, 12)), "d": (-10, (2, 5, 9)), "G": (-17, (2, 7, 11)), "F": (-19, (5, 9, 12))}


def pipe(semi, secs, rng, reed=0.0, loud=1.0):
    """One organ pipe: a chiff as the wind gets into it, a few harmonics, a little unsteady; or a reed, which has many."""
    n = int((secs + .09) * SR)
    t = np.arange(n) / SR
    f = 261.63 * 2 ** (semi / 12) * (1 + .0012 * rng.normal())
    ph = 2 * np.pi * f * t + .05 * np.sin(2 * np.pi * 6.1 * t)
    tones = [(1, 1.0), (2, .34), (3, .22), (4, .1), (5, .05)] if not reed else [(k, 1 / k ** (1.25 - .5 * reed)) for k in range(1, 12)]
    x = sum(a * np.sin(k * ph + k) for k, a in tones if f * k < 15000)
    hiss = noise(n, f * 1.5, min(f * 5, 15000), rng)
    x += hiss / hiss.std() * (.05 + .5 * np.exp(-t / .016))
    return loud * x * np.clip(t / .022, 0, 1) * np.clip((secs + .09 - t) / .09, 0, 1) ** 1.5


def fair_organ(rng):
    n = int((16 * BAR + 1.0) * SR)
    out = np.zeros(n)
    beat = BAR / 3
    for b, (tune, chord) in enumerate(zip(WALTZ, CHORDS)):
        at = b * BAR
        for semi, beats in tune:
            if semi is not None:
                long = beats * beat * .93
                for up, loud in ((0, .9), (.06, .7), (12, .4)):      # two ranks a little apart, which beat, and a piccolo
                    put(out, pipe(semi + up, long, rng, 0, loud), at)
                put(out, pipe(semi - 12, long, rng, .7, .16), at)      # a trumpet underneath
                put(out, ring(int(.9 * SR), [(261.63 * 2 ** ((semi + 24) / 12), .25, .5), (261.63 * 2 ** ((semi + 24) / 12) * 2.76, .07, .25)], [(4000, 9000, .002, .1)], rng), at)
                if beats == 3:                                        # and where it rests, the small pipes run up and down
                    run = [0, 4, 7, 12, 7, 4] if chord in "CFG" else [0, 3, 7, 12, 7, 3]
                    root = TRIADS[chord][0] + 36
                    for k, r in enumerate(run):
                        put(out, pipe(root + r, beat * .42, rng, 0, .32), at + (k + 1) * beat * .46)
            at += beats * beat
        bass, triad = TRIADS[chord]
        put(out, pipe(bass - (0 if b % 2 == 0 else 5), beat * .8, rng, .35, 1.0), b * BAR)
        put(out, ring(int(.4 * SR), [(62, .09, 2.2), (98, .05, 1.0)], [(60, 500, .02, .5)], rng) * 1.3, b * BAR)
        for k in (1, 2):
            for s in triad:
                put(out, pipe(s, beat * .5, rng, .15, .33), b * BAR + k * beat)
            snare = noise(int(.11 * SR), 900, 7500, rng)
            put(out, snare / snare.std() * np.exp(-np.arange(len(snare)) / SR / .03) * .28, b * BAR + k * beat)
        if b % 4 == 0:
            put(out, ring(int(1.2 * SR), [(3100, .3, .15), (4570, .25, .15), (6230, .2, .15), (8100, .15, .1)], [(3000, 12000, .22, .55)], rng), b * BAR)
    late = np.concatenate([np.zeros(int(.021 * SR)), out])[:n]          # off the wooden front and the grass
    save("fair_organ", out + .25 * late, -19)


def fairground(rng):
    secs = 9.0
    n = int(secs * SR)
    t = np.arange(n) / SR
    fade = np.clip(t / .8, 0, 1) * np.clip((secs - t) / .9, 0, 1)
    # chairs going round: the wind comes and goes as each side passes, and the motor sings under it
    air, low = noise(n, 250, 1800, rng), noise(n, 60, 240, rng)
    hum = sum(np.sin(2 * np.pi * 73 * k * t + k) / k for k in range(1, 7))
    save("whirl", (air / air.std() * (.35 + .65 * np.sin(np.pi * 1.5 * t) ** 2) + .5 * low / low.std() + .16 * hum) * fade, -25)
    # dodgems: mains hum off the plates, wheels rumbling, and the brushes spitting on the net
    hum = sum(a * np.sin(2 * np.pi * 50 * k * t + k) for k, a in ((1, .3), (2, 1), (3, .2), (4, .6), (6, .35), (8, .2), (12, .1)))
    out = .35 * hum + low / low.std() * .6
    for k in range(70):
        m = int(rng.uniform(.01, .06) * SR)
        spit = noise(m, 2500, 11000, rng)
        put(out, spit / spit.std() * np.exp(-np.arange(m) / SR / .012) * rng.uniform(.2, .9), rng.uniform(.2, secs - .3))
    save("dodgem_hum", out * fade, -25)
    # the dynamo spinning up, with the engine's beat behind it
    f = 210 + 170 * np.clip(t / 2.2, 0, 1) - 120 * np.clip((t - 7.6) / 1.4, 0, 1)
    ph = 2 * np.pi * np.cumsum(f) / SR
    out = .5 * (np.sin(ph) + .5 * np.sin(2 * ph) + .35 * np.sin(3.01 * ph) + .2 * np.sin(6 * ph))
    at = .1
    while at < secs - .4:
        m = int(.16 * SR)
        puff = noise(m, 120, 1400, rng)
        put(out, puff / puff.std() * np.sin(np.pi * np.arange(m) / m) ** 2 * .9, at)
        put(out, ring(int(.08 * SR), [(310, .012, .5), (760, .006, .3)], [(400, 2500, .004, .2)], rng), at + .08)
        at += .36 - .16 * min(at / 2.2, 1)
    save("dynamo", out * fade, -24)
    # down the slide on a mat: cloth over planks, quicker and quicker, with a knock at every joint
    n = int(5.3 * SR)
    t = np.arange(n) / SR
    rub = noise(n, 350, 3200, rng)
    out = rub / rub.std() * (.25 + .15 * t) * np.clip(t / .3, 0, 1) * np.clip((5.25 - t) / .25, 0, 1)
    at = .3
    while at < 5:
        put(out, ring(int(.07 * SR), [(180, .018, .8), (390, .01, .5)], [(200, 1500, .006, .4)], rng), at)
        at += .42 - .055 * at
    save("slide", out, -25)
    save("air_rifle", ring(int(.45 * SR), [(210, .018, 1.2), (480, .012, .8)], [(700, 9000, .009, 2.2)], rng) + np.concatenate([np.zeros(int(.07 * SR)), ring(int(.38 * SR), [(2750, .09, .5), (4410, .05, .4), (6900, .03, .2)], [(2000, 9000, .002, .5)], rng)]), -22)
    out = np.zeros(int(.9 * SR))                                        # a wooden ring rattles down on its edge
    at, gap = .01, .13
    while gap > .014:
        put(out, ring(int(.06 * SR), [(1150, .012, .8), (1980, .008, .6)], [(900, 5000, .003, .5)], rng) * (.3 + 4 * gap), at)
        at += gap
        gap *= .78
    save("hoop", out, -24)
    # Mr Punch: a reed in the roof of the mouth, squawking in something like words
    out = np.zeros(int(2.1 * SR))
    at = .02
    for long, a, b in ((.16, 520, 640), (.13, 640, 560), (.3, 560, 820), (.12, 700, 600), (.12, 620, 700), (.4, 820, 480)):
        m = int(long * SR)
        u = np.arange(m) / m
        ph = 2 * np.pi * np.cumsum(a + (b - a) * u + 14 * np.sin(u * long * 2 * np.pi * 28)) / SR
        buzz = sum(np.sin(k * ph) * (1 / k ** .45) * np.exp(-((k * (a + b) / 2 - 2300) / 1500) ** 2) for k in range(1, 12))
        put(out, (buzz + .25 * np.sin(ph)) * np.sin(np.pi * u) ** .35, at)
        at += long + .05
    save("swazzle", out, -24)


def gardens(rng):
    def out_of(secs):
        return np.zeros(int(secs * SR))
    # the theatre: a polka of our own for flute, strings and a triangle
    beat = .48
    out = out_of(25)
    tune = [(12, 1), (16, 1), (19, 1), (16, 1), (17, 1), (14, 1), (12, 2), (11, 1), (14, 1), (19, 1), (17, 1), (16, 1), (14, 1), (12, 2)]
    tune2 = [(19, 1), (24, 1), (23, 1), (21, 1), (21, 1), (19, 1), (17, 2), (17, 1), (21, 1), (19, 1), (16, 1), (14, 1), (11, 1), (12, 2)]
    roots = [0, 0, 5, 0, -5, -5, 0, 0]
    at = 1.0
    for part in (tune, tune2, tune):
        when = at
        for semi, half in part:
            long = half * beat
            put(out, pipe(semi + 12, long * .8, rng, 0, .7), when)
            m = int(long * .85 * SR)                                  # the fiddles, an octave below
            tt = np.arange(m) / SR
            f = 261.63 * 2 ** (semi / 12)
            bow = sum(np.sin(2 * np.pi * f * k * tt * (1 + d) + 4 * d * 500 * np.sin(2 * np.pi * 5.5 * tt) * .01) / k for k in range(1, 9) for d in (0, .002, -.002))
            put(out, .16 * bow * np.clip(tt / .05, 0, 1) * np.clip((m / SR - tt) / .06, 0, 1), when)
            when += long
        for b in range(8):
            for k in range(2):
                s = at + (b * 2 + k) * beat
                put(out, ring(int(.5 * SR), [(65.41 * 2 ** ((roots[b] + 12 * 0) / 12) * 2, .16, 1.2), (65.41 * 2 ** (roots[b] / 12) * 4, .1, .5)], [(100, 900, .01, .3)], rng), s)
                for c_ in (4, 7):
                    put(out, pipe(roots[b] + c_, beat * .2, rng, .3, .28), s + beat / 2)
            put(out, ring(int(.9 * SR), [(4200, .35, .1), (6350, .3, .1), (8900, .2, .06)], [], rng), at + b * 2 * beat)
        at += 16 * beat
    save("theatre", out[:int((at + .8) * SR)], -22)


def dock(rng):
    """The container dock: a box set down, the pins turning in its corners, a crane's motors, and something big going backwards."""
    n = int(1.9 * SR)
    boom = ring(n, [(58, .30, 1.5), (91, .24, 1.1), (147, .17, .8), (233, .12, .5), (391, .08, .35), (742, .05, .2), (1310, .03, .12)], [(60, 500, .11, .8), (900, 5200, .018, .5)], rng)
    out = boom.copy() * .8
    put(out, boom * .55, .085)                     # the other end of it, a moment after
    put(out, ring(int(.5 * SR), [(1710, .05, .2), (2630, .03, .12), (480, .06, .3)], [(1200, 6000, .02, .25)], rng), .16)
    save("box_land", out * np.clip((1.9 - np.arange(n) / SR) / .5, 0, 1), -20)
    n = int(.7 * SR)
    out = np.zeros(n)
    for at, loud in ((.02, .7), (.05, 1), (.16, .55), (.19, .8)):
        put(out, ring(int(.4 * SR), [(310, .04, .9), (870, .03, .8), (1630, .022, .6), (2890, .015, .35)], [(700, 6000, .012, .6)], rng) * loud, at)
    save("box_lock", out, -23)
    n = int(3.0 * SR)
    t = np.arange(n) / SR
    up = np.clip(t / .8, 0, 1) * np.clip((3.0 - t) / .9, 0, 1)
    ph = 2 * np.pi * np.cumsum(62 + 190 * up ** .8) / SR
    out = sum(a * np.sin(h * ph + h) for h, a in ((1, .5), (2, .9), (3, .35), (5.02, .3), (7.97, .16)))
    wheels = noise(n, 90, 900, rng)
    out = (out * (1 + .12 * np.sin(2 * np.pi * 11 * t)) + 1.1 * wheels / wheels.std()) * up
    save("crane_motor", out, -24)
    n = int(2.6 * SR)
    t = np.arange(n) / SR
    on = np.clip(((t % .86) < .42) * 1.0, 0, 1)
    on = np.convolve(on, np.ones(300) / 300, "same") * (t < 2.5)
    diesel = noise(n, 50, 420, rng)
    beep = np.sin(2 * np.pi * 1245 * t) + .22 * np.sin(2 * np.pi * 2490 * t)
    save("reverse_beep", beep * on * .7 + diesel / diesel.std() * .5 * (1 + .5 * np.sin(2 * np.pi * 27 * t)) * np.clip(t / .3, 0, 1) * np.clip((2.6 - t) / .5, 0, 1), -25)


def downtown(rng):
    """The city's own trains: a streetcar's foot gong, doors worked by air, wheels over a joint on a steel deck, and a train coming underground."""
    n = int(1.7 * SR)
    one = ring(n, [(1130, .32, 1.0), (1136, .30, .7), (2710, .17, .6), (4480, .09, .35), (6350, .05, .2)], [(2500, 9000, .004, .4)], rng)
    out = np.zeros(n)
    put(out, one, 0), put(out, one * .9, .27)
    save("tram_gong", out * np.clip((1.7 - np.arange(n) / SR) / .4, 0, 1), -23)
    n = int(1.3 * SR)
    t = np.arange(n) / SR
    hiss = noise(n, 1800, 9000, rng)
    out = hiss / hiss.std() * (np.exp(-t / .16) * .5 + .12 * np.clip(1 - t / .8, 0, 1)) * np.clip(t / .01, 0, 1)
    roll = noise(n, 200, 1400, rng)
    out += roll / roll.std() * .3 * np.clip((t - .1) / .1, 0, 1) * np.clip((.85 - t) / .1, 0, 1)
    put(out, ring(int(.4 * SR), [(140, .05, 1.6), (320, .03, 1.0), (760, .018, .5)], [(300, 3000, .01, .6)], rng) * 2.2, .84)
    save("air_doors", out, -25)
    n = int(.8 * SR)
    hit = ring(n, [(74, .12, 1.4), (118, .10, 1.2), (205, .08, .9), (410, .05, .5), (890, .03, .3), (1750, .02, .2)], [(150, 2600, .03, .6)], rng)
    out = hit * .9
    put(out, hit * .75, .17)
    save("el_joint", out * np.clip((.8 - np.arange(n) / SR) / .3, 0, 1), -23)
    n = int(3.6 * SR)
    t = np.arange(n) / SR
    fat = noise(n, 2200, 10000, rng)
    spit = np.zeros(n)
    for k in range(260):
        put(spit, ring(int(.03 * SR), [(3200 + 2600 * rng.random(), .004, 1)], [(3000, 11000, .003, .8)], rng) * rng.random() ** 2, rng.random() * 3.4)
    save("sizzle", (fat / fat.std() * .35 + spit / spit.std() * .5) * np.clip(t / .25, 0, 1) * np.clip((3.6 - t) / 1.4, 0, 1), -27)
    n = int(1.1 * SR)
    t = np.arange(n) / SR
    f = np.cumsum(1450 + 420 * np.sin(2 * np.pi * 1.3 * t) + 60 * np.sin(2 * np.pi * 31 * t)) / SR
    rub = noise(n, 900, 5200, rng)
    save("squeegee", ((f % 1) - .5) * (.5 + .5 * np.sin(2 * np.pi * 47 * t) ** 2) * np.sin(np.pi * t / 1.1) * .5 + rub / rub.std() * .28 * np.sin(np.pi * t / 1.1), -28)
    n = int(6.0 * SR)
    t = np.arange(n) / SR
    near = np.clip(t / 4.2, 0, 1) ** 2 * np.clip((6.0 - t) / 1.2, 0, 1)
    low, mid = noise(n, 35, 260, rng), noise(n, 300, 2600, rng)
    out = (low / low.std() + .4 * near * mid / mid.std()) * near
    f = np.cumsum(820 - 430 * np.clip(t / 5.6, 0, 1)) / SR
    out += .12 * near * (np.sin(2 * np.pi * f) + .5 * np.sin(4 * np.pi * f + 1))
    for k in range(9):
        put(out, hit * .5 * (k + 1) / 9, .5 + 4.6 * (k / 9) ** .9)
    save("metro_in", out[:n], -23)


if __name__ == "__main__":
    downtown(np.random.default_rng(72))
    dock(np.random.default_rng(71))
    gardens(np.random.default_rng(62))
    fair_organ(np.random.default_rng(60))
    fairground(np.random.default_rng(61))
    for k in range(3):
        anvil(np.random.default_rng(40 + k), k)
    creak(np.random.default_rng(43))
    hand_bell(np.random.default_rng(44), "school_bell", 905.0, 1.0, -23)
    hand_bell(np.random.default_rng(45), "fire_bell", 1240.0, .55, -21)
    pump_stroke(np.random.default_rng(46))
    bees(np.random.default_rng(47))
    hens(np.random.default_rng(48))
    thump(np.random.default_rng(49), "ball", [(96, .05, 1.5), (210, .03, 1), (430, .015, .5)], [(200, 1800, .006, .5)], .3, -22)
    thump(np.random.default_rng(50), "tread", [(130, .035, 1.4), (260, .02, .8)], [(150, 1400, .012, .7)], .2, -24)
    thump(np.random.default_rng(51), "hoof", [(480, .012, 1.2), (910, .008, .9), (180, .03, .8)], [(500, 3500, .005, .6)], .2, -23)
    mill_stones(np.random.default_rng(52))
    old_engine(np.random.default_rng(53))
    roller(np.random.default_rng(54))
    projector(np.random.default_rng(55))
    fuel_pump(np.random.default_rng(33))
    barrow(np.random.default_rng(31))
    milk_pump(np.random.default_rng(32))
    crusher(np.random.default_rng(21))
    stone_pour(np.random.default_rng(22))
    for k in range(2):
        plank(np.random.default_rng(23 + k), k)
    siren(np.random.default_rng(25))
    # the long horn sounds the notes of its own length: G, D and G above are played by the game at 1, 1.5 and 2
    blown("alphorn", 2.6, 174.6, (1, .85, .6, .42, .24, .13, .07), .05, -20, np.random.default_rng(26))
    blown("ship_horn", 3.4, 98.0, (1, .35, .5, .2, .22, .1, .08), .5, -18, np.random.default_rng(27), .16, .003, .06, (1.26, 1.5))
    blown("reed_horn", 1.5, 233.0, (.5, .8, 1, .9, .75, .6, .5, .36, .25, .18, .1), .08, -21, np.random.default_rng(28), .03, .005, .02)
