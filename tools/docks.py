"""The container dock: the ship, the cranes, the boxes and everything that carries them, all as they are today. Read by build_models.py,
which builds and exports them with all the rest. What moves is in parts or models of its own; `dockers.gd` works them. A box is 40 ft
long and 9 ft 6 in high: 14.0 by 2.8 by 3.33."""
import math

import bmesh
from mathutils import Matrix, Vector

from __main__ import PI, TAU, Part, buffers, frame, hull, span, wheelset
from people import person

LONG, WIDE, HIGH = 14.0, 2.8, 3.33
HALF, W = LONG / 2, WIDE / 2


def beam(p, mat, a, b, w, h=None, up=(0, 0, 1)):
    """A box girder from one place to another."""
    a, b, h = Vector(a), Vector(b), h or w
    d = b - a
    x = d.normalized()
    y = Vector(up).cross(x)
    y = (y if y.length > .01 else Vector((0, 1, 0))).normalized()
    t = bmesh.new()
    bmesh.ops.create_cube(t, size=1)
    m = Matrix((x * d.length, y * w, x.cross(y) * h)).transposed().to_4x4()
    t.transform(Matrix.Translation((a + b) / 2) @ m)
    p.take(t, mat, False)


def rail(p, mat, pts, h=.95, posts=1.2, r=.028):
    """Handrails along a walkway: two bars, and a post every so often."""
    for a, b in zip(pts, pts[1:]):
        for z in (h, h * .52):
            p.tube(mat, [(a[0], a[1], a[2] + z), (b[0], b[1], b[2] + z)], r, 4)
        n = max(1, round(math.dist(a, b) / posts))
        for k in range(n + 1):
            q = [a[i] + (b[i] - a[i]) * k / n for i in range(3)]
            p.tube(mat, [q, (q[0], q[1], q[2] + h)], r, 4)


def ladder(p, mat, x, y, z0, z1, w=.4, along="x", r=.03):
    d = (w / 2, 0) if along == "x" else (0, w / 2)
    for s in (-1, 1):
        p.tube(mat, [(x + s * d[0], y + s * d[1], z0), (x + s * d[0], y + s * d[1], z1)], r, 4)
    for z in span(z0 + .2, z1 - .1, .36):
        p.tube(mat, [(x - d[0], y - d[1], z), (x + d[0], y + d[1], z)], r * .8, 4)


def tyre(p, x, y, r=.52, w=.34, hub="White"):
    """A wheel standing on the ground, y being the middle of its tread."""
    p.lathe("Rubber", (x, y, r), [(r * .58, -w / 2), (r * .93, -w / 2), (r, -w * .36), (r, w * .36), (r * .93, w / 2), (r * .58, w / 2)], "y", 24)
    p.lathe(hub, (x, y, r), [(0, -w * .3), (r * .2, -w * .32), (r * .5, -w * .1), (r * .6, -w * .34), (r * .6, w * .34), (r * .5, w * .1), (r * .2, w * .32), (0, w * .3)], "y", 18)


def wasp(p, x0, x1, y, z0, z1, s, n=6):
    """Slanting stripes of black and yellow."""
    p.box("SafetyYellow", x0, x1, *sorted((y, y + s * .012)), z0, z1, 0)
    w = (x1 - x0) / n
    for k in range(n):
        a = x0 + w * k
        p.prism("Black", [(a, z0), (a + w * .5, z0), (a + w * .95, z1), (a + w * .45, z1)], *sorted((y + s * .012, y + s * .018)), "y")


# --- boxes ------------------------------------------------------------------------

LINES = [("BoxBlue", "PELORUS", "White"), ("BoxRust", "CORMORANT", "White"), ("BoxWhite", "HALCYON", "BoxBlue"), ("BoxOrange", "TIDEWAY", "White"), ("BoxTeal", "NORTHMERE", "White"), ("BoxGrey", "KESTREL", "BoxOrange")]


def ribs(p, mat, a, b, z0, z1, y, s, n, deep=.085, axis="x"):
    """A wall of pressed steel, from a to b: n ridges, standing out to y."""
    t = bmesh.new()
    w = (b - a) / n
    line = []
    for k in range(n):
        x = a + w * k
        line += [(x, y - s * deep), (x + w * .28, y - s * deep), (x + w * .46, y), (x + w * .82, y)]
    line.append((b, y - s * deep))
    rows = [[t.verts.new((u, v, z) if axis == "x" else (v, u, z)) for u, v in line] for z in (z0, z1)]
    for i in range(len(line) - 1):
        f = t.faces.new((rows[0][i], rows[0][i + 1], rows[1][i + 1], rows[1][i]))
        f.normal_update()
        out = f.normal.y if axis == "x" else f.normal.x
        if out * s < 0:
            f.normal_flip()
    p.take(t, mat, False)


def box(p, line, at=(0, 0, 0), doors=True, words=True):
    """A container, standing on `at`. Its doors are at -X."""
    mat, name, ink = LINES[line]
    p.curves = 1
    n = len(p.bm.verts)
    for s in (-1, 1):
        for x in (-HALF, HALF):
            p.box(mat, *sorted((x, x - math.copysign(.2, x))), *sorted((s * W, s * (W - .18))), 0, HIGH, 0)
            for z in (0, HIGH - .15):                          # the corner castings that everything takes hold of
                p.box("Iron", *sorted((x * 1.001, x - math.copysign(.24, x))), *sorted((s * (W + .006), s * (W - .2))), z - .004, z + .154, 0)
        p.box(mat, -HALF, HALF, *sorted((s * W, s * (W - .09))), 0, .2, 0)
        p.box(mat, -HALF, HALF, *sorted((s * W, s * (W - .09))), HIGH - .12, HIGH, 0)
        ribs(p, mat, -HALF + .2, HALF - .2, .2, HIGH - .12, s * (W - .012), s, 24)
        if words:
            p.text(ink, name, (0, s * (W + .004), 1.9), 1.05, s)
    p.box(mat, -HALF + .02, HALF - .02, -W + .02, W - .02, HIGH - .06, HIGH - .02, 0)
    for k in range(13):
        x = -HALF + .6 + k * (LONG - 1.2) / 12
        p.box(mat, x - .14, x + .14, -W + .2, W - .2, HIGH - .03, HIGH + .005, 0)
    p.box("Iron", -HALF + .05, HALF - .05, -W + .1, W - .1, .05, .1, 0)
    for x in (HALF,) if not doors else (HALF, -HALF):
        p.box(mat, *sorted((x, x - math.copysign(.09, x))), -W, W, 0, .2, 0), p.box(mat, *sorted((x, x - math.copysign(.09, x))), -W, W, HIGH - .12, HIGH, 0)
    ribs(p, mat, -W + .18, W - .18, .2, HIGH - .12, HALF - .012, 1, 7, axis="y")
    if doors:
        for s in (-1, 1):
            leaf(p, mat, -HALF, s, 0)
    if at != (0, 0, 0):
        p.bm.verts.ensure_lookup_table()
        for v in p.bm.verts[n:]:
            v.co += Vector(at)


def leaf(p, mat, x, s, y0):
    """One door of a pair, with its two locking bars. y0 is where it is hinged, if that is not the middle of the box."""
    a, b = sorted((s * .02 + y0, s * (W - .16) + y0))
    p.box(mat, x, x + .1, a, b, .2, HIGH - .12, 0)
    for z in (.5, 1.3, 2.1):
        p.box(mat, x - .025, x + .02, a + .08, b - .08, z, z + .5, 0)
    for y in (a + .3, b - .3):
        p.tube("Steel", [(x - .07, y, .12), (x - .07, y, HIGH - .06)], .035, 5)
        for z in (.3, 1.1, 2.2, 3.0):
            p.box("Steel", x - .09, x, y - .07, y + .07, z - .04, z + .04, 0)
        p.tube("Steel", [(x - .1, y, 1.0), (x - .1, y - s * .32, 1.0)], .03, 4)


def a_box(k):
    def make(c):
        p = Part(c, "Box")
        box(p, k)
        p.done()
    return make


for _k in range(len(LINES)):
    globals()[f"m_box{_k}"] = a_box(_k)


def m_box_stack(c):
    """Three of them in a yard, one on top of two."""
    p = Part(c, "Boxes")
    box(p, 1, (0, 1.5, 0)), box(p, 2, (.05, -1.5, 0)), box(p, 0, (-.04, -1.48, HIGH))
    p.done()


# --- the ship -----------------------------------------------------------------------

def m_container_ship(c):
    """A feeder of the sort that goes round the smaller ports: after photographs of 1000 TEU ships, and here shorter and narrower. The bridge is
    right aft, the boxes stand on the hatches in front of it, with lashing bridges between, and a free-fall lifeboat hangs over the stern."""
    L, B = 66.0, 9.2
    p = Part(c, "Ship")
    deck = hull(p, "HullBlue", L, B, -2.6, 4.7, 1.5, .55, 4.6, 7.0, "DeckGreen")
    hull(p, "HullRed", L + .05, B + .06, -2.6, .55, 0, .2, 2.6, 7.0, "HullRed")
    p.ball("HullRed", (L + .5, 0, -1.7), 1.5, (2.3, .8, .8), 2)                 # the bulb at the foot of the bow
    z = deck(0)
    for s in (-1, 1):
        p.text("White", "NORTHMERE  LINE", (-2, s * (B + .03), 2.75), 2.1, s)
        rail(p, "White", [(-46, s * (B - .2), 4.75), (44, s * (B - .2), 4.75)], 1.0, 2.6, .035)
    # the hatches, each with its coaming, and the lashing bridges in the gaps
    for k in range(6):
        x = -38.0 + 15.3 * k
        p.box("DeckGreen", x - 7.1, x + 7.1, -8.5, 8.5, z - .05, z + 1.0, .03)
        p.box("HatchGrey", x - 7.15, x + 7.15, -8.6, 8.6, z + .75, z + 1.05, .03)
        for g in (x - 7.65, x + 7.65) if k == 0 else (x + 7.65,):
            for y in span(-8.7, 8.7, 2.9):
                p.box("White", g - .12, g + .12, y - .09, y + .09, z, z + 5.4, 0)
            for h in (z + 2.3, z + 4.7):
                p.box("HatchGrey", g - .32, g + .32, -8.8, 8.8, h, h + .1, 0)
                p.tube("White", [(g, -8.8, h + .7), (g, 8.8, h + .7)], .03, 4)
    # the accommodation: five decks of cabins and the bridge over them, whose wings reach out to the sides of the ship
    x0, x1 = -57.5, -48.0
    for k in range(5):
        a, d = z + k * 2.45, .12 * k
        p.box("ShipWhite", x0 + d, x1, -7.6 + d, 7.6 - d, a, a + 2.45, .04)
        p.box("HatchGrey", x0 - .9 + d, x1 + .5, -8.1 + d, 8.1 - d, a + 2.38, a + 2.5, .02)
        rail(p, "ShipWhite", [(x1 + .45, -8.0 + d, a + 2.5), (x1 + .45, 8.0 - d, a + 2.5)], .9, 1.6, .025)
        for y in span(-6.0, 6.0, 1.5):
            p.box("Interior", x1 - .01, x1 + .03, y - .3, y + .3, a + 1.05, a + 1.7, .01)
        for s in (-1, 1):
            for x in span(x0 + 1.6, x1 - 1.4, 1.9):
                p.box("Interior", x - .3, x + .3, *sorted((s * (7.58 - d), s * (7.63 - d))), a + 1.05, a + 1.7, .01)
            rail(p, "ShipWhite", [(x0 + .2, s * (8.0 - d), a + 2.5), (x1 + .45, s * (8.0 - d), a + 2.5)], .9, 1.6, .025)
            beam(p, "ShipWhite", (x0 - .1, s * (6.6 - k % 2 * 1.9), a), (x0 - .6, s * (4.7 + k % 2 * 1.9), a + 2.45), .5, .07)      # stairs up the back
    top = z + 12.3
    p.prism("ShipWhite", [(-4.9, top), (4.9, top), (5.6, top + 1.1), (-5.6, top + 1.1)], x0 + 3.0, x1 + .5, "x")
    p.box("ShipWhite", x0 + 3.0, x1 + .5, -5.6, 5.6, top + 1.1, top + 1.25, .02)
    p.box("Interior", x0 + 3.1, x1 + .58, -5.45, 5.45, top + 1.25, top + 2.25, .02)
    for y in span(-5.5, 5.5, 1.1):
        p.box("ShipWhite", x0 + 3.05, x1 + .62, y - .07, y + .07, top + 1.2, top + 2.3, 0)
    for s in (-1, 1):
        p.box("ShipWhite", x1 - 3.0, x1 + .4, *sorted((s * 5.5, s * 9.3)), top + .1, top + 1.15, .03)
        p.box("HatchGrey", x1 - 3.1, x1 + .5, *sorted((s * 5.5, s * 9.4)), top, top + .12, .02)
        p.cyl("Lamp", (x1 + .2, s * 9.25, top + 1.3), .13, .2, seg=10)
    p.box("ShipWhite", x0 + 2.7, x1 + .9, -5.9, 5.9, top + 2.25, top + 2.45, .04)
    m = top + 2.45
    rail(p, "ShipWhite", [(x0 + 2.8, -5.7, m), (x1 + .7, -5.7, m), (x1 + .7, 5.7, m), (x0 + 2.8, 5.7, m), (x0 + 2.8, -5.7, m)], .8, 1.4, .025)
    for y in (-.7, .7):
        beam(p, "ShipWhite", (-53.2, y, m), (-52.2, y * .3, m + 5.4), .2)
    p.box("ShipWhite", -52.9, -51.3, -.25, .25, m + 3.0, m + 3.15, 0), p.box("ShipWhite", -52.3, -52.1, -1.9, 1.9, m + 4.6, m + 4.72, 0)
    for s in (-1, 1):
        p.tube("ShipWhite", [(-52.2, s * 1.8, m + 4.6), (-52.2, s * 1.8, m + 6.0)], .03, 4)
        p.ball("ShipWhite", (-54.3, s * 3.4, m + .9), .6, sub=2), p.cyl("ShipWhite", (-54.3, s * 3.4, m + .25), .3, .5)
    p.cyl("Lamp", (-52.2, 0, m + 5.5), .12, .25, seg=10)
    # the funnel, and the lifeboat on its slide
    fx = -61.5
    p.prism("HullBlue", [(fx - 1.9, 2.2), (fx + 1.9, 2.2), (fx + 1.9, -2.2), (fx - 1.9, -2.2)], deck(-.93), z + 15.2, "z", .3)
    p.prism("White", [(fx - 1.92, 2.22), (fx + 1.92, 2.22), (fx + 1.92, -2.22), (fx - 1.92, -2.22)], z + 11.2, z + 13.4, "z", .3)
    for s in (-1, 1):
        p.text("HullBlue", "N", (fx, s * 2.24, z + 12.3), 1.5, s)
    for q in ((-.8, -.8), (-.8, .8), (.7, 0)):
        p.lathe("Black", (fx + q[0], q[1], z + 15.1), [(.42, 0), (.42, 1.5), (.33, 1.5), (.33, .5), (0, .5)], "z", 14)
    y = 4.6
    for s in (-.9, .9):
        beam(p, "ShipWhite", (-60.5, y + s, z + 5.6), (-66.3, y + s, z + 2.6), .22)
        beam(p, "ShipWhite", (-60.5, y + s, z), (-60.5, y + s, z + 5.6), .22), beam(p, "ShipWhite", (-65.2, y + s, z), (-65.2, y + s, z + 3.2), .22)
    p.ball("FloatOrange", (-63.2, y, z + 5.2), 1.0, (3.1, 1.15, .95), 3)
    p.box("FloatOrange", -61.9, -60.9, y - .55, y + .55, z + 5.6, z + 6.5, .15)
    p.box("Interior", -61.95, -61.86, y - .4, y + .4, z + 6.05, z + 6.35, .01)
    # winches, hatches and the anchor gear up in the bow, and a mast
    for x in (48.5, 51.5):
        for s in (-1, 1):
            p.cyl("HatchGrey", (x, s * 2.4, deck(.75) + .75), .6, 1.7, "y", seg=16), p.box("DeckGreen", x - .8, x + .8, s * 2.4 - 1.1, s * 2.4 + 1.1, deck(.75), deck(.75) + .4, .03)
    for x, y in ((46.8, 7.0), (54.5, 4.2), (59, 2.2), (-62.5, 6.3), (-64.5, 5.6)):
        for s in (-1, 1):
            for d in (-.35, .35):
                p.cyl("Black", (x + d, s * y, deck(x / 66) + .35), .2, .8, seg=10)
    p.tube("ShipWhite", [(55.5, 0, deck(.84)), (55.5, 0, 13.5)], .2, 8), p.box("ShipWhite", 55.1, 56.0, -.8, .8, 11.0, 11.12, 0), p.cyl("Lamp", (55.8, 0, 12.2), .13, .25, seg=10)
    p.prism("ShipWhite", [(46.9, z), (47.4, z + 3.2), (47.55, z + 3.2), (47.4, z)], -7.4, 7.4, "y")                 # the breakwater, to keep seas off the boxes
    for s in (-1, 1):
        p.cyl("Iron", (58.5, s * 3.9, 3.2), .55, .3, "y", seg=14)
        p.tube("Iron", [(58.5, s * 4.1, 3.2), (58.6, s * 4.35, 1.9), (57.9, s * 4.3, 1.7)], .15, 6), p.tube("Iron", [(58.6, s * 4.35, 1.9), (59.4, s * 4.2, 1.9)], .15, 6)
    p.done()
    q = Part(c, "Radar", (-51.6, 0, m + 3.45))
    q.box("ShipWhite", -.12, .12, -1.25, 1.25, -.1, .14, .03), q.cyl("HatchGrey", (0, 0, -.2), .16, .3, seg=10)
    q.done()


def m_tug(c):
    """A harbour tug that can push any way it likes, after photographs of Damen's: a tall wheelhouse with glass all round, twin funnels, old tyres
    along its sides, and two water cannon for fires."""
    p = Part(c, "Boat")
    deck = hull(p, "HullRed", 11.0, 4.3, -1.6, 1.9, 1.7, .5, 1.0, 3.6, "DeckGreen", "Rubber")
    for s in (-1, 1):                               # rubber all round, and tyres hung on it
        for k in range(8):
            t = -.72 + k * .2
            b = 4.3 * ((1 - max(t, 0) ** 3.6) ** .75 if t > 0 else 1 - .42 * abs(t) ** 3)
            p.lathe("Rubber", (t * 11, s * (b + .14), 1.25 + .6 * max(t, 0)), [(.34, -.16), (.58, -.16), (.66, 0), (.58, .16), (.34, .16), (.34, -.16)], "y", 18)
    p.ball("Rubber", (11.1, 0, 2.9), .95, (.8, 2.0, .9), 2)
    z = deck(-.1)
    p.prism("ShipWhite", [(-3.6, 2.5), (4.2, 2.5), (5.6, 1.5), (5.6, -1.5), (4.2, -2.5), (-3.6, -2.5)], z, z + 2.3, "z", .05)
    for s in (-1, 1):
        for x in (-2.2, -.6, 1.0, 2.6):
            p.cyl("Steel", (x, s * 2.51, z + 1.35), .3, .05, "y", seg=18), p.cyl("Interior", (x, s * 2.52, z + 1.35), .23, .06, "y", seg=18)
        p.lathe("HullBlue", (-2.6, s * 1.9, z + 2.3), [(.5, 0), (.44, 3.2), (.34, 3.2), (.34, 2.6), (0, 2.6)], "z", 20), p.lathe("White", (-2.6, s * 1.9, z + 4.1), [(.475, 0), (.46, .6)], "z", 20)
        rail(p, "ShipWhite", [(-3.5, s * 2.45, z + 2.3), (4.1, s * 2.45, z + 2.3), (5.5, s * 1.45, z + 2.3)], .85, 1.2, .025)
    ring = [(2.0 * math.cos(TAU * (k + .5) / 8) + 1.2, 2.0 * math.sin(TAU * (k + .5) / 8)) for k in range(8)]
    grow = lambda f: [(1.2 + (x - 1.2) * f, y * f) for x, y in ring]
    h = z + 2.3
    p.prism("ShipWhite", grow(.86), h, h + 1.9, "z", .03)
    p.prism("ShipWhite", grow(1.0), h + 1.9, h + 2.7, "z", .03), p.prism("Interior", grow(1.02), h + 2.7, h + 3.75, "z"), p.prism("ShipWhite", grow(1.14), h + 3.75, h + 3.95, "z", .03)
    for x, y in grow(1.05):
        p.box("ShipWhite", x - .07, x + .07, y - .07, y + .07, h + 2.7, h + 3.8, 0)
    p.tube("ShipWhite", [(.9, 0, h + 3.9), (.7, 0, h + 7.4)], .1, 8), p.box("ShipWhite", .55, .95, -1.1, 1.1, h + 5.9, h + 6.0, 0)
    for k in range(3):
        p.cyl("Lamp", (.95, 0, h + 4.9 + k * .8), .1, .2, seg=10)
    p.cyl("HatchGrey", (7.4, 0, deck(.65) + .75), .7, 2.2, "y", seg=18), p.box("DeckGreen", 6.5, 8.3, -1.4, 1.4, deck(.65), deck(.65) + .4, .03)        # the winch
    p.cyl("HatchGrey", (-5.6, 0, deck(-.5) + .7), .65, 1.9, "y", seg=18), p.box("DeckGreen", -6.4, -4.8, -1.3, 1.3, deck(-.5), deck(-.5) + .4, .03)
    for s in (-1, 1):
        p.text("White", "STOUTHEART", (-1.2, s * 2.54, z + .5), .5, s)
    p.done()
    for k, s in enumerate((-1, 1)):                 # the cannon
        q = Part(c, f"Cannon{k}", (2.9, s * 1.9, h + .55))
        q.cyl("PillarRed", (0, 0, -.3), .16, .6, seg=12), q.lathe("PillarRed", (0, 0, .05), [(.2, -.25), (.2, .1), (.13, .25), (.1, 1.3), (.14, 1.32), (.14, 1.45), (0, 1.45)], "x", 14)
        q.done()


# --- the cranes ------------------------------------------------------------------------

def bogies(p, mat, x, y, n=4):
    """The wheels a big crane goes along on: pairs on rocking beams."""
    for k in range(n):
        u = x + (k - (n - 1) / 2) * .95
        p.cyl("Steel", (u, y, .36), .36, .3, "y", seg=20), p.cyl("Black", (u, y, .36), .12, .5, "y", seg=10)
    for d in (-.95, .95):
        p.prism(mat, [(x + d - .8, .5), (x + d + .8, .5), (x + d + .35, 1.05), (x + d - .35, 1.05)], y - .34, y + .34, "y")
    p.prism(mat, [(x - 1.5, 1.0), (x + 1.5, 1.0), (x + .6, 1.7), (x - .6, 1.7)], y - .3, y + .3, "y")
    wasp(p, x - 1.4, x + 1.4, y + .3, 1.02, 1.28, 1), wasp(p, x - 1.4, x + 1.4, y - .3, 1.02, 1.28, -1)
    p.cyl("LampRed", (x + 1.6, y, 1.25), .1, .16, seg=8)


def m_quay_crane(c):
    """A ship-to-shore crane, after photographs of the Chinese and German ones at ports everywhere: a portal wide enough to pass a box lengthways
    between its legs, a boom out over the ship, stays down from a tall frame, and a house for the machinery at the back. The trolley and cab run
    along the boom. The water is towards -Y; the rails are 14 apart."""
    M, G, X, TOP = "CraneBlue", 7.0, 8.45, 23.5
    p = Part(c, "Crane")
    for y in (-G, G):
        for x in (-X, X):
            bogies(p, M, x, y)
            beam(p, M, (x, y, 1.6), (x, y, TOP + .2), 1.05, 1.25)
        beam(p, M, (-X, y, 2.2), (X, y, 2.2), 1.0, 1.1)
    for x in (-X, X):                               # the portal, and the bracing above it
        beam(p, M, (x, -G, 10.2), (x, G, 10.2), .95, 1.2), beam(p, M, (x, -G, TOP - .4), (x, G, TOP - .4), .95, 1.1)
        p.tube(M, [(x, G - .4, 10.8), (x, -G + .4, TOP - .9)], .3, 8)
        for y in (-G, G):
            s = math.copysign(1, x)
            wasp(p, x - .52, x + .52, y - .632, 2.9, 4.6, -1, 3), wasp(p, x - .52, x + .52, y + .632, 2.9, 4.6, 1, 3)
    for y in (-G, G):
        beam(p, M, (-X, y, TOP + .5), (X, y, TOP + .5), 1.1, 1.5)
    # the boom: two girders, with the trolley between, tied at the ends and here and there
    OUT, BACK = -31.5, 15.5
    for x in (-2.3, 2.3):
        beam(p, M, (x, OUT, TOP + 2.0), (x, BACK, TOP + 2.0), .7, 1.5)
        p.box("Steel", x - .06, x + .06, OUT, BACK, TOP + 2.75, TOP + 2.83, 0)
        s = math.copysign(1, x)
        p.box("HatchGrey", *sorted((x + s * .35, x + s * 1.1)), OUT, BACK, TOP + 1.35, TOP + 1.42, 0)
        rail(p, "SafetyYellow", [(x + s * 1.08, OUT, TOP + 1.42), (x + s * 1.08, BACK, TOP + 1.42)], .95, 2.2, .03)
    for y in (OUT, -24.0, -12.5, 10.5, BACK):
        beam(p, M, (-2.3, y, TOP + 3.0), (2.3, y, TOP + 3.0), .5, .5)
    p.box("PillarRed", -2.7, 2.7, OUT - .2, OUT + .2, TOP + 1.5, TOP + 2.4, .03)
    p.cyl("LampRed", (0, OUT, TOP + 3.4), .16, .3, seg=10)
    # the frame over it and the stays
    AP = (-5.2, TOP + 15.5)
    for s in (-1, 1):
        beam(p, M, (s * X * .93, -G, TOP + 1.0), (s * 2.2, AP[0], AP[1]), .75, .9)
        beam(p, M, (s * X * .93, G, TOP + 1.0), (s * 2.2, AP[0] + .8, AP[1] - .6), .5, .6)
        for y in (-18.5, -29.0):
            beam(p, M, (s * 2.1, AP[0], AP[1]), (s * 2.3, y, TOP + 2.7), .16, .34)
        beam(p, M, (s * 2.1, AP[0], AP[1]), (s * 2.3, 13.5, TOP + 2.7), .2, .4)
        p.cyl("Black", (s * 1.1, AP[0], AP[1] + .7), .6, .3, "x", seg=18)
    beam(p, M, (-2.7, AP[0], AP[1]), (2.7, AP[0], AP[1]), .9, .9), beam(p, M, (-4.0, -5.9, TOP + 9.2), (4.0, -5.9, TOP + 9.2), .5, .5)
    p.box("HatchGrey", -3, 3, AP[0] - 1, AP[0] + 1, AP[1] + .44, AP[1] + .5, 0), rail(p, "SafetyYellow", [(-3, AP[0] - 1, AP[1] + .5), (3, AP[0] - 1, AP[1] + .5), (3, AP[0] + 1, AP[1] + .5), (-3, AP[0] + 1, AP[1] + .5), (-3, AP[0] - 1, AP[1] + .5)], .9, 1.5, .03)
    p.cyl("LampRed", (0, AP[0], AP[1] + 1.8), .14, .3, seg=10), p.tube("Steel", [(0, AP[0], AP[1]), (0, AP[0], AP[1] + 1.7)], .04, 5)
    # the machinery house
    p.box("ShipWhite", -3.5, 3.5, 3.6, 11.2, TOP + 3.3, TOP + 7.0, .06), p.box("HatchGrey", -3.7, 3.7, 3.4, 11.4, TOP + 7.0, TOP + 7.15, .03)
    for s in (-1, 1):
        for y in (5.0, 7.4, 9.8):
            for k in range(5):
                p.box("HatchGrey", *sorted((s * 3.5, s * 3.56)), y - .8, y + .8, TOP + 4.1 + k * .3, TOP + 4.25 + k * .3, 0)
    p.text("HullBlue", "SALTERNS", (0, 11.22, TOP + 5.2), 1.0, 1)
    # lifts and stairs up one leg, from landing to landing
    n = 8
    for k in range(n):
        a, b = 2.2 + k * (TOP - 1.0) / n, 2.2 + (k + 1) * (TOP - 1.0) / n
        y0, y1 = (G + 1.0, G + 3.4) if k % 2 else (G + 3.4, G + 1.0)
        beam(p, "HatchGrey", (X + .9, y0, a), (X + .9, y1, b), .6, .08)
        p.box("HatchGrey", X + .5, X + 1.4, *sorted((y1, y1 + (.8 if y1 > y0 else -.8))), b - .04, b + .04, 0)
        for d in (.55, 1.25):
            p.tube("SafetyYellow", [(X + d, y0, a + .9), (X + d, y1, b + .9)], .03, 4)
    for y in (G + .9, G + 4.2):
        p.box(M, X + .8, X + 1.0, y - .1, y + .1, 1.6, TOP + 1.5, 0)
    for s in (-1, 1):                               # floodlights under the boom
        for y in (-27, -16, -3, 9):
            p.box("Lamp", *sorted((s * 2.75, s * 3.15)), y - .25, y + .25, TOP + 1.1, TOP + 1.3, .02)
    p.done()
    trolley(c, TOP, 2.3)


def trolley(c, z, half):
    """What runs along the boom: a frame on four wheels, the sheaves, and the driver's cab hung under it, with a window in its floor."""
    p = Part(c, "Trolley", (0, 0, z))
    for y in (-1.5, 1.5):
        p.box("HatchGrey", -half - .1, half + .1, y - .2, y + .2, 2.95, 3.35, .02)
        for x in (-half, half):
            p.cyl("Steel", (x, y, 3.05), .26, .22, "x", seg=14)
    for x in (-1.3, 1.3):
        p.box("HatchGrey", x - .2, x + .2, -2.0, 4.2, 2.5, 2.95, .02)
        for y in (-.8, .8):
            p.cyl("Black", (x * 1.7, y, 2.6), .36, .16, "x", seg=16)
    p.box("SafetyYellow", -.5, .5, -1.0, 1.0, 3.3, 4.1, .05)
    for x in (-.9, .9):
        beam(p, "HatchGrey", (x, 3.6, 2.6), (x, 3.6, .3), .18)
    p.box("ShipWhite", -1.15, 1.15, 2.1, 4.5, .2, .4, .03), p.box("ShipWhite", -1.15, 1.15, 3.6, 4.5, -1.7, .3, .04), p.box("HatchGrey", -1.15, 1.15, 2.1, 4.5, -1.85, -1.7, .03)
    for x in (-1.1, 1.1):
        for y in (2.15, 3.55):
            p.box("ShipWhite", x - .06, x + .06, y - .06, y + .06, -1.75, .25, 0)
    p.box("Interior", -1.05, 1.05, 2.2, 3.6, -1.5, .15, .02)
    p.box("Lamp", -.6, -.3, 2.0, 2.15, -1.75, -1.6, .02), p.box("Lamp", .3, .6, 2.0, 2.15, -1.75, -1.6, .02)
    p.done()


def m_yard_crane(c):
    """The crane over the railway and the stacks, which goes along on rails 28 apart. After the Liebherr ones at Southampton and Gloucester: two
    girders, a stiff pair of legs at one end and a slimmer pair at the other. It stands with the track on the -Y side."""
    M, G, X, TOP = "SafetyYellow", 14.0, 8.2, 16.6
    p = Part(c, "Crane")
    for y in (-G, G):
        beam(p, M, (-X, y, 2.1), (X, y, 2.1), .95, 1.0)
        for x in (-X, X):
            bogies(p, M, x * .97, y)
            a, b = (1.15, .95) if y > 0 else (.75, .7)
            beam(p, M, (x * .97, y, 2.3), (math.copysign(3.3, x), y, TOP + .2), a, b)
        beam(p, M, (-4.6, y, TOP - 2.5), (4.6, y, TOP - 2.5), .6, .7), beam(p, M, (-3.3, y, TOP + .3), (3.3, y, TOP + .3), .9, .9)
    for x in (-3.3, 3.3):
        beam(p, M, (x, -G - 1.5, TOP + 1.7), (x, G + 1.5, TOP + 1.7), .8, 2.2)
        p.box("Steel", x - .06, x + .06, -G - 1.3, G + 1.3, TOP + 2.8, TOP + 2.88, 0)
        s = math.copysign(1, x)
        p.box("HatchGrey", *sorted((x + s * .4, x + s * 1.1)), -G - 1.5, G + 1.5, TOP + 2.1, TOP + 2.16, 0)
        rail(p, "ShipWhite", [(x + s * 1.08, -G - 1.5, TOP + 2.16), (x + s * 1.08, G + 1.5, TOP + 2.16)], .95, 2.2, .03)
    for y in (-G - 1.5, G + 1.5):
        beam(p, M, (-3.3, y, TOP + 1.7), (3.3, y, TOP + 1.7), .5, 1.2)
    p.box("ShipWhite", 3.9, 6.4, G - 3.6, G + .9, TOP + 2.2, TOP + 4.7, .05), p.box("HatchGrey", 3.8, 6.5, G - 3.8, G + 1.1, TOP + 4.7, TOP + 4.82, .03)
    beam(p, M, (3.5, G - 3, TOP + 1.5), (6.2, G - 3, TOP + 2.2), .3), beam(p, M, (3.5, G + .4, TOP + 1.5), (6.2, G + .4, TOP + 2.2), .3)
    for s in (-1, 1):
        ladder(p, "HatchGrey", 0, s * G, TOP - 2.3, TOP + .2, .5)
        for y in (-9, 0, 9):
            p.box("Lamp", *sorted((s * 3.75, s * 4.15)), y - .25, y + .25, TOP + .5, TOP + .7, .02)
    for a, b in ((2.6, 7.4), (7.4, 12.2), (12.2, TOP)):
        f = lambda z: X * .97 + (3.3 - X * .97) * (z - 2.3) / (TOP - 2.1)
        beam(p, "HatchGrey", (-f(a) - .2, G + 1.0, a), (-f(b) - .2, G + 1.0, b), .5, .08)
        for d in (.7, 1.3):
            p.tube("ShipWhite", [(-f(a) - .2, G + d, a + .9), (-f(b) - .2, G + d, b + .9)], .03, 4)
    p.done()
    trolley(c, TOP, 3.3)


def m_spreader(c):
    """What takes hold of a box: a yellow frame as long as the box, with a pin at each corner that turns in the casting. Its foot is at z = 0."""
    p = Part(c, "Spreader")
    for y in (-.42, .42):
        p.box("SafetyYellow", -HALF + .3, HALF - .3, y - .15, y + .15, .22, .62, .02)
    for s in (-1, 1):
        p.box("SafetyYellow", *sorted((s * HALF, s * (HALF - .42))), -W, W, .14, .6, .03)
        for y in (-W, W):
            p.box("Black", *sorted((s * HALF, s * (HALF - .3))), *sorted((y, y - math.copysign(.24, y))), -.02, .16, 0)
            p.prism("SafetyYellow", [(y, .5), (y + math.copysign(.14, y), .1), (y + math.copysign(.14, y), -.3), (y, -.1)], s * (HALF - .32) - .12, s * (HALF - .32) + .12, "x")
    p.box("PillarRed", -2.4, 2.4, -.85, .85, .6, 1.0, .04)                     # the headblock, where the ropes come down
    for x in (-1.9, 1.9):
        for y in (-.62, .62):
            p.cyl("Black", (x, y, 1.15), .3, .14, "x", seg=14)
    for s in (-1, 1):
        wasp(p, -2.3, 2.3, s * .85, .64, .96, s, 9)
    p.done()


def m_crane_rail(c):
    """Eight centimetres of the track a crane runs on, let into the concrete."""
    p = Part(c, "Rail")
    p.box("Flag", -4, 4, -.55, .55, -.3, .03, 0), p.box("Groove", -4, 4, -.2, .2, .03, .035, 0), p.box("Steel", -4, 4, -.07, .07, .0, .1, 0)
    p.done()


def m_quay_front(c):
    """Eight centimetres of a modern quay: a concrete edge with a steel lip, big rubber fenders, a bollard and a ladder. The water is towards -Y."""
    p = Part(c, "Wall")
    p.box("Concrete", -4, 4, 0, 2.6, -5.5, -.02, 0), p.box("Concrete", -4, 4, -.3, 1.0, -.9, .05, .03), p.box("SafetyYellow", -4, 4, -.32, -.02, .05, .075, 0)
    for z in (-1.3, -2.7):
        p.cyl("Rubber", (0, -.55, z), .55, 1.0, "y", seg=18)
    p.box("HatchGrey", -1.0, 1.0, -1.25, -1.05, -3.3, -.7, .05)
    p.lathe("Iron", (2.6, .75, .05), [(.42, 0), (.4, .08), (.24, .12), (.22, .5), (.42, .62), (.42, .78), (.2, .86), (0, .87)], "z", 18)
    ladder(p, "SafetyYellow", -2.7, -.38, -3.6, .1, .5)
    p.done()


# --- on wheels --------------------------------------------------------------------------

def m_dock_tractor(c):
    """A terminal tractor, after photographs of Terberg's and Kalmar's: a narrow cab on one side, hardly room in it for one, and a plate behind that lifts
    the front of a trailer. The pin of the trailer is over the origin."""
    p = Part(c, "Tractor")
    for s in (-1, 1):
        p.box("Black", -1.3, 4.0, *sorted((s * .55, s * .75)), .75, 1.05, .02)
        tyre(p, 3.1, s * 1.15), tyre(p, -.1, s * 1.18, .52, .5)
    p.box("ShipWhite", 1.9, 4.5, -1.4, 1.4, .55, 1.3, .06), p.box("Black", 4.42, 4.58, -1.4, 1.4, .4, .8, .04)
    for s in (-1, 1):
        p.box("Lamp", 4.5, 4.58, s * 1.1 - .18, s * 1.1 + .18, .95, 1.15, .01)
    p.box("ShipWhite", 2.1, 4.3, -1.35, .45, 1.3, 1.9, .05), p.box("Interior", 2.16, 4.24, -1.3, .4, 1.9, 2.85, .03)
    for x in (2.15, 4.24):
        for y in (-1.3, .4):
            p.box("ShipWhite", x - .07, x + .07, y - .07, y + .07, 1.85, 2.95, 0)
    p.box("ShipWhite", 2.0, 4.4, -1.42, .52, 2.9, 3.08, .05), p.cyl("FloatOrange", (3.0, -.45, 3.2), .12, .2, seg=12)
    p.box("HatchGrey", 2.3, 4.2, .6, 1.3, 1.3, 1.75, .04)
    p.cyl("Black", (1.75, 1.0, 2.0), .1, 1.9, seg=10), rail(p, "SafetyYellow", [(1.8, -1.2, 1.1), (1.8, .5, 1.1)], 1.0, .85, .03)
    p.box("Iron", -.7, .8, -.6, .6, 1.05, 1.28, .03)
    wasp(p, 2.0, 4.4, 1.4, .6, .8, 1, 7), wasp(p, 2.0, 4.4, -1.4, .6, .8, -1, 7)
    p.done()


def skeleton(p, x0, x1, mat="BoxTeal", z=1.3, axles=(1.6, 2.75)):
    for s in (-1, 1):
        p.box(mat, x0, x1, *sorted((s * .45, s * .62)), z, z + .3, .01)
    for x in (x0 + .2, (x0 + x1) / 2, x1 - .2):
        p.box(mat, x - .2, x + .2, -W, W, z + .12, z + .34, .01)
    for a in axles:
        p.cyl("Black", (x0 + a, 0, .52), .1, 2.0, "y", seg=8)
        for s in (-1, 1):
            tyre(p, x0 + a, s * 1.18, .52, .46, "HatchGrey")
    p.box("LampRed", x0 - .04, x0 + .02, -1.3, -.8, z + .05, z + .2, 0), p.box("LampRed", x0 - .04, x0 + .02, .8, 1.3, z + .05, z + .2, 0), p.box("Black", x0 - .02, x0 + .1, -1.3, 1.3, .5, .7, .02)


def m_dock_trailer(c):
    """Hangs from the tractor by the pin over the origin. A box stands on it with its middle at x = -5.9, 1.64 up."""
    p = Part(c, "Trailer")
    skeleton(p, -13.0, 1.1, "PillarRed")
    for s in (-1, 1):
        p.box("HatchGrey", -2.3, -2.1, s * .7 - .12, s * .7 + .12, .5, 1.35, .02)
        for x in (-12.95, 1.05):                      # guides that a box slides down between
            p.prism("SafetyYellow", [(s * W, 1.6), (s * (W + .08), 1.6), (s * (W + .3), 2.1), (s * (W + .22), 2.1)], x - .12, x + .12, "x")
    p.done()


def m_box_lorry(c):
    """A lorry on the road with a box of its own behind it. It faces +X."""
    p = Part(c, "Lorry")
    skeleton(p, -9.4, 4.9, "HatchGrey", 1.3, (1.4, 2.6, 3.8))
    box(p, 4, (-2.3, 0, 1.64))
    for s in (-1, 1):
        tyre(p, 8.3, s * 1.18), tyre(p, 4.1, s * 1.18, .52, .5)
        p.box("Black", 2.9, 9.0, *sorted((s * .5, s * .7)), .7, 1.0, .02), p.box("HatchGrey", 5.0, 7.0, *sorted((s * .95, s * 1.38)), .4, 1.0, .05)
    side = [(6.5, .75), (9.3, .75), (9.36, 1.6), (9.05, 3.7), (8.4, 4.2), (6.5, 4.35)]
    p.prism("HullBlue", side, -1.4, 1.4, "y", .07)
    p.prism("Interior", [(9.38, 2.15), (9.1, 3.55), (9.0, 3.55), (9.0, 2.15)], -1.25, 1.25, "y")
    for s in (-1, 1):
        p.box("Interior", 7.3, 8.9, *sorted((s * 1.38, s * 1.42)), 2.2, 3.2, .03), p.box("Black", 8.9, 9.05, *sorted((s * 1.42, s * 1.8)), 2.4, 3.2, .04)
        p.box("Lamp", 9.3, 9.42, s * 1.05 - .22, s * 1.05 + .22, .95, 1.2, .02), p.prism("Black", [(8.3 + .68 * math.cos(a), .52 + .68 * math.sin(a)) for a in span(.1, PI - .1, .3)], *sorted((s * 1.0, s * 1.415)), "y")
    for k in range(4):
        p.box("Black", 9.33, 9.41, -.95, .95, 1.3 + k * .18, 1.4 + k * .18, 0)
    p.text("White", "TIDEWAY", (7.7, 1.425, 1.7), .3, 1), p.text("White", "TIDEWAY", (7.7, -1.425, 1.7), .3, -1)
    p.done()


def m_reach_stacker(c):
    """Lifts boxes from the front of it, over one row to the next. After photographs of Kalmar's and Hyster's. It faces +X. The boom turns about a pin over
    the back wheels, and the `Arm` slides out of it; the spreader is a model of its own."""
    p = Part(c, "Truck")
    for s in (-1, 1):
        tyre(p, 3.3, s * 1.55, .98, .62, "SafetyYellow"), tyre(p, 3.3, s * .88, .98, .5, "SafetyYellow"), tyre(p, -3.3, s * 1.45, .9, .6, "SafetyYellow")
        p.box("BoxOrange", -4.9, 4.0, *sorted((s * .5, s * .95)), .8, 1.9, .05)
        p.prism("BoxOrange", [(-5.2, 1.0), (-2.2, 1.9), (2.2, 1.9), (2.2, 2.2), (-2.2, 2.5), (-5.2, 2.5)], *sorted((s * .55, s * 1.75)), "y", .05)
        p.prism("Black", [(3.3 + 1.15 * math.cos(a), .98 + 1.15 * math.sin(a)) for a in span(.25, PI - .25, .25)] + [(3.3 + 1.05 * math.cos(a), .98 + 1.05 * math.sin(a)) for a in span(.25, PI - .25, .25)[::-1]], *sorted((s * .6, s * 1.9)), "y")
        p.prism("BoxOrange", [(-4.1, 2.4), (-2.6, 2.4), (-3.2, 4.3), (-3.9, 4.3)], *sorted((s * .62, s * .92)), "y", .03)        # where the boom is hung
        rail(p, "HatchGrey", [(-2.2, s * 1.72, 2.3), (1.9, s * 1.72, 2.1)], .8, 1.1, .03)
    p.prism("BoxOrange", [(-5.9, 1.0), (-5.0, .8), (-5.0, 2.6), (-5.7, 2.5)], -1.7, 1.7, "y", .1)                          # the weight at the back
    p.text("White", "KESTREL", (-3.9, 1.78, 1.95), .36, 1), p.text("White", "KESTREL", (-3.9, -1.78, 1.95), .36, -1)
    p.box("HatchGrey", -1.9, 2.0, -.5, .5, 1.5, 2.3, .03)
    p.box("BoxOrange", -1.3, .5, -1.62, -.62, 2.2, 2.9, .04), p.box("Interior", -1.25, .45, -1.58, -.66, 2.9, 4.0, .04), p.box("BoxOrange", -1.4, .6, -1.68, -.56, 4.0, 4.14, .04)
    for x in (-1.25, .45):
        for y in (-1.58, -.66):
            p.box("BoxOrange", x - .05, x + .05, y - .05, y + .05, 2.8, 4.05, 0)
    p.cyl("FloatOrange", (-.9, -1.1, 4.25), .1, .2, seg=10)
    p.done()
    q = Part(c, "Boom", (-3.5, 0, 3.95))
    q.box("Black", -.6, 7.6, -.48, .48, -.5, .5, .04), q.box("BoxOrange", 1.5, 5.5, -.5, .5, -.3, .3, .02)
    o = q.done()
    q = Part(c, "Arm", (0, 0, 0), o)
    q.box("HatchGrey", 1.0, 8.0, -.36, .36, -.38, .38, .03), q.box("Black", 7.5, 8.3, -.3, .3, -.9, .3, .05)
    q.done()


# --- buildings and bits ---------------------------------------------------------------------

def m_dock_office(c):
    """The port's office: three floors of glass and pale panels, with the control room on the roof, looking out over the quay."""
    p = Part(c, "Office")
    X, Y, F = 8.0, 3.6, 3.5
    p.box("Concrete", -X - .3, X + .3, -Y - .3, Y + .3, -.8, .15, .02)
    for k in range(3):
        z = .15 + k * F
        p.box("ShipWhite", -X, X, -Y, Y, z + 2.55, z + F, .02), p.box("BoxGrey", -X, X, -Y, Y, z, z + .75, .02), p.box("Interior", -X + .08, X - .08, -Y + .08, Y - .08, z + .7, z + 2.6, 0)
        for s in (-1, 1):
            for x in span(-X, X, 1.6):
                p.box("ShipWhite", x - .07, x + .07, *sorted((s * Y, s * (Y - .12))), z + .7, z + 2.6, 0)
            for y in span(-Y, Y, 1.8):
                p.box("ShipWhite", *sorted((s * X, s * (X - .12))), y - .07, y + .07, z + .7, z + 2.6, 0)
    top = .15 + 3 * F
    p.box("HatchGrey", -X - .1, X + .1, -Y - .1, Y + .1, top, top + .25, .02)
    p.box("ShipWhite", 1.5, 7.3, -3.2, 2.4, top + .2, top + 1.3, .03), p.prism("Interior", [(1.55, top + 1.3), (7.25, top + 1.3), (7.6, top + 2.8), (1.2, top + 2.8)], -3.15, 2.35, "y"), p.box("ShipWhite", 1.0, 7.8, -3.9, 2.8, top + 2.8, top + 3.05, .04)
    for x in span(1.4, 7.4, 1.5):
        beam(p, "ShipWhite", (x * .95 + .2, -3.17, top + 1.3), (x, -3.17, top + 2.85), .1)
    for x, h in ((2.0, 3.2), (3.4, 2.0)):
        p.tube("Steel", [(x, 1.5, top + 3.0), (x, 1.5, top + 3.0 + h)], .04, 5)
    p.box("ShipWhite", -6.6, -3.2, -.6, 2.4, top + .2, top + 1.5, .05)
    for s in (-1, 1):
        p.box("HullBlue", -7.6, -.2, *sorted((s * (Y + .02), s * (Y + .14))), top - .85, top + .1, .02), p.text("White", "PORT OF SALTERNS", (-3.9, s * (Y + .15), top - .38), .52, s)
    p.box("HatchGrey", -1.6, 1.6, -Y - 1.5, -Y, 2.75, 2.95, .03), p.box("Interior", -1.0, 1.0, -Y - .03, -Y + .1, .15, 2.6, 0), p.box("Steel", -.04, .04, -Y - .05, -Y, .15, 2.6, 0)
    for x in (-1.45, 1.45):
        p.cyl("Steel", (x, -Y - 1.3, 1.4), .07, 2.7, seg=10)
    p.done()


def m_light_mast(c):
    """High up, so that it lights half the dock."""
    p = Part(c, "Mast")
    p.cyl("Concrete", (0, 0, .2), .9, .5, seg=16), p.cyl("Steel", (0, 0, 13.2), .3, 26, r2=.14, seg=12)
    p.lathe("HatchGrey", (0, 0, 25.6), [(1.2, 0), (1.25, 0), (1.25, .15), (1.2, .15), (1.2, 0)], "z", 20)
    for k in range(8):
        a = TAU * k / 8
        x, y = 1.25 * math.cos(a), 1.25 * math.sin(a)
        p.tube("Steel", [(0, 0, 25.9), (x, y, 25.7)], .04, 4), p.ball("HatchGrey", (x * 1.1, y * 1.1, 25.55), .34, (1, 1, .6), 1), p.ball("Lamp", (x * 1.13, y * 1.13, 25.4), .25, (1, 1, .5), 1)
    p.done()


def m_customs(c):
    """Where the customs look inside one: a canopy, a ramp, and a box with its doors shut, for now. The doors face +X here."""
    p = Part(c, "Shed")
    p.box("Concrete", -9.5, 9.5, -4.0, 4.0, -.6, .06, .02)
    for x in (-8.6, 0, 8.6):
        for y in (-3.5, 3.5):
            p.box("HullBlue", x - .2, x + .2, y - .2, y + .2, 0, 6.6, .02)
        p.box("HullBlue", x - .15, x + .15, -3.9, 3.9, 6.2, 6.7, .02)
    p.prism("ShipWhite", [(-4.3, 6.7), (4.3, 6.7), (4.3, 6.95), (0, 7.6), (-4.3, 6.95)], -9.4, 9.4, "x")
    for s in (-1, 1):
        p.box("HullBlue", -5.5, 5.5, *sorted((s * 4.3, s * 4.4)), 6.0, 7.1, .02), p.text("White", "CUSTOMS", (0, s * 4.41, 6.55), .72, s)
    for x in (-5, 3):
        p.box("Lamp", x - 1.0, x + 1.0, -.2, .2, 6.05, 6.15, .02)
    # the box, hollow, with its back to -X
    at, mat, z = -2.2, "BoxRust", .5
    for s in (-1, 1):
        ribs(p, mat, at - HALF + .2, at + HALF - .2, z + .2, z + HIGH - .12, s * (W - .012), s, 30)
        p.box(mat, at - HALF, at + HALF, *sorted((s * W, s * (W - .09))), z, z + .2, 0), p.box(mat, at - HALF, at + HALF, *sorted((s * W, s * (W - .09))), z + HIGH - .12, z + HIGH, 0), p.box("Groove", at - HALF + .2, at + HALF - .1, *sorted((s * (W - .12), s * (W - .1))), z + .1, z + HIGH - .1, 0)
        p.text("White", "CORMORANT", (at, s * (W + .004), z + 1.9), 1.05, s)
        for x in (at - HALF, at + HALF):
            p.box(mat, *sorted((x, x - math.copysign(.2, x - at))), *sorted((s * W, s * (W - .18))), z, z + HIGH, 0)
    p.box(mat, at - HALF, at + HALF, -W, W, z + HIGH - .06, z + HIGH, 0), p.box("Wood", at - HALF, at + HALF, -W, W, z + .02, z + .12, 0), p.box(mat, at - HALF, at - HALF + .1, -W, W, z, z + HIGH, 0)
    for x in span(at - 6, at + 6, 3):
        p.box("Sleeper", x - .3, x + .3, -1.5, 1.5, .05, z + .02, .02)
    p.prism("HatchGrey", [(at + HALF, z + .12), (at + HALF + 2.9, .06), (at + HALF + 2.9, .03), (at + HALF, .03)], -1.15, 1.15, "y")
    p.done()
    for k, s in enumerate((-1, 1)):
        q = Part(c, f"Door{k}", (at + HALF, s * (W - .05), z))
        y0, y1 = sorted((0, -s * (W - .07)))
        q.box(mat, -.05, .05, y0, y1, .1, HIGH - .1, 0)
        for h in (.5, 1.3, 2.1):
            q.box(mat, .05, .08, y0 + .1, y1 - .1, h, h + .5, 0)
        for y in (y0 + .32, y1 - .32):
            q.tube("Steel", [(.11, y, .1), (.11, y, HIGH - .1)], .035, 5), q.tube("Steel", [(.13, y, 1.1), (.13, y + .3, 1.1)], .03, 4)
        q.done()


# --- the train ------------------------------------------------------------------------------

def y25(c, k, x):
    """The bogie under nearly every goods wagon in Europe."""
    b = Part(c, f"Bogie{k}", (x, 0, 0))
    b.box("Black", -.3, .3, -1.05, 1.05, .6, .95, .03)
    for s in (-1, 1):
        y = s * 1.1
        b.prism("Black", [(-1.55, .48), (-1.35, .88), (-.55, .92), (-.35, .6), (.35, .6), (.55, .92), (1.35, .88), (1.55, .48), (1.25, .4), (.5, .42), (.3, .34), (-.3, .34), (-.5, .42), (-1.25, .4)], y - .06, y + .06, "y")
        for u in (-1.035, 1.035):
            b.box("Black", u - .17, u + .17, *sorted((y, s * 1.33)), .36, .68, .03), b.cyl("HatchGrey", (u, s * 1.33, .52), .11, .05, "y", seg=12)
            for v in (-.26, .26):
                b.cyl("HatchGrey", (u + v, s * 1.2, .8), .08, .26, seg=10)
    o = b.done()
    for j, u in enumerate((-1.035, 1.035)):
        wheelset(c, f"Axle{k}{j}", u, .53, 0, "Wheel", parent=o, disc=True)


def m_box_wagon(c):
    """A flat wagon for one 40 ft box, after photographs of the FEA and Sgns wagons: a deep spine, with arms reaching out to the corners. The box itself, `Load0`,
    is changed by the game for whichever was put on."""
    L = 7.75
    p = Part(c, "Body")
    for s in (-1, 1):
        p.prism("Paint", [(-L, 1.02), (-4.1, 1.02), (-3.2, .72), (3.2, .72), (4.1, 1.02), (L, 1.02), (L, 1.34), (-L, 1.34)], *sorted((s * .62, s * .78)), "y", .01)
        p.box("Paint", -L, L, *sorted((s * .55, s * .95)), 1.3, 1.36, 0)
        for x in (-6.75, -2.3, 2.3, 6.75):
            p.prism("Paint", [(s * .7, .95), (s * 1.38, 1.18), (s * 1.38, 1.36), (s * .7, 1.36)], x - .2, x + .2, "x")
        for x in (-6.82, 6.82):
            p.box("Black", x - .1, x + .1, *sorted((s * 1.2, s * 1.38)), 1.36, 1.44, 0)
        p.box("HatchGrey", -1.3, .2, *sorted((s * .8, s * 1.2)), .5, .95, .04), p.cyl("Black", (1.5, s * .95, .75), .24, 1.2, "x", seg=14)
        handle = s * 1.25
        p.tube("White", [(-5.2, handle, 1.1), (-5.2, handle + s * .1, .8), (-5.0, handle + s * .1, .8), (-5.0, handle, 1.1)], .025, 5)
        p.text("White", "FREIGHTWAY", (2.9 * s, s * .785, 1.18), .2, s)
        p.box("FloatOrange", s * L - .02 if s > 0 else -L, s * L if s > 0 else -L + .02, -1.3, -1.1, 1.0, 1.25, 0)
    for x, d in ((L, 1), (-L, -1)):
        p.box("Paint", *sorted((x, x - d * .22)), -1.35, 1.35, .95, 1.36, .02), buffers(p, x, d, 1.2, "Paint", 1.35)
    for x in (-5.2, 0, 5.2):
        p.box("Paint", x - .3, x + .3, -.7, .7, .95, 1.2, .01)
    p.done()
    for k, x in enumerate((-5.3, 5.3)):
        y25(c, k, x)
    q = Part(c, "Load0")
    box(q, 0, (0, 0, 1.42))
    q.done()


def m_port_diesel(c):
    """After the G 1206, which MaK of Kiel and then Vossloh built from 1997 and which works at ports all over Europe: 14.7 m long and 4.22 m high, its cab a
    third of the way along, a long bonnet over the engine and a short one over the brakes, and a walkway all round."""
    L, W1, Z = 7.95, 1.5, 1.72
    p = Part(c, "Body")
    p.box("Black", -L, L, -W1, W1, Z - .3, Z - .03, .01), p.box("HatchGrey", -L, L, -W1, W1, Z - .04, Z, .005)
    p.box("Black", -2.3, 2.3, -1.25, 1.25, .5, Z - .25, .08)                                             # the fuel tank
    for s in (-1, 1):
        for x in (-1.5, 0, 1.5):
            p.box("HatchGrey", x - .6, x + .6, *sorted((s * 1.25, s * 1.28)), .65, 1.3, .02)
    for x, d in ((L, 1), (-L, -1)):
        buffers(p, x, d, 1.2, "Black", W1)
        p.box("Black", *sorted((x, x + d * .1)), -W1, W1, .62, Z, .01)
        for y in (-1, 1):                         # stripes each side of the coupling
            for k in range(4):
                a = y * (.35 + k * .3)
                p.prism("SafetyYellow", [(a, .66), (a + y * .15, .66), (a + y * .32, 1.0), (a + y * .17, 1.0)], *sorted((x + d * .1, x + d * .106)), "x")
        for s in (-1, 1):                         # steps at the corners
            for z in (.45, .85, 1.25):
                p.box("HatchGrey", *sorted((x, x - d * .8)), *sorted((s * (W1 - .25), s * W1)), z, z + .05, 0)
            p.tube("SafetyYellow", [(x - d * .05, s * W1, .5), (x - d * .05, s * W1, Z + 1.05), (x - d * .9, s * W1, Z + 1.05)], .03, 5), p.tube("SafetyYellow", [(x - d * .9, s * W1, .5), (x - d * .9, s * W1, Z + 1.05)], .03, 5)
            p.cyl("LampRed", (x + d * .02, s * 1.1, Z + .12), .1, .06, "x", seg=14)
    def bonnet(a, b, top, w=1.02):
        sec = [(-w, Z), (w, Z), (w, top - .28), (w - .3, top), (-w + .3, top), (-w, top - .28)]
        p.prism("Paint", sec, a, b, "x", .03)
        for s in (-1, 1):
            n = max(1, round((b - a) / 1.15))
            for k in range(n):
                u = a + .12 + k * (b - a - .24) / n
                v = a + .12 + (k + 1) * (b - a - .24) / n - .05
                p.box("Paint", u, v, *sorted((s * w, s * (w + .02))), Z + .1, top - .36, .006)
                for z in span(Z + .9, top - .55, .1) if k % 2 == 0 else []:
                    p.box("Groove", u + .12, v - .12, *sorted((s * (w + .02), s * (w + .024))), z, z + .045, 0)
                p.box("Steel", v - .1, v - .06, *sorted((s * (w + .02), s * (w + .05))), Z + .5, Z + .7, 0)
    bonnet(.55, 7.0, 4.1), bonnet(-6.9, -2.25, 3.55)
    p.box("HatchGrey", 7.0, 7.06, -.8, .8, 2.0, 3.6, .01)
    for z in span(2.1, 3.5, .12):
        p.box("Groove", 7.05, 7.07, -.74, .74, z, z + .07, 0)
    for x in (5.9, 4.9):                          # fans in the roof over the radiator
        p.cyl("Black", (x, 0, 4.12), .42, .08, seg=24), p.cyl("HatchGrey", (x, 0, 4.17), .12, .05, seg=12)
        for k in range(6):
            p.tube("HatchGrey", [(x, 0, 4.17), (x + .42 * math.cos(TAU * k / 6), .42 * math.sin(TAU * k / 6), 4.17)], .015, 4)
    p.lathe("Black", (1.6, 0, 4.05), [(.28, 0), (.24, .1), (.24, .42), (.18, .42), (.18, .1), (0, .1)], "z", 18)
    # the cab, its windows leaning back to the roof
    a, b, lo, hi = -2.25, .55, 3.0, 4.55
    p.box("ShipWhite", a, b, -W1, W1, Z, lo, .03)
    for x in (a, b):
        for y in (-W1, W1):
            beam(p, "ShipWhite", (x, y * .985, lo), (x + (.16 if x < 0 and x == a else -.16), y * .9, hi), .16)
    for s in (-1, 1):
        beam(p, "ShipWhite", ((a + b) / 2, s * W1 * .985, lo), ((a + b) / 2, s * W1 * .9, hi), .14)
    t = bmesh.new()
    bmesh.ops.create_cube(t, size=1)
    for v in t.verts:
        up = v.co.z > 0
        v.co = ((a + b) / 2 + v.co.x * (b - a - (.5 if up else .18)), v.co.y * (2 * W1 * (.9 if up else .985) - .1), hi if up else lo)
    p.take(t, "Glass", False, True)
    p.box("ShipWhite", a + .02, b - .02, -W1 * .96, W1 * .96, hi, hi + .14, .06)
    p.box("Black", -1.3, -.4, -.6, .6, Z + .05, lo + .1, .03), p.box("Seat", -1.9, -1.4, .45, 1.0, Z + .6, lo + .35, .05), p.box("Seat", -.3, .2, -1.0, -.45, Z + .6, lo + .35, .05)
    p.box("HatchGrey", -1.4, -.5, -.5, .5, hi + .14, hi + .34, .04), p.cyl("Brass", (-.1, .55, hi + .26), .07, .5, "x", seg=10), p.tube("Steel", [(-1.7, -.7, hi + .1), (-1.7, -.7, hi + .75)], .02, 4)
    for s in (-1, 1):
        p.box("Groove", a + .12, a + .85, *sorted((s * W1, s * (W1 + .012))), Z + .1, lo - .05, 0), p.box("ShipWhite", a + .16, a + .81, *sorted((s * W1, s * (W1 + .03))), Z + .14, lo - .09, .01)
        rail(p, "SafetyYellow", [(b + .1, s * (W1 - .05), Z), (L - .9, s * (W1 - .05), Z)], 1.05, 1.5, .03), rail(p, "SafetyYellow", [(-L + .9, s * (W1 - .05), Z), (a - .1, s * (W1 - .05), Z)], 1.05, 1.5, .03)
        p.text("White", "FREIGHTWAY", (3.7, s * 1.048, 2.25), .5, s)
        for x in (L - .03, -L + .03):
            p.tube("SafetyYellow", [(x, s * .5, Z + 1.05), (x, s * W1, Z + 1.05)], .03, 5), p.tube("SafetyYellow", [(x, s * .5, Z), (x, s * .5, Z + 1.05)], .03, 5)
            p.cyl("Steel", (x + math.copysign(.02, x), s * 1.1, Z + .35), .13, .1, "x", seg=16)
    p.done()
    for k, x in enumerate((-4.14, 4.14)):
        b = Part(c, f"Bogie{k}", (x, 0, 0))
        b.box("Black", -.3, .3, -1.1, 1.1, .6, 1.2, .03)
        for s in (-1, 1):
            y = s * 1.12
            b.prism("Black", [(-2.1, .5), (-1.95, .95), (-.75, 1.0), (-.5, .75), (.5, .75), (.75, 1.0), (1.95, .95), (2.1, .5), (.6, .42), (-.6, .42)], y - .06, y + .06, "y")
            for u in (-1.38, 1.38):
                b.box("Black", u - .2, u + .2, *sorted((y, s * 1.32)), .38, .76, .04), b.cyl("HatchGrey", (u, s * 1.33, .57), .14, .05, "y", seg=14)
                for v in (-.36, .36):
                    b.lathe("HatchGrey", (u + v, s * 1.22, .62), [(.11 if j % 2 else .08, j * .045) for j in range(9)], "z", 10, 80)
        o = b.done()
        for j, u in enumerate((-1.38, 1.38)):
            wheelset(c, f"Drv{k}{j}", u, .575, 0, "Wheel", parent=o, disc=True)
