"""Downtown in the 1950s: towers, walk-ups, a hotel, a picture palace, a diner and what stands along the pavements. Read by build_models.py,
which builds and exports them with all the rest. Every front faces -Y, and the origin is on the ground in the middle. What moves is in
parts of its own: the doors and the two sets of bulbs at the picture palace."""
import math
import random

import bmesh
from mathutils import Matrix, Vector

from __main__ import PI, TAU, Part, road_wheel, span
from docks import beam, ladder, rail
from people import person

DARK, LIT = "NightPane", "Interior"


class Side:
    """One wall of something square: u runs to the right as you look at it, o comes out towards you."""

    def __init__(self, way, plane, mid=0.0):
        self.way, self.plane, self.mid = way, plane, mid

    def __call__(self, u, o, z):
        u, o = u, o
        if self.way == "s":
            return (self.mid + u, self.plane - o, z)
        if self.way == "n":
            return (self.mid - u, self.plane + o, z)
        if self.way == "e":
            return (self.plane + o, self.mid + u, z)
        return (self.plane - o, self.mid - u, z)


class Lot:
    """Hundreds of plain blocks and panes, put together at one go. The backs of the blocks, against the wall, are left off."""

    def __init__(self, p):
        self.p, self.by = p, {}

    def face(self, mat, pts):
        t = self.by.setdefault(mat, bmesh.new())
        t.faces.new([t.verts.new(q) for q in pts])

    def pane(self, mat, f, u0, u1, z0, z1, o):
        self.face(mat, [f(u0, o, z0), f(u1, o, z0), f(u1, o, z1), f(u0, o, z1)])

    def block(self, mat, f, u0, u1, o0, o1, z0, z1, ends=True):
        self.pane(mat, f, u0, u1, z0, z1, o1)
        self.face(mat, [f(u0, o0, z1), f(u0, o1, z1), f(u1, o1, z1), f(u1, o0, z1)])
        self.face(mat, [f(u0, o0, z0), f(u1, o0, z0), f(u1, o1, z0), f(u0, o1, z0)])
        if ends:
            self.face(mat, [f(u0, o0, z0), f(u0, o1, z0), f(u0, o1, z1), f(u0, o0, z1)])
            self.face(mat, [f(u1, o0, z0), f(u1, o0, z1), f(u1, o1, z1), f(u1, o1, z0)])

    def done(self):
        for mat, t in self.by.items():
            t.normal_update()
            self.p.take(t, mat, False)
        self.by = {}


def facade(lot, f, a, b, z0, z1, bays, floors, wall, pier, sill, deep, r, back=None, trim=None, frame="White", crest=0.0, lit=.42):
    """Windows in bays between piers, floor upon floor, sunk `deep` into the wall. `sill` is how much of each floor is wall below its
    window, and it is set back a little from the piers unless it is given as part of a flat wall (back = deep)."""
    back = deep * .55 if back is None else back
    w, h = (b - a) / bays, (z1 - z0) / floors
    for i in range(bays + 1):
        x = a + w * i
        q = (max(a, x - pier / 2), min(b, x + pier / 2))
        lot.block(wall, f, *q, 0, deep, z0, z1)
        if crest and i not in (0, bays):
            m = (q[0] + q[1]) / 2
            lot.block(wall, f, m - pier * .36, m + pier * .36, -.05, deep * 1.25, z0, z1 + crest)
    for k in range(floors):
        z = z0 + h * k
        for i in range(bays):
            u0, u1 = a + w * i + pier / 2, a + w * (i + 1) - pier / 2
            lot.block(wall, f, u0, u1, 0, back, z, z + sill, ends=False)
            if trim:
                lot.block(trim, f, u0 - .08, u1 + .08, 0, back + .09, z + sill - .1, z + sill)
                lot.block(trim, f, u0 - .1, u1 + .1, deep - .05, deep + .05, z + h - .02, z + h + .26)
            lot.pane(LIT if r.random() < lit else DARK, f, u0, u1, z + sill, z + h, .03)
            m, n = (z + sill + z + h) / 2, (u0 + u1) / 2
            for q in ((u0, u1, m - .035, m + .035), (u0, u0 + .06, z + sill, z + h), (u1 - .06, u1, z + sill, z + h), (u0, u1, z + h - .06, z + h)):
                lot.pane(frame, f, *q, .07)
            if u1 - u0 > 1.15:
                lot.pane(frame, f, n - .035, n + .035, z + sill, z + h, .065)
            if r.random() < .35:                                # a blind, some way down
                lot.pane("PaperCream", f, u0 + .05, u1 - .05, z + h - (h - sill) * r.choice((.25, .4, .6)), z + h - .05, .05)


def moulding(p, mat, x, y0, y1, z, rows):
    """Bands right round something square: each row is (how far out, from, to) above z."""
    for o, a, b in rows:
        p.box(mat, -x - o, x + o, y0 - o, y1 + o, z + a, z + b, .03, seg=1)


def words(p, mat, s, at, cap, turn=0.0):
    """Lettering facing -Y, turned about the upright through `at`."""
    n = len(p.bm.verts)
    p.curves = 2
    p.text(mat, s, (0, 0, 0), cap, -1)
    p.bm.verts.ensure_lookup_table()
    m = Matrix.Translation(at) @ Matrix.Rotation(turn, 4, "Z")
    for v in p.bm.verts[n:]:
        v.co = m @ v.co


def down(p, mat, s, x, y, z, cap, step, turn=0.0):
    """And a word with its letters one under another."""
    for k, q in enumerate(s):
        words(p, mat, q, (x, y, z - k * step), cap, turn)


def shops(lot, f, a, b, n, h, paint, r, z0=.45, door=None):
    """Plate glass between narrow posts; `door` is the bay with the way in."""
    w = (b - a) / n
    lot.block(paint, f, a, b, 0, .16, 0, z0)
    lot.block(paint, f, a, b, 0, .2, h - .1, h + .08)
    for i in range(n + 1):
        lot.block(paint, f, a + w * i - .08, a + w * i + .08, 0, .22, 0, h)
    for i in range(n):
        u0, u1 = a + w * i + .08, a + w * (i + 1) - .08
        if i == door:
            m = (u0 + u1) / 2
            lot.pane(LIT, f, u0, u1, 0, h - .1, .17)
            for q in (m - .62, m - .03, m + .55):
                lot.block(paint, f, q, q + .08, .1, .22, 0, 2.5)
            for q in (.05, .95, 2.45):
                lot.block(paint, f, m - .62, m + .62, .1, .22, q, q + (.35 if q < .1 else .08))
        else:
            lot.pane(LIT, f, u0, u1, z0, h - .1, .1)
            lot.pane(paint, f, u0, u1, h - .85, h - .78, .13)
            for k in range(int((u1 - u0) / .5)):                   # something in the window
                x = u0 + .25 + k * .5
                lot.block(r.choice(("PaperCream", "BoatBlue", "WashYellow", "BarnRed", "White", "Teak")), f, x - .15, x + .15, .1, .13, z0, z0 + r.uniform(.3, .9))


def awning(p, colour, x0, x1, y, z, out=1.5, fall=.75):
    n = max(3, round((x1 - x0) / .5))
    for i in range(n):
        a, b = x0 + (x1 - x0) * i / n, x0 + (x1 - x0) * (i + 1) / n
        p.prism("PaperCream" if i % 2 else colour, [(y, z), (y - out, z - fall), (y - out, z - fall - .32), (y - out + .05, z - fall - .32), (y - out + .05, z - fall - .08), (y, z - .1)], a, b)


def cornice(p, mat, x, y, z, out=1.0, high=1.3, n=12):
    """A pressed iron cornice along a front at y, on brackets."""
    p.prism(mat, [(y + .1, z), (y - .12, z), (y - .15, z + high * .2), (y - out * .55, z + high * .55), (y - out, z + high * .72), (y - out, z + high * .95), (y - out * .8, z + high), (y + .1, z + high)], -x, x)
    for i in range(n):
        q = -x + .25 + (2 * x - .5) * i / (n - 1)
        p.prism(mat, [(y, z - .35), (y - .16, z - .2), (y - .3, z + high * .3), (y - out * .9, z + high * .66), (y - out * .9, z + high * .74), (y, z + high * .74)], q - .11, q + .11)


def tank(p, x, y, z, r=1.35, h=2.7, legs=2.2):
    """A water tank of cedar staves on a roof."""
    for sx in (-1, 1):
        for sy in (-1, 1):
            p.tube("RustPaint", [(x + sx * r * .8, y + sy * r * .8, z), (x + sx * r * .7, y + sy * r * .7, z + legs)], .08, 5)
        p.tube("RustPaint", [(x + sx * r * .78, y - r * .78, z + .2), (x + sx * r * .72, y + r * .72, z + legs - .2)], .04, 4)
        p.tube("RustPaint", [(x - r * .78, y + sx * r * .78, z + .2), (x + r * .72, y + sx * r * .72, z + legs - .2)], .04, 4)
    for k in (-.75, -.25, .25, .75):
        p.box("WoodGrey", x - r, x + r, y + k * r - .08, y + k * r + .08, z + legs, z + legs + .18, 0)
    p.cyl("Wood", (x, y, z + legs + .18 + h / 2), r, h, seg=20, r2=r * .94)
    for k in (.08, .22, .4, .6, .82):
        p.cyl("Iron", (x, y, z + legs + .18 + h * k), r * (1.012 - .06 * k), .05, seg=20)
    p.lathe("TarBoard", (x, y, z + legs + .18 + h), [(r * 1.08, -.05), (r * 1.08, .04), (.08, r * .62), (0, r * .66)], "z", 20, 20)
    p.tube("Iron", [(x, y, z), (x, y, z + legs + .2)], .09, 6)
    ladder(p, "Iron", x, y - r * 1.06, z + .1, z + legs + h, .36)


def roof(p, x, y0, y1, z, wall, cap="Stone", high=.9, seed=1):
    """A flat tarred roof behind a parapet, with a stairhead and some vents."""
    r = random.Random(seed)
    p.box("TarBoard", -x + .1, x - .1, y0 + .1, y1 - .1, z - .1, z + .05, 0)
    for q in ((-x, x, y0, y0 + .3), (-x, x, y1 - .3, y1), (-x, -x + .3, y0, y1), (x - .3, x, y0, y1)):
        p.box(wall, *q, z - .1, z + high, 0)
        p.box(cap, q[0] - .06, q[1] + .06, q[2] - .06, q[3] + .06, z + high, z + high + .12, 0)
    sx = x * .45
    p.box(wall, sx - 1.1, sx + 1.1, y1 - 4.2, y1 - 1.6, z, z + 2.5, 0), p.box("TarBoard", sx - 1.2, sx + 1.2, y1 - 4.3, y1 - 1.5, z + 2.5, z + 2.65, 0)
    p.box("DoorPaint", sx - .45, sx + .45, y1 - 4.25, y1 - 4.18, z + .1, z + 2.1, 0)
    for k in range(4):
        a, b = r.uniform(-x + 1, x - 1), r.uniform(y0 + 1, y1 - 5)
        p.cyl("RoofGrey", (a, b, z + .5), .14, 1.0, seg=8), p.cyl("RoofGrey", (a, b, z + 1.02), .25, .14, seg=8)


def escape(p, x0, x1, y, levels, out=1.05):
    """An iron fire escape down a front, with a ladder for the last of it."""
    mat = "Iron"
    for k, z in enumerate(levels):
        for q in span(0, out, .21):
            p.box(mat, x0, x1, y - q - .03, y - q + .03, z - .05, z, 0)
        for q in (x0, x1):
            p.box(mat, q - .04, q + .04, y - out, y, z - .12, z, 0)
            p.tube(mat, [(q, y - .02, z - .8), (q, y - out + .1, z - .1)], .035, 4)
        for h in (.5, 1.0):
            p.tube(mat, [(x0, y, z + h), (x0, y - out, z + h)], .03, 4), p.tube(mat, [(x1, y, z + h), (x1, y - out, z + h)], .03, 4), p.tube(mat, [(x0, y - out, z + h), (x1, y - out, z + h)], .03, 4)
        for q in span(x0, x1, .3):
            p.box(mat, q - .018, q + .018, y - out - .018, y - out + .018, z, z + 1.0, 0)
        if k + 1 < len(levels):                                          # the stair up to the next
            a, b = (x0 + .5, x1 - .5) if k % 2 else (x1 - .5, x0 + .5)
            top = levels[k + 1]
            for o in (.45, .85):
                beam(p, mat, (a, y - o, z), (b, y - o, top), .035, .13)
            n = 11
            for i in range(1, n):
                u, w = a + (b - a) * i / n, z + (top - z) * i / n
                p.box(mat, u - .1, u + .1, y - .85, y - .45, w - .02, w + .02, 0)
            p.tube(mat, [(a, y - .87, z + .8), (b, y - .87, top + .8)], .025, 4)
    ladder(p, mat, x0 + .55, y - out + .12, levels[0] - 1.7, levels[0] + 1.0, .4)


# --- towers --------------------------------------------------------------------------

def crestings(p, mat, f, a, b, z, n, high=1.2, w=.34):
    """A row of fluted ornaments along the top of a wall."""
    for i in range(n):
        u = a + (b - a) * (i + .5) / n
        for k, (q, h) in enumerate(((w, high * .6), (w * .55, high))):
            x0, y0, _ = f(u - q, -.1, 0)
            x1, y1, _ = f(u + q, .12 + .07 * k, 0)
            p.box(mat, *sorted((x0, x1)), *sorted((y0, y1)), z - .2, z + h, .02, seg=1)


def m_tower_deco(c):
    p = Part(c, "Tower")
    lot, r, wall = Lot(p), random.Random(11), "Limestone"
    p.box("Granite", -12.05, 12.05, -9.55, 9.55, -.8, .5, .03, seg=1)
    blocks = [(11.6, -9.1, 9.1, 23.5), (9.2, -9.1, 7.4, 41.0), (6.2, -9.3, 5.2, 56.0), (4.8, -8.2, 4.0, 61.5)]     # one upon another, each smaller
    for x, y0, y1, z in blocks:
        p.box(wall, -x, x, y0, y1, 0, z, 0)
        p.box("TarBoard", -x + .2, x - .2, y0 + .2, y1 - .2, z, z + .06, 0)
    style = dict(wall=wall, pier=.62, sill=1.25, deep=.4, r=r, frame="Iron", crest=.9)
    low = 7.5
    was = low
    for k, (x, y0, y1, z) in enumerate(blocks):
        n = round((z - was) / 3.3)
        d, mid = (y1 - y0) / 2, (y0 + y1) / 2
        for f, half in ((Side("e", x, mid), d), (Side("w", -x, mid), d), (Side("n", y1), x)):
            facade(lot, f, -half, half, was, z, round(half * 2 / 2.05), n, **style)
            crestings(p, wall, f, -half, half, z, round(half * 2 / 2.05), 1.1)
        inner = blocks[k + 1][0] if k < 2 else 0                            # the front of each shows on either side of the next
        f = Side("s", y0)
        if inner:
            for s in (-1, 1):
                a, b = sorted((s * (inner + .05), s * x))
                facade(lot, f, a, b, low, z, max(1, round((b - a) / 1.9)), round((z - low) / 3.3), **style)
                crestings(p, wall, f, a, b, z, max(1, round((b - a) / 1.3)), 1.1)
        else:
            facade(lot, f, -x, x, 12.2 if k == 2 else was, z, round(x * 2 / 2.05), round((z - (12.2 if k == 2 else was)) / 3.3), **style)
            crestings(p, wall, f, -x, x, z, round(x * 2 / 2.05), 1.6)
        was = z
    # the crown: fluted, stepped, and lit behind its tall openings
    for x, y, z0, z1 in ((3.7, 3.7, 61.5, 65.2), (2.7, 2.7, 65.2, 68.0), (1.6, 1.6, 68.0, 70.0)):
        p.box(wall, -x, x, -2.1 - y, -2.1 + y, z0, z1, 0)
        n = round(x * 2 / .95)
        for f in (Side("e", x, -2.1), Side("w", -x, -2.1), Side("n", -2.1 + y), Side("s", -2.1 - y)):
            facade(lot, f, -x, x, z0, z1, n, 1, wall, .42, .5, .22, r, frame="FairGold", crest=.5, lit=1.0)
            crestings(p, "FairGold", f, -x, x, z1, n, .7, .2)
    p.lathe("FairGold", (0, -2.1, 70.0), [(1.1, 0), (1.1, .3), (.75, .5), (.6, 1.1), (.35, 1.3), (.2, 2.0), (.09, 2.2), (.05, 4.6), (0, 4.7)], "z", 12)
    p.ball("LampRed", (0, -2.1, 74.75), .12, sub=1)
    # the ground floor: shops under bronze, and a tall way in
    for f, half in ((Side("e", 11.6), 9.0), (Side("w", -11.6), 9.0), (Side("n", 9.1), 11.5)):
        shops(lot, f, -half, half, 6, 4.6, "Bronze", r)
    for s in (-1, 1):
        a, b = sorted((s * 4.4, s * 11.5))
        shops(lot, Side("s", 9.3 * -1), a, b, 3, 4.6, "Bronze", r, door=1)
        p.box(wall, a, b, -9.3, -9.0, 4.6, 7.0, 0), p.box("FairGold", a, b, -9.42, -9.28, 5.3, 6.1, 0)
        for i in range(12):
            x = a + (b - a) * (i + .5) / 12
            p.prism("Bronze", [(x - .22, 5.35), (x, 6.05), (x + .22, 5.35)], -9.46, -9.4, "y")
    for i, (w, h, o) in enumerate(((4.3, 11.6, .2), (3.6, 10.6, .0), (2.9, 9.6, -.2))):       # the stepped frame round the door
        for s in (-1, 1):
            p.box(wall, *sorted((s * w, s * (w - .72))), -9.6 - o, -9.2, 0, h, .02, seg=1)
        p.box(wall, -w, w, -9.6 - o, -9.2, h, h + .9, .02, seg=1)
    p.box("FairGold", -2.2, 2.2, -9.4, -9.2, 0, 9.6, 0)
    f = Side("s", -9.4)
    for i in range(7):
        x = -1.9 + i * 3.8 / 6
        lot.block("Bronze", f, x - .06, x + .06, 0, .12, 2.9, 9.5)
    for i in range(6):
        for k in range(5):
            x, z = -1.58 + i * 3.8 / 6, 3.3 + k * 1.25
            lot.pane(LIT, f, x - .22, x + .22, z, z + .95, .03)
    for x in (-1.35, 0, 1.35):
        lot.pane(LIT, f, x - .55, x + .55, .1, 2.45, .05)
        for q in (x - .6, x - .03, x + .54):
            lot.block("Bronze", f, q, q + .06, .03, .12, 0, 2.5)
    p.box("Bronze", -3.4, 3.4, -11.5, -9.3, 2.65, 3.0, .03, seg=1), p.box("FairGold", -3.5, 3.5, -11.6, -9.3, 2.98, 3.08, .02, seg=1)
    for x in span(-3.0, 3.0, .6):
        p.cyl("Lamp", (x, -11.0, 2.64), .11, .03, seg=8)
    words(p, "FairGold", "CALDER TOWER", (0, -11.62, 2.86), .24)
    lot.done()
    p.done()


def m_tower_black(c):
    p = Part(c, "Tower")
    lot, r, wall = Lot(p), random.Random(5), "BlackBrick"
    p.box("Granite", -7.55, 7.55, -8.05, 8.05, -.8, .5, .03, seg=1)
    blocks = [(7.3, -7.7, 7.7, 30.0), (5.9, -7.0, 6.4, 39.0), (4.5, -5.7, 5.0, 44.0)]
    was = 6.4
    for k, (x, y0, y1, z) in enumerate(blocks):
        p.box(wall, -x, x, y0, y1, 0, z, 0), p.box("TarBoard", -x + .2, x - .2, y0 + .2, y1 - .2, z, z + .06, 0)
        d, mid = (y1 - y0) / 2, (y0 + y1) / 2
        for f, half in ((Side("e", x, mid), d), (Side("w", -x, mid), d), (Side("n", y1), x), (Side("s", y0), x)):
            n = round(half * 2 / 2.1)
            facade(lot, f, -half, half, was, z, n, round((z - was) / 3.35), wall, .85, 1.35, .32, r, back=.22, frame="Iron")
            for i in range(n + 1):                                            # gilded pinnacles on the piers
                u = -half + 2 * half * i / n
                u = min(max(u, -half + .3), half - .3)
                for w, a, b in ((.34, -1.5, .5), (.2, .5, 1.5)):
                    q, s = f(u - w, -.25, 0), f(u + w, .45, 0)
                    p.box("Gilt", *sorted((q[0], s[0])), *sorted((q[1], s[1])), z + a, z + b, .02, seg=1)
            lot.block("Gilt", f, -half, half, 0, .42, z - .55, z - .1)
        was = z
    for x, y, z0, z1 in ((3.1, 3.5, 44, 47.2), (2.0, 2.3, 47.2, 49.4)):
        p.box(wall, -x, x, -.35 - y, -.35 + y, z0, z1, 0)
        for s in (-1, 1):
            for t in (-1, 1):
                p.box("Gilt", *sorted((s * (x - .5), s * (x + .15))), *sorted((-.35 + t * (y - .5), -.35 + t * (y + .15))), z0, z1 + .9, .03, seg=1)
                p.prism("Gilt", [(s * (x - .17) - .3, z1 + .9), (s * (x - .17) + .3, z1 + .9), (s * (x - .17), z1 + 1.9)], *sorted((-.35 + t * (y - .45), -.35 + t * (y + .1))), "y")
        for f, half in ((Side("e", x, -.35), y), (Side("w", -x, -.35), y), (Side("n", -.35 + y), x), (Side("s", -.35 - y), x)):
            lot.block("Gilt", f, -half, half, 0, .14, z1 - .4, z1 + .15)
            lot.pane(LIT, f, -.55, .55, z0 + .4, z1 - .7, .03), lot.block("Gilt", f, -.05, .05, 0, .08, z0 + .4, z1 - .7)
    p.lathe("Gilt", (0, -.35, 49.4), [(1.5, 0), (1.4, .4), (.7, 1.2), (.25, 1.9), (.06, 3.2), (0, 3.3)], "z", 8, 20)
    for f, half in ((Side("e", 7.3), 7.6), (Side("w", -7.3), 7.6), (Side("n", 7.7), 7.2), (Side("s", -7.7), 7.2)):
        front = f.way == "s"
        shops(lot, f, -half, half, 5, 4.4, "Bronze", r, door=2 if front else None)
        lot.block("Granite", f, -half - .1, half + .1, 0, .3, 4.45, 6.4)
        for i in range(6):
            u = -half + 2 * half * i / 5
            u = min(max(u, -half + .35), half - .35)
            lot.block("Granite", f, u - .4, u + .4, 0, .38, 0, 6.4)
        lot.block("Gilt", f, -half - .1, half + .1, .3, .42, 6.1, 6.35)
    words(p, "Gilt", "ONYX BUILDING", (0, -8.02, 5.3), .62)
    lot.done()
    p.done()


def column(p, mat, x, y, z0, z1, r):
    h = z1 - z0
    p.box(mat, x - r * 1.35, x + r * 1.35, y - r * 1.35, y + r * 1.35, z0, z0 + .25, 0)
    p.lathe(mat, (x, y, z0 + .25), [(r * 1.25, 0), (r * 1.25, .12), (r, .25), (r * .97, h * .35), (r * .84, h - 1.05), (r * .95, h - .95), (r * .9, h - .85), (r * 1.25, h - .5)], "z", 16, 30)
    p.box(mat, x - r * 1.35, x + r * 1.35, y - r * 1.35, y + r * 1.35, z1 - .27, z1, 0)


def m_office_block(c):
    p = Part(c, "Offices")
    lot, r, wall = Lot(p), random.Random(21), "PaleTerracotta"
    X, Y, top = 8.1, 8.1, 31.2
    p.box("Granite", -8.5, 8.5, -8.5, 8.5, -.8, .45, .03, seg=1)
    p.box(wall, -X, X, -Y + .9, Y, 0, 8.6, 0), p.box(wall, -X, X, -Y, Y, 7.4, top, 0)
    moulding(p, wall, X, -Y, Y, 7.4, ((.15, 0, .3), (.1, .3, 1.0), (.3, 1.0, 1.2), (.45, 1.2, 1.4)))
    for f in (Side("e", X), Side("w", -X), Side("n", Y), Side("s", -Y)):
        facade(lot, f, -8.1, 8.1, 9.0, 28.0, 7, 6, wall, .8, 1.15, .32, r, back=.18, trim=None)
        facade(lot, f, -8.1, 8.1, 28.0, top, 14, 1, wall, .36, 1.0, .25, r)
        lot.block(wall, f, -8.1, 8.1, 0, .5, 27.7, 28.0)
        if f.way != "s":
            facade(lot, f, -8.1, 8.1, 0, 7.4, 5, 1, wall, 1.1, 1.3, .35, r, back=.3, frame="Bronze", lit=1)
    moulding(p, wall, X, -Y, Y, top, ((.25, 0, .5), (.6, .5, .9), (1.15, .9, 1.35), (1.3, 1.35, 1.6)))
    for s in (-1, 1):
        for q in span(-8.0, 8.0, .8):                                        # the blocks under the cornice
            p.box(wall, q - .17, q + .17, *sorted((s * 8.1, s * 9.1)), top + .5, top + .9, 0), p.box(wall, *sorted((s * 8.1, s * 9.1)), q - .17, q + .17, top + .5, top + .9, 0)
    roof(p, X, -Y, Y, top + 1.6, wall, wall, .8, 3)
    f = Side("s", -Y + .9)
    for i in range(5):                                                     # the bank
        u = -6.2 + i * 3.1
        lot.pane(LIT, f, u - .95, u + .95, .5 if i == 2 else 1.5, 6.6, .03)
        for q in ((u - .95, u - .85), (u + .85, u + .95), (u - .05, u + .05)):
            lot.block("Bronze", f, *q, 0, .14, .5 if i == 2 else 1.5, 6.6)
        for z in (2.9, 4.7, 6.5):
            lot.block("Bronze", f, u - .95, u + .95, 0, .14, z, z + .12)
    for x in (-7.75, -4.65, -1.55, 1.55, 4.65, 7.75):
        column(p, wall, x, -7.85, .45, 7.4, .5)
    p.box("Granite", -2.6, 2.6, -9.3, -8.4, -.4, .22, 0), p.box("Granite", -2.2, 2.2, -8.9, -8.4, .2, .44, 0)
    words(p, "Bronze", "MERIDIAN SAVINGS BANK", (0, -8.22, 8.05), .48)
    lot.done()
    p.done()


# --- where people live -----------------------------------------------------------------

def walkup(c, wall, trim, top_paint, floors, blind, front, name, seed, tanks=(), escape_at=(-2.45, 2.45), flag="PaperCream"):
    p = Part(c, "House")
    lot, r = Lot(p), random.Random(seed)
    X, Y, shop, h = 5.2, 7.2, 4.3, 3.35
    top = shop + floors * h
    p.box("Flag", -5.3, 5.3, -7.4, 7.4, -.8, .12, 0)
    p.box(wall, -X, X, -Y, Y, 0, top, 0)
    f = Side("s", -Y)
    style = dict(wall=wall, pier=1.45, sill=1.3, deep=.26, back=.26, r=r, trim=trim)
    for s in (f, Side("n", Y)):
        facade(lot, s, -X, X, shop, top - .25, 4, floors, **style)
        lot.block(wall, s, -X, X, 0, .26, top - .25, top + .1)
    for s in (Side("e", X), Side("w", -X)):                                     # a light well's worth of windows in the sides
        for k in range(floors):
            for u in (-1.2, 1.2):
                z = shop + k * h
                lot.pane(LIT if r.random() < .35 else DARK, s, u - .4, u + .4, z + 1.3, z + 2.9, .02), lot.block(trim, s, u - .5, u + .5, 0, .1, z + 1.18, z + 1.3)
                lot.pane("White", s, u - .4, u + .4, z + 2.07, z + 2.13, .03)
    lot.block(wall, Side("n", Y), -X, X, 0, .26, 0, shop)
    shops(lot, Side("s", -Y - .1), -X + .25, 2.4, 3, 3.2, front, r, door=1)
    d = Side("s", -Y - .1)                                                      # and the door to the flats
    lot.block(trim, d, 2.55, 4.95, 0, .2, 0, 3.2), lot.pane(LIT, d, 3.15, 4.35, 2.35, 2.95, .22), lot.pane("Teak", d, 3.15, 4.35, .15, 2.3, .22), lot.pane(LIT, d, 3.35, 4.15, 1.15, 2.1, .23)
    p.box(trim, 3.0, 4.5, -8.1, -7.3, 0, .25, 0)
    p.box(front, -X - .05, X + .05, -Y - .45, -Y, 3.2, 4.15, .03, seg=1), p.box(trim, -X - .1, X + .1, -Y - .55, -Y, 4.15, 4.3, .02, seg=1)
    words(p, flag, name, (-1.25, -Y - .46, 3.68), .5 if len(name) < 14 else .4)
    if blind:
        awning(p, blind, -X + .2, 2.45, -Y - .4, 3.25)
    cornice(p, top_paint, X + .1, -Y - .2, top, 1.05, 1.35)
    roof(p, X, -Y, Y, top + .1, wall, "Flag", .75, seed)
    escape(p, escape_at[0], escape_at[1], -Y - .26, [shop + k * h + 1.1 for k in range(floors)])
    for x, y in tanks:
        tank(p, x, y, top + .1)
    for x in (-X + .9,):
        p.box(wall, x - .5, x + .5, 3.4, 4.4, top, top + 2.3, 0), p.box("Flag", x - .58, x + .58, 3.32, 4.48, top + 2.3, top + 2.42, 0)
    lot.done()
    p.done()


def m_walkup_red(c):
    walkup(c, "Brick", "Stone", "IronPaint", 5, "BarnRed", "DoorPaint", "MORELLO GROCERY", 3, [(-1.6, -2.4)])


def m_walkup_tan(c):
    walkup(c, "TanBrick", "Terracotta", "VanBrown", 4, "AwningBlue", "BoatBlue", "FINEMAN'S DELI", 8, escape_at=(-.1, 4.9))


def m_walkup_brown(c):
    walkup(c, "BrownBrick", "Limestone", "Black", 5, None, "Black", "LUCKY STAR LAUNDRY", 14, [(1.4, -3.2)], escape_at=(-4.9, .1), flag="FairGold")


def m_corner_hotel(c):
    p = Part(c, "Hotel")
    lot, r, wall = Lot(p), random.Random(31), "TanBrick"
    X, Y, top = 7.1, 7.1, 25.0
    p.box("Granite", -7.5, 7.5, -7.5, 7.5, -.8, .3, 0), p.box(wall, -X, X, -Y, Y, 0, top, 0)
    for f in (Side("s", -Y), Side("n", Y), Side("e", X), Side("w", -X)):
        facade(lot, f, -X, X, 5.0, 21.6, 6, 5, wall, 1.25, 1.25, .28, r, back=.28, trim="Limestone", lit=.55)
        facade(lot, f, -X, X, 21.6, top, 6, 1, "Limestone", 1.1, 1.25, .28, r, back=.28, lit=.55)
        lot.block("Limestone", f, -X - .1, X + .1, 0, .42, 21.3, 21.6)
        shops(lot, f, -X + .1, X - .1, 5, 4.0, "Bronze", r, door=2 if f.way == "s" else None)
        lot.block("Limestone", f, -X - .1, X + .1, 0, .4, 4.0, 5.0)
    moulding(p, "Limestone", X, -Y, Y, top, ((.25, 0, .4), (.55, .4, .7), (.8, .7, 1.0)))
    roof(p, X, -Y, Y, top + 1.0, wall, "Limestone", .9, 9)
    p.box("BarnRed", -1.5, 1.5, -10.4, -7.3, 2.95, 3.3, .04, seg=1)                       # the awning out to the kerb
    for s in (-1, 1):
        p.cyl("Brass", (s * 1.35, -10.2, 1.5), .06, 3.0, seg=8), p.box("PaperCream", *sorted((s * 1.5, s * 1.53)), -10.4, -7.3, 2.95, 3.05, 0)
    words(p, "PaperCream", "ALDERTON", (0, -10.43, 3.12), .24)
    words(p, "Bronze", "HOTEL ALDERTON", (0, -7.53, 4.5), .5)
    x = -5.9                                                                  # the sign, which is read from along the street
    p.box("HullBlue", x - .25, x + .25, -9.9, -7.75, 7.2, 19.4, .05, seg=1)
    for z in (8.2, 13.2, 18.4):
        p.box("Iron", x - .06, x + .06, -7.8, -7.0, z - .06, z + .06, 0)
    for s in (-1, 1):
        q = x + s * .27
        down(p, "NeonGold", "HOTEL", q, -8.82, 18.2, 1.45, 2.3, s * PI / 2)
        for a, b in (((-9.75, 7.35), (-9.75, 19.25)), ((-7.9, 7.35), (-7.9, 19.25)), ((-9.75, 19.25), (-7.9, 19.25)), ((-9.75, 7.35), (-7.9, 7.35))):
            p.tube("NeonGold", [(q, *a), (q, *b)], .05, 5)
    lot.done()
    p.done()


def m_picture_palace(c):
    p = Part(c, "Palace")
    lot, r, wall = Lot(p), random.Random(2), "Limestone"
    Y = -7.0
    p.box("Granite", -7.9, 7.9, -7.4, 8.4, -.8, .15, 0)
    p.box("BrownBrick", -7.6, 7.6, -5.4, 8.3, 0, 13.5, 0), roof(p, 7.6, -5.4, 8.3, 13.4, "BrownBrick", "Flag", .5, 12)
    # the front, higher in the middle, with fluted piers
    p.box(wall, -7.8, 7.8, Y + .9, -5.3, 3.6, 14.2, 0), p.box(wall, -4.6, 4.6, Y + .6, -5.3, 7.0, 16.0, 0), p.box(wall, -2.4, 2.4, Y + .3, -5.3, 7.0, 17.0, 0)
    p.box(wall, -7.8, 7.8, Y, -5.3, 3.6, 7.2, 0)
    for s in (-1, 1):
        p.box(wall, *sorted((s * 7.8, s * 6.1)), Y, -5.3, 0, 3.7, 0)
        for x, z in ((7.4, 14.9), (6.6, 14.9), (5.8, 14.9), (4.9, 14.9), (4.2, 16.7), (3.4, 16.7), (2.6, 16.7)):
            p.cyl(wall, (s * x, Y + (.8 if x > 4.6 else .5), 7.2 + (z - 7.2) / 2), .3, z - 7.2, seg=12)
        for x0, x1, y in ((4.95, 5.55, Y + .9), (6.05, 6.35, Y + .9), (2.95, 3.1, Y + .6), (3.7, 3.9, Y + .6)):
            lot.pane(LIT, Side("s", y), *sorted((s * x0, s * x1)), 8.2, 13.2, .02)
        p.box("BoatBlue", *sorted((s * 7.0, s * 6.3)), Y - .05, Y, .5, 3.2, 0), p.box("LampSoft", *sorted((s * 6.95, s * 6.35)), Y - .08, Y - .04, .75, 2.9, 0)    # posters
        p.box("Red", *sorted((s * 6.85, s * 6.45)), Y - .1, Y - .07, 1.4, 2.6, 0)
    p.box("FairGold", -2.5, 2.5, Y + .2, -5.3, 16.2, 16.5, 0)
    # the lobby, set back, with its doors and the ticket office
    p.box("Red", -6.1, 6.1, -5.55, -5.3, 0, 3.6, 0), p.box("Flag", -6.1, 6.1, Y - .3, -5.4, 0, .16, 0)
    f = Side("s", -5.55)
    for x in (-4.6, -2.3, 2.3, 4.6):
        for s in (-1, 1):
            a, b = sorted((x + s * .03, x + s * .85))
            lot.block("Brass", f, a, b, 0, .08, .16, 2.9), lot.pane(LIT, f, a + .1, b - .1, .6, 2.75, .09)
    lot.pane(LIT, f, -1.05, 1.05, .16, 3.0, .02)
    for q in (-1.15, 1.05):
        lot.block("Brass", f, q, q + .1, 0, .12, .16, 3.1)
    lot.block("Brass", f, -1.15, 1.15, 0, .12, 3.0, 3.1)
    p.lathe("Brass", (-3.45, -6.5, .16), [(.62, 0), (.62, .95), (.66, 1.0), (.58, 1.02), (.58, 1.03)], "z", 8, 20), p.cyl(LIT, (-3.45, -6.5, 1.75), .54, 1.2, seg=8), p.lathe("FairGold", (-3.45, -6.5, 2.35), [(.7, 0), (.7, .18), (.3, .45), (0, .5)], "z", 8, 20)
    # the marquee
    o = [(-6.9, Y), (-6.0, Y - 3.5), (6.0, Y - 3.5), (6.9, Y)]
    grow = lambda k: [(x * (1 + k / 6.5), y - (k if y < Y else 0)) for x, y in o]
    p.prism("Red", grow(0), 4.1, 7.0, "z"), p.prism("FairGold", grow(.14), 4.0, 4.35, "z"), p.prism("FairGold", grow(.14), 6.65, 7.0, "z")
    p.prism("PaperCream", grow(-.25), 3.92, 4.02, "z")
    faces = [((0, Y - 3.5), 0.0, 5.85), ((-6.45, Y - 1.75), -math.atan2(3.5, .9), 1.6), ((6.45, Y - 1.75), math.atan2(3.5, .9), 1.6)]
    for k, ((x, y), turn, half) in enumerate(faces):
        m = Matrix.Translation((x, y, 0)) @ Matrix.Rotation(turn, 4, "Z")
        n = len(p.bm.verts)
        p.box("SignWhite", -half, half, -.05, .02, 4.45, 6.55, 0)
        for z in (5.1, 5.75):
            p.box("Iron", -half, half, -.07, -.04, z - .015, z + .015, 0)
        p.bm.verts.ensure_lookup_table()
        for v in p.bm.verts[n:]:
            v.co = m @ v.co
        for z, s in ((6.14, "NOW SHOWING" if not k else "TONITE"), (5.42, "THE LAST TRAM HOME" if not k else "AT EIGHT"), (4.77, "MARIAN VALE   REX HALLORAN" if not k else "COOL")):
            words(p, "Black", s, m @ Vector((0, -.08, z)), .4 if z > 6 or k else .5 if z > 5 else .34, turn)
    # the sign above it
    p.box("Red", -.35, .35, Y - 2.5, Y + .3, 7.9, 18.6, .06, seg=1)
    p.prism("FairGold", [(Y - 2.6, 18.5), (Y + .3, 18.5), (Y + .3, 18.9), (Y - .4, 19.7), (Y - 1.1, 20.3), (Y - 1.8, 19.7), (Y - 2.6, 18.9)], -.28, .28)
    p.box("FairGold", -.42, .42, Y - 2.6, Y + .3, 7.5, 7.95, .04, seg=1)
    for s in (-1, 1):
        down(p, "NeonGold", "LUMINA", s * .37, Y - 1.15, 17.5, 1.15, 1.72, s * PI / 2)
    lot.done()
    p.done()
    # bulbs by turns: along the top and bottom of the marquee, under it, and up the edge of the sign
    sets = [Part(c, "Bulbs0"), Part(c, "Bulbs1")]
    at = []
    edge = grow(.16)
    for z in (4.18, 6.83):
        for a, b in zip(edge, edge[1:]):
            n = round(math.dist(a, b) / .42)
            at += [(a[0] + (b[0] - a[0]) * (i + .5) / n, a[1] + (b[1] - a[1]) * (i + .5) / n, z) for i in range(n)]
    for j, y in enumerate((Y - 3.0, Y - 2.2, Y - 1.4, Y - .6)):
        at += [(-5.4 + i * .9, y, 3.9) for i in range(13)] + ([(6.2, y, 3.9)] if j % 2 else [])
    for s in (-.2, .2):
        at += [(s, Y - 2.52, 8.2 + i * .45) for i in range(23)]
    for i, q in enumerate(at):
        sets[i % 2].ball("Lamp", q, .085, sub=1)
    for q in sets:
        q.done()
    for k, s in enumerate((-1, 1)):                                          # hinged at the sides of the way in
        d = Part(c, f"Door{k}", (s * 1.04, -5.62, .16))
        a, b = sorted((0, -s * 1.02))
        d.box("Brass", a, b, -.05, .03, 0, .45, 0), d.box("Brass", a, b, -.05, .03, 2.65, 2.82, 0)
        for q in (a, b - .12):
            d.box("Brass", q, q + .12, -.05, .03, 0, 2.82, 0)
        d.box(LIT, a + .1, b - .1, -.02, .0, .45, 2.66, 0), d.tube("Steel", [(-s * .2, -.1, 1.2), (-s * .85, -.1, 1.2)], .03, 5)
        d.done()


# --- along the pavement ----------------------------------------------------------------

def ring(x, y, r, n=7):
    """A rectangle with round corners, from above."""
    out = []
    for k, (sx, sy) in enumerate(((1, 1), (-1, 1), (-1, -1), (1, -1))):
        out += [(sx * (x - r) + r * math.cos(PI / 2 * k + a), sy * (y - r) + r * math.sin(PI / 2 * k + a)) for a in span(0, PI / 2, PI / 2 / n)]
    return out


def m_diner(c):
    p = Part(c, "Diner")
    put = lambda mat, g, z0, z1: p.prism(mat, ring(6.35 + g, 2.6 + g, 1.5 + g), z0, z1, "z")
    put("Brick", -.1, -.8, .5)
    for k in range(7):                                             # ribbed steel below the windows
        put("Stainless", .0 if k % 2 else .05, .5 + k * .14, .64 + k * .14)
    put("PillarRed", .07, 1.48, 1.62), put(LIT, -.04, 1.62, 2.72), put("PillarRed", .07, 2.72, 2.86)
    for k in range(4):
        put("Stainless", .0 if k % 2 else .06, 2.86 + k * .1, 2.96 + k * .1)
    for g, a, b in ((.16, 3.26, 3.38), (-.15, 3.38, 3.55), (-.6, 3.55, 3.7), (-1.2, 3.7, 3.8)):
        put("RoofGrey" if g < 0 else "Stainless", g, a, b)
    for s in (-1, 1):
        for x in span(-4.8, 4.8, 1.2):
            if s > 0 or abs(x) > .9:
                p.box("Stainless", x - .07, x + .07, *sorted((s * 2.52, s * 2.64)), 1.6, 2.74, 0)
        for x in (-4.8, 4.8):                                       # round the ends
            for y in (-1.1, 0, 1.1):
                p.box("Stainless", *sorted((s * 6.27, s * 6.4)), y - .06, y + .06, 1.6, 2.74, 0)
    for k in range(8):                                              # the counter inside, as a row of hanging lamps in the windows
        x = -4.9 + k * 1.4
        if abs(x) > 1:
            p.ball("Lamp", (x, -2.6, 2.45), .09, sub=1)
    p.box("Stainless", -1.0, 1.0, -3.0, -2.4, .3, 3.3, .08, seg=1), p.box(LIT, -.5, .5, -3.03, -2.98, .55, 2.5, 0), p.box("Stainless", -.04, .04, -3.06, -3.0, .5, 2.5, 0)
    for k in range(3):
        p.box("Stone", -1.1 + k * .0, 1.1, -3.9 + k * .3, -2.5, -.2, .14 + k * .14, .01, seg=1)
    for s in (-1, 1):
        rail(p, "Steel", [(s * 1.05, -3.8, .12), (s * 1.05, -3.05, .42)], .9, .75)
    p.box("PillarRed", -2.9, 2.9, -2.35, -2.15, 3.5, 4.5, .08, seg=1)
    words(p, "NeonGold", "STARLIGHT DINER", (0, -2.36, 4.0), .5)
    for s in (-1, 1):
        p.cyl("Steel", (s * 3.6, .8, 3.95), .16, .5, seg=10), p.cyl("Steel", (s * 3.6, .8, 4.2), .26, .1, seg=10)
        words(p, "PillarRed", "EAT" if s < 0 else "COFFEE", (s * 3.6, -2.66, 1.0), .36)
    p.done()


def m_newsstand(c):
    p = Part(c, "Stand")
    r = random.Random(6)
    p.box("DoorPaint", -1.55, 1.55, -.55, .9, 0, .95, .02, seg=1), p.box("DoorPaint", -1.55, 1.55, .55, .9, .9, 2.45, .02, seg=1)
    for s in (-1, 1):
        p.box("DoorPaint", *sorted((s * 1.55, s * 1.45)), -.3, .9, .9, 2.45, .01, seg=1)
    p.box(LIT, -1.44, 1.44, .5, .55, 1.0, 2.35, 0)
    p.prism("DoorPaint", [(1.0, 2.45), (-1.0, 2.35), (-1.0, 2.48), (1.0, 2.66)], -1.7, 1.7)
    p.box("PaperCream", -1.6, 1.6, -1.04, -.99, 2.2, 2.62, 0), words(p, "HullBlue", "NEWS  CIGARS", (0, -1.05, 2.41), .24)
    inks = ("PaperCream", "White", "BoatBlue", "WashYellow", "BarnRed", "AwningBlue", "WashBlue")
    for z in (.18, .55):                                            # papers in racks, and magazines behind
        for k in range(9):
            p.box(r.choice(inks), -1.42 + k * .32, -1.16 + k * .32, -.62, -.56, z, z + .32, 0)
    for k in range(6):
        p.box("PaperCream", -1.35 + k * .47, -1.0 + k * .47, -.45, -.05, .95, .98 + r.uniform(.05, .22), 0)
    for z in (1.15, 1.55, 1.95):
        for k in range(10):
            p.box(r.choice(inks), -1.38 + k * .28, -1.16 + k * .28, .44, .5, z, z + .3, 0)
    p.done()
    q = person(c, "Seller", (.5, .2, 0), "CoatTan", "CoatGrey", "cap")
    q.obj.rotation_euler = (0, 0, -PI / 2)
    q.done()


def parasol(p, x, y, z, r, rise, paints, n=8):
    """A big umbrella with its panels by turns."""
    p.tube("Steel", [(x, y, z - 1.9), (x, y, z + rise + .08)], .04, 6)
    for k in range(n):
        a, b = TAU * k / n, TAU * (k + 1) / n
        mid = (a + b) / 2
        t = bmesh.new()
        pts = [(x, y, z + rise)] + [(x + r * .6 * math.cos(q), y + r * .6 * math.sin(q), z + rise * .62) for q in (a, b)] + [(x + r * math.cos(q), y + r * math.sin(q), z) for q in (a, b)] + [(x + r * .99 * math.cos(q), y + r * .99 * math.sin(q), z - .2) for q in (a, b)]
        v = [t.verts.new(q) for q in pts]
        for q in ((0, 1, 2), (1, 3, 4, 2), (3, 5, 6, 4)):
            t.faces.new([v[i] for i in q])
        for q in ((0, 2, 1), (1, 2, 4, 3), (3, 4, 6, 5)):                   # and from below
            w = [t.verts.new((pts[i][0], pts[i][1], pts[i][2] - .015)) for i in q]
            t.faces.new(w)
        t.normal_update()
        p.take(t, paints[k % len(paints)], False)


def m_hotdog_cart(c):
    p = Part(c, "Cart")
    p.box("Stainless", -.85, .85, -.42, .42, .5, 1.15, .04, seg=1), p.box("Stainless", -.9, .9, -.47, .47, 1.15, 1.22, .02, seg=1)
    p.box("PaperCream", -.8, .8, -.44, -.42, .58, 1.08, 0), words(p, "HullBlue", "HOT DOGS", (0, -.45, .83), .25)
    p.box("Stainless", -.8, -.1, -.3, .3, 1.22, 1.4, .04, seg=1)
    for k in range(5):
        p.tube("Terracotta", [(-.02 + k * .1, -.25, 1.26), (-.02 + k * .1, .1, 1.26)], .035, 5)
    for k, m in enumerate(("PillarRed", "FlowerYellow", "PaperCream")):
        p.cyl(m, (.58 + k * .1, .22, 1.34), .04, .24, seg=7)
    for s in (-1, 1):
        road_wheel(p, .35, s * .5, .38)
    p.tube("Steel", [(-.6, 0, .5), (-.6, 0, .03)], .05, 6)
    p.tube("Steel", [(-.85, -.35, 1.0), (-1.15, -.35, 1.05), (-1.15, .35, 1.05), (-.85, .35, 1.0)], .03, 5)
    parasol(p, .1, 0, 2.35, 1.15, .42, ("HullBlue", "PaleYellow"))
    p.done()


def m_fire_hydrant(c):
    p = Part(c, "Hydrant")
    p.lathe("PillarRed", (0, 0, 0), [(.17, 0), (.17, .05), (.11, .07), (.11, .58), (.15, .6), (.15, .66), (.12, .7), (.07, .8), (.035, .82), (.035, .88), (0, .88)], "z", 14)
    for s in (-1, 1):
        p.cyl("Steel", (s * .14, 0, .46), .05, .1, "x", seg=10)
    p.cyl("Steel", (0, -.15, .44), .07, .12, "y", seg=10)
    p.done()


def m_street_light(c):
    p = Part(c, "Light")
    p.lathe("IronPaint", (0, 0, 0), [(.3, 0), (.3, .5), (.22, .6), (.2, 1.1), (.13, 1.25), (.11, 4.0), (.075, 8.2), (.06, 8.3)], "z", 10, 30)
    arc = [(0, -1.25 + 1.25 * math.cos(a), 8.2 + 1.2 * math.sin(a)) for a in span(0, PI / 2, PI / 14)] + [(0, -2.4, 9.36)]
    p.tube("IronPaint", arc, .055, 7), p.tube("IronPaint", [(0, 0, 7.4), (0, -.75, 9.1)], .03, 5)
    p.lathe("IronPaint", (0, -2.55, 9.18), [(.34, -.05), (.34, 0), (.24, .14), (.08, .22), (0, .24)], "z", 14), p.ball("Lamp", (0, -2.55, 9.12), .25, (1, 1, .7), 2)
    p.done()


def m_subway_entrance(c):
    """The stairs go down towards -X in a well which needs a hole in the pavement: x from -2.5 to 2.5, and y from -1.05 to 1.05."""
    p = Part(c, "Entrance")
    L, W, deep = 2.5, 1.05, 3.9
    for s in (-1, 1):
        p.box("Porcelain", -L, L, *sorted((s * W, s * (W + .08))), -deep, .02, 0)
        p.box("DoorPaint", -L, L, *sorted((s * W, s * (W - .03))), -1.0, -.86, 0)
        p.box("Granite", -L - .2, L, *sorted((s * W, s * (W + .25))), -.25, .2, .02, seg=1)
        p.tube("Steel", [(L - .1, s * .95, .85), (-L + .5, s * .95, -2.55)], .03, 5)
    p.box("Groove", -L - .05, -L, -W, W, -deep, .02, 0), p.box("Granite", -L - .2, -L, -W - .25, W + .25, -.25, .2, .02, seg=1)
    n = 15
    for k in range(n):
        x, z = L - .05 - k * .3, -.24 * k
        p.box("Flag", x - .32, x, -W, W, z - .5, z, 0), p.box("SafetyYellow" if k == 0 else "Groove", x - .32, x - .28, -W, W, z - .01, z + .008, 0)
    rows = [[(L, -W - .12), (-L - .1, -W - .12)], [(-L - .1, -W - .12), (-L - .1, W + .12)], [(-L - .1, W + .12), (L, W + .12)]]
    for a, b in rows:                                                     # the green railings
        for z in (.42, 1.25):
            p.tube("IronPaint", [(*a, z), (*b, z)], .045, 6)
        m = round(math.dist(a, b) / .2)
        for i in range(m + 1):
            x, y = a[0] + (b[0] - a[0]) * i / m, a[1] + (b[1] - a[1]) * i / m
            big = i % 6 == 0
            p.box("IronPaint", *(q + d * (.05 if big else .018) for q, d in ((x, -1), (x, 1), (y, -1), (y, 1))), .18, 1.4 if big else 1.25, 0)
    for s in (-1, 1):                                                      # a globe on either side of the top step
        x, y = L - .02, s * (W + .12)
        p.lathe("IronPaint", (x, y, .15), [(.16, 0), (.16, .25), (.08, .4), (.07, 2.3), (.14, 2.45), (.14, 2.55)], "z", 10), p.ball("Porcelain", (x, y, 2.93), .26, sub=2), p.ball("Lamp", (x, y, 2.96), .262, (1, 1, .9), 2)
    for s in (-1, 1):
        y = s * (W + .18)
        p.box("HullBlue", -1.2, 1.2, *sorted((y, y + s * .06)), .62, 1.16, 0)
        words(p, "White", "SUBWAY", (0, y + s * .065, .89), .32, 0 if s < 0 else PI)
    p.box("HullBlue", -L - .24, -L - .16, -.95, .95, .62, 1.16, 0), words(p, "White", "SUBWAY", (-L - .25, 0, .89), .28, -PI / 2)
    p.done()


def m_yellow_cab(c):
    p = Part(c, "Cab")
    paint, W = "CabYellow", .98
    low = [(-2.62, .5), (-2.66, .95), (-2.5, 1.14), (-1.5, 1.2), (1.05, 1.2), (2.3, 1.1), (2.58, .98), (2.6, .5), (2.3, .36), (-2.3, .36)]
    p.prism(paint, low, -W, W, "y", .1)
    t = bmesh.new()                                               # the roof and its posts, narrower at the top
    a = [(-1.72, .9, 1.15), (1.1, .9, 1.15), (.62, .72, 1.78), (-1.3, .72, 1.8)]
    v = [[t.verts.new((x, s * y, z)) for x, y, z in a] for s in (-1, 1)]
    for q in v:
        t.faces.new(q)
    for i in range(4):
        t.faces.new((v[0][i], v[0][(i + 1) % 4], v[1][(i + 1) % 4], v[1][i]))
    bmesh.ops.recalc_face_normals(t, faces=t.faces)
    bmesh.ops.bevel(t, geom=t.edges[:], offset=.11, segments=3, profile=.5, affect="EDGES")
    p.take(t, paint, True, False, 50)
    lean = .18 / .63
    for s in (-1, 1):
        y = lambda z, o=.012: s * (.9 - (z - 1.15) * lean + o)
        for x0, x1, x2, x3 in ((-1.25, -.42, -.42, -1.08), (-.32, .78, .52, -.32)):        # the side windows
            q = [(x0, y(1.27), 1.27), (x1, y(1.27), 1.27), (x2, y(1.66), 1.66), (x3, y(1.66), 1.66)]
            t = bmesh.new()
            t.faces.new([t.verts.new(k) for k in (q if s < 0 else q[::-1])])
            p.take(t, DARK, False)
        for i in range(36):                                          # the chequered band
            x = -2.3 + i * .125
            p.box("Black", x, x + .125, *sorted((s * (W - .02), s * (W + .012))), *((1.0, 1.06) if i % 2 else (.94, 1.0)), 0)
        words(p, "Black", "TAXI", (.1, s * (W + .015), .72), .2, 0 if s < 0 else PI)
        for x in (-1.65, 1.62):
            o = [(x + .52 * math.cos(q), .36 + .5 * math.sin(q)) for q in span(0, PI, .3)]
            p.prism("Black", o, *sorted((s * (W - .25), s * (W + .01))), "y")
            road_wheel(p, x, s * .9, .37)
        p.cyl("Steel", (2.57, s * .7, .9), .19, .1, "x", seg=14), p.cyl("Lamp", (2.63, s * .7, .9), .145, .03, "x", seg=14), p.cyl("LampRed", (-2.67, s * .78, .88), .1, .05, "x", seg=10)
        p.box("Steel", -.55, -.48, *sorted((s * (W - .01), s * (W + .03))), 1.1, 1.13, 0), p.box("Steel", .62, .69, *sorted((s * (W - .01), s * (W + .03))), 1.1, 1.13, 0)
        for x in (-1.16, -.37, .82):
            p.box("Groove", x - .012, x + .012, *sorted((s * (W - .03), s * (W + .004))), .46, 1.18, 0)
    for x0, x1, d in ((.645, 1.03, 1), (-1.335, -1.66, -1)):                     # before and behind
        t = bmesh.new()
        q = [(x1 + d * .02, -.74, 1.26), (x1 + d * .02, .74, 1.26), (x0 + d * .05, .6, 1.69), (x0 + d * .05, -.6, 1.69)]
        t.faces.new([t.verts.new(k) for k in (q if d > 0 else q[::-1])])
        p.take(t, DARK, False)
    p.box("Steel", 2.58, 2.64, -.48, .48, .62, .95, .02, seg=1)
    for z in (.69, .77, .85):
        p.box("Black", 2.64, 2.65, -.44, .44, z, z + .035, 0)
    for x in (2.7, -2.74):
        p.box("Steel", x - .06, x + .06, -1.0, 1.0, .44, .58, .03)
    p.box("Lamp", -.5, -.26, -.28, .28, 1.79, 1.95, .03, seg=1), words(p, "Black", "TAXI", (-.255, 0, 1.87), .1, PI / 2)
    p.done()


def m_window_cradle(c):
    """Hung against a wall, whose face is at y = 0; the ropes go up out of sight."""
    p = Part(c, "Cradle")
    p.box("WoodGrey", -1.6, 1.6, -.95, -.12, -.06, .04, 0), p.box("Steel", -1.6, 1.6, -.97, -.93, -.05, .22, 0)
    rail(p, "Steel", [(-1.6, -.12, .04), (-1.6, -.95, .04), (1.6, -.95, .04), (1.6, -.12, .04)], 1.0, .8)
    for s in (-1, 1):
        p.tube("Steel", [(s * 1.5, -.9, 1.04), (s * 1.5, -.5, 1.7), (s * 1.5, -.14, 1.04)], .035, 5), p.cyl("Steel", (s * 1.5, -.5, 1.75), .1, .1, "x", seg=10)
        for o in (-.05, .05):
            p.tube("Rope", [(s * 1.5, -.5 + o, 1.75), (s * 1.5, -.5 + o, 9.0)], .018, 4)
        p.cyl("Stainless", (s * .1, -.72, .16), .11, .24, seg=10)
    p.done()
    for k, s in enumerate((-1, 1)):
        q = person(c, f"Cleaner{k}", (s * .8, -.55, .04), ("CoatNavy", "CoatTan")[k], "CoatGrey", "cap")
        q.obj.rotation_euler = (0, 0, PI / 2)
        q.done()
