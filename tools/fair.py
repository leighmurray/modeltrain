"""The travelling fair: rides, stalls, the organ, the showman's engine that lights it all, and their wagons. Read by build_models.py,
which builds and exports them with all the rest. What moves is in parts or models of its own; `fairground.gd` works them."""
import math
import random

import bmesh
from mathutils import Matrix, Vector

from __main__ import PI, TAU, Part, both, flesh, planks, span
from places import spoked
from things import person

GAY = ["PillarRed", "BoatBlue", "FairGold", "AwningGreen"]


def turned(p, a, draw, move=(0, 0, 0)):
    """Whatever `draw` adds to a part, turned by `a` about the middle of it."""
    n = len(p.bm.verts)
    draw()
    p.bm.verts.ensure_lookup_table()
    m = Matrix.Translation(move) @ Matrix.Rotation(a, 4, "Z")
    for v in p.bm.verts[n:]:
        v.co = m @ v.co


def bulb(p, at, r=.05):
    p.ball("Lamp", at, r, sub=1)


def bulbs(p, a, b, step, r=.05):
    n = max(1, round(math.dist(a, b) / step))
    for i in range(n + 1):
        bulb(p, [a[k] + (b[k] - a[k]) * i / n for k in range(3)], r)


def fan(p, mats, r0, z0, r1, z1, n, sag=0.0, rows=4, under=None):
    """A round tilt in gores of two colours, sagging a little between its ribs."""
    for k in range(n):
        for mat, low in [(mats[k % len(mats)], 0)] + ([(under, .03)] if under else []):
            t = bmesh.new()
            grid = []
            for j in range(rows + 1):
                u = j / rows
                r, z = r0 + (r1 - r0) * u, z0 + (z1 - z0) * u - sag * math.sin(PI * u) - low
                grid.append([t.verts.new((r * math.cos(TAU * (k + i) / n), r * math.sin(TAU * (k + i) / n), z)) for i in (0, 1)])
            for a, b in zip(grid, grid[1:]):
                f = t.faces.new((a[0], a[1], b[1], b[0]))
                f.normal_update()
                if (f.normal.z < 0) != (low > 0):
                    f.normal_flip()
            p.take(t, mat, True)


def boards(p, n, r, z0, z1, words, face="PaperCream", edge="PillarRed", cap=.4, ink="BoatBlue", lights=True, lean=.0):
    """Rounding boards: painted panels all round the top of a ride, each with a moulding, a crest and a row of bulbs."""
    w = r * math.tan(PI / n)
    for k in range(n):
        def one():
            p.box(face if k % 2 else "FairCream", -w, w, -r - .05, -r + .03, z0, z1, 0)
            p.box(edge, -w, w, -r - .12, -r + .04, z0 - .1, z0 + .04, .02), p.box(edge, -w, w, -r - .12, -r + .04, z1 - .04, z1 + .1, .02)
            p.box("FairGold", -w - .07, -w + .07, -r - .14, -r + .02, z0 - .1, z1 + .14, .03)
            o = [(-w * .94, z1 + .08), (-w * .6, z1 + .2), (-w * .3, z1 + .16), (0, z1 + .46), (w * .3, z1 + .16), (w * .6, z1 + .2), (w * .94, z1 + .08)]
            p.prism("FairGold" if k % 2 else edge, o, -r - .07, -r - .01, "y")
            p.ball("PaperCream", (0, -r - .07, z1 + .22), .08, (1, .4, 1), 1)
            if words[k % len(words)]:
                p.text(ink, words[k % len(words)], (0, -r - .056, (z0 + z1) / 2), cap, -1)
            else:                                   # scrolls and a flower, where there are no words
                m = (z0 + z1) / 2
                for s in (-1, 1):
                    p.tube("PillarRed", [(s * (.12 + .16 * a / 3) * math.cos(a) * (w / 1.0) + s * w * .1, -r - .055, m + (.05 + .07 * a) * math.sin(a)) for a in span(0, 4.2, .6)], .028, 4)
                p.ball("BoatBlue", (0, -r - .05, m), .17, (1, .25, 1), 1), p.ball("FairGold", (0, -r - .08, m), .08, (1, .4, 1), 1)
            if lights:
                for x in span(-w, w, .42)[:-1]:
                    bulb(p, (x, -r - .13, z0 - .02)), bulb(p, (x, -r - .13, z1 + .03))
        turned(p, TAU * (k + .5) / n, one)


def seated(p, at, coat, legs, hair, k=1.0, reach=(.34, .1), astride=0.0, hat=None, down=True):
    """Somebody sitting, facing +X, with the seat at `at`."""
    x, y, z = at
    for s in (-1, 1):
        w = .085 * k + astride
        knee = (x + .36 * k * (1 - astride), y + s * w * 1.25, z - .02 - astride * .6)
        p.tube(legs, [(x, y + s * .07 * k, z + .08 * k), knee, (x + .34 * k * (1 - astride), y + s * w * 1.25, z - .42 * k - astride * .3)] if down else [(x, y + s * .07 * k, z + .08 * k), knee, (x + .74 * k, y + s * w, z + .02)], .07 * k, 7)
        p.ball("Black", (x + (.38 * k * (1 - astride) if down else .78 * k), y + s * w * 1.2, z - .44 * k - astride * .3 if down else z + .06), .07 * k, (1.5, .9, .7) if down else (.8, .9, 1.4), 1)
        p.tube(coat, [(x - .02, y + s * .2 * k, z + .58 * k), (x + reach[0] * .5 * k, y + s * .24 * k, z + .38 * k + reach[1] * .4), (x + reach[0] * k, y + s * .1 * k, z + .42 * k + reach[1])], .05 * k, 6)
        p.ball("Skin", (x + reach[0] * k, y + s * .1 * k, z + .42 * k + reach[1]), .05 * k, sub=1)
    p.lathe(coat, (x, y, z), [(0, 0), (.16 * k, .01), (.16 * k, .3 * k)], "z", 10, 80)
    p.ball(coat, (x, y, z + .43 * k), .2 * k, (.75, 1, 1.35), 1)
    q = 1.0 if k >= 1 else 1.16
    p.ball("Skin", (x + .02, y, z + .86 * k), .103 * k * q, (1, .88, 1.15), 1), p.ball(hair, (x - .015, y, z + .9 * k), .108 * k * q, (1, .95, 1), 1)
    if hat:
        p.lathe(hat, (x, y, z + .93 * k), [(.19 * k, 0), (.19 * k, .015), (.11 * k, .03), (.1 * k, .11 * k), (0, .12 * k)], "z", 12)


def flag(p, x, y, z, mat, h=.9):
    p.tube("White", [(x, y, z), (x, y, z + h)], .025, 5)
    t = bmesh.new()
    q = [[t.verts.new((x + .62 * i / 4, y + .07 * math.sin(i * 1.5), z + h - j * .36)) for i in range(5)] for j in (0, 1)]
    for i in range(4):
        t.faces.new((q[0][i], q[0][i + 1], q[1][i + 1], q[1][i])), t.faces.new((t.verts.new(q[1][i].co), t.verts.new(q[1][i + 1].co), t.verts.new(q[0][i + 1].co), t.verts.new(q[0][i].co)))
    p.take(t, mat, True, False, 180)


def stripes(p, mats, x0, x1, y, z0, z1, n, s=-1, out=0.0):
    """Striped canvas, as thin boards side by side."""
    w = (x1 - x0) / n
    for k in range(n):
        p.box(mats[k % len(mats)], x0 + w * k, x0 + w * (k + 1), y - .02, y + .02, z0, z1, 0)


def valance(p, mats, x0, x1, y, z, n, drop=.34):
    w = (x1 - x0) / n
    for k in range(n):
        o = [(x0 + w * k, z), (x0 + w * (k + 1), z)] + [(x0 + w * (k + .5) + w * .5 * math.cos(a), z - drop * .5 - drop * .5 * math.sin(a)) for a in span(0, PI, .5)]
        p.prism(mats[k % len(mats)], o, y - .018, y + .018, "y")


# --- the rides -------------------------------------------------------------------

def m_gallopers(c):
    """Three abreast gallopers: steps, a centre engine with its chimney up through the top, and everything else on `Spin`."""
    p = Part(c, "Base")
    p.lathe("Planks", (0, 0, -.8), [(7.95, 0), (7.95, .98), (7.35, 1.0), (7.35, 1.2), (2.2, 1.2), (2.2, 0)], "z", 48)
    for k in range(48):
        turned(p, TAU * k / 48, lambda: p.box("PillarRed" if k % 2 else "PaperCream", -.5, .5, -7.99, -7.93, -.3, .17, 0))
    p.lathe("FairGreen", (-.55, 0, 1.55), [(0, -.9), (.62, -.9), (.62, 1.5), (0, 1.55)], "x", 20)            # the engine in the middle
    for x in (-1.0, .2):
        p.lathe("Brass", (x, 0, 1.55), [(.63, 0), (.645, .02), (.645, .09), (.63, .11)], "x", 20)
    p.box("Iron", -1.2, .9, -.55, .55, .4, 1.1, .04)
    p.lathe("Black", (.75, 0, 2.0), [(.2, 0), (.17, .2), (.17, 7.6), (.25, 7.65), (.25, 7.8), (.13, 7.8)], "z", 14)
    p.lathe("FairGold", (0, 0, .4), [(.24, 0), (.24, 7.0)], "z", 12)
    person(c, "Driver", (-1.5, -.5, .4), "CoatNavy", "CoatNavy", "cap", p.obj).done()
    for s in (-1, 1):                                # the organ, in front of it
        for k in range(7):
            h = 1.9 - .16 * abs(k - 3)
            p.cyl("Brass", (-.9 + k * .3, s * 1.45, 1.1 + h / 2), .11, h, seg=10)
        p.box("PaperCream", -1.35, 1.35, *sorted((s * 1.1, s * 1.62)), .4, 1.25, .03), p.box("PillarRed", -1.45, 1.45, *sorted((s * 1.05, s * 1.66)), 1.2, 1.32, .03)
        p.text("BoatBlue", "THE WALTZ", (0, s * 1.63, .85), .26, s)
    p.done()
    p = Part(c, "Spin")
    R = 7.2
    for k in range(36):
        t = bmesh.new()
        a, b = TAU * k / 36, TAU * (k + 1) / 36
        t.faces.new([t.verts.new((r * math.cos(q), r * math.sin(q), .58)) for r, q in ((2.6, a), (R, a), (R, b), (2.6, b))])
        p.take(t, "Planks" if k % 2 else "PlankPale", False)
    p.lathe("PillarRed", (0, 0, .36), [(R - .03, 0), (R + .04, .02), (R + .04, .2), (R - .03, .23)], "z", 48)
    boards(p, 14, 7.7, 6.0, 7.1, ["GALLOPING", None, "HORSES", None, "MERRYMEAD", None, "STEAM  FAIR"], cap=.42)
    fan(p, ["PillarRed", "PaperCream"], 7.65, 7.05, .5, 9.3, 28, .18, 5, "Canvas")
    p.lathe("FairGold", (0, 0, 9.2), [(.55, 0), (.6, .1), (.4, .3), (.34, .3)], "z", 20)
    for k in range(10):                             # the swifts that carry it all
        a = TAU * (k + .5) / 10
        p.tube("BoatBlue", [(.3 * math.cos(a), .3 * math.sin(a), 7.2), (7.6 * math.cos(a), 7.6 * math.sin(a), 6.3)], .07, 5)
        p.tube("Steel", [(4.0 * math.cos(a), 4.0 * math.sin(a), 6.7), (4.0 * math.cos(a), 4.0 * math.sin(a), .58)], .03, 5)
    for k in range(14):
        a = TAU * k / 14
        flag(p, 7.6 * math.cos(a), 7.6 * math.sin(a), 7.2, ["BoatBlue", "White", "PillarRed"][k % 3], .95)
    for k in range(20):                            # looking glasses round the middle
        turned(p, TAU * k / 20, lambda: (p.box("FairGold", -.34, .34, -2.1, -2.06, 3.2, 5.4, .01), p.box("Mirror", -.27, .27, -2.13, -2.08, 3.3, 5.3, 0), bulb(p, (-.34, -2.13, 5.4)), bulb(p, (-.34, -2.13, 3.2))))
    p.done()


def galloper(c, coat, legs, hair, trim, who):
    p = Part(c, "Horse")
    z = 1.15
    trunk = [(-.5, 0, z + .03, .2, .2, .23), (-.2, 0, z, .24, .21, .23), (.12, 0, z - .02, .24, .21, .24), (.42, 0, z + .05, .19, .18, .24)]
    neck = [(.5, 0, z + .14, .17, .12, .2), (.68, 0, z + .4, .13, .08, .15), (.78, 0, z + .6, .11, .075, .12)]
    head = [(.84, 0, z + .64, .12, .08, .11), (1.02, 0, z + .5, .09, .06, .08), (1.13, 0, z + .4, .065, .055, .06)]
    legs_ = []
    for s in (-.11, .11):                           # all four off the ground at once, as the carvers did it
        legs_ += [[(.5, s, z - .08, .11, .08, .14), (.82, s, z - .12, .07, .05, .07), (1.0, s, z - .34, .045, .04, .06), (1.06, s, z - .46, .06, .045, .04)],
                  [(-.55, s, z, .15, .09, .17), (-.82, s, z - .24, .08, .055, .08), (-1.06, s, z - .28, .05, .04, .05), (-1.24, s, z - .42, .06, .045, .045)]]
    flesh(p, [trunk, neck, head, *legs_], lambda q: "Black" if q.z < z - .41 and abs(q.x) > 1.0 else "PaperCream", .035, 1100)
    for k in range(6):
        u = k / 5
        p.ball("FairGold", (.46 + .3 * u, 0, z + .36 + .42 * u), .1, (.9, .55, 1.1), 1)
    p.tube("FairGold", [(-.66, 0, z + .14), (-.9, 0, z + .16), (-1.12, 0, z - .1), (-1.2, 0, z - .3)], .06, 6)
    p.lathe(trim, (-.06, 0, z), [(.235, -.16), (.25, -.14), (.25, .14), (.235, .16)], "x", 14)
    p.box("PillarRed", -.3, .2, -.14, .14, z + .2, z + .29, .04)
    p.lathe(trim, (.36, 0, z + .04), [(.245, -.02), (.255, 0), (.245, .03)], "x", 14)
    p.tube("PillarRed", [(1.05, -.07, z + .46), (.7, -.13, z + .42), (.3, -.1, z + .36)], .014, 4), p.tube("PillarRed", [(1.05, .07, z + .46), (.7, .13, z + .42), (.3, .1, z + .36)], .014, 4)
    p.tube("Brass", [(.24 + .03 * math.cos(a * 3), .03 * math.sin(a * 3), .2 + a) for a in span(0, 5.6, .18)], .04, 5)
    if who:
        seated(p, (-.06, 0, z + .28), coat, legs, hair, .92 if who == 1 else .74, (.3, -.02), .12)
    p.done()


def m_galloper0(c):
    galloper(c, "CoatNavy", "CoatGrey", "Leather", "BoatBlue", 1)


def m_galloper1(c):
    galloper(c, "FlowerYellow", "Skin", "Straw", "AwningGreen", 2)


def m_galloper2(c):
    galloper(c, "", "", "", "FairGold", 0)


SLIDE = (1.05, 10.2, .35, 2.25)                    # the helter-skelter's chute: how far out, its top and bottom, turns; `fairground.gd` has the same


def tower(z):
    return 2.15 - .065 * z


def m_helter_skelter(c):
    """A lighthouse of striped boards with a chute wound round it, and somebody always on the way down."""
    p = Part(c, "Tower")
    n = 16
    for k in range(n):
        o = []
        t = bmesh.new()
        a, b = TAU * (k - .5) / n, TAU * (k + .5) / n
        f = t.faces.new([t.verts.new((tower(z) * math.cos(q), tower(z) * math.sin(q), z)) for z, q in ((-.6, a), (-.6, b), (11.6, b), (11.6, a))])
        p.take(t, ["PillarRed", "PaperCream"][k % 2], False)
    rim = tower(11.6)
    p.lathe("FairGold", (0, 0, 11.5), [(rim, 0), (rim + .32, .12), (rim + .32, .28), (rim, .3)], "z", 32)
    for k in range(8):
        a = TAU * k / 8
        p.cyl("White", (1.2 * math.cos(a), 1.2 * math.sin(a), 12.55), .07, 1.5, seg=8)
        bulb(p, ((rim + .35) * math.cos(a), (rim + .35) * math.sin(a), 11.7), .07), bulb(p, ((rim + .35) * math.cos(a + .39), (rim + .35) * math.sin(a + .39), 11.7), .07)
    p.lathe("Interior", (0, 0, 11.78), [(.9, 0), (.9, 1.5)], "z", 16)
    fan(p, ["PillarRed", "PaperCream"], 1.62, 13.2, .1, 14.6, 16, -.22, 5)
    p.lathe("BoatBlue", (0, 0, 13.05), [(1.3, 0), (1.66, .05), (1.66, .2), (1.3, .2)], "z", 32)
    p.ball("FairGold", (0, 0, 14.65), .16, sub=1), flag(p, 0, 0, 14.7, "BoatBlue", 1.3)
    out, top, low, turns = SLIDE
    steps = 96
    t, u, v = bmesh.new(), bmesh.new(), bmesh.new()
    rows = []
    for i in range(steps + 1):
        w = i / steps
        a, z = -PI / 2 + TAU * turns * (1 - w), top + (low - top) * w
        r = tower(z)
        cut = [(r + .02, z + .25), (r + .12, z + .02), (r + out - .2, z), (r + out, z + .5), (r + out + .07, z + .5), (r + out - .1, z - .12), (r, z - .12)]
        rows.append([(q * math.cos(a), q * math.sin(a), h) for q, h in cut])
        if i % 3 == 0:
            bulb(p, ((r + out + .05) * math.cos(a), (r + out + .05) * math.sin(a), z + .56), .055)
        if i % 8 == 4:
            p.tube("FairGold", [(r * math.cos(a), r * math.sin(a), z - 1.0), ((r + out - .15) * math.cos(a), (r + out - .15) * math.sin(a), z - .1)], .05, 5)
    for a, b in zip(rows, rows[1:]):
        for k in range(len(a)):
            m = (k + 1) % len(a)
            (t if k < 3 else v if k == 3 else u).faces.new([(t if k < 3 else v if k == 3 else u).verts.new(q) for q in (a[k], b[k], b[m], a[m])])
    for b, mat in ((t, "PlankPale"), (u, "BoatBlue"), (v, "FairGold")):
        bmesh.ops.remove_doubles(b, verts=b.verts, dist=.0005)
        b.normal_update()
        for f in b.faces:                            # the bed faces up, the outside outwards
            m = f.calc_center_median()
            want = f.normal.z if mat != "BoatBlue" or abs(f.normal.z) < .8 and False else -f.normal.z if f.normal.z * f.normal.z > .5 else f.normal.x * m.x + f.normal.y * m.y
            if want < 0:
                f.normal_flip()
        p.take(b, mat, True)
    p.box("PaperCream", -2.0, 2.0, -2.5, -2.4, 2.35, 3.25, .02), p.box("FairGold", -2.08, 2.08, -2.48, -2.42, 2.27, 3.33, .02)
    p.text("BoatBlue", "HELTER SKELTER", (0, -2.51, 2.8), .32, -1)
    p.prism("Interior", [(-.6, 0), (.6, 0), (.6, 1.4)] + [(.6 * math.cos(a), 1.4 + .55 * math.sin(a)) for a in span(0, PI, .3)] + [(-.6, 1.4)], -2.22, -2.0, "y")
    for k in (-1, 0, 1):
        p.box("Planks", -1.0, 1.0, -2.95 + .25 * k, -2.0, -.4, .12 * (k + 2), .01)
    for k, (x, y) in enumerate(((3.1, -2.2), (3.35, -2.2))):      # a heap of mats
        for j in range(5):
            p.box("Sack", x - .45, x + .45, y - .7 * k - .3, y - .7 * k + .3, .07 * j, .07 * j + .06, .01)
    p.done()


def m_slider(c):
    """On a mat, going down with both legs out, facing +X."""
    p = Part(c, "Slider")
    p.box("Sack", -.3, .75, -.22, .22, 0, .05, .01)
    seated(p, (0, 0, .05), "CoatRed", "CoatGrey", "Leather", .8, (.3, .25), 0, None, False)
    p.done()


def m_big_wheel(c):
    """Twelve cars between two rims, on A-frames, with the engine beside it. The wheel turns about Y."""
    p = Part(c, "Frame")
    H = 7.9
    for s in (-1, 1):
        for x in (-3.9, 3.9):
            p.tube("BoatBlue", [(x, s * 1.55, -.3), (0, s * 1.25, H)], .13, 6)
        for z in (2.2, 4.6):
            w = 3.9 * (1 - z / H)
            p.tube("BoatBlue", [(-w, s * 1.47, z), (w, s * 1.47, z)], .07, 6)
        p.tube("BoatBlue", [(-2.8, s * 1.5, 2.2), (1.63, s * 1.4, 4.6)], .05, 5), p.tube("BoatBlue", [(2.8, s * 1.5, 2.2), (-1.63, s * 1.4, 4.6)], .05, 5)
        bulbs(p, (-3.8, s * 1.66, .2), (-.1, s * 1.4, H - .1), .5, .055), bulbs(p, (3.8, s * 1.66, .2), (.1, s * 1.4, H - .1), .5, .055)
    p.cyl("Iron", (0, 0, H), .17, 3.2, "y", seg=12)
    p.box("Planks", -4.3, 4.3, -1.9, 1.9, -.5, .12, .03)
    p.box("Planks", -1.3, 1.3, -2.9, -1.0, .1, .5, .02), p.box("Planks", -1.3, 1.3, -3.3, -2.9, -.3, .28, .02)
    p.box("PaperCream", -2.2, 2.2, -2.02, -1.94, 1.4, 2.2, .02), p.box("PillarRed", -2.28, 2.28, -2.0, -1.95, 1.32, 2.28, .02), p.text("BoatBlue", "THE BIG WHEEL", (0, -2.03, 1.8), .34, -1)
    for x in (-2.1, 2.1):
        p.tube("PillarRed", [(x, -1.97, .1), (x, -1.97, 1.4)], .05, 6)
    p.box("FairGreen", 2.6, 4.0, -1.0, .6, .12, 1.15, .05), p.cyl("Black", (3.7, .2, 1.6), .07, .9, seg=8), p.cyl("PillarRed", (3.1, -1.1, .7), .42, .1, "y", seg=20)
    p.done()
    p = Part(c, "Wheel", (0, 0, H))
    R = 6.3
    for s in (-.85, .85):
        ring = [(R * math.cos(a), s, R * math.sin(a)) for a in span(0, TAU, TAU / 48)]
        p.tube("PaperCream", ring, .07, 5), p.tube("PillarRed", [(q[0] * .62, s, q[2] * .62) for q in ring], .05, 5)
        for k in range(12):
            a = TAU * k / 12
            x, z = math.cos(a), math.sin(a)
            p.tube("PillarRed", [(0, s, 0), (R * x, s, R * z)], .055, 5)
            b = TAU * (k + 1) / 12
            p.tube("PaperCream", [(R * .62 * x, s, R * .62 * z), (R * math.cos((a + b) / 2), s, R * math.sin((a + b) / 2)), (R * .62 * math.cos(b), s, R * .62 * math.sin(b))], .03, 4)
            for r in span(1.2, R - .4, .75):
                bulb(p, (r * x, s * 1.09, r * z), .05)
            for j in range(4):
                e = a + TAU * j / 48
                bulb(p, (R * math.cos(e), s * 1.1, R * math.sin(e)), .06)
        p.cyl("FairGold", (0, s, 0), .5, .12, "y", seg=20)
    for k in range(12):
        a = TAU * k / 12
        p.cyl("Steel", (R * math.cos(a), 0, R * math.sin(a)), .045, 1.75, "y", seg=6)
    p.done()


def wheel_car(c, mat, people):
    """Hangs from its pin, which is the origin. Two sit side by side, facing +X."""
    p = Part(c, "Car")
    for s in (-.68, .68):
        p.tube("Steel", [(0, s, 0), (-.12, s, -.55), (-.3, s, -1.1)], .03, 5)
        p.prism(mat, [(-.5, -.55), (-.42, -1.35), (.5, -1.35), (.62, -1.0), (.1, -.85), (-.25, -.5)], s - .03, s + .03, "y")
    p.box(mat, -.5, -.43, -.68, .68, -1.35, -.4, .02), p.box(mat, -.45, .5, -.68, .68, -1.38, -1.3, .01), p.box("Leather", -.43, .05, -.64, .64, -1.16, -1.06, .03)
    p.tube("Brass", [(.3, -.68, -.72), (.34, 0, -.72), (.3, .68, -.72)], .03, 5)
    for y, q in people:
        seated(p, (-.22, y, -1.06), *q)
    p.done()


def m_wheel_car0(c):
    wheel_car(c, "BoatBlue", [(-.32, ("CoatNavy", "CoatGrey", "Leather", .95, (.5, -.1))), (.32, ("FlowerPink", "Skin", "Straw", .92, (.5, -.1)))])


def m_wheel_car1(c):
    wheel_car(c, "PillarRed", [(-.3, ("FlowerYellow", "Skin", "Leather", .75, (.6, .05))), (.3, ("CoatTan", "CoatGrey", "Leather", .95, (.5, -.1), 0, "CoatGrey"))])


def m_wheel_car2(c):
    wheel_car(c, "FairGreen", [])


def m_chair_o_planes(c):
    p = Part(c, "Base")
    p.lathe("Planks", (0, 0, -.6), [(3.3, 0), (3.3, .85), (0, .86)], "z", 32)
    for k in range(32):
        turned(p, TAU * k / 32, lambda: p.box("PillarRed" if k % 2 else "PaperCream", -.32, .32, -3.34, -3.28, -.3, .24, 0))
    for k in range(10):
        a = TAU * k / 10
        turned(p, a, lambda: (p.box("FairCream", -.31, .31, -.98, -.9, .25, 2.5, 0), p.box("FairGold", -.34, -.28, -1.02, -.92, .25, 2.5, 0), p.box("BoatBlue" if k % 2 else "PillarRed", -.2, .2, -1.0, -.97, .6, 2.1, 0)))
    p.lathe("FairGold", (0, 0, 2.45), [(.95, 0), (1.1, .08), (1.1, .2), (.3, .25)], "z", 20)
    p.cyl("PillarRed", (0, 0, 4.6), .28, 4.6, seg=14)
    p.done()
    p = Part(c, "Spin", (0, 0, 7.0))
    for k in range(12):
        def one():
            p.box("BoatBlue" if k % 2 else "PillarRed", -.34, .34, -.75, -.7, -3.2, -.9, 0, Matrix.Rotation(0, 3, "X"))
            p.prism("FairCream" if k % 2 else "PaperCream", [(-.75, -3.2), (-2.5, -.75), (-.7, -.75)], -.03, .03, "x")
            p.tube("FairGold", [(0, -.7, -2.9), (0, -3.9, -.65)], .05, 5)
            bulbs(p, (0, -.95, -2.9), (0, -3.6, -.95), .5, .05)
        turned(p, TAU * k / 12, one)
    boards(p, 12, 4.0, -.55, .35, ["CHAIR", "O", "PLANES", None], cap=.34)
    fan(p, ["BoatBlue", "PaperCream"], 3.95, .33, .1, 1.5, 24, .1, 4, "Canvas")
    p.ball("FairGold", (0, 0, 1.55), .16, sub=1), flag(p, 0, 0, 1.6, "PillarRed", 1.0)
    p.done()


def plane(c, coat, hair, k):
    """A chair on its chains, hung from the origin."""
    p = Part(c, "Chair")
    for x in (-.12, .2):
        for y in (-.24, .24):
            p.tube("Steel", [(0, y * .6, 0), (x, y, -4.5), (x, y, -5.0)], .014, 4)
    p.box("PillarRed", -.18, .24, -.25, .25, -5.05, -4.98, .01), p.box("BoatBlue", -.2, -.15, -.25, .25, -5.0, -4.6, .01)
    if coat:
        seated(p, (0, 0, -4.98), coat, "CoatGrey" if k > .9 else "Skin", hair, k, (.14, .15))
    p.done()


def m_chair0(c):
    plane(c, "CoatTan", "Leather", .95)


def m_chair1(c):
    plane(c, "FlowerPink", "Straw", .78)


def m_chair2(c):
    plane(c, "", "", 1)


def m_swing_boats(c):
    """Three boats under one beam, each with two in it hauling on striped ropes."""
    p = Part(c, "Frame")
    H = 4.7
    for x in (-4.5, -1.5, 1.5, 4.5):
        for s in (-1, 1):
            p.tube("PaperCream", [(x, s * 1.9, -.3), (x, 0, H + .05)], .09, 6)
            p.tube("PillarRed", [(x, s * 1.9 * .55, H * .45), (x, s * 1.9 * .45, H * .55)], .1, 6)
        p.tube("PaperCream", [(x, -1.05, 2.1), (x, 1.05, 2.1)], .06, 6)
    p.cyl("PaperCream", (0, 0, H), .11, 9.5, "x", seg=10)
    p.box("PaperCream", -4.6, 4.6, -.1, .02, H + .15, H + .95, .02), p.box("PillarRed", -4.68, 4.68, -.08, 0, H + .07, H + 1.03, .02)
    p.text("BoatBlue", "SWING  BOATS", (0, -.11, H + .55), .46, -1)
    bulbs(p, (-4.6, -.12, H + 1.05), (4.6, -.12, H + 1.05), .46, .055), bulbs(p, (-4.6, -.12, H + .05), (4.6, -.12, H + .05), .46, .055)
    for x in (-4.5, 4.5):
        flag(p, x, 0, H + 1.0, "BoatBlue", 1.0)
    for s in (-1, 1):
        for x0, x1 in ((-4.5, -1.5), (-1.5, 1.5), (1.5, 4.5)):
            if s > 0:
                p.tube("Rope", [(x0, 2.3, .8), ((x0 + x1) / 2, 2.3, .65), (x1, 2.3, .8)], .03, 4), p.tube("PillarRed", [(x0, 2.3, -.2), (x0, 2.3, .9)], .04, 5)
    p.done()
    for k in range(3):
        b = Part(c, "Boat%d" % k, (-3 + 3 * k, 0, H))
        mat = ["PillarRed", "BoatBlue", "FairGreen"][k]
        t = bmesh.new()
        rows = []
        for y in span(-1.45, 1.45, .29):
            u = abs(y) / 1.45
            w, z = .55 * math.sqrt(max(0, 1 - u ** 2.4)) + .04, -3.75 + .85 * u ** 2.2
            rows.append([(-w, y, z + .62 - .1 * u), (-w * .8, y, z + .16), (0, y, z), (w * .8, y, z + .16), (w, y, z + .62 - .1 * u)])
        for q, n in zip(rows, rows[1:]):
            for i in range(4):
                for o in (1, -1):
                    t.faces.new([t.verts.new(Vector(v) + Vector((0, 0, .02 if o < 0 else 0))) for v in ((q[i], q[i + 1], n[i + 1], n[i])[::o])])
        b.take(t, mat, False)
        for s in (-1, 1):
            b.tube("FairGold", [r[0 if s < 0 else 4] for r in rows], .04, 5)
            b.tube("Steel", [(0, 0, 0), (s * .5, .95, -3.0)], .03, 5), b.tube("Steel", [(0, 0, 0), (s * .5, -.95, -3.0)], .03, 5)
            b.box("Planks", -.42, .42, s * 1.0 - .17, s * 1.0 + .17, -3.3, -3.24, .01)
            turned(b, -s * PI / 2, lambda: seated(b, (-.98, 0, -3.24), ["CoatNavy", "FlowerYellow", "CoatRed"][(k + (s > 0)) % 3], "CoatGrey" if s > 0 else "Skin", "Leather" if s > 0 else "Straw", .85, (.34, .35)))
            b.tube("Rope", [(0, -s * .1, -.3), (0, s * .68, -2.5)], .025, 4)
        b.done()


def m_dodgems(c):
    """The track, open to the sky, with the live net on its posts and boards all round."""
    p = Part(c, "Track")
    X, Y, H = 8.6, 5.4, 3.5
    p.box("Planks", -X - .7, X + .7, -Y - .7, Y + .7, -.6, .25, .02)
    p.box("TrackPlate", -X, X, -Y, Y, .2, .32, 0)
    for x in span(-X, X, 17.2 / 7)[1:-1]:
        p.box("Groove", x - .015, x + .015, -Y, Y, .32, .325, 0)
    for s in (-1, 1):
        p.box("PillarRed", -X - .1, X + .1, *sorted((s * Y, s * (Y + .18))), .25, .62, .02), p.box("PillarRed", *sorted((s * X, s * (X + .18))), -Y, Y, .25, .62, .02)
        for x in span(-X, X, 17.2 / 4):
            p.tube("PaperCream", [(x, s * (Y + .3), .2), (x, s * (Y + .3), H)], .1, 8)
            p.tube("PillarRed", [(x + .1 * math.cos(a * 5), s * (Y + .3) + .1 * math.sin(a * 5), .3 + a) for a in span(0, H - .4, .2)], .025, 4)
        for z0, z1, mat, d in ((H, H + .95, "PaperCream", 0), (H - .1, H + .04, "PillarRed", .06), (H + .91, H + 1.05, "PillarRed", .06)):
            p.box(mat, -X - .5, X + .5, *sorted((s * (Y + .3 - d), s * (Y + .42 + d))), z0, z1, .02), p.box(mat, *sorted((s * (X + .38 - d), s * (X + .5 + d))), -Y - .3, Y + .3, z0, z1, .02)
        for x in (-5.8, 0, 5.8):
            p.text("BoatBlue", "DODGEMS", (x, s * (Y + .43), H + .48), .48, s)
        for x in (-2.9, 2.9):
            for a in range(8):
                p.tube("FairGold", [(x + .12 * math.cos(TAU * a / 8), s * (Y + .44), H + .48 + .12 * math.sin(TAU * a / 8)), (x + .4 * math.cos(TAU * a / 8), s * (Y + .44), H + .48 + .4 * math.sin(TAU * a / 8))], .035, 4)
        for z in (H - .05, H + 1.0):
            bulbs(p, (-X - .5, s * (Y + .52), z), (X + .5, s * (Y + .52), z), .5, .055), bulbs(p, (s * (X + .6), -Y, z), (s * (X + .6), Y, z), .5, .055)
    for x in span(-X, X, 17.2 / 16):
        p.tube("Steel", [(x, -Y - .3, H), (x, Y + .3, H)], .012, 3)
    for y in span(-Y, Y, 10.8 / 10):
        p.tube("Steel", [(-X - .4, y, H), (X + .4, y, H)], .012, 3)
    p.done()


def dodgem(c, mat, people):
    """Facing +X, with its pole up to the net."""
    p = Part(c, "Car")
    o = [(1.0 * math.cos(a) * (1.0 if math.cos(a) > 0 else .92), .62 * math.sin(a)) for a in span(0, TAU, TAU / 24)[:-1]]
    p.prism("Rubber", o, .08, .26, "z", .04)
    p.prism(mat, [(x * .92, y * .9) for x, y in o], .2, .5, "z", .06)
    p.ball(mat, (.5, 0, .5), .46, (1, .98, .55)), p.ball("FairGold", (.93, 0, .5), .1, (.6, 1, 1), 1)
    p.box(mat, -.9, -.72, -.45, .45, .4, 1.0, .07), p.box("Leather", -.7, -.3, -.42, .42, .48, .6, .04)
    p.tube("Steel", [(-.85, 0, .5), (-.88, 0, 3.15), (-.8, 0, 3.2)], .03, 5)
    p.tube("Black", [(.2 + .03 * math.cos(a), .14 * math.cos(a), .84 + .12 * math.sin(a)) for a in span(0, TAU, .5)], .022, 4)
    for y, q in people:
        seated(p, (-.48, y, .58), *q)
    p.done()


def m_dodgem0(c):
    dodgem(c, "BoatBlue", [(-.2, ("CoatTan", "CoatGrey", "Leather", .9, (.6, -.12))), (.22, ("FlowerPink", "Skin", "Straw", .8, (.3, .1)))])


def m_dodgem1(c):
    dodgem(c, "PillarRed", [(0, ("CoatNavy", "CoatGrey", "Leather", .92, (.6, -.12)))])


def m_dodgem2(c):
    dodgem(c, "FlowerYellow", [(0, ("CoatRed", "CoatGrey", "Straw", .78, (.68, -.02)))])


# --- stalls and sideshows ----------------------------------------------------------

def booth(p, w, d, h, words, cap=.4, colours=("PillarRed", "PaperCream"), counter=True):
    """An oblong stall, open at the front, with a striped tilt, a painted fascia and bulbs."""
    for s in (-1, 1):
        p.box("PaperCream", s * w - .06, s * w + .06, -d, d, 0, h, .01)
        for x in (-d + .05, d - .05):
            p.box("FairGold", s * w - .1, s * w + .1, x - .09, x + .09, -.3, h, .02)
    stripes(p, colours, -w, w, d, 0, h, 12)
    n = 12
    for k in range(n):                               # the tilt, sloping to the back, in stripes
        a, b = -w - .25 + (2 * w + .5) * k / n, -w - .25 + (2 * w + .5) * (k + 1) / n
        t = bmesh.new()
        t.faces.new([t.verts.new(q) for q in ((a, -d - .3, h + .55), (b, -d - .3, h + .55), (b, 0, h + 1.0), (a, 0, h + 1.0))]), t.faces.new([t.verts.new(q) for q in ((a, 0, h + 1.0), (b, 0, h + 1.0), (b, d + .2, h - .1), (a, d + .2, h - .1))])
        t.normal_update()
        for f in t.faces:
            if f.normal.z < 0:
                f.normal_flip()
        p.take(t, colours[k % 2], False)
    p.box("Canvas", -w - .2, w + .2, -d - .25, d + .15, h - .12, h - .08, 0)
    for s in (-1, 1):
        p.prism("PaperCream", [(-d - .3, h - .1), (-d - .3, h + .54), (0, h + .99), (d + .2, h - .1)], s * (w + .2) - .02, s * (w + .2) + .02)
    p.box("PaperCream", -w - .25, w + .25, -d - .36, -d - .28, h - .15, h + .6, .02), p.box("FairGold", -w - .32, w + .32, -d - .34, -d - .27, h - .22, h + .67, .02)
    p.text("BoatBlue", words, (0, -d - .37, h + .22), cap, -1)
    bulbs(p, (-w - .25, -d - .4, h + .68), (w + .25, -d - .4, h + .68), .45, .05), bulbs(p, (-w - .25, -d - .4, h - .22), (w + .25, -d - .4, h - .22), .45, .05)
    valance(p, colours[::-1], -w - .2, w + .2, -d - .24, h - .2, 12, .3)
    if counter:
        stripes(p, ("BoatBlue", "PaperCream"), -w, w, -d, 0, .95, 12), p.box("Planks", -w, w, -d - .12, -d + .22, .95, 1.03, .01)


def m_coconut_shy(c):
    p = Part(c, "Stall")
    booth(p, 2.7, 1.9, 2.5, "COCONUTS", .46, counter=False)
    p.box("PillarRed", -2.7, 2.7, -2.5, -2.4, 0, .5, .02)
    for k in range(5):
        x = -2.0 + k
        p.tube("PaperCream" if k % 2 else "PillarRed", [(x, .7, -.2), (x, .7, 1.1 + .18 * (k % 2))], .06, 6), p.lathe("PaperCream", (x, .7, 1.1 + .18 * (k % 2)), [(.02, 0), (.13, .1), (.15, .16), (.1, .1)], "z", 10)
    for k in range(7):
        p.ball("PlankPale", (-2.45 + .17 * (k % 4), -2.3 + .15 * (k // 4), .08), .075, sub=1)
    p.done()
    for k in range(5):
        q = Part(c, "Nut%d" % k, (-2.0 + k, .7, 1.33 + .18 * (k % 2)))
        q.ball("Coconut", (0, 0, 0), .15, (1, 1, 1.15), 2, .05, k)
        q.done()
    person(c, "Thrower", (.3, -3.6, 0), "CoatTan", "CoatGrey", "CoatGrey", pose=.16).done()
    person(c, "Keeper", (2.95, -1.6, 0), "FairGreen", "CoatGrey", "cap", pose=.05).done()
    q = Part(c, "Wood", (.3, -3.4, 1.3))
    q.ball("PlankPale", (0, 0, 0), .08, sub=1)
    q.done()


def m_hoopla(c):
    """A round stall, with somebody in the middle and the prizes on their blocks."""
    p = Part(c, "Stall")
    n, R = 12, 2.1
    for k in range(n):
        def one():
            w = R * math.tan(PI / n)
            p.box(("PillarRed", "PaperCream")[k % 2], -w, w, -R - .02, -R + .02, -.3, .92, 0), p.box("Planks", -w, w, -R - .1, -R + .28, .92, 1.0, .01)
            if k % 3 == 0:
                p.box("FairGold", -w - .05, -w + .05, -R - .04, -R + .04, -.3, 2.7, .01)
        turned(p, TAU * (k + .5) / n, one)
    boards(p, 12, 2.45, 2.6, 3.15, ["HOOPLA", None], cap=.26)
    fan(p, ["PaperCream", "BoatBlue"], 2.45, 3.1, .08, 4.5, 24, .18, 5, "Canvas")
    p.ball("FairGold", (0, 0, 4.5), .1, sub=1), flag(p, 0, 0, 4.5, "PillarRed", .8)
    r = random.Random(5)
    for k in range(11):
        a, d = TAU * k / 11, r.uniform(1.1, 1.6)
        x, y = d * math.cos(a), d * math.sin(a)
        p.cyl("PaperCream", (x, y, .8), .14, .25, seg=10)
        mat = ("FairGold", "FlowerPink", "BoatBlue", "Teddy")[k % 4]
        if k % 4 == 3:
            p.ball(mat, (x, y, 1.05), .12, sub=1), p.ball(mat, (x, y, 1.23), .085, sub=1)
        else:
            p.lathe(mat, (x, y, .92), [(.0, 0), (.06, 0), (.03, .06), (.09, .16), (.06, .28), (.0, .28)], "z", 10)
    p.box("Planks", -1.7, 1.7, -1.7, 1.7, .6, .68, 0)
    p.done()
    person(c, "Keeper", (0, 0, .3), "CoatRed", "CoatRed", "", skirt=True, hair="Straw").done()
    for k in range(3):
        q = Part(c, "Hoop%d" % k, (0, -2.9, 1.2))
        q.tube("PlankPale", [(.15 * math.cos(a), .15 * math.sin(a), 0) for a in span(0, TAU, .4)], .02, 4)
        q.done()
    person(c, "Player", (.2, -3.1, 0), "FlowerPink", "", "", skirt=True, hair="Leather", pose=0).done()


def m_shooting_gallery(c):
    p = Part(c, "Stall")
    booth(p, 3.1, 1.5, 2.5, "RIFLES", .5, ("BoatBlue", "PaperCream"))
    p.box("FairGreen", -3.0, 3.0, 1.3, 1.45, 0, 2.5, 0)
    for z, d in ((1.15, 1.0), (1.75, 1.2)):
        for k in range(20):
            p.ball("BoatBlue", (-2.95 + .31 * k, d, z), .13, (1, .3, 1), 1)
        p.box("BoatBlue", -3.0, 3.0, d - .03, d + .03, z - .5, z, 0)
    for k in range(7):
        x = -2.4 + .8 * k
        p.lathe("PaperCream", (x, 1.28, 2.2), [(.0, -.03), (.16, -.03), (.16, 0), (0, 0)], "y", 14), p.lathe("PillarRed", (x, 1.25, 2.2), [(.0, -.02), (.08, -.02), (.08, 0), (0, 0)], "y", 10)
    for x in (-1.9, 1.9):
        p.tube("Leather", [(x, -1.2, 1.08), (x + .1, -1.55, 1.1)], .05, 6), p.tube("Iron", [(x + .1, -1.55, 1.1), (x + .2, -2.1, 1.12)], .025, 5)
    p.done()
    for row, (z, d) in enumerate(((1.15, 1.08), (1.75, 1.28))):
        for k in range(5):
            q = Part(c, "Duck%d" % (row * 5 + k), (-2.4 + 1.2 * k, d - .05, z))
            s = 1 if row else -1
            q.ball("FlowerYellow", (0, 0, .15), .15, (1.25, .3, .8), 1), q.ball("FlowerYellow", (s * .14, 0, .32), .085, (1, .4, 1), 1), q.box("FruitOrange", *sorted((s * .2, s * .3)), -.015, .015, .29, .34, 0)
            q.done()
    q = person(c, "Shot", (0, -2.35, 0), "CoatNavy", "CoatGrey", "CoatGrey", pose=.14, arms=False)
    q.tube("CoatNavy", [(.05, -.2, 1.4), (.25, -.18, 1.25), (.42, -.04, 1.42)], .05, 6), q.tube("CoatNavy", [(.05, .2, 1.4), (.3, .16, 1.3), (.6, .03, 1.42)], .05, 6)
    q.tube("Leather", [(.1, 0, 1.4), (.45, 0, 1.47)], .045, 6), q.tube("Iron", [(.45, 0, 1.48), (1.15, 0, 1.5)], .022, 5)
    q.done()


def m_striker(c):
    """Try your strength: hit the pad hard enough and the slider rings the bell."""
    p = Part(c, "Tower")
    p.box("PillarRed", -.42, .42, -.1, .1, -.3, 7.2, .03), p.box("PaperCream", -.34, .34, -.13, -.08, .7, 7.0, .01), p.box("Iron", -.03, .03, -.17, -.12, .6, 7.1, 0)
    p.box("BoatBlue", -.95, .95, -.12, .12, 7.15, 8.0, .03), p.text("PaperCream", "STRENGTH", (0, -.13, 7.58), .26, -1)
    for k, w in enumerate(("100", "200", "300", "400", "500")):
        p.text("BoatBlue", w, (-.19, -.135, 1.7 + k * 1.1), .15, -1), p.box("PillarRed", .06, .3, -.14, -.13, 1.68 + k * 1.1, 1.72 + k * 1.1, 0)
    for s in (-1, 1):
        bulbs(p, (s * .44, -.1, .8), (s * .44, -.1, 7.0), .5, .055)
        p.tube("Steel", [(s * .4, 0, 6.5), (s * 1.6, .9, -.2)], .03, 5)
    p.box("Planks", -.6, .6, -1.6, .2, -.3, .14, .02), p.cyl("Rubber", (0, -1.2, .2), .22, .14, seg=16)
    for x in (-.25, .25):
        bulb(p, (x, -.12, 8.05), .06)
    p.done()
    q = Part(c, "Puck", (0, -.16, .75))
    q.box("Brass", -.12, .12, -.03, .03, -.07, .07, .01)
    q.done()
    q = Part(c, "Bell", (0, -.05, 8.1))
    q.lathe("Brass", (0, 0, 0), [(.3, 0), (.24, .1), (.18, .28), (.05, .34), (0, .34)], "z", 18)
    q.done()
    m = person(c, "Man", (0, -2.25, 0), "White", "CoatNavy", "", pose=.18, arms=False)
    m.done()
    q = Part(c, "Mallet", (0, -2.25, 1.35), None)      # it swings from his shoulders, towards -X here; the game turns him
    for y in (-.2, .2):
        q.tube("White", [(0, y, .05), (.3, y * .7, .0), (.55, 0, 0)], .052, 6)
    q.tube("PlankPale", [(.4, 0, 0), (1.5, 0, 0)], .03, 5), q.cyl("Wood", (1.5, 0, 0), .15, .42, "z", seg=12)
    q.done()


def m_punch_and_judy(c):
    p = Part(c, "Booth")
    stripes(p, ("PillarRed", "PaperCream"), -.95, .95, -.8, -.3, 1.9, 9)
    for s in (-1, 1):
        turned(p, s * PI / 2, lambda: stripes(p, ("PillarRed", "PaperCream"), -.8, .8, -.95, -.3, 4.0, 7))
    stripes(p, ("PillarRed", "PaperCream"), -.95, .95, .8, -.3, 4.0, 9)
    p.box("BoatBlue", -.8, .8, .3, .36, 1.9, 3.4, 0), p.box("Planks", -1.1, 1.1, -1.05, -.75, 1.86, 1.95, .01)
    gable = [(-1.15, 3.2), (-1.15, 3.75), (-.95, 3.98), (-.7, 3.9), (-.5, 4.1)] + [(.5 * math.cos(a), 4.1 + .42 * math.sin(a)) for a in span(PI, 0, -PI / 10)] + [(.5, 4.1), (.7, 3.9), (.95, 3.98), (1.15, 3.75), (1.15, 3.2)]
    p.prism("BoatBlue", gable, -.88, -.78, "y"), p.tube("FairGold", [(x, -.89, z) for x, z in gable + gable[:1]], .045, 6)
    p.text("PaperCream", "PUNCH & JUDY", (0, -.89, 3.48), .2, -1)
    for s in (-1, 1):
        p.tube("FairGold", [(s * (.72 + .2 * (1 - t) * math.cos(9 * t)), -.89, 3.78 + .13 * (1 - t) * math.sin(9 * t)) for t in span(0, 1, .07)], .022, 4)
    p.lathe("PillarRed", (0, -.89, 4.2), [(0, -.03), (.2, 0), (.2, .03), (0, .03)], "y", 18), p.ball("FairGold", (0, -.91, 4.2), .1, (1, .4, 1), 2)
    for k in range(7):                                  # the cloth on the playboard, in swags, with a fringe
        x = -.96 + .32 * k
        p.prism("BoatBlue", [(x - .16, 1.86)] + [(x - .16 * math.cos(a), 1.6 - .1 * math.sin(a)) for a in span(0, PI, PI / 8)] + [(x + .16, 1.86)], -1.1, -1.07, "y")
        p.tube("FairGold", [(x - .16 * math.cos(a), -1.1, 1.6 - .1 * math.sin(a)) for a in span(0, PI, PI / 8)], .02, 4)
    p.box("Canvas", -.95, .95, -.8, .8, 3.95, 4.02, 0)
    for s in (-1, 1):
        for z in span(1.95, 3.2, .2):
            p.ball("PillarRed", (s * (.94 - .16 * math.sin((z - 1.95) / 1.25 * PI)), -.78, z), .1, (1, .4, 1.1), 1)
    for k, (x, y) in enumerate(((-1.3, -3.4), (-.6, -3.1), (.1, -3.5), (.75, -3.1), (1.4, -3.5), (-.9, -4.1), (.45, -4.2))):
        def one():
            seated(p, (0, 0, .03), ("CoatNavy", "FlowerYellow", "CoatRed", "FlowerPink", "CoatGrey")[k % 5], "Skin", ("Leather", "Straw")[k % 2], .7, (.3, -.2), 0, None, False)
        turned(p, PI / 2 + .1 * (k % 3 - 1), one, (x, y, 0))
    p.done()
    for name, x, coat in (("Punch", -.35, "PillarRed"), ("Judy", .35, "BoatBlue")):
        q = Part(c, name, (x, -.55, 1.95))
        q.lathe(coat, (0, 0, 0), [(.16, 0), (.12, .3), (0, .36)], "z", 10), q.ball("Skin", (0, 0, .44), .12, sub=1)
        q.ball("Skin", (.1 if x < 0 else -.1, 0, .43), .05, (1.5, 1, 1), 1)
        if x < 0:
            q.lathe("PillarRed", (0, 0, .5), [(.12, 0), (.08, .12), (0, .3)], "z", 8), q.tube("PlankPale", [(.1, -.06, .25), (.34, -.06, .62)], .025, 5)
        else:
            q.ball("White", (0, .02, .49), .13, sub=1)
        q.done()


def m_toffee_stall(c):
    p = Part(c, "Stall")
    booth(p, 1.9, 1.1, 2.3, "TOFFEE  APPLES", .27, ("FairGreen", "PaperCream"))
    for j in range(3):
        for k in range(9):
            x, y, z = -1.5 + .37 * k, -1.0 + .13 * j, 1.06 + .1 * j
            p.ball("Toffee", (x, y, z + .1), .085, sub=1), p.tube("PlankPale", [(x, y, z + .15), (x, y, z + .36)], .014, 4)
    p.cyl("Copper", (1.0, .3, 1.2), .36, .4, seg=16), p.box("Planks", -1.6, 1.6, 0, .7, .9, 1.0, .01)
    person(c, "Keeper", (-.3, .1, 0), "White", "White", "", p.obj, skirt=True).done()
    p.done()


def m_fair_organ(c):
    """A show organ on its truck: a carved and gilded front, ranks of pipes, drums, and a bandmaster who beats time."""
    p = Part(c, "Organ")
    p.box("PillarRed", -3.3, 3.3, -.7, 1.4, .7, 4.6, .03), p.box("Planks", -3.4, 3.4, -1.3, 1.5, .5, .72, .02)
    p.box("FairGreen", -3.3, 3.3, .0, 1.3, 4.6, 4.75, .03)
    for x in (-2.4, 2.4):
        for y in (-.6, 1.1):
            p.lathe("FairGold", (x, y, .42), [(.12, -.1), (.42, -.1), (.42, .1), (.12, .1)], "y", 18)
    for x0, x1, h in ((-3.2, -2.1, 2.4), (-1.0, 1.0, 2.8), (2.1, 3.2, 2.4)):       # three bays of pipes between gilded columns
        n = 9 if x0 == -1.0 else 6
        p.box("Interior", x0, x1, -.74, -.7, 1.5, 4.3, 0)
        for k in range(n):
            x = x0 + (x1 - x0) * (k + .5) / n
            l = h - .9 * abs((k + .5) / n - .5)
            p.cyl("Brass", (x, -.84, 1.5 + l / 2), (x1 - x0) / n * .42, l, seg=10), p.box("Groove", x - .03, x + .03, -.84 - (x1 - x0) / n * .44, -.84, 1.75, 1.82, 0)
    for x in (-3.3, -2.0, -1.1, 1.1, 2.0, 3.3):
        p.tube("PaperCream", [(x, -.95, 1.2), (x, -.95, 4.4)], .1, 10), p.tube("FairGold", [(x + .11 * math.cos(a * 4), -.95 + .11 * math.sin(a * 4), 1.3 + a) for a in span(0, 3.0, .2)], .025, 4)
        p.ball("FairGold", (x, -.95, 4.5), .17, sub=1), p.ball("FairGold", (x, -.95, 1.2), .15, (1, 1, .7), 1)
    for s in (-1, 1):
        p.cyl("PaperCream", (s * 1.55, -.95, 2.0), .38, .3, "y", seg=20), p.lathe("PillarRed", (s * 1.55, -.95, 2.0), [(.37, -.17), (.41, -.17), (.41, -.1), (.37, -.1)], "y", 20)
    o = [(-3.6, 4.5), (-3.5, 5.0), (-2.7, 5.25), (-2.1, 5.0), (-1.3, 5.3), (-.9, 5.9), (0, 6.3), (.9, 5.9), (1.3, 5.3), (2.1, 5.0), (2.7, 5.25), (3.5, 5.0), (3.6, 4.5)]
    p.prism("PaperCream", o, -1.02, -.9, "y"), p.tube("FairGold", [(x, -1.03, z) for x, z in o], .07, 6), p.tube("PillarRed", [(x * .93, -1.03, 4.5 + (z - 4.5) * .8) for x, z in o], .035, 5)
    p.text("BoatBlue", "THE  MERRYMEAD  ORGAN", (0, -1.04, 4.82), .24, -1)
    for a, b in zip(o, o[1:]):
        bulbs(p, (a[0], -1.08, a[1] + .05), (b[0], -1.08, b[1] + .05), .35, .05)
    for k in range(5):
        a = PI * (k + .5) / 5
        p.ball("FairGold", (.5 * math.cos(a), -1.04, 5.35 + .5 * math.sin(a)), .13, (1, .35, 1), 1)
    p.ball("BoatBlue", (0, -1.04, 5.4), .24, (1, .3, 1), 1)
    p.box("PaperCream", -3.3, 3.3, -1.2, -.9, .72, 1.15, .02)
    def scroll(x, z, r, s, turns=1.6, w=.045):           # carving: a volute, thinning as it goes in
        p.tube("FairGold", [(x + s * r * (1 - .8 * t) * math.cos(turns * TAU * t), -1.05, z + r * (1 - .8 * t) * math.sin(turns * TAU * t)) for t in span(0, 1, .04)], w, 5)
    for s in (-1, 1):
        scroll(s * 2.7, 4.98, .2, s), scroll(s * 1.75, 4.88, .17, -s), scroll(s * .95, 5.35, .26, s), scroll(s * 1.55, 3.9, .26, s), scroll(s * 1.55, 3.3, .2, -s), scroll(s * 3.75, 4.3, .3, -s), scroll(s * 3.7, 3.6, .2, s)
        p.tube("FairGold", [(s * 3.42, -1.0, 1.3), (s * 3.6, -1.0, 2.0), (s * 3.45, -1.0, 2.7), (s * 3.62, -1.0, 3.5)], .05, 5)
        for x0, x1 in ((2.1, 3.2),):
            p.box("FairMaroon", s * x0 if s > 0 else -x1, x1 if s > 0 else -x0, -.98, -.9, 1.15, 1.5, .02)
            scroll(s * 2.4, 1.33, .12, s, 1.4, .025), scroll(s * 2.9, 1.33, .12, -s, 1.4, .025)
        for k in range(3):
            p.ball("FairGold", (s * 1.55 + (k - 1) * .2, -.95, 2.62 + .08 * (k == 1)), .07, (1, .5, 1.3), 2)
    for k in range(9):
        p.ball("PillarRed" if k % 2 else "BoatBlue", (-2.9 + .725 * k, -1.2, .93), .14, (1.5, .3, 1), 2)
    p.done()
    q = person(c, "Leader", (0, -1.15, 1.15), "PillarRed", "White", "BoatBlue", k=.999, pose=0, arms=False)
    q.done()
    for s, name in ((-1, "ArmL"), (1, "ArmR")):
        q = Part(c, name, (.0 + .24 * s, -1.2, 2.55))
        q.tube("PillarRed", [(0, 0, 0), (.04 * s, -.22, -.12), (.02 * s, -.42, .05)], .05, 6), q.ball("Skin", (.02 * s, -.45, .07), .05, sub=1)
        if s > 0:
            q.tube("White", [(.02, -.45, .07), (.02, -.65, .4)], .012, 4)
        q.done()
        q = Part(c, "Stick" + name[-1], (s * 1.9, -1.15, 2.1))
        q.tube("PlankPale", [(0, 0, 0), (-s * .36, -.03, -.05)], .022, 4), q.ball("PaperCream", (-s * .38, -.03, -.05), .055, sub=1)
        q.done()


# --- the showmen's own -------------------------------------------------------------

def m_showmans_engine(c):
    """A showman's road locomotive, facing +X: full canopy on twisted brass, a dynamo on a bracket in front of the chimney."""
    p = Part(c, "Engine")
    p.lathe("FairMaroon", (-1.3, 0, 1.9), [(.0, 0), (.5, 0), (.5, 2.5), (.53, 2.52), (.53, 3.2), (.0, 3.2)], "x", 26)
    for x in (-.7, 0, .7, 1.2):
        p.lathe("Brass", (x, 0, 1.9), [(.505, 0), (.52, .01), (.52, .07), (.505, .08)], "x", 26)
    p.lathe("Brass", (1.9, 0, 1.9), [(.0, .05), (.2, .05), (.42, .0), (.46, -.02)], "x", 24)
    for k in range(5):
        p.ball("Brass", (1.96, 0, 1.9), .2, (.15, math.sin(k), 1), 1)
    p.box("FairMaroon", -2.1, -1.25, -.58, .58, .9, 2.55, .05)
    p.lathe("Black", (1.55, 0, 2.35), [(.24, 0), (.17, .14), (.15, 2.5)], "z", 16), p.lathe("Copper", (1.55, 0, 4.85), [(.15, 0), (.25, .14), (.26, .22), (.17, .25), (.13, .1)], "z", 18)
    p.box("FairMaroon", 1.75, 2.75, -.42, .42, 2.45, 2.55, .02)           # the dynamo
    p.cyl("FairGreen", (2.25, 0, 2.95), .38, .7, "y", seg=20), p.cyl("Copper", (2.25, -.42, 2.95), .2, .2, "y", seg=14), p.box("FairGreen", 1.95, 2.55, -.3, .3, 2.5, 2.7, .03)
    p.tube("FairMaroon", [(2.6, 0, 2.45), (1.85, 0, 1.75)], .07, 6)
    p.box("Iron", -.5, .75, -.38, .25, 2.35, 2.72, .05), p.box("Brass", -.45, .7, -.395, -.37, 2.4, 2.66, .01)
    p.tube("Steel", [(-.3, -.12, 2.8), (-1.25, -.12, 2.75)], .035, 6), p.cyl("Steel", (-1.25, 0, 2.72), .055, 1.9, "y", seg=8)
    p.prism("FairMaroon", [(1.5, 1.45), (2.0, 1.45), (1.95, 1.05), (1.6, 1.05)], -.3, .3, "y", .03)
    p.cyl("Iron", (1.75, 0, .72), .07, 1.9, "y", seg=8), p.cyl("Iron", (-1.55, 0, 1.05), .09, 2.1, "y", seg=8)
    p.box("Iron", -3.1, -2.05, -.66, .66, .72, .82, .01)
    for a in (((-3.1, -3.02), (-.66, .66)), ((-3.1, -2.05), (-.66, -.6)), ((-3.1, -2.05), (.6, .66))):
        p.box("FairMaroon", *a[0], *a[1], .8, 1.95, .01)
        p.tube("Lining", [(a[0][0], a[1][0] - .01, 1.9), (a[0][1], a[1][0] - .01, 1.9)], .015, 4)
    p.ball("Coal", (-2.8, 0, 1.65), .42, (.7, 1.4, .5), 1, .2, 2)
    X0, X1, Z = -3.2, 2.9, 4.35
    for x in (-3.0, -1.2, .6, 2.6):
        for s in (-1, 1):
            z0 = 2.5 if x > 2 else 2.2 if x == .6 else 2.5 if x > -2 else 1.95
            p.tube("Brass", [(x + .035 * math.cos(a * 6), s * (.85 if abs(x) < 2.5 else .62) + .035 * math.sin(a * 6), z0 + a) for a in span(0, Z - z0, .1)], .035, 5)
    roof = [(-1.15, Z), (-.6, Z + .2), (0, Z + .26), (.6, Z + .2), (1.15, Z), (1.15, Z - .05), (0, Z + .2), (-1.15, Z - .05)]
    for a, b in ((X0, 1.28), (1.82, X1)):
        p.prism("PaperCream", roof, a, b, "x")
    for s in (-1, 1):
        p.box("PaperCream", 1.28, 1.82, *sorted((s * .35, s * 1.15)), Z + .04, Z + .12, .01)
        p.box("FairMaroon", X0, X1, *sorted((s * 1.13, s * 1.19)), Z - .42, Z + .06, .01), p.tube("FairGold", [(X0, s * 1.2, Z + .05), (X1, s * 1.2, Z + .05)], .03, 5), p.tube("FairGold", [(X0, s * 1.2, Z - .42), (X1, s * 1.2, Z - .42)], .03, 5)
        p.text("PaperCream", "MERRYMEAD  STEAM  FAIR", (-.15, s * 1.2, Z - .18), .25, s)
        bulbs(p, (X0, s * 1.22, Z - .48), (X1, s * 1.22, Z - .48), .32, .055)
    bulbs(p, (X1 + .02, -1.0, Z - .1), (X1 + .02, 1.0, Z - .1), .32, .055), bulbs(p, (X0 - .02, -1.0, Z - .1), (X0 - .02, 1.0, Z - .1), .32, .055)
    p.tube("Iron", [(-1.9, .25, 2.5), (-2.15, .25, 2.72)], .025, 5), p.tube("Iron", [(-2.17, .25 + .2 * math.cos(a), 2.74 + .2 * math.sin(a)) for a in span(0, TAU, .4)], .02, 5)
    p.done()
    for s in (-1, 1):
        for name, at, r, w, n in (("Wheel%d", (-1.55, s * .93, 1.05), 1.05, .5, 14), ("Steer%d", (1.75, s * .85, .7), .7, .26, 10)):
            q = spoked(c, name % (s > 0), at, r, w, "FlowerYellow", n, .07)
            k = Part(c, "Tyre" + name % (s > 0), (0, 0, 0), q.obj)
            k.lathe("Rubber", (0, 0, 0), [(r - .01, -w / 2), (r + .03, -w / 2), (r + .03, w / 2), (r - .01, w / 2)], "y", 30)
            k.done()
    spoked(c, "Flywheel", (-1.25, .98, 2.72), .68, .15, "FlowerYellow", 6, .09)
    person(c, "Driver", (-2.4, -.15, .82), "CoatNavy", "CoatNavy", "cap", pose=.05).done()


def m_living_wagon(c):
    """A showman's living wagon: panelled maroon and cream, cut glass, lace, and a raised roof with lights along it."""
    p = Part(c, "Wagon")
    L, W = 3.6, 1.25
    p.box("FairMaroon", -L, L, -W, W, 1.0, 2.1, .02), p.box("PaperCream", -L, L, -W, W, 2.1, 3.3, .02)
    for s in (-1, 1):
        for x in (-2.7, -.9, .9, 2.7):
            p.box("FairGold", x - .55, x + .55, *sorted((s * W, s * (W + .035))), 2.2, 3.12, .01), p.box("Interior", x - .47, x + .47, *sorted((s * W, s * (W + .045))), 2.28, 3.05, 0)
            p.box("White", x - .47, x - .2, *sorted((s * W, s * (W + .052))), 2.28, 3.05, 0), p.box("White", x + .2, x + .47, *sorted((s * W, s * (W + .052))), 2.28, 3.05, 0)
            p.box("FairGold", x - .6, x + .6, *sorted((s * W, s * (W + .02))), 1.2, 1.95, .01), p.box("FairMaroon", x - .54, x + .54, *sorted((s * W, s * (W + .03))), 1.26, 1.89, .01)
    p.prism("RoofGrey", [(-W - .18, 3.28), (-W - .18, 3.34), (-.7, 3.6), (.7, 3.6), (W + .18, 3.34), (W + .18, 3.28)], -L - .25, L + .25, "x", .01)
    p.box("PaperCream", -L + .5, L - .5, -.68, .68, 3.5, 3.85, .01), p.prism("RoofGrey", [(-.85, 3.83), (-.4, 3.97), (.4, 3.97), (.85, 3.83)], -L + .35, L - .35, "x", .01)
    for s in (-1, 1):
        for x in span(-2.8, 2.8, .8):
            p.box("Interior", x - .28, x + .28, *sorted((s * .67, s * .7)), 3.6, 3.79, 0)
    p.cyl("Black", (-2.0, .85, 3.9), .08, 1.0, seg=8), p.lathe("Black", (-2.0, .85, 4.4), [(.15, 0), (0, .14)], "z", 10)
    p.box("FairMaroon", L - .01, L + .04, -.4, .4, 1.1, 2.95, .01), p.box("Interior", L + .03, L + .05, -.25, .25, 2.1, 2.8, 0)
    for k in range(3):
        p.box("Planks", L + .1 + .25 * k, L + .4 + .25 * k, -.4, .4, .78 - .26 * k, .84 - .26 * k, .01)
    for x in (-2.3, 2.3):
        p.cyl("Iron", (x, 0, .6), .05, 2.3, "y", seg=6)
        for s in (-1, 1):
            p.lathe("FlowerYellow", (x, s * 1.08, .6), [(.5, -.08), (.58, -.08), (.58, .08), (.5, .08), (.5, -.08)], "y", 24)
            for k in range(10):
                a = TAU * k / 10
                p.tube("FlowerYellow", [(x, s * 1.08, .6), (x + .54 * math.cos(a), s * 1.08, .6 + .54 * math.sin(a))], .03, 4)
    p.done()


def m_fair_arch(c):
    """The way in: two striped towers, and the name between them."""
    p = Part(c, "Arch")
    for s in (-1, 1):
        x = s * 5.0
        for k in range(8):
            a, b = TAU * k / 8, TAU * (k + 1) / 8
            t = bmesh.new()
            t.faces.new([t.verts.new((x + .8 * math.cos(q), .8 * math.sin(q), z)) for z, q in ((-.6, a), (-.6, b), (5.6, b), (5.6, a))])
            p.take(t, ["PillarRed", "PaperCream"][k % 2], False)
            bulb(p, (x + .98 * math.cos(a), .98 * math.sin(a), 5.72), .07)
        p.lathe("FairGold", (x, 0, 5.5), [(.8, 0), (.95, .08), (.95, .22), (.8, .25)], "z", 20)
        n = len(p.bm.verts)
        fan(p, ["BoatBlue", "PaperCream"], .95, 5.7, .04, 7.1, 16, -.1, 4)
        p.bm.verts.ensure_lookup_table()
        for v in p.bm.verts[n:]:
            v.co.x += x
        flag(p, x, 0, 7.05, "PillarRed", 1.1)
    top = lambda x: 6.3 - .055 * x * x
    o = [(x, top(x)) for x in span(-4.2, 4.2, .6)]
    for s in (-1, 1):
        p.prism("PaperCream", o + [(4.2, 4.1), (-4.2, 4.1)], *sorted((s * .02, s * .14)), "y")
        p.text("BoatBlue", "MERRYMEAD  FAIR", (0, s * .15, 4.9), .68, s)
        p.tube("PillarRed", [(x, s * .16, z) for x, z in o], .07, 5), p.tube("PillarRed", [(-4.2, s * .16, 4.1), (4.2, s * .16, 4.1)], .07, 5)
        for a, b in zip(o, o[1:]):
            bulb(p, (a[0], s * .22, a[1] + .05), .06), bulb(p, ((a[0] + b[0]) / 2, s * .22, (a[1] + b[1]) / 2 + .05), .06)
        bulbs(p, (-4.1, s * .22, 4.02), (4.1, s * .22, 4.02), .45, .06)
    p.done()


def m_fairy_lights(c):
    """Ten centimetres of coloured-glass lamps, hung from a pole to the next one."""
    p = Part(c, "Lights")
    p.tube("PaperCream", [(-5, 0, -.5), (-5, 0, 4.9)], .06, 6), p.ball("FairGold", (-5, 0, 4.95), .1, sub=1)
    line = [(x, 0, 4.75 - .9 * (1 - (x / 5) ** 2)) for x in span(-5, 5, .5)]
    p.tube("Groove", line, .015, 3)
    for x, _, z in line[1:-1]:
        bulb(p, (x, 0, z - .09), .07)
    p.done()


# --- the pleasure garden -----------------------------------------------------------

# Where the switchback goes, as a closed curve through these, in its own place: fairground.gd has the same list, for its train.
COASTER = [(8, -10, 1.2), (2, -10, 1.2), (-4, -10, 1.2), (-11, -10, 1.4), (-15.5, -6, 2.5), (-15.5, 1, 5.5), (-14, 7.5, 8), (-9, 10.5, 9.2), (-2, 10.5, 6), (4, 10.5, 3.2), (9, 10.5, 5.6), (14, 8.5, 5.4),
           (16, 3, 3.4), (15, -3, 3.9), (10.5, -5.5, 4.6), (4, -5.5, 3.6), (-2, -5.5, 2.0), (-7, -4.5, 3.4), (-9.5, 0, 4.0), (-7, 4.6, 3.2), (-1, 5.5, 2.0), (5, 5.0, 2.9), (10, 3.2, 2.2), (12, -1, 1.1), (12.4, -5.5, .9), (11.5, -9, 1.1)]


def round_trip(pts, steps=14):
    out = []
    n = len(pts)
    for i in range(n):
        a, b, c, d = (Vector(pts[(i + k) % n]) for k in (-1, 0, 1, 2))
        for s in range(steps):
            t = s / steps
            out.append(.5 * (2 * b + (c - a) * t + (2 * a - 5 * b + 4 * c - d) * t * t + (3 * b - a - 3 * c + d) * t ** 3))
    return out


def m_coaster(c):
    """An old wooden switchback in and out of a mountain of painted rock, with a station like a bathing pavilion."""
    p = Part(c, "Track")
    way = round_trip(COASTER)
    n = len(way)
    flat = [Vector((q.x, q.y)) for q in way]
    side = []
    for i in range(n):
        d = way[(i + 1) % n] - way[i - 1]
        side.append(Vector((-d.y, d.x, 0)).normalized())
    ring = lambda off, up: [way[i % n] + side[i % n] * off + Vector((0, 0, up)) for i in range(n + 1)]
    for s in (-1, 1):
        p.tube("Steel", ring(s * .36, .03), .035, 4)
        p.tube("Planks", ring(s * .36, -.08), .09, 4), p.tube("PlankPale", ring(s * .78, -.1), .1, 4)
        p.tube("White", ring(s * .92, .42), .03, 4)
    gone = 0.0
    for i in range(n):
        gone += (way[i] - way[i - 1]).length
        if gone < .62:
            continue
        gone = 0.0
        q, w = way[i], side[i]
        p.tube("Planks", [q - w * .86 + Vector((0, 0, -.14)), q + w * .86 + Vector((0, 0, -.14))], .055, 4)
        for s in (-1, 1):
            p.tube("White", [q + w * s * .92 + Vector((0, 0, -.15)), q + w * s * .92 + Vector((0, 0, .42))], .025, 4)
        if i % 3 == 0 and q.z > 1.0:               # trestles, but not through the line below
            feet = [q + w * s * 1.0 for s in (-1, 1)]
            if all((Vector((f.x, f.y)) - flat[k]).length > 1.15 or way[k].z > q.z - 1.0 for f in feet for k in range(0, n, 2)):
                for s, f in zip((-1, 1), feet):
                    p.tube("PlankPale", [q + w * s * .7 + Vector((0, 0, -.15)), Vector((f.x, f.y, -.8))], .07, 4)
                p.tube("PlankPale", [Vector((feet[0].x, feet[0].y, .1)), q + w * .7 + Vector((0, 0, -.5))], .045, 4)
    p.done()

    m = Part(c, "Mountain")
    rnd = random.Random(5)
    peaks = [(-12.5, 2.2, 14.0, 4.6), (-6, 8.0, 8.5, 4.2), (-2, 0, 11.0, 5.2), (4.5, .2, 7.2, 4.4), (-12.5, -6.5, 5.5, 3.6), (2.5, 8.0, 5.0, 3.4), (12.4, 6.0, 4.6, 3.0)]
    step = .4
    nx, ny = int(35 / step), int(25.6 / step)
    bump = [[rnd.uniform(-1, 1) for _ in range(ny + 2)] for _ in range(nx + 2)]
    soft = lambda i, j: (bump[i // 3][j // 3] * .9 + bump[i][j] * .32)
    t = bmesh.new()
    grid = []
    for i in range(nx + 1):
        row = []
        for j in range(ny + 1):
            x, y = -17.5 + i * step, -12.3 + j * step
            h = -1.5
            for px, py, top, wide in peaks:
                d = math.hypot(x - px, y - py)
                h = max(h, top * (1 - (d / wide) ** .85 * .92) if d < wide * 1.15 else -1.5)
            if h > -.5:
                h += soft(i, j) * min(1.0, .35 + h * .08) + .35 * math.sin(h * 3.1)          # ledges
            at = Vector((x, y))
            for k in range(0, n, 2):                                                     # cut back to let the line through
                d = (at - flat[k]).length
                if d < 5.5:
                    h = min(h, way[k].z - .42 + max(0.0, d - 1.35) * 3.2)
            row.append(t.verts.new((x + rnd.uniform(-.1, .1), y + rnd.uniform(-.1, .1), h)))
        grid.append(row)
    for i in range(nx):
        for j in range(ny):
            q = (grid[i][j], grid[i + 1][j], grid[i + 1][j + 1], grid[i][j + 1])
            if max(v.co.z for v in q) > -.9:
                t.faces.new(q)
    m.take(t, "Rock", False, False, 20)
    m.done()

    s = Part(c, "Station")
    s.box("Planks", -5.5, 9, -12.9, -11.05, -.8, 1.1, .02)
    for x in span(-5.2, 8.8, 1.75):
        s.tube("White", [(x, -12.7, 1.1), (x, -12.7, 3.5)], .07, 8), s.tube("White", [(x, -11.3, 1.1), (x, -11.3, 3.5)], .07, 8)
        s.prism("PillarRed", [(x - .5, 3.5), (x, 3.15), (x + .5, 3.5)], -12.75, -12.68, "y")
    s.prism("FairGreen", [(-13.2, 3.5), (-12.0, 4.4), (-10.8, 3.5)], -5.8, 9.4, "x")
    s.prism("PaperCream", [(-1.2, 3.45), (-1.2, 4.5), (0, 4.9), (1.6, 5.5), (3.2, 4.9), (4.4, 4.5), (4.4, 3.45)], -13.3, -13.2, "y")
    s.text("BoatBlue", "THE  SWITCHBACK", (1.6, -13.32, 4.05), .36, -1)
    bulbs(s, (-5.8, -13.25, 3.5), (9.4, -13.25, 3.5), .45, .055), bulbs(s, (-1.2, -13.35, 4.55), (1.6, -13.35, 5.55), .3, .055), bulbs(s, (4.4, -13.35, 4.55), (1.6, -13.35, 5.55), .3, .055)
    flag(s, -5.5, -12, 4.2, "BoatBlue", 1.2), flag(s, 9, -12, 4.2, "FlowerYellow", 1.2)
    for k in range(5):
        s.box("Planks", 5.5, 7.5, -13.1 - .25 * k, -12.85 - .25 * k, -.8, .95 - .2 * k, .01)
    s.done()


def m_coaster_car(c):
    """One car of the switchback's train, running towards +X, the rails at z = 0."""
    p = Part(c, "Car")
    p.box("FairGreen", -.85, .85, -.44, .44, .16, .46, .05)
    for s in (-1, 1):
        p.box("FairGreen", -.85, .85, s * .44 - .03, s * .44 + .03, .4, .72, .02), p.box("FairGold", -.86, .86, s * .47 - .01, s * .47 + .01, .5, .55, 0)
        for x in (-.55, .55):
            p.cyl("Iron", (x, s * .36, .12), .12, .07, "y", seg=12)
    for x, coat, coat2 in ((-.5, "CoatRed", "CoatNavy"), (.32, "FlowerYellow", "CoatTan")):
        p.box("PillarRed", x - .3, x - .2, -.4, .4, .4, .95, .03)
        seated(p, (x, -.2, .42), coat, "CoatGrey", "Leather", .68, (.34, .5), 0, None, True), seated(p, (x, .2, .42), coat2, "CoatNavy", "Straw", .68, (.3, .1), 0, None, True)
    p.done()


def eaves(p, mat, half, z, top, rise, lift=.35, trim="FairGold", lit=True, deep=None, at=(0, 0)):
    """A four-sided roof in the eastern manner, hollow-sided, with its corners turned up."""
    hx, hy = half, deep or half
    sides = [((hx, -hy), (hx, hy)), ((hx, hy), (-hx, hy)), ((-hx, hy), (-hx, -hy)), ((-hx, -hy), (hx, -hy))]
    k = top / min(hx, hy)
    for a, b in sides:
        for low in (0, .05):
            t = bmesh.new()
            rows = []
            for j in range(6):
                v = j / 5
                row = []
                for i in range(9):
                    u = i / 8
                    x, y = a[0] + (b[0] - a[0]) * u, a[1] + (b[1] - a[1]) * u
                    ix, iy = math.copysign(max(0, abs(x) - (min(hx, hy) - top) * v), x), math.copysign(max(0, abs(y) - (min(hx, hy) - top) * v), y)
                    row.append(t.verts.new((at[0] + ix, at[1] + iy, z + rise * v ** 1.7 + lift * abs(2 * u - 1) ** 3 * (1 - v) ** 2 - low)))
                rows.append(row)
            for r0, r1 in zip(rows, rows[1:]):
                for i in range(8):
                    q = (r0[i], r0[i + 1], r1[i + 1], r1[i])
                    t.faces.new(q if not low else q[::-1])
            p.take(t, mat if not low else "PillarRed", True, False, 60)
        edge = [(at[0] + a[0] + (b[0] - a[0]) * i / 8, at[1] + a[1] + (b[1] - a[1]) * i / 8, z + lift * abs(i / 4 - 1) ** 3) for i in range(9)]
        p.tube(trim, edge, .05, 5)
        if lit:
            for q, w in zip(edge, edge[1:]):
                bulbs(p, (q[0], q[1], q[2] - .1), (w[0], w[1], w[2] - .1), .32, .05)


def lantern(p, at, r=.16, mat="PillarRed"):
    x, y, z = at
    p.ball("Lamp", at, r * .9, (1, 1, 1.15), 1)
    for dz in (-1, 1):
        p.cyl(mat, (x, y, z + dz * r * .95), r * .6, r * .3, seg=10)
    for k in range(6):
        a = TAU * k / 6
        p.tube(mat, [(x + r * .55 * math.cos(a), y + r * .55 * math.sin(a), z + r * .9), (x + r * .95 * math.cos(a), y + r * .95 * math.sin(a), z), (x + r * .55 * math.cos(a), y + r * .55 * math.sin(a), z - r * .9)], .014, 4)


def m_pagoda(c):
    """Four storeys by the water, red under green roofs, every edge picked out in lamps; and a gong by the door."""
    p = Part(c, "Tower")
    p.box("Stone", -4.6, 4.6, -4.6, 4.6, -1.5, .5, .04)
    for k in range(3):
        p.box("Stone", -1.4, 1.4, -4.9 - .3 * k, -4.55 - .3 * k, -1.5, .35 - .17 * k, .02)
    z = .5
    for w, h in ((2.9, 2.6), (2.3, 2.1), (1.75, 1.9), (1.25, 1.7)):
        p.box("PillarRed", -w, w, -w, w, z, z + h, .02)
        for s in range(4):
            def one():
                for x in span(-w, w, .75):
                    p.box("FairMaroon", x - .05, x + .05, -w - .05, -w, z, z + h, 0)
                b = max(1, int(w / .75))
                for i in range(-b + 1, b):
                    door_ = w > 2.5 and i == 0
                    p.box("LampSoft" if not door_ else "Interior", i * .75 - .24, i * .75 + .24, -w - .03, -w + .02, z + (.05 if door_ else .7), z + h - .5, 0)
                    if not door_:
                        for q in (-.12, 0, .12):
                            p.box("FairMaroon", i * .75 + q - .012, i * .75 + q + .012, -w - .05, -w - .03, z + .7, z + h - .5, 0)
                g = w + .5                                # a gallery with a rail, and posts
                p.box("PillarRed", -g, g, -g - .03, -g + .03, z + .5, z + .56, 0), p.box("FairGold", -g, g, -g - .02, -g + .02, z + .25, z + .29, 0)
                for x in span(-g, g, g / 2):
                    p.tube("PillarRed", [(x, -g, z), (x, -g, z + h - .1 if w > 2.5 else z + .6)], .05, 6)
            turned(p, s * PI / 2, one)
        p.box("Planks", -w - .55, w + .55, -w - .55, w + .55, z - .06, z + .03, .01)
        eaves(p, "FairGreen", w + 1.15, z + h - .05, w * .72, .85, .42)
        for sx, sy in both_corners(w + 1.1):
            lantern(p, (sx, sy, z + h - .12), .15)
        z += h + .62
    p.lathe("FairGold", (0, 0, z - .15), [(.5, 0), (.25, .2), (.3, .35), (.1, .5), (.2, .75), (.08, .9), (.14, 1.1), (.04, 1.3), (.02, 2.4), (0, 2.45)], "z", 14)
    p.tube("PillarRed", [(2.9, -4.1, .5), (2.9, -4.1, 2.1), (4.1, -4.1, 2.1), (4.1, -4.1, .5)], .06, 6)
    p.done()
    g = Part(c, "Gong", (3.5, -4.1, 2.05))
    g.lathe("Brass", (0, 0, -.55), [(0, -.02), (.12, -.04), (.14, 0), (.38, 0), (.42, .07), (.4, .08), (.36, .03), (0, .03)], "y", 24)
    for s in (-1, 1):
        g.tube("Rope", [(s * .2, 0, 0), (s * .25, 0, -.24)], .012, 4)
    g.done()
    person(c, "Ringer", (3.5, -5.0, .0), "BoatBlue", "Black", "", k=.999, pose=.1).done()


def both_corners(w):
    return [(a * w, b * w) for a in (-1, 1) for b in (-1, 1)]


def onion(p, mat, at, r, lit=True):
    o = [(.62, 0), (.92, .25), (1.0, .6), (.92, 1.0), (.62, 1.4), (.3, 1.75), (.1, 2.05), (.04, 2.5), (0, 2.52)]
    p.lathe(mat, at, [(a * r, b * r) for a, b in o], "z", 20, 80)
    p.ball("FairGold", (at[0], at[1], at[2] + 2.15 * r), .13 * r, sub=1)
    if lit:
        for k in range(8):
            a = TAU * (k + .5) / 8
            for (r0, z0), (r1, z1) in zip(o[:5], o[1:6]):
                bulbs(p, (at[0] + r0 * r * 1.02 * math.cos(a), at[1] + r0 * r * 1.02 * math.sin(a), at[2] + z0 * r), (at[0] + r1 * r * 1.02 * math.cos(a), at[1] + r1 * r * 1.02 * math.sin(a), at[2] + z1 * r), .3, .045)


def m_garden_palace(c):
    """A long white palace of arches with a domed middle and minarets, outlined in lamps: dining below, rooms above."""
    p = Part(c, "Palace")
    W, D = 13.0, 2.2
    p.box("Stone", -W - .5, W + .5, -D - 1.6, D + .2, -1.5, .25, .03)
    p.box("Limewash", -W, W, -D + .9, D, .2, 5.6, .03)
    p.box("FairCream", -W - .1, W + .1, -D - .15, D + .1, 3.0, 3.25, .03), p.box("FairCream", -W - .1, W + .1, -D - .15, D + .1, 5.6, 5.85, .03)
    def bay(x, z, h, w=.78):
        """One bay of the arcade: a pointed horseshoe arch, lit from within."""
        o = [(x - w, z), (x - w + .14, z), (x - w + .14, z + h * .5)]
        o += [(x - (w - .1) * math.cos(a) * (1 - .25 * math.sin(a) ** 4), z + h * .5 + .78 * w * math.sin(a) * 1.35) for a in span(0, PI, PI / 12)]
        o += [(x + w - .14, z + h * .5), (x + w - .14, z), (x + w, z), (x + w, z + h), (x - w, z + h)]
        p.prism("Limewash", o, -D - .05, -D + .12, "y")
        p.box("LampSoft", x - w * .55, x + w * .55, -D + .86, -D + .89, z + .55, z + h * .72, 0), p.box("Interior", x - w * .55, x + w * .55, -D + .84, -D + .88, z + .05, z + .5, 0)
        for s in (-1, 1):
            p.cyl("FairCream", (x + s * (w - .05), -D - .04, z + h * .25), .1, h * .5, seg=10), p.box("FairGold", x + s * (w - .05) - .14, x + s * (w - .05) + .14, -D - .18, -D + .1, z + h * .5 - .04, z + h * .5 + .05, .01)
        for a in span(.15, PI - .15, .34):
            bulb(p, (x - (w - .1) * math.cos(a) * (1 - .25 * math.sin(a) ** 4), -D - .1, z + h * .5 + .78 * w * math.sin(a) * 1.35), .045)
    xs = [s * (3.2 + .82 + 1.64 * k) for s in (-1, 1) for k in range(6)]
    for x in xs:
        bay(x, .25, 2.75), bay(x, 3.25, 2.35)
        p.box("FairCream", x - .8, x + .8, -D - .1, -D, 3.25, 3.3, 0)
        for q in span(-.7, .7, .2):
            p.tube("FairGold", [(x + q, -D - .08, 3.25), (x + q, -D - .08, 3.75)], .018, 4)
        p.box("FairGold", x - .8, x + .8, -D - .1, -D - .05, 3.72, 3.78, 0)
        for s in (-.55, 0, .55):                     # a fretted parapet
            p.prism("Limewash", [(x + s - .22, 5.85), (x + s - .22, 6.1), (x + s, 6.4), (x + s + .22, 6.1), (x + s + .22, 5.85)], -D - .08, -D, "y")
    p.box("Limewash", -3.2, 3.2, -D - .7, D, .2, 7.4, .03), p.box("FairCream", -3.35, 3.35, -D - .85, D + .1, 7.4, 7.7, .03)
    arch_ = [(-1.25, .25)] + [(-1.45 * math.cos(a) * (1 - .22 * math.sin(a) ** 4), 3.3 + 1.7 * math.sin(a) * 1.3) for a in span(0, PI, PI / 14)] + [(1.25, .25)]
    p.prism("FairMaroon", arch_, -D - .74, -D - .69, "y"), p.tube("FairGold", [(x, -D - .76, z) for x, z in arch_], .07, 6)
    for a, b in zip(arch_, arch_[1:]):
        bulbs(p, (a[0] * 1.08, -D - .8, a[1]), (b[0] * 1.08, -D - .8, b[1]), .32, .05)
    p.box("Interior", -.8, .8, -D - .78, -D - .72, .25, 2.5, 0), p.box("FairCream", -1.7, 1.7, -D - 1.5, -D - .7, 2.9, 3.05, .02)
    p.box("Interior", -.5, .5, -D - .78, -D - .73, 3.05, 4.6, 0)
    for s in (-1, 1):
        p.tube("FairCream", [(s * 1.5, -D - 1.35, .25), (s * 1.5, -D - 1.35, 2.9)], .11, 10)
        for z in (.9, 3.6, 5.3):
            p.box("LampSoft", s * 2.3 - .32, s * 2.3 + .32, -D - .73, -D - .69, z, z + 1.1, 0), p.prism("FairGold", [(s * 2.3 - .4, z + 1.1), (s * 2.3, z + 1.5), (s * 2.3 + .4, z + 1.1)], -D - .76, -D - .7, "y")
    for q in span(-1.65, 1.65, .22):
        p.tube("FairGold", [(q, -D - 1.45, 3.05), (q, -D - 1.45, 3.6)], .018, 4)
    p.box("FairGold", -1.7, 1.7, -D - 1.49, -D - 1.42, 3.58, 3.65, 0)
    p.lathe("Limewash", (0, -.3, 7.7), [(1.75, 0), (1.75, .9), (1.9, .95), (1.9, 1.1), (1.5, 1.15)], "z", 24)
    for k in range(12):
        a = TAU * k / 12
        p.box("LampSoft", 1.72 * math.cos(a) - .12, 1.72 * math.cos(a) + .12, -.3 + 1.72 * math.sin(a) - .12, -.3 + 1.72 * math.sin(a) + .12, 7.9, 8.45, .02)
    onion(p, "BoatBlue", (0, -.3, 8.75), 1.75)
    towers = [(-3.2, 9.4), (3.2, 9.4), (-W, 7.6), (W, 7.6), (-8.1, 7.0), (8.1, 7.0)]
    for x, h in towers:
        p.cyl("Limewash", (x, -D - .1 if abs(x) > 4 else -D - .7, h / 2), .32, h, seg=12)
        y = -D - .1 if abs(x) > 4 else -D - .7
        p.lathe("FairCream", (x, y, h), [(.32, 0), (.5, .12), (.5, .22), (.3, .25)], "z", 14), onion(p, "FairGold", (x, y, h + .22), .42, False)
        bulbs(p, (x, y - .36, .6), (x, y - .36, h - .1), .42, .05)
    bulbs(p, (-W, -D - .2, 3.12), (W, -D - .2, 3.12), .36, .05), bulbs(p, (-W, -D - .2, 5.72), (W, -D - .2, 5.72), .36, .05), bulbs(p, (-3.3, -D - .9, 7.55), (3.3, -D - .9, 7.55), .36, .05)
    flag(p, 0, -.3, 12.9, "FlowerYellow", 1.4)
    for k, x in enumerate((-11, -8, -5, 5, 8, 11)):                 # tables on the terrace
        p.cyl("White", (x, -D - .95, .85), .5, .05, seg=14), p.cyl("Iron", (x, -D - .95, .55), .04, .6, seg=6), p.ball("Lamp", (x, -D - .95, .98), .08, sub=1)
        seated(p, (x - .8, -D - .95, .72), ("CoatNavy", "CoatRed", "CoatGrey")[k % 3], "CoatGrey", "Leather", .95, (.4, .1), 0, "Straw" if k % 2 else None)
    p.done()
    q = person(c, "Trumpeter", (0, -D - .95, 3.05), "PillarRed", "White", "BoatBlue", pose=.05, arms=False)
    for s in (-1, 1):
        q.tube("PillarRed", [(0, s * .2, 1.4), (.2, s * .24, 1.2), (.34, s * .05, 1.52)], .05, 6)
    q.tube("Brass", [(.1, 0, 1.6), (.85, 0, 1.66)], .025, 6), q.lathe("Brass", (.85, 0, 1.66), [(.03, 0), (.06, .1), (.14, .18)], "x", 12)
    q.done()


def m_garden_fountain(c):
    """A round pool with glass columns standing in it, as at Copenhagen, and jets that rise and fall."""
    p = Part(c, "Pool")
    p.lathe("Stone", (0, 0, -.9), [(4.2, 0), (4.2, 1.35), (3.8, 1.35), (3.8, .6), (0, .6)], "z", 40), p.cyl("PondWater", (0, 0, .2), 3.85, .04, seg=40)
    for k in range(24):
        a = TAU * k / 24
        bulb(p, (4.0 * math.cos(a), 4.0 * math.sin(a), .5), .07)
    for k in range(18):
        a, r = TAU * k / 18 + .1 * math.sin(k * 5), 2.5 + .55 * math.sin(k * 2.4)
        h = 1.5 + 1.1 * (.5 + .5 * math.sin(k * 1.7))
        x, y = r * math.cos(a), r * math.sin(a)
        p.cyl("Mirror", (x, y, .2 + h / 2), .1, h, seg=8), p.cyl("FairGold", (x, y, .28), .16, .16, seg=10), p.ball("Lamp", (x, y, .25 + h), .13, (1, 1, .8), 1)
    p.lathe("Stone", (0, 0, .1), [(.6, 0), (.5, .3), (.25, .5), (.25, 1.0), (.95, 1.3), (1.0, 1.42), (.85, 1.36), (0, 1.3)], "z", 20)
    p.done()
    for name, z, r0, r1, up, n in (("JetsLow", .2, 1.5, 2.1, 1.7, 14), ("JetsHigh", 1.4, .12, .8, 2.6, 9)):
        q = Part(c, name, (0, 0, z))
        for k in range(n):
            a = TAU * k / n
            q.tube("White", [((r0 + (r1 - r0) * u) * math.cos(a), (r0 + (r1 - r0) * u) * math.sin(a), up * 4 * u * (1 - u * .86) * .8 if u < 1 else .1) for u in span(0, 1, .125)], .028, 4)
        q.done()


def m_garden_gate(c):
    """The way in: a great stone arch under a dome, with a lodge either side. You come in from -Y."""
    p = Part(c, "Gate")
    wall = "Sandstone"
    outline = [(-4.0, -1.0), (-4.0, 6.2), (-3.2, 6.8), (3.2, 6.8), (4.0, 6.2), (4.0, -1.0), (2.1, -1.0), (2.1, 2.7)] + [(2.1 * math.cos(a), 2.7 + 2.1 * math.sin(a)) for a in span(0, PI, PI / 14)] + [(-2.1, -1.0)]
    p.prism(wall, outline, -1.1, 1.1, "y")
    for y in (-1.16, 1.16):
        for r, mat, w in ((2.2, "FairCream", .1), (2.52, "FairGold", .05)):
            p.tube(mat, [(r * math.cos(a), y, 2.7 + r * math.sin(a)) for a in span(0, PI, PI / 18)], w, 6)
        for a in span(0, PI, PI / 16):
            bulb(p, (2.36 * math.cos(a), y * 1.06, 2.7 + 2.36 * math.sin(a)), .06)
        for s in (-1, 1):
            p.lathe("FairCream", (s * 3.1, y * 1.05, -.6), [(.42, 0), (.42, .5), (.3, .6), (.26, 3.0), (.4, 3.2), (.44, 3.4)], "z", 14)
    for s in (-1, 1):
        p.box("FairCream", s * 4.2, s * 2.0, -1.3, 1.3, 2.75, 2.95, .03)
        p.ball("Lamp", (s * 3.6, 0, 7.45), .3, sub=2), p.cyl("FairGold", (s * 3.6, 0, 7.0), .14, .7, seg=10)
        x0, x1 = (4.0, 8.2) if s > 0 else (-8.2, -4.0)
        p.box(wall, x0, x1, -1.5, 1.5, -1.0, 3.6, .03), p.box("FairCream", x0 - .1, x1 + .1, -1.65, 1.65, 3.6, 3.85, .03)
        p.lathe("Patina", ((x0 + x1) / 2, 0, 3.85), [(1.5, 0), (1.4, .5), (1.0, 1.05), (.4, 1.35), (.12, 1.45), (.06, 2.2), (0, 2.2)], "z", 20)
        for x in (x0 + .8, (x0 + x1) / 2, x1 - .8):
            for y in (-1.53, 1.53):
                p.box("LampSoft", x - .38, x + .38, y - .02, y + .02, .9, 2.6, 0), p.box("FairCream", x - .5, x + .5, y - .05, y + .05, .7, .85, 0), p.prism("FairCream", [(x - .5, 2.65), (x, 3.05), (x + .5, 2.65)], y - .05, y + .05, "y")
        bulbs(p, (x0, -1.7, 3.72), (x1, -1.7, 3.72), .35, .055), flag(p, s * 8.0, 0, 3.8, "BoatBlue" if s > 0 else "FlowerYellow", 2.2)
    p.box("FairCream", -4.2, 4.2, -1.3, 1.3, 6.1, 6.35, .03)
    for s, y in ((-1, -1.13), (1, 1.13)):
        p.box("PaperCream", -3.3, 3.3, y - .03, y + .03, 5.5, 6.05, .01), p.text("BoatBlue", "MERRYMEAD  GARDENS", (0, y * 1.04, 5.77), .36, s)
    p.lathe("Patina", (0, 0, 6.8), [(2.7, 0), (2.7, .3), (2.5, 1.0), (1.9, 1.8), (1.0, 2.35), (.7, 2.45), (.7, 2.9), (.3, 3.2), (.05, 3.4), (.04, 5.6), (0, 5.6)], "z", 28)
    for k in range(10):
        a = TAU * k / 10
        for (r0, z0), (r1, z1) in zip([(2.74, .3), (2.54, 1.0), (1.94, 1.8)], [(2.54, 1.0), (1.94, 1.8), (1.04, 2.35)]):
            bulbs(p, (r0 * math.cos(a), r0 * math.sin(a), 6.8 + z0), (r1 * math.cos(a), r1 * math.sin(a), 6.8 + z1), .34, .05)
    flag(p, 0, 0, 11.6, "BoatBlue", 1.3)
    p.done()


def feathers(p, side):
    """Half a peacock's tail, spread; the bird itself stands in the middle."""
    for row, (r0, r1, n, mat) in enumerate(((2.05, 2.75, 9, "BoatBlue"), (1.4, 2.15, 7, "FairGreen"), (.7, 1.5, 6, "FlowerBlue"), (.1, .85, 5, "AwningGreen"))):
        y = .012 - .018 * row
        for k in range(n):
            a = PI / 2 * (k + .5) / n
            w = PI / 4 / n * 1.35
            o = [(r0 * math.cos(a - w * .7), r0 * math.sin(a - w * .7))] + [((r1 - .12 + .12 * math.sin(b)) * math.cos(a - w * math.cos(b)), (r1 - .12 + .12 * math.sin(b)) * math.sin(a - w * math.cos(b))) for b in span(0, PI, PI / 6)] + [(r0 * math.cos(a + w * .7), r0 * math.sin(a + w * .7))]
            p.prism(mat, [(side * x, z) for x, z in o], y - .008, y + .006, "y")
            e = r1 - .24
            p.lathe("FairGold", (side * e * math.cos(a), y - .012, e * math.sin(a)), [(0, -.006), (.12, -.004), (.12, .004), (0, .004)], "y", 12), p.lathe("CoatNavy", (side * e * math.cos(a), y - .02, e * math.sin(a)), [(0, -.006), (.065, -.004), (.065, .004), (0, .004)], "y", 10)


def m_peacock_theatre(c):
    """An open-air theatre in the Chinese taste. Its curtain is a peacock's tail, which folds down into the stage."""
    p = Part(c, "Theatre")
    p.box("FairMaroon", -5.2, 5.2, -2.3, 2.6, -1.0, 1.1, .03), p.box("Planks", -5.3, 5.3, -1.92, 2.7, 1.1, 1.18, .01), p.box("FairGold", -5.25, 5.25, -2.36, -2.1, 1.02, 1.16, .02)
    for k in range(13):
        x = -4.8 + .8 * k
        p.box("FairGold", x - .28, x + .28, -2.33, -2.3, .2, .8, .01), p.box("FairGreen", x - .2, x + .2, -2.35, -2.32, .28, .72, .01)
    p.box("BoatBlue", -3.1, 3.1, 2.3, 2.5, 1.1, 5.0, .01)                      # a painted scene: sky, hills and a little temple
    p.prism("AwningGreen", [(-3.1, 1.1), (-3.1, 2.4), (-2, 2.9), (-.8, 2.3), (.6, 2.7), (1.9, 2.2), (3.1, 2.8), (3.1, 1.1)], 2.24, 2.3, "y")
    p.prism("PaperCream", [(.7, 2.5), (.7, 3.3), (.5, 3.3), (1.3, 3.8), (2.1, 3.3), (1.9, 3.3), (1.9, 2.4)], 2.2, 2.25, "y")
    hole = [(-3.0, 1.1)] + [(-3.0 * math.cos(a), 1.35 + 3.0 * math.sin(a)) for a in span(0, PI, PI / 18)] + [(3.0, 1.1)]
    p.prism("FairGold", [(-5.0, 1.1), (-5.0, 5.0), (5.0, 5.0), (5.0, 1.1)] + hole[::-1], -1.9, -1.7, "y")
    p.tube("PillarRed", [(x, -1.93, z) for x, z in hole], .09, 6)
    for a, b in zip(hole[1:], hole[2:-1]):
        bulbs(p, (a[0] * 1.05, -1.98, a[1] + .05), (b[0] * 1.05, -1.98, b[1] + .05), .3, .05)
    for s in (-1, 1):
        p.box("FairMaroon", s * 5.0 - .1, s * 5.0 + .1, -1.8, 2.5, 1.1, 5.0, .02)
        for r, mat, y in ((.72, "PillarRed", -1.95), (.6, "FairGreen", -1.98), (.24, "FairGold", -2.0)):
            p.lathe(mat, (s * 4.05, y, 2.6), [(0, -.02), (r, -.02), (r, .03), (0, .03)], "y", 24)
        for k in range(8):
            a = TAU * k / 8
            p.tube("FairGold", [(s * 4.05 + .25 * math.cos(a), -2.02, 2.6 + .25 * math.sin(a)), (s * 4.05 + .58 * math.cos(a), -2.02, 2.6 + .58 * math.sin(a))], .025, 4)
        for x in (3.25, 4.9):
            p.cyl("PillarRed", (s * x, -2.05, 3.05), .13, 3.9, seg=12), p.cyl("FairGold", (s * x, -2.05, 1.25), .19, .2, seg=12), p.cyl("FairGold", (s * x, -2.05, 4.9), .19, .2, seg=12)
        x = s * 4.9                                          # a little tower at either end
        p.box("PillarRed", x - .8, x + .8, -1.7, -.1, 5.7, 7.0, .02)
        for q in (-.45, 0, .45):
            p.box("LampSoft", x + q - .15, x + q + .15, -1.73, -1.69, 5.95, 6.75, 0)
        eaves(p, "FairGreen", 1.45, 6.95, .3, 1.2, .4, at=(x, -.9)), p.tube("FairGold", [(x, -.9, 8.1), (x, -.9, 9.1)], .04, 6), p.ball("FairGold", (x, -.9, 8.6), .12, sub=1)
        lantern(p, (x + s * 1.4, -2.3, 6.65), .2)
    eaves(p, "FairGold", 6.0, 5.05, 1.1, 1.3, .5, "PillarRed", at=(0, .3), deep=3.2)
    p.box("FairMaroon", -1.6, 1.6, -2.35, -2.2, 4.55, 5.1, .02), p.text("FairCream", "THE  PEACOCK", (0, -2.37, 4.82), .3, -1)
    for row in range(3):                                    # people on benches
        y = -5.0 - 1.35 * row
        p.box("Planks", -4.2, 4.2, y - .18, y + .18, .36, .42, .01)
        for x in (-4, 0, 4):
            p.box("Iron", x - .05, x + .05, y - .15, y + .15, -.3, .37, 0)
        for k in range(7):
            x = -3.7 + 1.2 * k + .25 * math.sin(row * 3 + k * 2.1)
            if (row * 5 + k * 3) % 8 == 6:
                continue
            coat = ("CoatNavy", "FlowerPink", "CoatTan", "CoatRed", "CoatGrey", "FlowerYellow")[(row * 2 + k) % 6]
            turned(p, PI / 2, lambda: seated(p, (0, 0, .42), coat, "CoatGrey", ("Leather", "Straw", "Black")[k % 3], .75 if (k + row) % 4 == 0 else .95, (.3, -.15), 0, "Straw" if (k + row) % 5 == 2 else None), (x, y, 0))
    p.done()
    for name, s in (("TailL", -1), ("TailR", 1)):
        q = Part(c, name, (0, -2.0, 1.35))
        feathers(q, s)
        q.done()
    b = Part(c, "Peacock", (0, -2.06, 1.18))
    b.ball("CoatNavy", (0, 0, .3), .2, (1, .7, 1.4)), b.tube("BoatBlue", [(0, 0, .45), (.03, -.04, .7), (0, -.05, .95)], .07, 8), b.ball("BoatBlue", (0, -.06, 1.0), .1)
    b.tube("FairGold", [(0, -.13, 1.0), (0, -.24, .97)], .025, 5)
    for k in range(5):
        b.tube("FairGold", [(0, -.05, 1.08), (.07 * (k - 2), -.05, 1.28)], .01, 4), b.ball("BoatBlue", (.07 * (k - 2), -.05, 1.29), .03, sub=1)
    b.done()
    q = person(c, "Pierrot", (-1.6, .2, 1.18), "White", "White", "White", pose=.2)
    for k in range(3):
        q.ball("Black", (.16, 0, 1.05 + .15 * k), .035, sub=1)
    q.lathe("White", (0, 0, 1.46), [(.12, 0), (.26, .02), (.12, .05)], "z", 16)
    q.done()
    q = person(c, "Harlequin", (1.7, .3, 1.18), "FlowerYellow", "CoatNavy", "Black", pose=.25)
    for k in range(10):
        q.prism(("CoatNavy", "PillarRed")[k % 2], [(y, z) for y, z in ((-.16 + .11 * (k % 4), .8 + .17 * (k // 2)), (-.11 + .11 * (k % 4), .88 + .17 * (k // 2)), (-.06 + .11 * (k % 4), .8 + .17 * (k // 2)), (-.11 + .11 * (k % 4), .72 + .17 * (k // 2)))], .145, .165, "x")
    q.done()
    q = person(c, "Columbine", (0, .9, 1.18), "FlowerPink", "White", "", pose=.1)
    q.lathe("FlowerPink", (0, 0, .78), [(.14, .18), (.5, .02), (.52, 0), (.3, .02), (.1, .1)], "z", 20), q.ball("Straw", (-.05, 0, 1.8), .07, sub=1)
    q.done()


def m_dragon_boat(c):
    """A pleasure boat with a dragon at the bow and a lantern over the stern, heading +X, the water at z = 0."""
    p = Part(c, "Boat")
    t = bmesh.new()
    rows = []
    for i in range(13):
        u = i / 12
        x = -1.7 + 3.4 * u
        w = .78 * math.sin(PI * min(1, .18 + u * .78)) ** .6
        top = .38 + .35 * abs(2 * u - 1) ** 3
        rows.append([t.verts.new((x, s * w * k, z)) for s, k, z in ((-1, 1, top), (-1, .72, -.05), (-1, .1, -.25), (1, .1, -.25), (1, .72, -.05), (1, 1, top))])
    for a, b in zip(rows, rows[1:]):
        for k in range(5):
            t.faces.new((a[k], b[k], b[k + 1], a[k + 1]))
            t.faces.new([t.verts.new(v.co + Vector((0, 0, .02))) for v in (a[k + 1], b[k + 1], b[k], a[k])])
    t.faces.new(rows[0][::-1]), t.faces.new(rows[-1])
    p.take(t, "PillarRed", True, False, 50)
    for s in (0, 5):
        p.tube("FairGold", [v for v in [(-1.7 + 3.4 * i / 12, (-1 if s == 0 else 1) * .78 * math.sin(PI * min(1, .18 + i / 12 * .78)) ** .6, .38 + .35 * abs(i / 6 - 1) ** 3) for i in range(13)]], .035, 5)
    p.tube("FairGreen", [(1.6, 0, .4), (1.95, 0, .8), (1.9, 0, 1.25), (2.1, 0, 1.5)], .13, 8), p.ball("FairGreen", (2.2, 0, 1.52), .19, (1.5, .9, .85)), p.box("PillarRed", 2.3, 2.52, -.06, .06, 1.38, 1.43, .01)
    for s in (-1, 1):
        p.ball("White", (2.24, s * .12, 1.62), .05, sub=1), p.tube("FairGold", [(2.1, s * .08, 1.65), (1.85, s * .14, 1.9)], .03, 5)
    for k in range(5):
        p.prism("FairGold", [(1.72 + .04 * k, .62 + .2 * k), (1.58 + .04 * k, .82 + .2 * k), (1.78 + .04 * k, .78 + .2 * k)], -.02, .02, "y")
    p.tube("FairGreen", [(-1.6, 0, .6), (-1.9, 0, 1.0), (-1.75, 0, 1.5), (-1.45, 0, 1.6)], .07, 7), lantern(p, (-1.4, 0, 1.38), .16)
    for x, a, b in ((-.7, "CoatNavy", "FlowerPink"), (.35, "FlowerYellow", "CoatRed")):
        p.box("Planks", x - .18, x + .18, -.6, .6, .2, .25, .01)
        seated(p, (x, -.26, .25), a, "CoatGrey", "Leather", .9, (.36, .0), 0, "Straw" if x < 0 else None), seated(p, (x, .26, .25), b, "CoatGrey", "Straw", .9, (.3, -.1))
    p.done()


def m_lantern_string(c):
    """Ten centimetres of paper lanterns and greenery on a wire between two painted posts."""
    p = Part(c, "String")
    r = random.Random(4)
    for x in (-5, 5):
        p.tube("FairGreen", [(x, 0, -.8), (x, 0, 4.3)], .06, 8), p.ball("FairGold", (x, 0, 4.36), .1, sub=1), p.lathe("FairGreen", (x, 0, -.1), [(.16, 0), (.12, .3), (.07, .4)], "z", 10)
    sag = lambda x: 4.2 - .75 * (1 - (x / 5) ** 2)
    p.tube("Black", [(x, 0, sag(x)) for x in span(-5, 5, .5)], .014, 4)
    for k, x in enumerate(span(-4.3, 4.3, 1.075)):
        mat = ("PillarRed", "BoatBlue", "FlowerYellow")[k % 3]
        if k % 3 == 1:                              # long ones between round ones
            p.cyl("Lamp", (x, 0, sag(x) - .36), .11, .4, seg=10)
            for z in (-.14, -.58):
                p.cyl(mat, (x, 0, sag(x) + z), .13, .06, seg=10)
        else:
            lantern(p, (x, 0, sag(x) - .28), .17, mat)
    for k in range(60):
        x = r.uniform(-4.9, 4.9)
        p.ball("Hedge" if k % 4 else "FlowerPink", (x, r.uniform(-.05, .05), sag(x) + r.uniform(-.05, .04)), .05, (1.5, .8, .6), 1)
    p.done()


def m_garden_lamp(c):
    """A cast-iron post with a cluster of globes."""
    p = Part(c, "Lamp")
    p.lathe("FairGreen", (0, 0, -.5), [(.24, 0), (.24, .65), (.14, .8), (.08, 1.0), (.06, 3.2), (.1, 3.3), (.05, 3.4)], "z", 12)
    for k in range(4):
        a = TAU * k / 4
        p.tube("FairGreen", [(0, 0, 2.5), (.3 * math.cos(a), .3 * math.sin(a), 2.45), (.46 * math.cos(a), .46 * math.sin(a), 2.7)], .03, 5), p.ball("Lamp", (.46 * math.cos(a), .46 * math.sin(a), 2.85), .15, sub=2)
    p.ball("Lamp", (0, 0, 3.05), .19, sub=2)
    p.done()


def m_parterre(c):
    """A round bed of bulbs, planted in rings, with a clipped tree in the middle."""
    p = Part(c, "Bed")
    r = random.Random(3)
    p.lathe("SealDark", (0, 0, -.5), [(2.5, 0), (2.5, .6), (1.6, .72), (0, .8)], "z", 32), p.lathe("Stone", (0, 0, -.5), [(2.5, 0), (2.68, 0), (2.68, .68), (2.5, .68)], "z", 32)
    for rad, mat, h, n in ((2.28, "FlowerYellow", .34, 44), (1.98, "FlowerBlue", .42, 38), (1.66, "FlowerYellow", .48, 32), (1.34, "PillarRed", .58, 26), (1.02, "White", .62, 20)):
        for k in range(n):
            a = TAU * k / n + r.uniform(-.04, .04)
            x, y = rad * math.cos(a), rad * math.sin(a)
            p.tube("Hedge", [(x, y, .1), (x, y, .1 + h)], .018, 3), p.ball(mat, (x, y, .12 + h), .075, (1, 1, 1.3), 1)
    p.tube("Bark", [(0, 0, .2), (0, 0, 1.5)], .06, 6)
    for z, q in ((.75, .55), (1.45, .42), (2.05, .3)):
        p.ball("Hedge", (0, 0, z), q, (1, 1, .8), 2, .07, 2)
    p.done()
