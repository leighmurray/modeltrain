"""Models every vehicle, building and scenery item in Blender, in centimetres at HO scale (1:87).

Writes tools/models.blend (one collection per model) and assets/models/<name>.glb.

    blender --background --python build_models.py                      rebuild everything
    blender --background models.blend --python build_models.py -- export     export hand edits
Vehicles face +X and stand on z = 0, the rail top. Material names pick a surface in scripts/surfaces.gd.
"""
import math
import os
import random
import sys

import bpy  # first: it makes the other Blender modules importable
import bmesh
from mathutils import Matrix, Vector

HERE = os.path.dirname(os.path.abspath(__file__))
OUT = os.path.join(HERE, "..", "assets", "models")
PI, TAU = math.pi, math.tau


class Part:
    """One Blender object built up from bevelled solids."""

    def __init__(self, coll, name, at=(0, 0, 0), parent=None):
        self.mesh = bpy.data.meshes.new(name)
        self.obj = bpy.data.objects.new(name, self.mesh)
        self.obj.location = at
        if parent:
            self.obj.parent = parent
        coll.objects.link(self.obj)
        self.bm = bmesh.new()
        self.uv = self.bm.loops.layers.uv.new("UVMap")
        self.mats = []

    def take(self, t, mat, smooth=True, fix=False, sharp=38):
        if mat not in self.mats:
            self.mats.append(mat)
            self.mesh.materials.append(bpy.data.materials.get(mat) or bpy.data.materials.new(mat))
        if fix:
            bmesh.ops.recalc_face_normals(t, faces=t.faces)
        for f in t.faces:
            f.material_index = self.mats.index(mat)
            f.smooth = smooth
        lim = math.radians(sharp)
        for e in t.edges:
            e.smooth = len(e.link_faces) == 2 and e.calc_face_angle(4) < lim
        me = bpy.data.meshes.new("tmp")
        t.to_mesh(me)
        self.bm.from_mesh(me)
        bpy.data.meshes.remove(me)
        t.free()

    def box(self, mat, x0, x1, y0, y1, z0, z1, bevel=.012, rot=None, seg=2):
        t = bmesh.new()
        bmesh.ops.create_cube(t, size=1)
        c = Vector(((x0 + x1) / 2, (y0 + y1) / 2, (z0 + z1) / 2))
        d = Vector((abs(x1 - x0), abs(y1 - y0), abs(z1 - z0)))
        for v in t.verts:
            v.co = Vector((v.co.x * d.x, v.co.y * d.y, v.co.z * d.z))
        bevel = min(bevel, min(d) * .3)
        if bevel > .002:
            bmesh.ops.bevel(t, geom=t.edges[:], offset=bevel, segments=seg, profile=.5, affect="EDGES")
        t.transform(Matrix.Translation(c) @ (rot.to_4x4() if rot else Matrix()))
        self.take(t, mat, True, False, 50 if seg > 1 else 38)

    def cyl(self, mat, at, r, length, axis="z", r2=None, seg=24, bevel=0.0):
        t = bmesh.new()
        bmesh.ops.create_cone(t, cap_ends=True, segments=seg, radius1=r, radius2=r if r2 is None else r2, depth=length)
        if bevel:
            rim = [e for e in t.edges if abs(e.verts[0].co.z - e.verts[1].co.z) < 1e-6]
            bmesh.ops.bevel(t, geom=rim, offset=bevel, segments=3, profile=.5, affect="EDGES")
        rot = {"z": Matrix(), "x": Matrix.Rotation(PI / 2, 4, "Y"), "y": Matrix.Rotation(-PI / 2, 4, "X")}[axis]
        t.transform(Matrix.Translation(at) @ rot)
        self.take(t, mat, True, False, 50)

    def ball(self, mat, at, r, scale=(1, 1, 1), sub=2, rough=0.0, seed=0):
        t = bmesh.new()
        bmesh.ops.create_icosphere(t, subdivisions=sub, radius=r)
        rnd = random.Random(seed)
        for v in t.verts:
            v.co = Vector((v.co.x * scale[0], v.co.y * scale[1], v.co.z * scale[2])) * (1 + rnd.uniform(-rough, rough)) + Vector(at)
        self.take(t, mat, rough == 0, False, 80)

    def lathe(self, mat, at, profile, axis="z", seg=32, sharp=38):
        """Turn a profile [(radius, height)] about an axis."""
        t = bmesh.new()
        rings = [[t.verts.new((r * math.cos(TAU * i / seg), r * math.sin(TAU * i / seg), h)) for i in range(seg)]
                 for r, h in ((max(r, .0005), h) for r, h in profile)]
        for a, b in zip(rings, rings[1:]):
            for i in range(seg):
                t.faces.new((a[i], a[(i + 1) % seg], b[(i + 1) % seg], b[i]))
        rot = {"z": Matrix(), "x": Matrix.Rotation(PI / 2, 4, "Y"), "y": Matrix.Rotation(-PI / 2, 4, "X")}[axis]
        t.transform(Matrix.Translation(at) @ rot)
        self.take(t, mat, True, True, sharp)

    def tube(self, mat, pts, r, seg=8):
        t = bmesh.new()
        pts = [Vector(p) for p in pts]
        rings = []
        for i, p in enumerate(pts):
            d = (pts[min(i + 1, len(pts) - 1)] - pts[max(i - 1, 0)]).normalized()
            a = d.cross(Vector((0, 0, 1)) if abs(d.z) < .9 else Vector((1, 0, 0))).normalized()
            b = d.cross(a)
            rings.append([t.verts.new(p + (a * math.cos(TAU * k / seg) + b * math.sin(TAU * k / seg)) * r) for k in range(seg)])
        for a, b in zip(rings, rings[1:]):
            for i in range(seg):
                t.faces.new((a[i], a[(i + 1) % seg], b[(i + 1) % seg], b[i]))
        t.faces.new(rings[0]), t.faces.new(rings[-1])
        self.take(t, mat, True, True, 60)

    def prism(self, mat, outline, a, b, axis="x", bevel=0.0, sharp=30):
        """Extrude an outline [(across, up)] along x or y."""
        t = bmesh.new()
        put = (lambda s, p, u: (s, p, u)) if axis == "x" else (lambda s, p, u: (p, s, u))
        ends = [[t.verts.new(put(s, p, u)) for p, u in outline] for s in (a, b)]
        t.faces.new(ends[0]), t.faces.new(ends[1])
        n = len(outline)
        for i in range(n):
            t.faces.new((ends[0][i], ends[0][(i + 1) % n], ends[1][(i + 1) % n], ends[1][i]))
        bmesh.ops.recalc_face_normals(t, faces=t.faces)
        if bevel:
            es = [e for e in t.edges if e.calc_face_angle(0) > .6]
            bmesh.ops.bevel(t, geom=es, offset=bevel, segments=2, profile=.5, affect="EDGES")
        self.take(t, mat, True, False, sharp if not bevel else 50)

    def rivets(self, mat, pts, normal, r=.02):
        n = Vector(normal)
        rot = Vector((0, 0, 1)).rotation_difference(n).to_matrix().to_4x4()
        for p in pts:
            t = bmesh.new()
            bmesh.ops.create_cone(t, cap_ends=True, segments=6, radius1=r, radius2=r * .45, depth=r)
            t.transform(Matrix.Translation(Vector(p) + n * r * .4) @ rot)
            self.take(t, mat, True, False, 80)

    def done(self):
        for f in self.bm.faces:  # box-projected UVs, one unit to the centimetre
            n = f.normal
            k = max(range(3), key=lambda i: abs(n[i]))
            for l in f.loops:
                c = l.vert.co
                l[self.uv].uv = (c.y, c.z) if k == 0 else ((c.x, c.z) if k == 1 else (c.x, c.y))
        self.bm.to_mesh(self.mesh)
        self.bm.free()
        return self.obj


def span(a, b, step):
    n = max(1, round((b - a) / step))
    return [a + (b - a) * i / n for i in range(n + 1)]


def arch(half, base, rise, thick, n=18):
    r = (half * half + rise * rise) / (2 * rise)
    zc = base + rise - r
    top = [(-half + 2 * half * i / n, 0) for i in range(n + 1)]
    outer = [(y, zc + math.sqrt(r * r - y * y) + thick) for y, _ in top]
    inner = [(y * (1 - thick / half), zc + math.sqrt(r * r - y * y)) for y, _ in reversed(top)]
    return outer + inner


def under_roof(half, roof_half, base, rise, z0, n=18):
    """The segment that closes the end of a vehicle beneath an arched roof."""
    r = (roof_half ** 2 + rise ** 2) / (2 * rise)
    top = [(y, base + rise - r + math.sqrt(r * r - y * y)) for y in span(-half, half, 2 * half / n)]
    return top + [(half, z0), (-half, z0)]


# --- running gear ----------------------------------------------------------

RAILC = .86


def wheelset(coll, name, x, r, spokes, mat="Wheel", crank=None, parent=None, disc=False, axle=.09, y0=0):
    """A pair of wheels on an axle; crank = pin radius, right side quartered."""
    p = Part(coll, name, (x, y0, r if not parent else r - parent.location.z), parent)
    p.cyl("Steel", (0, 0, 0), axle, 1.5, "y", seg=14)
    for s in (-1, 1):
        y = lambda v: (0, s * v, 0)
        w = .125
        prof = [(r - .13, -w), (r - .012, -w), (r, -w + .02), (r + .008, w - .05), (r + .085, w - .02), (r + .085, w + .03), (r + .03, w + .05), (r - .13, w + .05), (r - .13, -w)]
        # flange faces inwards
        p.lathe("Tyre", y(RAILC), [(a, -s * b) for a, b in prof], "y", 48)
        p.lathe(mat, y(RAILC), [(r - .2, -.085), (r - .125, -.1), (r - .125, .1), (r - .2, .085), (r - .2, -.085)], "y", 48)
        p.lathe(mat, y(RAILC), [(axle * .5, -.13), (r * .23, -.13), (r * .27, -.09), (r * .27, .1), (axle * .5, .1)], "y", 20)
        ph = 0 if s > 0 else PI / 2
        if disc:
            p.lathe(mat, y(RAILC), [(r * .2, -.02), (r * .5, -.05), (r - .16, .01), (r - .16, .05), (r * .5, 0), (r * .2, .04)], "y", 40, 60)
        else:
            for i in range(spokes):
                rot = Matrix.Rotation(TAU * (i + .5) / spokes + ph, 4, "Y")
                t = bmesh.new()
                bmesh.ops.create_cone(t, cap_ends=True, segments=8, radius1=.058 * r / .9 + .012, radius2=.036 * r / .9 + .012, depth=r * .62)
                t.transform(Matrix.Translation(y(RAILC)) @ rot @ Matrix.Translation((0, 0, r * .5)))
                p.take(t, mat)
        if crank:
            # pin at the bottom on the left; a quarter turn on at the right
            px, pz = (0, -crank) if s > 0 else (-crank, 0)
            p.cyl(mat, (px * .55, s * (RAILC + .13), pz * .55), r * .27, .1, "y", seg=18, bevel=.015)
            p.cyl("Steel", (px, s * (RAILC + .27), pz), .075, .36, "y", seg=14, bevel=.012)
            a0 = math.atan2(-pz, -px)
            pts = [(math.cos(a0 + d) * rr, math.sin(a0 + d) * rr) for rr, ds in ((r - .16, span(-.62, .62, .1)), (r * .62, span(.5, -.5, .2)[::1])) for d in ds]
            t = bmesh.new()
            ends = [[t.verts.new((a, s * (RAILC + q), b)) for a, b in pts] for q in (-.02, .13)]
            t.faces.new(ends[0]), t.faces.new(ends[1])
            for i in range(len(pts)):
                t.faces.new((ends[0][i], ends[0][(i + 1) % len(pts)], ends[1][(i + 1) % len(pts)], ends[1][i]))
            p.take(t, mat, True, True)
    p.done()


def buffers(p, x, d, z=1.2, beam="Red", w=1.4):
    a, b = sorted((x, x + d * .12))
    p.box(beam, a, b, -w, w, z - .28, z + .24, .012)
    for y in (-1.0, 1.0):
        p.lathe("Black", (x + d * .12, y, z), [(.17, 0), (.17, d * .04), (.11, d * .06), (.095, d * .3), (.0, d * .3)], "x", 20)
        p.lathe("Steel", (x + d * .12, y, z), [(.055, d * .3), (.055, d * .47), (.21, d * .49), (.215, d * .52), (.13, d * .55), (0, d * .56)], "x", 26)
        p.rivets(beam, [(x + d * .12, y + a_, z + b_) for a_ in (-.21, .21) for b_ in (-.16, .16)], (d, 0, 0), .025)
    hook = [(x + d * .1, 0, z), (x + d * .3, 0, z), (x + d * .38, 0, z + .05), (x + d * .4, 0, z + .13), (x + d * .34, 0, z + .17)]
    p.tube("Black", hook, .04)
    for k in range(3):
        c = Vector((x + d * (.36 - .02 * k), 0, z - .06 - .17 * k))
        pts = [c + Vector(((0 if k % 2 else .035) * math.cos(a_), (.035 if k % 2 else .0) * math.cos(a_) + (.03 if not k % 2 else 0) * math.cos(a_), .11 * math.sin(a_))) for a_ in span(0, TAU, .5)]
        p.tube("Black", pts, .018, 6)
    p.tube("Rubber", [(x + d * .1, .45, z + .2), (x + d * .2, .45, z + .42), (x + d * .3, .45, z + .38), (x + d * .33, .43, z), (x + d * .28, .4, z - .35)], .045)
    p.cyl("Brass", (x + d * .28, .4, z - .38), .055, .06, "z", seg=10)


# --- locomotive: a freelance 2-6-2 tank engine -----------------------------

DRIVERS = (-2.15, 0.0, 2.15)
DR, CRANK = .88, .34


def m_loco(c):
    p = Part(c, "Body")
    for y in (-.56, .56):
        p.box("Black", -5.5, 5.6, y - .04, y + .04, .75, 1.75, .01)
    p.box("Black", -5.75, 5.55, -1.42, 1.42, 1.83, 1.92, .012)
    for s in (-1, 1):
        p.box("Black", -5.75, 5.55, s * 1.42 - .03, s * 1.42 + .03, 1.68, 1.94, .01)
        p.rivets("Black", [(x, s * 1.45, 1.81) for x in span(-5.6, 5.4, .24)], (0, s, 0), .017)
    buffers(p, 5.55, 1, 1.3)
    buffers(p, -5.75, -1, 1.3)
    zb = 3.12
    p.cyl("Paint", (1.1, 0, zb), .86, 4.3, "x", seg=56)
    p.box("Paint", -1.9, -.55, -.88, .88, 2.0, 3.92, .12, seg=4)
    p.cyl("SmokeboxBlack", (3.98, 0, zb), .9, 1.5, "x", seg=56, bevel=.02)
    p.lathe("SmokeboxBlack", (4.73, 0, zb), [(.92, 0), (.92, .03), (.78, .045), (.74, .05), (.6, .11), (.35, .16), (0, .18)], "x", 48)
    p.rivets("SmokeboxBlack", [(4.76, .86 * math.sin(a), zb + .86 * math.cos(a)) for a in span(0, TAU, .17)[:-1]], (1, 0, 0), .019)
    for z in (.3, -.3):
        p.box("Black", 4.8, 4.86, -.72, .3, zb + z - .035, zb + z + .035, .01)
    p.cyl("Black", (4.8, -.76, zb), .045, .85, seg=10)
    p.cyl("Steel", (4.95, 0, zb), .08, .1, "x", seg=14, bevel=.02)
    p.tube("Steel", [(4.97, 0, zb), (4.99, .1, zb - .3)], .022)
    p.tube("Steel", [(5.0, 0, zb), (5.02, .28, zb - .16)], .022)
    p.prism("SmokeboxBlack", [(-.75, 1.92), (.75, 1.92), (.62, 2.5), (-.62, 2.5)], 3.25, 4.7, "x", .02)
    for x in (-.5, .6, 1.75, 3.2):
        t = bmesh.new()
        p.lathe("Black" if x == 3.2 else "Lining", (x, 0, zb), [(.86, -.05), (.876, -.05), (.876, .05), (.86, .05)], "x", 56)
        if x != 3.2:
            p.lathe("Black", (x, 0, zb), [(.87, -.028), (.8795, -.028), (.8795, .028), (.87, .028)], "x", 56)
    # chimney, dome, safety valves, whistle
    p.lathe("SmokeboxBlack", (4.05, 0, zb + .8), [(.5, -.06), (.42, .1), (.3, .19), (.255, .3), (.27, .62), (.3, .72), (.35, .75), (.355, .82), (.31, .86), (.23, .86), (.21, .5), (0, .45)], "z", 40, 45)
    p.lathe("Paint", (1.2, 0, zb + .78), [(.56, -.02), (.44, .1), (.38, .22), (.38, .42), (.34, .56), (.24, .65), (.1, .695), (0, .7)], "z", 40, 60)
    p.lathe("Brass", (-1.1, 0, 3.9), [(.3, 0), (.3, .05), (.22, .08), (.2, .22), (.23, .26), (.23, .3), (0, .3)], "z", 28)
    for y in (-.1, .1):
        p.lathe("Brass", (-1.1, y, 4.2), [(.075, 0), (.075, .12), (.05, .14), (.05, .2), (0, .21)], "z", 14)
    # headlamps on their brackets, smokebox top and bunker back
    for x, z, d in ((4.56, 4.0, 1), (-5.78, 3.42, -1)):
        p.box("Black", x - .05, x + .05, -.06, .06, z - .12, z + .06, .01)
        p.cyl("LampBody", (x, 0, z + .26), .17, .4, seg=18, bevel=.025)
        p.cyl("LampBody", (x, 0, z + .5), .09, .12, seg=14, bevel=.015)
        p.tube("Black", [(x, -.13, z + .5), (x, -.11, z + .68), (x, .11, z + .68), (x, .13, z + .5)], .016, 6)
        p.lathe("Brass", (x + d * .15, 0, z + .26), [(.10, 0), (.145, 0), (.145, d * .055), (.12, d * .06), (.10, d * .03)], "x", 24)
    # a pair of bell whistles on a manifold ahead of the cab, well clear of the roof
    p.lathe("Brass", (-1.62, 0, 3.88), [(.13, 0), (.13, .05), (.07, .09), (.065, .3), (0, .3)], "z", 18)
    p.cyl("Brass", (-1.62, 0, 4.2), .065, 1.06, "y", seg=16, bevel=.015)
    for y, k in ((.42, 1.0), (-.42, .78)):
        p.lathe("Brass", (-1.62, y, 4.2), [(.05, 0), (.05, .16), (.10, .19), (.155, .25), (.165, .30), (.12, .31), (.045, .315), (.045, .41)], "z", 28)
        p.lathe("Brass", (-1.62, y, 4.2), [(.10, .40), (.165, .395), (.17, .41), (.165, .43), (.16, .43 + .42 * k), (.13, .50 + .42 * k), (.05, .54 + .42 * k), (.045, .60 + .42 * k), (.07, .62 + .42 * k), (.05, .67 + .42 * k), (0, .68 + .42 * k)], "z", 28, 50)
        p.tube("Copper", [(-1.62, y * .5, 4.2), (-1.72, y * .55, 4.12), (-1.96, y * .6, 4.05)], .025)
    for s in (-1, 1):  # side tanks and bunker
        y0, y1 = s * .92, s * 1.4
        p.box("Paint", -1.95, 2.55, min(y0, y1), max(y0, y1), 1.93, 3.42, .045, seg=3)
        out = s * 1.402
        for z0, z1, x0, x1 in ((2.08, 3.27, -1.78, 2.38),):
            for a, b, q, r in ((x0, x1, z0, z0 + .03), (x0, x1, z1 - .03, z1), (x0, x0 + .03, z0, z1), (x1 - .03, x1, z0, z1)):
                p.box("Lining", a, b, out - .004, out + .004, q, r, 0)
            for a, b, q, r in ((x0 + .06, x1 - .06, z0 + .06, z0 + .075), (x0 + .06, x1 - .06, z1 - .075, z1 - .06), (x0 + .06, x0 + .075, z0 + .06, z1 - .06), (x1 - .075, x1 - .06, z0 + .06, z1 - .06)):
                p.box("LiningRed", a, b, out - .003, out + .003, q, r, 0)
        p.rivets("Paint", [(x, s * 1.4, z) for x in span(-1.87, 2.47, .16) for z in (1.99, 3.37)] + [(x, s * 1.4, z) for z in span(2.1, 3.26, .16) for x in (-1.88, 2.48)], (0, s, 0), .013)
        p.lathe("Paint", (1.9, s * 1.15, 3.42), [(.17, 0), (.17, .07), (.15, .1), (0, .1)], "z", 20)
        p.tube("Steel", [(-1.6, s * 1.36, 3.44), (-1.6, s * 1.36, 3.56), (2.3, s * 1.36, 3.56), (2.3, s * 1.36, 3.44)], .02)
        # number plate
        p.box("Brass", -.35, .75, s * 1.4 - .025, s * 1.4 + .025, 2.52, 2.86, .012)
        p.box("PlateRed", -.31, .71, s * 1.4 - .032, s * 1.4 + .032, 2.555, 2.825, .004)
        # handrail along the boiler
        p.tube("Steel", [(2.7, s * .9, 3.62), (4.6, s * .93, 3.62)], .022)
        for x in (2.9, 4.4):
            p.cyl("Steel", (x, s * .88, 3.62), .03, .14, "y", seg=8)
        # cab side with cut-out
        y0, y1 = sorted((s * 1.36, s * 1.41))
        p.box("Paint", -3.75, -1.95, y0, y1, 1.93, 2.98, .008)
        p.box("Paint", -3.75, -3.3, y0, y1, 2.9, 4.02, .008)
        p.box("Paint", -2.32, -1.95, y0, y1, 2.9, 4.02, .008)
        p.box("Paint", -3.4, -2.2, y0, y1, 3.86, 4.02, .008)
        for x in (-3.3, -2.32):
            p.box("Brass", x - .015, x + .015, y0 - .01, y1 + .01, 2.98, 3.86, .004)
        p.tube("Steel", [(-3.38, s * 1.5, 2.1), (-3.38, s * 1.5, 3.4)], .022)
        p.tube("Steel", [(-2.24, s * 1.5, 2.1), (-2.24, s * 1.5, 3.4)], .022)
        for z in (.7, 1.18):
            p.box("Black", -3.2, -2.42, s * 1.36 - .16, s * 1.36 + .16, z, z + .05, .01)
        for x in (-3.24, -2.38):
            p.box("Black", x - .03, x + .03, s * 1.3 - .04, s * 1.3 + .04, .68, 1.85, .006)
        # bunker
        p.box("Paint", -5.6, -3.75, y0, y1, 1.93, 3.38, .008)
        for a, b, q, r in ((-5.45, -3.9, 2.08, 2.11), (-5.45, -3.9, 3.2, 3.23), (-5.45, -5.42, 2.08, 3.23), (-3.93, -3.9, 2.08, 3.23)):
            p.box("Lining", a, b, out + s * .008 - .004, out + s * .008 + .004, q, r, 0)
        for z in (3.5, 3.62):
            p.tube("Black", [(-5.55, s * 1.38, z), (-3.78, s * 1.38, z)], .022)
        # cylinders, slide bars, valve chest, steam pipes
        p.cyl("Paint", (3.95, s * 1.12, 1.12), .4, 1.35, "x", seg=32, bevel=.02)
        for x in (3.24, 4.66):
            p.cyl("Steel", (x, s * 1.12, 1.12), .33, .06, "x", seg=28, bevel=.015)
        p.cyl("Black", (3.95, s * 1.05, 1.68), .2, 1.5, "x", seg=20, bevel=.015)
        for z in (.97, 1.27):
            p.box("Steel", 1.75, 3.25, s * 1.12 - .045, s * 1.12 + .045, z - .03, z + .03, .008)
        p.box("Black", 1.7, 1.8, s * .6, s * 1.24, .92, 1.75, .01)
        p.tube("Black", [(3.9, s * .75, 2.7), (3.9, s * 1.0, 2.4), (3.9, s * 1.05, 1.8)], .1, 12)
        p.tube("Copper", [(-1.7, s * .8, 1.98), (-1.75, s * .7, 1.6), (0, s * .68, 1.55), (2.6, s * .7, 1.6), (3.2, s * .8, 1.75)], .025)
        # brake shoes, sandboxes, guard irons
        for x in DRIVERS:
            p.box("Black", x - 1.02, x - .94, s * .86 - .07, s * .86 + .07, .55, 1.15, .02)
            p.box("Black", x - 1.05, x - 1.0, s * .8 - .03, s * .8 + .03, .9, 1.75, .006)
        p.box("Black", 2.75, 3.15, s * .95 - .2, s * .95 + .2, 1.55, 1.83, .04)
        p.tube("Copper", [(2.95, s * .9, 1.55), (2.95, s * .88, .7), (2.8, s * .86, .15)], .02)
        p.box("Black", 5.2, 5.28, s * .86 - .05, s * .86 + .05, .12, 1.2, .01)
        # lamp irons and head lamps
        p.cyl("LampBody", (5.52, s * .82, 2.12), .13, .3, seg=14, bevel=.02)
        p.cyl("LampBody", (5.52, s * .82, 2.3), .07, .1, seg=12)
        p.cyl("Lamp", (5.655, s * .82, 2.12), .09, .03, "x", seg=16)
    p.box("Paint", -2.0, -1.95, -1.38, 1.38, 1.93, 3.0, .008)
    p.box("Paint", -2.0, -1.95, -1.38, 1.38, 3.75, 4.1, .008)
    p.box("Paint", -2.0, -1.95, -.9, .9, 2.9, 3.85, .008)
    p.box("Paint", -3.8, -3.75, -1.38, 1.38, 1.93, 3.4, .008)
    p.box("Paint", -3.8, -3.75, -1.38, 1.38, 3.8, 4.1, .008)
    p.box("Paint", -5.65, -5.6, -1.41, 1.41, 1.93, 3.4, .008)
    for s in (-1, 1):
        for x in (-1.97, -3.77):
            p.lathe("Brass", (x, s * 1.12, 3.42), [(.2, -.04), (.25, -.04), (.25, .04), (.2, .04), (.2, -.04)], "x", 24)
            p.cyl("Glass", (x, s * 1.12, 3.42), .21, .012, "x", seg=24)
    for x in (-3.8, -2.0):  # the sheets under the ends of the roof
        p.prism("Paint", under_roof(1.39, 1.56, 4.02, .42, 3.98), x, x + .05)
    p.prism("RoofBlack", arch(1.56, 4.02, .42, .045), -4.0, -1.8, sharp=30)
    for x in (-3.4, -2.4):
        p.prism("RoofBlack", arch(1.57, 4.045, .42, .045), x - .03, x + .03, sharp=30)
    p.box("RoofBlack", -3.2, -2.6, -.4, .4, 4.42, 4.56, .03)
    # backhead: brass and copper in the cab
    p.box("Black", -2.15, -2.0, -.8, .8, 2.0, 3.5, .05)
    for y, z in ((-.35, 3.2), (.1, 3.25), (.45, 3.1)):
        p.cyl("Brass", (-2.18, y, z), .1, .05, "x", seg=16, bevel=.01)
        p.cyl("White", (-2.21, y, z), .08, .01, "x", seg=16)
    p.tube("Red", [(-2.2, 0, 2.9), (-2.4, .35, 2.75)], .03)
    p.tube("Copper", [(-2.17, -.6, 2.2), (-2.25, -.62, 2.8), (-2.17, -.4, 3.3)], .03)
    p.box("Wood", -3.7, -2.0, -1.35, 1.35, 1.92, 1.97, .004)
    p.box("CoalHeap", -5.58, -3.82, -1.34, 1.34, 2.6, 3.2, .1)
    r = random.Random(3)
    for i in range(170):
        x, y = r.uniform(-5.45, -3.95), r.uniform(-1.2, 1.2)
        p.ball("Coal", (x, y, 3.2 + .28 * (1 - (y / 1.35) ** 2) * (1 - ((x + 4.7) / .95) ** 2) + r.uniform(-.04, .05)), r.uniform(.07, .15), (1, r.uniform(.6, 1), r.uniform(.6, .9)), 1, .28, i)
    p.done()
    for i, x in enumerate(DRIVERS):
        wheelset(c, f"Drv{i}", x, DR, 14, "WheelPaint", CRANK, axle=.12)
    wheelset(c, "Pony0", 4.75, .5, 9, "WheelPaint")
    wheelset(c, "Pony1", -4.55, .5, 9, "WheelPaint")
    for s, n in ((1, "L"), (-1, "R")):
        q = Part(c, "Coupling" + n, (0, s * 1.09, DR))
        for a, b in zip(DRIVERS, DRIVERS[1:]):
            q.box("Steel", a, b, -.028, .028, -.065, .065, .012)
        for x in DRIVERS:
            q.cyl("Steel", (x, 0, 0), .135, .09, "y", seg=20, bevel=.012)
            q.cyl("Brass", (x, s * .05, 0), .07, .03, "y", seg=14)
        q.done()
        q = Part(c, "Connecting" + n, (0, s * 1.2, DR))  # origin at the crank pin, pointing at the crosshead
        q.prism("Steel", [(0, -.1), (2.6, -.06), (2.6, .06), (0, .1)], -.03, .03, "y", .01)
        q.cyl("Steel", (0, 0, 0), .16, .1, "y", seg=20, bevel=.012)
        q.cyl("Steel", (2.6, 0, 0), .1, .1, "y", seg=16, bevel=.012)
        q.done()
        q = Part(c, "Crosshead" + n, (0, s * 1.12, 1.12))
        q.box("Steel", -.18, .2, -.09, .09, -.13, .13, .02)
        q.cyl("Steel", (.95, 0, 0), .045, 1.6, "x", seg=12)
        q.done()


# --- carriage --------------------------------------------------------------

def m_coach(c):
    L, W = 8.3, 1.52
    p = Part(c, "Body")
    p.box("Black", -L, L, -W + .1, W - .1, 1.28, 1.42, .01)
    for s in (-1, 1):
        p.box("Black", -L, L, s * (W - .16) - .05, s * (W - .16) + .05, 1.05, 1.42, .012)
        y0, y1 = sorted((s * (W - .07), s * W))
        out = s * W
        p.box("Paint", -L, L, y0, y1, 1.42, 1.79, .02)
        p.box("Paint", -L, L, y0, y1, 3.77, 3.86, .012)
        bays, x = [], -L + .12
        plan = "DWWDWWDWWDWWD"
        widths = {"D": .86, "W": 1.42}
        total = sum(widths[k] for k in plan)
        gap = (2 * L - .24 - total) / (len(plan) + 1)
        x += gap
        for k in plan:
            bays.append((k, x, x + widths[k]))
            x += widths[k] + gap
        # four of the five doors on each side are parts of their own, hinged on their left edge
        leaves = [b for b in bays if b[0] == "D" and abs(b[1] + b[2]) > 1]
        fixed = [b for b in bays if b not in leaves]
        walls = [-L] + [v for b in leaves for v in b[1:]] + [L]
        for a, b in zip(walls[::2], walls[1::2]):
            p.box("Paint", a, b, y0, y1, 1.77, 2.62, .008)
            p.box("Paint", a, b, y0, y1, 3.5, 3.79, .008)
            inside = [v for f in fixed if f[1] > a and f[2] < b for v in (f[1] + .1, f[2] - .1)]
            edges = [a] + inside + [b]
            for e, g in zip(edges[::2], edges[1::2]):
                p.box("Paint", e, g, y0, y1, 2.58, 3.54, .008)
            for z, h, mat in ((2.53, .022, "Lining"), (3.6, .022, "Lining"), (2.5, .01, "LiningRed"), (3.64, .01, "LiningRed")):
                p.box(mat, a + .01, b - .01, out - .002, out + .0035, z, z + h, 0)
        for n, (k, a, b) in enumerate(leaves):
            d = Part(c, f"Door{n}{'R' if s < 0 else 'L'}", (a, s * W, 0))
            w = b - a - .012
            ya, yb = sorted((-s * .07, 0))
            d.box("Paint", .006, w, ya, yb, 1.795, 2.62, .01)
            d.box("Paint", .006, w, ya, yb, 3.5, 3.765, .008)
            for e, g in ((.006, .1), (w - .094, w)):
                d.box("Paint", e, g, ya, yb, 2.58, 3.54, .008)
            for r in ((.1, w - .094, 2.62, 2.66), (.1, w - .094, 3.46, 3.5), (.1, .14, 2.62, 3.5), (w - .134, w - .094, 2.62, 3.5)):
                d.box("Teak", r[0], r[1], ya + .01, yb - .012, r[2], r[3], .008)
            d.box("Teak", .02, w - .014, *sorted((-s * .07, -s * .085)), 1.81, 2.6, .004)
            d.box("Glass", .1, w - .094, *sorted((-s * .05, -s * .045)), 2.64, 3.48, 0)
            for z, h, mat in ((2.53, .022, "Lining"), (3.6, .022, "Lining")):
                d.box(mat, .012, w - .006, *sorted((-s * .002, s * .0035)), z, z + h, 0)
            for z in (1.9, 2.4, 3.62):
                d.box("Black", -.05, .07, *sorted((-s * .01, s * .02)), z, z + .05, .004)
            d.tube("Brass", [(w - .06, 0, 2.42), (w - .06, s * .05, 2.42), (w - .18, s * .05, 2.42)], .016)
            d.done()
            p.box("Black", a, b, s * (W + .02) - .1, s * (W + .02) + .1, 1.0, 1.04, .006)
            p.tube("Brass", [(b + .09, out, 2.25), (b + .09, out + s * .06, 2.27), (b + .09, out + s * .06, 2.98), (b + .09, out, 3.0)], .014)
        for k, a, b in fixed:
            a, b = a + .1, b - .1
            for q in ((a, b, 2.62, 2.66), (a, b, 3.46, 3.5), (a, a + .04, 2.62, 3.5), (b - .04, b, 2.62, 3.5)):
                p.box("Teak", q[0], q[1], y0 + .01, y1 - .012, q[2], q[3], .008)
            p.box("Glass", a, b, s * (W - .05), s * (W - .045), 2.64, 3.48, 0)
            if k == "D":
                for xx in (a - .1, b + .1):
                    p.box("Groove", xx - .008, xx + .008, out - .001, out + .003, 1.5, 3.78, 0)
                for z in (1.62, 2.4, 3.6):
                    p.box("Black", a - .16, a - .06, out - .01, out + .02, z, z + .05, .004)
                p.tube("Brass", [(b + .02, out, 2.42), (b + .02, out + s * .05, 2.42), (b - .1, out + s * .05, 2.42)], .016)
                p.tube("Brass", [(b + .19, out, 2.25), (b + .19, out + s * .06, 2.27), (b + .19, out + s * .06, 2.98), (b + .19, out, 3.0)], .014)
                p.box("Black", a - .1, b + .1, s * (W + .02) - .1, s * (W + .02) + .1, 1.0, 1.04, .006)
        for z, h, m in ((1.55, .022, "Lining"),):
            p.box(m, -L + .03, L - .03, out - .002, out + .0035, z, z + h, 0)
        p.box("RoofGrey", -L - .02, L + .02, s * (W + .03) - .04, s * (W + .03) + .04, 3.84, 3.92, .012)
        # truss rods and battery boxes
        p.tube("Black", [(-4.6, s * 1.05, 1.15), (-2.2, s * 1.05, .6), (2.2, s * 1.05, .6), (4.6, s * 1.05, 1.15)], .04)
        for x in (-2.2, 2.2):
            p.box("Black", x - .05, x + .05, s * 1.05 - .05, s * 1.05 + .05, .6, 1.3, .008)
        p.box("Black", -1.3, .3, s * .75, s * 1.25, .65, 1.25, .03)
        p.box("Black", .8, 1.7, s * .75, s * 1.2, .7, 1.25, .03)
        p.rivets("Black", [(x, s * 1.25, z) for x in span(-1.22, .22, .18) for z in (.72, 1.18)], (0, s, 0), .014)
        # benches facing each other across every window, either side of the gangway
        for k, a, b in bays:
            if k == "W":
                x = (a + b) / 2
                for d in (-1, 1):
                    q0, q1 = sorted((s * .42, s * 1.38))
                    p.box("Seat", *sorted((x + d * .24, x + d * .64)), q0, q1, 2.2, 2.36, .04)
                    p.box("Teak", *sorted((x + d * .30, x + d * .62)), q0 + .04, q1 - .04, 1.79, 2.2, .01)
                    p.box("Seat", *sorted((x + d * .62, x + d * .70)), q0, q1, 2.3, 2.98, .03)
                    p.box("Teak", *sorted((x + d * .60, x + d * .72)), q0 - .01, q1, 2.98, 3.03, .012)
        p.tube("Brass", [(-7.1, s * 1.2, 3.62), (7.1, s * 1.2, 3.62)], .016)
    p.cyl("Black", (3.0, 0, .85), .22, 1.5, "x", seg=20, bevel=.03)
    for x in (-L, L):
        d = 1 if x > 0 else -1
        a, b = sorted((x, x - d * .07))
        p.box("Paint", a, b, -W, W, 1.42, 3.88, .015)
        p.prism("Paint", under_roof(W - .01, W + .06, 3.88, .5, 3.84), a, b)
        p.box("Rubber", *sorted((x, x + d * .32)), -.55, .55, 1.45, 3.7, .06)
        buffers(p, x, d, 1.3, "Black", 1.35)
        for y in (-1.25, 1.25):
            p.box("Lamp" if False else "PlateRed", *sorted((x, x + d * .05)), y - .05, y + .05, 3.3, 3.42, .01)
        for z in (1.8, 2.15, 2.5, 2.85, 3.2):
            p.tube("Black", [(x, -1.05, z), (x + d * .08, -1.05, z), (x + d * .08, -.8, z), (x, -.8, z)], .015, 6)
    p.box("Wood", -L + .08, L - .08, -W + .08, W - .08, 1.72, 1.79, 0)  # the floor
    p.box("Leather", -L + .1, L - .1, -.3, .3, 1.79, 1.796, 0)  # a runner down the gangway
    for x in span(-6.2, 6.2, 1.55):
        p.cyl("Lamp", (x, 0, 4.02), .12, .03, seg=14)
    p.prism("RoofGrey", arch(W + .06, 3.88, .5, .05, 26), -L - .06, L + .06, sharp=30)
    for x in span(-7.2, 7.2, 1.03):
        for y in (-.42, .42):
            if (round(x * 10) + (y > 0)) % 2:
                p.lathe("RoofGrey", (x, y, 4.36), [(.05, 0), (.05, .06), (.13, .09), (.13, .13), (.05, .17), (0, .17)], "z", 14)
    for x in span(-6.6, 6.6, 3.3):
        p.prism("RoofGrey", arch(W + .065, 3.885, .5, .05, 26), x - .02, x + .02, sharp=30)
    p.done()
    for i, x in enumerate((-5.6, 5.6)):
        b = Part(c, f"Bogie{i}", (x, 0, 0))
        b.box("Black", -.25, .25, -1.1, 1.1, .75, 1.0, .03)
        for s in (-1, 1):
            y = s * 1.12
            b.prism("Black", [(-1.75, .55), (-1.5, .8), (1.5, .8), (1.75, .55), (1.4, .45), (.6, .62), (.4, .35), (-.4, .35), (-.6, .62), (-1.4, .45)], y - .04, y + .04, "y", .008)
            for xx in (-1.2, 1.2):
                b.box("Black", xx - .16, xx + .16, y - .1, y + .1, .32, .68, .03)
                b.box("Black", xx - .1, xx + .1, y + s * .1 - .02, y + s * .1 + .02, .4, .58, .015)
                for k in range(4):
                    b.box("Black", xx - .42 + k * .07, xx + .42 - k * .07, y - .05, y + .05, .84 - k * .035, .87 - k * .035, .004)
            for xx in (-.18, .18):
                b.lathe("Black", (xx, y, .42), [(.09 if k % 2 else .065, k * .03) for k in range(11)], "z", 12, 80)
            b.box("Black", -1.6, 1.6, y - .06, y + .06, .8, .84, .006)
        o = b.done()
        for j, xx in enumerate((-1.2, 1.2)):
            wheelset(c, f"Axle{i}{j}", xx, .53, 0, "Wheel", parent=o, disc=True)


# --- goods stock -----------------------------------------------------------

def underframe(p, L):
    for y in (-.62, .62, -1.28, 1.28):
        p.box("Black", -L, L, y - .05, y + .05, 1.05, 1.34, .012)
    for x, d in ((L, 1), (-L, -1)):
        buffers(p, x, d, 1.2, "Black", 1.33)
    for s in (-1, 1):
        for x in (-1.85, 1.85):
            y = s * 1.16
            p.prism("Black", [(x - .5, 1.06), (x - .15, .35), (x + .15, .35), (x + .5, 1.06), (x + .4, 1.06), (x + .1, .55), (x - .1, .55), (x - .4, 1.06)], y - .025, y + .025, "y")
            p.box("Black", x - .15, x + .15, y - .02, y + s * .14, .36, .66, .03)
            for k in range(5):
                p.box("Black", x - .62 + k * .1, x + .62 - k * .1, y + s * .05 - .06, y + s * .05 + .06, .9 - k * .038, .934 - k * .038, .004)
        p.tube("Steel", [(-1.7, s * 1.3, 1.0), (0, s * 1.34, .82), (1.95, s * 1.36, .62), (2.35, s * 1.36, .62)], .028)
        p.box("Black", -.08, .08, s * .8, s * 1.3, .5, 1.05, .01)
        p.tube("Black", [(-.9, s * .86, .5), (0, s * .8, .62), (.9, s * .86, .74)], .03)


def planks(p, mat, x0, x1, y0, y1, z0, z1, n, seed):
    r = random.Random(seed)
    h = (z1 - z0) / n
    for k in range(n):
        j = r.uniform(-.006, .006)
        p.box(mat, x0, x1, y0 + j, y1 + j, z0 + k * h + .007, z0 + (k + 1) * h - .007, .012)


def m_open_wagon(c):
    L = 3.35
    p = Part(c, "Body")
    underframe(p, L)
    p.box("WoodGrey", -L, L, -1.4, 1.4, 1.34, 1.42, .008)
    for s in (-1, 1):
        planks(p, "WagonGrey", -L, L, *sorted((s * 1.33, s * 1.42)), 1.42, 2.98, 7, 5 + s)
        planks(p, "WagonGrey", *sorted((s * (L - .09), s * L)), -1.33, 1.33, 1.42, 2.98, 7, 9 + s)
        o = s * 1.42
        for x in (-L + .06, -.92, .92, L - .06):
            p.box("Iron", x - .06, x + .06, o - .01, o + s * .03 + .01, 1.1, 2.99, .008)
            p.rivets("Iron", [(x, o + s * .035, z) for z in span(1.55, 2.88, .222)], (0, s, 0), .024)
        for x in (-.55, .55):
            p.box("Iron", x - .045, x + .045, o - .01, o + s * .025 + .01, 1.36, 2.7, .008)
        p.prism("Iron", [(-2.75, 2.95), (-2.65, 2.95), (-1.1, 1.45), (-1.2, 1.45)], o - .005, o + s * .015, "y")
        p.prism("Iron", [(2.75, 2.95), (2.65, 2.95), (1.1, 1.45), (1.2, 1.45)], o - .005, o + s * .015, "y")
        p.box("Iron", -.98, .98, o - .01, o + s * .02 + .01, 2.92, 3.0, .008)
        for y in (-.75, .75):
            p.box("Iron", *sorted((s * L, s * (L + .09))), y - .07, y + .07, 1.05, 2.96, .02)
        p.box("White", -2.95, -2.0, o - .002, o + s * .004, 1.5, 1.6, 0)
        p.box("White", 1.75, 2.9, o - .002, o + s * .004, 1.48, 1.52, 0)
    p.done()
    p = Part(c, "Load")
    p.box("CoalHeap", -L + .1, L - .1, -1.32, 1.32, 1.5, 2.62, .05)
    r = random.Random(11)
    for i in range(420):
        x, y = r.uniform(-L + .18, L - .18), r.uniform(-1.22, 1.22)
        z = 2.66 + .42 * (1 - (y / 1.4) ** 2) * (1 - (x / 3.5) ** 4) + r.uniform(-.05, .05)
        p.ball("Coal", (x, y, z), r.uniform(.08, .17), (1, r.uniform(.6, 1), r.uniform(.55, .9)), 1, .3, i)
    p.done()
    for i, x in enumerate((-1.85, 1.85)):
        wheelset(c, f"Axle{i}", x, .53, 8, "Wheel")


def m_van(c):
    L = 3.35
    p = Part(c, "Body")
    underframe(p, L)
    p.box("VanBrown", -L + .05, L - .05, -1.32, 1.32, 1.34, 3.6, .01)
    for s in (-1, 1):
        planks(p, "VanBrown", -L, L, *sorted((s * 1.33, s * 1.41)), 1.38, 3.66, 11, 25 + s)
        planks(p, "VanBrown", *sorted((s * (L - .08), s * L)), -1.33, 1.33, 1.38, 3.72, 11, 29 + s)
        o = s * 1.41
        for x in (-L + .06, -2.1, -.82, .82, 2.1, L - .06):
            p.box("VanBrown", x - .06, x + .06, o - .01, o + s * .07 + .01, 1.34, 3.68, .012)
            p.rivets("VanBrown", [(x, o + s * .08, z) for z in span(1.5, 3.55, .29)], (0, s, 0), .02)
        for a, b in ((-3.2, -2.2), (2.2, 3.2)):
            p.prism("VanBrown", [(a, 1.42), (a + .12, 1.42), (b, 3.6), (b - .12, 3.6)] if a < 0 else [(b, 1.42), (b - .12, 1.42), (a, 3.6), (a + .12, 3.6)], o - .005, o + s * .05, "y")
        for z in (1.7, 3.2):
            p.box("Iron", -.8, .8, o - .01, o + s * .03 + .01, z, z + .07, .008)
        p.box("Iron", -.03, .03, o - .01, o + s * .05 + .01, 1.45, 3.6, .008)
        p.tube("Iron", [(-.12, o + s * .06, 2.45), (.25, o + s * .08, 2.45)], .03)
        p.box("White", -1.95, -1.05, o - .002, o + s * .008, 1.62, 1.74, 0)
        p.box("White", -1.95, -1.35, o - .002, o + s * .008, 1.85, 1.95, 0)
        for y in (-.7, .7):
            p.box("VanBrown", *sorted((s * L, s * (L + .08))), y - .07, y + .07, 1.05, 3.8, .015)
        for z in span(3.05, 3.4, .07):
            p.box("VanBrown", *sorted((s * L, s * (L + .05))), -.35, .35, z, z + .035, .005)
    p.prism("RoofGrey", arch(1.52, 3.64, .38, .05, 24), -L - .08, L + .08, sharp=30)
    for x in (-L - .04, -1.1, 1.1, L + .04):
        p.prism("RoofGrey", arch(1.53, 3.65, .38, .05, 24), x - .03, x + .03, sharp=30)
    p.done()
    for i, x in enumerate((-1.85, 1.85)):
        wheelset(c, f"Axle{i}", x, .53, 8, "Wheel")


# --- buildings -------------------------------------------------------------
# Fronts face -Y, which is towards the viewer in the game.

def sash(p, x, z, y, w=.42, h=.72, s=-1, arch_top=True):
    """A window with reveal, sill, lintel, frame and glazing bars on a wall face at y."""
    p.box("Interior", x - w, x + w, *sorted((y + s * .004, y - s * .02)), z - h, z + h, 0)
    f = lambda a, b, q, r, d=.045, m="White": p.box(m, a, b, *sorted((y, y + s * d)), q, r, .006)
    f(x - w, x - w + .05, z - h, z + h), f(x + w - .05, x + w, z - h, z + h)
    f(x - w, x + w, z + h - .05, z + h), f(x - w, x + w, z - h, z - h + .06), f(x - w, x + w, z - .025, z + .025, .055)
    f(x - .014, x + .014, z - h, z + h, .035)
    p.box("Glass", x - w + .02, x + w - .02, *sorted((y + s * .02, y + s * .026)), z - h + .02, z + h - .02, 0)
    p.box("Stone", x - w - .1, x + w + .1, *sorted((y - s * .02, y + s * .11)), z - h - .1, z - h, .012)
    p.box("Stone", x - w - .12, x + w + .12, *sorted((y - s * .02, y + s * .035)), z + h, z + h + .2, .01)


def door(p, x, y, z0, w=.45, h=2.1, s=-1, mat="DoorPaint"):
    p.box("White", x - w - .08, x + w + .08, *sorted((y - s * .02, y + s * .05)), z0, z0 + h + .08, .01)
    p.box(mat, x - w, x + w, *sorted((y, y + s * .065)), z0 + .02, z0 + h, .008)
    for a, b in ((-w + .07, -.04), (.04, w - .07)):
        for q, r in ((.15, .85), (1.0, h - .14)):
            p.box(mat, x + a, x + b, *sorted((y, y + s * .078)), z0 + q, z0 + r, .02)
    p.ball("Brass", (x + w - .1, y + s * .1, z0 + .95), .035)


def slates(p, x0, x1, ymid, half, eave, rise, over=.3, mat="Slate"):
    """A gabled roof with ridge tiles, barge boards and gutters; the ridge runs along X."""
    L = math.hypot(half + over, rise * (half + over) / half)
    for s in (-1, 1):
        a = math.atan2(rise, half)
        t = bmesh.new()
        n = max(6, int(L / .26))
        for k in range(n):  # overlapping courses give the roof a real sawtooth section
            u0, u1 = L * k / n, L * (k + 1) / n + .02
            q = []
            for x in (x0 - over * .6, x1 + over * .6):
                for u, lift in ((u0, .05), (u1, .018)):
                    yy = ymid + s * (half + over - u * math.cos(a))
                    zz = eave - rise * over / half + u * math.sin(a)
                    q.append((x, yy - s * 0 + s * math.sin(a) * lift, zz + math.cos(a) * lift))
            v = [t.verts.new(c_) for c_ in q]
            t.faces.new((v[0], v[2], v[3], v[1]) if s < 0 else (v[1], v[3], v[2], v[0]))
            e = [t.verts.new((x, ymid + s * (half + over - u0 * math.cos(a)), eave - rise * over / half + u0 * math.sin(a) - .0)) for x in (x0 - over * .6, x1 + over * .6)]
            t.faces.new((e[0], e[1], v[2], v[0]) if s < 0 else (v[0], v[2], e[1], e[0]))
        p.take(t, mat, False)
        g = ymid + s * (half + over + .06)
        zg = eave - rise * over / half
        p.tube("Iron", [(x0 - over * .5, g, zg), (x1 + over * .5, g, zg)], .06, 10)
        p.tube("Iron", [(x1 - .15, g, zg), (x1 - .15, ymid + s * (half + .06), zg - .35), (x1 - .15, ymid + s * (half + .06), .1)], .045)
        for x in (x0 - over * .6, x1 + over * .6):
            pts = [(ymid + s * (half + over), zg - .13), (ymid + s * (half + over), zg + .03), (ymid, eave + rise + .03), (ymid, eave + rise - .16)]
            p.prism("White", pts, x - .03, x + .03)
    p.prism("Slate", [(ymid + .13 * s_ if z < .05 else ymid, eave + rise + z) for s_, z in ((-1, -.02), (0, .13), (1, -.02))], x0 - over * .6, x1 + over * .6)
    # the space under the slates
    p.prism(mat, [(ymid - half - over * .9, eave - rise * over * .9 / half - .01), (ymid, eave + rise - .01), (ymid + half + over * .9, eave - rise * over * .9 / half - .01)], x0 - over * .55, x1 + over * .55)


def chimney(p, x, y, z0, z1, pots=2, w=.45):
    p.box("Brick", x - w, x + w, y - .3, y + .3, z0, z1, .01)
    p.box("Brick", x - w - .07, x + w + .07, y - .37, y + .37, z1 - .35, z1 - .1, .015)
    p.box("Stone", x - w - .04, x + w + .04, y - .34, y + .34, z1, z1 + .07, .015)
    for i in range(pots):
        q = x + (i - (pots - 1) / 2) * .42
        p.lathe("Terracotta", (q, y, z1 + .05), [(.13, 0), (.13, .06), (.1, .1), (.09, .42), (.12, .45), (.12, .5), (.08, .5), (.08, .3), (0, .3)], "z", 14)


def m_station(c):  # origin: platform edge, ground level, middle; the building stands behind (+Y)
    p = Part(c, "Platform")
    H = 1.75
    p.box("Stone", -33, 33, .12, 7.0, -.8, H - .06, .02)
    for x in span(-33, 31.8, 1.2):
        p.box("Flag", x + .01, x + 1.19, 0, .95, H - .12, H, .02)
        p.box("White", x + .01, x + 1.19, .03, .17, H - .05, H + .003, 0)
    p.box("Asphalt", -33, 33, .95, 7.0, H - .1, H - .012, .02)
    for d in (-1, 1):
        p.prism("Asphalt", [(d * 33, -.2), (d * 33, H - .02), (d * 42, .1), (d * 42, -.2)], .3, 7.0, "y")
    p.done()
    p = Part(c, "Building")
    y0, y1 = 7.0 - .6, 12.2
    p.box("Stone", -9.1, 9.1, y0 - .06, y1 + .06, -.8, H + .32, .03)
    p.box("Brick", -9, 9, y0, y1, H + .2, H + 4.3, .01)
    p.box("Stone", -9.05, 9.05, y0 - .04, y1 + .04, H + 3.35, H + 3.5, .015)
    ym, half = (y0 + y1) / 2, (y1 - y0) / 2
    for x in (-9, 8.86):
        p.prism("Brick", [(y0, H + 4.28), (y1, H + 4.28), (ym, H + 6.75)], x, x + .14)
    slates(p, -9, 9, ym, half, H + 4.3, 2.5)
    for x in (-7.6, -4.9, -2.7, 1.2, 3.3, 7.4):
        sash(p, x, H + 1.75, y0)
        sash(p, x, H + 1.75, y1, s=1)
    for x, w in ((-6.3, .45), (-.9, .8), (5.3, .45)):
        door(p, x, y0, H + .02, w, 2.25)
    chimney(p, -6.2, ym, H + 5.5, H + 8.2, 3, .62)
    chimney(p, 5.6, ym, H + 5.5, H + 8.2, 2)
    # platform canopy: glazed slope on iron columns with a saw-cut valance
    ca, cz = 1.7, H + 3.3
    p.prism("CanopyGlass", [(ca, cz), (y0, cz + .75), (y0, cz + .8), (ca, cz + .05)], -7.2, 7.2)
    for x in span(-7.2, 7.2, .72):
        p.prism("White", [(ca, cz - .03), (y0, cz + .72), (y0, cz + .84), (ca, cz + .09)], x - .025, x + .025)
    p.box("White", -7.25, 7.25, ca - .04, ca + .04, cz - .1, cz + .1, .012)
    for x in span(-7.2, 7.02, .18):
        p.prism("White", [(x + .008, cz - .08), (x + .172, cz - .08), (x + .172, cz - .42), (x + .09, cz - .52), (x + .008, cz - .42)], ca - .025, ca + .015, "y")
    for x in span(-6.6, 6.6, 3.3):
        p.lathe("IronPaint", (x, 2.2, H), [(.2, 0), (.2, .1), (.13, .16), (.12, .5), (.075, .58), (.07, 2.6), (.12, 2.68), (.12, 2.76), (.08, 2.82), (.08, 3.45)], "z", 16)
        for d in (-1, 1):
            p.tube("IronPaint", [(x, 2.2, H + 2.75), (x + d * .3, 2.2, H + 2.95), (x + d * .75, 2.2, H + 3.3)], .035)
            pts = [(x + d * (.42 + .16 * math.cos(a)), 2.2, H + 3.14 + .13 * math.sin(a)) for a in span(0, TAU, .5)]
            p.tube("IronPaint", pts, .02, 6)
        p.box("IronPaint", x - .04, x + .04, ca, y0, cz - .02, cz + .06, .01)
    for x in (-4.2, 3.0):  # benches and luggage under the canopy
        for z, y, r in ((.45, 5.7, 0), (.45, 5.86, 0), (.45, 6.02, 0), (.7, 6.2, 0), (.88, 6.22, 0)):
            p.box("Wood", x - .85, x + .85, y - .065, y + .065, H + z, H + z + .035 if y < 6.1 else H + z + .14, .006)
        for q in (-.7, .7):
            p.box("IronPaint", x + q - .03, x + q + .03, 5.62, 6.25, H, H + .45, .01)
    r = random.Random(8)
    for i in range(6):
        x = .6 + i * .33 + r.uniform(-.05, .05)
        h = r.uniform(.25, .5)
        p.box(("Leather", "Teak", "Trunk")[i % 3], x - .14, x + .14, 5.6, 6.2, H, H + h, .02)
        p.box("Brass", x - .03, x + .03, 5.58, 5.6, H + h * .6, H + h * .7, .004)
    p.box("White", -.95, .95, y0 - .22, y0 - .12, H + 2.62, H + 3.0, .01)
    p.box("Black", -.9, .9, y0 - .225, y0 - .2, H + 2.66, H + 2.96, .004)
    p.done()


def m_signal_box(c):
    p = Part(c, "Box")
    p.box("Brick", -2.6, 2.6, -1.7, 1.7, -.6, 2.7, .01)
    p.box("Stone", -2.66, 2.66, -1.76, 1.76, -.6, .25, .02)
    p.box("White", -2.7, 2.7, -1.8, 1.8, 2.7, 2.85, .015)
    for s in (-1, 1):
        planks(p, "Cream", -2.6, 2.6, *sorted((s * 1.62, s * 1.7)), 2.85, 3.5, 5, 40)
        planks(p, "Cream", *sorted((s * 2.52, s * 2.6)), -1.62, 1.62, 2.85, 3.5, 5, 41)
        for x in span(-2.55, 2.55, .85):
            p.box("White", x - .05, x + .05, *sorted((s * 1.62, s * 1.7)), 3.5, 5.0, .008)
        for y in span(-1.6, 1.6, .8):
            p.box("White", *sorted((s * 2.52, s * 2.6)), y - .05, y + .05, 3.5, 5.0, .008)
        for z in (3.5, 4.25, 4.92):
            p.box("White", -2.6, 2.6, *sorted((s * 1.64, s * 1.68)), z, z + .05, .006)
            p.box("White", *sorted((s * 2.54, s * 2.58)), -1.6, 1.6, z, z + .05, .006)
        p.box("Glass", -2.55, 2.55, s * 1.655, s * 1.66, 3.5, 4.95, 0)
        p.box("Glass", s * 2.555, s * 2.56, -1.6, 1.6, 3.5, 4.95, 0)
    p.box("White", -2.7, 2.7, -1.8, 1.8, 4.97, 5.12, .015)
    p.box("Wood", -2.5, 2.5, -1.6, 1.6, 2.8, 2.88, 0)
    for x in span(-1.6, 1.6, .2):
        p.tube("Steel", [(x, -1.0, 2.88), (x, -1.12, 3.75)], .022, 6)
        p.box(("Red", "White", "PlateBlue")[int(abs(x) * 5) % 3], x - .03, x + .03, -1.12, -1.06, 3.1, 3.5, .006)
    p.box("Teak", -1.8, 1.8, -1.4, -.9, 2.88, 3.1, .02)
    p.box("Teak", 1.0, 2.2, .9, 1.5, 2.88, 3.6, .02)
    p.cyl("Lamp", (0, 0, 4.7), .13, .12, seg=16)
    slates(p, -2.6, 2.6, 0, 1.7, 5.1, 1.15, .32)
    chimney(p, 1.7, .9, 4.6, 7.0, 1, .3)
    for x in (-1.5, 0, 1.5):
        sash(p, x, 1.5, -1.7, .36, .5)
    for i in range(9):  # stairs up the end wall
        z = 2.75 - i * .3
        p.box("Wood", -3.5, -2.65, -1.4 + i * .28, -1.05 + i * .28, z, z + .05, .006)
    for x in (-3.5, -2.68):
        p.prism("White", [(-1.5, 2.6), (-1.5, 2.85), (1.4, -.05), (1.4, -.3)], x - .025, x + .025)
        p.tube("White", [(x, -1.4, 3.75), (x, 1.2, 1.0)], .03)
        for y in span(-1.4, 1.2, .65):
            p.box("White", x - .025, x + .025, y - .025, y + .025, 1.35 - y * 1.05 - .1, 2.3 - y * 1.05, .005)
    p.done()


def house(c, w, d, h, wall, seed, floors=2):
    p = Part(c, "House")
    p.box("Stone", -w - .06, w + .06, -d - .06, d + .06, -1.5, .3, .02)
    p.box(wall, -w, w, -d, d, .2, h, .01)
    rise = d * .95
    for x in (-w, w - .12):
        p.prism(wall, [(-d, h - .02), (d, h - .02), (0, h + rise)], x, x + .12)
    slates(p, -w, w, 0, d, h, rise)
    n = max(2, round(w / 1.5))
    for f in range(floors):
        z = 1.55 + f * 2.75
        for i in range(n + 1):
            x = -w + .95 + (2 * w - 1.9) * i / n
            if f == 0 and i == n // 2:
                door(p, x, -d, .25)
                p.box("Stone", x - .65, x + .65, -d - .55, -d, 0, .22, .02)
                p.box("White", x - .7, x + .7, -d - .55, -d, 2.62, 2.7, .015)
                for q in (-.55, .55):
                    p.prism("White", [(-d, 2.15), (-d, 2.62), (-d - .45, 2.62)], x + q - .03, x + q + .03)
            else:
                sash(p, x, z, -d, .4, .66)
            sash(p, x, z, d, .4, .66, 1)
    chimney(p, -w + .55, 0, h + rise * .5, h + rise + 1.4)
    chimney(p, w - .55, 0, h + rise * .5, h + rise + 1.4)
    p.done()


def m_house_brick(c):
    house(c, 4.4, 2.6, 5.7, "Brick", 1)


def m_house_stone(c):
    house(c, 3.6, 2.4, 5.4, "StoneWall", 2)


def m_portal(c):  # faces +X; the mouth is at x = 0 and the hill lies behind
    p = Part(c, "Portal")
    hw, sp = 2.4, 3.9
    pts = [(hw * math.cos(a), sp + 2.55 * math.sin(a)) for a in span(0, PI, PI / 20)]
    p.prism("Stone", [(7.5, -.8), (7.5, 9.3), (-7.5, 9.3), (-7.5, -.8), (-hw, -.8)] + pts[::-1] + [(hw, -.8)], -2.9, 0)
    for i in range(19):
        a = PI * (i + .5) / 19
        k = .62 if i == 9 else .45
        r0 = Matrix.Rotation(a, 3, "X")
        cy, cz = (hw + k / 2 - .05) * math.cos(a), sp + (2.55 + k / 2 - .05) * math.sin(a)
        p.box("Flag", -.35, .14 if i != 9 else .22, cy - k / 2, cy + k / 2, cz - .2, cz + .2, .03, r0)
    for y in (-5.0, 5.0):
        p.box("Stone", -2.9, .35, y - .75, y + .75, -.8, 9.3, .04)
        p.box("Flag", -2.95, .45, y - .85, y + .85, 9.3, 9.65, .05)
    p.box("Flag", -.95, .2, -7.6, 7.6, 8.35, 8.6, .04)
    p.box("Flag", -2.95, .15, -7.6, 7.6, 9.3, 9.6, .05)
    p.done()


# --- lineside --------------------------------------------------------------

def m_buffer_stop(c):  # track arrives from -X
    p = Part(c, "Stop")
    for y in (-RAILC, RAILC):
        p.tube("RailSide", [(-3.4, y, -.02), (-1.6, y, .5), (-.75, y, 1.5)], .06, 8)
        p.tube("RailSide", [(-.75, y, -.1), (-.75, y, 1.55)], .06, 8)
    p.box("Wood", -.98, -.72, -1.45, 1.45, .95, 1.45, .03)
    p.box("Red", -1.0, -.97, -1.42, 1.42, 1.0, 1.4, .006)
    p.cyl("LampBody", (-.85, 0, 1.62), .13, .3, seg=14, bevel=.02)
    p.cyl("LampRed", (-.99, 0, 1.62), .09, .03, "x", seg=14)
    p.done()


def m_platform_lamp(c):
    p = Part(c, "Post")
    p.lathe("IronPaint", (0, 0, 0), [(.17, 0), (.17, .08), (.1, .14), (.1, .5), (.055, .58), (.045, 3.2), (.08, 3.24), (.08, 3.3), (.05, 3.36)], "z", 14)
    p.tube("IronPaint", [(-.25, 0, 3.0), (.25, 0, 3.0)], .025)
    p.prism("IronPaint", [(-.16, 3.36), (.16, 3.36), (.17, 3.4), (-.17, 3.4)], -.16, .16)
    p.lathe("Lamp", (0, 0, 3.4), [(.1, 0), (.17, .32), (0, .32)], "z", 6, 20)
    p.lathe("IronPaint", (0, 0, 3.72), [(.24, 0), (.22, .05), (.08, .2), (.05, .22), (.05, .28), (0, .3)], "z", 6, 20)
    p.done()


def m_telegraph(c):
    p = Part(c, "Pole")
    p.cyl("WoodGrey", (0, 0, 4.2), .13, 9.0, r2=.08, seg=12)
    for z in (7.6, 8.2):
        p.box("WoodGrey", -.05, .05, -1.0, 1.0, z, z + .11, .01)
        for y in (-.85, -.45, .45, .85):
            p.cyl("Steel", (0, y, z + .15), .018, .12, seg=6)
            p.lathe("Porcelain", (0, y, z + .16), [(.055, 0), (.045, .05), (.05, .07), (.035, .12), (0, .13)], "z", 10)
    p.done()


def m_signal(c):
    p = Part(c, "Post")
    p.box("White", -.09, .09, -.09, .09, 0, 7.4, .012)
    p.box("Black", -.1, .1, -.1, .1, 0, .9, .012)
    p.lathe("IronPaint", (0, 0, 7.4), [(.14, 0), (.14, .05), (.05, .1), (.07, .17), (.03, .4), (0, .5)], "z", 12)
    p.cyl("LampBody", (0, .2, 6.55), .12, .28, seg=12, bevel=.02)
    for z in span(.6, 6.4, .32):
        p.tube("Black", [(-.16, .2, z), (.16, .2, z)], .014, 6)
    for x in (-.16, .16):
        p.tube("Black", [(x, .2, 0), (x, .2, 6.5)], .018, 6)
    p.done()
    a = Part(c, "Arm", (.12, 0, 6.8))
    a.box("Red", -.02, .02, .1, 1.45, -.13, .13, .01)
    a.box("White", .018, .024, 1.1, 1.24, -.13, .13, 0)
    a.box("Black", -.03, .03, -.32, .15, -.16, .16, .02)
    a.cyl("LampRed", (.035, -.18, .0), .1, .02, "x", seg=14)
    a.done()


def m_sleeper(c):  # across Y, top at z = 0
    p = Part(c, "Sleeper")
    p.box("Sleeper", -.15, .15, -1.475, 1.475, -.18, 0, .016)
    p.done()


def m_chair(c):
    p = Part(c, "Chair")
    p.box("RailSide", -.1, .1, -.19, .19, -.005, .03, .008, seg=1)
    for s in (-1, 1):
        p.box("RailSide", -.05, .05, *sorted((s * .055, s * .11)), .03, .085, .01, seg=1)
        p.cyl("RailSide", (.05 * s, s * .155, .04), .022, .04, seg=6)
    p.done()


def m_stone(c):
    p = Part(c, "Stone")
    p.ball("BallastStone", (0, 0, 0), 1, (1, .8, .65), 1, .22, 5)
    p.done()


def m_tuft(c):
    r = random.Random(2)
    p = Part(c, "Tuft")
    t = bmesh.new()
    for i in range(13):
        a, d = r.uniform(0, TAU), r.uniform(0, .3)
        x, y, h = d * math.cos(a), d * math.sin(a), r.uniform(.45, 1)
        b, w = r.uniform(0, TAU), .017
        lx, ly = r.gauss(0, .16) + x * .5, r.gauss(0, .16) + y * .5
        wx, wy = w * math.cos(b), w * math.sin(b)
        v = [t.verts.new(q) for q in ((x - wx, y - wy, 0), (x + wx, y + wy, 0), (x + wx * .8 + lx * .35, y + wy * .8 + ly * .35, h * .6), (x - wx * .8 + lx * .35, y - wy * .8 + ly * .35, h * .6), (x + lx, y + ly, h))]
        t.faces.new(v[:4]), t.faces.new((v[3], v[2], v[4]))
    p.take(t, "Grass", True, False, 180)
    p.done()


def tree(c, seed, height, spread, trunk, kind):
    """Twisted-wire armature dressed with torn foliage flakes, the way a modeller builds one."""
    r = random.Random(seed)
    p = Part(c, "Tree")
    tips = []

    def limb(at, d, length, rad, depth):
        pts, q, dd = [at], at.copy(), d.normalized()
        for _ in range(4):
            dd = (dd + Vector((r.gauss(0, .16), r.gauss(0, .16), r.gauss(.05, .1)))).normalized()
            q = q + dd * length / 4
            pts.append(q.copy())
        for i in range(4 if depth < 4 else 0):  # the finest twigs are hidden by foliage
            p_r = rad * (1 - .13 * i)
            p.tube("Bark", [pts[i], pts[i + 1]], p_r, 7 if depth < 2 else 4)
        if depth >= 2:
            tips.extend((pts[k], depth) for k in (2, 3, 4))
        if depth < 4:
            for k in range(r.randint(3, 4) if depth else 6):
                base = pts[r.randint(2, 4)]
                side = Vector((r.gauss(0, 1), r.gauss(0, 1), r.uniform(-.1, .5))).normalized()
                limb(base, dd * .55 + side * spread, length * r.uniform(.52, .74), rad * .55, depth + 1)

    if kind == "conifer":
        p.tube("Bark", [(0, 0, -.3), (.05, 0, height * .5), (0, .05, height)], .19, 8)
        for k in range(46):
            f = k / 46
            z = height * (.12 + .86 * f)
            reach = spread * (1 - f) ** .85 + .25
            for j in range(7):
                a = r.uniform(0, TAU)
                for m in range(4):
                    q = reach * (m + 1) / 4 * r.uniform(.8, 1.08)
                    tips.append((Vector((q * math.cos(a), q * math.sin(a), z - q * .28 + r.gauss(0, .05))), 4))
    else:
        limb(Vector((0, 0, -.4)), Vector((0, 0, 1)), height * .42, trunk, 0)
    t = bmesh.new()
    n = 3800 if kind != "conifer" else 5600
    sz = .225 if kind != "conifer" else .15
    top = max(q.z for q, _ in tips)
    for _ in range(n):
        q, _d = r.choice(tips)
        j = .42 if kind != "conifer" else .15
        o = q + Vector((r.gauss(0, j), r.gauss(0, j), r.gauss(0, j * .7)))
        u = Vector((r.gauss(0, 1), r.gauss(0, 1), r.gauss(0, .6))).normalized()
        w = u.cross(Vector((r.gauss(0, 1), r.gauss(0, 1), r.gauss(0, 1)))).normalized()
        a, b = sz * r.uniform(.6, 1.3), sz * r.uniform(.5, 1)
        nn = u.cross(w) * a * .3
        v = [t.verts.new(o + e) for e in (u * -a, w * -b + nn, u * a, w * b + nn)]
        t.faces.new(v)
    p.take(t, "Conifer" if kind == "conifer" else "Leaves", True, False, 180)
    p.done()


def m_tree0(c):
    tree(c, 4, 12.5, .95, .34, "broad")


def m_tree1(c):
    tree(c, 9, 10.0, 1.15, .28, "broad")


def m_tree2(c):
    tree(c, 6, 13.5, 3.0, .2, "conifer")


def m_bush(c):
    r = random.Random(1)
    p = Part(c, "Bush")
    t = bmesh.new()
    for _ in range(620):
        a, e, d = r.uniform(0, TAU), r.uniform(0, 1), r.uniform(.72, 1.05)
        q = Vector((1.15 * d * math.cos(a) * math.sqrt(1 - e * e), .9 * d * math.sin(a) * math.sqrt(1 - e * e), 1.2 * d * e))
        u = Vector((r.gauss(0, 1), r.gauss(0, 1), r.gauss(0, 1))).normalized()
        w = u.cross(Vector((r.gauss(0, 1), r.gauss(0, 1), r.gauss(0, 1)))).normalized()
        s = r.uniform(.1, .2)
        t.faces.new([t.verts.new(q + v) for v in (u * -s, w * -s * .7, u * s, w * s * .7)])
    p.take(t, "Leaves", True, False, 180)
    p.done()


def figure(c, coat, legs, hat, pose, case=False, skirt=False, arms=2):
    p = Part(c, "Figure")
    if skirt:
        p.lathe(coat, (0, 0, .12), [(0, 0), (.27, .0), (.25, .3), (.17, .75), (.15, .95)], "z", 16, 80)
        for y in (-.07, .07):
            p.cyl("Black", (.02, y, .07), .05, .16, seg=8)
    else:
        for y, a in ((-.085, pose), (.085, -pose)):
            p.tube(legs, [(0, y, .92), (a * .45, y, .5), (a * .75 - .03, y, .07)], .075, 8)
            p.ball("Black", (a * .75 + .04, y, .05), .075, (1.6, .9, .7), 1)
        p.lathe(coat, (0, 0, .6), [(0, 0), (.17, 0), (.16, .3), (.15, .4)], "z", 14, 80)
    p.ball(coat, (0, 0, 1.18), .2, (.75, 1.05, 1.5))
    for y, a in ((-.23, -pose), (.23, pose))[2 - arms:]:
        p.tube(coat, [(0, y * .85, 1.42), (a * .3 - .02, y * 1.12, 1.15), (a * .6 + .08, y * 1.08, .9)], .055, 8)
        p.ball("Skin", (a * .6 + .09, y * 1.08, .86), .05, sub=1)
    p.cyl("Skin", (0, 0, 1.5), .055, .14, seg=8)
    p.ball("Skin", (.01, 0, 1.64), .105, (1, .85, 1.15))
    if hat == "cap":
        p.lathe("Black", (-.01, 0, 1.69), [(.11, 0), (.125, .05), (.11, .08), (0, .09)], "z", 14)
        p.box("Black", .06, .19, -.08, .08, 1.685, 1.7, .005)
    else:
        p.lathe(hat, (0, 0, 1.69), [(.19, 0), (.19, .015), (.11, .025), (.105, .12), (.07, .14), (0, .14)], "z", 16)
    if case:
        p.box("Leather", -.18, .28, .22, .33, .52, .82, .02)
    p.done()


def m_figure0(c):
    figure(c, "CoatNavy", "CoatNavy", "cap", .12)


def m_railwayman(c):  # his right arm is a model of its own, so that it can be raised
    figure(c, "CoatNavy", "CoatNavy", "cap", .06, arms=1)


def m_arm(c):  # hangs down from the shoulder at the origin
    p = Part(c, "Arm")
    p.ball("CoatNavy", (0, 0, 0), .075, sub=2)
    p.tube("CoatNavy", [(0, 0, 0), (.012, 0, -.27), (0, 0, -.52)], .056, 10)
    p.ball("Skin", (0, 0, -.56), .052, sub=2)
    p.done()


def m_flag(c):  # held in the hand at the origin, carrying on in line with the arm
    p = Part(c, "Flag")
    p.tube("Wood", [(0, 0, .1), (0, 0, -.72)], .018, 8)
    cloth = [(.5 * i / 8, .035 * math.sin(i * 1.1)) for i in range(9)]
    o = [(x, y - .006) for x, y in cloth] + [(x, y + .006) for x, y in reversed(cloth)]
    p.prism("FlagGreen", o, -.7, -.3, "z")
    p.done()


def m_figure1(c):
    figure(c, "CoatTan", "CoatGrey", "Leather", .22, True)


def m_figure2(c):
    figure(c, "CoatRed", "CoatGrey", "CoatNavy", .05, False, True)


def m_figure3(c):
    figure(c, "CoatGrey", "CoatGrey", "CoatGrey", .0, True)


def sitting(c, coat, legs, hat, skirt=False):  # the origin is where they sit
    p = Part(c, "Figure")
    for y in (-.085, .085):
        p.tube(coat if skirt else legs, [(-.02, y, .07), (.38, y * 1.1, .09), (.43, y * 1.1, .03), (.42, y * 1.1, -.42)], .1 if skirt else .076, 8)
        p.ball("Black", (.47, y * 1.1, -.47), .07, (1.6, .9, .7), 1)
    p.lathe(coat, (0, 0, 0), [(0, 0), (.17, .0), (.165, .2), (.15, .3)], "z", 14, 80)
    p.ball(coat, (0, 0, .37), .2, (.75, 1.05, 1.45))
    for y in (-.23, .23):
        p.tube(coat, [(0, y * .85, .56), (.05, y * 1.1, .3), (.27, y * .55, .22)], .055, 8)
        p.ball("Skin", (.3, y * .5, .21), .05, sub=1)
    p.cyl("Skin", (0, 0, .64), .055, .14, seg=8)
    p.ball("Skin", (.01, 0, .78), .105, (1, .85, 1.15))
    p.lathe(hat, (0, 0, .83), [(.19, 0), (.19, .015), (.11, .025), (.105, .12), (.07, .14), (0, .14)], "z", 16)
    p.done()


def m_sitting1(c):
    sitting(c, "CoatTan", "CoatGrey", "Leather")


def m_sitting2(c):
    sitting(c, "CoatRed", "CoatGrey", "CoatNavy", True)


def m_sitting3(c):
    sitting(c, "CoatGrey", "CoatGrey", "CoatGrey")


def m_fence(c):  # 4 cm bay of post-and-rail along X
    p = Part(c, "Fence")
    r = random.Random(4)
    for x in (0, 2):
        p.box("WoodGrey", x - .07, x + .07, -.05, .05, -.5, 1.42, .012, Matrix.Rotation(r.gauss(0, .03), 3, "Y"))
    for z in (.45, .82, 1.2):
        p.box("WoodGrey", -.1, 4.1, .05, .09, z - .06, z + .06, .01, Matrix.Rotation(r.gauss(0, .008), 3, "Y"))
    p.done()


def m_crossing(c):  # timber deck for the level crossing; the rails run along X
    p = Part(c, "Deck")
    for a, b in ((-.68, .68), (1.02, 2.3), (-2.3, -1.02)):
        n = max(3, round((b - a) / .27))
        for i in range(n):
            y = a + (b - a) * i / n
            p.box("Wood", -2.1, 2.1, y + .012, y + (b - a) / n - .012, -.3, -.035, .015)
    p.done()


# --- more stock ------------------------------------------------------------

def coupled_rods(c, xs, r, crank, cyl_x, rod, z_cyl, y=1.09, parent=None, tag=""):
    for s, n in ((1, "L"), (-1, "R")):
        q = Part(c, "Coupling" + n + tag, (0, s * y, r), parent)
        for a, b in zip(xs, xs[1:]):
            q.box("Steel", a, b, -.028, .028, -.06, .06, .012)
        for x in xs:
            q.cyl("Steel", (x, 0, 0), .125, .09, "y", seg=20, bevel=.012)
        q.done()
        q = Part(c, "Connecting" + n + tag, (0, s * (y + .11), r), parent)
        q.prism("Steel", [(0, -.09), (rod, -.055), (rod, .055), (0, .09)], -.03, .03, "y", .01)
        q.cyl("Steel", (0, 0, 0), .15, .1, "y", seg=20, bevel=.012)
        q.cyl("Steel", (rod, 0, 0), .1, .1, "y", seg=16, bevel=.012)
        q.done()
        q = Part(c, "Crosshead" + n + tag, (0, s * (y + .03), z_cyl), parent)
        q.box("Steel", -.17, .18, -.09, .09, -.12, .12, .02)
        q.cyl("Steel", (.8, 0, 0), .04, 1.3, "x", seg=12)
        q.done()


def boiler_front(p, x, r, z, stack, dome_x, dome_r):
    p.lathe("SmokeboxBlack", (x, 0, z), [(r * 1.06, 0), (r * 1.06, .03), (r * .88, .05), (r * .7, .1), (r * .4, .15), (0, .17)], "x", 40)
    p.cyl("Steel", (x + .2, 0, z), .07, .1, "x", seg=14, bevel=.02)
    p.tube("Steel", [(x + .23, 0, z), (x + .25, .1, z - .28)], .02)
    b = z + r
    p.lathe("SmokeboxBlack", (x - .65, 0, b), [(.44, -.08), (.36, .08), (.26, .16), (.23, .3), (.25, stack - .15), (.33, stack - .05), (.33, stack + .03), (.22, stack + .05), (.2, stack - .3), (0, stack - .3)], "z", 36, 45)
    p.lathe("Brass", (dome_x, 0, b), [(dome_r * 1.4, -.05), (dome_r * 1.1, .08), (dome_r, .2), (dome_r, .36), (dome_r * .85, .5), (dome_r * .5, .6), (0, .64)], "z", 36, 60)


def headlamp(p, x, z, d):
    p.box("Black", x - .05, x + .05, -.06, .06, z - .12, z + .06, .01)
    p.cyl("LampBody", (x, 0, z + .26), .17, .4, seg=18, bevel=.025)
    p.cyl("LampBody", (x, 0, z + .5), .09, .12, seg=14, bevel=.015)
    p.lathe("Brass", (x + d * .15, 0, z + .26), [(.10, 0), (.145, 0), (.145, d * .055), (.12, d * .06), (.10, d * .03)], "x", 24)


def whistle_pair(p, x, z):
    p.cyl("Brass", (x, 0, z), .055, .7, "y", seg=14, bevel=.012)
    for y in (.28, -.28):
        p.lathe("Brass", (x, y, z), [(.045, 0), (.045, .12), (.13, .2), (.135, .25), (.04, .26), (.04, .33)], "z", 24)
        p.lathe("Brass", (x, y, z), [(.09, .32), (.135, .32), (.135, .62), (.1, .68), (.04, .7), (.05, .76), (0, .78)], "z", 24, 50)


def plate(p, x, z, y):
    for s in (-1, 1):
        p.box("Brass", x - .55, x + .55, s * y - .025, s * y + .025, z - .17, z + .17, .012)
        p.box("PlateRed", x - .51, x + .51, s * y - .032, s * y + .032, z - .135, z + .135, .004)


def cab(p, x0, x1, w, z0, z1, roof_rise=.36):
    for s in (-1, 1):
        a, b = sorted((s * (w - .05), s * w))
        p.box("Paint", x0, x1, a, b, z0, z0 + 1.0, .008)
        p.box("Paint", x0, x0 + .4, a, b, z0 + .95, z1, .008)
        p.box("Paint", x1 - .35, x1, a, b, z0 + .95, z1, .008)
        p.box("Paint", x0, x1, a, b, z1 - .16, z1, .008)
        for x in (x0 + .4, x1 - .35):
            p.tube("Steel", [(x, s * (w + .08), z0 + .15), (x, s * (w + .08), z0 + 1.4)], .02)
        for e, f in ((x0 + .1, x1 - .1),):
            for z in (z0 + .1, z0 + .86):
                p.box("Lining", e, f, s * w - .004, s * w + .006, z, z + .025, 0)
    p.box("Paint", x1 - .05, x1, -w + .02, w - .02, z0, z1, .008)
    p.prism("Paint", under_roof(w - .02, w + .12, z1, roof_rise, z1 - .05), x1 - .05, x1)
    p.prism("RoofBlack", arch(w + .12, z1, roof_rise, .045), x0 - .15, x1 + .15, sharp=30)
    for s in (-1, 1):
        p.lathe("Brass", (x1, s * w * .62, z1 - .5), [(.19, -.03), (.23, -.03), (.23, .03), (.19, .03), (.19, -.03)], "x", 22)
        p.cyl("Glass", (x1 + .01, s * w * .62, z1 - .5), .19, .012, "x", seg=22)


def m_saddle(c):  # a contractor's 0-6-0 saddle tank
    p = Part(c, "Body")
    xs, r = (-1.7, 0, 1.7), .70
    for y in (-.56, .56):
        p.box("Black", -3.6, 3.7, y - .04, y + .04, .6, 1.5, .01)
    p.box("Black", -3.75, 3.8, -1.35, 1.35, 1.5, 1.6, .012)
    for s in (-1, 1):
        p.box("Red", -3.75, 3.8, s * 1.35 - .03, s * 1.35 + .03, 1.36, 1.62, .01)
    buffers(p, 3.8, 1, 1.25)
    buffers(p, -3.75, -1, 1.25)
    z = 2.55
    p.cyl("SmokeboxBlack", (2.75, 0, z), .74, 1.3, "x", seg=48, bevel=.02)
    p.cyl("Paint", (.2, 0, z), .68, 4.0, "x", seg=48)
    # the saddle: a thick arch of tank over the boiler
    pts = [(1.12 * math.cos(a), z + .12 + 1.02 * math.sin(a)) for a in span(-.25, PI + .25, .12)]
    p.prism("Paint", pts + [(-1.0, z - .3), (1.0, z - .3)][::1], -1.35, 2.1, "x", .04)
    for x in (-1.2, .35, 1.95):
        ring = [(1.135 * math.cos(a), z + .12 + 1.035 * math.sin(a)) for a in span(-.2, PI + .2, .12)]
        p.tube("Lining", [(x, y, q) for y, q in ring], .025, 6)
    p.lathe("Paint", (1.2, 0, z + 1.1), [(.24, 0), (.24, .1), (.2, .15), (0, .15)], "z", 24)
    boiler_front(p, 3.4, .72, z, 1.25, -1.05, .27)
    p.box("Black", 2.2, 3.3, -.6, .6, 1.55, 2.1, .03)
    cab(p, -3.35, -1.4, 1.2, 1.6, 3.85)
    p.box("Paint", -3.75, -3.3, -1.2, 1.2, 1.6, 2.75, .02)
    p.box("CoalHeap", -3.68, -3.36, -1.1, 1.1, 2.6, 2.85, .05)
    plate(p, .4, 2.62, 1.14)
    whistle_pair(p, -1.62 + .5, 3.72)
    headlamp(p, 3.05, 3.2, 1)
    headlamp(p, -3.72, 2.72, -1)
    for s in (-1, 1):
        p.cyl("Paint", (2.75, s * 1.1, .95), .34, 1.1, "x", seg=28, bevel=.02)
        for x in (2.17, 3.33):
            p.cyl("Steel", (x, s * 1.1, .95), .28, .05, "x", seg=24, bevel=.012)
        for q in (.82, 1.08):
            p.box("Steel", .95, 2.2, s * 1.12 - .04, s * 1.12 + .04, q - .025, q + .025, .008)
        p.box("Black", .9, 1.0, s * .6, s * 1.2, .8, 1.5, .01)
        p.box("Black", -2.9, -2.3, s * 1.2 - .14, s * 1.2 + .14, .75, .8, .01)
    p.done()
    for i, x in enumerate(xs):
        wheelset(c, f"Drv{i}", x, r, 10, "WheelPaint", .27, axle=.11)
    coupled_rods(c, xs, r, .27, 2.75, 1.75, .95)


def m_express(c):  # a 4-4-0 express engine; its tender is a separate vehicle
    p = Part(c, "Body")
    r, xs = 1.02, (-2.1, .55)
    for y in (-.56, .56):
        p.box("Black", -3.6, 5.5, y - .04, y + .04, .85, 1.85, .01)
    p.box("Black", -3.75, 5.5, -1.38, 1.38, 1.95, 2.04, .012)
    for s in (-1, 1):
        p.box("Black", -3.75, 5.5, s * 1.38 - .03, s * 1.38 + .03, 1.8, 2.06, .01)
        for x in xs:  # splashers over the driving wheels
            o = [(x + 1.16 * math.cos(a), r + 1.16 * math.sin(a)) for a in span(math.asin((2.04 - r) / 1.16), PI - math.asin((2.04 - r) / 1.16), .12)]
            p.prism("Paint", o, s * .72, s * 1.12, "y", .01)
            p.tube("Brass", [(a, s * 1.13, b) for a, b in o], .028, 6)
    buffers(p, 5.5, 1, 1.3)
    z = 3.2
    p.cyl("Paint", (1.5, 0, z), .84, 4.8, "x", seg=56)
    p.box("Paint", -2.0, -.75, -.86, .86, 2.05, 3.98, .14, seg=4)
    p.cyl("SmokeboxBlack", (4.4, 0, z), .88, 1.2, "x", seg=56, bevel=.02)
    for x in (-.7, .5, 1.7, 2.9, 3.78):
        p.lathe("Lining", (x, 0, z), [(.84, -.05), (.856, -.05), (.856, .05), (.84, .05)], "x", 56)
        p.lathe("Black", (x, 0, z), [(.85, -.026), (.86, -.026), (.86, .026), (.85, .026)], "x", 56)
    boiler_front(p, 5.0, .86, z, .95, 1.5, .36)
    p.prism("SmokeboxBlack", [(-.7, 2.04), (.7, 2.04), (.6, 2.55), (-.6, 2.55)], 3.85, 4.95, "x", .02)
    cab(p, -3.7, -2.0, 1.3, 2.04, 4.1, .4)
    p.lathe("Brass", (-1.35, 0, 3.95), [(.26, 0), (.26, .05), (.19, .08), (.18, .3), (.2, .34), (0, .34)], "z", 26)
    whistle_pair(p, -1.8, 4.05)
    plate(p, -2.85, 2.6, 1.31)
    headlamp(p, 4.75, 4.06, 1)
    for s in (-1, 1):
        p.tube("Steel", [(-1.9, s * .92, 3.6), (4.9, s * .95, 3.6)], .022)
        p.cyl("Black", (4.2, s * .98, 1.3), .4, 1.3, "x", seg=30, bevel=.02)
        for x in (3.52, 4.88):
            p.cyl("Steel", (x, s * .98, 1.3), .33, .05, "x", seg=26, bevel=.012)
        for q in (1.16, 1.44):
            p.box("Steel", 2.0, 3.5, s * 1.12 - .04, s * 1.12 + .04, q - .025, q + .025, .008)
        p.box("Black", 1.95, 2.05, s * .6, s * 1.2, 1.1, 1.95, .01)
        p.cyl("LampBody", (5.42, s * .8, 2.2), .12, .28, seg=14, bevel=.02)
    p.done()
    for i, x in enumerate(xs):
        wheelset(c, f"Drv{i}", x, r, 18, "WheelPaint", .33, axle=.12)
    for i, x in enumerate((3.35, 4.95)):
        wheelset(c, f"Pony{i}", x, .48, 9, "WheelPaint")
    coupled_rods(c, xs, r, .33, 4.2, 2.35, 1.3)


def m_tender(c):
    p = Part(c, "Body")
    p.box("Black", -3.2, 3.2, -1.35, 1.35, 1.55, 1.7, .012)
    buffers(p, -3.2, -1, 1.3)
    for s in (-1, 1):
        a, b = sorted((s * 1.3, s * 1.36))
        p.box("Paint", -3.1, 3.0, a, b, 1.7, 3.25, .02)
        p.prism("Paint", [(1.28, 3.2), (1.34, 3.2), (1.5, 3.5), (1.44, 3.5)] if s > 0 else [(-1.28, 3.2), (-1.34, 3.2), (-1.5, 3.5), (-1.44, 3.5)], -3.1, 3.0)
        for x0, x1, z0, z1 in ((-2.9, 2.8, 1.85, 1.88), (-2.9, 2.8, 3.02, 3.05), (-2.9, -2.87, 1.85, 3.05), (2.77, 2.8, 1.85, 3.05)):
            p.box("Lining", x0, x1, s * 1.36 - .003, s * 1.36 + .004, z0, z1, 0)
        p.box("Black", -2.8, 2.8, s * 1.12 - .05, s * 1.12 + .05, .6, 1.55, .012)
        for x in (-2.0, 0, 2.0):
            p.box("Black", x - .17, x + .17, s * 1.2 - .1, s * 1.2 + .08, .4, .78, .03)
            for k in range(4):
                p.box("Black", x - .55 + k * .1, x + .55 - k * .1, s * 1.2 - .05, s * 1.2 + .05, .98 - k * .04, 1.015 - k * .04, .004)
    p.box("Paint", -3.15, -3.08, -1.33, 1.33, 1.7, 3.25, .012)
    p.box("Paint", 2.95, 3.0, -1.3, 1.3, 1.7, 2.6, .012)
    p.box("CoalHeap", -2.2, 2.9, -1.28, 1.28, 1.75, 3.05, .1)
    p.box("Paint", -3.1, -2.2, -1.3, 1.3, 1.7, 3.2, .02)
    p.lathe("Paint", (-2.65, 0, 3.2), [(.3, 0), (.3, .08), (.26, .13), (0, .13)], "z", 24)
    r = random.Random(17)
    for i in range(230):
        x, y = r.uniform(-2.05, 2.75), r.uniform(-1.15, 1.15)
        p.ball("Coal", (x, y, 3.08 + .5 * (1 - (y / 1.35) ** 2) * (1 - ((x - .2) / 3.2) ** 2) + r.uniform(-.05, .05)), r.uniform(.08, .16), (1, r.uniform(.6, 1), r.uniform(.6, .9)), 1, .3, i)
    headlamp(p, -3.2, 3.3, -1)
    p.done()
    for i, x in enumerate((-2.0, 0, 2.0)):
        wheelset(c, f"Axle{i}", x, .56, 10, "WheelPaint")


# --- a freelance 2-6-6-6 in the manner of the big coal haulers of the Alleghenies ---
# Two sets of driving wheels and a six-wheeled truck, each finding its own way round a curve under
# one long boiler. X positions here are repeated in scripts/vehicle.gd as "units".

GIANT = (5.3, -2.4, -7.4)


def driving_unit(c, name, at, tag, lead):
    r, xs, z = .88, (-2.0, 0.0, 2.0), 1.2
    p = Part(c, name, (at, 0, 0))
    front = 5.85 if lead else 4.55
    for y in (-.54, .54):
        p.box("Black", -2.95, front, y - .05, y + .05, .62, 1.72, .012)
        for x in xs:  # springs and hangers show between the wheels
            for k in range(4):
                p.box("Black", x - .5 + k * .09, x + .5 - k * .09, y - .07, y + .07, 1.8 - k * .04, 1.835 - k * .04, .004)
    p.box("Black", -2.9, 4.4, -.5, .5, 1.5, 1.66, .01)
    for s in (-1, 1):
        # cylinder and piston valve in one great casting, with covers and studs
        p.cyl("Black", (3.85, s * 1.0, z), .45, 1.36, "x", seg=36, bevel=.03)
        p.cyl("Black", (3.85, s * .98, 1.86), .27, 1.6, "x", seg=28, bevel=.03)
        p.box("Black", 3.3, 4.4, *sorted((s * .5, s * 1.18)), 1.25, 1.85, .06)
        for x, d in ((3.15, -1), (4.55, 1)):
            p.cyl("Steel", (x, s * 1.0, z), .36, .05, "x", seg=30, bevel=.015)
            p.rivets("Steel", [(x + d * .02, s * 1.0 + .41 * math.cos(a), z + .41 * math.sin(a)) for a in span(0, TAU, .5)[:-1]], (d, 0, 0), .028)
            p.cyl("Steel", (x + d * .1, s * .98, 1.86), .19, .05, "x", seg=24, bevel=.012)
        for q in (z - .17, z + .17):  # slide bars
            p.box("Steel", 1.9, 3.2, s * 1.12 - .045, s * 1.12 + .045, q - .028, q + .028, .008)
        p.box("Black", 1.82, 1.94, *sorted((s * .55, s * 1.24)), .95, 1.95, .015)
        # outside valve gear: link, radius rod and combination lever, hung from the frame
        p.box("Steel", 1.1, 1.22, *sorted((s * 1.3, s * 1.36)), 1.35, 2.0, .02)
        p.tube("Steel", [(1.16, s * 1.33, 1.72), (2.95, s * 1.2, 1.86)], .028, 8)
        p.tube("Steel", [(2.62, s * 1.27, 1.9), (2.55, s * 1.27, 1.05)], .026, 8)
        p.box("Black", .9, 1.45, *sorted((s * .56, s * 1.36)), 1.98, 2.06, .01)
        # brake shoes and sand pipes
        for x in (-1.0, 1.0):
            p.box("Black", x - .06, x + .06, s * RAILC - .1, s * RAILC + .1, .5, 1.1, .02)
    if lead:
        # pilot beam, deck, steps and the sloping bars of the pilot
        p.box("Black", 5.75, 6.0, -1.36, 1.36, .85, 1.5, .02)
        p.box("Black", 4.5, 5.95, -1.2, 1.2, 1.66, 1.74, .012)
        p.box("Black", 4.75, 5.55, -.95, .95, 1.74, 2.1, .05)
        for y in span(-1.05, 1.05, .15):
            p.tube("Black", [(6.0, y, .92), (6.42 - .1 * abs(y), y * .92, .2)], .03, 6)
        p.tube("Black", [(6.3, -1.0, .2), (6.44, 0, .2), (6.3, 1.0, .2)], .045, 8)
        p.box("Iron", 5.95, 6.42, -.14, .14, 1.02, 1.3, .03)  # knuckle coupler
        p.box("Iron", 6.3, 6.5, -.2, .1, .98, 1.34, .05)
        for s in (-1, 1):
            for q in (.45, .8, 1.15):
                p.box("Black", 5.5, 5.8, *sorted((s * 1.15, s * 1.4)), q, q + .04, .008)
            p.tube("Steel", [(5.9, s * 1.25, 1.5), (5.9, s * 1.25, 2.35), (4.7, s * 1.1, 2.55)], .022)
    o = p.done()
    for i, x in enumerate(xs):
        wheelset(c, f"Drv{tag or 1}{i}", x, r, 16, "WheelPaint", .33, parent=o, axle=.12)
    if lead:
        wheelset(c, "Pony0", 5.12, .45, 9, "WheelPaint", parent=o)
    coupled_rods(c, xs, r, .33, 3.85, 2.35, z, parent=o, tag=tag)


def m_allegheny(c):
    p = Part(c, "Body")
    z, R = 3.42, 1.16
    p.cyl("Paint", (1.55, 0, z), R, 10.3, "x", seg=64)
    p.cyl("SmokeboxBlack", (8.35, 0, z), R + .035, 3.3, "x", seg=64, bevel=.025)
    for x in span(-3.2, 6.4, 1.2):  # clothing bands
        p.lathe("SmokeboxBlack", (x, 0, z), [(R - .01, -.045), (R + .014, -.045), (R + .014, .045), (R - .01, .045)], "x", 64)
    for x in (6.85, 8.3, 9.85):
        p.rivets("SmokeboxBlack", [(x, (R + .035) * math.cos(a), z + (R + .035) * math.sin(a)) for a in span(0, TAU, .16)[:-1]], (0, 0, 1), .02)
    # the firebox, as wide as the rails allow, over the trailing truck
    top = [(1.36 * math.cos(a), 3.2 + 1.42 * math.sin(a)) for a in span(0, PI, .12)]
    p.prism("Paint", [(1.36, 1.75)] + top + [(-1.36, 1.75)], -8.5, -3.5, "x", .03)
    for x in span(-8.2, -3.8, 1.1):
        p.prism("SmokeboxBlack", [(y * 1.008, 3.2 + (q - 3.2) * 1.008) for y, q in top] + [(-1.33, 3.2), (1.33, 3.2)], x - .04, x + .04)
    p.box("Black", -8.4, -3.6, -1.2, 1.2, 1.3, 1.8, .06)  # ashpan
    for s in (-1, 1):
        p.rivets("Black", [(x, s * 1.36, q) for x in span(-8.2, -3.8, .4) for q in (1.95, 2.35, 2.75)], (0, s, 0), .03)
        # running boards, stepped down towards the front, with their edges and rails
        for a, b, h in ((-3.5, 4.2, 2.62), (4.2, 10.0, 2.45)):
            p.box("Black", a, b, *sorted((s * 1.0, s * 1.46)), h, h + .05, .008)
            p.box("Black", a, b, *sorted((s * 1.42, s * 1.46)), h - .1, h + .06, .006)
            for x in span(a + .3, b - .3, 1.4):
                p.box("Black", x - .025, x + .025, *sorted((s * .95, s * 1.42)), h - .16, h, .006)
        p.tube("Steel", [(-3.4, s * 1.06, 4.0), (9.9, s * 1.06, 4.0)], .024)
        for x in span(-3.0, 9.6, 1.4):
            p.cyl("Steel", (x, s * 1.02, 4.0), .035, .14, "y", seg=8)
        # air reservoirs, coolers and the pipes that run everywhere on such an engine
        p.cyl("Black", (-1.9, s * 1.2, 2.3), .22, 2.6, "x", seg=22, bevel=.06)
        p.cyl("Black", (6.2, s * 1.18, 2.2), .2, 2.2, "x", seg=22, bevel=.06)
        for k, (q, y) in enumerate(((2.86, 1.12), (2.97, 1.16), (3.08, 1.18))):
            p.tube("SmokeboxBlack", [(-3.4 + k * .5, s * y, q), (3.2 + k * .8, s * y, q), (3.5 + k * .8, s * (y + .02), q - .2), (9.0 - k * .5, s * y, q - .2)], .03, 6)
        p.tube("SmokeboxBlack", [(8.9, s * 1.15, 3.2), (9.0, s * 1.22, 2.7), (9.1, s * 1.05, 2.15)], .15, 12)  # steam to the front cylinders
        p.tube("SmokeboxBlack", [(1.6, s * 1.1, 3.0), (1.55, s * 1.2, 2.5), (1.45, s * 1.0, 2.1)], .15, 12)
        p.tube("Steel", [(-3.9, s * 1.3, 4.1), (-3.0, s * .95, 4.35), (2.0, s * .8, 4.42)], .028, 6)
        p.box("Black", -7.6, -6.2, *sorted((s * 1.3, s * 1.5)), 1.9, 2.5, .05)  # injector and stoker gear
        p.tube("Black", [(-6.2, s * 1.42, 2.2), (-4.4, s * 1.42, 2.2), (-3.4, s * 1.3, 2.5)], .06, 8)
    # along the top: a long sandbox, the steam dome, turret and stack
    for a, b in ((-.1, 1.9), (3.4, 5.4)):
        p.box("Paint", a, b, -.5, .5, 4.35, 4.93, .2, seg=5)
        for x in span(a + .45, b - .45, .55):
            p.cyl("Paint", (x, 0, 4.94), .13, .05, seg=18, bevel=.012)
    p.lathe("Paint", (2.65, 0, 4.5), [(.62, -.1), (.52, .05), (.47, .2), (.45, .32), (.34, .43), (0, .46)], "z", 40, 60)
    p.box("Black", -4.6, -3.7, -.35, .35, 4.55, 4.85, .08)
    p.lathe("SmokeboxBlack", (8.35, 0, 4.5), [(.62, -.1), (.52, .04), (.46, .14), (.45, .42), (.5, .46), (.5, .52), (.38, .54), (.36, .2), (0, .2)], "z", 44, 45)
    for x, y in ((-2.2, .3), (-2.2, -.3), (-2.6, 0)):  # safety valves
        p.lathe("Brass", (x, y, 4.52), [(.09, 0), (.09, .1), (.06, .12), (.07, .28), (0, .3)], "z", 16)
    p.lathe("Brass", (-3.2, .62, 4.35), [(.05, 0), (.05, .15), (.12, .18), (.12, .5), (.09, .55), (0, .57)], "z", 20, 50)  # a deep chime whistle
    # the front: door, two air pumps behind their shields, bell and lamp
    x = 10.02
    p.lathe("SmokeboxBlack", (x, 0, z), [(R + .03, 0), (R, .05), (R * .72, .07), (R * .68, .12), (R * .3, .19), (0, .2)], "x", 48)
    p.rivets("Steel", [(x + .05, (R * .86) * math.cos(a), z + R * .86 * math.sin(a)) for a in span(0, TAU, .3)[:-1]], (1, 0, 0), .035)
    for s in (-1, 1):
        for q, h, rad in ((3.55, .62, .2), (2.9, .6, .23)):
            p.cyl("Black", (x + .32, s * .55, q), rad, h, seg=22, bevel=.03)
            for k in range(5):
                p.cyl("Black", (x + .32, s * .55, q - h * .36 + k * h * .18), rad + .035, .03, seg=22)
        shield = [(x + .32 + .33 * math.cos(a), s * .55 + .33 * math.sin(a)) for a in span(-1.15, 1.15, .2)]
        t = bmesh.new()
        rows = [[t.verts.new((a, b, q)) for a, b in shield] for q in (2.55, 3.2)]
        for i in range(len(shield) - 1):
            t.faces.new((rows[0][i], rows[0][i + 1], rows[1][i + 1], rows[1][i]))
        bmesh.ops.solidify(t, geom=t.faces[:], thickness=.03)
        p.take(t, "SmokeboxBlack", True, True)
        p.tube("Steel", [(x + .1, s * .95, 2.6), (x + .12, s * 1.0, 3.4), (x + .08, s * .7, 4.05), (x + .08, 0, 4.2)], .022)
    p.box("Black", x - .1, x + .3, -.2, .2, 4.3, 4.36, .01)
    for y in (-.2, .2):
        p.box("Black", x + .02, x + .14, y - .02, y + .02, 4.36, 4.72, .006)
    p.lathe("Brass", (x + .08, 0, 4.36), [(.2, .03), (.19, .06), (.13, .16), (.11, .28), (.06, .33), (0, .34)], "z", 24, 60)
    p.box("Black", x - .05, x + .62, -.24, .24, 2.28, 2.36, .01)
    p.cyl("LampBody", (x + .42, 0, 2.56), .21, .38, "x", seg=26, bevel=.02)
    p.lathe("Steel", (x + .6, 0, 2.56), [(.13, 0), (.215, 0), (.215, .05), (.16, .06), (.13, .03)], "x", 28)
    cab(p, -10.45, -8.45, 1.42, 1.95, 4.15, .5)
    p.box("Black", -10.6, -8.45, -1.36, 1.36, 1.8, 1.95, .012)
    plate(p, -9.45, 2.5, 1.43)
    for s in (-1, 1):
        for q in (.7, 1.1, 1.5):
            p.box("Black", -10.4, -9.95, *sorted((s * 1.1, s * 1.42)), q, q + .04, .008)
        p.box("Black", -10.42, -10.38, *sorted((s * 1.1, s * 1.42)), .7, 1.9, .008)
    p.done()
    driving_unit(c, "Bogie0", GIANT[0], "", True)
    driving_unit(c, "Bogie1", GIANT[1], "2", False)
    p = Part(c, "Bogie2", (GIANT[2], 0, 0))
    truck_frame(p, (-1.2, 0, 1.2))
    o = p.done()
    for i, x in enumerate((-1.2, 0, 1.2)):
        wheelset(c, f"Axle2{i}", x, .53, 10, "WheelPaint", parent=o)


def truck_frame(p, xs):
    """A cast outside frame with an axlebox over each journal and springs between."""
    a, b = min(xs) - .55, max(xs) + .55
    for s in (-1, 1):
        y = s * 1.15
        o = [(a, .62), (a + .2, .98), (b - .2, .98), (b, .62), (b - .15, .55)]
        for x in reversed(xs):
            o += [(x + .3, .62), (x + .22, .78), (x - .22, .78), (x - .3, .62)]
        o += [(a + .15, .55)]
        p.prism("Black", o, y - .06, y + .06, "y", .008)
        for x in xs:
            p.box("Black", x - .17, x + .17, y - .1, y + s * .02 + .12, .36, .74, .03)
            p.cyl("Steel", (x, y + s * .13, .53), .07, .03, "y", seg=14)
        for x, w in zip(xs, xs[1:]):
            for k in range(4):
                p.box("Black", (x + w) / 2 - .4 + k * .07, (x + w) / 2 + .4 - k * .07, y + s * .02 - .05, y + s * .02 + .07, .92 - k * .035, .95 - k * .035, .004)
    p.box("Black", -.3, .3, -1.1, 1.1, .75, 1.1, .03)


def m_long_tender(c):
    L = 5.55
    p = Part(c, "Body")
    p.box("Black", -L, L, -1.3, 1.3, 1.2, 1.5, .02)
    side = [(1.38, 1.5), (1.4, 3.4), (1.33, 3.68), (1.12, 3.86), (-1.12, 3.86), (-1.33, 3.68), (-1.4, 3.4), (-1.38, 1.5)]
    p.prism("Paint", side, -L + .05, .4, "x", .03)                      # the water tank
    p.box("Paint", .3, L - .1, -1.36, 1.36, 1.5, 2.3, .02)
    for s in (-1, 1):
        a, b = sorted((s * 1.32, s * 1.4))
        p.box("Paint", .3, L - .1, a, b, 1.5, 3.95, .02)                 # and the bunker sides
        p.box("Black", -L + .1, L - .15, s * 1.4 - .006, s * 1.4 + .012, 1.56, 1.62, 0)
        for x in span(-L + .5, L - .5, .9):
            p.rivets("Paint", [(x, s * 1.395, q) for q in span(1.75, 3.3, .22)], (0, s, 0), .018)
        for x0, x1, z0, z1 in ((-5.2, 5.1, 1.82, 1.85), (-5.2, 5.1, 3.22, 3.25), (-5.2, -5.17, 1.82, 3.25), (5.07, 5.1, 1.82, 3.25)):
            p.box("Lining", x0, x1, s * 1.4 - .003, s * 1.4 + .016, z0, z1, 0)
        p.tube("Steel", [(-L + .02, s * 1.2, 1.7), (-L - .06, s * 1.2, 1.8), (-L - .06, s * 1.2, 3.7), (-L + .02, s * 1.2, 3.8)], .022)
        for q in (.5, .85, 1.2):
            for x in (-L + .1, L - .5):
                p.box("Black", x, x + .4, *sorted((s * 1.1, s * 1.4)), q, q + .04, .008)
    p.box("Paint", L - .2, L - .1, -1.36, 1.36, 1.5, 3.3, .02)
    p.box("Paint", .3, .42, -1.36, 1.36, 1.5, 3.95, .02)
    p.box("CoalHeap", .4, L - .2, -1.3, 1.3, 2.2, 3.75, .1)
    r = random.Random(23)
    for i in range(300):
        x, y = r.uniform(.6, L - .4), r.uniform(-1.2, 1.2)
        p.ball("Coal", (x, y, 3.78 + .45 * (1 - (y / 1.4) ** 2) * (1 - ((x - 2.9) / 2.9) ** 2) + r.uniform(-.05, .05)), r.uniform(.08, .16), (1, r.uniform(.6, 1), r.uniform(.6, .9)), 1, .3, i)
    for x in (-4.4, -3.1):
        p.box("Paint", x - .45, x + .45, -.4, .4, 3.84, 3.98, .04)       # water hatches
        p.box("Black", x - .06, x + .06, -.42, .42, 3.97, 4.01, .01)
    p.box("Black", -L - .1, -L + .05, -1.35, 1.35, .9, 1.5, .02)
    p.box("Iron", -L - .3, -L, -.14, .14, 1.02, 1.3, .03)
    headlamp(p, -L - .02, 3.95, -1)
    p.done()
    for i, (at, xs) in enumerate(((3.0, (-1.2, 0, 1.2)), (-3.0, (-1.8, -.6, .6, 1.8)))):
        b = Part(c, f"Bogie{i}", (at, 0, 0))
        truck_frame(b, xs)
        o = b.done()
        for j, x in enumerate(xs):
            wheelset(c, f"Axle{i}{j}", x, .53, 0, "Wheel", parent=o, disc=True)


def m_tank_wagon(c):
    L = 3.35
    p = Part(c, "Body")
    underframe(p, L)
    p.cyl("TankPaint", (0, 0, 2.45), 1.05, 5.9, "x", seg=48, bevel=.16)
    for x in (-2.2, 0, 2.2):
        p.lathe("Iron", (x, 0, 2.45), [(1.05, -.06), (1.075, -.06), (1.075, .06), (1.05, .06)], "x", 48)
        p.box("WoodGrey", x - .2, x + .2, -1.0, 1.0, 1.34, 1.75, .03)
    p.lathe("Steel", (0, 0, 3.45), [(.4, 0), (.4, .22), (.3, .3), (.1, .34), (0, .34)], "z", 28)
    for s in (-1, 1):
        for x in (-.45, -.15):
            p.tube("Steel", [(x + .3, s * 1.0, 1.5), (x + .3, s * 1.1, 2.4), (x + .3, s * .7, 3.3), (x + .3, s * .3, 3.55)], .02)
        for q in span(1.6, 3.2, .3):
            y = 1.1 if q < 2.6 else 1.1 - (q - 2.6) * .55
            p.tube("Steel", [(-.15, s * y, q), (.15, s * y, q)], .015, 6)
        p.tube("Iron", [(-2.9, s * .5, 1.5), (0, s * .95, 2.9), (2.9, s * .5, 1.5)], .025)
    p.done()
    for i, x in enumerate((-1.85, 1.85)):
        wheelset(c, f"Axle{i}", x, .53, 8, "Wheel")


def m_brake_van(c):
    L = 3.7
    p = Part(c, "Body")
    underframe(p, L)
    p.box("WoodGrey", -L, L, -1.4, 1.4, 1.34, 1.44, .008)
    p.box("BrakeGrey", -2.2, 2.2, -1.3, 1.3, 1.44, 3.7, .01)
    for s in (-1, 1):
        planks(p, "BrakeGrey", -2.25, 2.25, *sorted((s * 1.3, s * 1.38)), 1.44, 3.72, 10, 60 + s)
        planks(p, "BrakeGrey", *sorted((s * 2.17, s * 2.25)), -1.3, 1.3, 1.44, 3.72, 10, 64 + s)
        for x in (-2.2, -.75, .75, 2.2):
            p.box("BrakeGrey", x - .06, x + .06, *sorted((s * 1.37, s * 1.45)), 1.44, 3.72, .012)
        for x in (-1.45, 1.45):
            p.box("Interior", x - .32, x + .32, *sorted((s * 1.36, s * 1.385)), 2.7, 3.3, 0)
            p.box("Glass", x - .32, x + .32, s * 1.392, s * 1.397, 2.7, 3.3, 0)
        planks(p, "BrakeGrey", *sorted((s * (L - .08), s * L)), -1.38, 1.38, 1.44, 2.5, 5, 70 + s)
        for y in (-1.38, 1.38):
            planks(p, "BrakeGrey", *sorted((s * 3.05, s * L)), y - .03, y + .03, 1.44, 2.5, 5, 74 + s)
            p.box("BrakeGrey", *sorted((s * (L - .1), s * L)), y - .06, y + .06, 1.44, 3.75, .012)
            p.tube("White", [(s * 2.35, y, 1.6), (s * 2.35, y, 3.4)], .025)
            p.tube("White", [(s * 3.0, y, 1.6), (s * 3.0, y, 3.4)], .025)
        p.cyl("LampBody", (s * (L + .08), .9, 3.0), .12, .28, seg=12, bevel=.02)
        p.cyl("LampRed", (s * (L + .21), .9, 3.0), .08, .03, "x", seg=14)
    p.prism("RoofGrey", arch(1.52, 3.7, .38, .05, 24), -L - .1, L + .1, sharp=30)
    p.cyl("Black", (.6, .5, 4.4), .09, .7, seg=12)
    p.done()
    for i, x in enumerate((-1.85, 1.85)):
        wheelset(c, f"Axle{i}", x, .53, 8, "Wheel")


# --- lineside industry; the loading side faces -Y, origin at its edge -------

def m_halt(c):
    p = Part(c, "Platform")
    H = 1.75
    p.box("Stone", -12, 12, .12, .5, -.8, H - .08, .02)
    planks(p, "Wood", -12, 12, 0, .1, H - .4, H - .02, 1, 3)
    for i, y in enumerate(span(.02, 4.8, .3)[:-1]):
        p.box("Wood", -12, 12, y + .01, y + .29, H - .1, H - (.0 if i else -.004), .012)
    p.box("White", -12, 12, .04, .16, H, H + .006, 0)
    for x in span(-11.5, 11.5, 2.3):
        for y in (1.6, 4.4):
            p.box("WoodGrey", x - .12, x + .12, y - .12, y + .12, -.8, H - .1, .012)
    for x in span(-12, 12, 2.0):
        p.box("White", x - .05, x + .05, 4.7, 4.8, H, H + 1.0, .008)
    for z in (.45, .92):
        p.box("White", -12, 12, 4.72, 4.78, H + z, H + z + .08, .008)
    # a little timber shelter
    p.box("Cream", -2.4, 2.4, 4.3, 4.4, H, H + 2.3, .01)
    for x in (-2.4, 2.34):
        p.box("Cream", x, x + .06, 2.9, 4.4, H, H + 2.3, .01)
    p.box("White", -2.45, 2.45, 2.85, 2.95, H + 2.1, H + 2.32, .012)
    p.prism("Slate", [(2.6, H + 2.3), (4.6, H + 2.75), (4.6, H + 2.85), (2.6, H + 2.4)], -2.7, 2.7)
    p.box("Wood", -2.1, 2.1, 3.9, 4.25, H + .42, H + .47, .01)
    p.done()


def m_colliery(c):
    p = Part(c, "Pit")
    # headgear with its winding wheels
    for x in (-5.4, -3.0):
        for y0, y1 in ((3.0, 4.0), (6.4, 5.2)):
            p.tube("Iron", [(x, y0, -.6), (x * .5 - 2.1, y1, 11.0)], .14, 8)
    for z in (2.6, 5.4, 8.2):
        k = z / 11.0
        a, b = -5.4 * (1 - k * .11), -3.0 * (1 + k * .16)
        for y in (3.0 + k, 6.4 - 1.2 * k):
            p.tube("Iron", [(a, y, z), (b, y, z)], .07, 6)
        for x in (a, b):
            p.tube("Iron", [(x, 3.0 + k, z), (x, 6.4 - 1.2 * k, z)], .07, 6)
    p.box("Iron", -5.2, -3.2, 3.7, 5.5, 10.9, 11.1, .03)
    for x in (-4.7, -3.7):
        p.tube("Iron", [(x, 4.6 + 1.1 * math.cos(a), 12.1 + 1.1 * math.sin(a)) for a in span(0, TAU, .2)], .07, 6)
        for a in span(0, PI, PI / 5)[:-1]:
            p.tube("Iron", [(x, 4.6 + 1.1 * math.cos(a), 12.1 + 1.1 * math.sin(a)), (x, 4.6 - 1.1 * math.cos(a), 12.1 - 1.1 * math.sin(a))], .03, 5)
    p.box("Brick", -6.2, -2.2, 2.6, 6.8, -.6, 2.4, .02)
    # screens over the wagons
    p.box("WoodGrey", -1.8, 5.8, .6, 5.6, 4.0, 7.2, .02)
    for y in (.58, 5.6):
        for x in span(-1.7, 5.7, .5):
            p.box("WoodGrey", x - .04, x + .04, y - .03, y + .03, 4.0, 7.2, .006)
    slates(p, -1.8, 5.8, 3.1, 2.5, 7.2, 1.7, .3, "RoofGrey")
    for x in (-1.7, .8, 3.3, 5.7):
        for y in (.8, 5.4):
            p.box("Iron", x - .14, x + .14, y - .14, y + .14, -.6, 4.0, .015)
    for x in (.2, 3.8):
        p.prism("Iron", [(1.2, 4.1), (-.6, 3.9), (-1.0, 3.55), (-.9, 3.45), (.9, 3.4), (1.2, 3.5)], x - .7, x + .7)
    p.prism("WoodGrey", [(3.6, 5.2), (4.6, 5.2), (4.6, 5.9), (3.6, 5.9)], -3.4, -1.6)
    for x in (.5, 3.2):
        sash(p, x, 5.6, .55, .5, .5)
    r = random.Random(3)
    p.box("CoalHeap", 6.4, 8.6, 2.2, 5.0, -.6, .4, .2)
    for i in range(140):
        a, d = r.uniform(0, TAU), math.sqrt(r.random())
        p.ball("Coal", (7.5 + 1.9 * d * math.cos(a), 3.6 + 1.9 * d * math.sin(a), .1 + 1.7 * (1 - d)), r.uniform(.12, .28), (1, .8, .8), 1, .3, i)
    p.done()


def m_merchant(c):
    p = Part(c, "Yard")
    r = random.Random(9)
    for i in range(4):  # sleeper-built coal pens
        x = -5.6 + i * 2.8
        for z in span(0, 1.5, .3)[:-1]:
            p.box("Sleeper", x - .14, x + .14, 1.4, 4.6, z, z + .28, .02)
    for x0 in (-5.6, -2.8, 0):
        for z in span(0, 1.5, .3)[:-1]:
            p.box("Sleeper", x0 + .1, x0 + 2.7, 4.5, 4.78, z, z + .28, .02)
        p.box("CoalHeap", x0 + .2, x0 + 2.6, 2.2, 4.5, -.2, .5, .1)
        for i in range(75):
            y = r.uniform(1.7, 4.4)
            p.ball("Coal", (r.uniform(x0 + .3, x0 + 2.5), y, .2 + (y - 1.4) * .34 + r.uniform(-.1, .1)), r.uniform(.1, .24), (1, .8, .8), 1, .3, i)
    p.box("WoodGrey", 3.6, 6.6, 2.4, 4.8, -.4, 2.3, .02)
    planks(p, "WoodGrey", 3.55, 6.65, 2.33, 2.4, 0, 2.3, 9, 4)
    slates(p, 3.6, 6.6, 3.6, 1.2, 2.3, .8, .22)
    sash(p, 5.7, 1.35, 2.33, .34, .4)
    door(p, 4.4, 2.33, 0, .36, 1.8)
    p.box("White", 3.7, 6.5, 2.2, 2.28, 2.35, 2.85, .01)
    p.box("Iron", 1.2, 2.8, 1.9, 2.9, 0, .1, .01)  # scales and sacks
    for i in range(7):
        p.ball("Sack", (1.35 + (i % 4) * .4, 2.2 + (i // 4) * .45, .38), .22, (.8, .8, 1.25), 2, .05, i)
    p.done()


def m_creamery(c):
    p = Part(c, "Dairy")
    p.box("Stone", -7, 7, .3, 2.2, -.6, 1.35, .02)
    p.box("White", -7, 7, .28, .42, 1.3, 1.37, .004)
    p.box("CreamWall", -6, 3.4, 2.1, 6.6, -.6, 5.0, .01)
    p.box("Stone", -6.06, 3.46, 2.04, 6.66, -.6, .5, .02)
    for x in (-6, 3.28):
        p.prism("CreamWall", [(2.1, 4.98), (6.6, 4.98), (4.35, 6.9)], x, x + .12)
    slates(p, -6, 3.4, 4.35, 2.25, 5.0, 1.95)
    for x in (-4.9, -2.6, 2.4):
        sash(p, x, 3.0, 2.1, .4, .62)
    door(p, -.2, 2.1, 1.36, .8, 2.1)
    p.prism("CanopyGlass", [(.5, 3.7), (2.1, 4.1), (2.1, 4.15), (.5, 3.75)], -2.2, 1.8)
    p.cyl("Brick", (5.2, 4.8, 3.8), .62, 9.0, r2=.44, seg=24)
    p.cyl("Brick", (5.2, 4.8, 8.2), .56, .3, seg=24, bevel=.03)
    p.box("Brick", 3.4, 6.6, 3.0, 6.4, -.6, 2.8, .01)
    p.box("RoofGrey", 3.3, 6.7, 2.9, 6.5, 2.8, 2.95, .03)
    for i in range(9):  # milk churns waiting on the dock
        x, y = -6.4 + (i % 5) * .5, .8 + (i // 5) * .5
        p.lathe("Steel", (x, y, 1.36), [(.17, 0), (.19, .05), (.18, .42), (.1, .55), (.1, .64), (.13, .66), (.13, .7), (0, .72)], "z", 16)
    p.done()


def m_goods_shed(c):
    p = Part(c, "Shed")
    p.box("Stone", -6.5, 6.5, .3, 6.6, -.6, 1.35, .02)
    p.box("White", -6.5, 6.5, .28, .42, 1.3, 1.37, .004)
    p.box("Brick", -5, 5, 2.4, 6.4, 1.3, 4.9, .01)
    for x in (-5, 4.88):
        p.prism("Brick", [(2.4, 4.88), (6.4, 4.88), (4.4, 6.5)], x, x + .12)
    slates(p, -5, 5, 4.4, 2.0, 4.9, 1.65, .35)
    for x in (-2.6, 2.6):
        p.box("DoorPaint", x - 1.0, x + 1.0, 2.32, 2.42, 1.4, 3.9, .02)
        for q in (-.95, 0, .95):
            p.box("White", x + q - .04, x + q + .04, 2.29, 2.33, 1.4, 3.9, .006)
        p.box("Iron", x - 1.9, x + 1.9, 2.28, 2.36, 3.95, 4.05, .01)
    p.prism("RoofGrey", [(.7, 4.2), (2.4, 4.7), (2.4, 4.8), (.7, 4.3)], -4.6, 4.6)
    r = random.Random(5)
    for i in range(11):
        x, w = r.uniform(-6.0, 6.0), r.uniform(.22, .42)
        y = r.uniform(.8, 1.9)
        p.box(("Teak", "Wood", "Trunk")[i % 3], x - w, x + w, y - w * .8, y + w * .8, 1.36, 1.36 + r.uniform(.35, .8), .02)
    p.cyl("Iron", (5.8, 1.6, 2.6), .13, 2.6, seg=14)
    p.tube("Iron", [(5.8, 1.6, 3.4), (4.9, .4, 4.6), (4.6, -.1, 4.9)], .09)
    p.tube("Iron", [(4.6, -.1, 4.9), (4.6, -.1, 3.6)], .025, 6)
    p.done()


# --- village and country ---------------------------------------------------

PIT = 9.9  # radius of the turntable's bridge; the approach rails stop here


def m_turntable(c):  # the pit is fixed; the bridge turns about the origin and lies along X
    p = Part(c, "Pit")
    n = 72
    p.lathe("Stone", (0, 0, 0), [(PIT + .12, -.95), (PIT + .12, .02), (PIT + .2, .10), (PIT + 1.5, .10), (PIT + 1.62, .02), (PIT + 1.62, -.5)], "z", n, 30)
    p.lathe("Asphalt", (0, 0, 0), [(PIT + .14, -.62), (0, -.60)], "z", n, 30)
    for r in (8.62, 8.72):  # the rail that carries the bridge's wheels
        p.lathe("RailHead" if r > 8.7 else "RailSide", (0, 0, 0), [(r - .05, -.62), (r - .05, -.42), (r + .05, -.42), (r + .05, -.62)], "z", n, 30)
    for i in range(48):
        a = TAU * i / 48
        x, y = 8.67 * math.cos(a), 8.67 * math.sin(a)
        p.box("Sleeper", x - .55, x + .55, y - .16, y + .16, -.66, -.56, .02, Matrix.Rotation(a, 3, "Z"))
    p.lathe("Stone", (0, 0, 0), [(1.5, -.65), (1.4, -.42), (0, -.42)], "z", 40, 30)
    p.done()
    p = Part(c, "Bridge")
    L = PIT - .06
    for s in (-1, 1):
        # plate girders, deepest in the middle
        y0, y1 = sorted((s * 1.02, s * 1.12))
        o = [(-L, .5), (L, .5), (L, .22), (3.2, -.34), (-3.2, -.34), (-L, .22)]
        p.prism("IronPaint", o, y0, y1, "y", .015)
        for x in span(-L + .3, L - .3, 1.2):
            k = min(1, (L - abs(x)) / (L - 3.2))
            p.box("IronPaint", x - .04, x + .04, s * 1.12, s * 1.24, .22 - .5 * k, .5, .008)
        p.rivets("IronPaint", [(x, s * 1.12, .42) for x in span(-L + .15, L - .15, .3)], (0, s, 0), .03)
        for z, h, m, w in ((.57, .03, "RailSide", .1), (.6, .15, "RailSide", .02), (.73, .07, "RailHead", .04)):
            p.box(m, -L, L, s * .86 - w, s * .86 + w, z, z + h, 0)
        # walkway and handrail
        for x in span(-L + .1, L - .1, .5)[:-1]:
            p.box("Wood", x + .01, x + .47, *sorted((s * 1.5, s * 2.25)), .46, .53, .01)
        for x in span(-L + .4, L - .4, 2.38):
            p.box("Iron", x - .06, x + .06, *sorted((s * 1.1, s * 2.25)), .38, .46, .01)
            p.box("White", x - .035, x + .035, s * 2.2 - .035, s * 2.2 + .035, .5, 1.75, .008)
        for z in (1.12, 1.72):
            p.tube("White", [(-L + .4, s * 2.2, z), (L - .4, s * 2.2, z)], .032)
    for x in span(-L + .2, L - .2, .55):
        p.box("Sleeper", x - .15, x + .15, -1.45, 1.45, .42, .57, .015)
    p.cyl("Iron", (0, 0, -.1), .75, .7, seg=28, bevel=.05)
    for e in (-1, 1):
        x = e * 8.67
        p.box("Iron", x - .5, x + .5, -1.3, 1.3, -.02, .3, .03)
        for y in (-.75, .75):
            p.cyl("Steel", (x, y, -.16), .27, .14, "y", seg=24, bevel=.02)
        # the long bar that men lean on to push it round, and a lamp
        p.tube("Wood", [(e * 7.6, e * 2.2, .95), (e * 11.6, e * 2.9, 1.15)], .075, 10)
        p.box("Iron", e * 9.2 - .05, e * 9.2 + .05, e * -2.2 - .05, e * -2.2 + .05, .5, 2.6, .01)
        p.cyl("LampBody", (e * 9.2, e * -2.2, 2.75), .13, .3, seg=14, bevel=.02)
        p.cyl("Lamp", (e * 9.2 + e * .13, e * -2.2, 2.75), .09, .03, "x", seg=14)
    p.done()


def m_point_lever(c):  # stands beside a set of points; X runs along the track, the points lie towards -Y
    p = Part(c, "Stand")
    for x in (-.45, .45):  # two long timbers out from under the track
        p.box("Sleeper", x - .16, x + .16, -1.7, .75, .42, .6, .015)
    p.box("Iron", -.6, .6, -.28, .28, .58, .72, .02)
    for y in (-.2, .2):
        p.prism("Iron", [(-.32, .7), (.32, .7), (.12, 1.12), (-.12, 1.12)], y - .04, y + .04, "y", .01)
    p.tube("Steel", [(0, -.1, .7), (0, -2.2, .66)], .04)  # the rod to the blades
    p.cyl("Iron", (0, .62, 1.35), .05, 1.6, seg=10)  # post for the arrow
    p.box("Iron", -.16, .16, .46, .78, .56, .64, .01)
    p.done()
    a = Part(c, "Arm", (0, 0, .98))  # falls to one side or the other
    a.cyl("Iron", (0, 0, 0), .11, .44, "y", seg=14, bevel=.015)
    a.tube("Iron", [(0, 0, 0), (0, 0, 1.0)], .055, 10)
    a.lathe("Iron", (0, 0, .5), [(0, 0), (.2, .03), (.26, .16), (.2, .29), (0, .32)], "z", 20, 60)
    a.tube("White", [(0, 0, 1.0), (0, 0, 1.42)], .06, 10)
    a.done()
    w = Part(c, "Arrow", (0, .62, 2.16))  # points the way a train will go
    out = [(1.0, 0), (.38, .42), (.38, .15), (-.85, .15), (-.85, -.15), (.38, -.15), (.38, -.42)]
    w.prism("Black", [(x * 1.09 + (.02 if x > 0 else -.02), y * 1.22) for x, y in out], -.05, .03, "z", .005)
    w.prism("White", out, .02, .06, "z", .005)
    w.prism("White", out, -.08, -.04, "z", .005)
    w.done()


def m_church(c):
    p = Part(c, "Church")
    p.box("StoneWall", -6, 3.4, -2.3, 2.3, -1.5, 4.4, .02)
    for x in (-6, 3.28):
        p.prism("StoneWall", [(-2.3, 4.38), (2.3, 4.38), (0, 7.4)], x, x + .12)
    slates(p, -6, 3.4, 0, 2.3, 4.4, 3.1, .25)
    p.box("StoneWall", 3.0, 6.6, -1.8, 1.8, -1.5, 9.4, .03)
    p.box("Flag", 2.9, 6.7, -1.9, 1.9, 9.3, 9.6, .04)
    for a, b in ((3.0, -1.8), (3.0, 1.6), (6.4, -1.8), (6.4, 1.6), (4.7, -1.8), (4.7, 1.6), (3.0, -.1), (6.4, -.1)):
        p.box("Flag", a, a + .22, b, b + .22, 9.6, 10.3, .02)
    p.cyl("Slate", (4.8, 0, 12.2), 1.35, 5.2, r2=.02, seg=8)
    p.tube("Brass", [(4.8, 0, 14.8), (4.8, 0, 15.5)], .04)
    p.box("Brass", 4.5, 5.1, -.03, .03, 15.1, 15.18, .01)
    for s in (-1, 1):
        for x in (-4.8, -2.7, -.6, 1.5):
            o = [(x - .36, 1.4), (x + .36, 1.4), (x + .36, 2.8), (x + .2, 3.2), (x, 3.42), (x - .2, 3.2), (x - .36, 2.8)]
            p.prism("Flag", [(a + (a - x) * .25, b + (b - 2.4) * .08) for a, b in o], s * 2.28, s * 2.36, "y")
            p.prism("Interior", o, s * 2.34, s * 2.375, "y")
        for x in (-5.9, -3.75, -1.65, .45, 2.6):
            p.box("StoneWall", x - .22, x + .22, *sorted((s * 2.3, s * 2.8)), -1.5, 3.2, .04)
        p.prism("Interior", [(4.45, 6.6), (5.15, 6.6), (5.15, 7.8), (4.8, 8.3), (4.45, 7.8)], s * 1.79, s * 1.82, "y")
    door(p, 4.8, -1.8, -.2, .5, 2.2)
    r = random.Random(2)
    for i in range(9):
        x, y = r.uniform(-6, 5), r.choice((-1, 1)) * r.uniform(3.6, 5.6)
        p.box("Flag", x - .3, x + .3, y - .06, y + .06, -.6, r.uniform(.6, 1.0), .05, Matrix.Rotation(r.gauss(0, .06), 3, "Y"))
    p.done()


def m_barn(c):
    p = Part(c, "Barn")
    p.box("StoneWall", -5, 5, -2.6, 2.6, -1.5, 1.4, .02)
    p.box("BarnRed", -4.95, 4.95, -2.55, 2.55, 1.3, 4.3, .01)
    for s in (-1, 1):
        for x in span(-4.9, 4.9, .35):
            p.box("BarnRed", x - .03, x + .03, *sorted((s * 2.54, s * 2.61)), 1.4, 4.3, .005)
    for x in (-4.95, 4.83):
        p.prism("BarnRed", [(-2.55, 4.28), (2.55, 4.28), (0, 6.7)], x, x + .12)
    slates(p, -4.95, 4.95, 0, 2.55, 4.3, 2.45, .35)
    p.box("DoorPaint", -1.3, 1.3, -2.72, -2.6, -.2, 3.6, .02)
    for q in (-1.25, 0, 1.25):
        p.box("White", q - .05, q + .05, -2.76, -2.7, -.2, 3.6, .008)
    for i in range(6):
        p.cyl("Straw", (3.1 + (i % 3) * .95, -3.6, .35 + (i // 3) * .75), .42, .9, "y", seg=18, bevel=.04)
    p.done()


def m_water_tower(c):
    p = Part(c, "Tower")
    p.box("Brick", -1.3, 1.3, -1.3, 1.3, -1, 4.6, .02)
    p.box("Stone", -1.45, 1.45, -1.45, 1.45, 4.5, 4.75, .03)
    p.box("IronPaint", -1.7, 1.7, -1.7, 1.7, 4.75, 6.7, .03)
    for q in span(-1.7, 1.7, .85):
        for s in (-1.7, 1.7):
            p.box("IronPaint", q - .05, q + .05, s - .05, s + .05, 4.75, 6.75, .01)
            p.box("IronPaint", s - .05, s + .05, q - .05, q + .05, 4.75, 6.75, .01)
    p.box("Interior", -1.6, 1.6, -1.6, 1.6, 6.6, 6.66, 0)
    door(p, 0, -1.3, -.1, .38, 1.9)
    p.tube("IronPaint", [(0, 1.5, 5.0), (0, 2.6, 5.0), (0, 2.9, 4.7), (0, 2.95, 3.0)], .13, 12)
    p.done()


def m_gate(c):  # level-crossing gate, 4.6 cm long, hinged at the origin along +X
    p = Part(c, "Gate")
    for z in (.45, 1.55):
        p.box("White", 0, 4.6, -.05, .05, z, z + .12, .01)
    for x in (.05, 1.5, 3.0, 4.5):
        p.box("White", x - .05, x + .05, -.05, .05, .4, 1.7, .01)
    p.prism("White", [(.1, .5), (.25, .5), (4.4, 1.6), (4.25, 1.6)], -.03, .03, "y")
    for s in (-.07, .07):
        p.cyl("Red", (2.3, s, 1.05), .36, .03, "y", seg=24)
    p.cyl("LampBody", (2.3, 0, 1.86), .1, .24, seg=12, bevel=.02)
    p.cyl("LampRed", (2.3, -.11, 1.86), .07, .03, "y", seg=12)
    p.cyl("LampRed", (2.3, .11, 1.86), .07, .03, "y", seg=12)
    p.done()


def road_wheel(p, x, y, r):
    p.lathe("Rubber", (x, y, r), [(r * .55, -.09), (r, -.09), (r, .09), (r * .55, .09), (r * .55, -.09)], "y", 22)
    p.lathe("Steel", (x, y, r), [(0, -.07), (r * .56, -.07), (r * .56, .07), (0, .07)], "y", 22)


def m_car(c):  # a small pre-war saloon, facing +X
    p = Part(c, "Car")
    p.box("Paint", -2.0, 1.0, -.72, .72, .45, 1.05, .12, seg=3)
    p.box("Paint", .6, 1.95, -.46, .46, .5, 1.1, .12, seg=3)
    p.prism("Paint", [(-1.75, 1.0), (.75, 1.0), (.45, 1.68), (-1.4, 1.78), (-1.75, 1.5)], -.62, .62, "y", .06)
    p.prism("Glass", [(.72, 1.1), (.76, 1.1), (.5, 1.62), (.46, 1.62)], -.52, .52, "y")
    for s in (-1, 1):
        p.prism("Interior", [(-1.5, 1.1), (.58, 1.1), (.36, 1.6), (-1.35, 1.64)], s * .615, s * .63, "y")
        for x, w in ((-1.25, .52), (1.25, .52)):
            o = [(x + .52 * math.cos(a), .4 + .5 * math.sin(a)) for a in span(0, PI, .3)]
            p.prism("Black", o, s * .5, s * .8, "y", .02)
            road_wheel(p, x, s * .64, .36)
        p.lathe("Steel", (1.9, s * .5, .98), [(0, 0), (.12, .02), (.15, .08), (.14, .12)], "x", 18)
        p.cyl("Lamp", (2.03, s * .5, .98), .12, .02, "x", seg=16)
        p.cyl("LampRed", (-2.02, s * .55, .75), .06, .03, "x", seg=12)
        p.box("Black", -.8, .8, s * .72 - .08, s * .72 + .08, .38, .43, .01)
    p.box("Steel", 1.93, 2.0, -.32, .32, .52, 1.02, .02)
    p.box("Steel", 2.05, 2.1, -.72, .72, .42, .5, .015)
    p.box("Steel", -2.12, -2.07, -.72, .72, .42, .5, .015)
    p.done()


def m_lorry(c):
    p = Part(c, "Lorry")
    p.box("Black", -3.2, 2.6, -.55, .55, .55, .8, .02)
    p.box("Paint", .9, 1.9, -.85, .85, .75, 2.2, .1, seg=3)
    p.box("Paint", 1.85, 2.75, -.5, .5, .75, 1.45, .1, seg=3)
    p.box("Interior", 1.88, 1.905, -.7, .7, 1.5, 2.05, 0)
    p.box("WagonGrey", -3.2, .8, -.9, .9, .85, .95, .01)
    for s in (-1, 1):
        planks(p, "WagonGrey", -3.2, .8, *sorted((s * .84, s * .9)), .95, 1.5, 3, 7 + s)
        p.box("Interior", 1.0, 1.7, *sorted((s * .84, s * .86)), 1.5, 2.05, 0)
        for x in (-2.2, 2.05):
            road_wheel(p, x, s * .72, .42)
        p.cyl("Lamp", (2.78, s * .42, 1.15), .12, .04, "x", seg=16)
        p.cyl("LampRed", (-3.22, s * .7, .75), .06, .03, "x", seg=12)
    r = random.Random(4)
    for i in range(12):
        p.ball("Sack", (r.uniform(-2.9, .5), r.uniform(-.6, .6), 1.2 + r.uniform(0, .35)), .26, (1.1, .8, .75), 2, .05, i)
    p.done()


def beast(c, body, k, wool):
    p = Part(c, "Beast")
    p.ball(body, (0, 0, .95 * k), .42 * k, (1.55, .8, .95), 2, .05 if wool else 0, 3)
    for x in (-.42, .42):
        for y in (-.17, .17):
            p.cyl("Black" if wool else body, (x * k, y * k, .33 * k), .055 * k, .68 * k, seg=8)
    p.ball("Black" if wool else body, (.82 * k, 0, (.72 if wool else .98) * k), .17 * k, (1.35, .8, .9))
    p.tube(body, [(.5 * k, 0, 1.0 * k), (.75 * k, 0, (.8 if wool else 1.02) * k)], .15 * k, 8)
    if not wool:
        p.ball("White", (.1 * k, .06 * k, 1.05 * k), .36 * k, (.9, .95, .9))
        p.tube(body, [(-.62 * k, 0, 1.2 * k), (-.74 * k, 0, .6 * k)], .02 * k, 5)
    p.done()


def m_cow(c):
    beast(c, "Leather", 1.05, False)


def m_sheep(c):
    beast(c, "Wool", .66, True)


# --- ballast by the length -------------------------------------------------

TILE = 3.84  # six sleepers

def stones(seed, n=1270):
    r = random.Random(seed)
    out = []
    while len(out) < n:
        x, w = r.uniform(-TILE / 2, TILE / 2), r.uniform(-1, 1) * 2.75 + r.gauss(0, .12)
        if abs(abs(w) - .825) < .13:
            continue
        near = abs((x + TILE / 2) % .64 - .32)
        if near < .15 and abs(w) < 1.5 and r.random() > .03:
            continue
        a = abs(w)
        z = .455 if a < 1.9 else (.455 + (a - 1.9) / .85 * -.515 if a < 2.75 else -.06)
        g = r.betavariate(2.2, 2.2)
        t = [.055 + .18 * g, .05 + .165 * g, .045 + .145 * g]
        if r.random() < .12:
            t = [t[0] * 1.15, t[1] * .9, t[2] * .7]
        s = math.exp(r.gauss(math.log(.078), .24))
        out.append((x, w, z + r.uniform(-.02, .05), [s * r.uniform(.7, 1.3) for _ in range(3)], r.uniform(0, TAU), r.gauss(0, .7), t))
    return out


def ballast(c, seed):
    rows = stones(seed)
    base = bmesh.new()
    bmesh.ops.create_icosphere(base, subdivisions=1, radius=1)
    rr = random.Random(5)
    for v in base.verts:
        v.co = Vector((v.co.x, v.co.y * .8, v.co.z * .65)) * (1 + rr.uniform(-.22, .22))
    bv, bf = [v.co.copy() for v in base.verts], [[v.index for v in f.verts] for f in base.faces]
    vs, fs, cols = [], [], []
    for x, w, z, s, yaw, tilt, t in rows:
        m = Matrix.Translation((x, w, z)) @ Matrix.Rotation(yaw, 4, "Z") @ Matrix.Rotation(tilt, 4, "X")
        o = len(vs)
        vs += [m @ Vector((q.x * s[0], q.y * s[1], q.z * s[2])) for q in bv]
        fs += [[i + o for i in f] for f in bf]
        cols += [(*t, 1)] * len(bv)
    me = bpy.data.meshes.new("Ballast")
    me.from_pydata(vs, [], fs)
    me.materials.append(bpy.data.materials.get("BallastStone") or bpy.data.materials.new("BallastStone"))
    at = me.color_attributes.new("Col", "FLOAT_COLOR", "POINT")
    for i, q in enumerate(cols):
        at.data[i].color = q
    me.color_attributes.active_color_index = 0
    c.objects.link(bpy.data.objects.new("Ballast", me))


def m_ballast0(c):
    ballast(c, 1)


def m_ballast1(c):
    ballast(c, 2)


def m_baseboard(c):  # the varnished frame and trestles that carry the layout
    p = Part(c, "Frame")
    x0, x1, y0, y1 = -122, 122, -66, 61
    for a, b, q, r in ((x0 - 1.8, x1 + 1.8, y0 - 1.8, y0), (x0 - 1.8, x1 + 1.8, y1, y1 + 1.8), (x0 - 1.8, x0, y0, y1), (x1, x1 + 1.8, y0, y1)):
        p.box("Varnish", a, b, q, r, -13, -.5, .25, seg=3)
    p.box("Varnish", x0, x1, y0, y1, -4.6, -3.4, 0)
    for x in (x0 + 8, x1 - 8):
        for y in (y0 + 8, y1 - 8):
            p.box("Varnish", x - 3.5, x + 3.5, y - 3.5, y + 3.5, -92, -4, .4)
        p.box("Varnish", x - 1.5, x + 1.5, y0 + 8, y1 - 8, -72, -64, .3)
    p.done()


# --- the driver's controls, shown on screen ---------------------------------
# Drawn facing -Y. Moving parts are separate objects with their origins on the pivot,
# in the positions that scripts/console.gd expects.

def turned(p, mat, x, y, z, prof, seg=40):
    """Lathe about an axis pointing at the viewer; profile heights run towards them."""
    p.lathe(mat, (x, y, z), [(r, -h) for r, h in prof], "y", seg)


def quadrant(p, x, z, r, a0, a1, y, notches, mat="CabBrass"):
    pts = [(x + q * math.sin(a), z + q * math.cos(a)) for q, ds in ((r + .3, span(a0, a1, .06)), (r - .3, span(a0, a1, .06)[::-1])) for a in ds]
    p.prism(mat, pts, y - .12, y + .12, "y", .03)
    for i in range(notches + 1):
        a = a0 + (a1 - a0) * (.06 + .88 * i / notches)
        rot = Matrix.Rotation(a, 3, "Y")
        cx, cz = x + (r + .3) * math.sin(a), z + (r + .3) * math.cos(a)
        p.box(mat, cx - .09, cx + .09, y - .12, y + .12, cz - .12, cz + .14, .02, rot)
    for a in (a0 + .05, a1 - .05):
        turned(p, "CabSteel", x + r * math.sin(a), y - .12, z + r * math.cos(a), [(.16, 0), (.16, .07), (.1, .11), (0, .11)], 16)


def gauge(p, x, z, r):
    turned(p, "CabBlack", x, .5, z, [(0, 0), (r * .96, 0), (r * .96, 1.0), (0, 1.0)], 64)
    turned(p, "CabBrass", x, -.35, z, [(r * .9, .05), (r * 1.0, 0), (r * 1.06, .1), (r * 1.07, .38), (r * 1.02, .52), (r * .95, .55), (r * .9, .46), (r * .885, .2)], 72)
    for i in range(6):
        a = TAU * (i + .5) / 6
        turned(p, "CabSteel", x + r * .985 * math.sin(a), -.88, z + r * .985 * math.cos(a), [(.1, 0), (.1, .05), (.06, .08), (0, .08)], 12)


def m_cab_controls(c):
    p = Part(c, "Backplate")
    p.prism("CabBlack", [(-23.2, -3), (-23.2, 3.6), (-22.2, 4.6), (22.4, 4.6), (23.4, 3.6), (23.4, -3)], 0, .5, "y", .08)
    p.prism("CabBrass", [(-23.2, 4.45), (-22.2, 4.6), (22.4, 4.6), (23.4, 4.45), (22.5, 4.78), (-22.3, 4.78)], -.08, .55, "y", .03)
    p.rivets("CabBlack", [(x, 0, 4.15) for x in span(-21.9, 22.1, .8)], (0, -1, 0), .13)
    p.rivets("CabBlack", [(x, 0, z) for x in (-22.75, 22.95) for z in span(-1, 3.2, .8)], (0, -1, 0), .13)
    # gauges on their stems, with syphon pipes
    for x, z, r in ((2.2, 7.5, 2.45), (8.3, 7.9, 3.05), (14.4, 7.5, 2.45)):
        gauge(p, x, z, r)
        p.cyl("CabBrass", (x, .1, z - r - .55), .34, 1.3, seg=6, bevel=.05)
        p.cyl("CabBrass", (x, .1, z - r - 1.05), .5, .35, seg=6, bevel=.05)
    for x, d in ((2.2, -1), (14.4, 1)):
        z = 3.9
        loop = [(x, -.3, z + .4), (x, -.45, z - .2)] + [(x + d * (.75 - .75 * math.cos(a)), -.5 - .1 * math.sin(a), z - .5 - .75 * math.sin(a)) for a in span(0, PI, .25)] + [(x + d * 1.5, -.4, z + .2), (x + d * 1.5, .1, z + .55)]
        p.tube("CabCopper", loop, .17, 12)
    p.tube("CabCopper", [(-1.3, -.35, -3.2), (-1.3, -.35, 3.0), (-1.0, -.35, 3.5), (-.5, -.35, 3.75), (.4, -.3, 3.75)], .2, 12)
    for z in (-1.6, 2.2):
        p.box("CabBrass", -1.62, -.98, -.62, 0, z - .3, z + .3, .06)
    # reverser: quadrant and floor stand
    quadrant(p, -18, -3.2, 8.6, -.47, .47, -.35, 10)
    p.box("CabBlack", -19.1, -16.9, -.5, 0, -3, 1.4, .12)
    # regulator: stuffing box in the backhead, quadrant above
    turned(p, "CabBlack", -6.6, 0, 3.0, [(2.0, 0), (2.0, .3), (1.85, .42), (0, .42)], 48)
    turned(p, "CabBrass", -6.6, -.42, 3.0, [(1.25, 0), (1.25, .25), (1.0, .38), (.8, .4), (.8, .7), (0, .7)], 40)
    for i in range(8):
        a = TAU * (i + .5) / 8
        p.cyl("CabSteel", (-6.6 + 1.62 * math.sin(a), -.5, 3.0 + 1.62 * math.cos(a)), .17, .22, "y", seg=6, bevel=.02)
    quadrant(p, -6.6, 3.0, 5.0, -.92, .92, -.3, 8)
    for a in (-.8, .8):
        x0, z0, x1, z1 = -6.6 + 1.9 * math.sin(a), 3.0 + 1.9 * math.cos(a), -6.6 + 4.8 * math.sin(a), 3.0 + 4.8 * math.cos(a)
        p.tube("CabBlack", [(x0, -.1, z0), (x1, -.2, z1)], .16, 10)
    # vacuum brake: ejector body and its pipes
    turned(p, "CabBrass", 19.7, .1, 4.6, [(1.95, 0), (2.05, .15), (2.05, .6), (1.8, .78), (1.1, .9), (.9, .92), (.9, 1.1), (0, 1.1)], 56)
    for i in range(6):
        a = TAU * i / 6
        p.cyl("CabSteel", (19.7 + 1.72 * math.sin(a), -.72, 4.6 + 1.72 * math.cos(a)), .15, .2, "y", seg=6, bevel=.02)
    p.cyl("CabBrass", (19.7, .2, 1.6), .75, 2.6, seg=28, bevel=.06)
    p.cyl("CabBrass", (19.7, .2, .5), 1.05, .5, seg=6, bevel=.06)
    p.tube("CabCopper", [(19.7, .1, .4), (19.7, .1, -3)], .5, 18)
    # label plates
    for x, z, w in ((-20.9, -1.9, 1.75), (-6.6, -1.9, 2.0), (16.2, -1.9, 1.45), (-12.4, -1.9, 1.6), (16.4, 2.3, .85), (22.4, 1.2, .7), (-21.9, 3.3, .42), (-14.1, 3.3, .42)):
        p.box("CabPlate", x - w, x + w, -.12, 0, z - .45, z + .45, .05)
    p.box("CabBrass", 8.3 - 3.7, 8.3 + 3.7, -.3, 0, -.75, 2.05, .1)
    p.box("PlateRed", 8.3 - 3.45, 8.3 + 3.45, -.34, 0, -.5, 1.8, .03)
    # whistle valve
    p.cyl("CabBrass", (-12.4, -.4, 4.9), .42, 1.0, seg=24, bevel=.05)
    turned(p, "CabBrass", -12.4, .2, 4.9, [(.6, 0), (.6, .3), (.45, .4), (0, .4)], 24)
    p.done()

    q = Part(c, "Reverser", (-18, -.75, -3.2))
    q.prism("CabSteel", [(-.42, 0), (.42, 0), (.24, 11.2), (-.24, 11.2)], -.17, .17, "y", .06)
    q.lathe("CabSteel", (0, 0, 11.1), [(.24, 0), (.3, .15), (.36, .8), (.4, 1.6), (.36, 2.3), (.28, 2.55), (0, 2.65)], "z", 24, 60)
    q.tube("CabSteel", [(.5, -.1, 8.2), (.62, -.1, 11.4), (.72, -.1, 12.6), (.6, -.1, 13.2)], .1, 10)  # latch
    q.box("CabBrass", .25, .72, -.28, .1, 7.9, 9.3, .05)
    q.box("CabSteel", .34, .6, -.2, .06, 7.2, 8.0, .03)
    q.done()
    q = Part(c, "Regulator", (-6.6, -1.35, 3.0))
    q.lathe("CabSteel", (0, 0, 0), [(0, -.42), (.55, -.42), (.68, -.28), (.68, .28), (.55, .42), (0, .42)], "y", 32)
    q.prism("CabSteel", [(-.36, .4), (.36, .4), (.22, 4.6), (-.22, 4.6)], -.16, .16, "y", .06)
    q.lathe("CabSteel", (0, 0, 4.4), [(.2, 0), (.26, .15), (.42, 1.0), (.44, 1.7), (.36, 2.5), (.2, 2.7), (.34, 2.95), (.34, 3.2), (.18, 3.42), (0, 3.45)], "z", 28, 60)
    q.prism("CabSteel", [(-.34, -.4), (.34, -.4), (.24, -1.7), (-.24, -1.7)], -.14, .14, "y", .05)
    q.cyl("CabBrass", (0, -.46, 0), .3, .2, "y", seg=6, bevel=.03)
    q.done()
    q = Part(c, "Brake", (19.7, -1.35, 4.6))
    q.lathe("CabBrass", (0, 0, 0), [(0, -.4), (.5, -.4), (.62, -.25), (.62, .3), (0, .3)], "y", 28)
    q.prism("CabBrass", [(-.34, .3), (.34, .3), (.2, 2.4), (-.2, 2.4)], -.15, .15, "y", .06)
    q.lathe("CabWood", (0, 0, 2.3), [(.2, 0), (.34, .12), (.46, .8), (.48, 1.4), (.38, 2.1), (.2, 2.3), (0, 2.34)], "z", 28, 60)
    q.cyl("CabSteel", (0, -.42, 0), .26, .18, "y", seg=6, bevel=.03)
    q.done()
    q = Part(c, "Whistle", (-12.4, -.55, 4.5))
    for k in range(5):
        z = -.18 - .36 * k
        pts = [((.13 if k % 2 else .02) * math.cos(a), (.02 if k % 2 else .13) * math.cos(a), z + .24 * math.sin(a)) for a in span(0, TAU, .35)]
        q.tube("CabSteel", pts, .045, 8)
    q.lathe("CabWood", (0, 0, -3.5), [(0, 0), (.3, .02), (.42, .3), (.4, .9), (.26, 1.4), (.14, 1.6), (0, 1.62)], "z", 24, 60)
    q.done()
    cab_extras(c)
    for name, x, z, r in (("NeedleSteam", 2.2, 7.5, 2.45), ("NeedleSpeed", 8.3, 7.9, 3.05), ("NeedleVacuum", 14.4, 7.5, 2.45)):
        q = Part(c, name, (x, -.68, z))
        q.prism("Groove", [(-.1, -r * .28), (.1, -r * .28), (.075, r * .5), (.02, r * .78), (-.02, r * .78), (-.075, r * .5)], -.025, .025, "y")
        q.cyl("CabBrass", (0, -.05, 0), .2, .12, "y", seg=20, bevel=.03)
        q.done()


def cab_extras(c):
    """What only some engines have. Each part is shown with its own engine."""
    # the express: a clock on the panel and a moulded top rail
    p = Part(c, "OnlyExpress")
    gauge(p, 11.4, 11.35, 1.15)
    p.cyl("CabBrass", (11.4, .2, 10.0), .22, 1.2, seg=14)
    p.prism("CabBrass", [(-22.2, 4.78), (22.4, 4.78), (22.4, 5.02), (-22.2, 5.02)], -.22, .5, "y", .08)
    for z in (-2.2, 3.9):
        p.box("CabBrass", -22.6, 22.8, -.1, 0, z - .04, z + .04, .02)
    p.done()
    # the American: two more gauges, and a row of valve wheels
    p = Part(c, "OnlyAllegheny")
    for x in (5.2, 11.4):
        gauge(p, x, 11.35, 1.15)
        p.tube("CabCopper", [(x, .25, 10.3), (x, .3, 8.0), (x, .2, 4.6)], .13, 10)
    for k, x in enumerate((-3.0, 5.2, 11.4)):
        z = (-.2, 3.1, 3.1)[k]
        p.cyl("CabSteel", (x, -.4, z), .16, .9, "y", seg=12)
        p.tube("PlateRed" if k != 1 else "CabSteel", [(x + .72 * math.cos(a), -.8, z + .72 * math.sin(a)) for a in span(0, TAU, .3)], .13, 10)
        for a in (0, PI / 2):
            p.tube("PlateRed" if k != 1 else "CabSteel", [(x - .7 * math.cos(a), -.8, z - .7 * math.sin(a)), (x + .7 * math.cos(a), -.8, z + .7 * math.sin(a))], .08, 8)
    p.done()
    # the contractor's engine: an oil can on top, and a patch bolted over a hole
    p = Part(c, "OnlySaddle")
    p.lathe("CabCopper", (-.9, .1, 4.75), [(0, 0), (.85, 0), (.9, .1), (.8, .9), (.3, 1.5), (.16, 1.7), (.13, 2.1), (0, 2.1)], "z", 28, 50)
    p.tube("CabCopper", [(-.9, .1, 6.7), (-.8, .1, 7.2), (-.1, .1, 8.4)], .09, 10)
    p.tube("CabCopper", [(-1.55, .1, 5.0), (-2.2, .1, 5.5), (-2.0, .1, 6.1), (-1.2, .1, 6.2)], .09, 10)
    p.box("CabPlate", 13.0, 15.6, -.13, 0, .3, 2.7, .04, Matrix.Rotation(.06, 3, "Y"))
    p.rivets("CabSteel", [(x, -.13, z) for x in (13.35, 15.25) for z in (.65, 2.35)], (0, -1, 0), .16)
    p.done()


def m_lever_frame(c):  # signal-box diagram in its case
    p = Part(c, "Case")
    for a, b, q, r in ((-9.5, 9.5, 3.5, 4.3), (-9.5, 9.5, 12.0, 12.8), (-9.5, -8.7, 4.2, 12.1), (8.7, 9.5, 4.2, 12.1)):
        p.box("CabWood", a, b, -.55, .5, q, r, .14, seg=3)
    p.box("CabWood", -9.0, 9.0, .1, .5, 4, 12.3, .02)
    p.box("CabWood", -9.8, 9.8, -.75, .5, 12.7, 13.05, .1, seg=3)
    for x in (-8.7, 8.7):
        for z in (4.3, 12.0):
            p.box("CabBrass", x - .5, x + .5, -.6, -.5, z - .5, z + .5, .03)
            turned(p, "CabSteel", x, -.6, z, [(.13, 0), (.13, .05), (0, .07)], 14)
    p.done()


def build():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    for name, fn in list(globals().items()):
        if name.startswith("m_"):
            col = bpy.data.collections.new(name[2:])
            bpy.context.scene.collection.children.link(col)
            fn(col)


def export():
    os.makedirs(OUT, exist_ok=True)
    for c in bpy.context.scene.collection.children:
        for o in bpy.data.objects:
            o.select_set(o.name in c.objects)
        bpy.ops.export_scene.gltf(filepath=os.path.join(OUT, c.name + ".glb"), export_format="GLB",
                                  use_selection=True, export_animations=False,
                                  export_vertex_color="ACTIVE" if c.name.startswith("ballast") else "NONE")
        print("MODEL", c.name, sum(len(o.data.loop_triangles) or (o.data.calc_loop_triangles() or len(o.data.loop_triangles)) for o in c.objects))


def stone_list():
    """The same stones singly, for turnouts, where some have to be left out: 16 floats each."""
    import struct
    os.makedirs(os.path.join(HERE, "..", "assets", "scatter"), exist_ok=True)
    with open(os.path.join(HERE, "..", "assets", "scatter", "stones.bin"), "wb") as f:
        for x, w, z, s, yaw, tilt, t in stones(1):
            m = Matrix.Rotation(yaw, 3, "Z") @ Matrix.Rotation(tilt, 3, "X") @ Matrix.Diagonal(s)
            g = Matrix(((1, 0, 0), (0, 0, 1), (0, -1, 0)))  # Blender axes to Godot's
            m = g @ m @ g.transposed()
            p = g @ Vector((x, w, z))
            f.write(struct.pack("<16f", *m[0], p.x, *m[1], p.y, *m[2], p.z, *t, 1))


if __name__ == "__main__":
    if "export" not in sys.argv:
        build()
        stone_list()
        bpy.ops.wm.save_as_mainfile(filepath=os.path.join(HERE, "models.blend"), compress=True)
    export()
