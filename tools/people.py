"""The people: cast figures in thick, clean, shiny paint, like the porters and passengers sold for toy railways in the 1930s, in natural
proportions, with tailored coats and painted faces. Everybody in the game is made from these pieces. What is marked as a leg or an arm swings from the
height it is hung at (`hang`): shaders/folk.gdshader does the walking."""
import math

import bmesh

from __main__ import PI, TAU, Part, span

# what is asked for, and the paint that the figures wear instead
PAINTS = {"CoatNavy": "CastNavy", "CoatTan": "CastTan", "CoatGrey": "CastGrey", "CoatRed": "CastRed", "Skin": "CastSkin", "Leather": "CastBrown", "Black": "CastBlack", "White": "CastWhite",
          "Porcelain": "CastWhite", "Straw": "CastStraw", "BoatBlue": "CastBlue", "FlowerPink": "CastPink", "FlowerYellow": "CastYellow", "FairGreen": "CastGreen", "PillarRed": "CastScarlet", "GullGrey": "CastSilver"}

LEG_L, LEG_R, ARM_L, ARM_R, BODY = 1, 2, 3, 4, 5
HIP = .86


def hang(p, limb, h=0.0):
    """What is added next is this limb, and swings from this height; for the body, it is how high the hips are."""
    p.mark = limb * 1000 + round(h * 100) if limb else 0


class Loft:
    """A solid through rounded oblong sections, (height, middle, half its depth, half its width), one above another. Afterwards things can be
    laid on the front of it, which is how lapels, belts and faces are done."""

    def __init__(self, p, mat, rows, at=(0, 0, 0), k=1.0, seg=14, n=2.3, sharp=60):
        self.p, self.at, self.k, self.rows, self.n = p, at, k, rows, n
        t = bmesh.new()
        rings = []
        for h, cx, rx, ry in rows:
            ring = []
            for i in range(seg):
                a = TAU * (i + .5) / seg
                c, s = math.cos(a), math.sin(a)
                ring.append(t.verts.new((at[0] + k * (cx + rx * math.copysign(abs(c) ** (2 / n), c)), at[1] + k * ry * math.copysign(abs(s) ** (2 / n), s), at[2] + k * h)))
            rings.append(ring)
        for a, b in zip(rings, rings[1:]):
            for i in range(seg):
                t.faces.new((a[i], a[(i + 1) % seg], b[(i + 1) % seg], b[i]))
        t.faces.new(rings[0]), t.faces.new(rings[-1])
        p.take(t, mat, True, True, sharp)

    def front(self, y, h):
        rows = sorted(self.rows)
        h = min(max(h, rows[0][0]), rows[-1][0])
        for a, b in zip(rows, rows[1:]):
            if h <= b[0]:
                u = (h - a[0]) / max(b[0] - a[0], 1e-6)
                cx, rx, ry = (a[i] + (b[i] - a[i]) * u for i in (1, 2, 3))
                return cx + rx * max(1 - min(abs(y) / ry, .999) ** self.n, 0) ** (1 / self.n)

    def lay(self, mat, rows, thick=.01, cols=2):
        """A flap of cloth or a dab of paint on the front: rows of (height, from, to)."""
        full = [rows[0]]                   # bent wherever the front is
        for a, b in zip(rows, rows[1:]):
            full += [(h, *(a[i] + (b[i] - a[i]) * (h - a[0]) / (b[0] - a[0]) for i in (1, 2))) for h, *_ in sorted(self.rows) if a[0] + .004 < h < b[0] - .004] + [b]
        rows = full
        t = bmesh.new()
        put = lambda y, h, d: t.verts.new((self.at[0] + self.k * (self.front(y, h) + d), self.at[1] + self.k * y, self.at[2] + self.k * h))
        grid = [[[put(a + (b - a) * i / cols, h, d) for i in range(cols + 1)] for h, a, b in rows] for d in (thick, -.012)]
        for g in grid:
            for r, q in zip(g, g[1:]):
                for i in range(cols):
                    t.faces.new((r[i], r[i + 1], q[i + 1], q[i]))
        for r, q in ((grid[0][0], grid[1][0]), (grid[0][-1], grid[1][-1]), ([g[0] for g in grid[0]], [g[0] for g in grid[1]]), ([g[-1] for g in grid[0]], [g[-1] for g in grid[1]])):
            for i in range(len(r) - 1):
                t.faces.new((r[i], r[i + 1], q[i + 1], q[i]))
        self.p.take(t, mat, True, True, 40)

    def dot(self, mat, y, h, r, flat=.6):
        self.p.ball(mat, (self.at[0] + self.k * self.front(y, h), self.at[1] + self.k * y, self.at[2] + self.k * h), r * self.k, (flat, 1, 1), 1)


def taper(p, mat, pts, rs, seg=8):
    """A sleeve or a trouser leg: a tube that is as thick as it is told at each point."""
    from mathutils import Vector
    t = bmesh.new()
    pts = [Vector(q) for q in pts]
    rings = []
    for i, q in enumerate(pts):
        d = (pts[min(i + 1, len(pts) - 1)] - pts[max(i - 1, 0)]).normalized()
        a = d.cross(Vector((0, 1, 0)) if abs(d.y) < .9 else Vector((1, 0, 0))).normalized()
        b = d.cross(a)
        rings.append([t.verts.new(q + (a * math.cos(TAU * j / seg) + b * math.sin(TAU * j / seg)) * rs[i]) for j in range(seg)])
    for a, b in zip(rings, rings[1:]):
        for i in range(seg):
            t.faces.new((a[i], a[(i + 1) % seg], b[(i + 1) % seg], b[i]))
    t.faces.new(rings[0]), t.faces.new(rings[-1])
    p.take(t, mat, True, True, 60)


def head(p, at, k=1.0, hair="Leather", hat=None, skin="Skin", woman=False):
    """A face with its features painted on, looking along +X; `at` is the middle of it. hat is a colour, or "cap"."""
    x, y, z = at
    f = Loft(p, skin, [(-.145, .03, .035, .035), (-.12, .025, .07, .06), (-.06, .012, .094, .083), (0, .004, .1, .09), (.06, 0, .1, .09), (.11, -.006, .078, .07), (.14, -.01, .03, .03)], at, k, 12, 2.1, 80)
    p.ball(skin, (x + k * .108, y, z - k * .025), .022 * k, (1, .75, 1.5), 1)
    for s in (-1, 1):
        f.lay("White", [(-.004, s * .022, s * .05), (.016, s * .022, s * .05)], .002, 1)
        f.lay("Black", [(-.004, s * .03, s * .043), (.014, s * .03, s * .043)], .004, 1)
        f.lay(hair or "Leather", [(.026, s * .018, s * .056), (.035, s * .02, s * .054)], .004, 1)
        if not woman:
            p.ball(skin, (x, y + s * .092 * k, z - .012 * k), .026 * k, (.8, .45, 1.2), 1)
    f.lay("PillarRed", [(-.078, -.022, .022), (-.064, -.027, .027)], .003, 2)
    low = -.11 if woman else -.05
    Loft(p, hair or "Leather", [(low, -.05, .05, .066), (low + .05, -.036, .078, .094), (.04, -.028, .09, .1), (.075, -.008, .104, .098), (.12, -.012, .083, .078), (.15, -.014, .03, .03)], at, k, 12, 2.1, 80)
    if hat == "cap":
        b = "CoatNavy" if k >= .9 else "CoatGrey"
        Loft(p, b, [(.055, -.008, .116, .106), (.1, -.008, .118, .108), (.135, 0, .15, .138), (.15, 0, .146, .134), (.165, 0, .1, .09)], at, k, 16, 2, 45)
        Loft(p, "Black", [(.06, -.006, .119, .109), (.085, -.006, .119, .109)], at, k, 16, 2, 45)
        p.prism("Black", [(x + k * u, y + k * v) for u, v in ((.07, -.09), (.14, -.07), (.17, 0), (.14, .07), (.07, .09))], z + .052 * k, z + .066 * k, "z")
        if k >= .9:
            p.box("Brass", x + .113 * k, x + .13 * k, y - .03 * k, y + .03 * k, z + .09 * k, z + .122 * k, .004)
    elif hat and woman:                   # close-fitting, with a small brim turned down
        Loft(p, hat, [(.03, 0, .15, .135), (.045, 0, .147, .132), (.07, -.006, .116, .108), (.13, -.012, .105, .098), (.17, -.02, .07, .066), (.18, -.02, .03, .03)], at, k, 16, 2, 50)
        Loft(p, "White", [(.062, -.006, .121, .112), (.085, -.007, .119, .11)], at, k, 16, 2, 50)
    elif hat:                             # a trilby, or a topper in black
        tall = .1 if hat == "Black" else 0
        Loft(p, hat, [(.055, 0, .185, .165), (.068, 0, .187, .167), (.073, -.004, .116, .106), (.15 + tall, -.006, .106, .094), (.17 + tall, -.008, .08, .066), (.172 + tall, -.008, .03, .03)], at, k, 16, 2, 40)
        Loft(p, "Black" if hat != "Black" else "CoatGrey", [(.07, -.004, .12, .11), (.1, -.005, .117, .107)], at, k, 16, 2, 45)


TRUNK = [(.76, 0, .145, .2), (.79, 0, .147, .198), (.95, .004, .125, .172), (1.08, .008, .118, .158), (1.24, .016, .136, .184), (1.36, .01, .126, .196), (1.43, 0, .1, .17), (1.49, -.004, .066, .08), (1.57, 0, .05, .05)]
DRESS = [(.5, 0, .172, .2), (.53, 0, .172, .2), (.8, 0, .145, .182), (1.06, .004, .108, .14), (1.1, .008, .11, .14), (1.25, .02, .138, .166), (1.36, .01, .118, .176), (1.43, 0, .09, .15), (1.49, -.004, .06, .07), (1.57, 0, .046, .046)]


def front(b, coat, skirt=False, skin="Skin", down=.78):
    """The front of a coat: buttoned up in a uniform; on others, lapels over a shirt and tie, or a collar."""
    plain = coat in ("White", "Porcelain", "Straw", "FlowerPink", "FlowerYellow")
    if skirt:
        collar = {"CoatRed": "BoatBlue", "BoatBlue": "White", "FairGreen": "White"}.get(coat, "White")
        b.lay(skin, [(1.38, -.006, .006), (1.49, -.045, .045)], .006, 2)
        for s in (-1, 1):
            b.lay(collar, [(1.34, s * .012, s * .06), (1.4, s * .02, s * .1), (1.46, s * .04, s * .1), (1.5, s * .05, s * .068)], .018, 2)
        for h in (1.28, 1.19, .97, .85, .73):
            b.dot(collar if not plain else "BoatBlue", 0, h, .017)
        return
    if coat == "CoatNavy":                # the railway's own: two rows of brass buttons, and a shirt just showing
        b.lay("White", [(1.42, -.006, .006), (1.5, -.036, .036)], .004, 2)
        b.lay("Black", [(1.42, -.005, .005), (1.49, -.014, .014)], .008, 1)
        for s in (-1, 1):
            b.lay(coat, [(1.33, s * .02, s * .05), (1.4, s * .014, s * .1), (1.45, s * .03, s * .1), (1.5, s * .038, s * .066)], .016, 2)
            for h in (1.3, 1.18, 1.06, .95):
                b.dot("Brass", s * .055, h, .016)
        b.lay("Black", [(down, .088, .094), (1.36, .088, .094)], .003, 1)
    else:
        b.lay("White" if coat != "White" else "CoatGrey", [(1.2, -.006, .006), (1.4, -.055, .055), (1.5, -.042, .042)], .004, 2)
        b.lay("PillarRed" if coat != "PillarRed" else "BoatBlue", [(1.2, -.005, .005), (1.25, -.018, .018), (1.46, -.01, .01), (1.49, -.016, .016)], .01, 1)
        for s in (-1, 1):
            b.lay(coat, [(1.19, s * .002, s * .024), (1.3, s * .03, s * .1), (1.375, s * .052, s * .118), (1.38, s * .052, s * .09), (1.46, s * .046, s * .095), (1.5, s * .04, s * .066)], .016, 2)
        b.lay("Black", [(down, -.003, .003), (1.19, -.003, .003)], .003, 1)
        for h in (1.13, 1.02, .91):
            b.dot("Leather" if coat != "Leather" else "Brass", .016, h, .015)
    for s in (-1, 1):
        b.lay(coat, [(.9, s * .07, s * .135), (.94, s * .07, s * .135)], .012, 2)


def body(p, coat, at=(0, 0, 0), k=1.0, skirt=False, buttons=True, skin="Skin"):
    """From the hem to the neck; `at` is where the feet would stand. skirt may be "long"."""
    rows = TRUNK if not skirt else DRESS if skirt != "long" else [(.06, 0, .25, .27), (.09, 0, .25, .27), (.5, 0, .2, .225)] + DRESS[2:]
    b = Loft(p, coat, rows[:-1], at, k, 16)
    Loft(p, skin, rows[-2:], at, k, 10, 2)
    if skirt == True:
        Loft(p, "Black" if coat != "CoatGrey" else "Leather", [(1.05, .004, .115, .147), (1.1, .008, .117, .147)], at, k, 16)
    if buttons:
        front(b, coat, skirt, skin)
    return b


def leg(p, mat, at, k=1.0, top=.9, skirt=False):
    """A trouser leg with a crease, or a stocking, and a shoe, standing at `at`."""
    x, y, z = at
    if skirt:
        Loft(p, mat, [(.05, -.005, .036, .034), (.14, -.006, .036, .034), (.34, -.012, .058, .052), (.48, 0, .056, .052), (.62, 0, .07, .064)], at, k, 10, 2, 70)
    else:
        Loft(p, mat, [(.06, .008, .088, .07), (.12, .006, .084, .069), (.5, .006, .084, .074), (top - .06, 0, .1, .088), (top, 0, .05, .05)], at, k, 10, 1.75, 70)
    Loft(p, "Black", [(0, .045, .135, .055), (.02, .045, .14, .058), (.05, .035, .125, .054), (.085, .0, .075, .046), (.1, -.01, .05, .04)], at, k, 12, 2.2, 50)


def arm(p, coat, shoulder, hand, k=1.0, skin="Skin", elbow=None):
    """A sleeve, a cuff, and a hand with its thumb."""
    from mathutils import Vector
    a, h = Vector(shoulder), Vector(hand)
    e = Vector(elbow) if elbow else a.lerp(h, .5) + Vector((-.012, 0, 0)) * k
    wrist = e.lerp(h, .86)
    way = (h - e).normalized()
    taper(p, coat, [a + (a - e).normalized() * .045 * k, a, a.lerp(e, .5), e, wrist - way * .07 * k, wrist], [q * k for q in (.03, .066, .06, .054, .046, .048)], 9)
    taper(p, "Brass" if coat == "CoatNavy" else "White" if coat != "White" else coat, [wrist - way * .004 * k, wrist + way * .014 * k], [.05 * k if coat == "CoatNavy" else .04 * k] * 2, 9)
    taper(p, skin, [wrist, h - way * .03 * k, h + way * .03 * k, h + way * .065 * k], [q * k for q in (.026, .038, .038, .018)], 7)
    p.ball(skin, h + Vector((.036, 0, 0)) * k - way * .01 * k, .018 * k, (1, .8, 1.6), 1)


def person(c, name, at, coat, legs, hat, parent=None, skirt=False, k=1.0, pose=.1, hair="Leather", arms=True, skin="Skin", carry=None):
    """Somebody standing, facing +X. k makes a child of them; `carry` draws what is in the left hand, and swings with it. arms may
    be 1, for somebody whose right arm is a model of its own."""
    p = Part(c, name, at, parent)
    p.cast = True
    hip = (.72 if skirt else HIP) * k            # under a skirt the steps are shorter
    for s, limb in ((-1, LEG_L), (1, LEG_R)):
        hang(p, limb, hip)
        leg(p, skin if skirt else legs or "White", (0, s * (.075 if skirt else .09) * k, 0), k, skirt=bool(skirt))
    hang(p, BODY, hip)
    body(p, coat, k=k, skirt=skirt, skin=skin)
    child = k < .9
    head(p, (.012 * k, 0, (1.655 if not child else 1.69) * k), k * (1.18 if child else 1.05), hair, hat, skin, bool(skirt) and skirt != "long")
    for s, limb in ((-1, ARM_L), (1, ARM_R))[0 if arms is True else 2 - int(arms):]:
        hang(p, limb, 1.4 * k)
        arm(p, coat, (0, s * .185 * k, 1.385 * k), (.05 * k, s * .245 * k, .84 * k), k, skin)
        if carry and s > 0:
            carry(p)
    hang(p, BODY, hip)
    return p


def seated(p, at, coat, legs, hair, k=1.0, reach=(.34, .1), astride=0.0, hat=None, down=True, skin="Skin", skirt=False):
    """Somebody sitting, facing +X, with the seat at `at`; `reach` is where the hands are."""
    x, y, z = at
    was, p.cast = getattr(p, "cast", False), True
    for s in (-1, 1):
        w = .1 * k + astride
        hip, knee = (x - .02 * k, y + s * .085 * k, z + .09 * k), (x + .4 * k * (1 - astride), y + s * w * 1.1, z + .07 * k - astride * .6)
        foot = (x + .41 * k * (1 - astride), y + s * w * 1.1, z - .38 * k - astride * .3) if down else (x + .8 * k, y + s * w, z + .05 * k)
        bare = skin if skirt else legs
        taper(p, bare, [hip, knee], [.095 * k, .078 * k], 9), p.ball(bare, knee, .078 * k, sub=1)
        taper(p, bare, [knee, foot], [.076 * k, (.04 if skirt else .068) * k], 9)
        if down:
            Loft(p, "Black", [(0, .045, .135, .055), (.02, .045, .14, .058), (.05, .035, .125, .054), (.085, .0, .075, .046), (.1, -.01, .05, .04)], (foot[0], foot[1], foot[2] - .06 * k), k, 12, 2.2, 50)
        else:
            p.ball("Black", (foot[0] + .02 * k, foot[1], foot[2] + .04 * k), .075 * k, (.75, .8, 1.7), 1)
        arm(p, coat, (x - .01 * k, y + s * .185 * k, z + .52 * k), (x + reach[0] * k, y + s * .1 * k, z + .38 * k + reach[1]), k, skin, (x + reach[0] * .4 * k, y + s * .25 * k, z + .32 * k + reach[1] * .4))
    if skirt:
        Loft(p, coat, [(-.02, .17, .27, .19), (.15, .16, .26, .185), (.19, .12, .2, .15)], at, k, 16)
    low = [(h - .86, cx, rx, ry) for h, cx, rx, ry in (DRESS[3:] if skirt else TRUNK[2:])]
    low[0] = (0, 0, .14, .185)
    b = Loft(p, coat, low[:-1], at, k, 16)
    Loft(p, skin, low[-2:], at, k, 10, 2)
    sat = Loft.__new__(Loft)              # the same coat as when standing, moved down to the seat
    sat.__dict__.update(b.__dict__, at=(x, y, z - .86 * k), rows=[(h + .86, *q) for h, *q in b.rows])
    front(sat, coat, skirt, skin, .9)
    child = k < .9
    head(p, (x + .012 * k, y, z + (.81 if not child else .83) * k), k * (1.18 if child else 1.05), hair, hat, skin, skirt)
    p.cast = was
