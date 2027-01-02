"""Things to put down from the catalogue: walls and hedges, the farm, the garden, animals, people, the street. Read by build_models.py,
which builds and exports them with all the rest."""
import math
import random

import bmesh
from mathutils import Matrix, Vector

from __main__ import PI, TAU, Part, both, board_wall, boards_, chimney, door, flesh, planks, road_wheel, sash, sheet_roof, sheeting, shell, slates, span, tree


def stone(p, mat, x0, x1, y0, y1, z0, z1, r, j=.03):
    """One rough stone, no two alike."""
    t = bmesh.new()
    bmesh.ops.create_cube(t, size=1)
    for v in t.verts:
        v.co = Vector((x0 if v.co.x < 0 else x1, y0 if v.co.y < 0 else y1, z0 if v.co.z < 0 else z1)) + Vector((r.uniform(-j, j), r.uniform(-j, j), r.uniform(-j, j)))
    p.take(t, mat, False)


def leaves(p, n, where, r, lo=.07, hi=.15, mat="Leaves"):
    """Torn flakes of foliage, each at a place that `where` gives."""
    t = bmesh.new()
    for _ in range(n):
        q = Vector(where())
        u = Vector((r.gauss(0, 1), r.gauss(0, 1), r.gauss(0, 1))).normalized()
        w = u.cross(Vector((r.gauss(0, 1), r.gauss(0, 1), r.gauss(0, 1)))).normalized()
        s = r.uniform(lo, hi)
        t.faces.new([t.verts.new(q + v) for v in (u * -s, w * -s * .7, u * s, w * s * .7)])
    p.take(t, mat, True, False, 180)


def clump(r, x, y, z, a, b, h):
    """Somewhere on the outside of a rounded bush standing at x, y, z."""
    def at():
        t, e, d = r.uniform(0, TAU), r.uniform(0, 1), r.uniform(.72, 1.05)
        k = math.sqrt(1 - e * e)
        return (x + a * d * math.cos(t) * k, y + b * d * math.sin(t) * k, z + h * d * e)
    return at


def blades(p, r, n, x0, x1, y0, y1, lo, hi, mat="Hedge", thick=.02, z=0.0):
    """Stalks standing up, bent over a little at the top."""
    for _ in range(n):
        x, y, h, a = r.uniform(x0, x1), r.uniform(y0, y1), r.uniform(lo, hi), r.uniform(0, TAU)
        b = h * r.uniform(.05, .3)
        p.tube(mat, [(x, y, z - .05), (x + b * .3 * math.cos(a), y + b * .3 * math.sin(a), z + h * .6), (x + b * math.cos(a), y + b * math.sin(a), z + h)], thick, 3)


# --- walls, hedges and gates, by the length --------------------------------

def m_drystone_wall(c):
    """A Dales wall: two faces of rough stones laid in courses, narrowing upwards, with throughs and a cope of stones on edge."""
    p = Part(c, "Wall")
    r = random.Random(3)
    p.prism("DryStone", [(-.24, -.8), (.24, -.8), (.13, 1.08), (-.13, 1.08)], -2, 2)
    z, k = -.1, 0
    while z < 1.02:
        h = r.uniform(.13, .19) * (1.15 - .25 * z)
        half = .3 - .14 * max(z, 0)
        for s in (-1, 1):
            x = -2.0
            while x < 1.97:
                w = min(r.uniform(.2, .52), 2.0 - x)
                if w < .12:
                    break
                out = half + r.uniform(0, .035) + (.07 if k == 3 and r.random() < .25 else 0)
                stone(p, "DryStone" if r.random() < .8 else "StoneWall", x + .008, x + w - .008, *sorted((s * .08, s * out)), z + .006, z + h - .006, r, .018)
                x += w
        z += h
        k += 1
    x = -2.0
    while x < 1.95:
        w = r.uniform(.1, .17)
        stone(p, "DryStone", x, x + w - .012, -.21, .21, z - .02, z + r.uniform(.2, .3), r, .03)
        x += w
    p.done()


def m_brick_wall(c):
    p = Part(c, "Wall")
    p.box("Brick", -2, 2, -.14, .14, -.8, 1.9, 0)
    p.box("Brick", -2, 2, -.19, .19, -.8, .3, .01)
    p.box("Brick", -2, -1.5, -.24, .24, -.8, 2.05, .01)
    for k in range(17):
        x = -1.5 + k * 3.5 / 17
        p.box("Brick", x + .006, x + 3.5 / 17 - .006, -.17, .17, 1.9, 2.0, .015)
    p.box("Stone", -2.06, -1.44, -.3, .3, 2.05, 2.15, .02)
    p.prism("Stone", [(-.28, 2.15), (.28, 2.15), (0, 2.34)], -2.04, -1.46)
    p.done()


def m_hedge(c):
    p = Part(c, "Hedge")
    r = random.Random(6)
    p.box("HedgeDark", -2, 2, -.34, .34, -.3, 1.3, .1)

    def at():
        f = r.random()
        x = r.uniform(-2.02, 2.02)
        if f < .3:
            return (x, r.uniform(-.44, .44), 1.38 + r.uniform(-.05, .09))
        s = r.choice((-1, 1))
        z = r.uniform(0, 1.4)
        return (x, s * (.44 + .06 * math.sin(x * 5 + z * 3) + r.uniform(-.06, .05) - .08 * (z > 1.2)), z)
    leaves(p, 1150, at, r, .07, .15)
    for k in range(9):       # dog roses
        s = r.choice((-1, 1))
        p.ball("FlowerPink", (r.uniform(-1.9, 1.9), s * .52, r.uniform(.5, 1.3)), .05, sub=1, rough=.2, seed=k)
    p.done()


def m_picket_fence(c):
    p = Part(c, "Fence")
    r = random.Random(5)
    for x in (-1.95, 0):
        p.box("White", x - .06, x + .06, .03, .15, -.5, 1.12, .012)
        p.prism("White", [(.02, 1.12), (.16, 1.12), (.09, 1.2)], x - .07, x + .07)
    for z in (.3, .84):
        p.box("White", -2, 2, .0, .045, z - .045, z + .045, .006)
    for k in range(18):
        x = -1.9 + k * 4 / 18
        h = 1.06 + r.uniform(-.012, .012)
        p.prism("White", [(x - .05, .06), (x + .05, .06), (x + .05, h - .07), (x, h), (x - .05, h - .07)], -.03, 0, "y")
    p.done()


def m_iron_railings(c):
    p = Part(c, "Railings")
    p.box("Stone", -2, 2, -.14, .14, -.6, .26, .02)
    for z in (.42, 1.34):
        p.box("Iron", -2, 2, -.03, .03, z - .02, z + .02, .004)
    for k in range(24):
        x = -1.96 + k * 4 / 24
        p.cyl("Iron", (x, 0, .84), .018, 1.2, seg=6)
        p.lathe("Iron", (x, 0, 1.44), [(.018, 0), (.042, .05), (0, .17)], "z", 6, 20)
    p.box("Iron", -2.0, -1.92, -.045, .045, .2, 1.56, .008)
    p.ball("Iron", (-1.96, 0, 1.62), .07, sub=2)
    p.done()


def m_field_gate(c):
    """Five bars, hung on a stout post. The gate is a part of its own, and swings."""
    p = Part(c, "Posts")
    for x in (-1.85, 1.85):
        p.box("WoodGrey", x - .13, x + .13, -.13, .13, -.7, 1.6, .03)
        p.prism("WoodGrey", [(-.13, 1.6), (.13, 1.6), (0, 1.7)], x - .13, x + .13)
    p.done()
    g = Part(c, "Gate", (-1.7, 0, 0), p.obj)
    for z in (.22, .42, .65, .92, 1.22):
        g.box("WoodGrey", .02, 3.4, -.03, .03, z - .05, z + .05, .008)
    for x in (.07, 3.34):
        g.box("WoodGrey", x - .07, x + .07, -.05, .05, .12, 1.45 if x < 1 else 1.32, .01)
    for a, b in ((.1, 1.75), (3.3, 1.75)):
        g.tube("WoodGrey", [(a, -.045, .22), (b, -.045, 1.22)], .035, 6)
    for z in (.42, 1.22):
        g.box("Iron", -.06, .8, -.055, .055, z - .02, z + .02, .004)
    g.box("Iron", 3.25, 3.48, -.05, .05, .9, .94, .004)
    g.done()


# --- animals ----------------------------------------------------------------

def beast(c, name, at, w, l, d, b, leg, neck, head, ears, tail, coat, face=None, hoof="Black", tris=3000, belly=1.0, rump=0.0, parent=None):
    """Any four-footed animal, facing +X. w is its height at the withers and l its length; d and b are the depth and half breadth of
    the body; neck = (reach, rise, thick below, thick above); head = (length, skull, muzzle, drop); ears = (length, outwards).
    The head is a part of its own, hinged at the shoulder."""
    face = face or coat
    p = Part(c, name, at, parent)
    z = w - d * .5
    trunk = [(-l * .42, 0, z + d * (.05 + rump), l * .1, b * .7, d * .38), (-l * .26, 0, z + d * rump, l * .15, b, d * .48), (0, 0, z - d * .03 * belly, l * .18, b * 1.02 * belly, d * .49 * belly),
             (l * .24, 0, z - d * .02, l * .15, b * .95, d * .52), (l * .4, 0, z + d * .04, l * .09, b * .68, d * .4)]
    y = b * .55
    fore = both((l * .29, y, z - d * .2, leg * 2, leg * 1.5, d * .26), (l * .31, y, w * .42, leg * 1.15, leg * 1.05, leg * 1.5), (l * .31, y, w * .2, leg * .72, leg * .7, leg), (l * .32, y, w * .05, leg, leg * .9, leg * .7))
    hind = both((-l * .33, y, z - d * .05, leg * 3, leg * 1.8, d * .34), (-l * .34, y, w * .46, leg * 1.8, leg * 1.2, leg * 2), (-l * .43, y, w * .27, leg * .9, leg * .75, leg * 1.2), (-l * .39, y, w * .05, leg, leg * .9, leg * .7))
    vox = max(.011, w * .017)
    paint = lambda q: hoof if q.z < w * .045 else coat(q)
    flesh(p, [trunk, *fore, *hind], paint, vox, tris)
    if tail:
        tail(p, -l * .5, z + d * (.25 + rump))
    p.done()
    sh = Vector((l * .36, 0, w - d * .3))
    h = Part(c, "Head" + name.removeprefix("Body"), sh, p.obj)
    nx, nz, r0, r1 = neck
    hl, hr, mr, drop = head
    chain = [(0, 0, 0, r0 * .8, r0 * .62, r0), (nx * .55, 0, nz * .55, (r0 + r1) / 2 * .8, (r0 + r1) / 2 * .6, (r0 + r1) / 2), (nx, 0, nz, r1 * .9, r1 * .7, r1)]
    skull = [(nx + hr * .5, 0, nz + hr * .25, hr, hr * .78, hr), (nx + hl * .6, 0, nz - drop * .55, (hr + mr) * .5, (hr + mr) * .42, (hr + mr) * .5), (nx + hl, 0, nz - drop, mr, mr * .85, mr)]
    el, eo = ears
    ear = both((nx + hr * .15, hr * .5, nz + hr * .95, el * .24, el * .3, el * .28), (nx + hr * .05, hr * .5 + eo * .6, nz + hr * .95 + el * .5, el * .16, el * .22, el * .3), (nx + hr * .1, hr * .5 + eo, nz + hr * .95 + el * (1 if eo < el else .1), el * .07, el * .1, el * .14))
    flesh(h, [chain, skull, *ear], lambda q: face(q), vox * .85, tris // 3, soft=2)
    for s in (-1, 1):
        h.ball("Black", (nx + hl * .36, s * (hr * .78), nz + hr * .28 - drop * .2), hr * .16, sub=1)
        h.ball("Black", (nx + hl + mr * .8, s * mr * .4, nz - drop + mr * .25), mr * .17, sub=1)
    return p, h, (nx, nz)


def one(mat):
    return lambda q: mat


def m_horse(c):
    """A shire: bay, with a blaze and four white feathered legs."""
    white = lambda q: "White" if q.z < .62 else "HorseBay"

    def tail(p, x, z):
        for k in range(7):
            p.tube("Black", [(x + .06, .015 * (k - 3), z), (x - .07, .03 * (k - 3), z - .15), (x - .1, .035 * (k - 3), z - .75 - .05 * (k % 3))], .035, 5)
    p, h, (nx, nz) = beast(c, "Body", (0, 0, 0), 2.0, 2.15, .92, .4, .095, (.52, .62, .36, .22), (.72, .2, .13, .42), (.2, .03), tail, white,
                           lambda q: "White" if abs(q.y) < .055 and q.x > .78 and q.z > q.x * -.55 + .78 else "HorseBay", tris=5200)
    for s in (-1, 1):
        for x in (.67, -.84):       # feather over the hooves
            p2 = Part(c, "Feather", (x, s * .22, 0), p.obj)
            p2.lathe("White", (0, 0, .03), [(.19, 0), (.16, .12), (.1, .32), (0, .36)], "z", 9)
            p2.done()
    for k in range(13):             # mane, falling on the near side
        u = k / 12
        x, z = .0 + nx * u, .33 + (nz - .08) * u
        h.tube("Black", [(x, 0, z), (x + .02, -.13, z - .03), (x + .03, -.2, z - .3 - .05 * (k % 2))], .035, 5)
    h.tube("Black", [(nx + .1, 0, nz + .24), (nx + .28, -.02, nz + .18), (nx + .36, -.03, nz)], .035, 5)
    h.done()


def m_pig(c):
    """A Gloucestershire Old Spots: white, with a few black spots and lop ears over her eyes."""
    from mathutils import noise
    spot = lambda q: "Black" if noise.noise(q * 3.1 + Vector((2, 0, 0))) > .44 else "PigPink"

    def tail(p, x, z):
        p.tube("PigPink", [(x + .05 + .0 * k, .035 * math.cos(k * 1.1), z - .05 + .035 * math.sin(k * 1.1) + .01 * k) for k in range(8)], .014, 5)
    p, h, (nx, nz) = beast(c, "Body", (0, 0, 0), .92, 1.5, .66, .28, .07, (.12, .0, .29, .25), (.42, .22, .1, .14), (.2, .16), tail, spot, hoof="Horn", tris=3000, belly=1.08, rump=.04)
    h.cyl("Udder", (nx + .42 + .1, 0, nz - .14), .085, .03, "x", seg=14)
    h.done()


def m_goat(c):
    def tail(p, x, z):
        p.tube("CowWhite", [(x + .05, 0, z), (x - .04, 0, z + .1)], .035, 6)
    p, h, (nx, nz) = beast(c, "Body", (0, 0, 0), .88, 1.05, .42, .16, .042, (.2, .3, .15, .09), (.3, .09, .05, .14), (.13, .1), tail, one("CowWhite"), tris=2000, belly=1.05)
    for s in (-1, 1):
        h.tube("Horn", [(nx + .02, s * .035, nz + .1), (nx - .05, s * .05, nz + .24), (nx - .16, s * .07, nz + .3)], .018, 6)
    h.lathe("CowWhite", (nx + .25, 0, nz - .32), [(0, 0), (.025, .08), (.035, .14)], "z", 7)
    h.done()


def m_deer(c):
    """A fallow buck: spotted fawn above, white below, with broad palmed antlers."""
    from mathutils import noise
    coat = lambda q: "CowWhite" if q.z < .78 and q.z > .6 and abs(q.x) < .5 or q.x < -.6 and q.z > .85 and abs(q.y) < .1 or q.z > .86 and noise.noise(q * 12) > .38 else "Fawn"

    def tail(p, x, z):
        p.tube("Black", [(x + .05, 0, z), (x - .02, 0, z - .22)], .028, 6)
    p, h, (nx, nz) = beast(c, "Body", (0, 0, 0), 1.08, 1.3, .44, .17, .042, (.26, .4, .17, .09), (.34, .1, .05, .15), (.16, .13), tail, coat, one("Fawn"), tris=3000)
    for s in (-1, 1):
        h.tube("Horn", [(nx, s * .05, nz + .1), (nx - .1, s * .2, nz + .28), (nx - .1, s * .34, nz + .5)], .022, 6)
        h.tube("Horn", [(nx - .01, s * .07, nz + .14), (nx + .16, s * .14, nz + .24)], .014, 5)
        h.tube("Horn", [(nx - .1, s * .26, nz + .38), (nx + .08, s * .32, nz + .5)], .014, 5)
        t = bmesh.new()
        o = [(-.16, .46), (-.05, .5), (.02, .72), (-.03, .8), (-.07, .76), (-.1, .84), (-.16, .78), (-.21, .82), (-.24, .7), (-.31, .68), (-.26, .58)]
        for a in (-.012, .012):
            t.faces.new([t.verts.new((nx + x, s * (.34 + (z - .46) * .35) + a, nz + z)) for x, z in o])
        h.take(t, "Horn", False, True)
    h.done()


def dog(c, name, at, parent=None):
    """A collie."""
    coat = lambda q: "CowWhite" if q.x > .22 and q.z < .5 or q.z < .16 else "Black"

    def tail(p, x, z):
        p.tube("Black", [(x + .05, 0, z), (x - .12, 0, z - .06), (x - .24, 0, z + .04)], .04, 7)
        p.ball("CowWhite", (x - .26, 0, z + .06), .035, sub=1)
    p, h, _ = beast(c, name, at, .58, .78, .27, .11, .032, (.12, .16, .11, .08), (.22, .075, .035, .06), (.085, .02), tail, coat,
                    lambda q: "CowWhite" if abs(q.y) < .02 or q.x > .27 or q.z < .02 else "Black", hoof="CowWhite", tris=1500, parent=parent)
    h.done()
    return p


def m_dog(c):
    dog(c, "Body", (0, 0, 0))


def m_fox(c):
    coat = lambda q: "Black" if q.z < .2 else "CowWhite" if q.x > .25 and q.z < .33 else "FoxRed"

    def tail(p, x, z):
        flesh(p, [[(x + .04, 0, z - .02, .04, .03, .03), (x - .16, 0, z - .1, .08, .06, .06), (x - .36, 0, z - .17, .08, .06, .06), (x - .46, 0, z - .2, .04, .03, .03)]],
              lambda q: "CowWhite" if q.x < x - .38 else "FoxRed", .018, 400, .02)
    p, h, _ = beast(c, "Body", (0, 0, 0), .46, .74, .21, .085, .026, (.1, .1, .09, .07), (.22, .07, .025, .06), (.11, .03), tail, coat, lambda q: "CowWhite" if q.x > .16 and q.z < .065 else "FoxRed", tris=1400)
    h.done()


def fowl(c, name, at, body, comb, size=1.0, duck=False, turn=0.0, parent=None):
    """A hen or a duck. The head is hinged, to peck."""
    p = Part(c, name, at, parent)
    k = size
    flesh(p, [[(-.1 * k, 0, .2 * k, .07 * k, .06 * k, .06 * k), (0, 0, .19 * k, .1 * k, .085 * k, .085 * k), (.08 * k, 0, .22 * k, .06 * k, .06 * k, .07 * k)],
              [(-.13 * k, 0, .24 * k, .04 * k, .025 * k, .05 * k), (-.2 * k, 0, (.25 if duck else .33) * k, .03 * k, .012 * k, .04 * k)]], one(body), .013 * k, 420, soft=1)
    for s in (-1, 1):
        p.tube("FlowerYellow", [(0, s * .035 * k, .12 * k), (.0, s * .035 * k, .01), (.045 * k, s * .035 * k, .01)], .009 * k, 4)
    p.done()
    h = Part(c, "Peck" + name, (.07 * k, 0, .24 * k), p.obj)
    flesh(h, [[(0, 0, 0, .05 * k, .045 * k, .05 * k), (.045 * k, 0, .1 * k, .032 * k, .03 * k, .04 * k), (.065 * k, 0, .155 * k, .038 * k, .034 * k, .036 * k)]], one("SeaGreen" if duck == 2 else body), .011 * k, 220, soft=1)
    if duck:
        h.box("FruitOrange", .09 * k, .16 * k, -.022 * k, .022 * k, .135 * k, .155 * k, .004)
    else:
        h.cyl("FlowerYellow", (.115 * k, 0, .15 * k), .014 * k, .04 * k, "x", r2=.002, seg=5)
        h.prism(comb, [(.02 * k, .18 * k), (.03 * k, .225 * k), (.05 * k, .2 * k), (.065 * k, .235 * k), (.08 * k, .2 * k), (.1 * k, .215 * k), (.095 * k, .17 * k)], -.006, .006, "y")
        h.ball(comb, (.095 * k, 0, .115 * k), .016 * k, (.7, .7, 1.3), 1)
    for s in (-1, 1):
        h.ball("Black", (.082 * k, s * .03 * k, .168 * k), .006 * k, sub=1)
    h.done()


def m_hens(c):
    for k, (x, y, body, s) in enumerate(((0, 0, "CowRed", 1.1), (.75, .35, "CowWhite", 1.05), (-.6, .5, "CowRed", 1.0), (.25, -.65, "Black", 1.05), (-.75, -.4, "CowWhite", 1.3))):
        fowl(c, "Hen%d" % k, (x, y, 0), body, "PillarRed", s)


def m_ducks(c):
    for k, (x, y, kind) in enumerate(((0, 0, 2), (.6, .45, 1), (-.7, .3, 1))):
        fowl(c, "Duck%d" % k, (x, y, 0), "GullGrey" if kind == 2 else "CowWhite", "", 1.15, kind)
    for k in range(4):
        fowl(c, "Duckling%d" % k, (.55 - .28 * k, -.55 - .06 * (k % 2), 0), "FlowerYellow", "", .5, 1)


# --- the farm ----------------------------------------------------------------

def m_henhouse(c):
    p = Part(c, "House")
    for x in (-.85, .85):
        p.box("WoodGrey", x - .07, x + .07, -.6, .6, 0, .5, .01)
    for s in (-1, 1):
        board_wall(p, "Creosote", -1.1, 1.1, s * .7, .5, 1.6, "y", 3 + s, s)
        board_wall(p, "Creosote", -.7, .7, s * 1.1, .5, 1.6, "x", 7 + s, s)
        p.prism("Creosote", [(-.7, 1.55), (.7, 1.55), (0, 2.1)], s * 1.1 - .04, s * 1.1 + .04)
    p.box("Creosote", -1.1, 1.1, -.7, .7, .46, .54, 0)
    for s in (-1, 1):
        p.prism("TarBoard", [(0, 2.2), (s * .95, 1.47), (s * .95, 1.41), (0, 2.13)], -1.3, 1.3)
    p.box("Interior", .25, .7, -.76, -.74, .56, 1.1, 0)
    p.box("WoodGrey", .75, 1.05, -.78, -.74, .54, 1.12, .008)
    p.box("Interior", -.75, -.15, -.755, -.74, 1.05, 1.4, 0)
    for k in range(5):
        p.box("Steel", -.72 + k * .135, -.71 + k * .135, -.765, -.755, 1.05, 1.4, 0)
    a = math.atan2(.55, 1.05)
    p.prism("WoodGrey", [(-.74, .56), (-1.8, .02), (-1.8, -.03), (-.74, .5)], .3, .65)
    for k in range(6):
        y = -.85 - k * .17
        p.box("Wood", .3, .65, y - .02, y + .02, .5 + (y + .74) * math.tan(a), .56 + (y + .74) * math.tan(a), .004)
    for x in (1.14, 1.5):
        p.box("Creosote", x, x + .04, -.5, .5, .62, .95, .005)
    p.box("Creosote", 1.1, 1.54, -.5, .5, .6, .65, .005)
    p.prism("TarBoard", [(1.08, 1.12), (1.62, .95), (1.62, .91), (1.08, 1.06)], -.56, .56, "y")
    p.done()
    for k, (x, y, body) in enumerate(((-.9, -1.5, "CowRed"), (.1, -2.3, "CowWhite"), (1.5, -1.6, "CowRed"), (-1.5, -2.2, "Black"))):
        fowl(c, "Hen%d" % (10 + k), (x, y, 0), body, "PillarRed", 1.1)


def m_pigsty(c):
    """Rubble walls round a yard, and a low stone house with a slate roof at the back of it."""
    p = Part(c, "Sty")
    r = random.Random(12)
    p.box("StoneWall", -1.9, 1.9, 0, 1.7, -1, 1.35, .03)
    p.prism("StoneWall", [(0, 1.3), (1.7, 1.3), (1.7, 1.35), (0, 2.0)], -1.9, 1.9)
    p.prism("Slate", [(-.2, 2.12), (1.95, 1.3), (1.95, 1.22), (-.2, 2.03)], -2.05, 2.05)
    for k in range(7):
        y = -.2 + k * 2.15 / 7
        p.box("Slate", -2.06, 2.06, y, y + .03, 2.1 - k * .117 - .02, 2.15 - k * .117, 0)
    p.box("Interior", -.35, .55, -.02, .1, 0, 1.0, 0)
    p.box("Stone", -.5, .7, -.06, .04, 1.0, 1.18, .02)
    p.box("SealDark", -1.75, 1.75, -2.3, 0, -.3, .04, .02)
    for x0, x1, y0, y1 in ((-1.95, -1.7, -2.5, 0), (1.7, 1.95, -2.5, 0), (-1.95, .55, -2.55, -2.3), (1.5, 1.95, -2.55, -2.3)):
        z = -.1
        while z < .95:
            h = r.uniform(.16, .24)
            long = x1 - x0 if x1 - x0 > y1 - y0 else y1 - y0
            a = 0
            while a < long - .05:
                w = min(r.uniform(.25, .55), long - a)
                if long == x1 - x0:
                    stone(p, "StoneWall", x0 + a + .01, x0 + a + w - .01, y0, y1, z, z + h - .01, r, .02)
                else:
                    stone(p, "StoneWall", x0, x1, y0 + a + .01, y0 + a + w - .01, z, z + h - .01, r, .02)
                a += w
            z += h
    for z in (.2, .42, .64, .86):
        p.box("WoodGrey", .5, 1.55, -2.45, -2.4, z - .06, z + .06, .008)
    for x in (.58, 1.47):
        p.box("WoodGrey", x - .05, x + .05, -2.4, -2.35, .05, 1.0, .008)
    p.prism("Stone", [(-1.6, .0), (-1.0, .0), (-.95, .28), (-1.08, .28), (-1.14, .1), (-1.46, .1), (-1.52, .28), (-1.65, .28)], -1.9, -.9, "y", .01)
    for k in range(16):
        p.ball("Straw", (r.uniform(-.3, .5), r.uniform(-.5, 0), .05), .14, (1.3, 1, .3), 1, .3, k)
    p.done()


def m_haystack(c):
    """An oblong rick, its sides sloping out towards the eaves, thatched and held down with ropes, with a wedge cut from one end."""
    p = Part(c, "Rick")
    t = bmesh.new()
    rings = []
    n = 44
    for w, d, z in ((1.75, 1.05, -.2), (1.85, 1.15, .7), (2.1, 1.35, 1.9), (2.15, 1.4, 2.05)):
        rings.append([t.verts.new((w * abs(math.cos(a)) ** .45 * (1 if math.cos(a) > 0 else -1), d * abs(math.sin(a)) ** .45 * (1 if math.sin(a) > 0 else -1), z)) for a in (TAU * i / n for i in range(n))])
    r = random.Random(4)
    for a, b in zip(rings, rings[1:]):
        for i in range(n):
            t.faces.new((a[i], a[(i + 1) % n], b[(i + 1) % n], b[i]))
    for v in t.verts:
        v.co += Vector((r.uniform(-.04, .04), r.uniform(-.04, .04), 0))
    p.take(t, "Straw", False, True)
    t = bmesh.new()
    rings = []
    for u, z in ((1.0, 1.98), (1.0, 2.08), (.8, 2.5), (.5, 2.98), (.2, 3.32), (.02, 3.45)):
        rings.append([t.verts.new(((1.0 * (1 - u) + 2.3 * u) * abs(math.cos(a)) ** .45 * (1 if math.cos(a) > 0 else -1), 1.52 * u * abs(math.sin(a)) ** .45 * (1 if math.sin(a) > 0 else -1), z)) for a in (TAU * i / n for i in range(n))])
    for a, b in zip(rings, rings[1:]):
        for i in range(n):
            t.faces.new((a[i], a[(i + 1) % n], b[(i + 1) % n], b[i]))
    p.take(t, "Thatch", True, True, 60)
    p.tube("ThatchRidge", [(-1.1, 0, 3.47), (1.1, 0, 3.47)], .09, 8)
    for x in span(-1.5, 1.5, .6):
        for s in (-1, 1):
            p.tube("Rope", [(x * .62, 0, 3.52), (x * .84, s * .72, 3.0), (x, s * 1.5, 2.1)], .016, 4)
    for s in (-1, 1):
        for h, k in ((2.3, 1.42), (2.75, 1.08)):
            p.tube("Rope", [(-1.75, s * k, h), (1.75, s * k, h)], .013, 4)
    p.box("Straw", 2.0, 2.75, -.6, .5, -.1, .5, .12)
    for i in range(14):
        p.ball("Straw", (r.uniform(1.9, 3.0), r.uniform(-1, .9), .05), .22, (1.3, 1, .4), 1, .35, i)
    for x0, x1 in ((2.35, 2.5), (2.35, 2.2)):
        p.tube("Wood", [(-1.9, -1.9, .0), (-1.3, -1.5, 2.3)] if x1 > x0 else [(-1.5, -2.02, .0), (-.9, -1.62, 2.3)], .035, 6)
    for k in range(7):
        u = .1 + k * .13
        p.tube("Wood", [(-1.9 + .6 * u, -1.9 + .4 * u, 2.3 * u), (-1.5 + .6 * u, -2.02 + .4 * u, 2.3 * u)], .022, 5)
    p.done()


def m_dutch_barn(c):
    """A curved roof of corrugated iron on steel posts, half full of hay."""
    p = Part(c, "Barn")
    W, D, H = 4.6, 2.6, 4.4
    for x in (-W, -W / 3, W / 3, W):
        for s in (-1, 1):
            p.box("RustPaint", x - .07, x + .07, s * D - .07, s * D + .07, -1, H + .1, .01)
            p.tube("RustPaint", [(x, s * D, H - .8), (x, s * (D - .8), H + .22)], .035, 5)
        p.tube("RustPaint", [(x, D * math.cos(a), H + 1.15 * math.sin(a)) for a in span(0, PI, PI / 14)], .05, 5)
    t = bmesh.new()
    rows = []
    n = 120
    for i in range(n + 1):
        x = -W - .25 + (2 * W + .5) * i / n
        q = .035 * math.sin(i * PI / 2 + .4)
        rows.append([t.verts.new((x, (D + .28 + q) * math.cos(a), H - .02 + (1.24 + q) * math.sin(a))) for a in span(-.06, PI + .06, .2)])
    for a, b in zip(rows, rows[1:]):
        for k in range(len(a) - 1):
            t.faces.new((a[k], b[k], b[k + 1], a[k + 1]))
    top = t.faces[:]
    g = bmesh.ops.duplicate(t, geom=t.verts[:] + t.edges[:] + top)
    bmesh.ops.translate(t, verts=[v for v in g["geom"] if isinstance(v, bmesh.types.BMVert)], vec=(0, 0, -.03))
    bmesh.ops.reverse_faces(t, faces=[f for f in g["geom"] if isinstance(f, bmesh.types.BMFace)])
    p.take(t, "RoofIron", True, False, 60)
    sheeting(p, "RoofIron", -W, W, D, .3, H, "y")
    r = random.Random(2)
    for i in range(6):        # bales of hay, higher towards one end
        for j in range(5):
            for k in range(5 - (i > 2) - 2 * (i > 3) - (j == 0) - 2 * (i == 5)):
                x, y = -W + .5 + i * 1.28, -D + .9 + j * .84
                a = Matrix.Rotation(r.gauss(0, .03), 3, "Z")
                p.box("Straw", x - .62, x + .6, y - .4, y + .4, k * .72, k * .72 + .7, .05, a, 1)
                for q in (-.25, .25):
                    p.box("Rope", x + q - .012, x + q + .012, y - .412, y + .412, k * .72 - .005, k * .72 + .71, 0, a)
    p.done()


def m_greenhouse(c):
    """White-painted timber on a low brick wall, tomatoes inside, the door at one end."""
    p = Part(c, "House")
    W, D = 2.3, 1.35
    for s in (-1, 1):
        p.box("Brick", -W, W, *sorted((s * D, s * (D - .14))), -.8, .7, .01)
    p.box("Brick", -W, -W + .14, -D, D, -.8, .7, .01)
    p.box("Brick", W - .14, W, -D, -.45, -.8, .7, .01), p.box("Brick", W - .14, W, .45, D, -.8, .7, .01)
    p.box("Flag", -W + .1, W + .3, -.4, .4, -.5, .04, .01)
    eave, top = 1.95, 2.95
    roof = lambda y: eave + (top - eave) * (1 - abs(y) / D)
    for s in (-1, 1):
        for z, d in ((.72, .08), (eave, .06)):
            p.box("White", -W - .04, W + .04, s * (D - .07) - d, s * (D - .07) + d, z - .035, z + .04, .008)
        for x in span(-W + .03, W - .03, .42):
            p.box("White", x - .025, x + .025, s * (D - .05) - .03, s * (D - .05) + .03, .72, eave, .004)
            p.tube("White", [(x, s * (D + .03), eave - .03), (x, 0, top)], .025, 4)
        p.box("Glass", -W, W, s * (D - .05) - .006, s * (D - .05) + .006, .74, eave, 0)
        t = bmesh.new()
        t.faces.new([t.verts.new(q) for q in ((-W, s * (D + .04), eave), (W, s * (D + .04), eave), (W, 0, top), (-W, 0, top))])
        p.take(t, "Glass", False)
    p.box("White", -W - .05, W + .05, -.05, .05, top - .03, top + .07, .01)
    for k in range(9):
        p.ball("White", (-W + k * W / 4, 0, top + .1), .03, sub=1)
    for x in (-W + .04, W - .04):
        for y in span(-D + .05, D - .05, .43):
            if x < 0 or abs(y) > .4:
                p.box("White", x - .03, x + .03, y - .022, y + .022, .72, roof(y), .004)
        p.box("White", x - .03, x + .03, -D, D, eave - .025, eave + .025, .004)
        for y0, y1 in ((-D, -.42), (.42, D)) if x > 0 else ((-D, D),):
            p.box("Glass", x - .005, x + .005, y0, y1, .74, eave, 0)
        t = bmesh.new()
        t.faces.new([t.verts.new((x, y, z)) for y, z in ((-D, eave), (D, eave), (0, top))])
        p.take(t, "Glass", False)
    for y in (-.42, .42):
        p.box("White", W - .07, W + .03, y - .04, y + .04, 0, eave + .1, .006)
    p.box("White", W - .02, W + .03, -.38, .38, .06, .75, .01)
    p.box("White", W - .02, W + .03, -.02, .02, .7, eave, .006)
    p.box("Glass", W, W + .01, -.38, .38, .75, eave, 0)
    r = random.Random(5)
    for s in (-1, 1):
        p.box("Wood", -W + .15, W - .3, *sorted((s * .5, s * (D - .16))), .66, .72, .006)
        for k in range(7):
            x = -W + .45 + k * .58
            p.lathe("Terracotta", (x, s * .8, .72), [(0, 0), (.1, 0), (.14, .2), (.15, .2), (.15, .25), (0, .25)], "z", 12)
            leaves(p, 34, clump(r, x, s * .8, .95, .2, .2, .7), r, .05, .1)
            for j in range(4):
                p.ball("PillarRed" if j % 2 else "FruitOrange", (x + r.uniform(-.16, .16), s * (.8 - .14), 1.05 + r.uniform(0, .5)), .04, sub=1)
    p.cyl("SeaGreen", (W + .35, -D + .2, .4), .25, .8, seg=18)
    p.lathe("Interior", (W + .35, -D + .2, .78), [(.22, 0), (0, .002)], "z", 16)
    p.done()


def m_allotment(c):
    """Rows of vegetables, a wigwam of beans, a tarred shed and a water butt."""
    p = Part(c, "Plot")
    r = random.Random(21)
    p.box("SealDark", -3.9, 3.9, -2.9, 2.9, -.4, .03, .02)
    for k in range(6):
        y = -2.5 + k * .8
        x1 = 3.7 if y < .4 else 1.3
        for i in range(int((x1 + 3.7) / .28)):
            p.ball("SealDark", (-3.6 + i * .28, y, .02), .2, (1, .9, .55), 1, .15, i + 40 * k)
        x = -3.5
        while x < x1 - .1:
            if k == 0:                               # cabbages
                p.ball("Cabbage", (x, y, .2), .12, (1, 1, .85), 1, .1, int(x * 10))
                for j in range(5):
                    a = TAU * j / 5 + x
                    p.ball("Cabbage", (x + .13 * math.cos(a), y + .13 * math.sin(a), .16), .11, (1, 1, .35), 1, .2, j)
                x += .42
            elif k == 1:                             # carrots
                leaves(p, 9, clump(r, x, y, .1, .1, .1, .28), r, .04, .08)
                x += .17
            elif k == 2:                             # potatoes
                leaves(p, 22, clump(r, x, y, .1, .18, .18, .34), r, .06, .1)
                x += .34
            elif k == 3:                             # onions
                blades(p, r, 4, x - .04, x + .04, y - .04, y + .04, .25, .42, "Cabbage", .014, .1)
                x += .2
            else:                                    # lettuces, and then marigolds
                p.ball("Cabbage" if k == 4 else "Hedge", (x, y, .15), .11, (1, 1, .7), 1, .25, int(x * 10))
                if k == 5:
                    p.ball("FruitOrange", (x, y, .28), .05, (1, 1, .6), 1, .2, int(x * 10))
                x += .27
    for k in range(4):                               # beans up their poles
        x = -3.1 + k * .95
        for s in (-1, 1):
            p.tube("Wood", [(x, 2.3 + s * .32, 0), (x, 2.3 - s * .06, 1.9)], .02, 5)
        leaves(p, 90, lambda: (x + r.uniform(-.3, .3), 2.3 + r.choice((-1, 1)) * r.uniform(.05, .3), r.uniform(.15, 1.7)), r, .06, .12)
        for j in range(5):
            p.ball("PillarRed", (x + r.uniform(-.2, .2), 2.3 - .32, r.uniform(.4, 1.5)), .03, sub=1)
    p.tube("Wood", [(-3.3, 2.3, 1.84), (.1, 2.3, 1.84)], .02, 5)
    x0, x1, y0, y1 = 2.0, 3.7, 1.1, 2.6
    board_wall(p, "Creosote", x0, x1, y0, 0, 1.95, "y", 1, -1), board_wall(p, "Creosote", x0, x1, y1, 0, 1.65, "y", 2, 1)
    board_wall(p, "Creosote", y0, y1, x0, 0, 1.68, "x", 3, -1), board_wall(p, "Creosote", y0, y1, x1, 0, 1.68, "x", 4, 1)
    for x in (x0, x1):
        p.prism("Creosote", [(y0, 1.6), (y1, 1.6), (y0, 1.95)], x - .03, x + .03)
    p.prism("TarBoard", [(y0 - .25, 2.08), (y1 + .2, 1.66), (y1 + .2, 1.6), (y0 - .25, 2.02)], x0 - .15, x1 + .15)
    p.box("WoodGrey", 2.2, 2.85, y0 - .08, y0 - .04, .05, 1.7, .01)
    p.box("Interior", 3.05, 3.5, y0 - .06, y0 - .045, .95, 1.4, 0)
    for a in (3.05, 3.275, 3.5):
        p.box("White", a - .02, a + .02, y0 - .075, y0 - .05, .93, 1.42, .003)
    p.lathe("Creosote", (1.65, 1.5, 0), [(0, 0), (.24, 0), (.3, .4), (.25, .85), (.22, .85), (.22, .76), (0, .76)], "z", 16)
    p.tube("Wood", [(1.5, .5, .0), (1.55, 1.0, 1.3)], .022, 5)
    p.box("Steel", 1.42, 1.58, .42, .5, -.05, .25, .006)
    p.done()


def m_beehives(c):
    """Three white hives of lapped boards, each lift splayed over the one below, with gabled lids."""
    for k, (x, y, lifts) in enumerate(((-1.35, .1, 3), (0, -.1, 2), (1.35, .15, 3))):
        p = Part(c, "Hive%d" % k, (x, y, 0))
        for a in (-.3, .3):
            for b in (-.3, .3):
                p.box("White", a - .04, a + .04, b - .04, b + .04, -.2, .25, .005)
        p.box("White", -.38, .38, -.52, .38, .22, .28, .008)
        z = .28
        for j in range(lifts):
            for s0, s1, h in ((.36 - .01 * j, .43 - .01 * j, .26),):
                t = bmesh.new()
                lo = [t.verts.new((a * s1, b * s1, z)) for a, b in ((-1, -1), (1, -1), (1, 1), (-1, 1))]
                hi = [t.verts.new((a * s0, b * s0, z + h)) for a, b in ((-1, -1), (1, -1), (1, 1), (-1, 1))]
                for i in range(4):
                    t.faces.new((lo[i], lo[(i + 1) % 4], hi[(i + 1) % 4], hi[i]))
                t.faces.new(hi), t.faces.new(lo[::-1])
                p.take(t, "White", False, True)
            z += .24
        for s in (-1, 1):
            p.prism("White", [(0, z + .34), (s * .5, z + .05), (s * .5, z), (0, z + .28)], -.46, .46)
        p.prism("White", [(-.4, z - .02), (.4, z - .02), (0, z + .28)], -.38, .38)
        p.box("Interior", -.14, .14, -.436, -.42, .29, .34, 0)
        p.prism("White", [(-.42, .5), (-.55, .42), (-.55, .4), (-.42, .46)], -.2, .2)
        p.done()


def m_trough(c):
    """A long stone trough, with a tap over one end."""
    p = Part(c, "Trough")
    for x in (-.9, .9):
        p.box("Stone", x - .15, x + .15, -.35, .35, -.4, .2, .02)
    for a in (((-1.3, 1.3), (-.45, -.33)), ((-1.3, 1.3), (.33, .45)), ((-1.3, -1.16), (-.45, .45)), ((1.16, 1.3), (-.45, .45))):
        p.box("Stone", *a[0], *a[1], .18, .78, .03)
    p.box("Stone", -1.25, 1.25, -.4, .4, .18, .32, .01)
    p.box("PondWater", -1.17, 1.17, -.34, .34, .6, .68, 0)
    p.tube("Iron", [(-1.5, .1, -.3), (-1.5, .1, 1.15), (-1.4, .1, 1.22), (-1.05, .1, 1.2), (-1.0, .1, 1.08)], .035, 7)
    p.box("Brass", -1.3, -1.22, .07, .13, 1.2, 1.32, .01)
    p.done()


# --- growing things ------------------------------------------------------------

def m_apple_tree(c):
    """An old standard, low and spreading, with the fruit on it."""
    r = random.Random(17)
    p = Part(c, "Apple")
    p.tube("Bark", [(0, 0, -.5), (.05, .02, .9), (-.08, .05, 1.9), (.02, 0, 2.4)], .2, 9)
    tips = []
    for k in range(7):
        a = TAU * k / 7 + r.uniform(-.2, .2)
        d = r.uniform(1.3, 1.9)
        q = (d * math.cos(a), d * math.sin(a), 3.1 + r.uniform(0, 1.0))
        p.tube("Bark", [(0, .02, 1.8 + .08 * k), (q[0] * .45, q[1] * .45, 2.5), q], .085, 6)
        tips.append(q)
    tips += [(0, 0, 4.3), (.5, -.4, 4.1), (-.6, .3, 4.0)]
    for x, y, z in tips:
        leaves(p, 120, lambda: (x + r.gauss(0, .5), y + r.gauss(0, .5), z + r.gauss(0, .34)), r, .1, .19)
        for k in range(5):
            a, e = r.uniform(0, TAU), r.uniform(-.9, .1)
            p.ball("PillarRed" if k % 3 else "FlowerYellow", (x + .85 * math.cos(a), y + .85 * math.sin(a), z + .5 * e), .065, sub=1)
    for k in range(7):
        p.ball("PillarRed", (r.uniform(-1.5, 1.5), r.uniform(-1.5, 1.5), .05), .065, sub=1)
    p.done()


def m_flower_bed(c):
    """A border: tall ones behind, low ones in front, edged with stones."""
    p = Part(c, "Bed")
    r = random.Random(8)
    p.box("SealDark", -2, 2, -.75, .75, -.3, .07, .04)
    x = -2.0
    while x < 1.9:
        w = r.uniform(.2, .4)
        stone(p, "Stone", x, x + w - .02, -.88, -.72, -.1, .12 + r.uniform(0, .05), r, .03)
        x += w
    for k in range(11):
        leaves(p, 26, clump(r, -1.8 + k * .36, r.uniform(-.1, .6), .05, .26, .24, r.uniform(.4, .75)), r, .05, .1)
    for k in range(13):                 # hollyhocks and delphiniums
        x, y, h = -1.85 + k * .3, r.uniform(.3, .65), r.uniform(1.2, 1.9)
        p.tube("Hedge", [(x, y, 0), (x + .03, y, h)], .018, 4)
        mat = ("FlowerPink", "FlowerBlue", "White", "FlowerBlue", "PillarRed")[k % 5]
        for j in range(8):
            a = j * 2.4
            p.ball(mat, (x + .05 * math.cos(a) + .02, y + .05 * math.sin(a), h * (.45 + .07 * j)), .062 - .004 * j, sub=1, rough=.15, seed=j)
    for k in range(38):                 # daisies, marigolds, pansies
        x, y = r.uniform(-1.9, 1.9), r.uniform(-.65, .2)
        h = .2 + .35 * (y + .65)
        p.tube("Hedge", [(x, y, 0), (x, y, h)], .012, 3)
        p.ball(("FlowerYellow", "White", "FlowerPink", "FlowerBlue", "FruitOrange")[k % 5], (x, y, h), .07, (1, 1, .55), 1, .2, k)
    p.done()


def m_reeds(c):
    """Reeds and bulrushes, for the edge of water."""
    p = Part(c, "Reeds")
    r = random.Random(14)
    blades(p, r, 95, -.9, .9, -.5, .5, .9, 2.1, "Hedge", .017, -.25)
    blades(p, r, 30, -.9, .9, -.5, .5, .8, 1.7, "Straw", .014, -.25)
    for k in range(11):
        x, y, h = r.uniform(-.75, .75), r.uniform(-.4, .4), r.uniform(1.5, 2.1)
        p.tube("Hedge", [(x, y, -.2), (x + .04, y, h)], .015, 4)
        p.cyl("Leather", (x + .045, y, h + .1), .045, .28, seg=7, bevel=.012)
        p.tube("Straw", [(x + .045, y, h + .22), (x + .05, y, h + .36)], .008, 3)
    p.done()


# --- the garden ------------------------------------------------------------------

def m_swing(c):
    """Two A-frames and a beam. The seat hangs from a part of its own."""
    p = Part(c, "Frame")
    for x in (-1.15, 1.15):
        for s in (-1, 1):
            p.tube("Wood", [(x + (.1 if x > 0 else -.1), s * .95, -.1), (x, s * .04, 2.55)], .06, 7)
        p.tube("Wood", [(x + (.05 if x > 0 else -.05), -.56, .95), (x + (.05 if x > 0 else -.05), .56, .95)], .04, 6)
    p.tube("Wood", [(-1.3, 0, 2.58), (1.3, 0, 2.58)], .07, 8)
    p.ball("SealDark", (0, 0, -.02), .6, (1, .8, .07), 2)
    p.done()
    s = Part(c, "Seat", (0, 0, 2.52), p.obj)
    for x in (-.27, .27):
        s.tube("Rope", [(x, 0, .05), (x, 0, -1.95)], .016, 5)
        s.tube("Rope", [(x, -.1, -2.0), (x, .1, -2.0), (x, 0, -1.9), (x, -.1, -2.0)], .014, 4)
    s.box("Wood", -.34, .34, -.13, .13, -2.03, -1.98, .008)
    for x in (-.07, .07):              # a girl on it, facing out to the front
        s.tube("Skin", [(x, 0, -1.9), (x * 1.2, -.26, -1.9), (x * 1.3, -.32, -2.25)], .05, 7), s.ball("Black", (x * 1.3, -.36, -2.29), .05, (.9, 1.5, .7), 1)
        s.tube("FlowerYellow", [(x * 1.6, .02, -1.42), (x * 2.9, -.03, -1.5), (x * 3.6, 0, -1.34)], .038, 6), s.ball("Skin", (x * 3.7, 0, -1.31), .036, sub=1)
    s.lathe("FlowerYellow", (0, -.06, -1.97), [(0, 0), (.19, .0), (.15, .15), (.1, .3)], "z", 12, 80), s.ball("FlowerYellow", (0, .0, -1.55), .13, (1, .75, 1.35))
    s.ball("Skin", (0, -.01, -1.24), .085, (.9, 1, 1.1)), s.ball("Leather", (0, .02, -1.21), .09, (1, 1, 1))
    s.done()


def m_garden_pond(c):
    """A lily pond with a rim of flat stones."""
    p = Part(c, "Pond")
    r = random.Random(31)
    rim = lambda a, k=1.0: ((1.9 + .16 * math.sin(2 * a + 1) + .1 * math.sin(3 * a)) * math.cos(a) * k, (1.25 + .12 * math.sin(3 * a)) * math.sin(a) * k)
    t = bmesh.new()
    t.faces.new([t.verts.new((*rim(a), .07)) for a in (TAU * i / 40 for i in range(40))])
    p.take(t, "PondWater", False)
    for k in range(24):
        a = TAU * k / 24
        x, y = rim(a, 1.06)
        n = 6
        w = r.uniform(.24, .33)
        o = [(x + w * r.uniform(.8, 1.15) * math.cos(TAU * i / n + a), y + w * r.uniform(.7, 1.0) * math.sin(TAU * i / n + a)) for i in range(n)]
        p.prism("Flag" if k % 3 else "Stone", o, -.3, .13 + r.uniform(0, .04), "z", .015)
    for k in range(13):
        a, d = r.uniform(0, TAU), r.uniform(.2, .78)
        x, y = rim(a, d)
        w, g = r.uniform(.12, .2), r.uniform(0, TAU)
        p.prism("Cabbage", [(x, y)] + [(x + w * math.cos(g + b), y + w * math.sin(g + b)) for b in span(.25, TAU - .25, .6)], .075, .085, "z")
        if k % 3 == 0:
            for j in range(7):
                b = TAU * j / 7
                p.ball("White" if k % 2 else "FlowerPink", (x + .06 * math.cos(b), y + .06 * math.sin(b), .13), .05, (.6, .6, 1), 1)
            p.ball("FlowerYellow", (x, y, .14), .03, sub=1)
    for s, x, y in ((1, 1.7, 1.0), (2, -1.9, .7)):
        blades(p, r, 22, x - .3, x + .3, y - .18, y + .18, .7, 1.4, "Hedge", .016)
        for k in range(5):
            p.ball("FlowerBlue" if s == 1 else "FlowerYellow", (x + r.uniform(-.25, .25), y + r.uniform(-.1, .1), r.uniform(1.0, 1.35)), .07, (1, 1, .8), 1, .2, k)
    p.done()


# --- people ---------------------------------------------------------------------

def person(c, name, at, coat, legs, hat, parent=None, skirt=False, k=1.0, pose=.1, hair="Leather", arms=True):
    """Somebody standing, facing +X. k makes a child of them."""
    p = Part(c, name, at, parent)
    z = lambda h: h * k
    if skirt:
        p.lathe(coat, (0, 0, z(.45 if k < 1 else .2)), [(0, 0), (.25 * k, 0), (.2 * k, .25 * k), (.14 * k, .6 * k), (.13 * k, .75 * k)], "z", 14, 80)
    for y, a in ((-.085 * k, pose), (.085 * k, -pose)):
        p.tube("Skin" if k < 1 else legs, [(0, y, z(.92)), (a * .45 * k, y, z(.5)), (a * .75 * k - .03 * k, y, z(.07))], .068 * k, 8)
        if k < 1:
            p.tube("White", [(a * .6 * k - .02 * k, y, z(.3)), (a * .75 * k - .03 * k, y, z(.07))], .07 * k, 7)
            if not skirt:
                p.tube(legs, [(0, y, z(.95)), (a * .4 * k, y, z(.55))], .09 * k, 8)
        p.ball("Black", (a * .75 * k + .04 * k, y, z(.05)), .072 * k, (1.6, .9, .7), 1)
    p.lathe(coat, (0, 0, z(.72)), [(0, 0), (.16 * k, 0), (.155 * k, .2 * k), (.15 * k, .3 * k)], "z", 14, 80)
    p.ball(coat, (0, 0, z(1.18)), .2 * k, (.72, 1.0, 1.45))
    if arms:
        for y, a in ((-.23 * k, -pose), (.23 * k, pose)):
            p.tube(coat, [(0, y * .85, z(1.42)), ((a * .3 - .02) * k, y * 1.12, z(1.15)), ((a * .6 + .08) * k, y * 1.08, z(.9))], .053 * k, 8)
            p.ball("Skin", ((a * .6 + .09) * k, y * 1.08, z(.86)), .05 * k, sub=1)
    q = 1.0 if k >= 1 else 1.18
    p.cyl("Skin", (0, 0, z(1.5)), .05 * k, .14 * k, seg=8)
    p.ball("Skin", (.01 * k, 0, z(1.64)), .103 * k * q, (1, .86, 1.15))
    p.ball(hair, (-.02 * k, 0, z(1.68)), .108 * k * q, (1, .92, 1.0))
    if hat == "cap":
        p.lathe("CoatGrey", (-.01 * k, 0, z(1.71)), [(.125 * k * q, 0), (.15 * k * q, .03 * k), (.1 * k * q, .08 * k), (0, .09 * k)], "z", 14)
        p.box("CoatGrey", .06 * k, .2 * k, -.08 * k, .08 * k, z(1.715), z(1.735), .005)
    elif hat:
        p.lathe(hat, (0, 0, z(1.71)), [(.2 * k * q, 0), (.2 * k * q, .015), (.115 * k * q, .03), (.105 * k * q, .11 * k), (.07 * k, .13 * k), (0, .13 * k)], "z", 16)
    return p


def m_dog_walker(c):
    """Out for a walk. The dog is a part of its own, and so is the stick that is thrown for it."""
    person(c, "Walker", (0, 0, 0), "CoatTan", "CoatGrey", "Leather", pose=.16).done()
    dog(c, "Dog", (.9, -.35, 0))
    p = Part(c, "Stick", (.2, -.25, .85))
    p.tube("Bark", [(-.16, 0, 0), (.02, .01, .01), (.17, 0, 0)], .017, 5)
    p.done()


def m_children(c):
    """Three of them, with a ball and a skipping rope."""
    person(c, "Boy", (-.9, .3, 0), "CoatGrey", "CoatGrey", "cap", k=.68, pose=.2).done()
    person(c, "Girl", (.8, .3, 0), "BoatBlue", "", "", skirt=True, k=.66, pose=0, hair="Straw").done()
    person(c, "Friend", (-.2, -.75, 0), "CoatRed", "CoatNavy", "", k=.72, pose=.16).done()
    p = Part(c, "Ball", (.1, .3, .11))
    p.ball("PillarRed", (0, 0, 0), .11, sub=2)
    p.lathe("White", (0, 0, -.022), [(.109, 0), (.113, .022), (.109, .044)], "z", 18)
    p.done()
    p = Part(c, "Rope", (.84, .3, .6))
    p.tube("Rope", [(.02, .3 * math.cos(a), -.56 * math.sin(a)) for a in span(0, PI, .25)], .011, 4)
    p.done()


def m_farmer(c):
    """Leaning on a pitchfork."""
    p = person(c, "Figure", (0, 0, 0), "CoatTan", "Leather", "Straw", pose=.05, arms=False)
    p.box("Leather", .1, .16, -.1, .1, .98, 1.35, .02)
    for s in (-1, 1):
        p.tube("White", [(0, s * .19, 1.42), (.16, s * .26, 1.2), (.33, s * .05, 1.22 + .08 * s)], .053, 8)
        p.ball("Skin", (.35, s * .03, 1.22 + .08 * s), .05, sub=1)
    p.tube("Wood", [(.36, 0, .28), (.35, 0, 1.55)], .02, 6)
    for s in (-1, 0, 1):
        p.tube("Steel", [(.36, 0, .3), (.36, s * .08, .24), (.37, s * .09, .0)], .01, 4)
    p.done()


def m_gardener(c):
    """Digging, with a barrow beside. The upper half leans on a part of its own, at the hips."""
    p = Part(c, "Legs")
    for y, a in ((-.1, .2), (.1, -.16)):
        p.tube("Leather", [(0, y, .92), (a * .5 + .03, y, .5), (a, y, .07)], .076, 8)
        p.ball("Black", (a + .05, y, .05), .075, (1.6, .9, .7), 1)
    p.ball("SealDark", (.75, 0, -.02), .5, (1, .9, .3), 2, .1, 3)
    p.done()
    u = Part(c, "Digger", (0, 0, .9), p.obj)
    u.tube("CoatNavy", [(0, 0, -.05), (.1, 0, .3), (.18, 0, .52)], .165, 10)
    u.ball("CoatNavy", (.16, 0, .46), .19, (.9, 1.05, 1))
    u.ball("Skin", (.3, 0, .73), .105, (1, .86, 1.15))
    u.ball("GullGrey", (.265, 0, .76), .108, (1, .92, 1))
    u.lathe("CoatGrey", (.29, 0, .79), [(.13, 0), (.155, .03), (.1, .08), (0, .09)], "z", 14)
    for s in (-1, 1):
        u.tube("White", [(.15, s * .19, .52), (.38, s * .2, .3), (.56, s * .04, .22 + .12 * s)], .05, 8)
        u.ball("Skin", (.57, s * .03, .22 + .12 * s), .048, sub=1)
    u.tube("Wood", [(.5, 0, .42), (.72, 0, -.55)], .02, 6)
    u.tube("Wood", [(.49, -.08, .43), (.49, .08, .43)], .02, 6)
    u.prism("Steel", [(-.09, 0), (.09, 0), (.085, -.3), (0, -.34), (-.085, -.3)], .0, .012, "x")
    u.done()
    b = Part(c, "Barrow", (-.2, 1.15, 0))
    b.prism("WashBlue", [(-.5, .62), (.55, .62), (.4, .3), (-.28, .3)], -.28, .28, "y", .01)
    b.ball("SealDark", (0, 0, .6), .4, (1, .6, .4), 2, .12, 1)
    b.tube("Wood", [(-.95, -.24, .6), (-.3, -.2, .34), (.62, -.05, .2)], .03, 6), b.tube("Wood", [(-.95, .24, .6), (-.3, .2, .34), (.62, .05, .2)], .03, 6)
    b.lathe("Iron", (.62, 0, .2), [(.1, -.03), (.2, -.03), (.2, .03), (.1, .03), (.1, -.03)], "y", 18)
    for s in (-1, 1):
        b.tube("Wood", [(-.3, s * .22, .32), (-.35, s * .24, 0)], .028, 5)
    b.done()


# --- the street -------------------------------------------------------------------

def m_gas_lamp(c):
    """A fluted post with a ladder bar, and a four-sided lantern under a little chimney."""
    p = Part(c, "Post")
    p.lathe("SeaGreen", (0, 0, -.3), [(.2, 0), (.2, .38), (.17, .42), (.15, .8), (.17, .84), (.12, .92), (.085, 1.0), (.055, 2.9), (.09, 2.94), (.09, 3.0), (.05, 3.06), (.04, 3.3)], "z", 12, 24)
    p.tube("SeaGreen", [(-.32, 0, 2.72), (.32, 0, 2.72)], .025, 6)
    for s in (-1, 1):
        p.ball("SeaGreen", (s * .33, 0, 2.72), .04, sub=1)
        p.tube("SeaGreen", [(s * .03, 0, 2.95), (s * .16, 0, 3.05), (s * .17, 0, 3.22)], .014, 5)
    lo, hi, z0, z1 = .15, .26, 3.22, 3.78
    for a, b in ((-1, -1), (1, -1), (1, 1), (-1, 1)):
        p.tube("SeaGreen", [(a * lo, b * lo, z0), (a * hi, b * hi, z1)], .016, 4)
    p.box("SeaGreen", -lo - .02, lo + .02, -lo - .02, lo + .02, z0 - .03, z0 + .01, .004)
    t = bmesh.new()
    q = [[t.verts.new((a * w * .94, b * w * .94, z)) for a, b in ((-1, -1), (1, -1), (1, 1), (-1, 1))] for w, z in ((lo, z0), (hi, z1))]
    for i in range(4):
        t.faces.new((q[0][i], q[0][(i + 1) % 4], q[1][(i + 1) % 4], q[1][i]))
    p.take(t, "Lamp", False, True)
    t = bmesh.new()
    q = [[t.verts.new((a * w, b * w, z)) for a, b in ((-1, -1), (1, -1), (1, 1), (-1, 1))] for w, z in ((hi + .04, z1), (hi + .04, z1 + .03), (.09, z1 + .2), (.09, z1 + .28), (.12, z1 + .29), (.02, z1 + .36))]
    for a, b in zip(q, q[1:]):
        for i in range(4):
            t.faces.new((a[i], a[(i + 1) % 4], b[(i + 1) % 4], b[i]))
    p.take(t, "SeaGreen", False, True)
    p.ball("SeaGreen", (0, 0, z1 + .39), .035, sub=1)
    p.done()


def m_village_pump(c):
    """A cast-iron pump on a stone step, with a trough under the spout. The handle is a part of its own."""
    p = Part(c, "Pump")
    p.cyl("Flag", (0, 0, -.1), 1.0, .4, seg=10, bevel=.03)
    p.lathe("BoatBlue", (0, .15, .1), [(.2, 0), (.2, .08), (.14, .12), (.13, .9), (.16, .94), (.16, 1.0), (.14, 1.04), (.14, 1.5), (.18, 1.54), (.16, 1.62), (.06, 1.78), (.06, 1.82), (0, 1.86)], "z", 16)
    p.tube("BoatBlue", [(0, .05, 1.28), (0, -.25, 1.26), (0, -.32, 1.16)], .05, 8)
    p.box("BoatBlue", .1, .22, .1, .2, 1.3, 1.46, .01)
    for a in (((-.45, .45), (-.72, -.62)), ((-.45, .45), (-.1, 0)), ((-.45, -.35), (-.72, 0)), ((.35, .45), (-.72, 0))):
        p.box("Stone", *a[0], *a[1], .08, .5, .02)
    p.box("PondWater", -.38, .38, -.66, -.06, .2, .38, 0)
    p.done()
    h = Part(c, "Handle", (.2, .15, 1.38), p.obj)
    h.tube("BoatBlue", [(-.1, 0, .03), (.1, 0, .03), (.38, 0, -.2), (.48, 0, -.62), (.56, 0, -.68)], .028, 7)
    h.ball("BoatBlue", (.57, 0, -.68), .045, sub=1)
    h.done()


def m_signpost(c):
    """A finger post: white, with black letters and a ring on top. The names are put on by the game."""
    p = Part(c, "Post")
    for k in range(9):
        p.cyl("Black" if k % 2 else "White", (0, 0, .15 + k * .3), .075, .3, seg=14)
    p.cyl("White", (0, 0, 2.8), .075, .4, seg=14)
    p.cyl("White", (0, 0, -.2), .1, .5, seg=14)
    for a, z in ((0, 2.72), (PI, 2.72), (PI / 2, 2.36)):
        q = Matrix.Rotation(a, 3, "Z")
        t = bmesh.new()
        o = [(.07, -.14), (1.5, -.14), (1.66, 0), (1.5, .14), (.07, .14)]
        ends = [[t.verts.new(q @ Vector((x, y, z + u))) for x, u in o] for y in (-.03, .03)]
        t.faces.new(ends[0]), t.faces.new(ends[1])
        for i in range(5):
            t.faces.new((ends[0][i], ends[0][(i + 1) % 5], ends[1][(i + 1) % 5], ends[1][i]))
        p.take(t, "White", False, True)
    p.lathe("White", (0, 0, 3.0), [(.09, 0), (.09, .05), (0, .07)], "z", 14)
    p.tube("White", [(.15 * math.cos(a), 0, 3.2 + .15 * math.sin(a)) for a in span(0, TAU, .35)], .03, 6)
    p.done()


def m_horse_trough(c):
    """A drinking fountain for horses: a long granite trough on plinths, and a low one for dogs beneath."""
    p = Part(c, "Trough")
    for x in (-1.1, 1.1):
        p.box("Granite", x - .2, x + .2, -.4, .4, -.4, .34, .03)
    for a in (((-1.6, 1.6), (-.5, -.38)), ((-1.6, 1.6), (.38, .5)), ((-1.6, -1.45), (-.5, .5)), ((1.45, 1.6), (-.5, .5))):
        p.box("Granite", *a[0], *a[1], .34, 1.0, .04)
    p.box("Granite", -1.5, 1.5, -.45, .45, .34, .5, .01)
    p.box("PondWater", -1.46, 1.46, -.39, .39, .8, .9, 0)
    p.box("Granite", -.5, .5, -.42, .1, -.3, .16, .03)
    p.box("PondWater", -.4, .4, -.34, .02, .15, .17, 0)
    p.done()
