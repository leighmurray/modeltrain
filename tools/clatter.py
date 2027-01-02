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


if __name__ == "__main__":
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
