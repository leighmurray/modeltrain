"""Downtown's own railways: the subway and elevated cars, the streetcar, and the steel, tile and concrete they run on and under. Read by
build_models.py, which builds and exports them with all the rest. They run on the little railways of `narrow.gd`, whose rails stand .82 each
side of the middle; 0 here is the top of the rail for cars, and of the sleepers' bed for what the track is laid on."""
import math

import bmesh
from mathutils import Vector

from __main__ import PI, TAU, Part, arch, span, under_roof, wheelset
from docks import beam, rail


def truck(c, name, x, mat="Black", r=.48, shoe=True):
    """Four wheels in a cast frame, which turns about its middle."""
    p = Part(c, name, (x, 0, 0))
    for s in (-1, 1):
        p.box(mat, -1.25, 1.25, *sorted((s * 1.0, s * 1.16)), .42, .68, .03)
        p.box(mat, -.42, .42, *sorted((s * .98, s * 1.2)), .2, .75, .04)
        for a in (-1, 1):
            p.box(mat, a * .98 - .2, a * .98 + .2, *sorted((s * 1.0, s * 1.22)), .3, .74, .04)
            p.cyl("Steel", (a * .98, s * 1.23, r), .09, .04, "y", seg=12)
        for k in range(3):
            p.cyl("Iron", (-.24 + .24 * k, s * 1.1, .5), .085, .34, "z", seg=10)
        if shoe:                                             # takes the current from the third rail
            p.box("Wood", -.35, .35, *sorted((s * 1.16, s * 1.24)), .16, .28, 0)
            p.box("Iron", -.22, .22, *sorted((s * 1.24, s * 1.42)), .14, .18, 0)
    p.box(mat, -.35, .35, -1.0, 1.0, .5, .8, .04)
    for a in (-1, 1):
        p.cyl("Iron", (a * .45, 0, .48), .3, 1.1, "y", seg=14)       # the motors
    o = p.done()
    for k, a in enumerate((-.98, .98)):
        wheelset(c, name.replace("Truck", "Axle") + "ab"[k], a, r, 0, parent=o, disc=True)


def wall(p, mat, L, y, s, z, holes, thick=.09):
    """A car's side from -L to L, z = (sill, top), with openings [x0, x1, z0, z1] cut out of it."""
    xs = sorted({-L, L, *[h[0] for h in holes], *[h[1] for h in holes]})
    for a, b in zip(xs, xs[1:]):
        m = (a + b) / 2
        at = z[0]
        for h in sorted((h for h in holes if h[0] < m < h[1]), key=lambda h: h[2]):
            if h[2] > at:
                p.box(mat, a, b, *sorted((s * y, s * (y - thick))), at, h[2], 0)
            at = h[3]
        if at < z[1]:
            p.box(mat, a, b, *sorted((s * y, s * (y - thick))), at, z[1], 0)


def pane(p, a, b, z0, z1, y, s, trim="Steel", bar=True):
    p.box("Glass", a, b, *sorted((s * (y - .05), s * (y - .07))), z0, z1, 0)
    for q in ((a, b, z0, z0 + .035), (a, b, z1 - .035, z1), (a, a + .035, z0, z1), (b - .035, b, z0, z1)) + (((a, b, (z0 * .4 + z1 * .6) - .015, (z0 * .4 + z1 * .6) + .015),) if bar else ()):
        p.box(trim, q[0], q[1], *sorted((s * (y - .07), s * (y - .01))), q[2], q[3], 0)


def rider(p, x, y, coat, hat=None):
    """Somebody sitting inside, as far as can be seen through the glass."""
    p.box(coat, x - .2, x + .2, y - .13, y + .13, 1.85, 2.55, .08)
    p.ball("CastSkin", (x, y, 2.75), .14)
    if hat:
        p.cyl(hat, (x, y, 2.86), .17, .09, seg=12)


def subway_car(c, body, trim, roof, number, doors, windows, name, lamps="Lamp"):
    L, W, SILL, TOP = 8.7, 1.52, 1.18, 3.74
    for k, x in enumerate((-6.2, 6.2)):
        truck(c, "Truck%d" % k, x)
    for s in (-1, 1):                                          # the doors slide into the sides, all of them on a side at once
        for d in (-1, 1):
            q = Part(c, "Doors%s%s" % ("LR"[s < 0], "AB"[d > 0]))
            for x in doors:
                a, b = sorted((x + d * .01, x + d * .62))
                for u, v, lo, hi in ((a, b, SILL + .08, 2.3), (a, b, 3.3, 3.46), (a, a + .12, 2.3, 3.3), (b - .12, b, 2.3, 3.3)):
                    q.box(body, u, v, *sorted((s * (W - .1), s * (W - .15))), lo, hi, 0)
                q.box("Glass", a + .1, b - .1, *sorted((s * (W - .11), s * (W - .13))), 2.28, 3.32, 0)
                q.box("Rubber", *sorted((x, x + d * .02)), *sorted((s * (W - .095), s * (W - .12))), SILL + .08, 3.45, 0)
            q.done()
    p = Part(c, "Body")
    holes = [[x - .62, x + .62, SILL + .08, 3.45] for x in doors] + [[x - w, x + w, 2.35, 3.35] for x, w in windows]
    for s in (-1, 1):
        wall(p, body, L, W, s, (SILL, TOP), holes)
        for x in doors:
            p.box("Steel", x - .66, x + .66, *sorted((s * W, s * (W + .1))), SILL - .02, SILL + .05, 0)
        for x, w in windows:
            pane(p, x - w, x + w, 2.35, 3.35, W, s, trim)
        p.box(trim, -L, L, *sorted((s * W, s * (W + .02))), 2.2, 2.25, 0)
        p.box("RoofGrey", -L, L, *sorted((s * W, s * (W + .05))), TOP - .05, TOP + .01, 0)
        for x in (-4.3, 4.3):
            p.text("Cream", number, (x, s * (W + .006), 1.72), .3, s)
        p.text("Cream", name, (0 if 0 not in doors else 2.2, s * (W + .006), 3.56), .15, s)
    p.prism(roof, arch(W + .03, TOP, .5, .05), -L, L, "x", sharp=40)
    for s in (-1, 1):                                           # the ends: a door in the middle, and a window each side
        x = s * L
        wall_end(p, body, trim, x, s, W, SILL, TOP)
        p.prism(body, under_roof(W, W, TOP, .5, TOP - .02), x - s * .09, x, "x")
        p.box("Lamp", *sorted((x - s * .02, x + s * .03)), -1.02, -.78, 1.5, 1.74, .03)
        p.box("Lamp", *sorted((x - s * .02, x + s * .03)), .78, 1.02, 1.5, 1.74, .03)
        for y in (-1.15, 1.15):                                  # marker lamps
            p.cyl("LampBody", (x + s * .03, y, 3.72), .09, .1, "x", seg=12)
        p.box("Iron", *sorted((x, x + s * .28)), -.22, .22, .72, 1.02, .04)                  # the coupler
        p.box("Black", *sorted((x - s * .1, x + s * .16)), -1.35, 1.35, 1.0, 1.16, .02)
        for y in (-.5, .5):                                        # gates of chain between the cars
            p.tube("Iron", [(x + s * .14, y, 1.1), (x + s * .14, y, 2.4)], .025, 5)
    p.box("Black", -L, L, -W + .04, W - .04, SILL - .1, SILL + .02, 0)
    for a, b, y0, y1 in ((-2.9, -1.1, -1.2, -.3), (-.5, 1.6, .2, 1.25), (2.0, 3.3, -1.25, -.2), (-3.2, -1.6, .5, 1.25)):
        p.box("Iron", a, b, y0, y1, .5, SILL - .1, .04)
    for x in span(-6.6, 6.6, 2.2):                              # ventilators
        p.box(roof, x - .42, x + .42, -.3, .3, TOP + .44, TOP + .62, .05)
    p.box("LampSoft", -L + .3, L - .3, -W + .2, W - .2, SILL + .02, SILL + .05, 0)
    p.box(lamps, -L + .8, L - .8, -.08, .08, TOP - .02, TOP + .04, 0)            # a row of lamps down the ceiling
    for s in (-1, 1):
        for x, w in windows:
            p.box("Seat", x - w - .2, x + w + .2, *sorted((s * (W - .12), s * .85)), SILL, 1.85, .03)
    coats = ["CastNavy", "CastTan", "CastGrey", "CastRed", "CastBrown", "CastGreen"]
    for k, (x, w) in enumerate(windows):
        rider(p, x + .2, -1.12 if k % 2 else 1.12, coats[k % 6], "CastBlack" if k % 3 == 0 else None)
        if k % 2 == 0:
            rider(p, x - .4, -1.12, coats[(k + 3) % 6], "CastTan" if k % 4 == 0 else None)
    p.done()


def wall_end(p, body, trim, x, s, W, z0, z1):
    for a, b, lo, hi in ((-W, -1.28, z0, z1), (1.28, W, z0, z1), (-1.28, -.5, z0, 2.3), (.5, 1.28, z0, 2.3), (-1.28, -.5, 3.35, z1), (.5, 1.28, 3.35, z1), (-.5, .5, 3.45, z1), (-.5, -.42, z0, 3.45), (.42, .5, z0, 3.45)):
        p.box(body, *sorted((x, x - s * .09)), a, b, lo, hi, 0)
    for a, b in ((-1.28, -.5), (.5, 1.28)):
        p.box("Glass", *sorted((x - s * .05, x - s * .07)), a, b, 2.3, 3.35, 0)
        for q in ((a, b, 2.3, 2.34), (a, b, 3.31, 3.35), (a, a + .04, 2.3, 3.35), (b - .04, b, 2.3, 3.35)):
            p.box(trim, *sorted((x - s * .07, x - s * .005)), *q, 0)
    for lo, hi in ((z0, 2.35), (3.25, 3.45)):
        p.box(body, *sorted((x - s * .05, x - s * .11)), -.42, .42, lo, hi, 0)
    p.box("Glass", *sorted((x - s * .07, x - s * .09)), -.42, .42, 2.35, 3.25, 0)
    p.tube("Steel", [(x + s * .03, .32, 1.75), (x + s * .03, .32, 2.2)], .02, 5)


def m_subway_car(c):
    """After New York's R-15 cars of 1950, from photographs of Nos. 6239 and 6609: maroon, an arched roof, three pairs of doors a side."""
    subway_car(c, "MetroRed", "Steel", "RoofGrey", "6217", (-5.3, 0, 5.3), [(-7.55, .55), (-3.75, .55), (-2.3, .62), (-1.2, .2), (1.2, .2), (2.3, .62), (3.75, .55), (7.55, .55)], "MIDDLEGATE TRANSIT")


def m_el_car(c):
    """After the steel cars that ran on New York's elevated lines: dark olive, with a door at each end and one in the middle, and a row of tall windows."""
    subway_car(c, "ElGreen", "Brass", "RoofBlack", "1273", (-7.4, 0, 7.4), [(x * s, .42) for s in (-1, 1) for x in (1.35, 2.42, 3.49, 4.56, 5.63)], "MIDDLEGATE ELEVATED")


def m_streetcar(c):
    """After the PCC cars of 1936 and since, from photographs of those of Philadelphia and San Francisco: cream over green, a rounded nose with a
    sloping windscreen, a row of small standee windows above the others, and a pole to the wire. The doors are on the kerb side, +Y at the front."""
    L, W = 7.9, 1.46
    for k, x in enumerate((-4.2, 4.2)):
        truck(c, "Truck%d" % k, x, r=.38, shoe=False)
    p = Part(c, "Body")
    F = 6.1                                            # as far as the sides are straight

    def skin(z0, z1, mat, inn=0.0, keep=lambda x, y, s: True, steps=1):
        """Round the whole car between two heights."""
        def plan(z):
            lean = max(0, z - 2.3) * .42                # the screen slopes back
            tuck = max(0, 1.1 - z) * .35
            pts = [(-F, 1), (F, 1)]
            out = []
            for sx in (1, -1):
                e = L - lean * (1 if sx > 0 else .55) - tuck - inn
                for k in range(-10, 11):
                    a = k / 10 * PI / 2
                    out.append((sx * (F + (e - F) * max(math.cos(a), 0) ** .62), sx * (W - inn) * math.copysign(abs(math.sin(a)) ** .62, math.sin(a))))
            return out
        t = bmesh.new()
        rows = [[t.verts.new((*q, z)) for q in plan(z)] for z in span(z0, z1, (z1 - z0) / steps)]
        n = len(rows[0])
        for a, b in zip(rows, rows[1:]):
            for i in range(n):
                j = (i + 1) % n
                m = (a[i].co + a[j].co) / 2
                if keep(m.x, m.y, i):
                    t.faces.new((a[i], a[j], b[j], b[i]))
        p.take(t, mat, True, False, 50)

    sides = [(x - .5, x + .5) for x in (-5.3, -4.2, -3.1, -2.0, -.9, .2, 2.6, 3.7)]
    door = [(1.05, 1.95), (4.75, 5.75)]
    skin(.5, .62, "Black")
    skin(.62, 1.72, "TramGreen", steps=3, keep=lambda x, y, i: not (abs(x) < F - .01))
    skin(1.72, 2.05, "Cream", keep=lambda x, y, i: not (abs(x) < F - .01))
    skin(2.05, 3.05, "Glass", .03, keep=lambda x, y, i: not (abs(x) < F - .01), steps=3)
    skin(3.05, 3.5, "Cream", keep=lambda x, y, i: not (abs(x) < F - .01))
    for s in (-1, 1):
        holes = [[a, b, 2.05, 2.8] for a, b in sides] + [[a, b, 2.92, 3.16] for a, b in sides]
        cuts = door if s > 0 else []
        if s < 0:
            holes += [[a, b, 2.05, 2.8] for a, b in ((.9, 1.9), (4.8, 5.8))] + [[a, b, 2.92, 3.16] for a, b in ((.9, 1.9), (4.8, 5.8))]
        for mat, z in (("TramGreen", (.55, 1.72)), ("Cream", (1.72, 3.5))):
            wall(p, mat, F, W, s, z, [[h[0], h[1], max(h[2], z[0]), min(h[3], z[1])] for h in holes + [[a, b, .62, 3.16] for a, b in cuts] if h[3] > z[0] and h[2] < z[1]], .07)
        for h in holes:
            pane(p, h[0], h[1], h[2], h[3], W, s, "Steel", False)
        for a, b in cuts:
            for k in range(4):                          # folding doors, four leaves
                u, v = a + (b - a) * k / 4, a + (b - a) * (k + 1) / 4
                p.box("TramGreen", u + .01, v - .01, s * (W - .1), s * (W - .05), .62, 1.3, 0)
                p.box("Glass", u + .03, v - .03, s * (W - .09), s * (W - .07), 1.3, 3.1, 0)
                p.box("TramGreen", u, u + .03, s * (W - .1), s * (W - .04), .62, 3.16, 0)
        p.box("BarnRed", -F, F, *sorted((s * W, s * (W + .015))), 1.68, 1.76, 0)
        p.text("Cream", "2136", (-1.4, s * (W + .006), 1.3), .26, s)
        p.text("TramGreen", "MIDDLEGATE", (-3.2, s * (W + .006), 1.88), .16, s)
    skin(1.68, 1.76, "BarnRed", -.012, keep=lambda x, y, i: not (abs(x) < F - .01))
    for a in (.18, .62, .95):                                 # pillars at the corners of the screen
        for sx in (1, -1):
            for s in (-1, 1):
                t = a * PI / 2
                f = lambda z: (sx * (F + (L - max(0, z - 2.3) * .42 * (1 if sx > 0 else .55) - F) * math.cos(t) ** .62), s * W * math.sin(t) ** .62, z)
                p.tube("Cream", [f(2.03), f(2.3), f(3.07)], .05, 6)
    # the roof, drawn in towards the top
    t = bmesh.new()
    rows = []
    for k in range(7):
        a = k / 6 * PI / 2
        row = []
        for i in range(44):
            b = TAU * i / 44
            u, v = math.cos(b), math.sin(b)
            e = (L - .5 - (.9 * (1 - math.cos(a)))) * (1 if u > 0 else 1.02)
            row.append(t.verts.new((math.copysign(abs(u) ** .32, u) * e, math.copysign(abs(v) ** .5, v) * (W + .01) * math.cos(a) ** .7, 3.48 + .46 * math.sin(a))))
        rows.append(row)
    for a, b in zip(rows, rows[1:]):
        for i in range(44):
            t.faces.new((a[i], a[(i + 1) % 44], b[(i + 1) % 44], b[i]))
    bmesh.ops.remove_doubles(t, verts=t.verts[:], dist=.001)
    p.take(t, "RoofGrey", True, True, 60)
    p.box("RoofGrey", -4.0, 1.5, -.45, .45, 3.9, 4.06, .06)
    p.box("Black", 6.95, 7.0, -.6, .6, 3.12, 3.42, .02)            # where it is going
    p.cyl("Steel", (7.86, 0, 1.35), .24, .1, "x", seg=24, bevel=.03)
    p.cyl("Lamp", (7.93, 0, 1.35), .17, .04, "x", seg=20)
    for y in (-.95, .95):
        p.cyl("LampRed", (-7.45, y, 1.3), .1, .1, "x", seg=12)
    p.box("Iron", 7.5, 7.95, -.9, .9, .5, .68, .05)
    p.box("LampSoft", -F, F, -W + .15, W - .15, .8, .84, 0)
    p.box("Lamp", -F, F - .4, -.06, .06, 3.42, 3.47, 0)
    for k, x in enumerate((-4.9, -3.8, -2.7, -1.6, .1, 2.9)):
        p.box("Seat", x - .35, x + .35, *sorted(((-1) ** k * .45, (-1) ** k * 1.3)), .9, 1.6, .05)
        y = (-1) ** k * .95
        p.box(["CastNavy", "CastTan", "CastRed", "CastGrey", "CastGreen", "CastBrown"][k], x - .18, x + .18, y - .2, y + .2, 1.55, 2.25, .08)
        p.ball("CastSkin", (x, y, 2.45), .15)
    p.cyl("Iron", (-1.2, 0, 4.12), .2, .16, seg=14)               # the pole, held against the wire by springs
    p.tube("Iron", [(-1.2, 0, 4.15), (-5.6, 0, 5.75), (-6.3, 0, 6.0)], .045, 6)
    p.cyl("Brass", (-6.35, 0, 6.02), .1, .07, "y", seg=12)
    for y in (-.2, .2):
        p.tube("Steel", [(-.4, y, 4.1), (-1.5, y, 4.28)], .05, 6)
    p.tube("Rope", [(-6.0, 0, 5.88), (-7.55, 0, 3.0)], .015, 4)
    p.done()


# --- the elevated line ------------------------------------------------------------

DECK = 1.5                                     # from the top of the sleepers' bed to the bottom of the girders


def m_el_deck(c):
    """Eight centimetres of the elevated line: two tracks, 5.2 apart, on riveted girders. Open between the ties, as the real ones are, so that the
    light falls through on the street."""
    p = Part(c, "Deck")
    for y in (-3.5, -1.7, 1.7, 3.5):                         # the girders
        p.box("ElSteel", -4, 4, y - .05, y + .05, -DECK, -.12, 0)
        for z in (-DECK, -.18):
            p.box("ElSteel", -4, 4, y - .24, y + .24, z, z + .07, 0)
        for x in (-4, -2, 0, 2):
            p.box("ElSteel", x, x + .08, y - .2, y + .2, -DECK, -.12, 0)
    for x in (-4, 0):                                        # and what holds them together
        p.box("ElSteel", x, x + .12, -3.5, 3.5, -1.15, -.5, 0)
    for s in (-1, 1):
        beam(p, "ElSteel", (-4, s * 1.7, -.9), (0, s * -1.7, -.9), .12, .1)
        beam(p, "ElSteel", (0, s * 1.7, -.9), (4, s * -1.7, -.9), .12, .1)
        p.box("WoodGrey", -4, 4, *sorted((s * 4.45, s * 5.0)), -.08, .04, 0)           # a walk, with a rail
        for x in (-4, 0):
            p.box("ElSteel", x, x + .1, *sorted((s * 3.5, s * 5.0)), -.25, -.08, 0)
        rail(p, "ElSteel", [(-4, s * 4.97, .04), (4, s * 4.97, .04)], 1.15, 2.0, .035)
        for z in (.55,):
            p.box("Sleeper", -4, 4, *sorted((s * 2.6 - 1.25, s * 2.6 - 1.1)), .1, .24, 0)           # guard timbers
            p.box("Sleeper", -4, 4, *sorted((s * 2.6 + 1.1, s * 2.6 + 1.25)), .1, .24, 0)
        p.box("Iron", -4, 4, *sorted((s * 1.05, s * 1.15)), .2, .36, 0)               # the third rail, and its board
        p.box("WoodGrey", -4, 4, *sorted((s * .98, s * 1.24)), .46, .52, 0)
    for s in (-1, 1):
        for x in span(-3.68, 3.68, .64):
            p.box("Sleeper", x - .14, x + .14, *sorted((s * 2.6 - 1.45, s * 2.6 + 1.45)), -.12, .12, 0)
    p.done()


def m_el_bent(c):
    """A pair of legs and the cross girder they carry, across the street. The ground is at -8.6."""
    p = Part(c, "Bent")
    G = -8.6
    p.box("ElSteel", -.32, .32, -5.3, 5.3, -DECK - .07, -DECK, 0)
    p.box("ElSteel", -.06, .06, -5.3, 5.3, -DECK - 1.15, -DECK, 0)
    p.box("ElSteel", -.32, .32, -5.3, 5.3, -DECK - 1.2, -DECK - 1.13, 0)
    for y in span(-5, 5, 1.25):
        p.box("ElSteel", -.28, .28, y - .04, y + .04, -DECK - 1.15, -DECK, 0)
    for s in (-1, 1):
        y = s * 4.9
        for x in (-.34, .28):
            p.box("ElSteel", x, x + .06, y - .32, y + .32, G, -DECK - 1.15, 0)
        p.box("ElSteel", -.3, .3, y - .04, y + .04, G, -DECK - 1.15, 0)
        for z in span(G + 1.3, -DECK - 2.2, .5):
            p.rivets("ElSteel", [(.34, y - .2, z), (.34, y + .2, z)], (1, 0, 0), .035)
            p.rivets("ElSteel", [(-.34, y - .2, z), (-.34, y + .2, z)], (-1, 0, 0), .035)
        p.box("Concrete", -.62, .62, y - .62, y + .62, G - .3, G + .22, .05)
        p.box("ElSteel", -.45, .45, y - .45, y + .45, G + .2, G + .34, 0)
        arc = [(0, y - s * (.2 + 1.9 * (1 - math.cos(a))), -DECK - 1.15 - 2.1 * (1 - math.sin(a))) for a in span(0, PI / 2, .2)]      # curved brackets
        for a, b in zip(arc, arc[1:]):
            beam(p, "ElSteel", a, b, .3, .1, up=(1, 0, 0))
    p.done()


def m_el_station(c):
    """Platforms outside the tracks, with wooden canopies and a stair down to the pavement at each side; 40 long. The ground is at -8.6, and both
    sides are the same."""
    p = Part(c, "Station")
    Z = 1.28                                    # level with the cars' floors, which ride on rails .22 up
    for s in (-1, 1):
        y0, y1 = s * 4.28, s * 7.3
        p.box("WoodGrey", -20, 20, *sorted((y0, y1)), Z - .14, Z, 0)
        p.box("CastYellow", -20, 20, *sorted((y0, y0 + s * .22)), Z, Z + .012, 0)
        for x in span(-20, 20, 4):
            p.box("ElSteel", x - .1, x + .1, *sorted((s * 3.6, y1)), Z - .6, Z - .14, 0)
            beam(p, "ElSteel", (x, s * 3.6, -1.3), (x, s * 7.1, Z - .5), .16)
        p.box("ElSteel", -20, 20, *sorted((y1 - s * .1, y1)), Z - .7, Z - .1, 0)
        for a, b in ((-20, 13.1), (16.2, 20)):
            rail(p, "ElSteel", [(a, y1 - s * .06, Z), (b, y1 - s * .06, Z)], 1.25, 1.0, .03)
        for x in (-20, 20):
            rail(p, "ElSteel", [(x, y0 + s * .5, Z), (x, y1 - s * .06, Z)], 1.25, 1.0, .03)
        # the canopy
        for x in span(-12, 10, 4.4):
            p.tube("ElSteel", [(x, s * 6.7, Z), (x, s * 6.7, Z + 3.1)], .09, 8)
            beam(p, "ElSteel", (x, s * 6.6, Z + 2.3), (x, s * 5.5, Z + 3.05), .08)
            beam(p, "ElSteel", (x, s * 4.5, Z + 3.22), (x, s * 7.5, Z + 2.98), .12)
        p.prism("RoofGrey", [(s * 4.35, Z + 3.32), (s * 7.7, Z + 3.02), (s * 7.7, Z + 3.1), (s * 4.35, Z + 3.4)], -14, 12, "x")
        for k in range(44):                       # a fretted board along the edge
            x = -14 + k * 26 / 44
            p.box("Cream", x + .05, x + .54, *sorted((s * 4.3, s * 4.36)), Z + 3.02 + .08 * (k % 2), Z + 3.4, 0)
        for x in (-10, -1, 8):
            p.box("BoatBlue", x - 1.5, x + 1.5, *sorted((s * 6.58, s * 6.64)), Z + 1.95, Z + 2.45, .02)
            p.text("White", "MERCER ST", (x, s * 6.57 - s * .0, Z + 2.2), .26, -s)
            p.tube("LampBody", [(x + 2.2, s * 5.6, Z + 3.1), (x + 2.2, s * 5.6, Z + 2.8)], .03, 5)
            p.lathe("LampBody", (x + 2.2, s * 5.6, Z + 2.62), [(.3, 0), (.26, .05), (.08, .2), (0, .22)], seg=16)
            p.ball("Lamp", (x + 2.2, s * 5.6, Z + 2.62), .1)
        for x in (-7, 3.5):                       # benches
            p.box("Teak", x - .9, x + .9, *sorted((s * 6.95, s * 6.5)), Z + .42, Z + .5, 0)
            p.box("Teak", x - .9, x + .9, *sorted((s * 7.0, s * 6.93)), Z + .5, Z + 1.0, 0)
            for a in (-.7, .7):
                p.box("Iron", x + a - .04, x + a + .04, *sorted((s * 6.95, s * 6.5)), Z, Z + .42, 0)
        # the waiting room, clad in boards with a hipped roof
        p.box("ElCream", -19, -14.6, *sorted((s * 5.6, s * 7.25)), Z, Z + 2.7, 0)
        for x in (-18.1, -16.8, -15.5):
            p.box("Glass", x - .38, x + .38, *sorted((s * 5.58, s * 5.6)), Z + 1.0, Z + 2.1, 0)
            for q in ((x - .44, x + .44, Z + .94, Z + 1.0), (x - .44, x + .44, Z + 2.1, Z + 2.18), (x - .44, x - .38, Z + 1, Z + 2.1), (x + .38, x + .44, Z + 1, Z + 2.1)):
                p.box("ElSteel", q[0], q[1], *sorted((s * 5.55, s * 5.6)), q[2], q[3], 0)
        p.prism("RoofGrey", [(s * 5.2, Z + 2.66), (s * 7.6, Z + 2.66), (s * 6.4, Z + 3.5)], -19.4, -14.2, "x")
        # the stair: from a gap in the railing down along the kerb
        n = 26
        run, top, x0 = 13.0, Z, 16.1
        for k in range(n):
            x, z = x0 - run * (k + 1) / n, top - (top + 8.6) * (k + 1) / n
            p.box("WoodGrey", x, x + run / n + .1, *sorted((s * 7.42, s * 8.72)), z - .05, z + .03, 0)
        p.box("WoodGrey", 13.1, 16.2, *sorted((s * 7.2, s * 8.8)), Z - .14, Z, 0)
        for y in (7.4, 8.74):
            a, b = (x0, s * y, top), (x0 - run, s * y, -8.6)
            beam(p, "ElSteel", (a[0], a[1], a[2] - .25), (b[0], b[1], b[2] + .1), .07, .42, up=(0, 1, 0))
            for h in (.55, 1.05):
                p.tube("ElSteel", [(a[0], a[1], a[2] + h), (b[0], b[1], b[2] + h)], .035, 5)
            for k in range(0, n + 1, 2):
                x, z = x0 - run * k / n, top - (top + 8.6) * k / n
                p.tube("ElSteel", [(x, s * y, z), (x, s * y, z + 1.05)], .025, 4)
            for k in (8, 17):
                x, z = x0 - run * k / n, top - (top + 8.6) * k / n
                p.tube("ElSteel", [(x, s * y, -8.6), (x, s * y, z)], .09, 6)
        p.prism("RoofGrey", [(x0 + .2, Z + 2.9), (x0 - run * .62, -2.0), (x0 - run * .62, -1.9), (x0 + .2, Z + 3.0)], *sorted((s * 7.25, s * 8.9)), "y")
        for k in (0, 7, 14):
            x, z = x0 - run * k / n, top - (top + 8.6) * k / n
            for y in (7.4, 8.74):
                p.tube("ElSteel", [(x, s * y, z), (x, s * y, z + 2.75)], .04, 5)
        rail(p, "ElSteel", [(16.15, s * 7.3, Z), (16.15, s * 8.74, Z), (13.2, s * 8.74, Z)], 1.1, .9, .03)
    p.done()


# --- under the street ---------------------------------------------------------------

def m_tile_wall(c):
    """Eight centimetres of the wall behind a platform, 6.4 high: white tiles, a band of mosaic, and a cove at the foot. It faces -Y."""
    p = Part(c, "Wall")
    p.box("Porcelain", -4, 4, 0, .3, 0, 5.1, 0)
    for z in span(.5, 4.0, .5):
        p.box("TileJoint", -4, 4, -.004, 0, z - .012, z + .012, 0)
    for k in range(16):
        x = -4 + k * .5
        p.box("TileJoint", x - .01, x + .01, -.004, 0, 0, 4.2, 0)
    p.box("BoatBlue", -4, 4, -.03, 0, 4.2, 4.95, 0)
    for z in (4.2, 4.9):
        p.box("CastYellow", -4, 4, -.045, 0, z, z + .07, 0)
    for k in range(8):
        x = -3.5 + k
        p.prism("PaperCream", [(x - .2, 4.58), (x, 4.38), (x + .2, 4.58), (x, 4.78)], -.05, 0, "y")
    p.box("LampBody", -4, 4, -.06, .3, 5.1, 6.4, 0)
    p.box("SlateBlue", -4, 4, -.05, 0, 0, .35, 0)
    p.done()


def m_tile_name(c):
    """The name of the station, in mosaic, to hang on that wall."""
    p = Part(c, "Name")
    p.box("CastYellow", -3.3, 3.3, -.1, 0, -.75, .75, 0)
    p.box("BoatBlue", -3.18, 3.18, -.12, 0, -.63, .63, 0)
    p.text("PaperCream", "MERCER ST", (0, -.125, 0), .74, -1)
    p.done()


def m_metro_column(c):
    """A riveted post on the platform, under the beam across the roof, 6.4 high."""
    p = Part(c, "Column")
    for x in (-.24, .18):
        p.box("ElSteel", x, x + .06, -.24, .24, 0, 5.8, 0)
    p.box("ElSteel", -.2, .2, -.03, .03, 0, 5.8, 0)
    p.box("PaperCream", -.27, .27, -.27, .27, 1.9, 3.0, .03)
    p.box("ElSteel", -.34, .34, -.34, .34, 0, .25, .03)
    p.box("ElSteel", -.3, .3, -.9, .9, 5.75, 6.0, 0)
    p.done()


def m_metro_stair(c):
    """From the street down to a platform: 6.4 from the ceiling to the floor, which is at 0. It comes down towards +X."""
    p = Part(c, "Stair")
    n = 20
    for k in range(n):
        z = 6.4 * (n - k) / n
        p.box("Concrete", -4.6 + k * .44, -4.6 + (k + 1) * .44, -.95, .95, max(0, z - 1.0), z, 0)
        p.box("Steel", -4.6 + (k + 1) * .44 - .06, -4.6 + (k + 1) * .44 + .01, -.95, .95, z - .04, z + .012, 0)
    for s in (-1, 1):
        p.prism("Flag", [(-4.6, 0), (4.2, 0), (4.2, 1.0), (-4.6, 7.4)], *sorted((s * .95, s * 1.1)), "y")
        p.tube("Brass", [(-4.6, s * .88, 7.25), (4.1, s * .88, 1.05)], .045, 6)
    p.done()


def m_wire_pole(c):
    """An iron pole at the kerb, with an arm out over the streetcar's wire, 6.35 up. The arm points to +Y."""
    p = Part(c, "Pole")
    p.lathe("ElSteel", (0, 0, 0), [(.3, 0), (.3, .3), (.2, .5), (.17, 1.2), (.14, 7.2), (0, 7.3)], seg=14)
    p.tube("ElSteel", [(0, 0, 6.6), (0, 4.6, 6.6)], .055, 6)
    p.tube("ElSteel", [(0, 0, 7.1), (0, 2.6, 6.65)], .03, 5)
    p.tube("Porcelain", [(0, 4.5, 6.6), (0, 4.5, 6.38)], .06, 6)
    p.done()


def m_motor_controls(c):
    """Where the motorman stands, after photographs of the cabs of Chicago interurban and elevated cars at the Illinois Railway Museum: the
    controller, a black drum with a crank on its top, to the left; the brake valve on its pipe to the right; the gauges between them, and the
    cord of the gong or the whistle. The tops of the two are turned towards us. Same scale and origins as the other controls: see console.gd."""
    from __main__ import gauge, turned

    def sector(x, z, r0, r1, a, y):
        pts = [(x + r * math.sin(t), z + r * math.cos(t)) for r, ts in ((r1, span(-a, a, .05)), (r0, span(-a, a, .05)[::-1])) for t in ts]
        p.prism("CabPlate", pts, y, y + .24, "y", .03)
        p.tube("CabBrass", [(x + r1 * math.sin(t), y, z + r1 * math.cos(t)) for t in span(-a, a, .05)], .09, 8)
        for t in (-a + .04, a - .04):
            turned(p, "CabSteel", x + (r0 + .22) * math.sin(t), y, z + (r0 + .22) * math.cos(t), [(.14, 0), (.14, .06), (.08, .1), (0, .1)], 14)

    p = Part(c, "Backplate")
    p.prism("CabBlack", [(-23.2, -3), (-23.2, 3.9), (-22.6, 4.5), (22.8, 4.5), (23.4, 3.9), (23.4, -3)], 0, .5, "y", .08)
    p.prism("CabWood", [(-23.4, 4.4), (-23.4, 5.0), (23.6, 5.0), (23.6, 4.4)], -.5, .6, "y", .12)          # the window sill
    p.rivets("CabBlack", [(x, 0, 3.95) for x in span(-22.3, 22.5, .9)] + [(x, 0, -2.55) for x in span(-22.3, 22.5, .9)], (0, -1, 0), .12)
    # the controller: its case, and the cap on the top of it
    X, Z = -16.6, 3.3
    p.prism("Black", [(X - 4.3, -3), (X - 4.3, 3.0), (X + 4.3, 3.0), (X + 4.3, -3)], -.9, 0, "y", .35)
    for s in (-1, 1):
        p.cyl("Steel", (X + s * 3.7, -.98, -1.9), .2, .2, "y", seg=6, bevel=.03)
    turned(p, "Black", X, -.3, Z, [(4.45, 0), (4.45, .55), (4.2, .85), (2.5, 1.0), (2.3, 1.25), (0, 1.25)], 64)
    for k in range(6):
        a = TAU * (k + .5) / 6
        turned(p, "CabSteel", X + 3.7 * math.sin(a), -1.1, Z + 3.7 * math.cos(a), [(.26, 0), (.26, .2), (0, .22)], 6)
    turned(p, "CabBrass", X, -1.5, Z, [(1.25, 0), (1.25, .15), (1.0, .25), (0, .25)], 40)
    sector(X, Z, 4.75, 6.75, 1.2, -.75)
    for k in range(4):                                       # a stop for each notch
        a = -.9 + .6 * k
        p.tube("CabBrass", [(X + r * math.sin(a), -.78, Z + r * math.cos(a)) for r in (4.7, 5.15)], .09, 8)
    # the cord: an eye in the ceiling, and a bracket
    p.cyl("CabBrass", (-8.2, -.5, 12.9), .3, .5, seg=16, bevel=.05)
    # the door buttons, on a steel plate
    p.box("CabSteel", -6.0, -.4, -.18, 0, -1.2, 3.6, .08)
    for x in (-4.7, -1.7):
        turned(p, "CabBrass", x, -.14, 1.1, [(1.1, 0), (1.1, .2), (.95, .3), (.88, .2), (0, .2)], 36)
    for x in (-5.65, -.75):
        for z in (-.85, 3.25):
            turned(p, "CabSteel", x, -.18, z, [(.14, 0), (.14, .05), (0, .07)], 10)
    # the gauges on their pipes
    for x, z, r in ((4.0, 7.7, 2.45), (10.3, 7.9, 2.75)):
        gauge(p, x, z, r)
        p.cyl("CabBrass", (x, .1, z - r - .5), .34, 1.2, seg=6, bevel=.05)
    p.tube("CabCopper", [(4.0, .1, 4.5), (4.0, -.2, 3.3), (4.0, -.2, 2.7), (3.5, -.2, 2.4), (2.2, -.2, 2.4), (1.7, -.2, 1.9), (1.7, -.2, -3)], .17, 12)
    # the brake valve: a brass body on its pipes
    X, Z = 18.4, 2.6
    for x in (-1.0, 0, 1.0):
        p.tube("CabCopper", [(X + x, -.25, 1.8), (X + x, -.25, -3)], .32 if x else .42, 14)
    p.box("CabSteel", X - 1.7, X + 1.7, -.65, 0, -1.5, -1.1, .05)
    turned(p, "CabBrass", X, 0, Z, [(2.35, 0), (2.45, .15), (2.45, .6), (2.1, .8), (1.3, .95), (1.1, 1.0), (1.1, 1.2), (0, 1.2)], 56)
    for i in range(6):
        a = TAU * (i + .5) / 6
        p.cyl("CabSteel", (X + 2.0 * math.sin(a), -.85, Z + 2.0 * math.cos(a)), .19, .24, "y", seg=6, bevel=.02)
    sector(X, Z, 4.75, 6.3, 1.0, -.75)
    for a in (-.7, 0, .7):
        p.tube("CabBrass", [(X + r * math.sin(a), -.78, Z + r * math.cos(a)) for r in (4.7, 5.1)], .09, 8)
    for s in (-.94, .94):                                    # the arms that hold the plate
        p.tube("CabSteel", [(X + r * math.sin(s), -.35, Z + r * math.cos(s)) for r in (2.2, 4.9)], .16, 10)
    for x, z, w in ((-16.6, -1.9, 2.5), (-8.2, -1.9, 1.5), (-4.7, -1.9, 1.15), (-1.7, -1.9, 1.15), (-3.2, 2.9, 1.5), (18.4, -1.9, 1.5)):
        y = -.9 if x == -16.6 else -.8 if x == 18.4 else -.18 if z > 0 else 0
        p.box("CabPlate", x - w, x + w, y - .14, y, z - .45, z + .45, .05)
    p.box("CabBrass", 7.9 - 4.2, 7.9 + 4.2, -.3, 0, -.75, 2.05, .1)
    p.box("PlateRed", 7.9 - 3.95, 7.9 + 3.95, -.34, 0, -.5, 1.8, .03)
    p.done()

    q = Part(c, "Regulator", (-16.6, -1.85, 3.3))            # the crank, with its upright handle seen from above
    q.lathe("CabBrass", (0, 0, 0), [(0, -.35), (.55, -.35), (.8, -.2), (.85, .2), (0, .2)], "y", 32)
    q.cyl("CabSteel", (0, -.42, 0), .32, .2, "y", seg=6, bevel=.03)
    q.prism("CabBrass", [(-.55, 0), (.55, 0), (.36, 3.4), (-.36, 3.4)], -.16, .16, "y", .07)
    q.prism("CabBrass", [(-.3, -.5), (.3, -.5), (.22, -1.5), (-.22, -1.5)], -.14, .14, "y", .05)
    q.prism("White", [(-.2, 3.7), (.2, 3.7), (0, 4.75)], .45, .55, "y")                       # points to the notch
    q.lathe("CabWood", (0, 0, 3.2), [(0, -1.5), (.45, -1.45), (.72, -1.2), (.78, -.8), (.55, -.35), (.5, -.1), (0, -.1)], "y", 32)
    q.done()
    q = Part(c, "Brake", (18.4, -1.5, 2.6))
    q.lathe("CabBrass", (0, 0, 0), [(0, -.4), (.55, -.4), (.72, -.25), (.72, .3), (0, .3)], "y", 28)
    q.prism("CabBrass", [(-.36, .3), (.36, .3), (.24, 2.3), (-.24, 2.3)], -.16, .16, "y", .06)
    q.lathe("CabWood", (0, 0, 2.1), [(.24, 0), (.38, .12), (.5, .8), (.52, 1.4), (.42, 2.1), (.2, 2.35), (0, 2.4)], "z", 28, 60)
    q.cyl("CabSteel", (0, -.42, 0), .26, .18, "y", seg=6, bevel=.03)
    q.done()
    q = Part(c, "Whistle", (-8.2, -.5, 4.6))
    q.tube("CabWood", [(0, 0, 8.3), (.05, 0, 5.0), (0, 0, 1.6)], .09, 8)
    q.lathe("CabWood", (0, 0, 0), [(0, -.35), (.3, -.32), (.48, -.05), (.42, .3), (.3, .9), (.46, 1.35), (.36, 1.7), (.12, 1.85), (0, 1.86)], "z", 24, 60)
    q.done()
    q = Part(c, "Start", (-4.7, -.4, 1.1))                   # opens the doors: a pale button that stands out
    turned(q, "White", 0, .2, 0, [(.72, 0), (.72, .55), (.6, .7), (0, .78)], 32)
    q.done()
    q = Part(c, "Stop", (-1.7, -.4, 1.1))                    # and shuts them: dark, flat and square
    q.box("Groove", -.66, .66, -.6, .2, -.66, .66, .1)
    q.done()
    for name, x, z, r in (("NeedleSteam", 4.0, 7.7, 2.45), ("NeedleSpeed", 10.3, 7.9, 2.75)):
        q = Part(c, name, (x, -.68, z))
        q.prism("Groove", [(-.1, -r * .28), (.1, -r * .28), (.075, r * .5), (.02, r * .78), (-.02, r * .78), (-.075, r * .5)], -.025, .025, "y")
        q.cyl("CabBrass", (0, -.05, 0), .2, .12, "y", seg=20, bevel=.03)
        q.done()
