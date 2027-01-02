"""Sounds for the little scenes that are clicked on, made from nothing, so that none of them has to borrow a train's whistle: a stone
crusher, stone running down a heap, a plank put down on others, a hand-cranked siren, a long wooden horn, a ship's deep steam whistle
and a fisherman's reed horn. Needs only numpy.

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


if __name__ == "__main__":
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
