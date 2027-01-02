"""More things to put down from the catalogue: houses, the village's own buildings, vehicles, and what stands about a railway.
Read by build_models.py, as things.py is."""
import math
import random

import bmesh
from mathutils import Matrix, Vector

from __main__ import PI, TAU, Part, both, board_wall, chimney, door, planks, road_wheel, sash, shell, slates, span
from things import beast, leaves, clump, one, person, stone


def ring(p, mat, x, y, z, r, thick, seg=22, axis="y"):
    p.tube(mat, [(x + r * math.cos(TAU * k / seg), y, z + r * math.sin(TAU * k / seg)) if axis == "y" else (x, y + r * math.cos(TAU * k / seg), z + r * math.sin(TAU * k / seg)) for k in range(seg + 1)], thick, 6)


def spoked(c, name, at, r, width, mat, spokes=10, rim=.06, parent=None):
    """A wheel that is a part of its own, turning about Y."""
    p = Part(c, name, at, parent)
    p.lathe(mat, (0, 0, 0), [(r - rim, -width / 2), (r, -width / 2), (r, width / 2), (r - rim, width / 2), (r - rim, -width / 2)], "y", 26)
    p.cyl(mat, (0, 0, 0), r * .17, width * 1.15, "y", seg=14)
    for k in range(spokes):
        a = TAU * k / spokes
        p.tube(mat, [(0, 0, 0), ((r - rim / 2) * math.cos(a), 0, (r - rim / 2) * math.sin(a))], .026, 5)
    p.done()
    return p


# --- houses -----------------------------------------------------------------------

def m_bungalow(c):
    """Nineteen-thirties: pebbledash on a brick plinth, a hipped tile roof, two bay windows and a porch between them."""
    p = Part(c, "House")
    w, d, h = 4.6, 3.0, 2.75
    p.box("Brick", -w - .05, w + .05, -d - .05, d + .05, -1.5, .6, .02)
    p.box("Limewash", -w, w, -d, d, .5, h, .01)
    e, top, r = .45, h + 2.5, 2.1
    for k in range(13):                       # a hipped roof, course by course
        u, v = k / 13, (k + 1) / 13 + .012
        t = bmesh.new()
        lo = [t.verts.new((a * ((w + e) * (1 - u) + r * u), b * (d + e) * (1 - u), h - .05 + (top - h) * u + .05)) for a, b in ((-1, -1), (1, -1), (1, 1), (-1, 1))]
        hi = [t.verts.new((a * ((w + e) * (1 - v) + r * v), b * (d + e) * max(0, 1 - v), h - .05 + (top - h) * v)) for a, b in ((-1, -1), (1, -1), (1, 1), (-1, 1))]
        un = [t.verts.new((q.co.x, q.co.y, q.co.z - .05)) for q in lo]
        for i in range(4):
            t.faces.new((lo[i], lo[(i + 1) % 4], hi[(i + 1) % 4], hi[i])), t.faces.new((un[i], un[(i + 1) % 4], lo[(i + 1) % 4], lo[i]))
        p.take(t, "Tile", False, True)
    p.tube("Tile", [(-r, 0, top + .0), (r, 0, top + .0)], .1, 8)
    for a in (-1, 1):
        for b in (-1, 1):
            p.tube("Tile", [(a * (w + e), b * (d + e), h), (a * r, 0, top)], .075, 7)
    p.box("White", -w - e, w + e, -d - e - .02, d + e + .02, h - .16, h - .02, .01)
    for x in (-2.6, 2.6):                     # bays
        o = [(x - 1.15, -d), (x - .75, -d - .7), (x + .75, -d - .7), (x + 1.15, -d)]
        p.prism("Brick", o, -1.2, .8, "z", .01)
        p.prism("Interior", [(x - 1.05, -d), (x - .7, -d - .62), (x + .7, -d - .62), (x + 1.05, -d)], .8, 2.3, "z")
        p.prism("White", [(a * 1.0 + (x * 0), b) for a, b in o], 2.25, h - .1, "z", .01)
        p.prism("White", [(x - 1.2, -d), (x - .78, -d - .76), (x + .78, -d - .76), (x + 1.2, -d)], .8, .88, "z", .01)
        for a, b in (((x - .75, -d - .68), (x - .75, -d - .68)), ((x - .25, -d - .68), 0), ((x + .25, -d - .68), 0), ((x + .75, -d - .68), 0), ((x - 1.12, -d - .03), 0), ((x + 1.12, -d - .03), 0)):
            p.box("White", a[0] - .035, a[0] + .035, a[1] - .035, a[1] + .035, .85, 2.3, .005)
        p.box("White", x - .75, x + .75, -d - .7, -d - .65, 1.78, 1.84, .005)
    p.box("Brick", -.95, -.75, -d - .75, -d - .55, -.5, 2.2, .01), p.box("Brick", .75, .95, -d - .75, -d - .55, -.5, 2.2, .01)
    p.prism("Tile", [(-1.2, 2.2), (1.2, 2.2), (0, 2.95)], -d - .95, -d + .4, "y", .02)
    p.prism("White", [(-1.0, 2.24), (1.0, 2.24), (0, 2.82)], -d - .97, -d - .94, "y")
    p.box("Flag", -1.0, 1.0, -d - 1.1, -d, -.5, .28, .02)
    door(p, 0, -d, .28, .42, 1.95, mat="BoatBlue")
    for x in (-2.9, 0, 2.9):
        sash(p, x, 1.6, d, .5, .58, 1, False)
    for s in (-1, 1):
        chimney(p, s * 2.6, .7, h + .9, h + 3.1, 2, .42)
    p.done()


def m_semi(c):
    """A pair, each the other way about: bays up both floors under tile-hung gables, doors at the two ends."""
    p = Part(c, "House")
    w, d, h = 4.9, 2.9, 5.1
    shell(p, w, d, h, "Brick", 2.5, roof="Tile")
    p.box("Limewash", -w - .03, w + .03, -d - .03, d + .03, 2.75, h, .01)
    for s in (-1, 1):
        x = s * 2.0
        o = lambda k: [(x - 1.15 * k, -d), (x - .85 * k, -d - .65 * k), (x + .85 * k, -d - .65 * k), (x + 1.15 * k, -d)]
        p.prism("Brick", o(1), -1.2, .85, "z", .01)
        p.prism("Interior", o(.94), .85, 2.35, "z")
        p.prism("Tile", o(1.02), 2.35, 3.25, "z", .02)
        for k in range(4):
            p.prism("Tile", o(1.035), 2.4 + k * .22, 2.45 + k * .22, "z")
        p.prism("Interior", o(.94), 3.25, 4.6, "z")
        p.prism("White", o(1.0), 4.6, 4.85, "z", .01)
        for z0, z1 in ((.85, 2.35), (3.25, 4.62)):
            for a, b in ((-1.1, .03), (-.83, .62), (-.28, .64), (.28, .64), (.83, .62), (1.1, .03)):
                p.box("White", x + a - .035, x + a + .035, -d - b - .035, -d - b + .035, z0, z1, .005)
            p.prism("White", o(1.04), z0 - .04, z0 + .03, "z")
            p.box("White", x - .85, x + .85, -d - .67, -d - .62, z1 - .48, z1 - .43, .005)
        p.prism("Limewash", [(x - 1.5, 4.85), (x + 1.5, 4.85), (x, 6.5)], -d - .6, 0, "y")      # the gable over it
        for q in (-1, 1):
            p.prism("Tile", [(x, 6.78), (x + q * 1.85, 4.78), (x + q * 1.85, 4.66), (x, 6.64)], -d - .85, 0, "y")
            p.prism("Creosote", [(x, 6.66), (x + q * 1.78, 4.72), (x + q * 1.78, 4.55), (x, 6.48)], -d - .87, -d - .8, "y")
        for k in (-.7, 0, .7):
            p.box("Creosote", x + k - .05, x + k + .05, -d - .64, -d - .58, 4.85, 6.4 - abs(k) * 1.1, .005)
        door(p, s * 4.15, -d, .2, .4, 2.05, mat="BoatBlue" if s < 0 else "BarnRed")
        p.prism("Tile", [(-d - .85, 2.5), (-d, 2.75), (-d, 2.65), (-d - .85, 2.4)], s * 4.15 - .65, s * 4.15 + .65)
        sash(p, s * 4.15, 3.95, -d - .03, .33, .5, arch_top=False)
        for z in (1.5, 3.95):
            sash(p, s * 1.3, z, d + .03, .45, .6, 1, False), sash(p, s * 3.4, z, d + .03, .45, .6, 1, False)
    chimney(p, 0, 0, h + 2.0, h + 4.1, 4, .85)
    p.done()


# --- the village ---------------------------------------------------------------------

def m_garage(c):
    """A country garage: a white front stepped up over two pairs of doors, and a pair of petrol pumps with glass globes."""
    p = Part(c, "House")
    w, d, h = 4.4, 3.2, 3.5
    p.box("Brick", -w, w, -d, d, -1.5, h, .01)
    slates(p, -w, w, 0, d, h, 1.3, .15, "RoofIron")
    for x in (-w, w - .12):
        p.prism("Brick", [(-d, h - .02), (d, h - .02), (0, h + 1.3)], x, x + .12)
    p.prism("Limewash", [(-w - .1, -1), (w + .1, -1), (w + .1, 3.7), (2.9, 3.7), (2.9, 4.5), (1.6, 4.5), (1.6, 5.1), (-1.6, 5.1), (-1.6, 4.5), (-2.9, 4.5), (-2.9, 3.7), (-w - .1, 3.7)], -d - .25, -d, "y", .02)
    for a, b, z in ((-w - .15, -2.9, 3.7), (2.9, w + .15, 3.7), (-2.95, -1.6, 4.5), (1.6, 2.95, 4.5), (-1.65, 1.65, 5.1)):
        p.box("BoatBlue", a, b, -d - .3, -d + .05, z - .02, z + .1, .01)
    p.text("BoatBlue", "GARAGE", (0, -d - .265, 4.35), .5, -1)
    p.box("BoatBlue", -3.9, 3.9, -d - .29, -d - .24, 3.15, 3.55, .01)
    p.text("White", "MOTORS  REPAIRED   *   TYRES   *   CYCLES".replace("*", "·"), (0, -d - .3, 3.34), .2, -1)
    p.box("Interior", -3.7, -.3, -d - .27, -d + 2.2, .06, 2.85, 0)
    p.box("DoorPaint", .4, 3.6, -d - .31, -d - .25, .05, 2.85, .01)
    for k in range(5):
        p.box("DoorPaint", .4 + k * .8 - .04, .4 + k * .8 + .04, -d - .35, -d - .3, .05, 2.85, .006)
    for k in range(4):
        p.box("Interior", .52 + k * .8, 1.1 + k * .8, -d - .325, -d - .31, 1.75, 2.6, 0)
    for s, x in ((-1, -3.7), (1, -.3)):       # the other pair stands open
        p.box("DoorPaint", x - .05, x + .05, -d - 1.75, -d - .25, .05, 2.85, .01)
    p.box("Flag", -w, w, -d - 4.0, -d, -.6, .05, .02)
    p.box("Stone", -1.9, 1.9, -d - 2.85, -d - 2.1, .0, .2, .03)
    for s, x in enumerate((-1.15, 1.15)):
        y = -d - 2.47
        m = "PillarRed" if s else "BoatBlue"
        p.box(m, x - .24, x + .24, y - .18, y + .18, .2, 1.45, .04)
        p.box("White", x - .18, x + .18, y - .2, y - .17, .9, 1.35, .01)
        p.cyl("PaperCream", (x, y - .205, 1.12), .14, .02, "y", seg=18)
        p.tube("Black", [(x, y - .22, 1.12), (x + .05, y - .22, 1.22)], .01, 4)
        p.cyl("Glass", (x, y, 1.8), .15, .68, seg=16)
        for k in range(4):
            a = PI / 4 + k * PI / 2
            p.tube("Brass", [(x + .17 * math.cos(a), y + .17 * math.sin(a), 1.45), (x + .17 * math.cos(a), y + .17 * math.sin(a), 2.16)], .014, 4)
        p.box(m, x - .2, x + .2, y - .18, y + .18, 2.14, 2.2, .02)
        p.ball("Lamp", (x, y, 2.43), .22, (1, .55, 1), 2)
        p.tube("Rubber", [(x + .25, y, 1.3), (x + .42, y - .03, .8), (x + .38, y - .05, .45), (x + .27, y - .05, .9)], .025, 6)
    for k in range(4):                          # tyres
        p.lathe("Rubber", (3.3, -d - .7, .1 + k * .17), [(.22, -.08), (.38, -.08), (.38, .08), (.22, .08), (.22, -.08)], "z", 18)
    p.cyl("Scorched", (2.55, -d - .65, .4), .26, .8, seg=16)
    p.done()
    for s, x in enumerate((-1.15, 1.15)):           # what is in the globes goes down as it is let out
        q = Part(c, "Petrol%d" % s, (x, -d - 2.47, 1.47))
        q.cyl("FruitOrange", (0, 0, .25), .12, .5, seg=14)
        q.done()
    person(c, "Man", (-.2, -d - 2.55, .2), "CoatNavy", "CoatNavy", "cap", pose=.1).done()


def m_forge(c):
    """The smithy: low stone walls, wide doors standing open on the fire, and the smith at his anvil in front."""
    p = Part(c, "House")
    w, d, h = 3.6, 2.6, 2.7
    shell(p, w, d, h, "StoneWall", 2.1, roof="Tile")
    p.box("Interior", -1.2, 1.2, -d - .03, -d + .1, 0, 2.3, 0)
    p.box("Wood", -1.35, 1.35, -d - .08, -d + .02, 2.3, 2.52, .02)
    p.box("Brick", -.8, .8, -d - .05, -d, 0, .8, .01)
    p.ball("LampRed", (0, -d - .03, .88), .3, (1.5, .4, .5), 2, .2, 3), p.ball("Candle", (.05, -d - .08, .92), .18, (1.4, .4, .5), 2, .2, 5)
    for s in (-1, 1):
        planks_ = Matrix.Rotation(s * .25, 3, "Z")
        p.box("BarnRed", s * 1.95 - .62, s * 1.95 + .62, -d - .3, -d - .22, .05, 2.3, .01, planks_)
        for z in (.5, 1.85):
            p.box("Iron", s * 1.95 - .6, s * 1.95 + .5, -d - .34, -d - .29, z - .05, z + .05, .005, planks_)
    sash(p, 2.95, 1.45, -d, .3, .45, arch_top=False)
    for x in (-2, 2):
        sash(p, x, 1.5, d, .45, .5, 1, False)
    p.box("Brick", -.6, .6, d - .6, d + .3, -1, h + 2.0, .02)
    chimney(p, 0, 1.6, h + .9, h + 3.3, 1, .6)
    for k in range(6):                          # shoes along the lintel, and a wheel for tyring
        x = -1.1 + k * .44
        p.tube("Iron", [(x + .1 * math.cos(a), -d - .1, 2.4 + .11 * math.sin(a)) for a in span(-.9, PI + .9, .4)], .022, 5)
    ring(p, "Wood", 3.2, -d - .35, .62, .58, .06)
    for k in range(6):
        a = PI * k / 6
        p.tube("Wood", [(3.2 + .56 * math.cos(a), -d - .35, .62 + .56 * math.sin(a)), (3.2 - .56 * math.cos(a), -d - .35, .62 - .56 * math.sin(a))], .03, 5)
    for k in range(7):
        p.tube("Iron", [(-2.6 + k * .1, -d - .1, 1.9), (-2.75 + k * .1, -d - .55, 0)], .02, 5)
    p.cyl("Log", (.3, -d - 1.7, .3), .28, .7, seg=14)                                             # the anvil on its block
    p.prism("Iron", [(-.18, .65), (.18, .65), (.11, .8), (.24, .9), (.24, 1.0), (-.24, 1.0), (-.5, .95), (-.24, .88), (-.11, .8)], -d - 1.8, -d - 1.6, "y", .01)
    p.cyl("Wood", (1.2, -d - 1.9, .28), .28, .56, seg=14)
    p.cyl("PondWater", (1.2, -d - 1.9, .54), .25, .02, seg=14)
    p.box("FruitOrange", .1, .42, -d - 1.74, -d - 1.67, 1.0, 1.04, .005)
    for x, k in ((-1.5, 3), (-1.3, 2)):
        p.box("Iron", x - .1, x + .1, -d - 1.5, -d - .6, 0, .05 * k, .01)
    p.done()
    s = person(c, "Smith", (-.35, -d - 1.7, 0), "White", "CoatGrey", "", pose=.14, arms=False)
    s.box("Leather", .1, .17, -.17, .17, .55, 1.35, .02)
    s.tube("White", [(0, .2, 1.42), (.22, .2, 1.15), (.5, .06, 1.07)], .053, 8), s.ball("Skin", (.52, .05, 1.07), .05, sub=1)
    s.tube("Iron", [(.5, .05, 1.07), (.68, .01, 1.03)], .014, 4)
    s.done()
    a = Part(c, "Hammer", (0, -.2, 1.42), s.obj)
    a.tube("White", [(0, 0, 0), (.2, -.03, -.12), (.42, .06, -.16)], .055, 8), a.ball("Skin", (.44, .07, -.16), .052, sub=1)
    a.tube("Wood", [(.42, .07, -.16), (.68, .16, -.23)], .018, 5)
    a.box("Steel", .62, .74, .1, .22, -.32, -.14, .015)
    a.done()


def m_school(c):
    """A village school: stone, tall pointed windows in a big gable, a low wing with the door, and a bell in a cote on the roof."""
    p = Part(c, "House")
    p.box("Stone", -5.1, 5.1, -2.5, 2.5, -1.5, .3, .02)
    p.box("StoneWall", -5, 1.4, -2.2, 2.2, .2, 3.1, .01)
    slates(p, -5, 1.4, 0, 2.2, 3.1, 2.3)
    p.prism("StoneWall", [(-2.2, 3.08), (2.2, 3.08), (0, 5.4)], -5, -4.88)
    p.box("StoneWall", 1.2, 5, -3.4, 2.4, .2, 3.6, .01)
    p.box("Stone", 1.1, 5.1, -3.5, 2.5, -1.5, .3, .02)
    for y in (-3.4, 2.28):
        p.prism("StoneWall", [(1.2, 3.58), (5, 3.58), (3.1, 6.3)], y, y + .12, "y")
    for s in (-1, 1):
        n = 14
        for k in range(n):
            u, v = k / n, (k + 1) / n + .02
            a, b = 2.2 * (1 - u), 2.2 * (1 - v)
            z0, z1 = 3.35 + 3.15 * u, 3.35 + 3.15 * v
            p.prism("Slate", [(3.1 + s * a, z0 + .05), (3.1 + s * max(b, 0), z1), (3.1 + s * max(b, 0), z1 - .06), (3.1 + s * a, z0 - .03)], -3.65, 2.65, "y")
        p.prism("White", [(3.1, 6.52), (3.1 + s * 2.2, 3.36), (3.1 + s * 2.2, 3.18), (3.1, 6.32)], -3.68, -3.6, "y")
    p.tube("Stone", [(3.1, -3.65, 6.52), (3.1, 2.65, 6.52)], .08, 7)

    def light(x, y, z0, z1, w, s):
        arch = [(x + w * math.cos(a) * (1 if math.cos(a) > 0 else 1), z1 + w * 1.5 * math.sin(a) ** .8) for a in span(0, PI, PI / 12)]
        big = [(x + (q - x) * 1.28, z if z <= z1 else z + .09) for q, z in arch]
        p.prism("Stone", [(x - w * 1.28, z0 - .1)] + [(x + w * 1.28, z0 - .1)] + big, *sorted((y, y + s * .04)), "y")
        p.prism("Interior", [(x - w, z0), (x + w, z0)] + arch, *sorted((y, y + s * .055)), "y")
        p.box("White", x - .025, x + .025, *sorted((y, y + s * .075)), z0, z1 + w * 1.4, .004)
        for z in span(z0, z1, .5):
            p.box("White", x - w, x + w, *sorted((y, y + s * .07)), z - .018, z + .018, .003)
    for x, h in ((2.2, 2.9), (3.1, 3.5), (4.0, 2.9)):
        light(x, -3.4, 1.1, h, .32, -1)
    for x in (-4.1, -2.9, -.1):
        light(x, -2.2, 1.0, 2.1, .3, -1)
    for x in (-4, -2.4, -.8):
        light(x, 2.2, 1.0, 2.1, .3, 1)
    p.box("StoneWall", -2.15, -.95, -2.9, -2.2, -.5, 2.5, .01)
    p.prism("Slate", [(-2.35, 2.45), (-.75, 2.45), (-1.55, 3.4)], -3.05, -2.0, "y", .01)
    door(p, -1.55, -2.9, .1, .4, 1.95, mat="BoatBlue")
    p.text("Groove", "SCHOOL", (-1.55, -3.07, 2.68), .2, -1)
    for x in (-3.4, -2.9):                        # the bellcote
        p.box("Stone", x - .1, x + .1, -.3, .3, 4.9, 6.3, .02)
    p.prism("Slate", [(-.45, 6.3), (.45, 6.3), (0, 6.9)], -3.6, -2.7, "x", .02)
    p.box("Flag", -5.1, 5.1, -5.8, -2.2, -.6, .05, .02)
    for a in ((-5.1, 2.2), (3.6, 5.1)):
        p.box("StoneWall", a[0], a[1], -5.9, -5.7, -.6, .9, .02), p.box("Stone", a[0], a[1], -5.95, -5.65, .9, 1.0, .02)
    chimney(p, .6, 1.2, 3.9, 6.2, 2, .4)
    p.done()
    b = Part(c, "Bell", (-3.15, 0, 6.2))
    b.lathe("Brass", (0, 0, -.55), [(.23, 0), (.2, .06), (.14, .3), (.08, .42), (0, .45)], "z", 18)
    b.box("Wood", -.22, .22, -.05, .05, -.12, .0, .01)
    b.ball("Iron", (0, 0, -.55), .05, sub=1)
    b.done()


def m_market_cross(c):
    """Five worn octagonal steps, a tall shaft and a carved head."""
    p = Part(c, "Cross")
    for k in range(4):
        r = 1.75 - .36 * k
        p.prism("Stone", [(r * math.cos(a + PI / 8), r * math.sin(a + PI / 8)) for a in span(0, TAU - PI / 4, PI / 4)], -.5 if k == 0 else .26 * k - .02, .26 * (k + 1), "z", .035)
    p.box("Stone", -.34, .34, -.34, .34, 1.02, 1.55, .05)
    p.lathe("Stone", (0, 0, 1.5), [(.24, 0), (.2, .1), (.15, .2), (.115, 2.6), (.17, 2.68), (.19, 2.76), (.13, 2.84)], "z", 8, 20)
    p.box("Stone", -.24, .24, -.16, .16, 4.3, 4.75, .03)
    for s in (-1, 1):
        p.box("Groove", -.13, .13, *sorted((s * .155, s * .165)), 4.36, 4.64, 0)
        p.box("Stone", -.05, .05, *sorted((s * .15, s * .2)), 4.37, 4.62, .02)
    p.prism("Stone", [(-.3, 4.75), (.3, 4.75), (0, 5.05)], -.2, .2, "y", .02)
    p.box("Stone", -.045, .045, -.045, .045, 5.0, 5.42, .01), p.box("Stone", -.15, .15, -.045, .045, 5.2, 5.29, .01)
    p.done()


def m_cinema(c):
    """A small-town picture house of the thirties: cream render, rounded corners, a fin up the middle and a canopy with bulbs."""
    p = Part(c, "House")
    w, d = 4.6, 5.0
    p.box("Brick", -w + .1, w - .1, -d + 1.6, d, -1.5, 6.2, .01)
    p.box("RoofGrey", -w, w, -d + 1.5, d + .1, 6.2, 6.4, .02)
    o = [(-w, -d + 2.0)] + [(-w + .9 - .9 * math.cos(a), -d + .9 - .9 * math.sin(a)) for a in span(0, PI / 2, PI / 14)] + [(w - .9 + .9 * math.sin(a), -d + .9 - .9 * math.cos(a)) for a in span(0, PI / 2, PI / 14)] + [(w, -d + 2.0)]
    p.prism("CreamWall", o, -1.5, 7.2, "z", 0, 30)
    q = lambda k: [(x * k, -d + 2.0 + (y + d - 2.0) * k) for x, y in o]
    for z in (4.2, 4.55, 4.9):
        p.prism("BoatBlue", q(1.008), z, z + .12, "z", 0, 30)
    p.prism("Stone", q(1.015), 7.1, 7.3, "z", 0, 30)
    p.prism("Stone", q(1.01), -1.5, .35, "z", 0, 30)
    for s in (-1, 1):
        for k in range(3):
            p.box("CreamWall", *sorted((s * (.55 + .3 * k), s * (.8 + .3 * k))), -d - .28 + .09 * k, -d + .5, 3.3, 8.2 - .45 * k, .03)
        for x in (2.5, 3.3):
            p.box("Interior", s * x - .25, s * x + .25, -d - .01, -d + .05, 5.3, 6.6, 0)
            for z in span(5.3, 6.6, .325):
                p.box("White", s * x - .25, s * x + .25, -d - .03, -d, z - .02, z + .02, 0)
    p.box("BoatBlue", -.5, .5, -d - .42, -d + .5, 3.3, 9.1, .05)
    for k, l in enumerate("REGAL"):
        p.text("Lamp", l, (0, -d - .435, 8.4 - k * .98), .66, -1)
    o2 = [(-3.9, -d), (-3.9, -d - .9), (-3.3, -d - 1.5), (3.3, -d - 1.5), (3.9, -d - .9), (3.9, -d)]
    p.prism("BoatBlue", o2, 2.75, 3.3, "z", .02)
    p.box("PaperCream", -3.0, 3.0, -d - 1.53, -d - 1.48, 2.83, 3.22, .005)
    p.text("Groove", "THE  LAST  TRAIN  HOME", (0, -d - 1.54, 3.02), .25, -1)
    p.box("Interior", -2.5, 2.5, -d - .02, -d + .05, .1, 2.45, 0)
    for x in span(-2.5, 2.5, 5 / 6):
        p.box("Brass", x - .04, x + .04, -d - .07, -d, .1, 2.45, .005)
        p.box("Brass", x - .3, x + .3, -d - .1, -d - .05, 1.05, 1.11, .005)
    p.box("Flag", -3.1, 3.1, -d - 1.2, -d + .1, -.6, .1, .03)
    for s in (-1, 1):
        p.box("BoatBlue", s * 3.3 - .42, s * 3.3 + .42, -d - .07, -d - .01, .7, 2.3, .01)
        p.box("PaperCream", s * 3.3 - .34, s * 3.3 + .34, -d - .085, -d - .06, .78, 2.22, 0)
        p.text("Groove", "NOW\nSHOWING" if s < 0 else "NEXT\nWEEK", (s * 3.3, -d - .09, 1.5), .11, -1)
    p.done()
    for g in range(3):                              # bulbs round the canopy, lit a third at a time
        b = Part(c, "Bulbs%d" % g)
        k = 0
        for a, e in zip(o2[1:], o2[2:-1]):
            n = max(3, round(math.dist(a, e) / .3))
            for i in range(n):
                if k % 3 == g:
                    for z in (2.72, 3.34):
                        b.ball("Lamp", (a[0] + (e[0] - a[0]) * i / n, a[1] + (e[1] - a[1]) * i / n - .0, z), .055, sub=1)
                k += 1
        b.done()


def m_market_stall(c):
    """Trestles under a striped awning, heaped with fruit and vegetables."""
    p = Part(c, "Stall")
    for x in (-1.4, 1.4):
        p.tube("Wood", [(x, -.75, 0), (x, -.75, 2.1)], .035, 6), p.tube("Wood", [(x, .6, 0), (x, .6, 2.5)], .035, 6)
        p.tube("Wood", [(x, -1.1, 2.0), (x, .7, 2.52)], .03, 5)
    n = 14
    for i in range(n):
        x0 = -1.6 + 3.2 * i / n
        m = "White" if i % 2 else "BoatBlue"
        p.prism(m, [(-1.2, 2.02), (.75, 2.58), (.75, 2.55), (-1.2, 1.99)], x0, x0 + 3.2 / n)
        p.prism(m, [(x0, 2.01), (x0 + 3.2 / n, 2.01), (x0 + 3.2 / n, 1.84), (x0 + 1.6 / n, 1.76), (x0, 1.84)], -1.21, -1.19, "y")
    p.box("Wood", -1.5, 1.5, -.65, .3, .78, .84, .01)
    p.box("Sack", -1.48, 1.48, -.68, -.64, .15, .82, .01)
    r = random.Random(3)
    for k, (m, s) in enumerate((("FruitOrange", .07), ("Cabbage", .11), ("PillarRed", .065), ("FlowerYellow", .06), ("Hedge", .07))):
        x = -1.2 + k * .6
        p.prism("Wood", [(-.6, .84), (.25, 1.02), (.25, 1.14), (-.6, .96)], x - .27, x + .27)
        for i in range(26):
            a, b = r.uniform(-.21, .21), r.uniform(0, 1)
            p.ball(m, (x + a, -.55 + .75 * b, 1.0 + .17 * b + r.uniform(0, .05)), s * r.uniform(.9, 1.1), sub=1)
    for x in (-.9, .2, 1.0):
        p.lathe("Sack", (x, -1.05, 0), [(0, 0), (.2, 0), (.24, .25), (.22, .4), (.18, .4)], "z", 12)
        for i in range(7):
            p.ball("Terracotta" if x < 0 else "Cabbage", (x + r.uniform(-.13, .13), -1.05 + r.uniform(-.13, .13), .4), .075, sub=1)
    p.done()
    person(c, "Man", (.3, .75, 0), "White", "CoatGrey", "cap", pose=.05).done()


def m_windmill(c):
    """A tower mill: tarred brick tapering to a white cap like a boat, a stage round it, four shuttered sails and a fantail."""
    p = Part(c, "Tower")
    H = 12.0
    R = lambda z: 2.65 - (2.65 - 1.6) * z / H
    p.lathe("Brick", (0, 0, 0), [(R(0) + .1, -1.5), (R(0) + .1, .1)] + [(R(z), z) for z in span(.1, H, 1.5)] + [(0, H)], "z", 32)
    for z, n in ((3.3, 1),):
        p.lathe("WoodGrey", (0, 0, z), [(R(z) - .05, 0), (R(z) + .95, 0), (R(z) + .95, .08), (R(z) - .05, .08)], "z", 32)
        for k in range(20):
            a = TAU * k / 20
            x, y = math.cos(a), math.sin(a)
            p.tube("White", [(x * (R(z) + .88), y * (R(z) + .88), z), (x * (R(z) + .88), y * (R(z) + .88), z + .75)], .028, 5)
            if k % 2 == 0:
                p.tube("WoodGrey", [(x * (R(z) + .8), y * (R(z) + .8), z), (x * R(z - 1), y * R(z - 1), z - 1.0)], .05, 6)
        for h in (.4, .75):
            p.tube("White", [((R(z) + .88) * math.cos(TAU * k / 40), (R(z) + .88) * math.sin(TAU * k / 40), z + h) for k in range(41)], .026, 5)
    door(p, 0, -R(0) - .03, .0, .5, 2.0, mat="BoatBlue")
    door(p, .0, -R(3.4) - .02, 3.4, .4, 1.7, mat="BoatBlue")
    for z in (1.7, 6.2, 8.3, 10.2):
        for s in ((1,) if z < 5 else (-1, 1)):
            sash(p, 0, z, s * (R(z) + .02), .3, .42, s, False)
    p.lathe("Iron", (0, 0, H - .1), [(1.62, 0), (1.78, .05), (1.78, .22), (0, .22)], "z", 28)
    t = bmesh.new()                                  # the cap: an upturned boat
    rows = []
    for k in range(13):
        u = -1 + 2 * k / 12
        w = 1.68 * (1 - abs(u) ** 3.2) ** .5 + .04
        rows.append([t.verts.new((w * math.cos(a) * (1.0 if math.sin(a) < .5 else 1), u * 2.15, H + .1 + 1.75 * (1 - .22 * abs(u) ** 3) * max(0, math.sin(a)) ** .8 * (1 - .0 * u))) for a in span(0, PI, PI / 14)])
    for a, b in zip(rows, rows[1:]):
        for i in range(len(a) - 1):
            t.faces.new((a[i], a[i + 1], b[i + 1], b[i]))
    t.faces.new(rows[0]), t.faces.new(rows[-1])
    p.take(t, "White", True, True, 40)
    p.cyl("Iron", (0, -2.1, H + .75), .16, 1.1, "y", seg=12)
    for s in (-1, 1):                                # the fan stage at the back
        p.tube("White", [(s * .5, 1.9, H + .1), (s * .35, 3.3, H + .9), (s * .3, 3.35, H + 1.9)], .06, 6)
        p.tube("White", [(s * .4, 1.8, H + 1.3), (s * .32, 3.35, H + 1.3)], .045, 5)
    p.done()
    f = Part(c, "Fan", (0, 3.35, H + 1.95))
    f.cyl("BoatBlue", (0, 0, 0), .08, .8, "x", seg=10)
    for k in range(8):
        a = TAU * k / 8
        q = Matrix.Rotation(a, 3, "X") @ Matrix.Rotation(.5, 3, "Z")
        t = bmesh.new()
        for m, n in ((-.012, 1), (.012, -1)):
            t.faces.new([t.verts.new(q @ Vector((x, m, z))) for x, z in ((-.05, .1), (.05, .1), (.17, .95), (-.17, .95))][::n])
        f.take(t, "BoatBlue" if k % 2 else "White", False)
    f.done()
    s = Part(c, "Sails", (0, -2.7, H + .75))
    s.box("Iron", -.2, .2, -.16, .16, -.2, .2, .04)
    for k in range(4):
        q = Matrix.Rotation(k * PI / 2, 3, "Y")

        def bar(mat, x0, x1, y0, y1, z0, z1):
            t = bmesh.new()
            bmesh.ops.create_cube(t, size=1)
            for v in t.verts:
                v.co = q @ Vector((x0 if v.co.x < 0 else x1, y0 if v.co.y < 0 else y1, z0 if v.co.z < 0 else z1))
            s.take(t, mat, False)
        bar("White", -.1, .1, -.06, .08, 0, 7.6)
        for x in (-.28, 1.05):
            bar("White", x - .03, x + .03, -.04, .02, 1.3, 7.55)
        for i in range(8):
            bar("White", -.3, 1.07, -.04, .03, 1.3 + i * .89, 1.36 + i * .89)
        for i in range(28):                              # the shutters, each a little open
            z = 1.36 + i * .222
            t = bmesh.new()
            bmesh.ops.create_cube(t, size=1)
            m = Matrix.Rotation(.5, 3, "X")
            for v in t.verts:
                v.co = q @ (m @ Vector((v.co.x * .88, v.co.y * .012, v.co.z * .2)) + Vector((.58, -.01, z + .1)))
            s.take(t, "White", False)
    s.done()


def m_sack(c):  # hangs from its neck at the origin
    p = Part(c, "Sack")
    p.lathe("Sack", (0, 0, -.72), [(0, 0), (.17, .02), (.21, .2), (.19, .5), (.07, .62), (.1, .72), (0, .7)], "z", 12)
    p.done()


def m_pupil0(c):
    person(c, "Pupil", (0, 0, 0), "CoatGrey", "CoatGrey", "cap", k=.68, pose=.25).done()


def m_pupil1(c):
    person(c, "Pupil", (0, 0, 0), "CoatRed", "", "", skirt=True, k=.66, pose=.22, hair="Straw").done()


def m_fire_station(c):
    """Brick, with a hose tower, and two bays. The doors of one are parts of their own, and so is the engine behind them."""
    p = Part(c, "House")
    w, d, h = 4.2, 4.0, 4.6
    p.box("Flag", -w - .1, w + .1, -d - 3.0, d, -.6, .05, .02)
    for a in (((-w, w), (d - .2, d)), ((-w, -w + .2), (-d, d)), ((w - .2, w), (-d, d))):
        p.box("Brick", *a[0], *a[1], -1.5, h, .01)
    for a, b in ((-w, -3.5), (-.35, .35), (3.5, w)):
        p.box("Brick", a, b, -d, -d + .3, -1.5, 3.3, .01)
    p.box("Brick", -w, w, -d, -d + .3, 3.1, h + .6, .01)
    p.box("Stone", -w - .08, w + .08, -d - .1, -d + .35, h + .5, h + .72, .03)
    p.box("Stone", -w, w, -d - .05, -d + .05, 3.05, 3.35, .02)
    p.box("White", -2.6, 2.6, -d - .04, -d + .02, 3.72, 4.58, .01)
    p.text("BoatBlue", "FIRE  STATION", (0, -d - .05, 4.15), .46, -1)
    p.box("RoofGrey", -w, w, -d + .2, d, h, h + .15, .01)
    p.box("Groove", -w + .2, w - .2, d - .3, d - .19, 0, h, 0)
    p.box("Interior", -3.0, -1.0, d - .32, d - .29, 2.2, 3.2, 0)
    p.box("PillarRed", .35, 3.5, -d + .1, -d + .18, .05, 3.1, .01)
    for k in range(5):
        p.box("PillarRed", .35 + k * .787 - .04, .35 + k * .787 + .04, -d + .06, -d + .12, .05, 3.1, .005)
    for k in range(4):
        p.box("Interior", .47 + k * .787, 1.02 + k * .787, -d + .085, -d + .1, 1.9, 2.8, 0)
    p.box("Brick", w - 1.7, w, d - 1.9, d, -1.5, 9.2, .01)                                       # the tower, for drying hoses
    for z in (5.4, 8.9):
        p.box("Stone", w - 1.78, w + .08, d - 1.98, d + .08, z, z + .18, .02)
    for z in (6.2, 7.2):
        p.box("Interior", w - 1.1, w - .6, d - 1.92, d - 1.89, z, z + .65, 0), p.box("Interior", w - .01, w + .02, d - 1.2, d - .7, z, z + .65, 0)
    p.prism("Slate", [(d - 2.05, 9.08), (d + .15, 9.08), (d - .95, 10.1)], w - 1.85, w + .15, "x", .01)
    p.tube("Iron", [(-.0, -d, 3.9), (0, -d - .5, 3.9)], .03, 5)
    p.done()
    for s, x in ((-1, -3.5), (1, -.35)):
        g = Part(c, "Door%d" % (s > 0), (x, -d + .14, 0))
        a, b = sorted((0, -s * 1.57))
        g.box("PillarRed", a, b, -.04, .04, .05, 3.1, .01)
        for k in range(3):
            q = a + k * 1.57 / 2
            g.box("PillarRed", q - .04 if k else q, q + .04, -.08, .03, .05, 3.1, .005)
        for k in range(2):
            g.box("Interior", a + .12 + k * .787, a + .67 + k * .787, -.055, -.04, 1.9, 2.8, 0)
        g.done()
    b = Part(c, "Bell", (0, -d - .45, 3.9))
    b.lathe("Brass", (0, 0, -.5), [(.24, 0), (.2, .06), (.14, .3), (.07, .42), (0, .45)], "z", 18), b.ball("Iron", (0, 0, -.5), .05, sub=1)
    b.done()
    e = Part(c, "Engine", (-1.93, 0, 0))                   # faces out, along -Y
    R = Matrix.Rotation(0, 3, "Z")
    e.box("Black", -.55, .55, -2.6, 2.7, .5, .7, .02, R)
    e.box("PillarRed", -.42, .42, -3.0, -1.7, .7, 1.35, .1, R, 3)
    e.box("Brass", -.36, .36, -3.06, -2.98, .62, 1.38, .03)
    e.box("PillarRed", -.85, .85, -1.7, 2.6, .7, 1.3, .05)
    e.box("Leather", -.75, .75, -1.35, -.9, 1.3, 1.5, .04), e.box("Leather", -.75, .75, -.95, -.85, 1.4, 1.95, .04)
    e.box("Glass", -.7, .7, -1.72, -1.7, 1.35, 2.0, 0)
    for s in (-1, 1):
        e.cyl("Brass", (s * .55, -2.75, 1.15), .15, .22, "y", seg=16), e.cyl("Lamp", (s * .55, -2.87, 1.15), .13, .02, "y", seg=16)
        for y in (-2.25, 1.7):
            e.lathe("Rubber", (s * .78, y, .45), [(.3, -.09), (.45, -.09), (.45, .09), (.3, .09), (.3, -.09)], "x", 20), e.cyl("PillarRed", (s * .78, y, .45), .31, .1, "x", seg=18)
            e.prism("PillarRed", [(y + .6 * math.cos(a), .45 + .55 * math.sin(a)) for a in span(0, PI, .3)], *sorted((s * .66, s * .9)), "x", .01)
        e.tube("Wood", [(s * .35, -1.9, 2.15), (s * .35, 3.0, 2.15)], .04, 6)
        e.tube("Brass", [(s * .82, -.8, 1.55), (s * .82, 2.5, 1.55)], .025, 5)
        for y in span(-.8, 2.5, 1.1):
            e.tube("Brass", [(s * .82, y, 1.3), (s * .82, y, 1.55)], .02, 4)
    for k in range(15):
        e.tube("Wood", [(-.35, -1.8 + k * .33, 2.15), (.35, -1.8 + k * .33, 2.15)], .02, 4)
    for y in (-1.6, 2.4):
        for s in (-1, 1):
            e.tube("Brass", [(s * .35, y, 1.3), (s * .35, y, 2.15)], .025, 5)
    e.lathe("Sack", (0, 1.2, 1.65), [(.1, -.3), (.32, -.3), (.32, .3), (.1, .3)], "x", 16)
    e.lathe("Brass", (.3, -1.95, 1.55), [(.13, 0), (.1, .04), (.06, .16), (0, .18)], "z", 12)
    for k, (x, y) in enumerate(((-.4, -1.12), (.4, -1.12))):
        e.ball("CoatNavy", (x, y, 1.75), .2, (1, .75, 1.4)), e.ball("Skin", (x, y, 2.13), .1), e.ball("Brass", (x, y, 2.19), .125, (1, 1.1, .85))
    e.done()


# --- on the road ------------------------------------------------------------------------

def m_tractor(c):
    """A Fordson of about 1930, facing +X: steel wheels, no cab, and its driver. The wheels are parts of their own."""
    p = Part(c, "Tractor")
    p.box("BoatBlue", -.35, 1.45, -.2, .2, .55, 1.0, .06)
    p.prism("BoatBlue", [(.35, 1.0), (1.4, 1.0), (1.4, 1.42), (1.3, 1.5), (.35, 1.5)], -.24, .24, "y", .05)
    p.box("RoofGrey", 1.4, 1.55, -.28, .28, .7, 1.52, .04)
    for k in range(7):
        p.box("Black", 1.55, 1.57, -.22 + k * .073 - .012, -.22 + k * .073 + .012, .78, 1.42, 0)
    p.box("BoatBlue", -.75, -.1, -.3, .3, .5, 1.05, .08)
    p.cyl("Iron", (.9, .1, 1.85), .045, .8, seg=8), p.cyl("Iron", (.6, -.27, 1.2), .09, .32, seg=10)
    p.tube("Iron", [(.2, 0, 1.2), (-.15, 0, 1.5)], .025, 5), ring(p, "Iron", -.17, 0, 1.52, .0, .0) if False else None
    p.tube("Iron", [(-.17 + .1 * math.sin(a), .2 * math.cos(a), 1.52 + .17 * math.sin(a)) for a in span(0, TAU, .4)], .018, 5)
    p.prism("Iron", [(-1.05, 1.12), (-.72, 1.06), (-.72, 1.1), (-1.05, 1.17)], -.2, .2, "y", .01), p.box("Iron", -1.1, -1.05, -.2, .2, 1.12, 1.35, .02)
    p.tube("Iron", [(-.9, 0, 1.1), (-.6, 0, .8)], .035, 5)
    p.cyl("Iron", (-.45, 0, .74), .05, 1.5, "y", seg=8), p.cyl("Iron", (1.25, 0, .42), .04, 1.1, "y", seg=8)
    for s in (-1, 1):
        p.prism("BoatBlue", [(-.45 + .86 * math.cos(a), .74 + .86 * math.sin(a)) for a in span(.7, 2.9, .2)] + [(-.45 + .82 * math.cos(a), .74 + .82 * math.sin(a)) for a in span(2.9, .7, .2)], *sorted((s * .42, s * .75)), "y")
    p.done()
    for s in (-1, 1):
        q = spoked(c, "Wheel%d" % (s > 0), (-.45, s * .58, .74), .74, .26, "FruitOrange", 10, .05)
        g = Part(c, "Grips%d" % (s > 0), (0, 0, 0), q.obj)
        for k in range(14):
            a = TAU * k / 14
            g.box("Iron", -.03, .03, -.13, .13, .73, .8, 0, None) if k == 0 else g.tube("Iron", [(.76 * math.cos(a), -.12, .76 * math.sin(a)), (.76 * math.cos(a + .12), .12, .76 * math.sin(a + .12))], .03, 4)
        g.done()
        spoked(c, "Steer%d" % (s > 0), (1.25, s * .48, .42), .42, .14, "FruitOrange", 8, .05)
    d = Part(c, "Driver", (-.85, 0, 1.15))
    for y in (-.1, .1):
        d.tube("Leather", [(0, y, .07), (.35, y * 1.6, .05), (.42, y * 1.8, -.35)], .075, 8), d.ball("Black", (.47, y * 1.8, -.4), .07, (1.5, .9, .7), 1)
        d.tube("CoatTan", [(0, y * 1.9, .5), (.25, y * 2.2, .25), (.58, y * 1.6, .4)], .052, 7)
    d.ball("CoatTan", (0, 0, .32), .2, (.75, 1.05, 1.6)), d.ball("Skin", (.03, 0, .77), .1, (1, .86, 1.15))
    d.lathe("CoatGrey", (.02, 0, .84), [(.12, 0), (.145, .03), (.1, .08), (0, .09)], "z", 14)
    d.done()


def m_gypsy_caravan(c):
    """A bow-top: green canvas over hoops on a carved and painted dray, standing with its shafts down and the steps out."""
    p = Part(c, "Van")
    n = 15
    for k in range(n + 1):                       # ribs, and canvas between
        pass
    o = [(1.0 * math.cos(a) * (1.0 if math.sin(a) < .3 else 1), 1.55 + 1.35 * math.sin(a)) for a in span(0, PI, PI / 18)]
    p.prism("AwningGreen", o, -1.55, 1.45, "x", 0, 40)
    for x in (-1.45, -.7, .05, .75, 1.35):
        p.tube("DoorPaint", [(x, y * 1.008, 1.55 + (z - 1.55) * 1.008) for y, z in o], .03, 5)
    for s, x in ((-1, -1.56), (1, 1.46)):           # the ends, set back a little
        p.prism("BarnRed", [(y * .9, 1.55 + (z - 1.55) * .9) for y, z in o], *sorted((x, x + s * .03)), "x")
        for y in span(-.78, .78, .2):
            p.box("Brass", *sorted((x + s * .03, x + s * .045)), y - .012, y + .012, 1.55, 1.55 + 1.1 * math.sqrt(max(0, 1 - y * y)), 0)
    for s in (-1, 1):
        p.prism("BarnRed", [(s * .72, .95), (s * 1.05, 1.6), (s * 1.0, 1.62), (s * .66, .95)], -1.55, 1.5, "x")
        for k in range(8):
            x = -1.4 + k * .39
            p.tube("FlowerYellow", [(x, s * .77, 1.02), (x + .17, s * .93, 1.32), (x + .34, s * .77, 1.02)], .018, 4)
        p.tube("FlowerYellow", [(-1.55, s * 1.05, 1.6), (1.5, s * 1.05, 1.6)], .035, 5)
    p.box("BarnRed", -1.55, 1.95, -.7, .7, .85, .97, .02)
    p.box("Interior", 1.49, 1.51, -.28, .28, 1.05, 2.45, 0)
    for y in (-.33, .33):
        p.box("FlowerYellow", 1.49, 1.54, y - .05, y + .05, 1.0, 2.55, .008)
    p.box("DoorPaint", 1.5, 1.55, -.28, .28, 1.0, 1.65, .01)
    p.box("Interior", -1.605, -1.59, -.3, .3, 1.75, 2.35, 0)
    for y in (-.3, 0, .3):
        p.box("White", -1.625, -1.6, y - .025, y + .025, 1.72, 2.38, .004)
    for a in ((1.95, -.25), (1.95, .25)):
        p.tube("FlowerYellow", [(a[0], a[1] * 1.6, .9), (3.0, a[1] * 1.8, .45), (4.3, a[1] * 1.9, .08)], .045, 6)
    for k in range(4):                              # steps
        p.box("BarnRed", 2.0 + k * .2, 2.22 + k * .2, -.02, .6, .72 - k * .2, .76 - k * .2, .008)
    p.cyl("Iron", (-.6, .45, 2.95), .07, .7, seg=10), p.lathe("Iron", (-.6, .45, 3.28), [(.13, 0), (.03, .1), (0, .1)], "z", 10)
    for x, r in ((-.95, .68), (1.05, .55)):
        p.cyl("Iron", (x, 0, r), .045, 1.7, "y", seg=8)
    p.cyl("Scorched", (2.8, -1.5, .32), .16, .22, seg=14), p.tube("Iron", [(2.8, -1.5, .9), (2.8, -1.5, .42)], .012, 4)     # a pot over the fire
    for a in (0, 2.1, 4.2):
        p.tube("Wood", [(2.8 + .5 * math.cos(a), -1.5 + .5 * math.sin(a), 0), (2.8, -1.5, 1.0)], .025, 5)
    for k in range(6):
        p.tube("Scorched", [(2.8 + .28 * math.cos(k), -1.5 + .28 * math.sin(k), .03), (2.8, -1.5, .1)], .03, 5)
    p.done()
    for k, (x, r) in enumerate(((-.95, .68), (1.05, .55))):
        for s in (-1, 1):
            spoked(c, "Rim%d%d" % (k, s > 0), (x, s * .82, r), r, .09, "FlowerYellow", 12, .07)


def m_steam_roller(c):
    """A ten-ton roller facing +X: a dark green boiler, brass-capped chimney, canopy, flywheel and motion. What turns is in parts of its own."""
    p = Part(c, "Roller")
    p.lathe("Paint", (-.6, 0, 1.45), [(.0, 0), (.4, 0), (.4, 1.9), (.42, 1.92), (.42, 2.35), (.0, 2.35)], "x", 24)
    for x in (-.1, .5, 1.1):
        p.lathe("Brass", (x, 0, 1.45), [(.405, 0), (.415, .01), (.415, .05), (.405, .06)], "x", 24)
    p.box("Paint", -1.3, -.55, -.48, .48, .7, 1.9, .05)
    p.lathe("Black", (1.5, 0, 1.8), [(.2, 0), (.14, .12), (.12, 1.1)], "z", 16), p.lathe("Copper", (1.5, 0, 2.88), [(.12, 0), (.2, .12), (.21, .18), (.14, .2), (.1, .1)], "z", 16)
    p.prism("Paint", [(1.4, 1.1), (1.75, 1.1), (1.95, 1.55), (1.95, 1.8), (1.5, 1.7)], -.25, .25, "y", .03)     # the headstock
    p.cyl("Iron", (1.9, 0, 1.4), .08, .6, seg=10)
    for s in (-1, 1):
        p.box("Paint", 1.35, 2.45, *sorted((s * .68, s * .76)), .5, .68, .02)
    p.box("Paint", 1.8, 2.0, -.76, .76, 1.08, 1.22, .03)
    for s in (-1, 1):
        p.tube("Paint", [(1.9, s * .72, 1.15), (1.9, s * .72, .58)], .05, 6)
    p.box("Iron", -.2, .75, -.32, .2, 1.85, 2.1, .04)                     # cylinder and motion
    p.tube("Steel", [(.1, -.1, 2.2), (-.75, -.1, 2.12)], .03, 6), p.cyl("Steel", (-.75, 0, 2.1), .05, 1.5, "y", seg=8)
    p.box("Iron", -2.35, -1.3, -.58, .58, .62, .72, .01)
    for a in (((-2.35, -2.28), (-.58, .58)), ((-2.35, -1.3), (-.58, -.52)), ((-2.35, -1.3), (.52, .58))):
        p.box("Paint", *a[0], *a[1], .7, 1.55, .01)
    p.ball("Coal", (-2.1, 0, 1.35), .36, (.7, 1.4, .5), 1, .2, 2)
    for s in (-1, 1):
        for x in (-2.25, 1.15):
            p.tube("Brass" if x > 0 else "Iron", [(x, s * .52, 1.5), (x, s * .68, 3.0)], .028, 6)
    p.prism("Paint", [(-.95, 3.0), (-.5, 3.16), (0, 3.2), (.5, 3.16), (.95, 3.0), (.95, 2.95), (.5, 3.11), (0, 3.15), (-.5, 3.11), (-.95, 2.95)], -2.5, 1.3, "x")
    for k in range(18):
        for s in (-1, 1):
            p.ball("Lining", (-2.45 + k * .22, s * .95, 2.9), .07, (1, .25, 1), 1)
    p.tube("Iron", [(-1.3, .2, 1.9), (-1.55, .2, 2.05)], .022, 5)
    p.tube("Iron", [(-1.55, .2 + .17 * math.cos(a), 2.05 + .17 * math.sin(a)) for a in span(0, TAU, .4)], .018, 5)
    p.done()
    for s in (-1, 1):
        q = spoked(c, "Wheel%d" % (s > 0), (-1.05, s * .84, .86), .86, .46, "Steel", 12, .05)
    q = Part(c, "Steer0", (1.9, 0, .6))
    for s in (-1, 1):
        q.lathe("Steel", (0, s * .31, 0), [(.1, -.28), (.57, -.28), (.6, -.24), (.6, .24), (.57, .28), (.1, .28)], "y", 30)
        for k in range(5):
            a = TAU * k / 5
            q.cyl("Groove", (.34 * math.cos(a), s * .6, .34 * math.sin(a)), .1, .02, "y", seg=10)
    q.done()
    f = spoked(c, "Flywheel", (-.75, .8, 2.1), .55, .13, "PillarRed", 6, .08)
    d = person(c, "Driver", (-1.75, -.1, .72), "CoatNavy", "CoatNavy", "cap", pose=.05)
    d.done()


def m_horse_and_cart(c):
    """A tip cart with a load of roots, and a cob between the shafts. Cart, wheels, horse and carter are parts of their own."""
    p = Part(c, "Shafts")
    for s in (-1, 1):
        p.tube("FruitOrange", [(-2.3, s * .5, .9), (-1.0, s * .45, .95), (1.0, s * .38, 1.15)], .045, 6)
    p.cyl("Iron", (-2.1, 0, .74), .05, 1.7, "y", seg=8)
    p.done()
    p = Part(c, "Bed", (-2.1, 0, .92))                     # it tips about the axle
    X = 2.1
    p.box("BoatBlue", -3.1 + X, -1.1 + X, -.62, .62, .03, .11, .01)
    for s in (-1, 1):
        planks(p, "BoatBlue", -3.1 + X, -1.1 + X, *sorted((s * .6, s * .65)), .11, .68, 3, 4 + s)
        for x in (-3.0, -2.1, -1.2):
            p.box("FruitOrange", x + X - .04, x + X + .04, *sorted((s * .65, s * .7)), .03, .7, .005)
    p.box("BoatBlue", -1.13 + X, -1.07 + X, -.62, .62, .08, .63, .01)
    p.done()
    r = random.Random(3)
    q = Part(c, "Roots", (0, 0, .11), p.obj)
    for k in range(40):
        q.ball("FlowerPink" if k % 3 else "Straw", (r.uniform(-.85, .8), r.uniform(-.43, .43), .2 + r.uniform(0, .5)), .16, (1, 1, 1.1), 1, .1, k)
    q.done()
    q = Part(c, "Heap", (-3.7, 0, 0))
    for k in range(40):
        a, d = r.uniform(0, TAU), r.uniform(0, 1)
        q.ball("FlowerPink" if k % 3 else "Straw", (.75 * d * math.cos(a), .75 * d * math.sin(a), .12 + .5 * (1 - d)), .16, (1, 1, 1.1), 1, .1, k)
    q.done()
    for s in (-1, 1):
        spoked(c, "Wheel%d" % (s > 0), (-2.1, s * .78, .74), .74, .1, "FruitOrange", 12, .08)

    def tail(p, x, z):
        for k in range(5):
            p.tube("Straw", [(x + .05, .02 * (k - 2), z), (x - .07, .03 * (k - 2), z - .15), (x - .08, .03 * (k - 2), z - .7)], .035, 5)
    b, h, (nx, nz) = beast(c, "Body", (.35, 0, 0), 1.8, 1.9, .8, .33, .08, (.5, .46, .32, .2), (.66, .18, .12, .4), (.18, .03), tail, lambda q: "White" if q.z < .4 else "HorseGrey", one("HorseGrey"), tris=4200)
    for k in range(11):
        u = k / 10
        h.tube("Straw", [(nx * u, 0, .3 + (nz - .06) * u), (nx * u + .02, -.12, .28 + (nz - .06) * u), (nx * u + .03, -.18, .04 + (nz - .06) * u)], .03, 5)
    for z, a in ((nz + .02, .28), (nz - .2, .5)):
        h.tube("Leather", [(nx + a * .9 + .16 * 0, .17 * math.cos(t) * .9, z + .2 * math.sin(t)) for t in span(0, TAU, .5)], .016, 4)
    h.done()
    t = Part(c, "Harness", (0, 0, 0), b.obj)
    t.tube("Leather", [(.58, .38 * math.cos(a), 1.3 + .52 * math.sin(a)) for a in span(0, TAU, .35)], .07, 7)                 # the collar
    t.tube("Leather", [(-.1, .36 * math.cos(a), 1.4 + .42 * math.sin(a)) for a in span(-.1, PI + .1, .3)], .035, 5)
    t.box("Leather", -.25, .1, -.28, .28, 1.76, 1.86, .04)
    t.done()
    person(c, "Carter", (1.25, -.75, 0), "CoatTan", "Leather", "cap", pose=.18).done()


# --- about the railway --------------------------------------------------------------------

def m_footbridge(c):
    """A lattice footbridge: covered by nothing, stairs down to the back at each end. The track runs along X, at y = -5.4; it clears two."""
    p = Part(c, "Bridge")
    Z = 6.3
    y0, y1 = -11.6, 0.8                                 # the deck runs across the rails
    for y, s in ((.2, 1), (-11.0, -1)):                 # a trestle under each end
        for x in (-.62, .62):
            p.box("IronPaint", x - .1, x + .1, y - .5 - .08, y - .5 + .08, -1, Z, .01), p.box("IronPaint", x - .1, x + .1, y + .5 - .08, y + .5 + .08, -1, Z, .01)
            for z in (0.2, 2.2, 4.2):
                p.tube("IronPaint", [(x, y - .5, z), (x, y + .5, z + 2)], .03, 4), p.tube("IronPaint", [(x, y + .5, z), (x, y - .5, z + 2)], .03, 4)
        for z in (2.2, 4.2, 6.2):
            p.box("IronPaint", -.62, .62, y - .5 - .05, y - .5 + .05, z - .06, z + .06, .005), p.box("IronPaint", -.62, .62, y + .5 - .05, y + .5 + .05, z - .06, z + .06, .005)
        p.box("Stone", -.9, .9, y - .8, y + .8, -1.5, .1, .03)
    for y in span(y0, y1, .2):
        p.box("WoodGrey", -.62, .62, y - .09, y + .09, Z, Z + .06, 0)
    for s in (-1, 1):
        x = s * .68
        for z in (Z - .12, Z + 1.35):
            p.box("IronPaint", x - .05, x + .05, y0, y1, z - .06, z + .06, .005)
        n = 30
        for k in range(n):
            a, b = y0 + (y1 - y0) * k / n, y0 + (y1 - y0) * (k + 2) / n
            if b <= y1 + .01:
                p.tube("IronPaint", [(x, a, Z - .1), (x, b, Z + 1.32)], .02, 4), p.tube("IronPaint", [(x, b, Z - .1), (x, a, Z + 1.32)], .02, 4)
    for y, far in ((.2, 0), (-11.0, 1)):                 # stairs go off along +X, with a landing half way
        for k in range(22):
            x = .8 + k * .36 + (.9 if k > 10 else 0)
            z = Z - (k + 1) * Z / 23
            p.box("WoodGrey", x - .02, x + .36, y - .58, y + .58, z - .03, z + .03, 0)
        for s in (-1, 1):
            q = y + s * .62
            line = [(.62, Z), (.62 + 11 * .36, Z * 12 / 23), (1.52 + 11 * .36, Z * 12 / 23), (1.52 + 22 * .36, 0)]
            for a, b in zip(line, line[1:]):
                p.prism("IronPaint", [(a[0], a[1] - .16), (b[0], b[1] - .16), (b[0], b[1] + .06), (a[0], a[1] + .06)], q - .035, q + .035, "y")
                p.tube("IronPaint", [(a[0], q, a[1] + 1.25), (b[0], q, b[1] + 1.25)], .035, 5)
                m = max(2, int(math.dist(a, b) / .5))
                for i in range(m + 1):
                    u = i / m
                    p.tube("IronPaint", [(a[0] + (b[0] - a[0]) * u, q, a[1] + (b[1] - a[1]) * u), (a[0] + (b[0] - a[0]) * u, q, a[1] + (b[1] - a[1]) * u + 1.25)], .016, 4)
        p.box("WoodGrey", .78 + 11 * .36, 1.5 + 11 * .36, y - .58, y + .58, Z * 12 / 23 - .04, Z * 12 / 23 + .02, 0)
        for x in (.62 + 11 * .36, 1.5 + 11 * .36):
            for s in (-1, 1):
                p.box("IronPaint", x - .07, x + .07, y + s * .55 - .07, y + s * .55 + .07, -1, Z * 12 / 23, .01)
    for y in (.2, -11.0):
        p.cyl("IronPaint", (-.62, y + .5, Z + 2.0), .04, 1.6, seg=8), p.lathe("Lamp", (-.62, y + .5, Z + 2.75), [(.08, 0), (.15, .28), (0, .28)], "z", 6, 20), p.lathe("IronPaint", (-.62, y + .5, Z + 3.03), [(.21, 0), (.06, .2), (0, .22)], "z", 6, 20)
    p.done()


def m_loading_gauge(c):
    """A post with an arm out over the siding, and the iron hoop that shows whether a load will go under the bridges."""
    p = Part(c, "Post")
    p.box("White", -.1, .1, -.1, .1, -.8, 5.9, .02)
    p.box("White", -.07, .07, -4.4, .5, 5.7, 5.86, .01)
    p.tube("White", [(0, -.05, 4.4), (0, -1.6, 5.7)], .06, 6)
    p.tube("Iron", [(0, .5, 5.8), (0, 1.6, -.1)], .018, 4)
    p.box("Groove", -.11, .11, -.11, .11, -.1, .5, .02)
    p.done()
    h = Part(c, "Hoop", (0, -2.9, 5.7))
    o = [(1.52 * math.sin(a), -.42 - .95 * (1 - math.cos(a)) * 1.0) for a in span(-1.15, 1.15, .1)]
    h.tube("Iron", [(0, y, z) for y, z in o], .035, 6)
    for y in (-.85, .85):
        z = -.42 - .95 * (1 - math.cos(math.asin(y / 1.52)))
        h.tube("Iron", [(0, y, 0), (0, y, z)], .014, 4)
    h.done()


def m_lineside_hut(c):
    """A platelayers' hut of old sleepers, tarred, with a brick chimney, and their tools leaning on it."""
    p = Part(c, "Hut")
    W, D = 1.7, 1.15
    r = random.Random(7)
    for s in (-1, 1):
        for a, b, along in ((-W, W, "y"), (-D, D, "x")):
            x = a
            while x < b - .05:
                w = min(.3, b - x)
                q = s * (D if along == "y" else W) + r.uniform(-.015, .015)
                e = (x + .012, x + w - .012)
                f = sorted((q, q - s * .14))
                p.box("Sleeper", *(e if along == "y" else f), *(f if along == "y" else e), -.4, 2.15, .012, None, 1)
                x += w
    for s in (-1, 1):
        p.prism("Sleeper", [(-D, 2.1), (D, 2.1), (0, 2.85)], s * W - .05, s * W + .05)
    slates(p, -W, W, 0, D, 2.15, .8, .2, "TarBoard")
    p.box("Brick", W - .05, W + .55, -.4, .4, -.5, 2.3, .01), p.box("Brick", W + .0, W + .48, -.25, .25, 2.2, 3.5, .01), p.cyl("Terracotta", (W + .24, 0, 3.65), .12, .35, seg=12)
    p.box("WoodGrey", -1.0, -.25, -D - .05, -D, .02, 1.85, .01)
    p.box("Interior", .35, .95, -D - .02, -D, 1.0, 1.55, 0)
    for a in ((.35, .4, .97, 1.58), (.9, .95, .97, 1.58), (.35, .95, 1.53, 1.58), (.35, .95, .97, 1.02), (.63, .67, 1.0, 1.55)):
        p.box("White", a[0], a[1], -D - .05, -D, a[2], a[3], .004)
    for k, x in enumerate((1.15, 1.3, 1.45)):
        p.tube("Wood" if k else "Steel", [(x, -D - .45, 0), (x + .05, -D - .06, 1.55)], .024, 5)
        if k:
            p.box("Steel", x - .1, x + .1, -D - .5, -D - .42, -.02, .22, .01)
    p.box("Sleeper", -.1, .95, -D - .75, -D - .45, .28, .36, .01), p.box("Brick", 0, .15, -D - .72, -D - .48, 0, .28, .01), p.box("Brick", .7, .85, -D - .72, -D - .48, 0, .28, .01)
    p.cyl("Scorched", (-1.45, -D - .4, .35), .28, .7, seg=16)
    for k in range(4):
        p.box("Sleeper", -W - .9, -W - .2, -.9 + .32 * k, -.62 + .32 * k, -.05, .18, .01)
    p.done()


def m_luggage_trolley(c):
    """A station trolley with trunks, cases, a hatbox and a bicycle's worth of parcels."""
    p = Part(c, "Trolley")
    for k in range(6):
        p.box("Wood", -1.2, 1.2, -.48 + k * .162, -.33 + k * .162, .55, .61, .008)
    for s in (-1, 1):
        p.box("BoatBlue", -1.25, 1.25, *sorted((s * .44, s * .52)), .45, .55, .01)
        for x in (-.8, .8):
            p.lathe("Iron", (x, s * .42, .22), [(.14, -.04), (.22, -.04), (.22, .04), (.14, .04), (.14, -.04)], "y", 18), p.tube("Iron", [(x - .2, s * .42, .22), (x + .2, s * .42, .22)], .02, 4), p.tube("Iron", [(x, s * .42, .02), (x, s * .42, .45)], .02, 4)
    p.tube("Iron", [(1.25, 0, .5), (1.7, 0, .75), (1.95, 0, 1.15)], .025, 5), p.tube("Iron", [(1.95, -.14, 1.15), (1.95, .14, 1.15)], .025, 5)
    for s in (-1, 1):
        p.tube("BoatBlue", [(-1.2, s * .46, .6), (-1.2, s * .46, 1.25)], .03, 5)
    p.tube("BoatBlue", [(-1.2, -.46, 1.25), (-1.2, .46, 1.25)], .03, 5)
    for m, x0, x1, y0, y1, z0, z1 in (("Trunk", -1.1, -.1, -.4, .25, .61, 1.15), ("Leather", -.95, -.3, -.3, .1, 1.15, 1.38), ("Leather", 0, .75, -.4, -.12, .61, 1.1), ("CoatTan", .05, .7, -.05, .2, .61, 1.05), ("BarnRed", .1, .65, -.35, .15, 1.1, 1.28), ("Wicker", .8, 1.15, -.35, .3, .61, 1.0)):
        p.box(m, x0, x1, y0, y1, z0, z1, .03)
        for q in (x0 + (x1 - x0) * .22, x0 + (x1 - x0) * .78):
            p.box("Brass" if m == "Trunk" else "Horn", q - .02, q + .02, y0 - .008, y1 + .008, z0, z1 + .008, .003)
        p.tube("Black", [((x0 + x1) / 2 - .08, y0 - .02, (z0 + z1) / 2), ((x0 + x1) / 2, y0 - .06, (z0 + z1) / 2 + .02), ((x0 + x1) / 2 + .08, y0 - .02, (z0 + z1) / 2)], .012, 4)
    p.cyl("FlowerPink", (-.6, -.1, 1.52), .2, .26, seg=18, bevel=.02)
    p.done()


def m_coach_body(c):
    """An old six-wheeler's body, off its wheels, set on sleepers and lived in: curtains, a stovepipe, a lean-to porch and a garden."""
    p = Part(c, "Body")
    L, W = 5.0, 1.45
    for x in span(-L + .5, L - .5, 1.5):
        p.box("Sleeper", x - .17, x + .17, -W - .2, W + .2, -.5, .22, .01)
    p.box("Teak", -L, L, -W, W, .2, 2.5, .04)
    o = [(W + .08, 2.48)] + [((W + .08) * math.cos(a), 2.5 + .62 * math.sin(a)) for a in span(0, PI, PI / 14)] + [(-W - .08, 2.48)]
    p.prism("TarBoard", o, -L - .08, L + .08, "x", 0, 40)
    for s in (-1, 1):
        y = s * W
        for z in (.35, 1.28, 2.4):
            p.box("Varnish", -L, L, *sorted((y, y + s * .03)), z - .03, z + .03, .003)
        for k in range(21):
            x = -L + k * 2 * L / 20
            p.box("Varnish", x - .025, x + .025, *sorted((y, y + s * .03)), .3, 2.42, .003)
        for k in range(20):
            x = -L + (k + .5) * 2 * L / 20
            if k in (4, 15) and s < 0:
                p.box("Brass", x + .12, x + .18, *sorted((y, y + s * .07)), 1.16, 1.2, .005)
            if k % 4 != 3:
                p.box("Interior", x - .18, x + .18, *sorted((y, y + s * .012)), 1.4, 2.28, 0)
                p.prism("White", [(x - .18, 2.28), (x + .18, 2.28), (x + .18, 2.0), (x + .08, 2.12), (x, 2.2), (x - .08, 2.12), (x - .18, 2.0)], *sorted((y, y + s * .016)), "y")
    p.cyl("Iron", (2.6, .5, 3.4), .1, 1.1, seg=12), p.lathe("Iron", (2.6, .5, 3.95), [(.2, 0), (.04, .14), (0, .14)], "z", 12)
    x0 = -3.3                                          # the porch
    for a in (x0 - .7, x0 + 1.2):
        p.box("White", a - .05, a + .05, -W - 1.15, -W - 1.05, 0, 2.05, .01)
    p.prism("RoofIron", [(-W, 2.42), (-W - 1.3, 2.05), (-W - 1.3, 2.0), (-W, 2.37)], x0 - .85, x0 + 1.35)
    p.box("WoodGrey", x0 - .7, x0 + 1.2, -W - 1.15, -W, -.2, .22, .01), p.box("WoodGrey", x0 - .2, x0 + .6, -W - 1.5, -W - 1.15, -.2, .1, .01)
    r = random.Random(3)
    for k in range(3):                                 # boxes of geraniums, a water butt
        x = -.7 + k * 1.9
        p.box("Wood", x - .55, x + .55, -W - .45, -W - .15, -.1, .3, .01)
        leaves(p, 40, clump(r, x, -W - .3, .28, .5, .16, .3), r, .05, .09)
        for j in range(8):
            p.ball("PillarRed" if k % 2 else "FlowerPink", (x - .45 + j * .13, -W - .3 + r.uniform(-.1, .1), .55 + r.uniform(0, .08)), .055, sub=1)
    p.lathe("Creosote", (L + .35, -.6, 0), [(0, 0), (.26, 0), (.33, .45), (.27, .95), (.23, .95), (.23, .85), (0, .85)], "z", 16), p.tube("Iron", [(L + .1, -W, 2.45), (L + .2, -1.1, 2.3), (L + .35, -.6, 1.0)], .035, 6)
    p.done()


def m_coal_stage(c):
    """A raised platform of sleepers and planks beside the shed road, heaped with coal, with tubs, shovels and a little crane to swing them over."""
    p = Part(c, "Stage")
    W, D, H = 4.2, 2.6, 2.1
    for x in span(-W + .15, W - .15, 1.3):
        for y in (-.15, -D + .15, -2 * D + .6):
            p.box("Sleeper", x - .14, x + .14, -y - .14, -y + .14, -1, H, .02, None, 1)
    for k in range(7):
        for s in (-1, 1):
            p.box("Sleeper", *sorted((s * W, s * (W - .12))), 0, 2 * D - .5, .1 + k * .29, .36 + k * .29, .015, None, 1)
        p.box("Sleeper", -W, W, .0, .12, .1 + k * .29, .36 + k * .29, .015, None, 1)
    p.box("WoodGrey", -W, W, 0, 2 * D - .5, H, H + .12, .01)
    for k in range(14):
        p.box("Groove", -W, W, k * .34 + .2, k * .34 + .215, H + .12, H + .124, 0)
    for s in (-1, 1):
        planks(p, "Sleeper", -W, W - 2.8 if s > 0 else -W + .12, 2 * D - .6, 2 * D - .48, H + .1, H + 1.1, 4, 3) if s > 0 else None
    for k in range(4):
        p.box("Sleeper", -W, -W + .12, 1.2, 2 * D - .5, H + .12 + k * .25, H + .35 + k * .25, .01, None, 1)
    r = random.Random(9)
    for i in range(210):
        x, y = r.uniform(-W + .25, .9), r.uniform(1.5, 2 * D - .75)
        u, v = (x + W) / (W + .9), (y - 1.5) / (2 * D - 2.2)
        p.ball("Coal", (x, y, H + .1 + 1.05 * min(1, 4 * u * (1 - u)) ** .5 * min(1, v * 2.2) + r.uniform(-.06, .06)), r.uniform(.12, .24), (1, .9, .8), 1, .28, i)
    for x, y in ((1.8, .75), (2.75, .9)):                 # tubs
        p.prism("Iron", [(x - .45, H + .9), (x + .45, H + .9), (x + .33, H + .3), (x - .33, H + .3)], y - .35, y + .35, "y", .02)
        p.ball("Coal", (x, y, H + .88), .4, (1, .8, .4), 1, .2, int(x * 3))
        for a in (-.25, .25):
            p.cyl("Iron", (x + a, y, H + .22), .11, .6, "y", seg=12)
    for k in range(14):                                   # steps up at the end
        p.box("WoodGrey", W + .05 + k * .2, W + .32 + k * .2, 2.2, 3.1, H - .05 - k * .15, H + .0 - k * .15, 0)
    for y in (2.2, 3.1):
        p.prism("WoodGrey", [(W, H + .05), (W + 2.95, -.1), (W + 2.95, -.3), (W, H - .2)], y - .04, y + .04, "y")
    p.lathe("IronPaint", (3.4, 1.9, H), [(.3, .12), (.3, .2), (.12, .3), (.1, 2.5), (0, 2.55)], "z", 14)
    p.tube("Wood", [(1.2, 2.3, H + .15), (1.0, 2.0, H + 1.2)], .025, 5), p.box("Steel", 1.16, 1.3, 2.25, 2.4, H + .12, H + .42, .01)
    p.done()
    j = Part(c, "Jib", (3.4, 1.9, H + 2.3))
    j.tube("IronPaint", [(0, 0, 0), (0, -2.9, .75)], .06, 7), j.tube("IronPaint", [(0, 0, -1.3), (0, -2.0, .48)], .045, 6)
    j.tube("Rope", [(0, -.05, .1), (0, -2.9, .8), (0, -2.95, -.5)], .016, 4)
    j.prism("Iron", [(-.32, -.75), (.32, -.75), (.24, -1.2), (-.24, -1.2)], -3.2, -2.7, "y", .02), j.ball("Coal", (0, -2.95, -.76), .28, (1, .8, .4), 1, .2, 5)
    j.tube("Iron", [(-.3, -2.95, -.75), (0, -2.95, -.5), (.3, -2.95, -.75)], .016, 4)
    j.done()
