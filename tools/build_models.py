"""Models every vehicle, building and scenery item in Blender, in centimetres at HO scale (1:87).

Writes tools/models.blend (one collection per model) and assets/models/<name>.glb.

    blender --background --python build_models.py                      rebuild everything
    blender --background models.blend --python build_models.py -- export     export hand edits
Vehicles face +X and stand on z = 0, the rail top. Material names pick a surface in scripts/surfaces.gd.
"""
import json
import math
import os
import random
import re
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
        self.cast = False  # one of the people: see people.py
        self.mark = 0      # and the limb that is being made

    def take(self, t, mat, smooth=True, fix=False, sharp=38):
        if self.cast:
            from people import PAINTS
            mat = PAINTS.get(mat, mat)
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
        n = len(self.bm.faces)
        self.bm.from_mesh(me)
        bpy.data.meshes.remove(me)
        t.free()
        if self.mark:
            limb = self.bm.faces.layers.int.get("limb") or self.bm.faces.layers.int.new("limb")
            self.bm.faces.ensure_lookup_table()
            for i in range(n, len(self.bm.faces)):
                self.bm.faces[i][limb] = self.mark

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
        """Extrude an outline [(across, up)] along x or y, or one seen from above, [(x, y)], along z."""
        t = bmesh.new()
        put = (lambda s, p, u: (s, p, u)) if axis == "x" else (lambda s, p, u: (p, s, u)) if axis == "y" else (lambda s, p, u: (p, u, s))
        ends = [[t.verts.new(put(s, p, u)) for p, u in outline] for s in (a, b)]
        t.faces.new(ends[0]), t.faces.new(ends[1])
        n = len(outline)
        for i in range(n):
            t.faces.new((ends[0][i], ends[0][(i + 1) % n], ends[1][(i + 1) % n], ends[1][i]))
        bmesh.ops.recalc_face_normals(t, faces=t.faces)
        bmesh.ops.recalc_face_normals(t, faces=t.faces)
        if bevel:
            es = [e for e in t.edges if e.calc_face_angle(0) > .6]
            bmesh.ops.bevel(t, geom=es, offset=bevel, segments=2, profile=.5, affect="EDGES")
        self.take(t, mat, True, False, sharp if not bevel else 50)

    def text(self, mat, words, at, cap, s, bend=None):
        """Lettering painted on a side, s = -1 or 1, centred on at; cap is the height of a capital. To paint it round a tank,
        bend = (height of its middle, radius), and at's height is measured up the curve from there."""
        curve = bpy.data.curves.new("words", "FONT")
        curve.body, curve.size, curve.align_x, curve.align_y = words, cap / .7, "CENTER", "CENTER"
        curve.resolution_u = getattr(self, "curves", 3)  # fewer where there are to be hundreds
        curve.offset = cap * .035  # signwriters' letters are stout
        curve.font = bpy.data.fonts.load(os.path.join(HERE, "..", "assets", "fonts", "Cabin.ttf"), check_existing=True)
        obj = bpy.data.objects.new("words", curve)
        t = bmesh.new()
        t.from_mesh(obj.to_mesh())
        obj.to_mesh_clear()
        bpy.data.objects.remove(obj)
        bpy.data.curves.remove(curve)
        if bend:
            for z in span(-cap, cap, .06):
                bmesh.ops.bisect_plane(t, geom=t.verts[:] + t.edges[:] + t.faces[:], plane_co=(0, z, 0), plane_no=(0, 1, 0))
        for v in t.verts:
            x, z = at[0] - s * v.co.x, at[2] + v.co.y
            v.co = (x, s * bend[1] * math.cos(z / bend[1]), bend[0] + bend[1] * math.sin(z / bend[1])) if bend else (x, at[1], z)
        t.normal_update()
        if t.faces and sum(f.normal.y * f.calc_area() for f in t.faces) * s < 0:
            bmesh.ops.reverse_faces(t, faces=t.faces[:])
        self.take(t, mat, False)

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


def buffers(p, x, d, z=1.2, beam="Red", w=1.4, hose=True):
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
    if not hose:
        return
    p.tube("Rubber", [(x + d * .1, .45, z + .2), (x + d * .2, .45, z + .42), (x + d * .3, .45, z + .38), (x + d * .33, .43, z), (x + d * .28, .4, z - .35)], .045)
    p.cyl("Brass", (x + d * .28, .4, z - .38), .055, .06, "z", seg=10)


# --- locomotive: a freelance 2-6-2 tank engine -----------------------------

DRIVERS = (-2.15, 0.0, 2.15)
DR, CRANK = .88, .34


def lined(p, x0, x1, z0, z1, y, s):
    """Lining round a panel: orange either side of black, a little in from the edge."""
    for g, w, m in ((0, .05, "Lining"), (.014, .022, "Black")):
        a, b, e, f = x0 + g, x1 - g, z0 + g, z1 - g
        for q in ((a, b, e, e + w), (a, b, f - w, f), (a, a + w, e, f), (b - w, b, e, f)):
            p.box(m, q[0], q[1], *sorted((y, y + s * (.004 if m == "Lining" else .006))), q[2], q[3], 0)


def m_loco(c):
    """After the Great Western 4500 class 2-6-2T of 1906, from photographs of Nos. 4555 and 4566. Driving wheels of
    4 ft 7½ in and 36 ft 4½ in over the buffers fix the scale. The middle driving wheel is at the origin."""
    p = Part(c, "Body")
    F, B, T = 6.07, -5.55, 1.42  # the buffer beams, and half the width over the tanks
    Z, zb = 1.83, 2.72  # the running plate, and the middle of the boiler

    # frames, and the running plate: it drops by a step to the platform in front
    for y in (-.56, .56):
        p.box("Black", B + .1, F, y - .04, y + .04, .8, 1.7, .01)
    p.box("Black", B, 4.55, -1.47, 1.47, Z - .05, Z, .01)
    p.box("Black", 5.0, F, -1.47, 1.47, 1.47, 1.53, .01)
    for s in (-1, 1):
        y = sorted((s * 1.43, s * 1.49))
        drop = [(4.5, Z), (4.5, Z - .2), (4.62, Z - .22), (4.95, 1.38), (F, 1.38), (F, 1.53), (5.08, 1.53), (4.72, Z - .05), (4.62, Z)]
        p.prism("Black", drop, *y, "y", 0)
        p.box("Black", B, 4.52, *y, Z - .2, Z, .008)
        p.rivets("Black", [(x, s * 1.49, Z - .1) for x in span(B + .1, 4.45, .2)], (0, s, 0), .014)
    t = [(4.5, Z), (4.62, Z), (4.72, Z - .05), (5.08, 1.53), (5.08, 1.47), (4.7, Z - .11), (4.5, Z - .05)]
    p.prism("Black", t, -1.45, 1.45, "y", 0)
    buffers(p, F, 1, 1.21, "Red", 1.45)
    buffers(p, B, -1, 1.21, "Red", 1.45)
    p.rivets("Red", [(F + .12, y, z) for y in span(-1.36, 1.36, .136) for z in (.97, 1.41)], (1, 0, 0), .017)

    # the boiler tapers, and has a square-shouldered firebox; there is no dome
    p.lathe("Paint", (0, 0, zb), [(0, -.9), (.845, -.9), (.845, .3), (.745, 3.3), (0, 3.3)], "x", 56)
    top = [(.80, Z), (.87, 2.7), (.87, 3.28)] + [(.87 - .24 * (1 - math.cos(a)), 3.34 + .24 * math.sin(a)) for a in span(0, PI / 2, PI / 12)]
    top += [(-y, z) for y, z in top[::-1]]
    p.prism("Paint", top, -2.3, -.82, "x", .05)
    for x in (-.55, .5, 1.6, 2.7, 3.2):
        r = .845 if x < .3 else .845 - .1 * (x - .3) / 3.0
        p.lathe("Paint" if x < 3 else "SmokeboxBlack", (x, 0, zb), [(r, -.04), (r + .012, -.04), (r + .012, .04), (r, .04)], "x", 56)
    p.cyl("SmokeboxBlack", (4.07, 0, zb), .80, 1.62, "x", seg=56, bevel=.015)
    p.rivets("SmokeboxBlack", [(x, .803 * math.sin(a), zb + .803 * math.cos(a)) for x in (3.32, 4.82) for a in span(-2.2, 2.2, .14)], (0, 0, 1), .015)
    p.lathe("SmokeboxBlack", (4.88, 0, zb), [(.79, 0), (.79, .03), (.7, .04), (.68, .06), (.55, .12), (.3, .17), (0, .18)], "x", 48)
    for z in (.27, -.27):
        p.box("Black", 4.93, 5.0, -.72, .22, zb + z - .03, zb + z + .03, .01)
    p.cyl("Steel", (5.08, 0, zb), .06, .1, "x", seg=14, bevel=.015)
    for a, k in ((-1.9, .26), (-1.25, .22)):
        p.tube("Steel", [(5.1, 0, zb), (5.12, k * math.cos(a), zb + k * math.sin(a))], .018)
    p.prism("SmokeboxBlack", [(-.72, Z - .05), (.72, Z - .05), (.55, 2.25), (-.55, 2.25)], 3.45, 4.75, "x", .02)
    # a tapered chimney with a rolled cap, and the brass cover over the safety valves with its feed pipes
    b = zb + .78
    p.lathe("SmokeboxBlack", (4.15, 0, b), [(.46, -.1), (.4, .03), (.29, .1), (.245, .2), (.262, .6), (0, .6)], "z", 40, 50)
    p.lathe("Copper", (4.15, 0, b), [(.264, .57), (.275, .62), (.34, .68), (.365, .74), (.35, .8), (.29, .83), (.22, .82), (.2, .5), (0, .5)], "z", 40, 60)
    b = zb + .83
    p.lathe("Brass", (-.42, 0, b), [(.42, -.08), (.33, .02), (.24, .14), (.2, .32), (.2, .44), (.23, .5), (.23, .55), (.17, .57), (.15, .42), (0, .42)], "z", 40, 60)
    for s in (-1, 1):
        p.tube("Paint", [(-.42, s * .2, b + .06), (-.4, s * .62, b - .22), (-.38, s * .86, zb + .2), (-.38, s * .87, 2.2)], .05, 10)

    for s in (-1, 1):
        o = s * T
        # the tanks, with the cab rising straight out of them
        p.box("Paint", -3.5, 2.5, *sorted((s * .9, o)), Z, 3.4, .03, seg=2)
        p.rivets("Paint", [(x, o, z) for x in span(-3.42, 2.42, .14) for z in (Z + .05, 3.35)] + [(x, o, z) for x in (-1.5, .5, 2.44) for z in span(Z + .12, 3.3, .14)], (0, s, 0), .012)
        lined(p, -3.36, 2.34, Z + .17, 3.24, o, s)
        p.box("Paint", -3.45, 2.45, *sorted((o - s * .05, o)), 3.4, 3.43, .008)
        p.lathe("Black", (2.05, s * 1.14, 3.4), [(.19, 0), (.19, .1), (.17, .14), (.05, .17), (0, .17)], "z", 22)  # the filler, and its lid
        p.box("Black", .95, 1.3, *sorted((s * 1.0, s * 1.3)), 3.4, 3.56, .02)
        p.tube("Steel", [(-2.0, s * (T + .05), 3.3), (-1.3, s * (T + .05), 3.3)], .018, 6)
        for z in (2.05, 2.75):  # steps up the front of the tank
            p.box("Black", 2.5, 2.68, *sorted((s * 1.0, s * 1.35)), z, z + .035, .006)
        # the cab: a sheet with a window ahead of the doorway, and handrails either side of that
        y = sorted((s * (T - .05), o))
        p.box("Paint", -3.5, -2.24, *y, 3.38, 3.52, .008)
        p.box("Paint", -2.78, -2.24, *y, 3.38, 3.98, .008)
        p.prism("Paint", [(-4.1, 3.98), (-4.1, 3.5), (-4.03, 3.5), (-4.03, 3.72), (-3.93, 3.86), (-3.78, 3.9), (-2.98, 3.9), (-2.84, 3.86), (-2.76, 3.74), (-2.76, 3.98)], *y, "y", 0)
        p.box("Brass", -3.5, -2.78, *sorted((o - s * .06, o + s * .012)), 3.515, 3.54, .004)
        p.box("Paint", -2.72, -2.3, *sorted((o, o + s * .014)), 3.5, 3.9, .004)  # the shutter, slid forward
        for x in (-4.04, -3.56):
            p.tube("Steel", [(x, s * (T + .07), Z + .15), (x, s * (T + .07), 3.25)], .02, 6)
        for z, d in ((.72, .06), (1.24, .0)):
            p.box("Black", -4.04, -3.54, *sorted((s * 1.16, s * (1.44 + d))), z, z + .04, .008)
        for x in (-4.0, -3.58):
            p.box("Black", x - .03, x + .03, *sorted((s * 1.38, s * 1.43)), .72, Z - .1, .006)
        # the bunker, flaring out behind above the lamps
        out = [(-4.1, Z), (B + .04, Z), (B + .04, 2.78), (B + .0, 2.92), (B - .12, 3.05), (B - .3, 3.14), (B - .34, 3.18), (B - .34, 3.62), (-4.1, 3.62)]
        p.prism("Paint", out, *y, "y", 0)
        p.rivets("Paint", [(x, o, z) for x in span(-5.4, -4.2, .15) for z in (Z + .05, 3.14, 3.57)], (0, s, 0), .012)
        p.box("Lining", B - .28, -4.16, *sorted((o, o + s * .004)), 3.20, 3.222, 0)
        lined(p, B + .12, -4.18, Z + .17, 2.98, o, s)
        p.box("Brass", -5.18, -4.42, *sorted((o, o + s * .03)), 2.42, 2.76, .015)  # the number plate
        p.box("Black", -5.15, -4.45, *sorted((o, o + s * .036)), 2.45, 2.73, .008)
        p.tube("Steel", [(-5.35, s * (T + .05), 3.42), (-4.6, s * (T + .05), 3.42)], .016, 6)
        for z in (3.72, 3.84):  # coal rails
            p.tube("Black", [(B - .3, s * (T - .04), z), (-4.2, s * (T - .04), z)], .018, 6)
        # cylinders in their flat-sided casing, and the steam pipe down to them
        p.prism("Black", [(s * .7, 1.55), (s * 1.18, 1.72), (s * 1.46, 1.34), (s * 1.47, .82), (s * 1.3, .58), (s * .95, .5), (s * .7, .62)], 3.42, 4.5, "x", .02)
        for x in (3.38, 4.54):
            p.cyl("Steel", (x, s * 1.12, .9), .31, .07, "x", seg=28, bevel=.015)
        p.cyl("Black", (3.96, s * 1.0, 1.44), .17, 1.3, "x", seg=20, bevel=.015)
        p.tube("SmokeboxBlack", [(4.0, s * .7, 2.5), (4.02, s * .98, 2.2), (4.04, s * 1.14, Z - .05)], .13, 14)
        for z in (.76, 1.06):
            p.box("Steel", 1.92, 3.4, s * 1.12 - .045, s * 1.12 + .045, z - .025, z + .025, .008)
        p.box("Black", 1.9, 2.0, *sorted((s * .6, s * 1.26)), .7, Z - .05, .01)
        # the curved sheet ahead of the tank over the motion, stays from the smokebox, guard irons, sanding pipes
        p.prism("Black", [(2.5, Z), (2.5, 2.5), (2.68, 2.46), (2.92, 2.3), (3.08, 2.05), (3.12, Z)], *sorted((s * .96, s * 1.0)), "y", 0)
        p.tube("Black", [(4.86, s * .46, 2.14), (5.75, s * .52, 1.53)], .035, 8)
        p.box("Black", 5.62, 5.7, *sorted((s * .82, s * .92)), .1, 1.45, .01)
        p.box("Black", -5.2, -5.12, *sorted((s * .82, s * .92)), .1, 1.3, .01)
        for x in (-2.015, 0, 2.015):
            p.box("Black", x - .97, x - .89, s * .86 - .07, s * .86 + .07, .5, 1.1, .02)
            p.box("Black", x - 1.0, x - .95, s * .8 - .03, s * .8 + .03, .8, Z - .05, .006)
        # a handrail along the boiler that turns across the front of the smokebox
        p.tube("Steel", [(2.5, s * .84, 3.18), (4.7, s * .84, 3.18), (4.92, s * .78, 3.2), (4.98, s * .5, 3.4), (4.98, 0, 3.5)], .02, 6)
        for x in (3.3, 4.5):
            p.cyl("Steel", (x, s * .8, 3.18), .03, .1, "y", seg=8)
        p.cyl("LampBody", (5.95, s * .98, 1.72), .1, .26, seg=14, bevel=.02)
    for y in (-.3, .3):
        p.tube("Black", [(5.95, y, 1.53), (5.95, y, 1.72)], .025, 6)
    p.lathe("Black", (5.4, .5, 1.53), [(.17, 0), (.17, .14), (.12, .22), (0, .24)], "z", 18)

    # the cab: front and back with round-topped windows, and the curved roof
    for x, zl in ((-2.28, Z), (-4.1, 3.3)):
        p.box("Paint", x, x + .05, -T + .03, T - .03, zl, 3.42, .006)
        p.box("Paint", x, x + .05, -.84, .84, 3.4, 4.0, .006)
        p.prism("Paint", under_roof(T - .02, T + .05, 3.98, .36, 3.86), x, x + .05)
        for s in (-1, 1):
            p.box("Paint", x, x + .05, *sorted((s * 1.3, s * (T - .02))), 3.4, 3.98, .006)
            p.box("Glass", x + .02, x + .03, *sorted((s * .84, s * 1.3)), 3.42, 3.88, 0)
            p.tube("Brass", [(x + .025, s * .86, 3.45), (x + .025, s * .86, 3.8), (x + .025, s * .96, 3.88), (x + .025, s * 1.28, 3.84), (x + .025, s * 1.28, 3.45), (x + .025, s * .86, 3.45)], .018, 6)
    p.prism("RoofBlack", arch(T + .05, 3.98, .36, .045, 26), -4.42, -2.16, sharp=30)
    for x in (-4.4, -3.3, -2.2):
        p.prism("RoofBlack", arch(T + .06, 3.995, .36, .045, 26), x - .02, x + .02, sharp=30)
    for s in (-1, 1):
        p.tube("RoofBlack", [(-4.42, s * (T + .03), 4.0), (-2.16, s * (T + .03), 4.0)], .025, 6)
    for y, k in ((.16, 1.0), (-.16, .75)):  # two whistles on the firebox
        p.lathe("Brass", (-1.98, y, 3.58), [(.05, 0), (.05, .1), (.09, .13), (.1, .18), (.04, .2), (.04, .24), (.1, .25), (.1, .25 + .26 * k), (.06, .3 + .26 * k), (0, .32 + .26 * k)], "z", 20, 50)
    # inside: backhead and floor
    p.box("Black", -2.42, -2.28, -.78, .78, Z, 3.3, .05)
    for y, z in ((-.35, 3.05), (.1, 3.12), (.42, 2.95)):
        p.cyl("Brass", (-2.45, y, z), .1, .05, "x", seg=16, bevel=.01)
        p.cyl("White", (-2.48, y, z), .08, .01, "x", seg=16)
    p.tube("Red", [(-2.47, 0, 2.8), (-2.66, .35, 2.65)], .03)
    p.tube("Copper", [(-2.44, -.6, 2.1), (-2.52, -.62, 2.7), (-2.44, -.4, 3.2)], .03)
    p.box("Wood", -4.05, -2.28, -1.36, 1.36, Z, Z + .05, .004)
    p.box("Paint", -4.1, -4.05, -1.37, 1.37, Z, 3.0, .006)
    # the back of the bunker follows its sides, and the coal
    t = bmesh.new()
    bk = [(B + .04, Z), (B + .04, 2.78), (B, 2.92), (B - .12, 3.05), (B - .3, 3.14), (B - .34, 3.18), (B - .34, 3.62)]
    rows = [[t.verts.new((x, y, z)) for x, z in bk] for y in (-T + .01, T - .01)]
    for k in range(len(bk) - 1):
        t.faces.new((rows[0][k], rows[0][k + 1], rows[1][k + 1], rows[1][k]))
    p.take(t, "Paint", True, False, 50)
    p.box("Paint", B - .34, B - .29, -T + .02, T - .02, 3.18, 3.62, .006)
    p.box("CoalHeap", B - .26, -4.14, -T + .08, T - .08, 2.9, 3.5, .08)
    r = random.Random(3)
    for i in range(230):
        x, y = r.uniform(B - .18, -4.22), r.uniform(-1.24, 1.24)
        p.ball("Coal", (x, y, 3.52 + .26 * (1 - (y / 1.35) ** 2) * (1 - ((x + 4.95) / 1.0) ** 2) + r.uniform(-.04, .05)), r.uniform(.07, .15), (1, r.uniform(.6, 1), r.uniform(.6, .9)), 1, .28, i)
    for x, z, d in ((4.9, 3.56, 1), (B - .38, 3.5, -1)):  # lamps on the smokebox and the bunker
        p.cyl("LampBody", (x, 0, z + .22), .13, .34, seg=18, bevel=.025)
        p.cyl("LampBody", (x, 0, z + .42), .07, .1, seg=14, bevel=.012)
        p.tube("Black", [(x, -.1, z + .42), (x, -.09, z + .56), (x, .09, z + .56), (x, .1, z + .42)], .013, 6)
        p.lathe("Brass", (x + d * .12, 0, z + .22), [(.08, 0), (.115, 0), (.115, d * .05), (.08, d * .05)], "x", 22)
    p.done()
    xs = (-2.015, 0, 2.015)
    for i, x in enumerate(xs):
        wheelset(c, f"Drv{i}", x, .81, 15, "WheelPaint", .35, axle=.12)
    wheelset(c, "Pony0", 5.065, .555, 10, "WheelPaint")
    wheelset(c, "Pony1", -4.365, .555, 10, "WheelPaint")
    coupled_rods(c, xs, .81, .35, 3.9, 2.6, .9)


# --- carriage --------------------------------------------------------------

def frame(p, mat, a, b, z0, z1, y0, y1, r=.07, w=.05, out=0.0):
    """A window frame, square outside and w wide, with its light rounded at the corners. y0 to y1 is its depth."""
    cs = ((b - w - r, z1 - w - r, 0), (a + w + r, z1 - w - r, 1), (a + w + r, z0 + w + r, 2), (b - w - r, z0 + w + r, 3))
    inner, outer = [], []
    for x, z, q in cs:
        for k in range(5):
            t = PI / 2 * (q + k / 4)
            inner.append((x + r * math.cos(t), z + r * math.sin(t)))
            ox, oz = (b if q in (0, 3) else a), (z1 if q < 2 else z0)
            if k < 2:
                outer.append((ox, z + r * math.sin(t)) if q in (0, 2) else (x + r * math.cos(t), oz))
            elif k == 2:
                outer.append((ox, oz))
            else:
                outer.append((x + r * math.cos(t), oz) if q in (0, 2) else (ox, z + r * math.sin(t)))
    t = bmesh.new()
    v = [[[t.verts.new((x, y, z)) for x, z in loop] for loop in (outer, inner)] for y in (y0, y1)]
    n = len(inner)
    for i in range(n):
        j = (i + 1) % n
        for q in ((v[0][0][i], v[0][0][j], v[0][1][j], v[0][1][i]), (v[1][0][i], v[1][0][j], v[1][1][j], v[1][1][i]),
                  (v[0][1][i], v[0][1][j], v[1][1][j], v[1][1][i]), (v[0][0][i], v[0][0][j], v[1][0][j], v[1][0][i])):
            t.faces.new(q)
    p.take(t, mat, True, True, 30)


def dome(half, base, rise, thick, n=28):
    """A full elliptical roof, springing upright from the gutters."""
    f = lambda h, r: [(h * math.cos(a), base + r * math.sin(a)) for a in span(0, PI, PI / n)]
    return f(half, rise) + f(half - thick, rise - thick)[::-1]


def m_coach(c):
    """After the Great Western's "Toplights": saloon third No. 2434 (1907) at Totnes, and Nos. 3930 and 9055 at Kidderminster.
    The real ones are 57 ft long; this is shortened by a sixth, as modellers do, for the curves and the platforms."""
    L, W = 8.3, 1.55
    Z0, WAIST, TOP = 1.42, 2.52, 3.92  # the foot of the side, the waist, and the gutter
    p = Part(c, "Body")
    p.box("Black", -L, L, -W + .1, W - .1, 1.28, 1.42, .01)
    plan = "DWWDWWDWWDWWD"
    widths = {"D": .86, "W": 1.42}
    gap = (2 * L - .24 - sum(widths[k] for k in plan)) / (len(plan) + 1)
    bays, x = [], -L + .12 + gap
    for k in plan:
        bays.append((k, x, x + widths[k]))
        x += widths[k] + gap
    for s in (-1, 1):
        y0, y1 = sorted((s * (W - .07), s * W))
        o = s * W
        skin = sorted((o, o + s * .0045))
        # four of the five doors on each side are parts of their own, hinged on their left edge
        leaves = [b for b in bays if b[0] == "D" and abs(b[1] + b[2]) > 1]
        fixed = [b for b in bays if b not in leaves]
        p.box("Paint", -L, L, y0, y1, Z0, 1.79, .02)
        p.box("Paint", -L, L, y0, y1, 3.80, TOP, .008)
        walls = [-L] + [v for b in leaves for v in b[1:]] + [L]
        for a, b in zip(walls[::2], walls[1::2]):
            p.box("Paint", a, b, y0, y1, 1.77, 2.58, .006)
            lights = [f for f in fixed if f[1] > a and f[2] < b]
            edges = [a] + [v for f in lights for v in (f[1], f[2])] + [b]
            for e, g in zip(edges[::2], edges[1::2]):
                p.box("Paint", e, g, y0, y1, 2.56, 3.82, .006)
            for z in (WAIST - .2, WAIST + .03):  # the waist panel, lined out
                p.box("Lining", a + .05, b - .05, *skin, z, z + .014, 0)
            for x in (a + .05, b - .064):
                p.box("Lining", x, x + .014, *skin, WAIST - .2, WAIST + .044, 0)
        for k, a, b in fixed:
            glass = sorted((s * (W - .05), s * (W - .045)))
            p.box("Paint", a, b, y0, y1, 3.40, 3.47, .004)
            frame(p, "Teak", a, b, 2.57, 3.41, *sorted((s * (W - .055), s * (W - .004))), .07, .055)
            p.box("Glass", a + .03, b - .03, *glass, 2.6, 3.38, 0)
            if k == "W":  # the lights that gave them their name, two over every window
                m = (a + b) / 2
                for e, g in ((a, m), (m, b)):
                    frame(p, "Paint", e, g, 3.46, 3.81, y0, y1, .03, .045)
                    p.box("Glass", e + .03, g - .03, *glass, 3.48, 3.79, 0)
            else:
                louvre(p, a, b, s, W, 3.46, 3.81)
                for xx in (a, b):
                    p.box("Groove", xx - .007, xx + .007, *skin, 1.47, 3.9, 0)
                hinges_and_handle(p, a, b, s, W)
                p.text("Lining", "THIRD", ((a + b) / 2, s * (W + .005), WAIST - .085), .1, s)
        for n, (k, a, b) in enumerate(leaves):
            d = Part(c, f"Door{n}{'R' if s < 0 else 'L'}", (a, s * W, 0))
            w = b - a - .012
            ya, yb = sorted((-s * .07, 0))
            d.box("Paint", .006, w, ya, yb, 1.795, 2.58, .008)
            d.box("Paint", .006, w, ya, yb, 3.40, 3.47, .004)
            d.box("Paint", .006, w, ya, yb, 3.765, 3.795, .004)
            frame(d, "Teak", .006, w, 2.57, 3.41, *sorted((-s * .055, -s * .004)), .07, .075)
            louvre(d, .006, w, s, 0, 3.46, 3.78)
            d.box("Teak", .02, w - .014, *sorted((-s * .07, -s * .085)), 1.81, 2.57, .004)
            d.box("Glass", .05, w - .05, *sorted((-s * .05, -s * .045)), 2.6, 3.38, 0)
            for z in (WAIST - .2, WAIST + .03):
                d.box("Lining", .07, w - .07, *sorted((0, s * .0045)), z, z + .014, 0)
            d.text("Lining", "GUARD" if n in (0, 3) else "THIRD", (w / 2, s * .005, WAIST - .085), .1, s)
            hinges_and_handle(d, 0, w, s, 0)
            d.done()
            p.tube("Brass", [(b + .09, o, 2.2), (b + .09, o + s * .06, 2.22), (b + .09, o + s * .06, 2.94), (b + .09, o, 2.96)], .014)
        p.box("Lining", -L + .06, L - .06, *skin, 1.5, 1.514, 0)
        for x in (-L + .06, L - .074):
            p.box("Lining", x, x + .014, *skin, 1.5, WAIST - .2, 0)
        # solebar, a footboard the length of the coach, and the steps below the doors
        p.box("Black", -L, L, *sorted((s * (W - .2), s * (W - .12))), 1.05, 1.42, .01)
        p.box("Black", -L + .05, L - .05, *sorted((s * (W - .1), s * (W + .1))), 1.33, 1.37, .006)
        for x in span(-L + .4, L - .4, 1.5):
            p.box("Black", x - .03, x + .03, *sorted((s * (W - .14), s * (W + .05))), 1.2, 1.34, .004)
        for k, a, b in bays:
            if k == "D":
                p.box("Black", a + .05, b - .05, *sorted((s * (W - .06), s * (W + .12))), .92, .96, .006)
                for x in (a + .14, b - .14):
                    p.box("Black", x - .02, x + .02, *sorted((s * (W - .14), s * (W - .1))), .93, 1.3, .004)
        # trussing of angle iron
        y = s * 1.06
        for d in (-1, 1):
            p.tube("Black", [(d * 4.3, y, 1.12), (d * 1.9, y, .64)], .045, 4)
            p.box("Black", d * 1.9 - .05, d * 1.9 + .05, y - .05, y + .05, .6, 1.3, .006)
        p.box("Black", -1.95, 1.95, y - .045, y + .045, .6, .69, .006)
        # the benches: pairs facing across every window, with a door bay between the sets
        for k, a, b in bays:
            if k == "W":
                x = (a + b) / 2
                for d in (-1, 1):
                    q0, q1 = sorted((s * .42, s * 1.4))
                    p.box("Seat", *sorted((x + d * .24, x + d * .64)), q0, q1, 2.2, 2.36, .04)
                    p.box("Teak", *sorted((x + d * .30, x + d * .62)), q0 + .04, q1 - .04, 1.79, 2.2, .01)
                    p.box("Seat", *sorted((x + d * .62, x + d * .70)), q0, q1, 2.3, 2.98, .03)
                    p.box("Teak", *sorted((x + d * .60, x + d * .72)), q0 - .01, q1, 2.98, 3.03, .012)
        p.tube("Brass", [(-7.1, s * 1.2, 3.42), (7.1, s * 1.2, 3.42)], .016)
        # gutters, and the long strips that keep the rain off the doors
        p.box("RoofGrey", -L - .03, L + .03, *sorted((s * (W + .0), s * (W + .05))), TOP - .03, TOP + .03, .008)
        for t, e in ((.62, 7.9), (.98, 7.4)):
            p.tube("RoofGrey", [(x, s * 1.6 * math.cos(t + .12 * (x / L) ** 2 * -1), TOP + .56 * math.sin(t + .12 * (x / L) ** 2 * -1)) for x in span(-e, e, 1.3)], .018, 5)
    # under the floor: gas reservoirs, battery box and brake cylinder
    for y in (-.5, .5):
        p.cyl("Black", (.9, y, .86), .2, 2.3, "x", seg=20, bevel=.05)
    p.box("Black", -1.7, -.55, .45, 1.0, .66, 1.25, .03)
    p.rivets("Black", [(x, 1.0, z) for x in span(-1.62, -.63, .16) for z in (.72, 1.18)], (0, 1, 0), .014)
    p.cyl("Black", (-1.1, -.55, .9), .24, .5, "z", seg=20, bevel=.03)
    for x, d in ((-L, -1), (L, 1)):
        a, b = sorted((x, x - d * .07))
        half = [(W * math.cos(t), TOP + .54 * math.sin(t)) for t in span(0, PI, PI / 28)]
        p.prism("Paint", half + [(-W, Z0), (W, Z0)], a, b, "x", .008)
        # the gangway: a frame, and bellows in folds
        for k in range(6):
            p.box("Rubber", *sorted((x + d * .05 * k, x + d * (.05 * k + .035))), -.5 - .03 * (k % 2), .5 + .03 * (k % 2), 1.45, 3.72 + .03 * (k % 2), .02)
        p.box("Black", *sorted((x + d * .3, x + d * .33)), -.56, .56, 1.42, 3.78, .012)
        buffers(p, x, d, 1.2, "Black", 1.35)
        for y in (-1.25, 1.25):
            p.cyl("LampBody", (x + d * .07, y, 3.42), .07, .17, seg=12, bevel=.015)
            p.cyl("LampRed", (x + d * .145, y, 3.42), .045, .02, "x", seg=12)
        for z in (1.8, 2.12, 2.44, 2.76, 3.08, 3.4, 3.7):  # steps up to the roof, and their rails
            p.box("Black", *sorted((x, x + d * .1)), -1.12, -.86, z, z + .025, .004)
        for y in (-1.2, -.76):
            p.tube("Black", [(x, y, 1.7), (x + d * .07, y, 1.75), (x + d * .07, y, 3.75), (x, y, 3.8)], .014, 6)
        for y in (-.68, .68):
            p.tube("Brass", [(x, y, 2.1), (x + d * .07, y, 2.14), (x + d * .07, y, 2.9), (x, y, 2.94)], .016, 6)
    p.box("Wood", -L + .08, L - .08, -W + .08, W - .08, 1.72, 1.79, 0)  # the floor
    p.box("Leather", -L + .1, L - .1, -.3, .3, 1.79, 1.796, 0)  # a runner down the gangway
    p.prism("White", dome(W - .03, TOP - .04, .54, .02), -L + .07, L - .07, "x", 0, 40)  # a white ceiling
    for x in span(-6.2, 6.2, 1.55):
        p.cyl("Lamp", (x, 0, 4.4), .12, .03, seg=14)
    p.prism("RoofGrey", dome(W + .05, TOP, .6, .05), -L - .07, L + .07, "x", 0, 40)
    for x in span(-7.4, 7.4, 1.48):  # shell ventilators in a row either side of the ridge
        y = .34 if round((x + 7.4) / 1.48) % 2 else -.34
        p.lathe("RoofGrey", (x, y, TOP + .575), [(.05, 0), (.05, .05), (.12, .07), (.13, .1), (.11, .14), (.06, .17), (0, .18)], "z", 16, 50)
    p.done()
    for i, x in enumerate((-5.6, 5.6)):
        b = Part(c, f"Bogie{i}", (x, 0, 0))
        b.box("Black", -.25, .25, -1.1, 1.1, .75, 1.0, .03)
        for s in (-1, 1):
            y = s * 1.12
            b.prism("Black", [(-1.95, .58), (-1.72, .86), (1.72, .86), (1.95, .58), (1.55, .5), (.75, .6), (.5, .38), (-.5, .38), (-.75, .6), (-1.55, .5)], y - .03, y + .03, "y", .006)
            b.box("Black", -1.72, 1.72, y - .07, y + .07, .84, .88, .006)
            b.rivets("Black", [(x_, y + s * .03, .79) for x_ in span(-1.6, 1.6, .2)], (0, s, 0), .016)
            for xx in (-1.35, 1.35):
                b.box("Black", xx - .16, xx + .16, *sorted((y, s * 1.3)), .34, .7, .03)
                b.box("Black", xx - .1, xx + .1, *sorted((s * 1.29, s * 1.33)), .42, .6, .015)
                for k in range(5):  # leaf springs, bowed, above the boxes
                    h = .5 - .08 * k
                    q = span(-h, h, h / 4)
                    leaf = [(xx + t, .74 - k * .026 + .3 * t * t) for t in q]
                    b.prism("Black", [(u, z + .022) for u, z in leaf] + leaf[::-1], *sorted((s * 1.19, s * 1.28)), "y", 0)
            for xx in (-.2, .2):
                b.lathe("Black", (xx, s * 1.17, .44), [(.1 if k % 2 else .07, k * .03) for k in range(13)], "z", 12, 80)
            b.box("Black", -.36, .36, *sorted((s * 1.08, s * 1.28)), .36, .43, .012)
        o = b.done()
        for j, xx in enumerate((-1.35, 1.35)):
            wheelset(c, f"Axle{i}{j}", xx, .53, 0, "Wheel", parent=o, disc=True)


def louvre(p, a, b, s, W, z0, z1):
    """The hooded ventilator over a door."""
    p.box("Paint", a + .01, b - .01, *sorted((s * (W - .06), s * (W - .02))), z0, z1, .004)
    for z in span(z0 + .04, z1 - .07, .055):
        p.prism("Paint", [(s * (W - .03), z + .05), (s * (W + .018), z), (s * (W + .018), z + .014), (s * (W - .03), z + .064)], a + .05, b - .05, "x")


def hinges_and_handle(p, a, b, s, W):
    for z in (1.62 if W else 1.86, 2.3, 3.62):
        p.box("Black", a - .03, a + .05, *sorted((s * (W - .01), s * (W + .02))), z, z + .05, .004)
    p.tube("Brass", [(b - .07, s * W, 2.2), (b - .07, s * (W + .05), 2.2), (b - .2, s * (W + .05), 2.2)], .016)
    p.cyl("Brass", (b - .07, s * (W + .005), 2.2), .035, .02, "y", seg=12)


# --- goods stock -----------------------------------------------------------

def chassis(p, L, xs, beam="Black", steel=True, hose=True, brake=True):
    """The underframe of a wagon: solebars outside the wheels, W-irons, axleboxes under leaf springs, and a brake lever."""
    for s in (-1, 1):
        a, b = sorted((s * 1.1, s * 1.2))
        p.box(beam, -L, L, a, b, 1.03, 1.32, .01)
        if steel:  # a rolled channel: flanges top and bottom
            for z in (1.03, 1.29):
                p.box(beam, -L, L, *sorted((s * 1.1, s * 1.25)), z, z + .03, .004)
        p.rivets(beam, [(x, s * 1.2, z) for x in span(-L + .15, L - .1, .45) for z in (1.11, 1.24)], (0, s, 0), .02)
        for x in xs:
            y = s * 1.14
            p.prism("Black", [(x - .42, 1.06), (x - .13, .4), (x + .13, .4), (x + .42, 1.06), (x + .32, 1.06), (x + .1, .62), (x - .1, .62), (x - .32, 1.06)], y - .02, y + .02, "y")
            p.box("Black", x - .2, x + .2, y - .015, y + .015, .36, .41, .004)
            p.box("Black", x - .13, x + .13, *sorted((y, s * 1.34)), .4, .68, .03)  # the axlebox and its lid
            p.box("Black", x - .09, x + .09, *sorted((s * 1.33, s * 1.365)), .43, .58, .012)
            p.box("Black", x - .07, x + .07, s * 1.27 - .07, s * 1.27 + .07, .66, .94, .01)
            for k in range(6):  # the spring: each leaf curves up to its ends
                h = .58 - .085 * k
                q = span(-h, h, h / 5)
                leaf = [(x + t, .84 - k * .03 + .42 * t * t) for t in q]
                p.prism("Black", [(u, z + .026) for u, z in leaf] + leaf[::-1], s * 1.27 - .05, s * 1.27 + .05, "y", 0)
            for e in (-.57, .57):
                p.box("Black", x + e - .035, x + e + .035, s * 1.27 - .06, s * 1.27 + .06, .94, 1.06, .01)
        if brake:
            e = xs[0]
            p.prism("Black", [(-.3, 1.03), (-.22, 1.03), (0, .6), (.22, 1.03), (.3, 1.03), (.05, .5), (-.05, .5)], s * 1.0 - .02, s * 1.0 + .02, "y")
            p.cyl("Black", (0, s * 1.1, .58), .06, .4, "y", seg=14, bevel=.01)
            p.tube("Steel", [(0, s * 1.36, .6), (e * .55, s * 1.42, .76), (e * .95, s * 1.43, .88), (e + .55, s * 1.43, .88)], .027)
            p.box("Black", e + .3, e + .34, s * 1.4 - .03, s * 1.4 + .03, .62, 1.05, .006)
            for x in (xs[0], xs[-1]):
                d = -.64 if x > 0 else .64
                p.tube("Black", [(0, s * .95, .66 if x > 0 else .5), (x + d, s * .9, .56)], .028)
                p.box("Black", x + d - .05, x + d + .05, s * .86 - .07, s * .86 + .07, .3, .78, .02)
    for y in (-.45, .45):
        p.box("Black", -L, L, y - .05, y + .05, 1.05, 1.3, 0)
    for d in (1, -1):
        buffers(p, d * L, d, 1.2, beam, 1.3, hose)


def lettering(p, rows, y):
    """Painted on both sides: white, shaded in black. Rows of [words, x, height above the rail, size]; x runs left to right."""
    for s in (-1, 1):
        for words, x, z, h in rows:
            p.text("Black", words, (-s * x - s * h * .07, s * (y + .003), z - h * .07), h, s)
            p.text("White", words, (-s * x, s * (y + .006), z), h, s)


def planks(p, mat, x0, x1, y0, y1, z0, z1, n, seed):
    r = random.Random(seed)
    h = (z1 - z0) / n
    for k in range(n):
        j = r.uniform(-.006, .006)
        p.box(mat, x0, x1, y0 + j, y1 + j, z0 + k * h + .007, z0 + (k + 1) * h - .007, .012)


def m_open_wagon(c):
    """A colliery's own wagon, after the Gloucester company's photograph of Warwick Gas Light No. 6: inside it is 15 ft 6 in by
    6 ft 11 in by 4 ft. The corner plates and lettering are after the Charles Roberts wagon at the Midland Railway Centre."""
    L, W, Z, T = 2.83, 1.285, 1.36, 2.77
    p = Part(c, "Body")
    chassis(p, L, (1.576, -1.576), "WagonGrey", False, False)
    p.box("WoodGrey", -L, L, -W + .05, W - .05, 1.3, Z + .03, .006)
    for s in (-1, 1):
        o = s * W
        planks(p, "WagonGrey", -L, -.62, *sorted((s * (W - .085), o)), Z - .04, T, 7, 5 + s)
        planks(p, "WagonGrey", .62, L, *sorted((s * (W - .085), o)), Z - .04, T, 7, 6 + s)
        planks(p, "WagonGrey", -.61, .61, *sorted((s * (W - .085), o)), Z - .04, T - .2, 6, 8 + s)  # the door, under a fixed top plank
        p.box("WagonGrey", -.62, .62, *sorted((s * (W - .085), o)), T - .19, T, .01)
        planks(p, "WagonGrey", *sorted((s * (L - .085), s * L)), -W + .08, W - .08, Z - .04, T, 7, 9 + s)
        for x in (-L, L):  # the corners are plated round
            d = 1 if x > 0 else -1
            p.box("Iron", *sorted((x + d * .016, x - d * .36)), *sorted((o - s * .02, o + s * .016)), Z - .03, T + .01, .006)
            p.box("Iron", *sorted((x - d * .02, x + d * .016)), *sorted((o + s * .016, o - s * .36)), Z - .03, T + .01, .006)
            p.rivets("Iron", [(x - d * e, o + s * .016, z) for e in (.06, .3) for z in span(Z + .06, T, .2)], (0, s, 0), .022)
            p.rivets("Iron", [(x + d * .016, o - s * e, z) for e in (.06, .3) for z in span(Z + .06, T, .2)], (d, 0, 0), .022)
        for x in (-.7, .7):  # knees beside the door
            p.box("Iron", x - .045, x + .045, *sorted((o - s * .01, o + s * .04)), 1.02, T, .008)
            p.rivets("Iron", [(x, o + s * .04, z) for z in span(Z + .05, T, .2)], (0, s, 0), .02)
        for x in (-.42, .42):  # and its hinges, on a bar along the bottom
            p.box("Iron", x - .04, x + .04, *sorted((o - s * .01, o + s * .03)), 1.26, T - .22, .006)
            p.rivets("Iron", [(x, o + s * .03, z) for z in span(Z + .05, T - .25, .2)], (0, s, 0), .018)
        p.tube("Iron", [(-.58, o + s * .05, 1.29), (.58, o + s * .05, 1.29)], .03, 8)
        for x in (-.6, .6):
            p.box("Iron", x - .05, x + .05, *sorted((o, o + s * .05)), T - .3, T - .16, .01)
        for d in (-1, 1):
            p.prism("Iron", [(d * (L - .42), T - .03), (d * (L - .32), T - .03), (d * .82, Z), (d * .72, Z)][::d], *sorted((o - s * .004, o + s * .018)), "y")
            p.rivets("Iron", [(d * (.77 + (L - .37 - .77) * t), o + s * .018, Z + (T - .03 - Z) * t) for t in span(.05, .98, .15)], (0, s, 0), .018)
        for y in (-.5, .5):  # stout posts behind the buffers
            p.box("WagonGrey", *sorted((s * L, s * (L + .11))), y - .085, y + .085, .98, T - .02, .015)
            p.rivets("Iron", [(s * (L + .11), y, z) for z in span(Z + .05, T, .2)], (s, 0, 0), .02)
        p.box("White", *sorted((s * 1.5, s * 2.2)), *sorted((o, o + s * .004)), Z + .03, Z + .05, 0)
    lettering(p, [["GULL", -1.55, 2.26, .42], ["HAVEN", 0, 2.26, .37], ["COAL", 1.55, 2.26, .42], ["ELDERWICK", 1.62, 1.62, .2]], W + .03)
    p.done()
    p = Part(c, "Load")
    p.box("CoalHeap", -L + .09, L - .09, -W + .09, W - .09, 1.42, 2.5, .05)
    r = random.Random(11)
    for i in range(360):
        x, y = r.uniform(-L + .17, L - .17), r.uniform(-W + .17, W - .17)
        z = 2.53 + .4 * (1 - (y / 1.28) ** 2) * (1 - (x / 2.95) ** 4) + r.uniform(-.05, .05)
        p.ball("Coal", (x, y, z), r.uniform(.07, .16), (1, r.uniform(.6, 1), r.uniform(.55, .9)), 1, .3, i)
    p.done()
    for i, x in enumerate((1.576, -1.576)):
        wheelset(c, f"Axle{i}", x, .53, 8, "Wheel")


def m_van(c):
    """After the Great Western's ventilated goods van No. 101720, a Mink A, at Didcot."""
    L, W, Z, T = 2.80, 1.33, 1.32, 3.57
    p = Part(c, "Body")
    chassis(p, L, (1.55, -1.55))
    for d in (-1, 1):                                            # hollow between the doors, where the goods go
        p.box("VanBrown", *sorted((d * .93, d * (L - .05))), -W + .05, W - .05, Z - .02, T, .01)
    p.box("WoodGrey", -.93, .93, -W + .02, W - .02, Z - .02, Z + .04, 0)
    p.box("VanBrown", -.93, .93, -W + .02, W - .02, T - .06, T, 0)
    leaves = []
    for s in (-1, 1):
        o = s * W
        side = sorted((s * (W - .06), o))
        for a, b in ((-L, -.93), (.93, L)):
            planks(p, "VanBrown", a, b, *side, Z, T, 11, 25 + s + int(a))
        planks(p, "VanBrown", *sorted((s * (L - .06), s * L)), -W + .05, W - .05, Z, T + .04, 11, 29 + s)
        p.box("VanBrown", -L, L, *sorted((o - s * .02, o + s * .05)), T - .06, T + .02, .008)
        p.box("VanBrown", -L, L, *sorted((o - s * .02, o + s * .03)), Z - .02, Z + .06, .006)
        for x in (-L + .035, -1.84, -.93, .93, 1.84, L - .035):  # the iron frame stands outside the boards
            p.box("VanBrown", x - .035, x + .035, *sorted((o - s * .01, o + s * .07)), Z - .02, T, .008)
            p.box("VanBrown", x - .07, x + .07, *sorted((o - s * .01, o + s * .018)), Z, T, .004)
            p.rivets("VanBrown", [(x + e, o + s * .018, z) for e in (-.052, .052) for z in span(Z + .1, T - .05, .2)], (0, s, 0), .014)
        for d in (-1, 1):
            p.prism("VanBrown", [(d * 2.74, T - .05), (d * 2.64, T - .05), (d * .98, Z + .05), (d * 1.08, Z + .05)][::-d], *sorted((o - s * .004, o + s * .05)), "y")
            # a pair of doors, each in a frame with one brace
            h = d * .9                                                       # its hinge, which is the origin of the door
            g = Part(c, f"Door{len(leaves)}", (h, o, 0))
            leaves.append(g)
            a, b = sorted((d * .012 - h, d * .89 - h))
            planks(g, "VanBrown", a, b, *sorted((-s * .07, -s * .015)), Z + .05, T - .07, 11, 41 + d)
            for q in ((a, a + .09, Z + .06, T - .08), (b - .09, b, Z + .06, T - .08), (a, b, Z + .06, Z + .19), (a, b, T - .2, T - .08)):
                g.box("VanBrown", q[0], q[1], *sorted((-s * .08, s * .02)), q[2], q[3], .008)
            g.prism("VanBrown", [(d * .12 - h, T - .2), (d * .21 - h, T - .2), (d * .79 - h, Z + .19), (d * .70 - h, Z + .19)][::-d], *sorted((-s * .03, s * .015)), "y")
            for z in (Z + .3, 2.45, T - .3):
                g.box("Iron", *sorted((d * .7 - h, d * .89 - h)), *sorted((0, s * .035)), z - .03, z + .03, .006)
                p.box("Iron", *sorted((d * .89, d * .96)), *sorted((o, o + s * .035)), z - .03, z + .03, .006)
            g.tube("Iron", [(d * .015 - h, s * .05, 2.32), (d * .14 - h, s * .05, 2.32)], .028)
            if d > 0:                                                        # the catch goes with one of them
                g.cyl("Iron", (-h, s * .05, 2.32), .06, .05, "y", seg=14, bevel=.01)
                g.tube("Iron", [(.02 - h, s * .05, 2.2), (.03 - h, s * .05, 1.95), (.02 - h, s * .05, 1.4)], .014, 6)
        # the ends: two posts with a brace either side, and hooded ventilators under the roof
        e = s * L
        for y in (-W + .04, -.45, .45, W - .04):
            p.box("VanBrown", *sorted((e - s * .01, e + s * .07)), y - .035, y + .035, 1.0 if abs(y) < 1 else Z, 3.95 if abs(y) < 1 else T, .008)
            p.rivets("VanBrown", [(e + s * .07, y, z) for z in span(Z + .1, T, .2)], (s, 0, 0), .014)
        for k in (-1, 1):
            p.prism("VanBrown", [(k * .5, 3.2), (k * .58, 3.2), (k * 1.27, Z + .05), (k * 1.19, Z + .05)][::-k * s], *sorted((e, e + s * .045)), "x")
            a, b = sorted((k * .5, k * 1.26))
            p.box("VanBrown", *sorted((e, e + s * .11)), a, b, 3.16, 3.6, .02)
            p.box("Black", *sorted((e + s * .01, e + s * .1)), a + .03, b - .03, 3.145, 3.165, 0)
    for x in (-L, L - .06):
        p.prism("VanBrown", under_roof(W, W + .1, T, .42, T - .04), x, x + .06)
    p.prism("RoofGrey", arch(W + .1, T, .42, .045, 26), -L - .09, L + .09, sharp=30)
    for x in (-L - .07, L + .07):
        p.prism("VanBrown", arch(W + .11, T - .03, .42, .05, 26), x - .025, x + .025, sharp=30)
    lettering(p, [["E", -1.38, 2.93, .46], ["G", 1.38, 2.93, .46], ["VENTILATED", -2.3, 2.28, .1], ["12 Tons", 2.27, 1.52, .13]], W + .008)
    p.done()
    for g in leaves:
        g.done()
    r = random.Random(12)
    F = Z + .04
    q = Part(c, "Load0")                                         # what it carries: a case, two sacks, a cask and a hamper
    q.box("Wood", -.84, -.1, .2, .95, F, F + .78, .02)
    for z in (.1, .58):
        q.box("WoodGrey", -.87, -.07, .17, .98, F + z, F + z + .1, .01)
    q.done()
    q = Part(c, "Load1")
    for x, z, t in ((.34, .28, .0), (.56, .72, .2)):
        q.ball("Sack", (x, .55, F + z), .3, (1.25, 1.15, .95), 2, .05, 3)
    q.done()
    q = Part(c, "Load2")
    q.lathe("Wood", (.45, -.55, F), [(0, 0), (.27, 0), (.33, .2), (.35, .42), (.33, .64), (.27, .84), (.25, .84), (.25, .8), (0, .8)], "z", 22, 40)
    for z, a in ((.1, .305), (.28, .345), (.56, .345), (.74, .305)):
        q.lathe("Iron", (.45, -.55, F + z), [(a, -.035), (a + .012, -.035), (a + .012, .035), (a, .035)], "z", 22)
    q.done()
    q = Part(c, "Load3")
    q.box("Wicker", -.86, -.08, -.9, -.3, F, F + .58, .05)
    q.box("Wicker", -.88, -.06, -.92, -.28, F + .5, F + .62, .03)
    for x in (-.68, -.26):
        q.box("Leather", x - .035, x + .035, -.93, -.27, F + .05, F + .635, .005)
    q.done()
    for i, x in enumerate((1.55, -1.55)):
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


def tree(c, seed, height, spread, trunk, kind, far=1):
    """Twisted-wire armature dressed with torn foliage flakes, the way a modeller builds one.
    With `far`, the same tree with that many times fewer and larger flakes, for the distance and for shadows."""
    r = random.Random(seed)
    p = Part(c, "Tree")
    tips = []
    bark = "BirchBark" if kind == "birch" else "Bark"
    rise = {"poplar": 1.5, "birch": .8}.get(kind, .55)

    def limb(at, d, length, rad, depth):
        pts, q, dd = [at], at.copy(), d.normalized()
        for _ in range(4):
            dd = (dd + Vector((r.gauss(0, .16), r.gauss(0, .16), r.gauss(.05, .1)))).normalized()
            q = q + dd * length / 4
            pts.append(q.copy())
        for i in range(4 if depth < (4 if far == 1 else 2) else 0):  # the finest twigs are hidden by foliage
            p_r = rad * (1 - .13 * i)
            p.tube(bark, [pts[i], pts[i + 1]], p_r, 7 if depth < 2 else 4)
        if depth >= 2:
            tips.extend((pts[k], depth) for k in (2, 3, 4))
        if depth < 4:
            for k in range(r.randint(3, 4) if depth else 6):
                base = pts[r.randint(2, 4)]
                side = Vector((r.gauss(0, 1), r.gauss(0, 1), r.uniform(-.1, .5))).normalized()
                limb(base, dd * rise + side * spread, length * r.uniform(.52, .74), rad * .55, depth + 1)

    if kind == "spruce":  # whorls of boughs that droop and lift again at their ends, close together at a pointed top
        for k in range(6):
            p.tube("Bark", [(0, 0, -.4 + k * height / 6), (0, 0, -.35 + (k + 1) * height / 6)], .02 + .24 * (1 - k / 6) ** 1.1, 7)
        rows = 30
        for k in range(rows):
            f = (k + r.uniform(-.2, .2)) / rows
            z = height * (.10 + .895 * f)
            reach = spread * (1 - f) ** .8 * r.uniform(.8, 1.12) + .1
            for j in range(9 if f < .8 else 5):
                a = r.uniform(0, TAU)
                for m in range(1, 6):
                    q = reach * m / 5
                    tips.append((Vector((q * math.cos(a), q * math.sin(a), z - q * .42 + .07 * q * q + r.gauss(0, .04))), 4))
    elif kind == "conifer":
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
        limb(Vector((0, 0, -.4)), Vector((0, 0, 1)), height * (.5 if kind == "poplar" else .42), trunk, 0)
        if kind == "willow":  # long switches hanging from every twig
            ends = [q for q, _ in tips]
            tips = []
            for q in ends:
                out = Vector((q.x, q.y, 0)) * .05
                for m in range(7):
                    z = q.z - m * max(q.z - .9, .3) / 7 * r.uniform(.7, 1.0)
                    tips.append((Vector((q.x, q.y, z)) + out * m + Vector((r.gauss(0, .05), r.gauss(0, .05), 0)), 4))
    t = bmesh.new()
    n = {"conifer": 5600, "spruce": 5600, "willow": 5200, "birch": 2300}.get(kind, 3800)
    sz = {"conifer": .15, "spruce": .16, "willow": .15, "birch": .17, "poplar": .19}.get(kind, .225)
    top = max(q.z for q, _ in tips)
    sz *= far ** .5 * (1.08 if far > 1 else 1)
    for _ in range(n // far):
        q, _d = r.choice(tips)
        j = {"conifer": .15, "spruce": .12, "willow": .12, "birch": .3, "poplar": .26}.get(kind, .42)
        o = q + Vector((r.gauss(0, j), r.gauss(0, j), r.gauss(0, j * .7)))
        u = Vector((r.gauss(0, 1), r.gauss(0, 1), r.gauss(0, .6))).normalized()
        w = u.cross(Vector((r.gauss(0, 1), r.gauss(0, 1), r.gauss(0, 1)))).normalized()
        a, b = sz * r.uniform(.6, 1.3), sz * r.uniform(.5, 1)
        nn = u.cross(w) * a * .3
        if kind == "spruce":  # a spray of needles, long and narrow, lying out along its bough and hanging a little
            out = math.atan2(q.y, q.x) + r.gauss(0, .55)
            u = Vector((math.cos(out), math.sin(out), r.gauss(-.28, .22))).normalized()
            w = u.cross(Vector((r.gauss(0, .5), r.gauss(0, .5), 1))).normalized()
            a, b = a * 1.9, b * .55
            nn = Vector((0, 0, -b * .5))
        v = [t.verts.new(o + e) for e in (u * -a, w * -b + nn, u * a, w * b + nn)]
        t.faces.new(v)
    p.take(t, "Conifer" if kind in ("conifer", "spruce") else "Leaves", True, False, 180)
    p.done()


def m_tree0(c):
    tree(c, 4, 12.5, .95, .34, "broad")


def m_tree1(c):
    tree(c, 9, 10.0, 1.15, .28, "broad")


def m_tree2(c):
    tree(c, 6, 13.5, 3.0, .2, "conifer")


def m_tree0_far(c):
    tree(c, 4, 12.5, .95, .34, "broad", 6)


def m_tree1_far(c):
    tree(c, 9, 10.0, 1.15, .28, "broad", 6)


def m_tree2_far(c):
    tree(c, 6, 13.5, 3.0, .2, "conifer", 6)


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


def figure(c, coat, legs, hat, pose, case=False, skirt=False, arms=True, hair="Leather", skin="Skin"):
    from people import person

    def carry(p):                         # a suitcase, or a handbag
        if case:
            p.box("Leather", -.2, .3, .18, .31, .4, .74, .02), p.box("CoatTan", -.206, -.15, .175, .315, .395, .445, .01), p.box("CoatTan", .25, .306, .175, .315, .395, .445, .01)
            p.tube("Leather", [(-.05, .245, .74), (-.02, .245, .81), (.12, .245, .81), (.15, .245, .74)], .015, 5)
        else:
            p.box("BoatBlue", -.06, .17, .215, .29, .56, .74, .02), p.tube("BoatBlue", [(-.03, .25, .74), (.02, .25, .82), (.09, .25, .82), (.14, .25, .74)], .012, 5)
            p.box("Brass", .03, .08, .205, .3, .72, .75, .004)
    person(c, "Figure", (0, 0, 0), coat, legs, hat, skirt=skirt, arms=arms, hair=hair, skin=skin, carry=carry if case or skirt else None).done()


def m_figure0(c):
    figure(c, "CoatNavy", "CoatNavy", "cap", .12)


def m_railwayman(c):  # his right arm is a model of its own, so that it can be raised
    figure(c, "CoatNavy", "CoatNavy", "cap", .06, arms=1)


def m_arm(c):  # hangs down from the shoulder at the origin
    from people import ARM_L, arm, hang
    p = Part(c, "Arm")
    p.cast = True
    hang(p, ARM_L, 0)
    arm(p, "CoatNavy", (0, 0, 0), (0, 0, -.55))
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
    figure(c, "CoatRed", "CoatGrey", "CoatNavy", .05, False, True, hair="Straw")


def m_figure3(c):
    figure(c, "FairGreen", "CoatGrey", "CoatGrey", .0, True, skin="CastWalnut", hair="Black")


def sitting(c, coat, legs, hat, skirt=False, hair="Leather", skin="Skin"):  # the origin is where they sit
    from people import seated
    p = Part(c, "Figure")
    seated(p, (0, 0, 0), coat, "White" if skirt else legs, hair, 1.0, (.3, -.2), 0, hat, skin=skin, skirt=skirt)
    p.done()


def m_sitting1(c):
    sitting(c, "CoatTan", "CoatGrey", "Leather")


def m_sitting2(c):
    sitting(c, "CoatRed", "CoatGrey", "CoatNavy", True, "Straw")


def m_sitting3(c):
    sitting(c, "FairGreen", "CoatGrey", "CoatGrey", False, "Black", "CastWalnut")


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

def coupled_rods(c, xs, r, crank, cyl_x, rod, z_cyl, y=1.09, parent=None, tag="", inside=False):
    for s, n in ((1, "L"), (-1, "R")):
        q = Part(c, "Coupling" + n + tag, (0, s * y, r), parent)
        for a, b in zip(xs, xs[1:]):
            q.box("Steel", a, b, -.028, .028, -.06, .06, .012)
        for x in xs:
            q.cyl("Steel", (x, 0, 0), .125, .09, "y", seg=20, bevel=.012)
        q.done()
        if inside:  # the cylinders are between the frames, and the rest of the motion with them
            continue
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


def m_saddle(c):
    """After Peckett & Sons' 0-6-0 saddle tanks for works and docks, from photographs of Nos. 2000, 1636 "Fonmon" and 1940
    "Henbury". Wheels of 3 ft 7 in and a wheelbase of 10 ft fix the scale. The middle wheel is at the origin."""
    p = Part(c, "Body")
    F, B, Z, W = 3.85, -3.95, 1.5, 1.25  # the buffer beams, the running plate, and half the width of the cab
    zb, zt, R = 2.2, 2.43, 1.07  # the middle of the boiler, and the middle and radius of the tank

    for y in (-.56, .56):
        p.box("Black", B + .1, F, y - .04, y + .04, .62, Z - .05, .01)
    p.box("Black", B, F, -1.38, 1.38, Z - .05, Z, .01)
    for x, d in ((F, 1), (B, -1)):
        buffers(p, x, d, 1.21, "Red", 1.4)
        p.box("Red", *sorted((x, x + d * .115)), -1.4, 1.4, .68, Z, .012)
        p.rivets("Red", [(x + d * .12, y, z) for y in span(-1.32, 1.32, .132) for z in (.74, 1.42)], (d, 0, 0), .016)

    # the boiler rides low, with daylight between it and the running plate; smokebox with a flared foot
    p.cyl("Paint", (.45, 0, zb), .62, 4.2, "x", seg=48)
    for x in (-.6, .6, 1.8):
        p.cyl("Paint", (x, 0, zb), .632, .07, "x", seg=48)
    p.box("Paint", -1.6, -.75, -.62, .62, Z, 2.5, .05)
    a = [(.72 * math.cos(t), zb + .05 + .72 * math.sin(t)) for t in span(0, PI, PI / 24)]
    foot = [(-.72, 1.95), (-.75, 1.75), (-.82, 1.6), (-.95, Z)]
    p.prism("SmokeboxBlack", a + foot + [(-y, z) for y, z in foot[::-1]], 2.3, 3.46, "x", .015)
    p.rivets("SmokeboxBlack", [(3.46, .67 * math.cos(t), zb + .05 + .67 * math.sin(t)) for t in span(-.2, PI + .2, .16)], (1, 0, 0), .014)
    p.lathe("SmokeboxBlack", (3.46, 0, zb + .02), [(.56, 0), (.56, .03), (.5, .05), (.4, .09), (.2, .13), (0, .14)], "x", 44)
    for z in (.2, -.2):
        p.box("Black", 3.5, 3.57, -.6, .2, zb + z - .025, zb + z + .05, .01)
    p.tube("Black", [(3.55, -.6, zb - .25), (3.55, -.6, zb + .3)], .03, 8)
    p.cyl("Steel", (3.62, 0, zb + .02), .045, .1, "x", seg=14, bevel=.012)
    for t, k in ((-1.9, .2), (-.5, .17)):
        p.tube("Steel", [(3.65, 0, zb + .02), (3.67, k * math.cos(t), zb + .02 + k * math.sin(t))], .015)

    # the saddle tank: as long as the boiler, round on top, tucked in below, its front flush with the smokebox
    out = [(R * math.cos(t), zt + R * math.sin(t)) for t in span(0, PI, PI / 32)]
    tuck = [(-R, 2.26), (-R + .03, 2.19), (-R + .1, 2.15), (-.76, 2.15)]
    inner = [(-.745 * math.cos(t), zb + .05 + .745 * math.sin(t)) for t in span(0, PI, PI / 24)]
    p.prism("Paint", out + tuck + inner + [(-y, z) for y, z in tuck[::-1]], -1.52, 3.42, "x", .02, sharp=30)
    for x in (.1, 1.75):  # the joints between its plates
        p.rivets("Paint", [(x + e, R * math.cos(t), zt + R * math.sin(t)) for e in (-.05, .05) for t in span(-.1, PI + .1, .09)], (0, 0, 1), .011)
    p.rivets("Paint", [(3.34, R * math.cos(t), zt + R * math.sin(t)) for t in span(-.1, PI + .1, .09)], (0, 0, 1), .011)
    ring = [(.98 * math.cos(t), zt + .98 * math.sin(t)) for t in span(0, PI, .08)]
    p.tube("Lining", [(3.42, .98, 2.25)] + [(3.42, y, z) for y, z in ring] + [(3.42, -.98, zt), (3.42, -.98, 2.25)], .012, 6)
    top = zt + R
    p.lathe("SmokeboxBlack", (2.88, 0, top), [(.4, -.1), (.34, .01), (.25, .07), (.21, .15), (.2, .36), (.24, .42), (.31, .46), (.31, .5), (.24, .52), (.17, .5), (.16, .2), (0, .2)], "z", 40, 50)
    p.lathe("Paint", (1.6, 0, top), [(.26, -.06), (.26, .06), (.29, .07), (.29, .1), (.1, .13), (0, .13)], "z", 30, 40)  # the lid
    p.box("Black", 1.28, 1.36, -.08, .08, top - .02, top + .11, .01)
    p.lathe("Brass", (-.5, 0, top), [(.42, -.1), (.38, .02), (.36, .12), (.3, .19), (0, .21)], "z", 36, 50)  # the low dome over the valves
    for x in (-.62, -.38):
        p.lathe("Brass", (x, 0, top + .18), [(.07, 0), (.07, .16), (.05, .18), (.05, .1), (0, .1)], "z", 16, 50)
    p.lathe("Brass", (-1.3, .3, 3.42), [(.035, 0), (.035, .2), (.08, .24), (.08, .28), (.03, .3), (.085, .32), (.085, .54), (.05, .58), (0, .59)], "z", 18, 50)

    for s in (-1, 1):
        edge = sorted((s * 1.36, s * 1.41))
        p.box("Paint", B, F, *edge, Z - .2, Z + .01, .008)
        lined(p, B + .05, F - .05, Z - .18, Z - .01, s * 1.41, s)
        # handrails: a long one high on the tank, a short one low down in front, and one across the smokebox
        for x0, x1, t in ((-1.3, 3.1, .62), (2.2, 3.1, .06)):
            y, z = s * (R + .07) * math.cos(t), zt + (R + .07) * math.sin(t)
            p.tube("Black", [(x0, y, z), (x1, y, z)], .022, 8)
            for x in span(x0 + .1, x1, (x1 - x0 - .2) / (3 if x1 - x0 > 2 else 1)):
                p.ball("Black", (x, y, z), .038, (1, 1, 1), 1)
                p.cyl("Black", (x, y - s * .03, z), .018, .08, "y", seg=8)
        # below the tank: the reversing rod, an injector with its pipes, and sandboxes
        p.box("Red", -1.5, 1.2, *sorted((s * .78, s * .81)), 1.78, 1.84, .006)
        p.box("Paint", 1.35, 2.05, *sorted((s * .82, s * 1.28)), Z, 1.88, .025, seg=2)
        lined(p, 1.42, 1.98, Z + .05, 1.83, s * 1.28, s)
        p.cyl("Black", (1.7, s * 1.05, 1.9), .09, .06, "z", seg=16, bevel=.01)
        p.cyl("Brass", (.2, s * .95, 1.72), .07, .3, "x", seg=14, bevel=.015)
        p.tube("Copper", [(-1.5, s * 1.0, 1.98), (.45, s * 1.0, 1.98), (.6, s * 1.0, 1.9), (.6, s * .97, 1.76), (.35, s * .95, 1.72)], .035, 10)
        p.tube("Copper", [(.05, s * .95, 1.72), (-.15, s * .94, 1.7), (-.2, s * .92, 1.55), (-.2, s * .9, 1.4)], .03, 10)
        p.tube("Black", [(.95, s * .98, 2.18), (.95, s * .96, 1.8), (.9, s * .9, Z)], .03, 8)
        p.tube("SmokeboxBlack", [(2.4, s * .66, 1.95), (2.15, s * .78, 1.97), (2.12, s * .8, 2.18)], .05, 10)
        # the cab: panels to the waist either side of a doorway, and a round-cornered opening above
        y = sorted((s * (W - .05), s * W))
        for x0, x1 in ((-2.45, -1.5), (-3.9, -2.95)):
            p.box("Paint", x0, x1, *y, Z, 2.55, .008)
            lined(p, x0 + .1, x1 - .1, Z + .1, 2.45, s * W, s)
            p.rivets("Paint", [(x, s * W, z) for x in (x0 + .04, x1 - .04) for z in span(Z + .06, 2.5, .12)], (0, s, 0), .011)
        up = [(-3.9, 2.55), (-3.86, 2.68), (-3.75, 2.84), (-3.62, 3.0), (-3.53, 3.2), (-3.5, 3.4), (-3.5, 3.6), (-1.5, 3.6), (-1.5, 2.55),
              (-2.2, 2.55), (-2.2, 3.28), (-2.25, 3.4), (-2.38, 3.46), (-2.98, 3.46), (-3.11, 3.4), (-3.16, 3.28), (-3.16, 2.55)]
        p.prism("Paint", up, *y, "y", 0)
        p.box("Paint", -2.45, -1.5, *sorted((s * W, s * (W + .015))), 2.53, 2.57, .004)
        p.box("Paint", -3.9, -2.95, *sorted((s * W, s * (W + .015))), 2.53, 2.57, .004)
        for x in (-2.95, -2.45):
            p.tube("Steel", [(x, s * (W + .07), Z + .15), (x, s * (W + .07), 2.6)], .02, 6)
        p.box("Brass", -2.33, -1.61, *sorted((s * W, s * (W + .03))), 1.87, 2.19, .015)  # the number plate
        p.box("Black", -2.30, -1.64, *sorted((s * W, s * (W + .036))), 1.90, 2.16, .008)
        for z in (.62, 1.06):  # steps up to the doorway
            p.box("Black", -2.97, -2.43, *sorted((s * 1.12, s * 1.44)), z, z + .04, .008)
        p.prism("Paint", [(-3.0, Z - .1), (-3.0, .62), (-2.4, .62), (-2.4, Z - .1)], *sorted((s * 1.1, s * 1.14)), "y", 0)
        # cylinders, slide bars, brake blocks, sanding pipe
        p.cyl("Paint", (2.95, s * 1.1, .82), .32, .84, "x", seg=32, bevel=.02)
        for x in (2.62, 3.28):
            p.cyl("Lining", (x, s * 1.1, .82), .323, .02, "x", seg=32)
        for x in (2.51, 3.39):
            p.cyl("Black", (x, s * 1.1, .82), .29, .06, "x", seg=28, bevel=.012)
        p.rivets("Steel", [(3.42, s * 1.1 + .23 * math.cos(t), .82 + .23 * math.sin(t)) for t in span(0, TAU - .1, TAU / 10)], (1, 0, 0), .02)
        p.box("Black", 2.55, 3.35, *sorted((s * .58, s * 1.0)), .75, 1.35, .02)
        for z in (.68, .96):
            p.box("Steel", 1.08, 2.5, s * 1.12 - .04, s * 1.12 + .04, z - .025, z + .025, .008)
        p.box("Black", 1.02, 1.1, *sorted((s * .58, s * 1.2)), .64, Z - .05, .01)
        for x in (-1.75, 0, 1.75):
            p.box("Black", x - .78, x - .71, s * .86 - .07, s * .86 + .07, .4, .9, .02)
            p.box("Black", x - .81, x - .77, s * .8 - .03, s * .8 + .03, .6, Z - .05, .006)
        p.tube("Black", [(1.5, s * .9, Z), (1.02, s * .88, .9), (.9, s * .86, .3)], .02, 6)

    # front and back of the cab, with round windows, and the roof
    for x in (-1.55, -3.5):
        if x < -2:
            p.box("Paint", x, x + .05, -W + .03, W - .03, Z, 3.0, .006)
        p.prism("Paint", under_roof(W - .03, W + .05, 3.58, .26, 2.95), x, x + .05)
        for s in (-1, 1):
            p.lathe("Brass", (x + .025, s * .95, 3.32), [(.155, -.05), (.195, -.05), (.195, .05), (.155, .05), (.155, -.05)], "x", 26)
            for e in (-.03, .03):
                p.cyl("Glass", (x + .025 + e, s * .95, 3.32), .158, .008, "x", seg=26)
    p.box("Paint", -1.55, -1.5, -W + .03, W - .03, Z, 3.0, .006)
    p.prism("RoofBlack", arch(W + .07, 3.58, .26, .045, 24), -3.66, -1.36, sharp=30)
    for x in (-3.64, -1.38):
        p.prism("RoofBlack", arch(W + .08, 3.592, .26, .045, 24), x - .02, x + .02, sharp=30)
    # the back of the bunker, and the coal in it
    p.box("Paint", -3.9, -3.85, -W + .03, W - .03, Z, 2.72, .008)
    p.box("CoalHeap", -3.84, -3.5, -W + .07, W - .07, 2.2, 2.6, .05)
    r = random.Random(5)
    for i in range(80):
        p.ball("Coal", (r.uniform(-3.79, -3.55), r.uniform(-1.1, 1.1), 2.62 + r.uniform(-.03, .08)), r.uniform(.06, .12), (1, r.uniform(.6, 1), r.uniform(.6, .9)), 1, .28, i)
    # inside: backhead and floor
    p.box("Black", -1.72, -1.55, -.66, .66, Z, 2.9, .05)
    for y, z in ((-.3, 2.68), (.12, 2.74)):
        p.cyl("Brass", (-1.75, y, z), .1, .05, "x", seg=16, bevel=.01)
        p.cyl("White", (-1.78, y, z), .08, .01, "x", seg=16)
    p.tube("Red", [(-1.77, 0, 2.45), (-1.95, .32, 2.32)], .03)
    p.tube("Steel", [(-1.95, -.85, Z), (-2.05, -.85, 2.45)], .03)
    p.box("Wood", -3.5, -1.55, -1.2, 1.2, Z, Z + .05, .004)
    for x, z, d in ((3.5, 3.1, 1), (-3.98, 2.3, -1)):  # lamps on the tank front and the bunker
        p.box("Black", *sorted((x - d * .1, x + d * .02)), -.05, .05, z, z + .04, .006)
        p.cyl("LampBody", (x, 0, z + .22), .13, .34, seg=18, bevel=.025)
        p.cyl("LampBody", (x, 0, z + .42), .07, .1, seg=14, bevel=.012)
        p.tube("Black", [(x, -.1, z + .42), (x, -.09, z + .56), (x, .09, z + .56), (x, .1, z + .42)], .013, 6)
        p.lathe("Brass", (x + d * .12, 0, z + .22), [(.08, 0), (.115, 0), (.115, d * .05), (.08, d * .05)], "x", 22)
    p.done()
    xs = (-1.75, 0, 1.75)
    for i, x in enumerate(xs):
        wheelset(c, f"Drv{i}", x, .627, 10, "WheelPaint", .30, axle=.11)
    coupled_rods(c, xs, .627, .30, 2.95, 1.6, .82)


def arc(x, z, r, z0, step=.1):
    """The part of a circle above z0, from right to left."""
    t = math.asin(max(-1, min(1, (z0 - z) / r)))
    return [(x + r * math.cos(a), z + r * math.sin(a)) for a in span(t, PI - t, step)]


def m_express(c):
    """After the London & South Western T9 class 4-4-0 of 1899, from photographs of No. 30120, the last of them. Driving wheels of
    6 ft 7 in and a bogie on 3 ft 7 in wheels fix the scale. Its cylinders are between the frames. The tender is a separate vehicle."""
    p = Part(c, "Body")
    r, xs = 1.153, (-2.6, .9)
    F, B, Z, zb = 6.08, -4.25, 1.56, 2.92  # the buffer beam, the back, the running plate, the middle of the boiler
    for y in (-.56, .56):
        p.box("Black", B + .1, F, y - .04, y + .04, .75, Z - .04, .01)
    p.box("Black", B, F, -1.4, 1.4, Z - .05, Z, .01)
    buffers(p, F, 1, 1.22, "Red", 1.42)
    p.box("Red", F, F + .115, -1.42, 1.42, .9, Z, .012)
    p.rivets("Red", [(F + .12, y, z) for y in span(-1.34, 1.34, .134) for z in (.97, 1.49)], (1, 0, 0), .016)

    # the boiler, and a smokebox fatter than it is, riveted all over, standing on its saddle
    p.cyl("Paint", (.85, 0, zb), .775, 5.5, "x", seg=60)
    p.box("Paint", -2.62, -1.2, -.79, .79, Z, zb, .04)
    for x in (-2.0, -.5, 1.0, 2.5, 3.4):
        p.lathe("Lining", (x, 0, zb), [(.775, -.045), (.789, -.045), (.789, .045), (.775, .045)], "x", 60)
        p.lathe("Paint", (x, 0, zb), [(.78, -.026), (.792, -.026), (.792, .026), (.78, .026)], "x", 60)
    p.cyl("SmokeboxBlack", (4.52, 0, zb), .915, 2.06, "x", seg=64, bevel=.02)
    for x in (3.55, 3.62, 5.42, 5.49):
        p.rivets("SmokeboxBlack", [(x, .915 * math.sin(a), zb + .915 * math.cos(a)) for a in span(-2.3, 2.3, .1)], (0, 0, 1), .014)
    p.prism("SmokeboxBlack", [(-.86, Z), (.86, Z), (.72, 2.1), (.84, 2.55), (-.84, 2.55), (-.72, 2.1)], 3.7, 5.2, "x", .02)
    for s in (-1, 1):
        p.rivets("SmokeboxBlack", [(x, s * .84, z) for x in span(3.8, 5.1, .13) for z in (1.64, 2.5)], (0, s, 0), .014)
    p.box("SmokeboxBlack", 3.3, 5.75, -.95, .95, Z, 1.76, .03)
    p.lathe("SmokeboxBlack", (5.55, 0, zb), [(.9, 0), (.9, .02), (.77, .03), (.75, .06), (.62, .11), (.36, .16), (0, .18)], "x", 52)
    p.rivets("SmokeboxBlack", [(5.57, .83 * math.cos(t), zb + .83 * math.sin(t)) for t in span(0, TAU - .1, TAU / 34)], (1, 0, 0), .014)
    for t in span(.5, TAU + .2, TAU / 8):  # the clips round the door
        p.cyl("Black", (5.61, .7 * math.cos(t), zb + .7 * math.sin(t)), .045, .05, "x", seg=8)
    p.box("Black", 5.66, 5.73, -.62, .15, zb - .03, zb + .03, .01)
    p.cyl("Steel", (5.76, 0, zb), .05, .1, "x", seg=14, bevel=.012)
    for a, k in ((-1.95, .24), (-.4, .2)):
        p.tube("Steel", [(5.79, 0, zb), (5.81, k * math.cos(a), zb + k * math.sin(a))], .017)
    # Drummond's chimney with a lip, and his dome with the safety valves on top
    t = zb + .9
    p.lathe("SmokeboxBlack", (4.68, 0, t), [(.5, -.12), (.43, 0), (.34, .06), (.295, .14), (.285, .3), (.31, .66), (.345, .69), (.345, .75), (.3, .77), (.24, .75), (.22, .3), (0, .3)], "z", 44, 50)
    t = zb + .755
    p.lathe("Paint", (1.2, 0, t), [(.5, -.1), (.42, 0), (.36, .07), (.345, .16), (.345, .52), (.33, .62), (.28, .71), (.2, .76), (0, .78)], "z", 44, 60)
    for x in (1.07, 1.33):
        p.lathe("Brass", (x, 0, t + .7), [(.085, 0), (.085, .16), (.1, .18), (.1, .22), (.06, .24), (.05, .14), (0, .14)], "z", 18, 50)
    p.tube("Steel", [(1.2, 0, t + .8), (1.2, 0, t + 1.0)], .014, 6)

    for s in (-1, 1):
        o = s * 1.27
        edge = sorted((s * 1.38, s * 1.43))
        p.box("Paint", B, F, *edge, Z - .2, Z + .01, .008)
        p.box("Lining", B + .05, F - .05, *sorted((s * 1.43, s * 1.4335)), Z - .17, Z - .155, 0)
        # the big splasher over the leading wheel, whose edge runs on as a low valance to the cab, rising over each crank
        big = arc(xs[1], r, 1.33, Z, .08)
        p.prism("Paint", big, *sorted((s * .72, s * 1.2)), "y", .012)
        p.tube("Paint", [(a, s * 1.2, b) for a, b in big], .03, 8)
        inner = arc(xs[1], r, 1.2, Z + .26, .08)
        p.tube("Lining", [(a, s * 1.2, b) for a, b in inner + inner[:1]], .013, 5)
        p.tube("LiningRed", [(xs[1] + (a - xs[1]) * .95, s * 1.2, r + (b - r) * .95) for a, b in inner], .009, 5)
        low = []
        for x in (xs[1], xs[0]):
            hump = [(x + .6 * math.cos(t) * 1.25, Z + .2 + .24 * math.sin(t) ** 1.5) for t in span(0, PI, PI / 14)]
            low += hump
        low = [(2.05, Z), (1.95, Z + .1)] + low + [(-3.5, Z + .2), (-3.5, Z)]
        p.prism("Paint", low, *sorted((s * 1.1, o)), "y", .01)
        p.tube("Lining", [(a, o, b - .05) for a, b in low[1:-1]], .012, 5)
        p.tube("LiningRed", [(a, o, b - .085) for a, b in low[2:-1]], .008, 5)
        small = arc(xs[0], r, 1.3, Z, .1)
        p.prism("Paint", [(a, b) for a, b in small if a > -4.2], *sorted((s * .72, s * 1.15)), "y", .01)
        # the cab side sweeps up out of the splasher
        side = [(-1.72, Z + .2), (-1.95, Z + .3), (-2.12, Z + .46), (-2.24, 2.3), (-2.3, 2.7), (-2.32, 3.82), (-3.02, 3.82), (-3.06, 3.5), (-3.12, 3.14),
                (-3.24, 2.9), (-3.44, 2.76), (-3.7, 2.7), (-4.08, 2.69), (-4.08, Z)]
        p.prism("Paint", side + [(-1.72, Z)], *sorted((s * 1.24, s * 1.3)), "y", .006)
        line = [(-2.05, Z + .5), (-2.16, 2.32), (-2.38, 2.72), (-2.41, 3.72), (-2.94, 3.72), (-2.99, 3.42), (-3.06, 3.1), (-3.2, 2.83), (-3.42, 2.68), (-3.7, 2.61), (-4.0, 2.6), (-4.0, Z + .5)]
        p.tube("Lining", [(a, s * 1.3, b) for a, b in line + line[:1]], .012, 5)
        p.tube("LiningRed", [(-3.1 + (a + 3.1) * .955, s * 1.3, 2.7 + (b - 2.7) * .955) for a, b in line + line[:1]], .008, 5)
        p.tube("Brass", [(-3.03, s * 1.27, 3.5), (-3.1, s * 1.27, 3.12), (-3.24, s * 1.27, 2.88), (-3.46, s * 1.27, 2.74), (-3.72, s * 1.27, 2.69), (-4.08, s * 1.27, 2.68)], .035, 8)
        p.box("Brass", -3.58, -2.82, *sorted((s * 1.3, s * 1.33)), 2.16, 2.48, .015)  # the number plate
        p.box("Black", -3.55, -2.85, *sorted((s * 1.3, s * 1.336)), 2.19, 2.45, .008)
        for x in (-4.14, -4.55):
            p.tube("Steel", [(x + .05, s * 1.3, Z + .05), (x + .05, s * 1.3, 2.66)], .022, 6) if x > -4.5 else None
        # steps: below the cab, and up to the front platform
        for x0, x1, zs in ((-4.1, -3.55, (.62, 1.06)), (2.28, 2.72, (.72, 1.12))):
            for z in zs:
                p.box("Black", x0, x1, *sorted((s * 1.16, s * 1.46)), z, z + .04, .008)
            p.prism("Black", [(x0 + .05, Z - .1), (x0 + .05, zs[0]), (x1 - .05, zs[0]), (x1 - .05, Z - .1)], *sorted((s * 1.14, s * 1.18)), "y", 0)
        # handrail, with the clack valve and its pipe below, sanding pipes, guard irons and brake hangers
        y = s * .99
        p.tube("Steel", [(-2.28, s * .88, 3.38), (3.3, s * .88, 3.38), (3.6, y, 3.36), (5.4, y, 3.36), (5.66, s * .86, 3.42), (5.7, s * .6, 3.62), (5.7, 0, 3.72)], .022, 6)
        for x in (-1.6, -.3, 1.0, 2.3, 3.75, 5.2):
            p.cyl("Steel", (x, s * .86 if x < 3.4 else s * .93, 3.38), .03, .12, "y", seg=8)
        p.cyl("Brass", (2.85, s * .86, 3.02), .075, .34, "z", seg=14, bevel=.015)
        p.cyl("Brass", (2.85, s * .92, 2.98), .06, .14, "y", seg=12, bevel=.01)
        p.tube("Copper", [(2.85, s * .88, 2.84), (2.6, s * .92, 2.72), (2.2, s * .92, 2.86), (.2, s * .9, 2.86), (-.3, s * .93, 2.6), (-.45, s * .97, 1.9)], .038, 10)
        p.box("Black", F - .5, F - .42, *sorted((s * .82, s * .9)), .12, 1.3, .01)
        p.tube("Black", [(2.25, s * .95, Z), (2.2, s * .9, .8), (2.02, s * .87, .2)], .024, 6)
        for x in xs:
            p.box("Black", x - 1.38, x - 1.28, s * .86 - .07, s * .86 + .07, .6, 1.3, .02)
            p.tube("Black", [(x - 1.33, s * .78, 1.3), (x - 1.45, s * .75, Z)], .03, 6)
        p.cyl("LampBody", (F - .12, s * .95, Z + .15), .1, .26, seg=14, bevel=.02)
    p.cyl("Steel", (3.0, 0, 1.06), .3, 1.1, "x", seg=24)  # what shows of the cylinders and motion between the frames
    for y in (-.3, .3):
        p.box("Steel", 1.5, 2.9, y - .05, y + .05, 1.1, 1.3, .01)

    # the cab front with its round windows, the roof and what is inside
    p.box("Paint", -2.4, -2.33, -1.25, 1.25, Z, 3.3, .006)
    p.prism("Paint", under_roof(1.25, 1.36, 3.8, .3, 3.2), -2.4, -2.33)
    for s in (-1, 1):
        p.lathe("Brass", (-2.365, s * .96, 3.55), [(.18, -.06), (.225, -.06), (.225, .06), (.18, .06), (.18, -.06)], "x", 28)
        for e in (-.04, .04):
            p.cyl("Glass", (-2.365 + e, s * .96, 3.55), .185, .008, "x", seg=28)
        p.tube("RoofBlack", [(-4.02, s * 1.36, 3.82), (-2.2, s * 1.36, 3.82)], .025, 6)
    p.prism("RoofBlack", arch(1.37, 3.8, .3, .045, 26), -4.02, -2.2, sharp=30)
    for x in (-4.0, -3.1, -2.22):
        p.prism("RoofBlack", arch(1.38, 3.815, .3, .045, 26), x - .02, x + .02, sharp=30)
    p.lathe("Brass", (-2.1, .28, 3.62), [(.045, -.05), (.045, .12), (.09, .16), (.095, .2), (.035, .22), (.1, .24), (.1, .5), (.06, .55), (0, .56)], "z", 20, 50)
    p.box("Black", -2.55, -2.4, -.75, .75, Z, 3.5, .05)
    for y, z in ((-.35, 3.25), (.1, 3.32), (.42, 3.15)):
        p.cyl("Brass", (-2.58, y, z), .1, .05, "x", seg=16, bevel=.01)
        p.cyl("White", (-2.61, y, z), .08, .01, "x", seg=16)
    p.tube("Red", [(-2.6, 0, 2.95), (-2.8, .35, 2.8)], .03)
    p.tube("Copper", [(-2.57, -.6, 2.2), (-2.65, -.62, 2.9), (-2.57, -.4, 3.35)], .03)
    p.box("Wood", B, -2.4, -1.24, 1.24, Z, Z + .05, .004)
    for s in (-1, 1):  # boxes over the trailing wheels, which the crew sit on
        p.box("Wood", -3.85, -2.45, *sorted((s * .7, s * 1.2)), Z, 2.52, .02)
    x = 5.5
    p.cyl("LampBody", (x, 0, zb + 1.1), .13, .34, seg=18, bevel=.025)
    p.cyl("LampBody", (x, 0, zb + 1.3), .07, .1, seg=14, bevel=.012)
    p.tube("Black", [(x, -.1, zb + 1.3), (x, -.09, zb + 1.44), (x, .09, zb + 1.44), (x, .1, zb + 1.3)], .013, 6)
    p.lathe("Brass", (x + .12, 0, zb + 1.1), [(.08, 0), (.115, 0), (.115, .05), (.08, .05)], "x", 22)
    p.done()
    for i, x in enumerate(xs):
        wheelset(c, f"Drv{i}", x, r, 20, "WheelPaint", .36, axle=.13)
    o = Part(c, "Bogie0", (4.40, 0, 0))
    o.box("Black", -1.5, 1.5, -.48, .48, .74, .9, .02)
    for s in (-1, 1):
        o.box("Black", -1.72, 1.72, *sorted((s * .52, s * .6)), .42, 1.0, .015)
        o.rivets("Black", [(x, s * .6, z) for x in span(-.45, .45, .15) for z in (.5, .92)], (0, s, 0), .016)
        for x in (-1.138, 1.138):
            o.box("Black", x - .17, x + .17, *sorted((s * .58, s * .66)), .42, .84, .015)
    o = o.done()
    for i, x in enumerate((-1.138, 1.138)):
        wheelset(c, f"Axle0{i}", x, .627, 10, "WheelPaint", parent=o)
    coupled_rods(c, xs, r, .36, 0, 0, 0, inside=True)


def m_tender(c):
    """The T9's tender, Drummond's "watercart": it runs on two bogies, with their frames inside the wheels."""
    L, W, Z, T = 4.7, 1.34, 1.62, 3.1
    p = Part(c, "Body")
    p.box("Black", -L, L, -1.38, 1.38, Z - .06, Z, .01)
    buffers(p, -L, -1, 1.22, "Red", 1.4)
    p.box("Black", -L + .1, L - .1, -.5, .5, .95, Z - .05, .02)
    for s in (-1, 1):
        o = s * W
        p.box("Paint", -L, L, *sorted((s * 1.36, s * 1.42)), Z - .24, Z + .01, .008)
        p.box("Paint", -L + .1, L - .35, *sorted((s * (W - .05), o)), Z, T, .012)
        frame(p, "Lining", -L + .26, L - .52, Z + .16, T - .14, *sorted((o - s * .001, o + s * .006)), .14, .035)
        frame(p, "LiningRed", -L + .32, L - .58, Z + .22, T - .2, *sorted((o - s * .001, o + s * .005)), .12, .018)
        p.rivets("Paint", [(x, o, z) for x in span(-L + .2, L - .45, .16) for z in (Z + .05, T - .05)], (0, s, 0), .012)
        # coping: a shelf, and then plates leaning out to hold in the coal
        p.box("Paint", -L + .08, L - .33, *sorted((o - s * .06, o + s * .05)), T, T + .04, .008)
        p.prism("Paint", [(s * (W - .02), T + .03), (s * (W + .03), T + .03), (s * (W + .17), T + .36), (s * (W + .12), T + .36)], -L + .12, L - .5, "x")
        for x in span(-L + .5, L - .9, 1.15):
            p.prism("Paint", [(s * (W - .01), T + .03), (s * (W - .25), T + .03), (s * (W + .1), T + .33)], x - .015, x + .015, "x")
        p.box("Paint", L - 1.3, L - .33, *sorted((o - s * .05, o)), T, T + .22, .01)
        for x in (L - .2,):
            p.tube("Steel", [(x, s * 1.34, Z + .05), (x, s * 1.34, T)], .024, 6)
        for z in (.62, 1.06):
            p.box("Black", L - .5, L - .02, *sorted((s * 1.16, s * 1.46)), z, z + .04, .008)
        p.prism("Black", [(L - .46, Z - .1), (L - .46, .62), (L - .06, .62), (L - .06, Z - .1)], *sorted((s * 1.14, s * 1.18)), "y", 0)
        p.cyl("LampBody", (-L - .05, s * .95, Z + .2), .1, .26, seg=14, bevel=.02)
    p.box("Paint", -L + .05, -L + .11, -W + .02, W - .02, Z, T, .01)
    p.prism("Paint", [(-L + .1, T + .03), (-L + .05, T + .03), (-L - .1, T + .36), (-L - .05, T + .36)], -W - .1, W + .1, "y")
    p.box("Paint", L - .42, L - .36, -W + .02, W - .02, Z, T - .25, .008)
    for s in (-1, 1):  # tool boxes either side of the shovelling plate
        p.box("Paint", L - .8, L - .36, *sorted((s * .62, s * 1.24)), T - .2, T + .3, .02)
    p.box("Paint", -L + .1, -.6, -W + .04, W - .04, Z, T + .02, .01)  # the top of the tank
    p.box("Paint", -.66, -.58, -W + .05, W - .05, T, T + .42, .01)
    p.box("CoalHeap", -.6, L - .6, -W + .06, W - .06, 2.2, T + .05, .08)
    p.lathe("Paint", (-3.75, 0, T), [(.36, 0), (.36, .22), (.39, .23), (.39, .27), (.1, .31), (0, .31)], "z", 30, 40)
    p.box("Black", -3.34, -3.28, -.07, .07, T + .05, T + .28, .008)
    for y in (-.75, .75):
        p.lathe("Paint", (-1.25, y, T), [(.16, 0), (.16, .3), (.1, .38), (0, .38)], "z", 20, 50)
    for s in (-1, 1):  # brake and water scoop handles at the front
        p.cyl("Steel", (L - .2, s * .95, 2.3), .03, 1.3, seg=10)
        p.tube("Steel", [(L - .2, s * .95 - .14, 2.96), (L - .2, s * .95 + .14, 2.96)], .025, 6)
    r = random.Random(17)
    for i in range(260):
        x, y = r.uniform(-.48, L - .95), r.uniform(-1.18, 1.18)
        p.ball("Coal", (x, y, T + .07 + .46 * (1 - (y / 1.35) ** 2) * (1 - ((x - 1.5) / 3.1) ** 2) + r.uniform(-.05, .05)), r.uniform(.07, .15), (1, r.uniform(.6, 1), r.uniform(.6, .9)), 1, .3, i)
    headlamp(p, -L - .1, T + .28, -1)
    p.done()
    for i, x in enumerate((-2.62, 2.62)):
        o = Part(c, f"Bogie{i}", (x, 0, 0))
        o.box("Black", -1.3, 1.3, -.45, .45, .8, 1.0, .02)
        for s in (-1, 1):
            o.box("Black", -1.45, 1.45, *sorted((s * .5, s * .58)), .42, .98, .015)
        o = o.done()
        for j, q in enumerate((-.96, .96)):
            wheelset(c, f"Axle{i}{j}", q, .6, 10, "WheelPaint", parent=o)


def m_hall(c):
    """After the Great Western's Hall class of 1928, from photographs of No. 4930 "Hagley Hall" and No. 4953 "Pitchford Hall".
    Driving wheels of 6 ft, 63 ft over the buffers with the tender, and 13 ft 3 in high. The tender is a separate vehicle."""
    p = Part(c, "Body")
    r, xs, z = 1.05, (-3.6, -.9, 1.55), 3.0
    for y in (-.56, .56):
        p.box("Black", -5.3, 7.15, y - .04, y + .04, .85, 1.8, .01)
    p.box("Black", -5.5, 6.55, -1.38, 1.38, 1.9, 1.98, .012)  # the running plate, dropping in a curve at the front
    p.box("Black", 6.5, 7.15, -1.38, 1.38, 1.5, 1.58, .012)
    for s in (-1, 1):
        a, b = sorted((s * 1.33, s * 1.39))
        drop = [(6.45, 1.98), (6.45, 1.78)] + [(6.45 + .1 * math.sin(t), 1.66 + .12 * math.cos(t)) for t in span(0, PI / 2, PI / 8)] + [(7.15, 1.44), (7.15, 1.58), (6.72, 1.58)] + [(6.72 - .12 * math.sin(t), 1.7 + .12 * (1 - math.cos(t)) + .05) for t in span(0, PI / 2, PI / 8)] + [(6.6, 1.98)]
        p.prism("Black", drop, a, b, "y", 0)
        p.box("Black", -5.5, 6.5, a, b, 1.72, 1.98, .01)
        for i, x in enumerate(xs):  # splashers, edged with brass
            t0 = math.asin((1.98 - r) / 1.2)
            o = [(x + 1.2 * math.cos(t), r + 1.2 * math.sin(t)) for t in span(t0, PI - t0, .1)]
            p.prism("Paint", o, s * .72, s * 1.13, "y", .01)
            p.tube("Brass", [(u, s * 1.14, v) for u, v in o], .024, 6)
        o = [(-.9 + q * math.cos(t), r + q * math.sin(t)) for q, ts in ((1.44, span(.72, PI - .72, .08)), (1.19, span(PI - .72, .72, -.08))) for t in ts]
        p.prism("Brass", o, s * 1.13, s * 1.165, "y", 0)  # the nameplate, curved over the middle wheel
        o = [(-.9 + q * math.cos(t), r + q * math.sin(t)) for q, ts in ((1.415, span(.75, PI - .75, .08)), (1.215, span(PI - .75, .75, -.08))) for t in ts]
        p.prism("PlateRed", o, s * 1.16, s * 1.17, "y", 0)
    buffers(p, 7.15, 1, 1.3, "Red", 1.42)
    p.box("Red", 7.15, 7.265, -1.42, 1.42, .95, 1.6, .012)
    p.rivets("Red", [(7.27, y, z) for y in span(-1.34, 1.34, .134) for z in (1.02, 1.5)], (1, 0, 0), .017)
    p.prism("Black", [(6.46, 1.98), (6.52, 1.98), (6.66, 1.84), (6.78, 1.6), (6.72, 1.58), (6.6, 1.8)], -1.38, 1.38, "y", 0)
    p.rivets("Black", [(x, y, z) for x, z in ((6.58, 1.93), (6.74, 1.69)) for y in span(-1.3, 1.3, .13)], (.8, 0, .6), .016)
    for s in (-1, 1):
        p.rivets("Black", [(x, s * 1.39, 1.85) for x in span(-5.4, 6.4, .2)], (0, s, 0), .016)
        for y in (.5, 1.2):
            p.tube("Black", [(6.95, s * y, 1.58), (6.95, s * y, 1.78)], .025, 6)  # lamp irons
    # the taper boiler, and the square-shouldered firebox
    p.lathe("Paint", (0, 0, z), [(.0, -.6), (.97, -.6), (.97, .5), (.865, 3.5), (.0, 3.5)], "x", 56)
    top = [(.93, 1.98), (.99, 2.9)] + [(.99 - .2 * (1 - math.cos(t)), 3.72 + .2 * math.sin(t)) for t in span(0, PI / 2, PI / 10)] + [(.4, 3.99), (-.4, 3.99)] + [(-.79 - .2 * math.sin(t), 3.72 + .2 * math.cos(t)) for t in span(0, PI / 2, PI / 10)] + [(-.99, 2.9), (-.93, 1.98)]
    p.prism("Paint", top, -3.55, -.55, "x", .05)
    for x, q in ((-3.3, 0), (-.72, 0)):
        for w, m in ((.045, "Lining"), (.022, "Black")):
            p.prism(m, [(y * (1.014 if m == "Lining" else 1.018), v + (.014 if v > 3.8 else 0) + (0 if m == "Lining" else .004 if v > 3.8 else 0)) for y, v in top], x - w, x + w, "x")
    for x in (.45, 1.5, 2.5, 3.45):
        q = .97 - .035 * max(x - .5, 0)
        p.lathe("Lining", (x, 0, z), [(q, -.045), (q + .016, -.045), (q + .016, .045), (q, .045)], "x", 56)
        p.lathe("Black", (x, 0, z), [(q + .01, -.022), (q + .021, -.022), (q + .021, .022), (q + .01, .022)], "x", 56)
    p.cyl("SmokeboxBlack", (4.5, 0, z), .9, 2.0, "x", seg=56, bevel=.02)
    p.rivets("SmokeboxBlack", [(x, .9 * math.sin(a), z + .9 * math.cos(a)) for x in (3.56, 3.64, 5.36, 5.44) for a in span(-2.3, 2.3, .11)], (0, 0, 1), .015)
    p.prism("SmokeboxBlack", [(-.78, 1.95), (.78, 1.95), (.62, 2.4), (-.62, 2.4)], 3.7, 5.4, "x", .02)
    p.box("Black", 4.1, 4.5, -.14, .14, z + .86, z + .98, .03)
    p.lathe("SmokeboxBlack", (5.5, 0, z), [(.86, 0), (.86, .03), (.74, .05), (.58, .11), (.34, .17), (0, .19)], "x", 44)
    for t in span(0, TAU, TAU / 24):
        p.rivets("SmokeboxBlack", [(5.5, .82 * math.cos(t), z + .82 * math.sin(t))], (1, 0, 0), .018)
    p.cyl("Steel", (5.72, 0, z), .07, .1, "x", seg=14, bevel=.02)
    for a, k in ((-2.0, .3), (-1.3, .26)):
        p.tube("Steel", [(5.75, 0, z), (5.77, k * math.cos(a), z + k * math.sin(a))], .018)
    for q in (.26, -.26):
        p.box("Black", 5.53, 5.7, -.82, .12, z + q - .035, z + q + .035, .012)
    p.tube("Black", [(5.56, -.84, z - .36), (5.56, -.84, z + .36)], .03, 8)
    p.tube("Steel", [(5.3, 1.0, 3.3), (5.48, .98, 3.32), (5.56, .84, 3.48), (5.58, .6, 3.74), (5.58, .3, 3.88), (5.58, 0, 3.92), (5.58, -.3, 3.88), (5.58, -.6, 3.74), (5.56, -.84, 3.48), (5.48, -.98, 3.32), (5.3, -1.0, 3.3)], .022, 8)
    # a chimney with a copper cap, and the brass bonnet over the safety valves
    b = z + .88
    p.lathe("SmokeboxBlack", (4.55, 0, b), [(.5, -.1), (.42, .04), (.32, .12), (.29, .24), (.3, .5), (0, .5)], "z", 40, 50)
    p.lathe("Copper", (4.55, 0, b), [(.302, .44), (.318, .52), (.38, .6), (.395, .67), (.37, .74), (.3, .77), (.24, .76), (.22, .4), (0, .4)], "z", 40, 60)
    b = z + .93
    p.lathe("Brass", (1.1, 0, b), [(.44, -.08), (.35, .03), (.27, .14), (.235, .34), (.235, .52), (.265, .58), (.265, .63), (.2, .65), (.18, .5), (0, .5)], "z", 40, 60)
    for s in (-1, 1):  # feed pipes down from it, steam pipes to the cylinders, handrails and ejector pipe
        p.prism("Paint", [(s * .2, z + .86), (s * .2, z + 1.16), (s * .34, z + 1.2), (s * .5, z + 1.1), (s * .66, z + .84), (s * .76, z + .55), (s * .6, z + .6)], .94, 1.26, "x", .03)
        p.tube("Paint", [(1.1, s * .68, z + .68), (1.1, s * .88, z + .4), (1.1, s * .96, z + .05), (1.1, s * .99, 2.0)], .05, 10)
        p.tube("SmokeboxBlack", [(4.6, s * .82, z + .2), (4.62, s * 1.08, z - .25), (4.65, s * 1.14, z - .8), (4.65, s * 1.12, 1.9)], .15, 14)
        p.tube("Steel", [(-3.4, s * 1.05, 3.3), (-.5, s * 1.06, 3.3), (5.3, s * .97, 3.3)], .02, 6)
        for x in (-2.0, .6, 2.6, 4.2, 5.2):
            p.tube("Steel", [(x, s * .8, 3.3), (x, s * 1.02, 3.3)], .016, 5)
        p.prism("Black", [(s * .7, 1.9), (s * 1.16, 1.9), (s * 1.44, 1.52), (s * 1.47, 1.0), (s * 1.36, .72), (s * 1.12, .58), (s * .84, .62), (s * .7, .8)], 3.95, 5.35, "x", .03)
        lined(p, 4.05, 5.25, 1.02, 1.5, s * 1.472, s)
        for x in (3.9, 5.4):
            p.cyl("Steel", (x, s * 1.06, 1.05), .37, .08, "x", seg=32, bevel=.015)
            p.cyl("Black", (x, s * .98, 1.66), .2, .12, "x", seg=22, bevel=.015)
            for t in span(0, TAU - .1, TAU / 10):
                p.cyl("Steel", (x + (.05 if x > 5 else -.05), s * 1.06 + .3 * math.cos(t), 1.05 + .3 * math.sin(t)), .028, .03, "x", seg=6)
        for x in (4.3, 5.1):  # drain cocks
            p.tube("Copper", [(x, s * 1.1, .6), (x + .02, s * 1.12, .42), (x + .16, s * 1.12, .36)], .02, 6)
        for q in (.9, 1.2):
            p.box("Steel", 1.95, 3.85, s * 1.14 - .04, s * 1.14 + .04, q - .025, q + .025, .008)
        p.box("Black", 1.9, 2.0, s * .6, s * 1.22, .85, 1.85, .01)
        p.box("Black", -5.2, -4.6, s * 1.2 - .14, s * 1.2 + .14, .72, .77, .01)
        p.box("Black", -5.1, -4.7, s * 1.2 - .14, s * 1.2 + .14, 1.25, 1.3, .01)
    p.tube("Paint", [(-3.5, 1.02, 3.55), (-.5, 1.03, 3.55), (3.6, .95, 3.5)], .045, 8)
    for s in (-1, 1):  # Collett's cab: a glazed window, then the opening, and a door to the tender
        y = sorted((s * 1.25, s * 1.3))
        p.box("Paint", -5.4, -3.5, *y, 1.98, 3.02, .008)
        p.box("Paint", -3.6, -3.5, *y, 3.0, 4.05, .006)
        p.prism("Paint", [(-3.55, 4.05), (-3.55, 3.84), (-4.36, 3.84), (-4.52, 3.8), (-4.58, 3.72), (-4.6, 4.05)], *y, "y", 0)
        p.box("Paint", -4.3, -4.18, *y, 3.0, 3.86, .006)
        frame(p, "Teak", -4.2, -3.58, 3.0, 3.86, *sorted((s * 1.255, s * 1.305)), .08, .05)
        p.box("Glass", -4.16, -3.62, *sorted((s * 1.27, s * 1.275)), 3.04, 3.82, 0)
        p.prism("Paint", [(-5.4, 3.0), (-5.4, 3.12), (-5.3, 3.16), (-5.2, 3.12), (-5.1, 3.02)], *y, "y", 0)
        lined(p, -5.28, -3.62, 2.12, 2.88, s * 1.3, s)
        p.rivets("Paint", [(x, s * 1.3, 2.03) for x in span(-5.34, -3.56, .15)] + [(x, s * 1.3, z) for x in (-5.36, -3.54) for z in span(2.1, 2.96, .14)], (0, s, 0), .012)
        for x, z1 in ((-5.44, 3.9),):
            p.tube("Steel", [(x, s * 1.33, 2.1), (x, s * 1.33, z1)], .022, 6)
        p.box("Glass", -3.49, -3.48, *sorted((s * .98, s * 1.24)), 2.9, 3.9, 0)
        p.tube("Brass", [(-3.48, s * .97, 2.9), (-3.48, s * 1.0, 3.6), (-3.48, s * .8, 3.95), (-3.48, s * 1.0, 4.02), (-3.48, s * 1.24, 3.92), (-3.48, s * 1.24, 2.9), (-3.48, s * .97, 2.9)], .018, 6)
        p.tube("RoofBlack", [(-5.35, s * 1.42, 4.06), (-3.36, s * 1.42, 4.06)], .025, 6)
    p.box("Paint", -3.55, -3.5, -1.28, 1.28, 1.98, 3.6, .008)
    p.prism("Paint", under_roof(1.28, 1.42, 4.05, .4, 3.5), -3.55, -3.5)
    p.prism("RoofBlack", arch(1.42, 4.05, .4, .045, 26), -5.35, -3.36, sharp=30)
    for x in (-5.33, -4.7, -4.05, -3.38):
        p.prism("RoofBlack", arch(1.43, 4.065, .4, .045, 26), x - .02, x + .02, sharp=30)
    p.box("RoofBlack", -4.65, -4.15, -.42, .42, 4.44, 4.52, .02)  # the sliding ventilator
    p.box("Black", -3.72, -3.55, -.9, .9, 1.98, 3.75, .05)
    for y, q in ((-.4, 3.5), (.05, 3.58), (.45, 3.42)):
        p.cyl("Brass", (-3.75, y, q), .1, .05, "x", seg=16, bevel=.01)
        p.cyl("White", (-3.78, y, q), .08, .01, "x", seg=16)
    p.tube("Red", [(-3.77, 0, 3.15), (-4.0, .4, 3.0)], .03)
    p.tube("Copper", [(-3.74, -.65, 2.3), (-3.82, -.68, 3.1), (-3.74, -.45, 3.6)], .03)
    p.box("Wood", -5.4, -3.55, -1.25, 1.25, 1.98, 2.03, .004)
    whistle_pair(p, -3.35, 4.0)
    plate(p, -4.45, 2.5, 1.31)
    headlamp(p, 5.3, 3.9, 1)
    for s in (-1, 1):
        p.cyl("LampBody", (7.0, s * .85, 1.75), .1, .26, seg=14, bevel=.02)
    p.done()
    for i, x in enumerate(xs):
        wheelset(c, f"Drv{i}", x, r, 20, "WheelPaint", .43, axle=.12)
    o = Part(c, "Bogie0", (4.65, 0, 0))  # the leading bogie finds its own way round a curve
    o.box("Black", -1.75, 1.75, -.5, .5, .7, .86, .02)
    for s in (-1, 1):
        o.box("Black", -1.8, 1.8, *sorted((s * .5, s * .58)), .34, .8, .015)
    o = o.done()
    for i, x in enumerate((-1.22, 1.22)):
        wheelset(c, f"Axle0{i}", x, .53, 10, "WheelPaint", parent=o)
    coupled_rods(c, xs, r, .43, 4.65, 3.3, 1.05)


def m_hall_tender(c):
    """Collett's 4,000 gallon tender, as behind No. 4930: high flat sides, riveted along the top, and lettered in the panel."""
    p = Part(c, "Body")
    p.box("Black", -3.85, 3.85, -1.38, 1.38, 1.55, 1.7, .012)
    buffers(p, -3.85, -1, 1.3)
    for s in (-1, 1):
        a, b = sorted((s * 1.3, s * 1.36))
        o = s * 1.36
        p.prism("Paint", [(-3.78, 1.7), (-3.78, 3.66), (2.7, 3.66), (2.86, 3.62), (2.96, 3.5), (3.02, 3.34), (3.14, 3.24), (3.5, 3.2), (3.5, 1.7)], a, b, "y", .006)
        p.tube("Paint", [(-3.78, s * 1.335, 3.67), (2.7, s * 1.335, 3.67), (2.88, s * 1.335, 3.62), (2.98, s * 1.335, 3.5), (3.04, s * 1.335, 3.34), (3.16, s * 1.335, 3.25), (3.5, s * 1.335, 3.21)], .035, 8)
        p.box("Paint", -3.78, 2.96, *sorted((o - s * .01, o + s * .018)), 3.18, 3.24, .004)
        p.rivets("Paint", [(x, o, q) for x in span(-3.68, 2.6, .17) for q in (3.3, 3.58)] + [(x, o, 1.76) for x in span(-3.68, 3.4, .17)], (0, s, 0), .013)
        for x in span(-3.6, 2.5, 1.2):
            p.rivets("Paint", [(x, o, q) for q in span(3.36, 3.54, .09)], (0, s, 0), .013)
        frame(p, "Lining", -3.6, 3.32, 1.86, 3.1, *sorted((o - s * .001, o + s * .006)), .1, .04)
        frame(p, "Black", -3.582, 3.302, 1.878, 3.082, *sorted((o - s * .001, o + s * .0075)), .1, .018)
        for m, e, g in (("Black", .005, .016), ("Lining", .009, 0)):
            p.text(m, "ELDERWICK  &  GULL HAVEN", (-.14 - s * g, s * (1.36 + e), 2.5 - g), .21, s)
        p.box("Black", -3.5, 3.5, s * 1.14 - .05, s * 1.14 + .05, .72, 1.55, .012)
        for x in (-1.31, 1.31):  # openings in the frames
            p.box("Groove", x - .75, x + .75, s * 1.195 - .002, s * 1.195 + .002, .95, 1.3, 0)
        for x in (-2.62, 0, 2.62):
            p.box("Black", x - .18, x + .18, s * 1.22 - .1, s * 1.22 + .08, .4, .8, .03)
            for k in range(5):
                p.box("Black", x - .68 + k * .11, x + .68 - k * .11, s * 1.24 - .05, s * 1.24 + .05, 1.5 - k * .04, 1.535 - k * .04, .004)
        p.tube("Steel", [(3.55, s * 1.3, 1.8), (3.6, s * 1.3, 3.1)], .022)
        p.box("Black", 3.1, 3.6, s * 1.2 - .14, s * 1.2 + .14, .72, .77, .01)
    p.box("Paint", -3.8, -3.74, -1.34, 1.34, 1.7, 3.66, .012)
    p.box("Paint", 3.4, 3.46, -1.3, 1.3, 1.7, 2.7, .012)
    p.box("CoalHeap", -1.3, 3.35, -1.28, 1.28, 1.75, 3.1, .1)
    p.box("Paint", -3.74, -1.3, -1.3, 1.3, 1.7, 3.34, .02)
    p.box("Paint", -1.36, -1.28, -1.3, 1.3, 3.2, 3.75, .012)
    p.lathe("Paint", (-3.1, 0, 3.3), [(.32, 0), (.32, .1), (.27, .15), (0, .15)], "z", 24)
    for s in (-1, 1):
        p.lathe("Paint", (-2.0, s * .7, 3.3), [(.2, 0), (.2, .22), (.14, .3), (0, .3)], "z", 20)
    r = random.Random(23)
    for i in range(230):
        x, y = r.uniform(-1.15, 3.2), r.uniform(-1.18, 1.18)
        p.ball("Coal", (x, y, 3.14 + .5 * (1 - (y / 1.35) ** 2) * (1 - ((x - .8) / 2.8) ** 2) + r.uniform(-.05, .05)), r.uniform(.08, .16), (1, r.uniform(.6, 1), r.uniform(.6, .9)), 1, .3, i)
    headlamp(p, -3.85, 3.5, -1)
    p.done()
    for i, x in enumerate((-2.62, 0, 2.62)):
        wheelset(c, f"Axle{i}", x, .6, 12, "WheelPaint")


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
        # a cast pilot with a drop coupler, wide steps, and roller bearings outside the leading wheels
        p.box("Black", 5.55, 5.85, -1.4, 1.4, .95, 1.5, .04)
        p.box("Black", 4.5, 5.75, -1.2, 1.2, 1.6, 1.7, .012)
        p.prism("Black", [(5.85, 1.5), (5.95, 1.5), (6.4, .32), (6.4, .2), (6.2, .2), (5.85, .9)], -.78, .78, "y", .02)
        for y in span(-.6, .6, .3):
            p.prism("SmokeboxBlack", [(5.93, 1.46), (5.97, 1.46), (6.43, .28), (6.39, .28)], y - .03, y + .03, "y")
        p.box("Iron", 5.85, 6.35, -.16, .16, 1.0, 1.32, .03)  # knuckle coupler
        p.box("Iron", 6.25, 6.5, -.22, .1, .97, 1.36, .05)
        p.tube("Rubber", [(5.9, .45, 1.45), (6.1, .46, 1.3), (6.2, .42, .9), (6.1, .36, .6)], .045, 8)
        p.tube("Steel", [(5.9, -1.3, 1.6), (6.12, -1.25, 1.62), (6.12, 1.25, 1.62), (5.9, 1.3, 1.6)], .024, 8)
        for s in (-1, 1):
            for q, e in ((.42, .5), (.85, .4)):
                p.box("Black", 5.6, 5.6 + e, *sorted((s * .95, s * 1.45)), q, q + .05, .01)
            p.box("Black", 5.58, 5.64, *sorted((s * .95, s * 1.45)), .42, 1.2, .01)
            p.cyl("LampBody", (5.9, s * 1.15, 1.32), .1, .12, "x", seg=16, bevel=.015)
            p.prism("Black", [(4.5, .62), (4.62, .84), (5.62, .84), (5.74, .62), (5.5, .5), (4.74, .5)], *sorted((s * 1.08, s * 1.16)), "y", .015)
            p.cyl("Black", (5.12, s * 1.18, .45), .22, .16, "y", seg=24, bevel=.02)
            p.cyl("Steel", (5.12, s * 1.27, .45), .1, .03, "y", seg=18, bevel=.008)
    o = p.done()
    for i, x in enumerate(xs):
        wheelset(c, f"Drv{tag or 1}{i}", x, r, 16, "WheelPaint", .33, parent=o, axle=.12)
    if lead:
        wheelset(c, "Pony0", 5.12, .45, 9, "WheelPaint", parent=o)
    coupled_rods(c, xs, r, .33, 3.85, 2.35, z, parent=o, tag=tag)


def m_allegheny(c):
    """After the Chesapeake & Ohio's H-8 "Allegheny" No. 1601 of 1941, in the Henry Ford Museum. The real one is 16 ft 7 in high and
    11 ft 1 in wide, too big for these tunnels and platforms, so it is made a seventh under scale, and narrower still over the running boards."""
    p = Part(c, "Body")
    z, R = 3.45, 1.34
    K = 10.02  # the face of the smokebox
    p.cyl("Paint", (1.55, 0, z), R, 10.3, "x", seg=72)
    p.cyl("SmokeboxBlack", (8.35, 0, z), R + .03, 3.3, "x", seg=72, bevel=.025)
    for x in (-3.2, -2.1, -.9, .5, 2.1, 3.7, 5.2, 6.4):  # clothing bands
        p.lathe("SmokeboxBlack", (x, 0, z), [(R - .01, -.04), (R + .012, -.04), (R + .012, .04), (R - .01, .04)], "x", 72)
    for x in (6.82, 6.92, 9.86):
        p.rivets("SmokeboxBlack", [(x, (R + .03) * math.sin(a), z + (R + .03) * math.cos(a)) for a in span(-2.5, 2.5, .1)], (0, 0, 1), .018)
    # the firebox over the trailing truck: fifteen feet long, and as wide as the rails allow
    top = [(1.45 * math.cos(a), 3.3 + 1.5 * math.sin(a)) for a in span(0, PI, .1)]
    p.prism("Paint", [(1.45, 1.75)] + top + [(-1.45, 1.75)], -8.5, -3.5, "x", .03)
    for x in span(-8.2, -3.8, 1.1):
        ring = [(y * 1.007, 3.3 + (q - 3.3) * 1.007) for y, q in top]
        p.tube("SmokeboxBlack", [(x, y, q) for y, q in [(1.455, 1.9)] + ring + [(-1.455, 1.9)]], .022, 5)
    p.box("Black", -8.4, -3.6, -1.25, 1.25, 1.3, 1.8, .06)  # ashpan
    for s in (-1, 1):
        for q in span(1.95, 3.3, .22):  # rows of staybolts
            p.rivets("Black", [(x, s * 1.45, q) for x in span(-8.3, -3.7, .23)], (0, s, 0), .016)
        # the running boards, edged in white, stepping down towards the front
        for a, b, h in ((-3.5, 5.3, 2.92), (5.3, 9.75, 2.66)):
            p.box("Black", a, b, *sorted((s * 1.1, s * 1.5)), h, h + .04, .006)
            p.box("White", a, b, *sorted((s * 1.5, s * 1.52)), h - .03, h + .05, .004)
            for x in span(a + .3, b - .3, 1.3):
                p.prism("Black", [(s * 1.1, h), (s * 1.48, h), (s * 1.15, h - .28)], x - .02, x + .02, "x")
        p.box("White", 5.27, 5.31, *sorted((s * 1.44, s * 1.52)), 2.63, 2.97, .004)
        p.tube("Steel", [(-3.4, s * 1.2, 4.32), (9.6, s * 1.2, 4.32)], .024, 6)
        for x in span(-3.0, 9.3, 1.37):
            p.cyl("Steel", (x, s * 1.14, 4.3), .032, .14, "y", seg=8)
        # steam pipes as thick as a man, to and from the cylinders
        p.tube("SmokeboxBlack", [(.2, s * 1.24, 2.56), (4.4, s * 1.24, 2.56), (6.3, s * 1.24, 2.42), (7.3, s * 1.22, 2.4)], .2, 16)
        p.tube("SmokeboxBlack", [(7.1, s * 1.2, 2.42), (7.9, s * 1.24, 2.42), (8.5, s * 1.24, 2.34), (8.85, s * 1.16, 2.14), (9.05, s * .98, 1.84)], .21, 16)
        p.tube("SmokeboxBlack", [(9.55, s * .98, 2.95), (9.75, s * 1.2, 2.6), (9.8, s * 1.22, 2.3), (9.75, s * 1.08, 1.98)], .17, 14)
        for x in (1.4, 3.1, 7.15):
            p.cyl("SmokeboxBlack", (x, s * 1.24, 2.56 if x < 5 else 2.4), .25, .1, "x", seg=22, bevel=.012)
        p.tube("SmokeboxBlack", [(1.7, s * 1.2, 2.9), (1.55, s * 1.28, 2.5), (1.45, s * 1.05, 2.1)], .16, 12)
        # reservoirs, lubricators and injectors, and pipework everywhere
        p.cyl("Black", (-2.1, s * 1.27, 2.5), .23, 2.3, "x", seg=24, bevel=.07)
        for x in (-2.9, -1.3):
            p.cyl("SmokeboxBlack", (x, s * 1.27, 2.5), .24, .05, "x", seg=24)
        for k in range(4):
            q = 3.05 + .09 * k
            y = s * (math.sqrt(R * R - (q - z) ** 2) + .03)
            p.tube("SmokeboxBlack", [(-3.4 + k * .4, y, q), (4.9 - k * .7, y, q), (5.1 - k * .7, y, q + .12), (8.9 - k * 1.1, y, q + .12)], .024, 5)
        for x in (-.6, .9, 3.4, 5.9, 7.6):  # pipes that climb over the boiler
            p.tube("SmokeboxBlack", [(x + .1 * math.sin(3 * a), s * (R + .025) * math.cos(a), z + (R + .025) * math.sin(a)) for a in span(-.2, 1.15, .13)], .022, 5)
        for x in (5.7, 6.1):
            p.box("Black", x - .15, x + .15, *sorted((s * 1.22, s * 1.44)), 2.7, 2.98, .03)
        p.box("Black", -7.6, -6.2, *sorted((s * 1.3, s * 1.52)), 1.9, 2.5, .05)
        p.cyl("Brass", (-5.6, s * 1.5, 2.3), .07, .4, "x", seg=14, bevel=.012)
        p.tube("Black", [(-6.2, s * 1.48, 2.2), (-4.4, s * 1.48, 2.2), (-3.4, s * 1.3, 2.5)], .06, 8)
        p.tube("Copper", [(-5.4, s * 1.5, 2.3), (-4.6, s * 1.52, 2.5), (-4.2, s * 1.5, 3.1), (-3.3, s * 1.34, 3.5)], .035, 8)
        for q in (1.02, 1.4):  # steps and rails by the cab
            p.box("Black", -10.4, -9.95, *sorted((s * 1.14, s * 1.46)), q, q + .04, .008)
        p.box("Black", -10.42, -10.38, *sorted((s * 1.14, s * 1.46)), .68, 1.95, .008)
        p.box("Black", -10.4, -9.95, *sorted((s * 1.14, s * 1.46)), .68, .72, .008)
    # along the top: sandboxes and a dome kept low to clear the bridges, turret, valves, stack and whistle
    for a, b in ((-.3, 2.0), (3.3, 5.6)):
        o = [(1.02, z + .8), (.95, 4.72), (.86, 4.92), (.7, 5.0), (-.7, 5.0), (-.86, 4.92), (-.95, 4.72), (-1.02, z + .8)]
        p.prism("Paint", o, a, b, "x", .09)
        for x in span(a + .45, b - .45, .7):
            p.cyl("Paint", (x, 0, 5.0), .14, .05, seg=18, bevel=.012)
        for s in (-1, 1):
            p.tube("SmokeboxBlack", [((a + b) / 2, s * .95, 4.7), ((a + b) / 2, s * 1.2, 4.1), ((a + b) / 2 - .3, s * 1.37, 3.4)], .024, 5)
    p.lathe("Paint", (2.65, 0, 4.7), [(.62, -.1), (.54, .05), (.48, .16), (.34, .27), (0, .31)], "z", 40, 60)
    p.box("Black", -4.6, -3.7, -.35, .35, 4.74, 4.98, .07)
    p.lathe("SmokeboxBlack", (8.35, 0, 4.7), [(.62, -.1), (.52, .03), (.47, .08), (.46, .26), (.5, .29), (.5, .34), (.38, .35), (.36, .1), (0, .1)], "z", 44, 45)
    for x, y in ((-2.2, .3), (-2.2, -.3), (-2.6, 0)):
        p.lathe("Brass", (x, y, 4.7), [(.09, 0), (.09, .1), (.06, .12), (.07, .28), (0, .3)], "z", 16)
    p.lathe("Brass", (-3.2, .62, 4.55), [(.05, 0), (.05, .1), (.12, .13), (.12, .42), (.09, .47), (0, .48)], "z", 20, 50)  # a deep chime whistle
    # the smokebox front
    p.lathe("SmokeboxBlack", (K, 0, z), [(R + .02, 0), (R, .05), (R * .74, .07), (R * .7, .11), (R * .3, .17), (0, .18)], "x", 56)
    p.rivets("SmokeboxBlack", [(K + .05, (R * .88) * math.cos(a), z + R * .88 * math.sin(a)) for a in span(0, TAU, .19)[:-1]], (1, 0, 0), .03)
    # the deck in front of it, edged in white, and the shield that hangs below
    D, E_ = 2.5, 11.0
    p.box("Black", 9.7, E_, -1.4, 1.4, D, D + .05, .01)
    p.box("White", E_, E_ + .025, -1.42, 1.42, D - .03, D + .07, .004)
    p.prism("SmokeboxBlack", [(-.98, 1.78), (.98, 1.78), (.98, 2.28), (.72, 2.5), (-.72, 2.5), (-.98, 2.28)], E_ - .12, E_ - .05, "x", .01)
    p.rivets("SmokeboxBlack", [(E_ - .05, y, 1.84) for y in span(-.9, .9, .15)] + [(E_ - .05, y, q) for y in (-.92, .92) for q in span(1.95, 2.25, .15)], (1, 0, 0), .016)
    for s in (-1, 1):
        p.box("White", 9.7, E_, *sorted((s * 1.4, s * 1.425)), D - .03, D + .07, .004)
        p.box("Black", E_ - .2, E_ - .1, *sorted((s * 1.2, s * 1.32)), 1.75, D, .01)
        # a pair of compound air pumps: steam cylinders above, air below, rods between
        y = s * .78
        for q, h, r in ((4.05, .42, .25), (3.4, .2, .14), (3.05, .5, .27)):
            p.cyl("Black", (K + .4, y, q), r, h, seg=26, bevel=.03)
        for q in (3.84, 4.26, 2.82, 3.3):
            p.cyl("SmokeboxBlack", (K + .4, y, q), .3, .05, seg=26, bevel=.01)
        for a in span(0, TAU - .1, TAU / 6):
            p.cyl("Black", (K + .4 + .2 * math.cos(a), y + .2 * math.sin(a), 3.58), .03, .5, seg=8)
        p.cyl("Black", (K + .45, y - s * .36, 4.0), .1, .5, seg=16, bevel=.02)
        p.tube("Black", [(K + .4, y, 4.28), (K + .35, y - s * .1, 4.45), (K + .1, y - s * .2, 4.45)], .05, 8)
        p.tube("Copper", [(K + .62, y, 3.0), (K + .72, y + s * .1, 2.8), (K + .6, y + s * .2, 2.58)], .035, 8)
        # rails up from the deck, curving over at the front corners
        p.tube("Steel", [(E_ - .05, s * 1.34, 1.7), (E_ - .05, s * 1.34, 3.25), (E_ - .12, s * 1.32, 3.36), (K + .1, s * 1.3, 3.9), (K - .1, s * 1.24, 4.1)], .026, 8)
        p.tube("Steel", [(E_ - .05, s * 1.34, 3.05), (E_ - .05, s * .95, 3.05), (E_ - .05, s * .95, D)], .024, 8)
        p.tube("Steel", [(K + .3, s * 1.34, D), (K + .3, s * 1.34, 3.72)], .022, 6)
        # marker lamps high on either side of the board
        p.cyl("LampBody", (K + .2, s * .5, 4.66), .08, .16, seg=14, bevel=.015)
    for k in range(9):  # the coolers between the pumps
        p.box("SmokeboxBlack", K + .25, K + .5, -.42, .42, 2.62 + k * .09, 2.655 + k * .09, .004)
    for y in (-.44, .44):
        p.box("SmokeboxBlack", K + .22, K + .52, y - .02, y + .02, 2.55, 3.45, .005)
    p.box("Black", K + .12, K + .2, -.36, .36, 4.5, 4.84, .015)  # the number board, and the bell beside it
    for y in (-.3, .3):
        p.box("Black", K - .1, K + .14, y - .02, y + .02, 4.52, 4.58, .004)
    p.tube("Black", [(K, -.66, 4.5), (K + .42, -.76, 4.84), (K + .5, -.76, 4.84)], .022, 6)
    p.lathe("Brass", (K + .42, -.76, 4.5), [(.2, .03), (.19, .06), (.13, .16), (.11, .26), (.06, .31), (0, .32)], "z", 26, 60)
    p.box("Black", E_ - .42, E_ - .02, -.2, .2, D + .05, D + .12, .01)  # the headlight, low down on the deck
    p.cyl("LampBody", (E_ - .2, 0, D + .36), .24, .38, "x", seg=30, bevel=.02)
    p.lathe("Steel", (E_ - .02, 0, D + .36), [(.15, 0), (.245, 0), (.245, .05), (.18, .06), (.15, .03)], "x", 30)
    # the cab, with two windows a side
    for s in (-1, 1):
        y = sorted((s * 1.42, s * 1.47))
        p.box("Paint", -10.45, -8.45, *y, 1.95, 3.15, .008)
        p.box("Paint", -10.45, -8.45, *y, 4.0, 4.36, .008)
        for a, b in ((-10.45, -10.2), (-9.4, -9.28), (-8.52, -8.45)):
            p.box("Paint", a, b, *y, 3.1, 4.05, .006)
        for a, b in ((-10.22, -9.38), (-9.3, -8.5)):
            frame(p, "Paint", a, b, 3.13, 4.03, *sorted((s * 1.43, s * 1.485)), .05, .05)
        p.box("Glass", -9.26, -8.54, *sorted((s * 1.44, s * 1.445)), 3.17, 3.99, 0)
        p.box("Leather", -10.15, -9.45, *sorted((s * 1.4, s * 1.52)), 3.1, 3.16, .02)  # the driver's elbow rest
        p.rivets("Paint", [(x, s * 1.47, q) for x in span(-10.38, -8.52, .18) for q in (2.02, 4.28)], (0, s, 0), .013)
        p.tube("Steel", [(-10.5, s * 1.5, 2.05), (-10.5, s * 1.5, 3.9)], .024, 6)
        p.box("Brass", -9.9, -9.0, *sorted((s * 1.47, s * 1.495)), 2.36, 2.7, .012)
        p.box("Black", -9.87, -9.03, *sorted((s * 1.47, s * 1.502)), 2.39, 2.67, .006)
        p.box("Glass", -8.44, -8.43, *sorted((s * 1.2, s * 1.4)), 3.5, 4.0, 0)
    p.box("Paint", -8.5, -8.45, -1.45, 1.45, 1.95, 4.36, .008)
    p.prism("Paint", under_roof(1.45, 1.55, 4.36, .46, 4.3), -8.5, -8.45)
    p.prism("RoofBlack", arch(1.55, 4.36, .46, .045, 26), -10.75, -8.35, sharp=30)
    for x in (-10.73, -9.5, -8.37):
        p.prism("RoofBlack", arch(1.56, 4.375, .46, .045, 26), x - .02, x + .02, sharp=30)
    p.box("Black", -10.6, -8.45, -1.4, 1.4, 1.8, 1.95, .012)
    p.box("Black", -8.75, -8.5, -1.0, 1.0, 1.95, 4.1, .06)
    for y, q in ((-.5, 3.75), (-.1, 3.85), (.35, 3.8), (.7, 3.6)):
        p.cyl("Brass", (-8.78, y, q), .11, .05, "x", seg=16, bevel=.01)
        p.cyl("White", (-8.81, y, q), .09, .01, "x", seg=16)
    for s in (-1, 1):
        p.box("Leather", -10.0, -9.5, *sorted((s * .75, s * 1.2)), 2.55, 2.68, .03)
        p.box("Black", -9.95, -9.55, *sorted((s * .85, s * 1.1)), 1.95, 2.55, .02)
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
        for m, e, g in (("Black", .018, .02), ("Lining", .022, 0)):
            p.text(m, "ELDERWICK  &  GULL HAVEN", (-s * g, s * (1.4 + e), 2.52 - g), .27, s)
        p.box("Paint", .36, L - .1, *sorted((s * 1.37, s * 1.44)), 3.9, 3.97, .012)
        p.box("Black", -L + .1, .3, *sorted((s * 1.0, s * 1.03)), 3.86, 3.9, .004)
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
    """After the Southern Railway's six-wheeled milk tank No. 4409 at Didcot (its wheelbase, 13 ft, is painted on the frame), with
    the straps and ladder of a Great Western one, No. 3037."""
    L, R, zc, H = 3.5, 1.05, 2.42, 2.9
    p = Part(c, "Body")
    xs = (2.275, 0, -2.275)
    chassis(p, L, xs, brake=False)
    p.lathe("TankPaint", (0, 0, zc), [(0, -H), (.5, -H + .03), (.9, -H + .1), (1.0, -H + .15), (R, -H + .24), (R, H - .24), (1.0, H - .15), (.9, H - .1), (.5, H - .03), (0, H)], "x", 64, 30)
    for x in (-2.35, -1.1, 1.1, 2.35):
        p.lathe("TankPaint", (x, 0, zc), [(R, -.05), (R + .014, -.05), (R + .014, .05), (R, .05)], "x", 64)
    for s in (-1, 1):
        for x in (-2.35, -1.1, 1.1, 2.35):  # the straps are drawn tight by screws on the frame
            p.box("Black", x - .03, x + .03, *sorted((s * (R + .0), s * (R + .05))), 1.55, zc, .006)
            p.tube("Steel", [(x, s * (R + .04), 1.95), (x, s * (R + .06), 1.45)], .022, 8)
            p.box("Black", x - .09, x + .09, *sorted((s * 1.0, s * 1.2)), 1.32, 1.5, .012)
            p.cyl("Steel", (x, s * (R + .05), 1.53), .05, .06, seg=6)
        for x in (-1.75, -.55, .55, 1.75):  # wooden chocks
            p.prism("WoodGrey", [(s * .42, 1.3), (s * 1.16, 1.3), (s * 1.02, 1.64), (s * .9, 1.66), (s * .7, 1.5), (s * .42, 1.39)][::s], x - .1, x + .1, "x")
        p.box("Black", -.95, .95, *sorted((s * 1.19, s * 1.245)), 1.3, 1.5, .01)  # where the long ties meet
        for d in (-1, 1):
            p.tube("Black", [(d * .72, s * 1.27, 1.42), (d * 3.2, s * 1.27, 2.7)], .038, 10)
            p.cyl("Black", (d * .72, s * 1.25, 1.42), .1, .08, "y", seg=18, bevel=.012)
            p.tube("Steel", [(d * 3.14, s * 1.27, 2.67), (d * 3.38, s * 1.27, 2.79)], .05, 8)
            for y in (.45, .8):
                p.prism("Black", [(s * y - .06, 1.32), (s * y + .06, 1.32), (s * (y * .8) + .05, 2.55), (s * (y * .8) - .05, 2.55)], d * 3.16 - .035, d * 3.16 + .035, "x", .006)
            for x in xs:  # rubber springs hang at the ends of the leaves
                p.cyl("Rubber", (x + d * .57, s * 1.3, .72), .1, .24, seg=16, bevel=.02)
                p.cyl("Steel", (x + d * .57, s * 1.3, .57), .05, .05, seg=10)
        # a ladder up to the walkway and the lid
        for x in (-.17, .17):
            p.tube("Black", [(x, s * 1.24, 1.4), (x, s * 1.16, 2.3), (x, s * 1.09, 2.75), (x, s * .82, 3.2), (x, s * .42, 3.52), (x, s * .2, 3.56)], .022, 8)
        for y, z in ((1.22, 1.62), (1.2, 1.86), (1.175, 2.1), (1.14, 2.38), (1.1, 2.68), (.98, 2.96), (.8, 3.22), (.55, 3.42)):
            p.tube("Black", [(-.17, s * y, z), (.17, s * y, z)], .016, 6)
        p.tube("Steel", [(-1.5, s * 1.36, .88), (-.3, s * 1.36, .7), (.1, s * 1.36, .68)], .027)
        p.prism("Black", [(-.3, 1.03), (-.22, 1.03), (0, .72), (.22, 1.03), (.3, 1.03), (.05, .6), (-.05, .6)], s * 1.0 - .02, s * 1.0 + .02, "y")
    for d in (-1, 1):
        p.box("Black", *sorted((d * 3.1, d * 3.24)), -1.28, 1.28, 2.5, 2.74, .012)  # the beam that holds the tank endways
        p.box("WoodGrey", *sorted((d * 2.8, d * 3.1)), -.5, .5, 2.52, 2.72, .02)
        p.lathe("Steel", (d * 2.93, 0, 1.75), [(.13, 0), (.13, d * .07), (.05, d * .1), (.05, d * .2), (0, d * .2)], "x", 18)
    p.lathe("Steel", (0, 0, zc + R), [(.34, -.05), (.34, .07), (.28, .07), (.28, -.02)], "z", 32, 40)
    p.cyl("Interior", (0, 0, zc + R), .28, .03, seg=24)
    lid = Part(c, "Lid", (-.38, 0, zc + R + .08))                # hinged at one side
    lid.lathe("Steel", (.38, 0, 0), [(0, 0), (.38, 0), (.38, .04), (.2, .09), (0, .1)], "z", 32, 40)
    for k in range(6):
        t = TAU * (k + .5) / 6
        lid.cyl("Steel", (.38 + .34 * math.cos(t), .34 * math.sin(t), .06), .035, .08, seg=8)
    lid.tube("Steel", [(.22, 0, .16), (.54, 0, .16)], .018, 6)
    lid.cyl("Steel", (.38, 0, .12), .03, .1, seg=10)
    lid.done()
    # the words follow the curve of the tank
    for s in (-1, 1):
        for words, h, rows in ((["ELDERWICK", "DAIRY"], .5, .42), (["FRESH", "MILK"], .24, -.06)):
            for words_, x in zip(words, ((-1.36, 1.3) if h > .4 else (-.64, .62))):
                for m, e, g in (("Black", .018, .025), ("White", .022, 0)):
                    p.text(m, words_, (-s * x - s * g, 0, rows - g), h * (.7 if h > .4 else .85), s, (zc, R + .002 + e))
    p.done()
    for i, x in enumerate(xs):
        wheelset(c, f"Axle{i}", x, .53, 8, "Wheel")


def m_brake_van(c):
    """After the Great Western's Toads, Nos. 56400 and 68500: a long cabin with a deep open veranda at one end."""
    L, W, Z, T, M = 4.2, 1.3, 1.33, 3.62, "BrakeGrey"
    V, G, H = -.85, -1.62, 2.58  # where the cabin ends, where the gate ends, and the top of the veranda's sides
    p = Part(c, "Body")
    chassis(p, L, (2.8, -2.8), brake=False)
    p.box("WoodGrey", -L, L, -W + .05, W - .05, 1.3, Z + .04, .006)
    p.box(M, V + .05, L - .05, -W + .05, W - .05, Z, T, .01)
    bulk = sorted((V, V + .06))
    planks(p, M, *bulk, -W + .05, W - .05, Z, T + .04, 11, 64)
    p.box(M, V - .04, V, .05, .72, Z, 3.5, .008)  # the cabin door, and a window beside it
    for y, a, b in ((.385, .2, 2.75), (-.55, .26, 2.6)):
        p.box("Interior", V - .05, V, y - a, y + a, b, 3.35, 0)
        p.box("Glass", V - .058, V - .052, y - a, y + a, b, 3.35, 0)
        for q in ((y - a - .05, y - a, b - .05, 3.4), (y + a, y + a + .05, b - .05, 3.4), (y - a, y + a, b - .05, b), (y - a, y + a, 3.35, 3.4)):
            p.box(M, V - .075, V - .03, *q, .006)
    p.ball("Brass", (V - .08, .14, 2.35), .035, (1, 1, 1), 2)
    planks(p, M, L - .06, L, -W + .05, W - .05, Z, T + .04, 11, 66)
    planks(p, M, -L, -L + .07, -W + .05, W - .05, Z, H, 6, 67)
    for s in (-1, 1):
        o = s * W
        side = sorted((s * (W - .06), o))
        planks(p, M, V, L, *side, Z, T, 11, 60 + s)
        planks(p, M, -L, G, *side, Z, H, 6, 70 + s)
        planks(p, M, G + .02, V - .02, *sorted((s * (W - .08), s * (W - .03))), Z + .05, H - .03, 6, 74 + s)  # the gate
        p.box(M, V, L, *sorted((o - s * .01, o + s * .02)), Z - .02, Z + .36, .005)  # a plate along the foot
        p.rivets(M, [(x, o + s * .02, Z + .3) for x in span(V + .1, L, .2)], (0, s, 0), .014)
        p.box(M, -L, G, *sorted((s * (W - .09), s * (W + .03))), H, H + .04, .006)
        p.box(M, -L, L, *sorted((s * (W - .05), s * (W + .03))), T - .05, T + .02, .006)
        for x in (V + .035, V + 1.27, V + 2.53, V + 3.8, L - .035):
            p.box(M, x - .035, x + .035, *sorted((o - s * .01, o + s * .06)), Z, T, .008)
            p.rivets(M, [(x + e, o + s * .002, z) for e in (-.06, .06) for z in span(Z + .45, T - .05, .22)], (0, s, 0), .013)
        for x in (-L + .035, G):
            p.box(M, x - .035, x + .035, *sorted((o - s * .01, o + s * .045)), Z, H, .008)
        p.prism(M, [(-L + .1, Z + .04), (-L + .2, Z + .04), (G - .08, H - .04), (G - .18, H - .04)][::-1], *sorted((o, o + s * .03)), "y") if s < 0 else \
            p.prism(M, [(-L + .1, Z + .04), (-L + .2, Z + .04), (G - .08, H - .04), (G - .18, H - .04)], *sorted((o, o + s * .03)), "y")
        p.box(M, -L, -L + .11, *sorted((o - s * .11, o)), H, T, .01)  # corner posts carry the roof
        # white handrails: one long rail, and a loop by the gate for the guard to catch hold of
        y = o + s * .1
        p.tube("White", [(V + .1, o, 1.95), (V + .1, y, 1.97), (V + .1, y, 2.46), (L - .06, y, 2.46), (L - .06, o, 2.46)], .024, 8)
        p.tube("White", [(V + .1, y, 1.97), (L - .06, y, 1.97), (L - .06, y, 2.46)], .024, 8)
        p.tube("White", [(-L + .08, o, 1.52), (-L + .08, y, 1.54), (-L + .08, y, 2.4), (G - .06, y, 2.4), (G - .06, y, 1.54), (-L + .08, y, 1.54)], .024, 8)
        for x in span(V + 1.27, L - .3, 1.265):
            p.cyl("White", (x, o + s * .06, 2.46), .03, .08, "y", seg=8)
        p.tube("Steel", [(V + .2, o, 2.75), (V + .2, o + s * .07, 2.77), (V + .2, o + s * .07, 3.0), (V + .2, o, 3.02)], .018, 6)
        # footboards the whole length, hung from the frame, and a short one under the gate
        p.box("WoodGrey", -3.9, 3.9, *sorted((s * 1.28, s * 1.56)), .42, .48, .008)
        p.box("WoodGrey", G - .25, V + .25, *sorted((s * 1.26, s * 1.52)), .92, .97, .008)
        for x in (-3.7, -1.75, -.7, 1.2, 3.7):
            p.tube("Black", [(x, s * 1.24, 1.15), (x, s * 1.42, .98), (x, s * 1.42, .42)], .022, 6)
        for x in (-2.8, 2.8):
            d = -.64 if x > 0 else .64
            p.box("Black", x + d - .05, x + d + .05, s * .86 - .07, s * .86 + .07, .3, .78, .02)
        p.box(M, -L + .12, -L + .75, *sorted((s * .5, s * 1.16)), Z + .04, 2.1, .02)  # sand boxes
        for y_, x, d in ((s * .85, -L - .02, -1), (s * .85, L + .04, 1)):  # side and tail lamps
            if s > 0:
                p.box("Black", *sorted((x, x + d * .1)), y_ - .03, y_ + .03, 2.58, 2.62, .004)
                p.cyl("LampBody", (x + d * .13, y_, 2.78), .12, .28, seg=16, bevel=.02)
                p.cyl("LampBody", (x + d * .13, y_, 2.95), .06, .08, seg=12, bevel=.01)
                p.cyl("LampRed", (x + d * .26, y_, 2.78), .08, .03, "x", seg=18)
    for y in (-.4, .4):
        for x, d, t in ((-L, -1, H), (L, 1, T)):
            p.box(M, *sorted((x, x + d * .06)), y - .035, y + .035, Z, t, .008)
    # the brake column
    p.cyl("Black", (-2.9, 0, 1.9), .05, 1.1, seg=14)
    p.lathe("Black", (-2.9, 0, 1.36), [(.16, 0), (.16, .04), (.07, .1), (.05, .2)], "z", 18)
    p.tube("Steel", [(-2.9, -.34, 2.47), (-2.9, .34, 2.47)], .03)
    p.cyl("Steel", (-2.9, .3, 2.55), .03, .16, seg=10)
    for x in (L - .06, V):
        p.prism(M, under_roof(W, W + .1, T, .4, T - .04), x, x + .06)
    p.prism("RoofGrey", arch(W + .1, T, .4, .045, 26), -L - .08, L + .08, sharp=30)
    for x in (-L - .06, -2.9, -1.7, L + .06):  # hoops under the roof
        p.prism(M, arch(W + .09, T - .035, .4, .04, 26), x - .03, x + .03, sharp=30)
    p.cyl("Black", (2.6, .45, 4.2), .08, .6, seg=16)
    p.lathe("Black", (2.6, .45, 4.48), [(.14, 0), (.14, .03), (.03, .12), (0, .12)], "z", 16)
    for s in (-1, 1):  # letters either end of the cabin, whichever side it is seen from
        for words, x in (("E", -.2 if s < 0 else 3.45), ("G", 3.45 if s < 0 else -.2)):
            p.text("Black", words, (x - s * .03, s * (W + .005), 3.02), .42, s)
            p.text("White", words, (x, s * (W + .009), 3.05), .42, s)
    p.done()
    for i, x in enumerate((2.8, -2.8)):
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
    w.prism("Black", [(x * 1.09 + (.02 if x > 0 else -.02), y * 1.22) for x, y in out], -.05, .03, "y", .005)
    w.prism("White", out, .02, .06, "y", .005)
    w.prism("White", out, -.08, -.04, "y", .005)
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


# --- the tidal coast --------------------------------------------------------

def battlement(p, mat, x0, x1, y0, y1, z, t=.3, h=.55):
    """A parapet with merlons round the top of something square."""
    for a, b, c_, d in ((x0, x1, y0, y0 + t), (x0, x1, y1 - t, y1), (x0, x0 + t, y0, y1), (x1 - t, x1, y0, y1)):
        p.box(mat, a, b, c_, d, z, z + h * .5, .01)
        long = max(b - a, d - c_)
        n = max(2, round(long / 1.05))
        for i in range(n + 1):
            u = (long - .5) * i / n
            if b - a > d - c_:
                p.box(mat, a + u, a + u + .5, c_, d, z + h * .45, z + h, .01)
            else:
                p.box(mat, a, b, c_ + u, c_ + u + .5, z + h * .45, z + h, .01)


def lancet(p, x, y, z, w=.28, h=1.1, s=-1):
    """A pointed window in a dressed stone surround, in a wall that faces -Y."""
    o = lambda k: [(x - w * k, z - .08 * (k > 1)), (x + w * k, z - .08 * (k > 1)), (x + w * k, z + h * .6), (x + w * k * .55, z + h * .86), (x, z + h * (.94 + .1 * k)), (x - w * k * .55, z + h * .86), (x - w * k, z + h * .6)]
    p.prism("Flag", [(a, b) for a, b in o(1.5)], *sorted((y, y + s * .06)), "y", .005)
    p.prism("Interior", [(a, b) for a, b in o(1)], *sorted((y, y + s * .09)), "y", .003)


def m_castle(c):
    """After photographs of St Michael's Mount: a square keep with a stair turret, the chapel's gable with its rose window, a
    lower wing, and a terrace with battlements. Two thirds of the real size. The front is -Y."""
    p = Part(c, "Castle")
    S = "Granite"
    p.box(S, -7.4, 8.4, -4.6, 4.2, -4.5, .5, .04)                 # the terrace
    battlement(p, S, -7.4, 8.4, -4.6, 4.2, .5, .28, .5)
    p.box(S, -2.3, 1.7, -1.6, 2.4, .2, 9.2, .03)                  # the keep
    p.box("Flag", -2.42, 1.82, -1.72, 2.52, 8.7, 8.86, .01)
    battlement(p, S, -2.4, 1.8, -1.7, 2.5, 9.2, .3, .7)
    p.box(S, -2.9, -1.7, 1.5, 2.9, .2, 10.9, .03)                  # its turret
    battlement(p, S, -2.95, -1.65, 1.45, 2.95, 10.9, .2, .5)
    for x in (-1.2, .6):
        lancet(p, x, -1.6, 6.4, .22, 1.2)
    lancet(p, -.3, -1.6, 3.6, .3, 1.5)
    # the chapel, its gable to the front
    p.box(S, 2.3, 6.3, -2.4, 3.6, .2, 4.3, .03)
    p.prism(S, [(2.3, 4.28), (6.3, 4.28), (4.3, 6.7)], -2.4, -2.05, "y")
    p.prism(S, [(2.3, 4.28), (6.3, 4.28), (4.3, 6.7)], 3.25, 3.6, "y")
    for s in (-1, 1):
        q = [(4.3, 6.55), (4.3 + s * 2.25, 3.85), (4.3 + s * 2.25, 3.72), (4.3, 6.4)]
        p.prism("Slate", q if s > 0 else q[::-1], -2.05, 3.25, "y")
    p.cyl("Flag", (4.3, -2.42, 4.75), .62, .1, "y", seg=28)
    p.cyl("Interior", (4.3, -2.46, 4.75), .5, .1, "y", seg=28)
    for i in range(6):
        a = PI * i / 6
        p.tube("Flag", [(4.3 - .5 * math.cos(a), -2.52, 4.75 - .5 * math.sin(a)), (4.3 + .5 * math.cos(a), -2.52, 4.75 + .5 * math.sin(a))], .035, 5)
    for x in (3.5, 5.1):
        lancet(p, x, -2.4, 2.0, .25, 1.5)
    door(p, 4.3, -2.4, .5, .36, 1.5, mat="BoatBlue")
    # a stone bellcote on the gable, its bell hung in an arch, as on many a Cornish chapel
    p.box(S, 3.62, 4.98, -2.56, -1.9, 5.8, 6.75, .04)
    p.box("Flag", 3.55, 5.05, -2.62, -1.84, 6.7, 6.82, .02)
    for x in (3.68, 4.64):
        p.box(S, x, x + .28, -2.5, -1.96, 6.8, 8.0, .03)
    curve = [(4.3 + .36 * math.cos(t), 7.9 + .36 * math.sin(t)) for t in span(0, PI, PI / 12)]
    p.prism(S, [(4.92, 7.9), (4.92, 8.2), (4.3, 9.0), (3.68, 8.2), (3.68, 7.9)] + curve[::-1], -2.5, -1.96, "y")
    for s in (-1, 1):
        q = [(4.3, 9.1), (4.3 + s * .74, 8.16), (4.3 + s * .74, 8.06), (4.3, 9.0)]
        p.prism("Flag", q if s > 0 else q[::-1], -2.56, -1.9, "y")
    p.tube("Flag", [(4.3, -2.23, 9.0), (4.3, -2.23, 9.85)], .05, 6)
    p.tube("Flag", [(4.05, -2.23, 9.55), (4.55, -2.23, 9.55)], .05, 6)
    for x in (2.25, 6.35):                                         # buttresses
        p.box(S, x - .22, x + .22, -2.75, -2.3, .2, 3.4, .03)
    # the lower wing, and two chimneys
    p.box(S, -6.6, -2.3, -2.0, 2.2, .2, 3.9, .03)
    battlement(p, S, -6.65, -2.2, -2.05, 2.25, 3.9, .26, .5)
    for x in (-5.8, -4.5, -3.2):
        for z in (.9, 2.5):
            p.box("Flag", x - .42, x + .42, -2.05, -1.95, z - .08, z + .88, .01)
            for d in (-.19, .19):
                p.box("Interior", x + d - .15, x + d + .15, -2.08, -1.95, z, z + .8, .005)
    for x, y in ((-5.9, 1.4), (-3.1, 1.6)):
        p.lathe(S, (x, y, 3.9), [(.34, 0), (.34, 2.3), (.44, 2.4), (.44, 2.65), (.22, 2.65), (.22, 2.5)], "z", 8, 20)
    p.tube("White", [(-.3, .4, 9.2), (-.3, .4, 13.2)], .05, 7)
    p.ball("Brass", (-.3, .4, 13.25), .1, sub=1)
    p.done()
    f = Part(c, "Flag", (-.3, .4, 12.5), p.obj)
    cloth = [(.05 + 2.0 * i / 12, .11 * math.sin(i * .9) * min(1, i / 4)) for i in range(13)]
    for mat, z0, z1 in (("BoatBlue", -.6, -.16), ("FlowerYellow", -.16, .16), ("BoatBlue", .16, .6)):
        f.prism(mat, [(x, y - .012) for x, y in cloth] + [(x, y + .012) for x, y in reversed(cloth)], z0, z1, "z")
    f.done()
    b = Part(c, "Bell", (4.3, -2.23, 7.92), p.obj)
    b.box("Wood", -.34, .34, -.06, .06, -.05, .07, .01)
    b.lathe("Brass", (0, 0, -.72), [(.3, 0), (.31, .03), (.22, .2), (.18, .5), (.12, .62), (0, .66)], "z", 24, 60)
    b.ball("Iron", (0, 0, -.74), .06, sub=1)
    b.done()
    g = Part(c, "Lit", (0, 0, 0), p.obj)  # candlelight in the chapel, shown while the bell rings
    g.cyl("Candle", (4.3, -2.465, 4.75), .48, .1, "y", seg=28)
    for x in (3.5, 5.1):
        g.prism("Candle", [(x - .25, 2.0), (x + .25, 2.0), (x + .25, 2.9), (x + .14, 3.29), (x, 3.56), (x - .14, 3.29), (x - .25, 2.9)], -2.51, -2.45, "y")
    g.done()


def m_refuge_box(c):
    """The refuge on the way to Lindisfarne: a white boarded hut high on timber legs, with a green door and a long flight of
    steps. The ground is at z = 0 and the steps come down towards -Y."""
    p = Part(c, "Hut")
    for x in (-.85, .85):
        for y in (-.75, .75):
            p.box("WoodGrey", x - .11, x + .11, y - .11, y + .11, -2.0, 4.3, .02)
    for y in (-.75, .75):
        p.tube("WoodGrey", [(-.85, y, .6), (.85, y, 3.9)], .05, 6)
        p.tube("WoodGrey", [(.85, y, .6), (-.85, y, 3.9)], .05, 6)
    p.box("WoodGrey", -1.15, 1.15, -1.6, 1.0, 4.2, 4.4, .02)
    p.box("White", -.95, .95, -.85, .85, 4.4, 6.5, .01)
    for k in range(11):
        z = 4.45 + k * .19
        p.box("White", -.99, .99, -.89, .89, z, z + .15, .012)
    p.prism("White", [(-.95, 6.5), (.95, 6.5), (0, 7.1)], -.88, .88, "y")
    for s in (-1, 1):
        q = [(0, 7.2), (s * 1.2, 6.42), (s * 1.2, 6.34), (0, 7.1)]
        p.prism("RoofGrey", q if s > 0 else q[::-1], -1.05, 1.05, "y")
    door(p, -.25, -.89, 4.45, .34, 1.7, mat="DoorPaint")
    p.box("Interior", .42, .78, -.93, -.88, 5.3, 5.8, .005)
    n = 13
    for k in range(n):
        y, z = -1.6 - 3.0 * k / n, 4.3 - 4.5 * k / n
        p.box("WoodGrey", -.6, .1, y - .2, y + .04, z - .05, z + .01, .01)
    for x in (-.64, .14):
        p.tube("WoodGrey", [(x, -1.55, 4.25), (x, -4.7, -.5)], .07, 6)
        p.tube("White", [(x, -1.55, 5.1), (x, -4.7, .4)], .04, 6)
        for k in (0, .33, .66, 1):
            p.tube("White", [(x, -1.55 - 3.15 * k, 4.25 - 4.75 * k), (x, -1.55 - 3.15 * k, 5.1 - 4.7 * k)], .04, 6)
    for a, b in (((-1.1, -1.55), (-.64, -1.55)), ((.14, -1.55), (1.1, -1.55)), ((1.1, -1.55), (1.1, -.9)), ((-1.1, -1.55), (-1.1, -.9))):
        p.tube("White", [(*a, 5.1), (*b, 5.1)], .04, 6)
    p.tube("Iron", [(.95, -.85, 6.2), (.95, -1.3, 6.2)], .03, 5)      # the bell
    p.lathe("Brass", (.95, -1.25, 5.82), [(.2, 0), (.16, .08), (.12, .24), (.05, .32), (0, .33)], "z", 14)
    p.done()


def m_withy(c):  # a pole that shows the way over the sands
    p = Part(c, "Pole")
    p.tube("WoodGrey", [(0, 0, -1.5), (.03, .02, 1.6), (.1, .03, 3.6)], .06, 7)
    for k in range(3):
        p.lathe("White", (.03 + .02 * k, .02, 1.5 + k * .55), [(.0, 0), (.072, 0), (.072, .26), (0, .26)], "z", 8)
    for k in range(7):
        a = k * .9
        p.tube("Straw", [(.09, .03, 3.2), (.09 + .22 * math.cos(a), .03 + .22 * math.sin(a), 3.75 + .05 * (k % 3))], .018, 4)
    p.done()


def m_seal(c):
    """A common seal lying on a sandbank with its head and its tail up, as they do in the photographs."""
    from mathutils import noise
    p = Part(c, "Body")
    spots = lambda q: "SealDark" if noise.noise(q * 7) + .5 * noise.noise(q * 17) > .2 - .5 * max(0, q.z - .3) else "SealPale"
    flesh(p, [[(-1.05, 0, .5, .09, .07, .05), (-.85, 0, .33, .12, .1, .09), (-.5, 0, .22, .2, .2, .17), (-.05, 0, .25, .25, .28, .24), (.35, 0, .29, .2, .24, .24), (.55, 0, .37, .13, .18, .2)],
              *both((-1.1, .05, .55, .07, .035, .05), (-1.24, .13, .66, .07, .05, .03)), *both((.33, .24, .16, .12, .05, .07), (.24, .33, .08, .1, .05, .03))], spots, .03, 1500, soft=2)
    p.done()
    h = Part(c, "Head", (.56, 0, .38), p.obj)
    flesh(h, [[(0, 0, .02, .12, .16, .18), (.14, 0, .15, .11, .13, .14), (.24, 0, .27, .12, .125, .12), (.36, 0, .25, .075, .085, .07)]], spots, .024, 700, soft=2)
    for s in (-1, 1):
        h.ball("Black", (.31, s * .085, .32), .024, sub=1)
        h.ball("Black", (.43, s * .022, .275), .014, sub=1)
    h.done()


# --- animals ----------------------------------------------------------------

def flesh(p, chains, coat, voxel=.035, tris=3200, shag=0.0, soft=3):
    """One skin over chains of ovals [(x, y, z, half length, half width, half height)]. `coat` gives the surface at a place."""
    from mathutils import noise
    t = bmesh.new()
    for ch in chains:
        for k in range(max(len(ch) - 1, 1)):
            q, w = ch[k], ch[min(k + 1, len(ch) - 1)]
            far = math.dist(q[:3], w[:3])
            n = max(1, int(far / (.35 * min(min(q[3:]), min(w[3:])))))
            for h in range(n + 1):
                u = h / n
                o = [q[m] + (w[m] - q[m]) * u for m in range(6)]
                bmesh.ops.create_icosphere(t, subdivisions=3 if max(o[3:]) > .15 else 2, radius=1, matrix=Matrix.Translation(o[:3]) @ Matrix.Diagonal((*o[3:], 1)))
    me = bpy.data.meshes.new("flesh")
    t.to_mesh(me)
    t.free()
    ob = bpy.data.objects.new("flesh", me)
    bpy.context.scene.collection.objects.link(ob)
    m = ob.modifiers.new("r", "REMESH")
    m.mode, m.voxel_size = "VOXEL", voxel
    m = ob.modifiers.new("s", "SMOOTH")
    m.factor, m.iterations = .5, soft
    dg = bpy.context.evaluated_depsgraph_get()
    if shag:
        done = bpy.data.meshes.new_from_object(ob.evaluated_get(dg))
        ob.modifiers.clear()
        ob.data = done
        for v in done.vertices:
            v.co += v.normal * shag * (noise.noise(v.co * 11) + .6 * noise.noise(v.co * 23))
    m = ob.modifiers.new("d", "DECIMATE")
    dg = bpy.context.evaluated_depsgraph_get()
    m.ratio = min(1.0, tris / max(1, sum(len(f.vertices) - 2 for f in ob.evaluated_get(dg).to_mesh().polygons)))
    dg = bpy.context.evaluated_depsgraph_get()
    done = bpy.data.meshes.new_from_object(ob.evaluated_get(dg))
    bm = bmesh.new()
    bm.from_mesh(done)
    of = [coat(f.calc_center_median()) for f in bm.faces]
    for mat in sorted(set(of)):
        if mat not in p.mats:
            p.mats.append(mat)
            p.mesh.materials.append(bpy.data.materials.get(mat) or bpy.data.materials.new(mat))
    for f, mat in zip(bm.faces, of):
        f.material_index, f.smooth = p.mats.index(mat), True
    bm.to_mesh(done)
    p.bm.from_mesh(done)
    bm.free()
    bpy.data.objects.remove(ob)


def both(*rows):
    return [[(x, s * y, *q) for x, y, *q in rows] for s in (-1, 1)]


def m_cow(c):
    """An Ayrshire, measured off the plate in "File:AYESHIRE COW (23232441720).jpg" on Wikimedia Commons: 1.35 m at the
    withers. The head and neck are a part of their own, hinged at the shoulder, so that she can graze."""
    from mathutils import noise
    p = Part(c, "Body")
    trunk = [(-.84, 0, 1.3, .17, .21, .24), (-.6, 0, 1.17, .22, .29, .39), (-.2, 0, 1.06, .28, .35, .49), (.2, 0, 1.05, .28, .36, .5), (.52, 0, 1.11, .24, .28, .46), (.78, 0, 1.1, .17, .2, .36)]
    hooks = both((-.52, .22, 1.5, .09, .08, .07), (-.9, .12, 1.42, .07, .07, .08))
    fore = both((.64, .2, .95, .14, .09, .22), (.7, .19, .66, .085, .07, .1), (.7, .17, .42, .062, .06, .07), (.68, .17, .15, .042, .042, .05), (.71, .17, .07, .055, .05, .04))
    hind = both((-.7, .2, 1.05, .2, .13, .25), (-.76, .21, .72, .13, .09, .13), (-.89, .19, .44, .065, .05, .08), (-.84, .18, .16, .042, .042, .05), (-.8, .18, .07, .055, .05, .04))

    def coat(q):
        if q.z < .06:
            return "Black"
        if q.z < .62:
            return "CowWhite" if abs(q.y) < .1 or -.5 < q.x < .5 or noise.noise(q * 7) > .33 else "CowRed"
        if q.z < .78 and -.5 < q.x < .5:
            return "CowWhite"
        n = noise.noise(Vector((q.x * 2.3 + 4, q.y * 1.5 + (3 if q.y > 0 else 0), q.z * 2.1 + 1))) + .35 * noise.noise(q * 6) + .12 * noise.noise(q * 15)
        return "CowRed" if n > -.07 - .2 * max(0, q.z - 1.2) else "CowWhite"
    flesh(p, [trunk, *hooks, *fore, *hind], coat, .024, 9000)
    flesh(p, [[(-.47, 0, .6, .22, .19, .17)], *both((-.4, .07, .44, .022, .022, .05)), *both((-.53, .07, .44, .022, .022, .05))], lambda q: "Udder", .025, 500)
    p.tube("CowRed", [(-.93, 0, 1.5), (-1.03, 0, 1.42), (-1.06, 0, 1.1), (-1.05, 0, .72)], .028, 6)
    p.lathe("Black", (-1.05, 0, .4), [(0, 0), (.03, .06), (.05, .2), (.035, .34), (0, .38)], "z", 8)
    p.done()
    at = Vector((.72, 0, 1.22))
    h = Part(c, "Head", at, p.obj)
    neck = [(-.02, 0, 0, .14, .16, .3), (.2, 0, .14, .12, .12, .21), (.42, 0, .3, .1, .095, .15), (.56, 0, .38, .09, .09, .11)]
    face = [(.6, 0, .4, .1, .105, .1), (.74, 0, .3, .1, .09, .11), (.9, 0, .17, .07, .065, .08), (1.0, 0, .1, .06, .07, .06)]
    dewlap = [(.1, 0, -.18, .12, .05, .14), (.34, 0, .08, .1, .05, .12)]
    ears = both((.54, .12, .42, .035, .05, .03), (.5, .22, .42, .025, .05, .045))

    def hide(q):
        if q.x > .96:
            return "Udder"
        return "CowWhite" if abs(q.y) < .035 and q.x > .66 and q.z > .2 or q.x < .2 and noise.noise(Vector((q.x * 3 + 9, q.y * 2, q.z * 3))) < -.12 else "CowRed"
    flesh(h, [neck, face, dewlap, *ears], hide, .022, 2600, soft=2)
    for s in (-1, 1):
        for a, b, r in (((.56, .08, .48), (.57, .17, .56), .026), ((.57, .17, .56), (.6, .2, .68), .02), ((.6, .2, .68), (.58, .17, .79), .012)):
            h.tube("Horn", [(a[0], s * a[1], a[2]), (b[0], s * b[1], b[2])], r, 7)
            h.ball("Horn", (b[0], s * b[1], b[2]), r * .97, sub=1)
        h.ball("Black", (.72, s * .088, .36), .018, sub=1)
        h.ball("Black", (1.05, s * .03, .12), .012, sub=1)
    h.done()


def m_sheep(c):
    """A Swaledale, after "File:Ranelands Farm, Swaledale.jpg" on Wikimedia Commons: a black face with a white muzzle,
    curled horns, and a long loose fleece that hangs to the knee. The head is hinged, to graze."""
    from mathutils import noise
    p = Part(c, "Body")
    fleece = [(-.4, 0, .64, .17, .2, .25), (-.1, 0, .62, .22, .25, .27), (.2, 0, .63, .2, .23, .27), (.38, 0, .66, .13, .16, .21)]
    skirt = both((-.38, .13, .46, .13, .09, .17), (-.4, .13, .33, .08, .06, .09)) + both((.24, .12, .44, .12, .08, .13))
    flesh(p, [fleece, *skirt, [(-.55, 0, .62, .05, .06, .12), (-.56, 0, .42, .04, .05, .1)]], lambda q: "Fleece", .028, 2600, .028, 1)
    leg = lambda q: "Black" if noise.noise(q * 9) > -.12 or q.z < .05 else "White"
    flesh(p, both((.27, .11, .4, .05, .045, .06), (.27, .11, .24, .036, .034, .05), (.26, .11, .07, .026, .026, .04), (.28, .11, .035, .036, .032, .03))
          + both((-.36, .11, .38, .06, .045, .06), (-.43, .11, .24, .036, .032, .05), (-.4, .11, .07, .026, .026, .04), (-.38, .11, .035, .036, .032, .03)), leg, .016, 900, soft=1)
    p.done()
    h = Part(c, "Head", (.36, 0, .66), p.obj)
    flesh(h, [[(0, 0, .02, .13, .15, .19), (.14, 0, .13, .11, .12, .14), (.2, 0, .2, .07, .08, .09)]], lambda q: "Fleece", .026, 700, .022, 1)
    flesh(h, [[(.25, 0, .25, .075, .065, .075), (.35, 0, .18, .06, .052, .06), (.45, 0, .1, .042, .042, .045)], *both((.23, .08, .25, .02, .03, .02), (.21, .15, .24, .015, .03, .028))],
          lambda q: "White" if q.x > .385 else "Black", .016, 800, soft=2)
    for s in (-1, 1):
        o = []
        for k in range(15):
            a = 1.9 - k * .42
            r = .115 - .0055 * k
            o.append((.2 + r * math.cos(a), s * (.07 + .008 * k), .24 + r * math.sin(a)))
        for k in range(14):
            h.tube("Horn", [o[k], o[k + 1]], .036 - .0021 * k, 7)
        h.ball("Lamp", (.315, s * .055, .24), .011, sub=1)
    h.done()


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


def ballast(c, seed, every=1, round_=1):
    """`every` leaves only one stone in so many, made larger to cover the same ground; `round_` is how finely cut they are."""
    rows = [(x, w, z, [v * every ** .5 * (1 if round_ else 1.12) for v in q], a, b, t) for x, w, z, q, a, b, t in stones(seed)[::every]]
    base = bmesh.new()
    bmesh.ops.create_icosphere(base, subdivisions=1, radius=1) if round_ else bmesh.ops.create_cube(base, size=1.3) and bmesh.ops.triangulate(base, faces=base.faces)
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


def m_ballast0_far(c):
    ballast(c, 1, 4, 0)


def m_ballast1_far(c):
    ballast(c, 2, 4, 0)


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


def m_desk_controls(c):
    """The driver's desk of a diesel, after photographs of the cabs of British Railways shunters of Classes 03, 04 and 08 (round
    black dials in a black panel, short levers working over engraved plates) and of Great Western railcar No. 22 (a wheel for the
    throttle). It stands where the steam engine's backhead does, and the parts that move have the same names."""
    def sector(x, z, r0, r1, a):
        """An engraved plate that a lever works over."""
        pts = [(x + r * math.sin(t), z + r * math.cos(t)) for r, ts in ((r1, span(-a, a, .05)), (r0, span(-a, a, .05)[::-1])) for t in ts]
        p.prism("CabPlate", pts, -.34, -.1, "y", .03)
        rim = [(x + r1 * math.sin(t), -.34, z + r1 * math.cos(t)) for t in span(-a, a, .05)]
        p.tube("CabBrass", rim, .09, 8)
        for t in (-a + .05, a - .05):
            turned(p, "CabSteel", x + (r0 + .22) * math.sin(t), -.34, z + (r0 + .22) * math.cos(t), [(.14, 0), (.14, .06), (.08, .1), (0, .1)], 14)

    p = Part(c, "Backplate")
    p.prism("CabBlack", [(-23.2, -3), (-23.2, 3.9), (-22.4, 4.7), (22.6, 4.7), (23.4, 3.9), (23.4, -3)], 0, .5, "y", .12)
    p.prism("CabWood", [(-23.3, 4.5), (-22.5, 4.95), (22.7, 4.95), (23.5, 4.5), (23.5, 4.25), (22.7, 4.62), (-22.5, 4.62), (-23.3, 4.25)], -.35, .6, "y", .08)
    for a, b in ((-23, -9.9 - 5.0), (-14.7, -10.2), (-10.0, -1.1), (-.9, 17.6), (17.8, 23.2)):  # the sheets it is made of, and their screws
        p.box("Groove", b + .07, b + .13, -.012, 0, -3, 4.2, 0)
        for x in (a + .4, b - .4):
            for z in (-2.4, 3.85):
                turned(p, "CabSteel", x, 0, z, [(.17, 0), (.17, .05), (.1, .1), (0, .1)], 14)
    # the instrument panel, standing on the desk
    q = .9
    def board(x0, x1, z0, z1):
        return [(x0, z0), (x1, z0)] + [(x1 - q + q * math.cos(t), z1 - q + q * math.sin(t)) for t in span(0, PI / 2, .2)] + [(x0 + q + q * math.cos(t), z1 - q + q * math.sin(t)) for t in span(PI / 2, PI, .2)]
    p.prism("CabBlack", board(-1.5, 18.1, 4.8, 13.05), .1, .9, "y", .1)
    p.prism("Groove", board(-1.2, 17.8, 4.95, 12.8), -.02, .3, "y", .05)
    for x in (-.7, 17.3):
        for z in (5.5, 12.0):
            turned(p, "CabSteel", x, 0, z, [(.2, 0), (.2, .06), (.12, .12), (0, .12)], 16)
    for x, z, r in ((2.2, 7.5, 2.45), (8.3, 7.9, 3.05), (14.4, 7.5, 2.45), (5.1, 11.75, .95), (1.7, 1.1, 1.75), (15.0, 1.1, 1.75)):
        gauge(p, x, z, r)
    turned(p, "CabBrass", 11.5, .05, 11.8, [(.62, 0), (.62, .25), (.5, .32), (.46, .2), (0, .2)], 28)     # a lamp to read them by, under its hood
    p.prism("CabSteel", [(11.5 + .75 * math.cos(t), 11.8 + .75 * math.sin(t)) for t in span(0, PI, .2)] + [(11.5 + .62 * math.cos(t), 11.8 + .62 * math.sin(t)) for t in span(0, PI, .2)[::-1]], -.75, 0, "y", .02)
    # pipes and a bundle of wires, clipped to the front and away through the floor
    for k, x in enumerate((-2.0, -1.55)):
        p.tube("CabCopper", [(x, -.2, -3), (x, -.2, 2.2 + k * .5), (x + .3, -.2, 2.9 + k * .5), (x + .9, .1, 3.3 + k * .5)], .13, 10)
    for z in (-1.9, 1.3):
        p.box("CabSteel", -2.3, -1.25, -.37, 0, z - .14, z + .14, .03)
    # what the levers turn on, and the plates behind them
    for x, z in ((-18, 1.3), (-6.6, 2.2)):
        turned(p, "CabBlack", x, 0, z, [(1.75, 0), (1.75, .2), (1.5, .55), (1.2, .7), (0, .7)], 40)
        for i in range(6):
            a = TAU * (i + .5) / 6
            turned(p, "CabSteel", x + 1.45 * math.sin(a), -.45, z + 1.45 * math.cos(a), [(.14, 0), (.14, .14), (0, .14)], 6)
    sector(-18, 1.3, 3.0, 4.75, 1.14)
    sector(-6.6, 2.2, 3.55, 5.2, 1.34)
    for i in range(9):
        a = -.85 + 1.7 * i / 8
        p.tube("CabBrass", [(-6.6 + r * math.sin(a), -.36, 2.2 + r * math.cos(a)) for r in (4.85, 5.15)], .04, 5)
    for a in (-.6, 0, .6):  # a gate to hold the direction
        for d in (-.085, .085):
            x, z = -18 + 4.85 * math.sin(a + d), 1.3 + 4.85 * math.cos(a + d)
            p.cyl("CabSteel", (x, -.5, z), .13, .5, "y", seg=12, bevel=.03)
    # the horn's valve, and its pipe
    p.cyl("CabBrass", (-12.4, -.6, 3.6), .62, 1.5, seg=28, bevel=.08)
    p.cyl("CabBrass", (-12.4, -.6, 4.4), .42, .5, seg=6, bevel=.04)
    p.box("CabSteel", -13.3, -11.5, -.3, 0, 3.2, 3.9, .05)
    p.tube("CabCopper", [(-12.4, -.6, 3.0), (-12.4, -.5, 2.65), (-12.0, -.15, 2.55), (-11.4, .1, 2.55)], .16, 10)
    # start and stop
    p.box("CabSteel", -14.5, -10.3, -.16, 0, -1.15, 1.45, .06)
    for x in (-13.5, -11.3):
        turned(p, "CabBrass", x, -.14, .3, [(.88, 0), (.88, .18), (.76, .26), (.7, .2), (0, .2)], 36)
    for x in (-14.25, -10.55):
        turned(p, "CabSteel", x, -.16, 1.2, [(.11, 0), (.11, .05), (0, .07)], 10)
    # the brake valve on its stand
    turned(p, "CabBrass", 20.2, .1, 4.6, [(1.95, 0), (2.05, .15), (2.05, .6), (1.8, .78), (1.1, .9), (.9, .92), (.9, 1.1), (0, 1.1)], 56)
    for i in range(6):
        a = TAU * i / 6
        p.cyl("CabSteel", (20.2 + 1.72 * math.sin(a), -.72, 4.6 + 1.72 * math.cos(a)), .15, .2, "y", seg=6, bevel=.02)
    p.cyl("CabBlack", (20.2, .1, 1.0), .85, 3.4, seg=28, bevel=.08)
    for x in (19.85, 20.55):
        p.tube("CabCopper", [(x, -.1, -.4), (x, -.1, -1.4)], .2, 12)
    for x, z, w in ((-18, -1.9, 1.9), (-6.6, -1.9, 1.7), (20.2, -1.9, 1.3), (-12.4, 2.05, 1.05), (-13.5, -1.9, 1.0), (-11.3, -1.9, .95), (18.05, 2.5, .75), (22.45, 1.6, .62)):
        p.box("CabPlate", x - w, x + w, -.12, 0, z - .45, z + .45, .05)
    p.box("CabBrass", 8.3 - 3.7, 8.3 + 3.7, -.3, 0, -.75, 2.05, .1)
    p.box("PlateRed", 8.3 - 3.45, 8.3 + 3.45, -.34, 0, -.5, 1.8, .03)
    p.done()

    def boss(q):
        q.lathe("CabSteel", (0, 0, 0), [(0, -.5), (.5, -.5), (.72, -.34), (.8, .1), (.8, .55), (0, .55)], "y", 32)
        q.cyl("CabBrass", (0, -.56, 0), .3, .2, "y", seg=6, bevel=.03)

    q = Part(c, "Reverser", (-18, -1.3, 1.3))
    boss(q)
    q.prism("CabSteel", [(-.3, .5), (.3, .5), (.17, 5.3), (-.17, 5.3)], -.14, .14, "y", .05)
    q.lathe("CabSteel", (0, 0, 5.2), [(.17, 0), (.3, .1), (.3, .3), (.2, .42), (0, .42)], "z", 20)
    q.lathe("CabWood", (0, 0, 5.5), [(0, 0), (.3, .02), (.62, .3), (.74, .7), (.62, 1.1), (.3, 1.38), (0, 1.42)], "z", 32, 60)
    q.done()
    q = Part(c, "Regulator", (-6.6, -1.3, 2.2))
    boss(q)
    q.prism("CabSteel", [(-.36, .5), (.36, .5), (.2, 4.9), (-.2, 4.9)], -.16, .16, "y", .05)
    q.lathe("CabSteel", (0, 0, 4.7), [(.2, 0), (.42, .08), (.42, .3), (.3, .42), (0, .42)], "z", 24)
    q.lathe("CabWood", (0, 0, 5.1), [(.28, 0), (.42, .15), (.5, .9), (.56, 1.6), (.5, 2.1), (.3, 2.35), (0, 2.42)], "z", 32, 60)
    q.done()
    q = Part(c, "ThrottleWheel", (-6.6, -1.3, 2.2))  # the railcar's
    boss(q)
    q.tube("CabSteel", [(3.0 * math.sin(a), -.25, 3.0 * math.cos(a)) for a in span(0, TAU, .1)], .26, 14)
    for k in range(4):
        a = PI / 2 * k
        q.tube("CabSteel", [(r * math.sin(a), y, r * math.cos(a)) for r, y in ((.4, -.1), (1.6, -.12), (2.95, -.25))], .17, 10)
    q.prism("White", [(-.2, 3.2), (.2, 3.2), (0, 4.5)], .5, .58, "y")
    q.tube("CabSteel", [(0, -.2, 3.15), (0, .54, 3.3)], .1, 8)
    q.lathe("CabWood", (0, -.3, 3.0), [(.2, 0), (.34, .1), (.44, .8), (.4, 1.3), (.2, 1.5), (0, 1.52)], "z", 24, 60)
    q.done()
    q = Part(c, "Brake", (20.2, -1.35, 4.6))
    q.lathe("CabBrass", (0, 0, 0), [(0, -.4), (.5, -.4), (.62, -.25), (.62, .3), (0, .3)], "y", 28)
    q.prism("CabBrass", [(-.34, .3), (.34, .3), (.2, 2.4), (-.2, 2.4)], -.15, .15, "y", .06)
    q.lathe("CabWood", (0, 0, 2.3), [(.2, 0), (.34, .12), (.46, .8), (.48, 1.4), (.38, 2.1), (.2, 2.3), (0, 2.34)], "z", 28, 60)
    q.cyl("CabSteel", (0, -.42, 0), .26, .18, "y", seg=6, bevel=.03)
    q.done()
    q = Part(c, "Whistle", (-12.4, -.6, 4.6))
    q.cyl("CabSteel", (0, 0, .4), .18, 1.0, seg=14)
    q.lathe("CabWood", (0, 0, .8), [(0, 0), (.5, .02), (.85, .18), (.85, .34), (.6, .55), (0, .66)], "z", 32, 60)
    q.done()
    q = Part(c, "Start", (-13.5, -.4, .3))  # a small domed button, and a broad mushroom: they feel different in the dark
    turned(q, "White", 0, .2, 0, [(.5, 0), (.5, .34), (.42, .44), (0, .48)], 32)
    q.done()
    q = Part(c, "Stop", (-11.3, -.4, .3))
    turned(q, "CabSteel", 0, .2, 0, [(.3, 0), (.3, .4), (0, .4)], 20)
    turned(q, "CabWood", 0, -.15, 0, [(.3, 0), (.72, .06), (.78, .2), (.6, .38), (0, .46)], 36)
    q.done()
    for name, x, z, r in (("NeedleSteam", 2.2, 7.5, 2.45), ("NeedleSpeed", 8.3, 7.9, 3.05), ("NeedleVacuum", 14.4, 7.5, 2.45), ("NeedleAir", 5.1, 11.75, .95), ("NeedleGear", 1.7, 1.1, 1.75), ("NeedleFuel", 15.0, 1.1, 1.75)):
        q = Part(c, name, (x, -.68, z))
        k = max(.6, r / 2.45)
        q.prism("White", [(-.1 * k, -r * .28), (.1 * k, -r * .28), (.075 * k, r * .5), (.02, r * .78), (-.02, r * .78), (-.075 * k, r * .5)], -.025, .025, "y")
        q.cyl("CabBrass", (0, -.05, 0), .2 * k, .12, "y", seg=20, bevel=.03)
        q.done()


def m_fuel_point(c):
    """Where the diesels are filled up: a tank on brick piers inside a low wall that would hold what leaked, with a ladder to its
    lid, and a pump in a cupboard with its hose on a hook. After photographs of small oil stores at British depots. It faces the line."""
    p = Part(c, "Base")
    p.box("Flag", -3.3, 3.3, -3.5, .05, -1.0, .11, .02)
    p.done()
    p = Part(c, "Store")
    Y, Z, R, H = 2.0, 1.72, .84, 2.35  # (behind the pump; y runs away from the line)
    for x0, x1, y0, y1 in ((-3.1, 3.1, .85, 1.02), (-3.1, 3.1, 3.1, 3.27), (-3.1, -2.93, 1.0, 3.12), (2.93, 3.1, 1.0, 3.12)):
        p.box("Brick", x0, x1, y0, y1, 0, .5, .008)
        p.box("Stone", x0 - .03, x1 + .03, y0 - .03, y1 + .03, .5, .56, .012)
    for x in (-1.5, 1.5):
        p.prism("Brick", [(Y - .8, 0), (Y + .8, 0), (Y + .8, 1.25)] + [(Y + R * math.sin(t), Z - R * math.cos(t)) for t in span(.72, -.72, -.12)] + [(Y - .8, 1.25)], x - .22, x + .22, "x", .008)
    p.lathe("Black", (0, Y, Z), [(0, -H), (.4, -H + .02), (.68, -H + .09), (.8, -H + .18), (R, -H + .3), (R, H - .3), (.8, H - .18), (.68, H - .09), (.4, H - .02), (0, H)], "x", 56, 50)
    for x in (-1.5, 0, 1.5):  # the plates it is riveted up from
        p.lathe("Black", (x, Y, Z), [(R, -.07), (R + .014, -.07), (R + .014, .07), (R, .07)], "x", 56)
        p.rivets("Black", [(x + d, Y + (R + .014) * math.sin(a), Z + (R + .014) * math.cos(a)) for a in span(0, TAU, .16) for d in (-.04, .04)], (0, 0, 1), .012)
    p.cyl("IronPaint", (-.7, Y, Z + R + .06), .3, .16, seg=28, bevel=.02)  # the manhole, and a dipstick's cap
    p.cyl("IronPaint", (-.7, Y, Z + R + .17), .34, .05, seg=28, bevel=.01)
    for k in range(8):
        a = TAU * k / 8
        p.cyl("Steel", (-.7 + .28 * math.cos(a), Y + .28 * math.sin(a), Z + R + .2), .025, .04, seg=6)
    p.cyl("Brass", (.3, Y, Z + R + .05), .07, .14, seg=12, bevel=.01)
    p.tube("IronPaint", [(1.9, Y, Z + R - .03), (1.9, Y, Z + R + .75), (1.84, Y, Z + R + .86), (1.72, Y, Z + R + .86), (1.66, Y, Z + R + .74)], .05, 10)  # a breather
    for x in (-2.0, -1.6):  # a ladder up the front, and a rail to hold at the top
        p.tube("IronPaint", [(x, .74, .06), (x, 1.1, Z + R - .2), (x, 1.3, Z + R + .55), (x, Y, Z + R + .6), (x, Y + .3, Z + R + .1)], .028, 8)
    for k in range(7):
        t = (k + .6) / 7.2
        p.tube("IronPaint", [(-2.0, .74 + .36 * t, .06 + 2.3 * t), (-1.6, .74 + .36 * t, .06 + 2.3 * t)], .02, 6)
    p.tube("Brass", [(2.62, Y - .3, 1.0), (2.62, Y - .3, 2.45)], .03, 8)  # how much is in it
    for z in (1.0, 2.45):
        p.tube("Brass", [(2.62, Y - .3, z), (2.2, Y - .3, z)], .03, 8)
    p.tube("IronPaint", [(1.0, Y - .3, .95), (1.0, Y - .5, .72), (1.0, .7, .72), (1.0, .55, .8)], .055, 10)
    p.cyl("PlateRed", (1.0, .78, .9), .12, .03, seg=18)
    p.cyl("Steel", (1.0, .78, .82), .02, .18, seg=6)
    # the pump, in its cupboard: a meter behind glass, a switch, and the hook for the hose
    p.box("IronPaint", .55, 1.45, .12, .66, .06, 1.72, .03)
    p.prism("IronPaint", [(.06, 1.7), (.06, 1.76), (.4, 1.92), (.72, 1.76), (.72, 1.7)], .48, 1.52, "x", .01)
    p.box("Groove", .62, 1.38, .105, .12, .16, .95, 0)
    p.box("IronPaint", .64, 1.36, .095, .12, .18, .93, .008)
    p.cyl("Steel", (1.28, .085, .58), .03, .04, "y", seg=10)
    p.cyl("Brass", (1.0, .1, 1.35), .27, .06, "y", seg=32, bevel=.01)
    p.cyl("White", (1.0, .066, 1.35), .23, .01, "y", seg=32)
    for k in range(12):
        a = TAU * k / 12
        p.box("Groove", 1.0 + .19 * math.sin(a) - .008, 1.0 + .19 * math.sin(a) + .008, .055, .063, 1.35 + .19 * math.cos(a) - .016, 1.35 + .19 * math.cos(a) + .016, 0)
    p.cyl("Brass", (1.0, .05, 1.35), .025, .03, "y", seg=10)
    p.tube("Steel", [(1.45, .4, 1.25), (1.62, .4, 1.25), (1.7, .4, 1.4)], .04, 8)
    p.cyl("Brass", (1.5, .4, .8), .07, .14, "x", seg=14)
    # a bucket of sand and one of water, hung up in case, and a can that has seen some use
    for x in (-.55, -.1):
        p.lathe("Red", (x, .66, .72), [(0, 0), (.11, 0), (.16, .28), (.17, .28), (.165, .25), (.12, .03), (0, .03)], "z", 20, 50)
        p.tube("Steel", [(x - .16, .66, .98), (x - .1, .68, 1.12), (x, .7, 1.16), (x + .1, .68, 1.12), (x + .16, .66, .98)], .012, 6)
    p.box("WoodGrey", -.85, .2, .72, .78, 1.1, 1.22, .01)
    for x in (-.8, .15):
        p.box("WoodGrey", x - .04, x + .04, .72, .8, 0, 1.22, .01)
    p.done()
    p = Part(c, "Name", (0, Y, 0))  # painted on the side it shows to the line
    p.text("White", "DIESEL OIL", (0, 0, .12), .36, -1, (Z, R + .024))
    p.done()
    p = Part(c, "Needle", (1.0, .052, 1.35))
    p.box("Groove", -.01, .01, -.004, .004, -.05, .18, 0)
    p.done()
    p = Part(c, "Coil", (1.7, .4, 1.38))  # the hose on its hook; gone from there while it is in use
    for k in range(4):
        r, o = .42 + .02 * (k % 2), (k - 1.5) * .085
        p.tube("Rubber", [(o, r * math.sin(a), -.46 + r * (1.0 if math.cos(a) > 0 else 1.25) * math.cos(a)) for a in span(0, TAU, .2)], .042, 8)
    p.tube("Brass", [(.16, -.3, -.55), (.18, -.36, -.85), (.2, -.3, -1.0)], .035, 8)
    p.done()
    p = Part(c, "Can", (-2.55, .35, .06))
    p.box("IronPaint", -.2, .2, -.1, .1, 0, .52, .03)
    for y in (-.05, 0, .05):
        p.tube("IronPaint", [(-.12, y, .5), (-.1, y, .6), (.05, y, .6), (.07, y, .5)], .012, 6)
    p.cyl("Steel", (.14, 0, .55), .04, .08, seg=12)
    p.done()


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


# --- the harbour, its town, and the people with stories ---------------------

def front(p, w, d, zs, n, doors=(), dy=0.0, w0=.4, h0=.66, doormat="DoorPaint"):
    """A row of windows along the front for each height in zs, with doors in the bottom row at the places given."""
    for f, z in enumerate(zs):
        for i in range(n):
            x = -w + .95 + (2 * w - 1.9) * i / max(n - 1, 1)
            if f == 0 and i in doors:
                door(p, x, -d + dy, .25, mat=doormat)
                p.box("Stone", x - .6, x + .6, -d + dy - .5, -d + dy, 0, .2, .02)
            else:
                sash(p, x, z, -d + dy, w0, h0)


def shell(p, w, d, h, wall, rise, roof="Slate", footing="Stone"):
    p.box(footing, -w - .06, w + .06, -d - .06, d + .06, -2.0, .3, .02)
    p.box(wall, -w, w, -d, d, .2, h, .01)
    for x in (-w, w - .12):
        p.prism(wall, [(-d, h - .02), (d, h - .02), (0, h + rise)], x, x + .12)
    slates(p, -w, w, 0, d, h, rise, mat=roof)


def m_house_white(c):  # limewashed, with a porch
    p = Part(c, "House")
    w, d, h = 3.9, 2.4, 5.1
    shell(p, w, d, h, "Limewash", 2.2)
    front(p, w, d, (1.55, 4.0), 3, (1,), doormat="BoatBlue")
    for x in (-2.95, 0, 2.95):
        sash(p, x, 4.0, d, .4, .6, 1)
    p.box("Limewash", -.85, .85, -d - 1.1, -d, 2.5, 2.62, .02)
    p.prism("Slate", [(-.95, 2.6), (.95, 2.6), (0, 3.25)], -d - 1.2, -d, "y")
    for x in (-.78, .78):
        p.box("White", x - .07, x + .07, -d - 1.1, -d - .96, .1, 2.5, .01)
    chimney(p, -w + .55, 0, h + 1.1, h + 3.6)
    p.done()


def saddle(p, x0, half, y0, y1, eave, rise, over=.7, mat="Tile", n=9, thick=.1):
    """A gabled roof whose ridge runs front to back, in overlapping courses, with boards along the gables."""
    for s in (-1, 1):
        top, L = [], half + over
        for k in range(n):
            a, b = L * (1 - k / n), L * (1 - (k + 1) / n)
            z = lambda q: eave + rise * (1 - q / half)
            top += [(x0 + s * a, z(a) + thick + .05), (x0 + s * b, z(b) + thick + .012)]
        under = [(x0, eave + rise), (x0 + s * L, eave + rise * (1 - L / half))]
        p.prism(mat, top + under, y0 - over, y1 + over, "y", 0, 20)
        for y in (y0 - over, y1 + over - .07):
            p.prism("Log", [(x0 + s * L, eave + rise * (1 - L / half) - .1), (x0 + s * L, eave + rise * (1 - L / half) + .13), (x0, eave + rise + .13), (x0, eave + rise - .12)], y - .01, y + .07, "y")
    p.tube(mat, [(x0, y0 - over, eave + rise + thick + .03), (x0, y1 + over, eave + rise + thick + .03)], .1, 8)


def casement(p, x, z, y, w=.34, h=.42, s=-1, shutters="DoorPaint", face="y"):
    """A small window with boarded shutters folded back."""
    def b(mat, a0, a1, d0, d1, z0, z1, r=.006):
        q = sorted((y + s * d0, y + s * d1))
        p.box(mat, *((a0, a1, *q) if face == "y" else (*q, a0, a1)), z0, z1, r)
    b("Interior", x - w, x + w, -.02, .012, z - h, z + h, 0)
    for a0, a1, z0, z1 in ((x - w - .05, x - w, z - h, z + h), (x + w, x + w + .05, z - h, z + h), (x - w - .05, x + w + .05, z + h, z + h + .05), (x - w - .08, x + w + .08, z - h - .06, z - h), (x - .018, x + .018, z - h, z + h), (x - w, x + w, z - .016, z + .016)):
        b("White", a0, a1, -.01, .045, z0, z1)
    b("Glass", x - w, x + w, .02, .024, z - h, z + h, 0)
    if shutters:
        for d in (-1, 1):
            a0, a1 = sorted((x + d * (w + .07), x + d * (w * 2 - .02)))
            b(shutters, a0, a1, -.005, .05, z - h - .02, z + h + .03)
            for q in (-.55, .55):
                b(shutters, a0, a1, .045, .07, z + h * q - .035, z + h * q + .035)


def timber_wall(p, mat, x0, x1, y0, y1, z0, z1, n, seed):
    """Squared logs, with their ends crossing at the corners."""
    h = (z1 - z0) / n
    r = random.Random(seed)
    for k in range(n):
        j = r.uniform(0, .015)
        p.box(mat, x0 - j, x1 + j, y0 - j, y1 + j, z0 + k * h + .012, z0 + (k + 1) * h - .004, .02)
    for x in (x0, x1):
        for y in (y0, y1):
            for k in range(0, n, 2):
                p.box(mat, x - .16, x + .16, y - .07, y + .07, z0 + k * h + .012, z0 + (k + 1) * h - .004, .015)
                p.box(mat, x - .07, x + .07, y - .16, y + .16, z0 + (k + .98) * h, z0 + (k + 1.9) * h, .015) if k + 1 < n else None


def m_chalet(c):
    """After the houses below the church at Wassen: a white ground floor, and dark timber over it under a broad tiled roof."""
    p = Part(c, "House")
    w, d = 2.9, 2.5
    p.box("StoneWall", -w - .1, w + .1, -d - .1, d + .1, -2.5, .25, .03)
    p.box("Limewash", -w, w, -d, d, .2, 2.0, .03)
    timber_wall(p, "Log", -w - .1, w + .1, -d - .1, d + .1, 2.0, 4.2, 8, 3)
    for y in (-d - .1, d):
        p.prism("Log", [(-w - .08, 4.15), (w + .08, 4.15), (0, 6.05)], y, y + .1, "y")
    saddle(p, 0, w + .1, -d - .1, d + .1, 4.18, 1.9, .95)
    door(p, -.1, -d, .2, .4, 1.55, mat="DoorPaint")
    for x in (-1.75, 1.6):
        casement(p, x, 1.15, -d, .32, .36, shutters=None)
    for x in (-1.9, -.65, .65, 1.9):
        casement(p, x, 3.15, -d - .1, .28, .4, shutters="White")
    casement(p, 0, 4.95, -d - .1, .26, .32, shutters="White")
    for s in (-1, 1):
        for y in (-1.3, .2, 1.5):
            casement(p, y, 3.15, s * (w + .1), .26, .4, s, "White", "x")
        casement(p, -.6, 1.15, s * w, .3, .34, s, None, "x")
    # a balcony across the front, its boards sawn to a pattern, with flowers along the rail
    p.box("Wood", -w - .3, w + .3, -d - .95, -d - .05, 2.02, 2.12, .01)
    for x in (-w - .2, -.95, .95, w + .2):
        p.prism("Log", [(-d - .9, 2.02), (-d - .1, 2.02), (-d - .1, 1.45)], x - .06, x + .06)
    for x in span(-w - .22, w + .22, .2):
        p.box("Log", x - .075, x + .075, -d - .93, -d - .89, 2.2, 2.78, .02)
    for z in (2.16, 2.8):
        p.box("Log", -w - .3, w + .3, -d - .97, -d - .86, z, z + .07, .01)
    r = random.Random(6)
    for i in range(34):
        x = r.uniform(-w - .1, w + .1)
        p.ball("Hedge" if i % 3 == 0 else "FlowerPink" if i % 3 == 1 else "PillarRed", (x, -d - 1.0 - r.uniform(0, .07), 2.85 + r.uniform(-.06, .1)), .075, sub=1, rough=.25, seed=i)
    chimney(p, 1.1, .9, 4.6, 6.3, 1, .32)
    for k in range(4):  # logs stacked against the side for the winter
        for j in range(11 - k):
            p.cyl("Bark", (w + .32, -1.9 + j * .2 + k * .1, .34 + k * .17), .095, .5, "x", seg=8)
    p.done()


def m_hay_barn(c):
    """The little log barns that stand about on the high meadows, up on mushroom stones to keep out the mice."""
    p = Part(c, "Barn")
    for x in (-1.3, 1.3):
        for y in (-1.1, 1.1):
            p.cyl("Stone", (x, y, -.4), .16, 1.5, seg=10)
            p.cyl("Flag", (x, y, .42), .34, .1, seg=14, bevel=.02)
    timber_wall(p, "Log", -1.6, 1.6, -1.35, 1.35, .5, 2.2, 7, 9)
    for y in (-1.35, 1.25):
        p.prism("Log", [(-1.58, 2.18), (1.58, 2.18), (0, 3.1)], y, y + .1, "y")
    saddle(p, 0, 1.6, -1.35, 1.35, 2.2, .95, .5, "WoodGrey", 6)
    p.box("Interior", -.4, .4, -1.385, -1.36, .7, 1.75, 0)
    p.box("WoodGrey", -.5, .02, -1.42, -1.38, .66, 1.8, .01)
    for i, x in enumerate((-.9, .3, 1.1)):  # stones to hold the roof down
        for s in (-1, 1):
            p.ball("StoneWall", (s * (.5 + .4 * i), x, 3.2 - (.5 + .4 * i) * .59 + .12), .16, (1, .8, .6), 1, .25, i)
    p.done()


def m_alpine_church(c):
    """After St Gallus at Wassen, which the Gotthard line passes three times as it climbs."""
    p = Part(c, "Church")
    w, d = 2.7, 3.9
    p.box("StoneWall", -5.2, 6.0, -6.2, 5.0, -4.5, .05, .05)  # the churchyard wall
    for q in ((-5.2, 6.0, -6.2, -5.95), (-5.2, 6.0, 4.75, 5.0), (-5.2, -4.95, -6.2, 5.0), (5.75, 6.0, -6.2, 5.0)):
        p.box("StoneWall", *q, 0, .5, .04)
        p.box("Flag", q[0] - .04, q[1] + .04, q[2] - .04, q[3] + .04, .5, .58, .02)
    p.box("Limewash", -w, w, -d, d, 0, 5.3, .03)
    for y in (-d, d - .12):
        p.prism("Limewash", [(-w, 5.25), (w, 5.25), (.35, 7.5), (-.35, 7.5)], y, y + .12, "y")
    saddle(p, 0, w, -d, d, 5.3, 2.45, .3, "Tile", 11)
    for s in (-1, 1):
        for y in (-2.6, -.9, .8, 2.5):  # tall round-headed windows
            o = [(y - .28, 1.9), (y + .28, 1.9), (y + .28, 3.5)] + [(y + .28 * math.cos(a), 3.5 + .28 * math.sin(a)) for a in span(.3, PI - .3, .4)] + [(y - .28, 3.5)]
            p.prism("Flag", [(a + (a - y) * .25, b + (b - 2.8) * .07) for a, b in o], *sorted((s * (w - .01), s * (w + .03))), "x")
            p.prism("Interior", o, *sorted((s * w, s * (w + .04))), "x")
    for x in (-1.5, 1.5):
        p.box("Flag", x - .33, x + .33, -d - .03, -d + .01, 2.35, 3.65, .01), p.box("Interior", x - .24, x + .24, -d - .04, -d, 2.45, 3.55, 0)
        p.box("PillarRed", x - .18, x + .18, -d - .03, -d, 4.3, 4.85, .01)
    p.lathe("Flag", (0, -d, 4.3), [(.36, 0), (.45, 0), (.45, -.05), (.36, -.05)], "y", 24)
    p.cyl("Interior", (0, -d - .01, 4.3), .36, .03, "y", seg=24)
    p.box("PillarRed", -.16, .16, -d - .03, -d, 5.75, 6.3, .01)
    door(p, 0, -d, .02, .5, 1.9, mat="Teak")
    p.prism("Tile", [(-.95, 2.15), (.95, 2.15), (0, 2.75)], -d - .8, -d, "y")
    # the tower, with its clock, red louvres and onion dome
    tx, ty, t = -w - .95, 1.2, .95
    p.box("Limewash", tx - t, tx + t, ty - t, ty + t, 0, 11.2, .02)
    for z in (8.55, 11.05):
        p.box("Flag", tx - t - .12, tx + t + .12, ty - t - .12, ty + t + .12, z, z + .16, .03)
    for s in (-1, 1):
        for q in (-.38, .38):
            p.box("PillarRed", tx + q - .2, tx + q + .2, *sorted((ty + s * t, ty + s * (t + .03))), 8.85, 9.7, .01)
            p.box("PillarRed", *sorted((tx + s * t, tx + s * (t + .03))), ty + q - .2, ty + q + .2, 8.85, 9.7, .01)
        for face in ("y", "x"):
            at = (tx, ty + s * (t + .02), 10.4) if face == "y" else (tx + s * (t + .02), ty, 10.4)
            p.cyl("PillarRed", at, .5, .05, face, seg=28)
            p.lathe("Brass", at, [(.46, -.03), (.52, -.03), (.52, .03), (.46, .03), (.46, -.03)], face, 28)
            for a, k in ((1.1, .36), (2.5, .26)):
                u, v_ = k * math.cos(a), k * math.sin(a)
                p.tube("Brass", [(at[0], at[1] + s * .04, at[2]), (at[0] + u, at[1] + s * .04, at[2] + v_)] if face == "y" else [(at[0] + s * .04, at[1], at[2]), (at[0] + s * .04, at[1] + u, at[2] + v_)], .025, 5)
    p.lathe("Patina", (tx, ty, 11.2), [(1.25, 0), (1.18, .12), (1.0, .2), (1.05, .5), (1.12, .8), (1.05, 1.15), (.8, 1.5), (.45, 1.78), (.24, 2.05), (.2, 2.3), (.26, 2.36), (.1, 2.5), (.05, 2.9), (0, 2.95)], "z", 8, 20)
    p.ball("Brass", (tx, ty, 14.2), .15, sub=2)
    p.tube("Brass", [(tx, ty, 14.2), (tx, ty, 15.1)], .035), p.tube("Brass", [(tx - .25, ty, 14.8), (tx + .25, ty, 14.8)], .03)
    # the round charnel chapel in front
    cx, cy = 1.9, -5.0
    p.cyl("Limewash", (cx, cy, .55), 1.15, 3.1, seg=10)
    p.lathe("Patina", (cx, cy, 2.05), [(1.4, -.05), (1.32, .1), (1.15, .5), (.8, .85), (.4, 1.05), (.2, 1.3), (.22, 1.45), (.06, 1.6), (0, 1.9)], "z", 10, 20)
    for a in (-2.2, -.9):
        p.cyl("Interior", (cx + 1.12 * math.cos(a), cy + 1.12 * math.sin(a), 1.35), .2, .1, "y", seg=14)
    r = random.Random(4)
    for i in range(16):
        x, y = r.choice((-4.2, -3.4, 3.6, 4.4, 5.2)) + r.uniform(-.1, .1), -5.2 + .9 * (i % 7)
        if abs(x - tx) < 1.4 and y > -.4 and y < 2.7:
            continue
        p.box("Flag", x - .2, x + .2, y - .04, y + .04, 0, r.uniform(.4, .75), .03)
        p.ball(["FlowerPink", "FlowerYellow", "Hedge"][i % 3], (x, y - .18, .08), .12, (1, .8, .7), 1, .25, i)
    p.done()


def m_mountain_hut(c):
    """A climbers' hut of the old kind: thick stone walls, striped shutters, and a terrace in the sun."""
    p = Part(c, "Hut")
    w, d = 3.3, 2.1
    p.box("StoneWall", -w - 1.2, w + .6, -d - 2.3, d + .2, -4.0, .1, .05)
    p.box("StoneWall", -w, w, -d, d, 0, 3.3, .04)
    for x in (-w, w - .12):
        p.prism("StoneWall", [(-d, 3.25), (d, 3.25), (0, 5.0)], x, x + .12)
    slates(p, -w, w, 0, d, 3.3, 1.75, .35, "Slate")
    for x in (-2.3, -.9, 1.9):
        casement(p, x, 1.1, -d, .3, .38, shutters="PillarRed")
    for x in (-2.3, -.9, .5, 1.9):
        casement(p, x, 2.5, -d, .28, .36, shutters="PillarRed")
        casement(p, x, 2.5, d, .28, .36, 1, "PillarRed")
    door(p, .5, -d, .08, .42, 1.6, mat="Teak")
    chimney(p, 2.2, 0, 4.4, 5.9, 2, .36)
    for x in span(-w - 1.1, w + .5, 1.2):
        p.cyl("Log", (x, -d - 2.2, .5), .05, .9, seg=8)
    p.tube("Log", [(-w - 1.1, -d - 2.2, .9), (w + .5, -d - 2.2, .9)], .04, 6)
    for x in (-2.6, -.4, 1.8):  # tables and benches
        p.box("Wood", x - .7, x + .7, -d - 1.45, -d - .95, .68, .76, .01)
        for y in (-d - 1.75, -d - .68):
            p.box("Wood", x - .7, x + .7, y - .09, y + .09, .4, .46, .01)
        for e in (-.5, .5):
            p.box("Wood", x + e - .04, x + e + .04, -d - 1.7, -d - .72, .1, .68, .01)
    p.cyl("White", (-w - .8, -d - 1.9, 2.4), .05, 4.6, seg=10)
    p.ball("Brass", (-w - .8, -d - 1.9, 4.75), .09)
    p.box("PillarRed", -w - .78, -w + .55, -d - 1.91, -d - 1.89, 3.75, 4.6, 0)
    for q in ((-w - .3, -w + .0, 3.9, 4.45), (-w - .43, -w + .13, 4.07, 4.28)):
        p.box("White", q[0], q[1], -d - 1.925, -d - 1.875, q[2], q[3], 0)
    p.done()


def m_cable_station(c):
    """Where a cable car comes in: a timber shed open at the front, +X, with the wheel its ropes go round."""
    p = Part(c, "Station")
    p.box("StoneWall", -2.4, 2.6, -1.8, 1.8, -4.0, .9, .04)
    p.box("Wood", -2.4, 2.9, -1.7, 1.7, .9, 1.0, .01)
    for y in (-1.65, 1.55):
        planks(p, "Log", -2.3, 1.2, y, y + .1, 1.0, 4.3, 9, 5)
    planks(p, "Log", -2.35, -2.25, -1.6, 1.6, 1.0, 4.3, 9, 7)
    for x in (-2.2, 1.15, 2.3):
        for y in (-1.6, 1.6):
            p.box("Log", x - .1, x + .1, y - .1, y + .1, .9, 4.4, .015)
    for s in (-1, 1):
        casement(p, -.7, 2.6, s * 1.62, .38, .42, s, "DoorPaint")
        p.tube("Log", [(1.15, s * 1.6, 3.5), (2.3, s * 1.6, 4.3)], .07, 6)
    o = [(-2.1, 4.3), (-2.1, 4.4), (0, 5.3), (2.1, 4.4), (2.1, 4.3), (0, 5.18)]
    p.prism("Slate", o, -2.7, 2.9, "x", .01)
    p.lathe("IronPaint", (.6, 0, 3.75), [(1.05, -.08), (1.12, -.1), (1.12, -.03), (1.05, 0), (1.12, .03), (1.12, .1), (1.05, .08), (.95, .05), (.95, -.05)], "z", 36)
    for k in range(6):
        a = TAU * k / 6
        p.tube("IronPaint", [(.6, 0, 3.75), (.6 + .97 * math.cos(a), .97 * math.sin(a), 3.75)], .045, 6)
    p.cyl("Iron", (.6, 0, 3.95), .12, .9, seg=14)
    for y in (-1.06, 1.06):  # shoes that the track ropes come in over
        p.box("Iron", 1.6, 2.7, y - .06, y + .06, 4.02, 4.12, .01)
    p.done()


def m_cable_car(c):
    """The cabin. Its origin is where it hangs from the rope."""
    p = Part(c, "Cabin")
    top = -1.55
    p.box("Iron", -.55, .55, -.05, .05, -.13, .02, .01)
    for x in (-.42, -.14, .14, .42):
        p.cyl("Iron", (x, 0, .05), .09, .06, "y", seg=14)
    p.tube("IronPaint", [(0, 0, -.08), (0, .28, -.45), (0, .28, -1.0), (0, 0, top + .05)], .055, 8)
    p.prism("RoofGrey", [(-.72, top - .08), (-.62, top + .03), (0, top + .1), (.62, top + .03), (.72, top - .08)], -1.05, 1.05, "x", .02)
    p.box("PillarRed", -1.0, 1.0, -.66, .66, top - 1.6, top - .9, .05)
    p.box("Cream", -1.0, 1.0, -.66, .66, top - .22, top - .06, .03)
    for x in (-.98, -.34, .34, .98):
        for y in (-.64, .64):
            p.box("Cream", x - .035, x + .035, y - .03, y + .03, top - .95, top - .1, .008)
    for y in (-.635, .635):
        p.box("Glass", -.96, .96, y - .004, y + .004, top - .9, top - .2, 0)
    for x in (-.975, .975):
        p.box("Glass", x - .004, x + .004, -.62, .62, top - .9, top - .2, 0)
    p.box("White", -1.01, 1.01, -.67, .67, top - 1.0, top - .93, .01)
    p.box("Interior", -.9, .9, -.56, .56, top - 1.5, top - 1.45, 0)
    p.done()


def m_snow_slip(c):
    """Snow that has come down across the line, which runs along X: packed lumps, with a few stones and a broken fir in it."""
    p = Part(c, "Snow")
    r = random.Random(12)
    for i in range(70):
        x, y = r.gauss(0, 3.0), r.gauss(0, 1.5)
        top = 2.3 * math.exp(-(x / 4.6) ** 2 - (y / 2.6) ** 2)
        if top < .25:
            continue
        k = r.uniform(.7, 1.5)
        p.ball("Snow", (x, y, top * r.uniform(.3, .95) - k * .25), k, (1, r.uniform(.7, 1), r.uniform(.5, .8)), 2 if k > 1 else 1, .16, i)
    for i in range(12):
        p.ball("StoneWall", (r.uniform(-5, 5), r.uniform(-2.6, 2.6), r.uniform(.2, 1.3)), r.uniform(.12, .34), (1, .8, .7), 1, .3, i)
    p.tube("Bark", [(-2.6, 2.4, .5), (.4, .5, 2.0), (1.5, -.3, 2.9)], .15, 7)
    for i in range(16):
        t = .25 + .05 * i
        a = Vector((-2.6, 2.4, .5)).lerp(Vector((1.5, -.3, 2.9)), t)
        w = Vector((r.uniform(-1, 1), r.uniform(-1, 1), r.uniform(-.2, 1))).normalized() * r.uniform(.5, .9)
        p.tube("Hedge", [a, a + w], .07, 4)
    p.done()


def m_summit_cross(c):
    """The plain iron and timber cross, held by wires, that climbers put on a summit."""
    p = Part(c, "Cross")
    for i, (x, y) in enumerate(((.3, .1), (-.25, .2), (.05, -.3), (-.2, -.2), (.3, -.25))):
        p.ball("StoneWall", (x, y, .05), .3, (1, .8, .7), 1, .3, i)
    p.box("Log", -.07, .07, -.07, .07, -.6, 3.1, .01)
    p.box("Log", -.75, .75, -.06, .06, 2.2, 2.36, .01)
    for a in (.6, 2.7, 4.8):
        p.tube("Iron", [(0, 0, 2.3), (1.3 * math.cos(a), 1.3 * math.sin(a), -.5)], .014, 4)
    p.done()


def loft(p, mat, rows, n=20, square=.75, caps=True, sharp=40):
    """A body along x through [(x, middle height, half height, half width)], between an oval and a box in section."""
    t = bmesh.new()
    rings = []
    for x, zc, hh, hw in rows:
        ring = []
        for i in range(n):
            a = TAU * i / n
            c_, s_ = math.cos(a), math.sin(a)
            ring.append(t.verts.new((x, hw * math.copysign(abs(c_) ** square, c_), zc + hh * math.copysign(abs(s_) ** square, s_))))
        rings.append(ring)
    for a, b in zip(rings, rings[1:]):
        for i in range(n):
            t.faces.new((a[i], a[(i + 1) % n], b[(i + 1) % n], b[i]))
    if caps:
        t.faces.new(rings[0]), t.faces.new(rings[-1])
    p.take(t, mat, True, True, sharp)


def wing(p, mat, rows, thick=.11, both=True):
    """Ribs [(out, leading edge x, trailing edge x, height)], from the root to the tip."""
    prof = [(0, 0), (.04, .5), (.15, .9), (.32, 1.0), (.6, .72), (1, .04), (1, -.04), (.6, -.1), (.3, -.2), (.1, -.25), (.03, -.2)]
    for s in ((-1, 1) if both else (1,)):
        t = bmesh.new()
        rings = [[t.verts.new((le + (te - le) * u, s * y, z + v_ * thick * (le - te))) for u, v_ in prof] for y, le, te, z in rows]
        for a, b in zip(rings, rings[1:]):
            for i in range(len(prof)):
                j = (i + 1) % len(prof)
                t.faces.new((a[i], a[j], b[j], b[i]))
        t.faces.new(rings[0]), t.faces.new(rings[-1])
        p.take(t, mat, True, True, 50)


def airscrew(c, name, at, r, mat="Teak"):
    p = Part(c, name, at)
    for k in (0, 1):
        a = PI * k
        t = bmesh.new()
        rows = []
        for u in (0.05, .2, .45, .7, .9, 1.0):
            w = r * (.05 + .085 * math.sin(PI * min(u * .9 + .08, 1)))
            tw = .9 - .65 * u
            y, z = r * u * math.cos(a), r * u * math.sin(a)
            off = Vector((math.cos(tw), -math.sin(a) * math.sin(tw), math.cos(a) * math.sin(tw))) * w
            rows.append([t.verts.new(Vector((0, y, z)) + off * q + Vector((d, 0, 0))) for q, d in ((-1, 0), (0, .035), (1, 0), (0, -.035))])
        for q, w in zip(rows, rows[1:]):
            for i in range(4):
                t.faces.new((q[i], q[(i + 1) % 4], w[(i + 1) % 4], w[i]))
        t.faces.new(rows[0]), t.faces.new(rows[-1])
        p.take(t, mat, True, True, 50)
    p.lathe("Steel", (0, 0, 0), [(.16, -.06), (.15, .06), (.09, .16), (0, .2)], "x", 14)
    p.done()


def m_rapide(c):
    """De Havilland's Dragon Rapide of 1934, from the three-view drawing on Wikimedia Commons and photographs of G-AKIF: 34 ft 6 in
    long and 48 ft across. It stands on its wheels at the origin, level, with its nose to +X."""
    p = Part(c, "Body")
    k = 1 / 34.05
    X, Z = lambda q: (320 - q) * k, lambda q: (177 - q) * k
    body = [(216, 100, 2, 2), (220, 99, 9, 8), (232, 98, 15, 14), (246, 98, 19, 19), (262, 97, 22, 23), (285, 94, 30, 25.5), (330, 94, 32, 26), (392, 97, 31, 25), (450, 95, 25.5, 20), (520, 91, 17.5, 12), (590, 87, 9, 4), (612, 87, 4, 1.5)]
    loft(p, "Paint", [(X(x), Z(z), h * k, w * k) for x, z, h, w in body])
    # the cockpit: a long raked windscreen of many panes, in a light frame
    loft(p, "Interior", [(X(244), Z(84), 4 * k, 15 * k), (X(254), Z(79), 10 * k, 19.5 * k), (X(266), Z(77), 14.5 * k, 22.5 * k), (X(284), Z(76), 14.6 * k, 24.5 * k)])
    for s in (-1, 1):
        for x0, x1, w in ((288, 306, 26.6), (309, 327, 27), (330, 348, 27), (351, 369, 26.4), (372, 389, 25.8)):
            p.box("Interior", X(x1), X(x0), *sorted((s * (w - 1.5) * k, s * w * k)), Z(88), Z(74), .01)
        for z0, z1 in ((97.5, 96), (101.5, 100)):  # the cheat line along the side
            for (x0, a, _, w0), (x1, b, _, w1) in zip(body[3:-2], body[4:-1]):
                p.tube("White", [(X(x0), s * (w0 + .2) * k, Z(z0 - (x0 - 250) * .018)), (X(x1), s * (w1 + .2) * k, Z(z0 - (x1 - 250) * .018))], .022, 4)
        p.text("White", "G-ELDW", (X(440), s * 21.6 * k, Z(91)), .42, s)
        for q in ((250, 19.5, 68), (262, 23, 64.5), (274, 25, 62.5)):
            p.tube("Paint", [(X(q[0]), s * q[1] * k, Z(86)), (X(q[0] + 4), s * q[1] * .72 * k, Z(q[2] + 2)), (X(q[0] + 5), 0, Z(q[2] - .5))], .03, 5)
        # engines, their cowlings running down into trousers over the wheels
        y = s * 71 * k
        loft_at = [(263, 122, 8, 7), (268, 121, 11, 10), (300, 124, 14, 11.5), (340, 128, 15, 11), (372, 127, 10, 7), (392, 124, 2, 1)]
        t = bmesh.new()
        rings = [[t.verts.new((X(x), y + w * k * math.copysign(abs(math.cos(TAU * i / 16)) ** .7, math.cos(TAU * i / 16)), Z(z) + h * k * math.copysign(abs(math.sin(TAU * i / 16)) ** .7, math.sin(TAU * i / 16)))) for i in range(16)] for x, z, h, w in loft_at]
        for a, b in zip(rings, rings[1:]):
            for i in range(16):
                t.faces.new((a[i], a[(i + 1) % 16], b[(i + 1) % 16], b[i]))
        t.faces.new(rings[0]), t.faces.new(rings[-1])
        p.take(t, "Paint", True, True, 40)
        p.prism("Paint", [(X(276), Z(132)), (X(300), Z(152)), (X(302), Z(164)), (X(338), Z(164)), (X(376), Z(132))], y - 8 * k, y + 8 * k, "y", .06)
        p.cyl("Rubber", (X(320), y, 15 * k), 15 * k, .2, "y", seg=24, bevel=.05)
        p.cyl("Steel", (X(320), y, 15 * k), .16, .22, "y", seg=14)
        p.tube("Iron", [(X(300), y + s * .34, Z(138)), (X(338), y + s * .36, Z(146))], .05, 8)
        p.box("Interior", X(264), X(262), y - .12, y + .12, Z(126), Z(117), .01)
    # two pairs of long, tapering, round-tipped wings, with a little dihedral
    for z0, rise in ((57, 7), (123, 7)):
        rows = []
        for out, le, te in ((0, 311, 392), (60, 312, 388), (118, 315, 381), (222, 322, 369), (262, 326, 363), (276, 330, 358), (284, 337, 350)):
            rows.append((max(out, 18) * k, X(le), X(te), Z(z0) + rise * k * out / 284))
        wing(p, "WingCloth", rows, .10)
    for s in (-1, 1):
        for out in (118, 222):
            zl, zu = Z(123) + 7 * k * out / 284, Z(57) + 7 * k * out / 284
            for x in (328, 358):
                p.tube("Paint", [(X(x), s * out * k, zl + .1), (X(x), s * out * k, zu)], .05, 6)
        for a, b, x in ((72, 118, 330), (72, 118, 356), (118, 222, 330), (222, 118, 356)):
            p.tube("Steel", [(X(x), s * a * k, Z(121) + 7 * k * a / 284), (X(x), s * b * k, Z(58) + 7 * k * b / 284)], .013, 4)
        for x in (322, 350):
            p.tube("Paint", [(X(x), s * 71 * k, Z(112)), (X(x), s * 20 * k, Z(66))], .05, 6)
    # the tail
    fin = [(552, 74), (566, 52), (580, 26), (592, 12), (604, 7), (614, 9), (622, 20), (625, 40), (624, 62), (618, 80), (606, 92), (590, 92)]
    p.prism("Paint", [(X(x), Z(z)) for x, z in fin], -.05, .05, "y", .02)
    for s in (-1, 1):
        o = [(556, 4), (556, 22), (564, 48), (578, 70), (592, 78), (602, 74), (608, 56), (607, 24), (596, 4)]
        t = bmesh.new()
        e = [[t.verts.new((X(x), s * y * k, Z(76) + d)) for x, y in o] for d in (-.04, .04)]
        t.faces.new(e[0]), t.faces.new(e[1])
        for i in range(len(o)):
            t.faces.new((e[0][i], e[0][(i + 1) % len(o)], e[1][(i + 1) % len(o)], e[1][i]))
        p.take(t, "WingCloth", True, True, 30)
        p.tube("Steel", [(X(585), s * 50 * k, Z(76)), (X(588), 0, Z(36))], .014, 4)
    p.tube("Iron", [(X(594), 0, Z(94)), (X(606), 0, Z(99))], .05, 6), p.cyl("Rubber", (X(609), 0, Z(100)), .15, .09, "y", seg=14)
    p.done()
    for i, s in enumerate((-1, 1)):
        airscrew(c, f"Prop{i}", (X(262), s * 71 * k, Z(121)), 42 * k)


def m_tiger_moth(c):
    """De Havilland's Tiger Moth of 1931, from photographs at Duxford and in the air: 24 ft long and 29 ft 4 in across."""
    p = Part(c, "Body")
    body = [(2.35, 1.5, .14, .12), (2.28, 1.48, .30, .24), (2.0, 1.48, .44, .32), (1.4, 1.5, .50, .36), (.7, 1.5, .52, .40), (-.6, 1.52, .50, .40), (-1.6, 1.52, .44, .34), (-3.4, 1.56, .28, .18), (-5.0, 1.62, .14, .06)]
    loft(p, "Paint", body, 16, .6)
    for x in (-.15, -1.25):  # two open cockpits with little windscreens, and somebody in each
        p.lathe("Leather", (x, 0, 2.0), [(.27, -.05), (.33, -.03), (.33, .05), (.27, .06)], "z", 20)
        p.cyl("Interior", (x, 0, 2.0), .27, .04, seg=18)
        p.prism("Glass", [(-.24, 2.02), (.24, 2.02), (.17, 2.3), (-.17, 2.3)], x + .36, x + .375)
        p.ball("Leather", (x - .05, 0, 2.3), .17, (1, .9, 1.1), 2)
        p.ball("Skin", (x + .04, 0, 2.27), .13, (.9, .8, 1), 2)
        for s in (-1, 1):
            p.ball("Steel", (x + .13, s * .06, 2.33), .045)
    # the wings: the top pair swept back on a tank between them, both pairs cloth over ribs
    top = [(.25, 1.55, .25, 3.0), (2.5, 1.2, -.1, 3.1), (4.5, .87, -.42, 3.2), (4.95, .7, -.4, 3.22), (5.13, .4, -.15, 3.22)]
    low = [(.36, 1.05, -.25, 1.05), (2.5, .85, -.45, 1.2), (4.4, .66, -.62, 1.33), (4.85, .5, -.6, 1.36), (5.02, .2, -.35, 1.37)]
    wing(p, "WingCloth", top, .09), wing(p, "WingCloth", low, .09)
    p.prism("Paint", [(1.62, 2.96), (1.5, 3.12), (.9, 3.2), (.35, 3.1), (.2, 2.98), (.9, 2.9)], -.3, .3, "y", .04)
    for s in (-1, 1):
        for x, a, b in ((.95, .36, .28), (.35, .36, .28)):
            p.tube("Teak", [(x, s * a, 1.9), (x + .25, s * b, 2.98)], .035, 6)
        for d in (-.35, .35):
            p.tube("Teak", [(.25 + d, s * 3.5, 1.28), (.45 + d, s * 3.5, 3.12)], .045, 6)
        for a, b in (((.4, .4, 1.2), (.4, 3.5, 3.1)), ((.1, 3.5, 1.3), (.5, .3, 2.95))):
            p.tube("Steel", [(a[0], s * a[1], a[2]), (b[0], s * b[1], b[2])], .011, 4)
        # undercarriage
        for x in (1.15, .3):
            p.tube("Paint", [(x, s * .3, 1.05), (.85, s * .82, .38)], .045, 6)
        p.cyl("Rubber", (.85, s * .92, .38), .38, .2, "y", seg=24, bevel=.06), p.cyl("Steel", (.85, s * .92, .38), .17, .22, "y", seg=14)
        o = [(-4.1, .05), (-4.15, .9), (-4.4, 1.45), (-4.85, 1.62), (-5.2, 1.4), (-5.25, .5), (-5.0, .05)]
        t = bmesh.new()
        e = [[t.verts.new((x, s * y, 1.72 + d)) for x, y in o] for d in (-.03, .03)]
        t.faces.new(e[0]), t.faces.new(e[1])
        for i in range(len(o)):
            t.faces.new((e[0][i], e[0][(i + 1) % len(o)], e[1][(i + 1) % len(o)], e[1][i]))
        p.take(t, "WingCloth", True, True, 30)
        p.text("Black", "G-TOBY", (-2.6, s * .31, 1.56), .30, s)
    p.tube("Iron", [(.85, -.9, .38), (.85, .9, .38)], .04, 6)
    p.prism("Paint", [(-4.2, 1.72), (-4.5, 2.2), (-4.9, 2.72), (-5.25, 2.85), (-5.6, 2.62), (-5.72, 2.1), (-5.6, 1.6), (-5.1, 1.5)], -.035, .035, "y", .012)
    p.tube("Iron", [(-4.9, 0, 1.5), (-5.25, 0, 1.22)], .035, 6)
    p.tube("Iron", [(1.9, .36, 1.2), (1.0, .42, 1.02)], .05, 8)
    p.done()
    airscrew(c, "Prop0", (2.42, 0, 1.5), 1.1)


def m_autogiro(c):
    """The Cierva C.30 of 1934, from photographs of G-ACUU and others: no wings, a seven-cylinder radial in the open, three long
    blades on a tripod, a tail whose tips turn up, and a wide springy undercarriage. 19 ft 8 in long, a rotor 37 ft across."""
    p = Part(c, "Body")
    loft(p, "Paint", [(1.55, 1.5, .34, .34), (1.4, 1.5, .40, .38), (.8, 1.5, .46, .40), (-.4, 1.52, .46, .38), (-1.6, 1.52, .38, .28), (-2.9, 1.55, .26, .15), (-4.2, 1.6, .14, .05)], 16, .6)
    for s in (-1, 1):
        p.prism("White", [(1.2, 1.47), (-3.6, 1.55), (-3.6, 1.62), (1.2, 1.62)], *sorted((s * .30, s * .412)), "y", .004) if False else None
        p.text("White", "G-ALRK", (-1.0, s * .385, 1.56), .34, s)
    p.cyl("Iron", (1.72, 0, 1.5), .2, .4, "x", seg=18, bevel=.03)
    for k in range(7):                                # the cylinders, finned
        a = TAU * k / 7 + PI / 2
        for h in range(5):
            r0 = .24 + h * .075
            q = Matrix.Translation((1.72, r0 * math.cos(a), 1.5 + r0 * math.sin(a))) @ Matrix.Rotation(a - PI / 2, 4, "X")
            t = bmesh.new()
            bmesh.ops.create_cone(t, cap_ends=True, segments=12, radius1=.115, radius2=.115, depth=.045, matrix=q)
            p.take(t, "Iron" if h < 4 else "Steel", True, False, 50)
    p.tube("Brass", [(1.5, .55 * math.cos(TAU * i / 20), 1.5 + .55 * math.sin(TAU * i / 20)) for i in range(21)], .035, 6)
    for x in (.45, -.75):
        p.lathe("Leather", (x, 0, 1.94), [(.25, -.05), (.31, -.03), (.31, .05), (.25, .06)], "z", 18)
        p.cyl("Interior", (x, 0, 1.94), .25, .04, seg=16)
        p.prism("Glass", [(-.22, 1.96), (.22, 1.96), (.15, 2.22), (-.15, 2.22)], x + .33, x + .345)
    p.ball("Leather", (-.8, 0, 2.2), .16, (1, .9, 1.1), 2), p.ball("Skin", (-.72, 0, 2.17), .12, (.9, .8, 1), 2)
    for a, b in (((.75, .3, 1.85), (.02, 0, 3.25)), ((.75, -.3, 1.85), (.02, 0, 3.25)), ((-.25, 0, 1.95), (-.08, 0, 3.25))):
        p.tube("Paint", [a, b], .065, 8)
    p.prism("Paint", [(.28, 2.9), (.1, 3.35), (-.16, 3.35), (-.2, 2.9)], -.09, .09, "y", .03)
    o = [(-2.9, .1), (-3.1, 1.2), (-3.5, 1.55), (-4.1, 1.5), (-4.3, .9), (-4.2, .05)]
    for s in (-1, 1):
        t = bmesh.new()
        e = [[t.verts.new((x, s * y, 1.68 + d + max(0, y - .95) * 1.1)) for x, y in o] for d in (-.03, .03)]
        t.faces.new(e[0]), t.faces.new(e[1])
        for i in range(len(o)):
            t.faces.new((e[0][i], e[0][(i + 1) % len(o)], e[1][(i + 1) % len(o)], e[1][i]))
        p.take(t, "WingCloth", True, True, 30)
        for a in ((1.15, .3, 1.3), (.35, .34, 1.25)):
            p.tube("Steel", [a if s > 0 else (a[0], -a[1], a[2]), (1.0, s * 1.35, .38)], .035, 6)
        p.tube("Steel", [(1.0, s * .42, 1.55), (1.0, s * 1.35, .45)], .04, 6)
        p.cyl("Rubber", (1.0, s * 1.42, .36), .36, .16, "y", seg=24, bevel=.05), p.cyl("Steel", (1.0, s * 1.42, .36), .15, .18, "y", seg=12)
    p.prism("Paint", [(-2.7, 1.72), (-3.3, 2.25), (-4.0, 2.4), (-4.45, 2.15), (-4.5, 1.6), (-4.2, 1.15), (-3.2, 1.25)], -.035, .035, "y", .012)
    p.tube("Iron", [(-3.9, 0, 1.3), (-4.1, 0, .95)], .035, 6), p.cyl("Rubber", (-4.1, 0, .92), .12, .07, "y", seg=14)
    p.done()
    airscrew(c, "Prop0", (1.98, 0, 1.5), 1.1)
    r = Part(c, "Rotor", (-.05, 0, 3.42))
    r.lathe("Iron", (0, 0, 0), [(0, -.1), (.16, -.08), (.16, .06), (0, .14)], "z", 16)
    for k in range(3):
        rot = Matrix.Rotation(TAU * k / 3, 4, "Z")
        t = bmesh.new()
        rows = []
        for y, w, z in ((.2, .05, .0), (.7, .13, .0), (2.5, .14, -.06), (4.5, .14, -.16), (6.3, .13, -.28), (6.45, .06, -.3)):
            rows.append([t.verts.new(rot @ Vector((x, y, z + d))) for x, d in ((-w, 0), (-.3 * w, .03), (w, 0), (-.3 * w, -.015))])
        for a, b in zip(rows, rows[1:]):
            for i in range(4):
                t.faces.new((a[i], a[(i + 1) % 4], b[(i + 1) % 4], b[i]))
        t.faces.new(rows[0]), t.faces.new(rows[-1])
        r.take(t, "RoofGrey", True, True, 50)
    r.done()


def m_balloon(c):
    """A gas balloon as they were raced for the Gordon Bennett Cup, from photographs of the thirties: a netted ball of
    varnished cotton, a hoop, and a wicker car hung with sandbags. It hangs from the origin at the bottom of its car."""
    p = Part(c, "Balloon")
    R, Z = 5.4, 12.6
    prof = [(.34, 5.6), (.36, 6.3), (1.3, 7.45)] + [(R * math.cos(a), Z + R * math.sin(a)) for a in [-.95 + (PI / 2 + .95) * i / 16 for i in range(17)]]
    for k in range(16):                              # gores, two and two
        t = bmesh.new()
        ring = []
        for rr, z in prof:
            ring.append([t.verts.new((max(rr, .01) * math.cos(TAU * (k + u / 3) / 16), max(rr, .01) * math.sin(TAU * (k + u / 3) / 16), z)) for u in range(4)])
        for a, b in zip(ring, ring[1:]):
            for i in range(3):
                t.faces.new((a[i], a[i + 1], b[i + 1], b[i]))
        p.take(t, "FlowerYellow" if k % 4 < 2 else "BoatBlue", True, False, 60)
    for k in range(16):                              # the net, in diamonds over the top half, and its lines down to the hoop
        for d in (-1, 1):
            pts = []
            for i in range(13):
                a = PI / 2 - 1.62 * i / 12
                th = TAU * (k + d * i * .25) / 16
                pts.append(((R + .03) * math.cos(a) * math.cos(th), (R + .03) * math.cos(a) * math.sin(th), Z + (R + .03) * math.sin(a)))
            p.tube("Straw", pts, .014, 4)
        th = TAU * k / 16
        p.tube("Straw", [(R * math.cos(th), R * math.sin(th), Z - .25), (.62 * math.cos(th), .62 * math.sin(th), 4.0)], .014, 4)
    p.tube("Wood", [(.62 * math.cos(TAU * i / 24), .62 * math.sin(TAU * i / 24), 4.0) for i in range(25)], .05, 6)
    for x in (-.62, .62):
        for y in (-.5, .5):
            p.tube("Straw", [(x, y, 1.25), (x * .7, y * .8, 4.0)], .016, 4)
    for k in range(7):                               # the car
        z = .05 + k * .17
        p.box("Wicker", -.68, .68, -.55, .55, z, z + .155, .03)
    p.box("Leather", -.72, .72, -.59, .59, 1.22, 1.32, .04)
    p.box("Interior", -.6, .6, -.47, .47, 1.3, 1.33, 0)
    for k in range(10):
        a = TAU * k / 10
        x, y = max(-.78, min(.78, 1.1 * math.cos(a))), max(-.66, min(.66, 1.1 * math.sin(a)))
        p.ball("Sack", (x, y, .72), .13, (1, 1, 1.5), 1)
    for x, coat in ((-.28, "CoatTan"), (.3, "CoatNavy")):
        p.ball(coat, (x, 0, 1.5), .19, (.75, 1.05, 1.5)), p.ball("Skin", (x, 0, 1.95), .105, (1, .85, 1.15))
        p.lathe("Leather", (x, 0, 1.99), [(.13, 0), (.12, .08), (0, .1)], "z", 12)
    p.done()


def m_landing_circle(c):
    """The white circle in the middle of the field, with the name of the place to be read from the air, all level with the turf."""
    p = Part(c, "Chalk")
    p.cyl("Mown", (0, 0, .02), 9.6, .06, seg=72)
    p.lathe("Limewash", (0, 0, 0), [(8.25, .05), (8.25, .1), (9.05, .1), (9.05, .05)], "z", 96)
    t_ = Part(c, "Words")
    curve = bpy.data.curves.new("words", "FONT")
    curve.body, curve.size, curve.align_x, curve.align_y, curve.resolution_u, curve.offset = "LARKFIELD", 4.5, "CENTER", "CENTER", 3, .1
    curve.font = bpy.data.fonts.load(os.path.join(HERE, "..", "assets", "fonts", "Cabin.ttf"), check_existing=True)
    obj = bpy.data.objects.new("words", curve)
    t = bmesh.new()
    t.from_mesh(obj.to_mesh())
    bpy.data.objects.remove(obj)
    t.transform(Matrix.Translation((0, 0, .1)))
    t_.take(t, "Limewash", False, False)
    t_.done()
    p.done()


def m_signals_square(c):
    """The signals square in front of the watch office: a black bed edged in white, the landing T, a dumb-bell, and the mast
    with its ball. From the one at a British aerodrome."""
    p = Part(c, "Square")
    p.box("Ash", -3, 3, -3, 3, -.5, .05, 0)
    for s in (-1, 1):
        p.box("White", -3.15, 3.15, *sorted((s * 2.9, s * 3.15)), -.4, .1, .01), p.box("White", *sorted((s * 2.9, s * 3.15)), -3.15, 3.15, -.4, .1, .01)
    p.box("White", -1.9, .9, -.17, .17, .12, .18, .01), p.box("White", .7, 1.05, -.95, .95, .12, .18, .01)
    p.cyl("Iron", (-.4, 0, .1), .2, .1, seg=14)
    for x in (-1.9, -.6):
        p.cyl("White", (x, -1.95, .08), .38, .06, seg=24)
    p.box("White", -1.8, -.7, -2.07, -1.83, .05, .11, 0)
    for k in range(4):
        p.box("FlowerYellow" if k % 2 else "BoatBlue", 1.2 + .3 * k, 1.5 + .3 * k, 1.3, 2.5, .05, .11, 0)
    p.tube("White", [(3.6, 2.6, -.5), (3.6, 2.6, 6.2)], .07, 8), p.tube("White", [(3.6, 1.4, 5.0), (3.6, 3.8, 5.0)], .045, 6)
    for z in (5.0, 4.2):
        p.ball("Black", (3.6, 1.55, z - .32), .24, sub=2)
    for y in (1.4, 3.8):
        p.tube("Steel", [(3.6, y, 5.0), (3.6, 2.6, 6.1)], .012, 4)
    p.done()


def m_bowser(c):
    """A refuelling trailer and its hand pump, as they stood by the clubhouse, with a mechanic at the handle."""
    p = Part(c, "Bowser")
    p.cyl("DoorPaint", (0, 0, 1.15), .72, 2.9, "x", seg=32, bevel=.1)
    for x in (-1.1, 0, 1.1):
        p.cyl("Brass", (x, 0, 1.15), .73, .05, "x", seg=32)
    p.text("PaperCream", "AVIATION SPIRIT", (0, -.735, 1.15), .2, -1), p.text("PaperCream", "AVIATION SPIRIT", (0, .735, 1.15), .2, 1)
    p.lathe("DoorPaint", (0, 0, 1.84), [(.24, 0), (.24, .16), (.28, .18), (.28, .24), (0, .26)], "z", 18)
    p.box("Black", -1.6, 1.6, -.45, .45, .42, .55, .02)
    for x in (-1.0, 1.0):
        for s in (-1, 1):
            road_wheel(p, x, s * .66, .36)
    p.tube("Iron", [(1.6, 0, .48), (2.5, 0, .3)], .05, 6)
    p.box("Iron", -1.75, -1.5, -.3, .3, .55, 1.5, .03), p.cyl("PaperCream", (-1.77, 0, 1.3), .16, .03, "x", seg=20)
    p.tube("Iron", [(-1.62, .35, 1.1), (-1.62, .62, 1.1), (-1.62, .66, 1.45)], .03, 6)
    p.tube("Rubber", [(-1.7, -.2, .9), (-2.0, -.45, .45), (-2.5, -.9, .1), (-3.2, -.7, .06), (-3.6, -1.3, .06), (-4.3, -1.5, .08)], .05, 7)
    p.done()


def m_workshop(c):
    """Aero engines being seen to: one in its stand, a wing with its cloth off across trestles, steps, a bench and tools."""
    p = Part(c, "Workshop")
    for s in (-1, 1):                                  # the engine on its stand: a four in line, as in a Moth
        p.box("WoodGrey", -4.9, -3.1, s * .5 - .06, s * .5 + .06, .7, .82, .01)
        for x in (-4.8, -3.2):
            p.tube("WoodGrey", [(x, s * .5, .75), (x + .2 * (1 if x < -4 else -1) * -1, s * .62, .0)], .05, 6)
    p.box("Iron", -4.8, -3.1, -.24, .24, .85, 1.2, .05)
    for k in range(4):
        x = -4.55 + k * .4
        for h in range(6):
            p.cyl("Steel", (x, 0, 1.24 + h * .08), .16, .045, seg=14)
        p.cyl("Iron", (x, 0, 1.76), .13, .1, seg=12), p.tube("Brass", [(x, .1, 1.72), (x, .34, 1.5), (x - .1, .36, 1.0)], .025, 6)
    p.cyl("Steel", (-3.02, 0, 1.02), .09, .22, "x", seg=12)
    for x, n in ((.4, 0), (4.3, 0)):                     # trestles, and the bare wing across them
        for s in (-1, 1):
            p.tube("Wood", [(x, s * .1, .98), (x, s * .5, 0)], .05, 6)
        p.box("Wood", x - .08, x + .08, -.75, .75, .96, 1.06, .01)
    for y in (-.35, .3):
        p.box("Teak", -.6, 5.1, y - .03, y + .03, 1.08, 1.2, .005)
    for k in range(15):
        x = -.55 + k * .4
        p.prism("Straw", [(-.72, 1.1), (-.66, 1.22), (-.35, 1.28), (.1, 1.24), (.72, 1.12), (.1, 1.08)], x - .012, x + .012)
    p.tube("Teak", [(-.6, -.72, 1.13), (5.1, -.72, 1.13)], .03, 6)
    for s in (-1, 1):                                   # steps
        p.tube("Wood", [(-2.0, s * .25, 1.8), (-2.55, s * .32, 0)], .035, 5), p.tube("Wood", [(-2.0, s * .25, 1.8), (-1.6, s * .32, 0)], .03, 5)
    for k in range(5):
        p.box("Wood", -2.5 + k * .11, -2.32 + k * .11, -.3, .3, .25 + k * .36, .29 + k * .36, .005)
    p.box("Wood", -2.15, -1.85, -.3, .3, 1.8, 1.86, .01)
    p.box("Wood", -4.5, .5, 3.0, 3.8, .9, 1.0, .02)      # the bench along the back, with a vice and a board of tools over it
    for x in (-4.3, .3):
        for y in (3.1, 3.7):
            p.box("Wood", x - .07, x + .07, y - .07, y + .07, 0, .9, .01)
    p.box("Iron", -3.9, -3.5, 3.05, 3.3, 1.0, 1.25, .03)
    p.box("PaperCream", -4.3, .3, 3.82, 3.88, 1.3, 2.6, .01)
    for k in range(12):
        x = -4.0 + k * .36
        p.tube("Iron", [(x, 3.8, 2.4), (x + .03 * (k % 3), 3.8, 1.75 + .1 * (k % 4))], .02 + .01 * (k % 2), 5)
    p.box("CoatRed", -1.4, -.8, 3.2, 3.55, 1.0, 1.25, .02)
    for x, y in ((3.4, 3.2), (4.2, 3.4), (4.9, 3.1)):     # drums
        p.cyl("BoatBlue" if x < 4 else "RoofGrey", (x, y, .55), .36, 1.1, seg=24)
        for z in (.1, .4, .7, 1.05):
            p.cyl("Iron", (x, y, z), .375, .04, seg=24)
    p.done()


def m_marquee(c):
    """The tea tent: two poles, a scalloped edge, guy ropes, and the front rolled up. The front is -Y."""
    p = Part(c, "Tent")
    w, d, h, top = 5.2, 2.6, 2.1, 4.3
    ridge = 2.6
    for k in range(10):
        a, b = -w + k * 2 * w / 10, -w + (k + 1) * 2 * w / 10
        f = lambda x: max(-ridge, min(ridge, x))
        for s in (-1, 1):
            t = bmesh.new()
            v = [t.verts.new(q) for q in ((a, s * d, h), (b, s * d, h), ((b + f(b)) / 2, s * d * .46, 2.95), ((a + f(a)) / 2, s * d * .46, 2.95), (f(b), 0, top), (f(a), 0, top))]
            t.faces.new(v[:4])
            t.faces.new((v[3], v[2], v[4], v[5])) if abs(f(a) - f(b)) > .01 else t.faces.new((v[3], v[2], v[4]))
            p.take(t, "White" if k % 2 else "AwningBlue", True, False, 60)
            p.box("AwningBlue" if k % 2 else "White", a, b, *sorted((s * d, s * (d + .03))), h - .32, h, 0)
    for s in (-1, 1):
        t = bmesh.new()
        v = [t.verts.new(q) for q in ((s * w, -d, h), (s * w, d, h), (s * (w + ridge) / 2, d * .46, 2.95), (s * (w + ridge) / 2, -d * .46, 2.95), (s * ridge, 0, top))]
        t.faces.new(v[:4]), t.faces.new((v[3], v[2], v[4]))
        p.take(t, "White", True, False, 60)
        p.box("White", *sorted((s * w, s * (w + .03))), -d, d, 0, h, 0)
        p.tube("Wood", [(s * ridge, 0, 0), (s * ridge, 0, top + .5)], .06, 7)
        q = [(s * ridge, .0), (s * ridge + .9, .12), (s * ridge, .24)]
        p.prism("FlowerYellow", [(a, top + .1 + b * 1.2) for a, b in q], -.01, .01, "y")
    p.box("White", -w, w, d, d + .03, 0, h, 0)
    for x in (-w, -w / 3, w / 3, w):
        p.tube("Wood", [(x, -d, 0), (x, -d, h)], .045, 6)
        for s in (-1, 1):
            p.tube("Straw", [(x, s * d, h), (x * 1.06, s * (d + 1.7), .0)], .014, 4)
    p.box("White", -3.6, 3.6, .9, 1.7, 0, .95, .02)        # the counter: an urn, cups and a cake or two
    p.lathe("Steel", (-2.4, 1.3, .95), [(.2, 0), (.26, .1), (.26, .55), (.18, .66), (.05, .74), (0, .78)], "z", 16)
    for k in range(14):
        p.lathe("Porcelain", (-1.7 + .3 * k, 1.15 + .2 * (k % 3), .95), [(.05, 0), (.07, .09), (.05, .09)], "z", 9)
    for x in (1.2, 2.6):
        p.cyl("Porcelain", (x, 1.5, 1.0), .2, .03, seg=18), p.cyl("Teak", (x, 1.5, 1.08), .15, .14, seg=16)
    p.done()


def m_tea_table(c):  # a table under a sunshade, with four chairs and two of the company
    p = Part(c, "Table")
    p.cyl("White", (0, 0, .78), .55, .05, seg=28, bevel=.015), p.tube("White", [(0, 0, 0), (0, 0, 2.5)], .04, 7), p.cyl("White", (0, 0, .03), .3, .05, seg=20)
    for k in range(8):                                 # the sunshade, in closed panels
        a, b = TAU * k / 8, TAU * (k + 1) / 8
        t = bmesh.new()
        hi = [t.verts.new(q) for q in ((1.15 * math.cos(a), 1.15 * math.sin(a), 2.05), (1.15 * math.cos(b), 1.15 * math.sin(b), 2.05), (0, 0, 2.5))]
        lo = [t.verts.new((v.co.x, v.co.y, v.co.z - .03)) for v in hi]
        t.faces.new(hi), t.faces.new(lo)
        for m in range(3):
            t.faces.new((hi[m], hi[(m + 1) % 3], lo[(m + 1) % 3], lo[m]))
        p.take(t, "AwningBlue" if k % 2 else "PaperCream", False, True, 20)
    for k in range(4):
        a = TAU * k / 4 + .4
        q = Matrix.Translation((1.0 * math.cos(a), 1.0 * math.sin(a), 0)) @ Matrix.Rotation(a + PI, 4, "Z")
        for dx, dy in ((-.18, -.18), (-.18, .18), (.18, -.18), (.18, .18)):
            p.tube("White", [q @ Vector((dx, dy, 0)), q @ Vector((dx, dy, 1.0 if dx < 0 else .48))], .025, 5)
        t = bmesh.new()
        bmesh.ops.create_cube(t, size=1, matrix=q @ Matrix.Translation((0, 0, .5)) @ Matrix.Diagonal((.44, .44, .05, 1)))
        p.take(t, "White")
        t = bmesh.new()
        bmesh.ops.create_cube(t, size=1, matrix=q @ Matrix.Translation((-.19, 0, .85)) @ Matrix.Diagonal((.04, .42, .26, 1)))
        p.take(t, "White")
    for x, y in ((.2, .1), (-.2, .2), (.05, -.25)):
        p.lathe("Porcelain", (x, y, .81), [(.05, 0), (.08, .1), (.06, .1)], "z", 10)
    p.done()


def m_bunting(c):  # eight centimetres of it, between two poles
    p = Part(c, "Bunting")
    for x in (-4, 4):
        p.tube("White", [(x, 0, -.4), (x, 0, 3.4)], .06, 7), p.ball("Brass", (x, 0, 3.45), .09, sub=1)
    z = lambda x: 2.55 + .75 * (x / 4) ** 2
    xs = span(-4, 4, .5)
    p.tube("White", [(x, 0, z(x)) for x in xs], .012, 4)
    for k, (a, b) in enumerate(zip(xs, xs[1:])):
        p.prism(("FlowerYellow", "BoatBlue", "White")[k % 3], [(a + .05, z(a) - .01), (b - .05, z(b) - .01), ((a + b) / 2, (z(a) + z(b)) / 2 - .5)], -.008, .008, "y", 0)
    p.done()


def m_hangar(c):
    """After the sheds in a row at Old Warden: black corrugated iron, with tall green doors that slide along the front (-Y)."""
    p = Part(c, "Hangar")
    w, d, h, r_ = 10.5, 8.0, 5.4, 3.2
    p.box("Flag", -w - .3, w + .3, -d - 1.0, d + .2, -1.5, .06, .02)
    for s in (-1, 1):
        for y in span(-d, d, .32)[:-1]:  # corrugations
            p.cyl("TarBoard", (s * w, y + .16, h / 2), .17, h, seg=6)
        p.box("TarBoard", *sorted((s * (w - .1), s * w)), -d, d, 0, h, 0)
        for y in (-5, 0, 5):
            casement(p, y, 3.0, s * (w + .16), .9, .6, s, None, "x")
    for x in span(-w, w, .32)[:-1]:
        k = h + r_ * (1 - abs(x + .16) / w)
        p.cyl("TarBoard", (x + .16, d, k / 2), .17, k, seg=6)
    gab = [(-w, h), (w, h), (0, h + r_)]
    p.prism("TarBoard", gab, -d, -d + .15, "y"), p.prism("TarBoard", gab, d - .15, d, "y")
    for x in span(-w + .6, w - .6, .6):
        k = r_ * (1 - abs(x) / w)
        p.box("WoodGrey", x - .03, x + .03, -d - .04, -d, h, h + k, 0)
    for s in (-1, 1):  # the roof, in sheets
        L = math.hypot(w + .5, r_ * (w + .5) / w)
        for k in range(5):
            a, b = k / 5, (k + 1) / 5 + .01
            f = lambda u: (s * (w + .5) * (1 - u), h - r_ * .5 / w + r_ * (w + .5) / w * u + .1 + .03 * (k % 2))
            p.prism("RoofGrey", [f(a), f(b), (f(b)[0], f(b)[1] - .08), (f(a)[0], f(a)[1] - .08)], -d - .4, d + .3, "y")
    p.box("Iron", -w - .8, w + .8, -d - .35, -d - .1, h - .12, h + .05, .01)
    for i, x in enumerate((-9.1, -6.3, 6.3, 9.1)):  # doors drawn back to either side
        y = -d - .16 - .1 * (i in (1, 2))
        p.box("DoorPaint", x - 1.4, x + 1.4, y - .05, y + .05, .08, h - .12, .01)
        for q in span(x - 1.2, x + 1.2, .4):
            p.box("DoorPaint", q - .03, q + .03, y - .09, y - .05, .1, h - .14, 0)
        p.box("Glass", x - 1.1, x + 1.1, y - .07, y - .06, 3.9, 4.7, 0)
    p.box("PaperCream", -4.6, 4.6, -d - .09, -d - .05, h + .25, h + 1.05, .01)
    p.text("Black", "LARKFIELD FLYING CLUB", (0, -d - .095, h + .65), .42, -1)
    for x in (-5, 0, 5):
        p.cyl("Lamp", (x, 0, h - .1), .25, .05, seg=14)
    for x in (-5.2, 5.2):
        for y in span(-d + 1, d - 1, 3.4):
            p.tube("IronPaint", [(x - 4.8, y, h - .1), (x, y, h + 1.2), (x + 4.8, y, h - .1)], .06, 5)
    p.box("Wood", 7.5, 9.8, 5.0, 6.2, 0, 1.0, .02), p.box("PillarRed", -9.6, -8.2, 5.2, 6.4, 0, 1.2, .03)
    p.done()


def m_watch_office(c):
    """After the watch office of 1939 at West Malling: white walls with round ends, a balcony, and a glass lantern on top."""
    p = Part(c, "Tower")
    def block(mat, hx, y0, y1, r, z0, z1, bev=.02):
        o = [(-hx, y1), (-hx, y0 + r)] + [(-hx + r - r * math.cos(t), y0 + r - r * math.sin(t)) for t in span(0, PI / 2, PI / 12)] + [(hx - r + r * math.sin(t), y0 + r - r * math.cos(t)) for t in span(0, PI / 2, PI / 12)] + [(hx, y0 + r), (hx, y1)]
        t = bmesh.new()
        e = [[t.verts.new((x, y, z)) for x, y in o] for z in (z0, z1)]
        t.faces.new(e[0]), t.faces.new(e[1])
        for i in range(len(o)):
            t.faces.new((e[0][i], e[0][(i + 1) % len(o)], e[1][(i + 1) % len(o)], e[1][i]))
        p.take(t, mat, True, True, 30)
        return o
    block("Limewash", 3.6, -2.4, 2.4, .05, -1.5, 2.5)
    for s in (-1, 1):  # low wings either side
        p.box("Limewash", *sorted((s * 3.4, s * 7.4)), -1.0, 2.2, -1.5, 2.9, .02)
        p.box("Flag", *sorted((s * 3.4, s * 7.5)), -1.1, 2.3, 2.9, 3.0, .01)
        for x in (4.6, 5.5, 6.4):
            casement(p, s * x, 1.7, -1.0, .28, .3, shutters=None)
        for k in range(14):
            p.ball("Hedge", (s * (4.2 + .22 * k), -1.5, .35), .38, (1, .9, 1), 1, .2, k)
    for x in (-2.2, 0, 2.2):  # big metal windows
        p.box("Interior", x - .9, x + .9, -2.42, -2.38, .75, 2.05, 0)
        p.box("Glass", x - .9, x + .9, -2.45, -2.445, .75, 2.05, 0)
        for q in span(x - .9, x + .9, .45):
            p.box("White", q - .02, q + .02, -2.47, -2.4, .73, 2.07, .004)
        for z in span(.75, 2.05, .325):
            p.box("White", x - .92, x + .92, -2.465, -2.4, z - .015, z + .015, .004)
    block("Flag", 4.3, -3.2, 2.4, .9, 2.5, 2.66)
    block("Limewash", 3.0, -2.1, 2.2, 1.2, 2.66, 3.3)
    o = block("Interior", 2.94, -2.04, 2.14, 1.17, 3.3, 4.45)
    block("Limewash", 3.0, -2.1, 2.2, 1.2, 4.45, 5.3), block("Flag", 3.08, -2.18, 2.28, 1.25, 5.3, 5.38)
    front = [(x, y) for x, y in o if y < 1.8]
    q = [(-2.98, 1.6), (-2.98, .9), (-2.98, .1)] + [(x * 1.014, y * 1.014) for x, y in front[1:]] + [(2.98, .1), (2.98, .9), (2.98, 1.6)]
    line = [Vector((x, y, 0)) for x, y in q]
    for z in (3.32, 3.7, 4.08, 4.43):
        p.tube("White", [(x, y, z) for x, y in q], .025, 5)
    done_, step_ = 0.0, .42
    for a, b in zip(line, line[1:]):
        L = (b - a).length
        while done_ <= L:
            at = a.lerp(b, done_ / L) if L else a
            p.box("White", at.x - .02, at.x + .02, at.y - .02, at.y + .02, 3.3, 4.45, 0)
            done_ += step_
        done_ -= L
    rail = [(-4.2, 2.2), (-4.2, -2.3)] + [(-4.2 + .85 * (1 - math.cos(t)), -2.3 - .85 * math.sin(t)) for t in span(.2, PI / 2, .25)] + [(3.35 + .85 * math.sin(t), -2.3 - .85 * math.cos(t)) for t in span(0, PI / 2 - .2, .25)] + [(4.2, -2.3), (4.2, 2.2)]
    for z in (2.95, 3.2, 3.45):
        p.tube("Iron", [(x, y, z) for x, y in rail], .022, 5)
    for x, y in rail[::2]:
        p.cyl("Iron", (x, y, 3.05), .025, .8, seg=6)
    p.box("Interior", -1.7, 1.7, -.9, 1.4, 5.38, 6.0, 0)
    for x in span(-1.7, 1.7, .56):
        for y in (-.9, 1.4):
            p.box("White", x - .03, x + .03, y - .03, y + .03, 5.38, 6.0, 0)
    p.box("Black", -2.0, 2.0, -1.2, 1.7, 6.0, 6.14, .02)
    p.tube("Steel", [(1.2, 1.2, 6.1), (1.2, 1.2, 8.3)], .03, 6)
    p.box("PaperCream", -1.9, 1.9, -2.16, -2.1, 4.66, 5.1, .01)
    p.text("Black", "LARKFIELD", (0, -2.165, 4.88), .3, -1)
    p.done()


def m_windsock(c):
    """The sock hangs from the origin of "Sock", and blows along +X."""
    p = Part(c, "Pole")
    p.tube("White", [(0, 0, -.5), (0, 0, 5.6)], .06, 8)
    for z in (1.0, 2.6, 4.2):
        p.cyl("PillarRed", (0, 0, z), .068, .55, seg=10)
    p.done()
    p = Part(c, "Sock", (0, 0, 5.3))
    for k in range(5):
        a, b = .15 + k * .42, .15 + (k + 1) * .42
        p.lathe("FloatOrange" if k % 2 == 0 else "White", (0, 0, 0), [(.34 - .045 * k, a), (.34 - .045 * (k + 1), b), (.32 - .045 * (k + 1), b), (.32 - .045 * k, a)], "x", 14)
    p.lathe("Iron", (0, 0, 0), [(.33, .12), (.36, .12), (.36, .17), (.33, .17)], "x", 16)
    p.tube("Iron", [(0, 0, 0), (.14, .33, 0)], .015, 4), p.tube("Iron", [(0, 0, 0), (.14, -.33, 0)], .015, 4)
    p.done()


def m_engine_shed(c):
    """After the running shed at Didcot: brick sides, and two corrugated gables with crimson barge boards over three roads that come
    in from -X. The roads are 5.2 cm apart, the middle one on the axis."""
    p = Part(c, "Shed")
    W, L0, L1, h = 9.0, -13.0, 13.0, 6.6
    for s in (-1, 1):
        for k in range(6):  # brick piers, with iron-framed windows between
            x0 = L0 + k * (L1 - L0) / 6
            x1 = x0 + (L1 - L0) / 6
            p.box("Brick", x0, x0 + .7, *sorted((s * W, s * (W + .45))), -1.0, h, .02)
            p.box("Brick", x0, x1, *sorted((s * W, s * (W + .3))), -1.0, 1.9, .01), p.box("Brick", x0, x1, *sorted((s * W, s * (W + .3))), 4.9, h, .01)
            p.box("Glass", x0 + .7, x1, *sorted((s * (W + .14), s * (W + .15))), 1.9, 4.9, 0)
            for q in span(x0 + .7, x1, .6):
                p.box("White", q - .03, q + .03, *sorted((s * (W + .1), s * (W + .2))), 1.9, 4.9, 0)
            for z in span(1.9, 4.9, .6):
                p.box("White", x0 + .7, x1, *sorted((s * (W + .1), s * (W + .2))), z - .03, z + .03, 0)
        p.box("Brick", L1 - .7, L1, *sorted((s * W, s * (W + .45))), -1.0, h, .02)
    p.box("Brick", L1 - .35, L1, -W, W, -1.0, h, .01)
    for yc in (-W / 2, W / 2):  # two ridges side by side
        half, r_ = W / 2, 2.1
        gab = [(yc - half, h), (yc + half, h), (yc, h + r_)]
        for x in (L0, L1 - .12):
            p.prism("WagonGrey", gab, x, x + .12)
            for y in span(yc - half + .25, yc + half - .25, .25):
                k = r_ * (1 - abs(y - yc) / half)
                p.box("WagonGrey", x - .04, x + .16, y - .05, y + .05, h, h + k, 0)
        for s in (-1, 1):
            p.prism("PillarRed", [(yc + s * (half + .1), h - .1), (yc + s * (half + .1), h + .2), (yc, h + r_ + .25), (yc, h + r_ - .05)], L0 - .15, L0 - .03)
            o = [(yc + s * (half + .1), h), (yc + s * (half + .1), h + .1), (yc, h + r_ + .12), (yc, h + r_ + .02)]
            p.prism("Slate", o, L0 - .05, L1 + .15)
            a, b = .34, .72  # roof lights
            f = lambda u, d: (yc + s * (half + .1) * (1 - u), h + (r_ + .02) * u + d)
            for k in range(5):
                x = L0 + 2.0 + k * 4.9
                p.prism("Glass", [f(a, .13), f(b, .13), f(b, .15), f(a, .15)], x, x + 3.0)
        p.box("RoofGrey", L0 + 1, L1 - 1, yc - .45, yc + .45, h + r_ + .05, h + r_ + .6, .02)  # smoke vents
        p.prism("RoofGrey", [(yc - .6, h + r_ + .6), (yc + .6, h + r_ + .6), (yc, h + r_ + .9)], L0 + .9, L1 - .9)
    p.box("PillarRed", L0 - .1, L0 + .12, -W, W, h - .35, h, .01)
    for y in (-2.6, 2.6):
        for x in span(L0, L1, 6.5):
            p.box("IronPaint", x - .12, x + .12, y - .12, y + .12, 0, h, .01)
    for y in (-W + .3, W - .3):  # tall doors folded back
        for k in range(2):
            p.box("PillarRed", L0 - 1.6 + .8 * k, L0 - .85 + .8 * k, y - .07, y + .07, .1, h - .4, .01)
    for x in (-8, 0, 8):
        for y in (-5.2, 0, 5.2):
            p.cyl("Lamp", (x, y + 1.3, h - .25), .2, .05, seg=12)
    p.done()


def m_cottage(c):  # low, thick-walled and thatched
    p = Part(c, "House")
    w, d, h = 3.5, 2.1, 2.75
    p.box("Stone", -w - .08, w + .08, -d - .08, d + .08, -1.5, .25, .03)
    p.box("Limewash", -w, w, -d, d, .2, h, .09)
    for x in (-w, w - .14):
        p.prism("Limewash", [(-d, h - .05), (d, h - .05), (0, h + 2.3)], x, x + .14)
    n = 14
    top, under = [], []
    for i in range(n + 1):
        a = -1 + 2 * i / n
        y = a * (d + .45)
        z = h + 2.75 - 2.75 * abs(a) ** 1.35
        top.append((y, z))
        under.append((y * .93, z - .5 + .1 * abs(a)))
    p.prism("Thatch", top + under[::-1], -w - .35, w + .35, "x", .06)
    p.prism("ThatchRidge", [(-.75, h + 2.3), (0, h + 2.95), (.75, h + 2.3), (.7, h + 2.15), (0, h + 2.75), (-.7, h + 2.15)], -w - .4, w + .4, "x", .03)
    door(p, .2, -d, .2, h=1.95, mat="BarnRed")
    for x in (-2.0, 2.2):
        sash(p, x, 1.4, -d, .42, .5, arch_top=False)
    sash(p, 0, 1.4, d, .42, .5, 1, False)
    chimney(p, w - .6, 0, h + 1.6, h + 3.7, 1, .5)
    for i in range(9):  # flowers under the windows
        x = -3.1 + i * .25
        p.ball("FlowerPink" if i % 3 else "FlowerYellow", (x, -d - .18 - .06 * (i % 2), .3 + .07 * (i % 3)), .1, sub=1, rough=.2, seed=i)
        p.ball("Hedge", (x + .05, -d - .16, .17), .15, sub=1, rough=.25, seed=i + 20)
    p.done()


def m_terrace(c):  # three fishermen's houses in a row, each painted its own colour
    p = Part(c, "House")
    w, d, h = 6.6, 2.2, 5.2
    p.box("Stone", -w - .06, w + .06, -d - .06, d + .06, -2.0, .3, .02)
    for k, (wall, doormat) in enumerate((("WashBlue", "White"), ("Limewash", "BoatBlue"), ("WashYellow", "BarnRed"))):
        x0 = -w + k * 4.4
        p.box(wall, x0, x0 + 4.4, -d, d, .2, h, .008)
        door(p, x0 + 1.0, -d, .25, mat=doormat)
        p.box("Stone", x0 + .45, x0 + 1.55, -d - .45, -d, 0, .2, .02)
        sash(p, x0 + 2.95, 1.55, -d, .5, .66)
        for q in (1.1, 3.2):
            sash(p, x0 + q, 4.0, -d, .38, .58)
            sash(p, x0 + q, 4.0, d, .38, .58, 1)
        p.tube("IronPaint", [(x0 + 4.33, -d - .07, .1), (x0 + 4.33, -d - .07, h - .1)], .045)
    for x, m in ((-w, "WashBlue"), (w - .12, "WashYellow")):
        p.prism(m, [(-d, h - .02), (d, h - .02), (0, h + 2.0)], x, x + .12)
    slates(p, -w, w, 0, d, h, 2.0)
    for k in range(3):
        chimney(p, -w + 4.4 * k + (.5 if k == 0 else 0), 0, h + 1.1, h + 3.3, 3 if k else 2, .5)
    chimney(p, w - .5, 0, h + 1.1, h + 3.3, 2, .5)
    p.done()


def m_inn(c):  # its name goes on the board and the hanging sign
    p = Part(c, "House")
    w, d, h = 5.4, 2.8, 5.6
    shell(p, w, d, h, "Limewash", 2.5)
    for x in (-w + .05, w - .05):  # dark timbers at the corners and between the floors
        p.box("TarBoard", x - .16, x + .16, -d - .05, -d + .2, .3, h, .02)
    p.box("TarBoard", -w, w, -d - .06, -d + .1, 2.95, 3.2, .02)
    for i in range(5):
        x = -4.3 + i * 2.15
        sash(p, x, 4.3, -d, .42, .62)
        sash(p, x, 4.3, d, .42, .62, 1)
    for x in (-3.2, 3.2):  # bays below
        p.box("TarBoard", x - 1.25, x + 1.25, -d - .7, -d, .1, .9, .02)
        p.box("TarBoard", x - 1.3, x + 1.3, -d - .78, -d, 2.45, 2.62, .02)
        p.box("Interior", x - 1.1, x + 1.1, -d - .58, -d, .9, 2.45, 0)
        for q in range(6):
            p.box("White", x - 1.15 + q * .46 - .03, x - 1.15 + q * .46 + .03, -d - .66, -d - .58, .9, 2.45, .005)
        p.box("White", x - 1.15, x + 1.15, -d - .66, -d - .58, 1.65, 1.7, .005)
    door(p, 0, -d, .25, .55, mat="TarBoard")
    p.box("TarBoard", -2.6, 2.6, -d - .12, -d, 3.3, 3.62, .02)
    p.tube("Iron", [(w - .6, -d, 3.9), (w - .6, -d - 1.6, 3.9)], .05)
    p.box("BoatBlue", w - .66, w - .54, -d - 1.55, -d - .35, 2.75, 3.75, .02)
    chimney(p, -w + .6, 0, h + 1.2, h + 4.0, 4, .6)
    chimney(p, w - .6, 0, h + 1.2, h + 4.0, 3, .55)
    for x in (-1.5, 1.35):  # a bench each side of the door
        p.box("Wood", x - .55, x + .55, -d - 1.35, -d - .95, .5, .58, .01)
        for q in (-.45, .45):
            p.box("Wood", x + q - .05, x + q + .05, -d - 1.3, -d - 1.0, 0, .5, .01)
    p.done()


def m_shop(c):  # lettering on the fascia, striped blind over the window
    p = Part(c, "House")
    w, d, h = 3.3, 2.5, 5.5
    shell(p, w, d, h, "Brick", 2.2)
    p.box("BoatBlue", -w - .02, w + .02, -d - .16, -d, .1, 2.95, .02)
    p.box("BoatBlue", -w - .1, w + .1, -d - .3, -d, 2.85, 3.5, .03)
    for x in (-1.75, 1.75):
        p.box("Interior", x - 1.15, x + 1.15, -d - .2, -d, .75, 2.55, 0)
        for q in (-1.15, 0, 1.15):
            p.box("White", x + q - .04, x + q + .04, -d - .26, -d - .18, .75, 2.55, .005)
        for k in range(5):  # loaves and tins
            p.ball("Straw" if x < 0 else "Terracotta", (x - .8 + k * .4, -d - .24, .85), .13, (1.2, .6, .8), 1)
    door(p, 0, -d - .16, .2, .42, 2.2, mat="White")
    for i in range(12):
        x0 = -3.2 + i * 6.4 / 12
        p.prism("White" if i % 2 else "BoatBlue", [(-d - .2, 2.9), (-d - 1.5, 2.35), (-d - 1.5, 2.15), (-d - .2, 2.82)], x0, x0 + 6.4 / 12)
    for x in (-2.0, 0, 2.0):
        sash(p, x, 4.45, -d, .4, .58)
        sash(p, x, 4.45, d, .4, .58, 1)
    chimney(p, w - .5, 0, h + 1.1, h + 3.5)
    for x in (-2.7, 2.6):  # boxes of fruit outside
        p.box("Wood", x - .4, x + .4, -d - .95, -d - .4, 0, .5, .02)
        for k in range(8):
            p.ball("FruitOrange" if x < 0 else "Hedge", (x - .28 + (k % 4) * .19, -d - .8 + (k // 4) * .22, .54), .09, sub=1)
    p.done()


def m_net_loft(c):  # tall, tarred and weatherboarded, where the nets are dried
    p = Part(c, "Shed")
    w, d, h = 2.1, 2.0, 7.4
    p.box("Stone", -w - .05, w + .05, -d - .05, d + .05, -2.0, .2, .02)
    p.box("TarBoard", -w, w, -d, d, .1, h, .01)
    for i in range(18):
        z = .25 + i * .4
        for s in (-1, 1):
            p.box("TarBoard", -w - .03, w + .03, s * d - (.05 if s < 0 else 0), s * d + (.05 if s > 0 else 0), z, z + .36, .01, seg=1)
            p.box("TarBoard", s * w - (.05 if s < 0 else 0), s * w + (.05 if s > 0 else 0), -d - .03, d + .03, z, z + .36, .01, seg=1)
    for y in (-d, d - .1):
        p.prism("TarBoard", [(-w, h), (w, h), (0, h + 2.1)], y, y + .1, "y")
    for s in (-1, 1):  # the gable faces the front
        p.prism("RoofGrey", [(0, h + 2.12), (s * (w + .25), h - .25), (s * (w + .25), h - .1), (0, h + 2.28)], -d - .25, d + .25, "y")
    for z, hh in ((.15, 2.2), (3.1, 1.5), (5.6, 1.4)):  # loading doors one above another
        p.box("BarnRed", -.6, .6, -d - .09, -d, z, z + hh, .02)
        p.box("TarBoard", -.02, .02, -d - .11, -d, z, z + hh, .005)
    p.box("Wood", -.1, .1, -d - 1.3, -d, h + 1.1, h + 1.3, .02)
    p.tube("Rope", [(0, -d - 1.15, h + 1.1), (0, -d - 1.15, 1.2)], .02, 5)
    for s in (-1, 1):
        p.tube("Rope", [(s * 1.4, -d - .1, 6.9), (s * 1.1, -d - .25, 5.0), (s * 1.3, -d - .16, 3.2)], .16, 7)
    p.done()


def m_lighthouse(c):
    p = Part(c, "Tower")
    p.lathe("Stone", (0, 0, 0), [(3.2, -2.5), (3.2, .5), (2.9, .6), (0, .6)], "z", 32)
    p.lathe("Limewash", (0, 0, .6), [(2.0, 0), (1.72, 4.0), (1.5, 8.0), (1.38, 11.2)], "z", 36)
    p.lathe("BoatBlue", (0, 0, .6), [(1.735, 4.0), (1.57, 6.9), (1.0, 6.9)], "z", 36)
    p.lathe("Flag", (0, 0, 11.8), [(1.38, 0), (2.0, .35), (2.05, .55), (0, .55)], "z", 32)
    for i in range(16):
        a = TAU * i / 16
        p.tube("IronPaint", [(1.95 * math.cos(a), 1.95 * math.sin(a), 12.3), (1.95 * math.cos(a), 1.95 * math.sin(a), 13.3)], .03, 6)
    for z in (12.8, 13.3):
        p.tube("IronPaint", [(1.95 * math.cos(TAU * i / 32), 1.95 * math.sin(TAU * i / 32), z) for i in range(33)], .035, 6)
    p.lathe("Limewash", (0, 0, 12.35), [(1.15, 0), (1.15, .7), (0, .7)], "z", 24)
    p.lathe("Lamp", (0, 0, 13.05), [(.45, 0), (.6, .6), (.45, 1.25), (0, 1.25)], "z", 20)
    for i in range(10):
        a = TAU * i / 10
        p.tube("IronPaint", [(1.08 * math.cos(a), 1.08 * math.sin(a), 13.0), (1.08 * math.cos(a), 1.08 * math.sin(a), 14.6)], .035, 6)
    p.lathe("BoatBlue", (0, 0, 14.55), [(1.3, 0), (1.25, .12), (.75, .75), (.18, 1.1), (.16, 1.3), (.24, 1.42), (0, 1.55)], "z", 24)
    p.tube("Iron", [(0, 0, 16.0), (0, 0, 17.0)], .03, 6)
    door(p, 0, -1.98, .6, .42, 1.9, mat="BoatBlue")
    for z, r, a in ((4.0, 1.78, -.1), (8.6, 1.52, .25), (10.6, 1.45, -.2)):
        p.box("Interior", a - .2, a + .2, -r, -r + .25, z, z + .65, .01)
    # the keeper's cottage against its foot
    p.box("Stone", 2.0, 6.5, -1.7, 1.7, -2.5, .3, .02)
    p.box("Limewash", 2.0, 6.4, -1.6, 1.6, .2, 2.6, .02)
    p.prism("Limewash", [(-1.6, 2.58), (1.6, 2.58), (0, 4.0)], 6.28, 6.4)
    slates(p, 2.0, 6.4, 0, 1.6, 2.6, 1.4)
    door(p, 4.2, -1.6, .25, .4, 1.9, mat="BoatBlue")
    sash(p, 3.1, 1.45, -1.6, .36, .5)
    sash(p, 5.5, 1.45, -1.6, .36, .5)
    chimney(p, 5.9, 0, 3.4, 5.1, 2, .4)
    p.done()


def m_mill(c):  # a watermill beside the track; the wheel is separate and turns behind it
    p = Part(c, "Mill")
    w = 5.2
    p.box("Stone", -w, w, .1, 6.2, -4.5, .25, .03)
    p.box("Flag", -w, w, 0, 1.7, .8, 1.36, .03)  # the loading dock
    p.box("Stone", -w + .05, w - .05, .08, 1.7, -2.5, .8, .02)
    p.box("StoneWall", -w + .2, w - .2, 1.6, 6.1, .2, 8.2, .02)
    for x in (-w + .2, w - .32):
        p.prism("StoneWall", [(1.6, 8.18), (6.1, 8.18), (3.85, 10.5)], x, x + .12)
    slates(p, -w + .2, w - .2, 3.85, 2.25, 8.2, 2.3)
    for z in (4.4, 6.9):
        for x in (-3.6, -1.7, 1.7, 3.6):
            sash(p, x, z, 1.6, .36, .5, arch_top=False)
            sash(p, x, z, 6.1, .36, .5, 1, False)
    p.box("BarnRed", -.85, .85, 1.5, 1.62, 1.36, 3.5, .03)
    p.box("BarnRed", -.6, .6, 1.5, 1.62, 5.9, 7.4, .03)
    p.box("TarBoard", -1.1, 1.1, .1, 1.7, 8.0, 9.2, .03)  # the hoist, hung out over the dock
    p.prism("Slate", [(-1.25, 9.15), (1.25, 9.15), (0, 10.1)], 0, 3.0, "y")
    p.tube("Rope", [(0, .5, 8.0), (0, .5, 2.6)], .025, 5)
    for i in range(5):
        p.ball("Sack", (-3.6 + (i % 3) * .55, 1.1 + (i // 3) * .1, 1.66 + (i // 3) * .5), .32, (1, .75, 1.15), 2, .04, i)
    p.cyl("Stone", (-4.3, 5.3, 9.2), .5, 4.0, seg=16)
    p.cyl("Terracotta", (-4.3, 5.3, 11.4), .3, .5, seg=14)
    p.done()


def m_mill_wheel(c):  # turns about the origin, its axle along Y
    p = Part(c, "Wheel")
    R = 3.2
    for y in (-.75, .75):
        for r in (R, R - .55):
            p.tube("Sleeper", [(r * math.cos(TAU * i / 32), y, r * math.sin(TAU * i / 32)) for i in range(33)], .1, 6)
    for i in range(8):
        a = TAU * i / 8
        for y in (-.75, .75):
            p.tube("Sleeper", [(0, y, 0), (R * math.cos(a), y, R * math.sin(a))], .09, 6)
    for i in range(24):
        a = TAU * i / 24
        p.box("WoodGrey", R * math.cos(a) * .92 - .33, R * math.cos(a) * .92 + .33, -.75, .75, R * math.sin(a) * .92 - .04, R * math.sin(a) * .92 + .04, .01, Matrix.Rotation(-a, 3, "Y"))
    p.cyl("Iron", (0, 0, 0), .2, 2.2, "y", seg=14)
    p.done()


def m_fish_market(c):  # open-fronted towards the track, with its dock; the back faces the town
    p = Part(c, "Shed")
    w = 6.4
    p.box("Stone", -w, w, .02, 6.0, -2.0, 1.3, .03)
    p.box("Flag", -w - .05, w + .05, 0, 6.05, 1.24, 1.36, .02)
    p.box("TarBoard", -w + .1, w - .1, 5.7, 5.9, 1.3, 4.9, .02)
    for x in (-w + .1, w - .25):
        p.box("TarBoard", x, x + .15, 2.0, 5.9, 1.3, 4.9, .02)
    for i in range(6):
        p.box("Wood", -w + .1 + i * 2.5 - .1, -w + .1 + i * 2.5 + .1, 1.9, 2.1, 1.3, 4.9, .02)
    for x in (-w + .1, w - .22):
        p.prism("TarBoard", [(1.0, 4.85), (5.9, 4.85), (3.45, 6.5)], x, x + .12)
    slates(p, -w + .1, w - .1, 3.45, 2.5, 4.9, 1.6)
    for x in (-4.6, -2.3, 2.3, 4.6):  # the landward side
        sash(p, x, 3.5, 5.9, .42, .55, 1, False)
    door(p, 0, 5.9, .1, .8, 3.0, 1, "BoatBlue")
    p.box("BoatBlue", -3.4, 3.4, 5.9, 6.02, 4.15, 4.75, .02)
    r = random.Random(5)
    for i in range(9):  # boxes of fish, in ice
        x, y = -5.2 + (i % 5) * 1.1, 2.9 + (i // 5) * 1.0
        p.box("Wood", x - .42, x + .42, y - .3, y + .3, 1.36, 1.68, .015)
        p.box("Porcelain", x - .38, x + .38, y - .26, y + .26, 1.6, 1.71, .03)
        for k in range(4):
            p.ball("FishSilver", (x - .25 + k * .17, y + r.uniform(-.06, .06), 1.73), .15, (.4, 1.4, .35), 1)
    p.done()


def m_quay_wall(c):  # eight centimetres of harbour wall; the water is towards -Y and the top is at z = 0
    p = Part(c, "Wall")
    p.box("Stone", -4, 4, 0, 2.2, -5.5, -.24, .02)
    for i in range(5):
        p.box("Flag", -4 + i * 1.6 + .01, -4 + (i + 1) * 1.6 - .01, -.12, 1.15, -.26, .04, .03)
    for x in (-3.2, 0, 3.2):  # timber fenders
        p.box("Sleeper", x - .16, x + .16, -.24, .02, -3.6, -.3, .03)
    p.lathe("Iron", (1.6, .6, .04), [(.3, 0), (.2, .1), (.17, .5), (.3, .6), (.28, .74), (0, .8)], "z", 16)
    for x in (-1.85, -1.35):
        p.tube("Iron", [(x, -.1, -3.5), (x, -.1, -.05), (x, .25, .1)], .035, 6)
    for i in range(9):
        p.tube("Iron", [(-1.85, -.1, -3.3 + i * .36), (-1.35, -.1, -3.3 + i * .36)], .025, 6)
    p.done()


def m_pier(c):
    """An old stone pier, curved to shelter the boats, after the one at Mousehole: a broad paved top, a parapet on the side towards
    the sea, sloping walls, steps down to the sand on the sheltered side (+Y), and a blunt end with a light. The top is at z = 0."""
    p = Part(c, "Pier")
    R, E = 50.0, .4
    low = -6.4

    def at(a, off, z=0.0):  # a along the curve, off towards its middle
        return ((R - off) * math.sin(a), R * math.cos(E) - (R - off) * math.cos(a), z)

    def sweep(mat, a0, a1, section, n=40, sharp=38):
        t = bmesh.new()
        rings = [[t.verts.new(at(a0 + (a1 - a0) * i / n, o, z)) for o, z in section] for i in range(n + 1)]
        k = len(section)
        for q, r in zip(rings, rings[1:]):
            for i in range(k):
                t.faces.new((q[i], q[(i + 1) % k], r[(i + 1) % k], r[i]))
        t.faces.new(rings[0]), t.faces.new(rings[-1])
        p.take(t, mat, True, True, sharp)

    sweep("Stone", -E - .06, E, [(-3.0, low), (3.0, low), (2.3, -.3), (-2.3, -.3)])
    # coping: long stones, each a little different, and setts between them
    r = random.Random(4)
    for s in (-1, 1):
        a = -E - .06
        while a < E - .004:
            b = min(a + r.uniform(1.3, 1.9) / R, E)
            h = r.uniform(-.015, .02)
            lo, hi = sorted((s * 1.45, s * 2.42))
            sweep("Flag", a + .0006, b - .0006, [(lo, -.36), (hi, -.36), (hi, -.03 + h), (hi - .04, h), (lo + .04, h), (lo, -.03 + h)], 3)
            a = b
    a = -E - .06
    row = 0
    while a < E - .004:
        b = min(a + .72 / R, E)
        cuts = [-1.44, -.72, 0, .72, 1.44] if row % 2 else [-1.44, -1.08, -.36, .36, 1.08, 1.44]
        for lo, hi in zip(cuts, cuts[1:]):
            h = r.uniform(-.06, -.03)
            sweep("Flag", a + .0006, b - .0006, [(lo + .02, -.3), (hi - .02, -.3), (hi - .02, h), (lo + .02, h)], 1)
        a, row = b, row + 1
    sweep("Stone", -E - .06, E - .05, [(-2.3, -.05), (-1.72, -.05), (-1.76, 1.15), (-2.26, 1.15)])  # the parapet
    a = -E - .06
    while a < E - .054:
        b = min(a + 1.5 / R, E - .05)
        sweep("Flag", a + .0005, b - .0005, [(-2.36, 1.14), (-1.66, 1.14), (-1.66, 1.24), (-1.9, 1.3), (-2.12, 1.3), (-2.36, 1.24)], 3)
        a = b
    # the end: a blunt round head, a step higher, with its light
    e = at(E, 0)
    p.lathe("Stone", (e[0], e[1], 0), [(0, low), (4.0, low), (3.15, -.2), (3.15, -.02), (0, -.02)], "z", 40, 30)
    for k in range(16):
        t0, t1 = TAU * k / 16 + .006, TAU * (k + 1) / 16 - .006
        ring = [(e[0] + q * math.cos(t), e[1] + q * math.sin(t)) for q, ts in ((3.27, (t0, (t0 + t1) / 2, t1)), (2.3, (t1, (t0 + t1) / 2, t0))) for t in ts]
        p.prism("Flag", ring, -.3, .05, "z", .02)
    p.lathe("Flag", (e[0], e[1], 0), [(0, -.1), (2.28, -.1), (2.28, .03), (0, .03)], "z", 32)
    p.lathe("White", (e[0], e[1], .03), [(.62, 0), (.62, .2), (.5, .25), (.4, 2.5), (.56, 2.58), (.56, 2.68), (0, 2.68)], "z", 24, 40)
    p.cyl("Lamp", (e[0], e[1], 2.95), .2, .5, seg=16)
    for k in range(6):
        x, y = e[0] + .25 * math.cos(TAU * k / 6), e[1] + .25 * math.sin(TAU * k / 6)
        p.tube("Iron", [(x, y, 2.66), (x, y, 3.24)], .018, 5)
    p.lathe("Iron", (e[0], e[1], 3.2), [(.34, 0), (.34, .05), (.1, .25), (.05, .4), (0, .42)], "z", 16)
    # steps down the sheltered side, cut in solid stone
    a0, n = -.2, 16
    for k in range(n):
        a = a0 + k * .42 / R
        z = -.05 - (k + 1) * .33
        sweep("Flag", a, a + .425 / R, [(2.2, low), (3.75, low), (3.75, z), (2.2, z)], 1)
    # bollards, mooring rings and ladders
    for a in (-.3, -.05, .12, .28):
        x, y, _ = at(a, 1.9)
        p.lathe("Iron", (x, y, .0), [(.3, 0), (.3, .05), (.2, .1), (.17, .5), (.3, .6), (.28, .74), (0, .8)], "z", 16)
    for a in (.04, .2, .33):
        x, y, _ = at(a, 2.42, -1.1)
        p.tube("Iron", [(x + .14 * math.cos(t), y + .05, -1.25 + .14 * math.sin(t)) for t in span(0, TAU, TAU / 14)], .025, 5)
    for a in (.0, .25):
        for d in (-.2, .2):
            p.tube("Iron", [at(a + d / R, 1.9, .03), at(a + d / R, 2.1, .5), at(a + d / R, 2.55, .45), at(a + d / R, 2.55, -.3), at(a + d / R, 3.05, -5.6)], .035, 6)
        for k in range(15):
            z = -.3 - k * .36
            o = 2.55 + (-.3 - z) * .5 / 5.3
            p.tube("Iron", [at(a - .2 / R, o, z), at(a + .2 / R, o, z)], .025, 5)
    p.done()


def hull(p, mat, L, B, low, high, sheer=.8, deep=.5, rake=.6, full=2.4, deckmat="Wood", rim="White"):
    """A boat's hull, its bow towards +X. Returns the height of the deck at t, -1 at the stern to 1 at the bow."""
    N, K = 28, 7

    def beam(t):
        return max(B * ((1 - t ** full) ** .75 if t > 0 else (1 - .42 * abs(t) ** 3)), .012)

    def top(t):
        return high + sheer * t * t * (1.3 if t > 0 else .55)

    def at(t, y, z):
        f = (z - low) / (top(t) - low)
        return Vector((t * L + rake * f * max(t, 0) ** 3, y, z))

    t = bmesh.new()
    rings = []
    for i in range(N + 1):
        q = -1 + 2 * i / N
        b, z1 = beam(q), top(q)
        side = [(b * math.sin(k / K * PI / 2) ** .55, low + (z1 - low) * (k / K) ** 1.7) for k in range(1, K + 1)]
        inner = [(b * .93 if b > .05 else b * .5, z1), (b * .93 if b > .05 else b * .5, z1 - deep)]
        half = side + inner
        rings.append([t.verts.new(at(q, y, z)) for y, z in [(0, low)] + half] + [t.verts.new(at(q, -y, z)) for y, z in half[::-1]])
    n = len(rings[0])
    for a, b in zip(rings, rings[1:]):
        for i in range(n):
            t.faces.new((a[i], a[(i + 1) % n], b[(i + 1) % n], b[i]))
    t.faces.new(rings[0]), t.faces.new(rings[-1])
    p.take(t, mat, True, True, 45)
    t = bmesh.new()
    deck = [[t.verts.new(at(-1 + 2 * i / N, s * beam(-1 + 2 * i / N) * .94, top(-1 + 2 * i / N) - deep + .012)) for s in (1, -1)] for i in range(N + 1)]
    for a, b in zip(deck, deck[1:]):
        t.faces.new((a[0], a[1], b[1], b[0]))
    p.take(t, deckmat, False, False)
    for s in (-1, 1):
        p.tube(rim, [at(-1 + 2 * i / N, s * beam(-1 + 2 * i / N), top(-1 + 2 * i / N)) for i in range(N + 1)], .06, 6)
    return lambda q: top(q) - deep


def m_fishing_boat(c):  # floats on z = 0
    p = Part(c, "Boat")
    deck = hull(p, "BoatBlue", 6.3, 1.85, -.9, 1.15, .95, .5, .9)
    z = deck(-.45)
    p.box("White", -4.2, -1.9, -.95, .95, z, z + 2.1, .05)
    p.box("BoatBlue", -4.4, -1.65, -1.1, 1.1, z + 2.1, z + 2.25, .04)
    for y in (-.5, .5):
        p.box("Interior", -1.93, -1.86, y - .32, y + .32, z + 1.15, z + 1.8, .01)
    for s in (-1, 1):
        for x in (-3.5, -2.6):
            p.box("Interior", x - .28, x + .28, s * .96 - .02, s * .96 + .02, z + 1.15, z + 1.8, .01)
    p.cyl("Black", (-3.9, 0, z + 2.8), .17, 1.2, seg=14)
    p.tube("Wood", [(1.4, 0, z), (1.3, 0, 6.4)], .09, 8)
    p.tube("Wood", [(1.35, 0, 2.2), (-1.3, 0, 4.1)], .07, 8)
    p.tube("Wood", [(-4.9, 0, deck(-.8)), (-5.0, 0, 3.9)], .07, 8)
    for q in ((6.9, 0, 2.45), (-.2, 1.7, 1.15), (-.2, -1.7, 1.15), (-4.95, 0, 3.8)):
        p.tube("Rope", [(1.3, 0, 6.2), q], .018, 4)
    p.cyl("Iron", (.0, 0, z + .35), .22, 1.5, "y", seg=14)  # the winch
    for y in (-.75, .75):
        p.cyl("Iron", (.0, y, z + .35), .42, .08, "y", seg=16)
    r = random.Random(2)
    for i in range(16):  # a heap of net
        p.ball("Net", (3.1 + r.gauss(0, .42), r.gauss(0, .38), deck(.5) + .12 + r.uniform(0, .25)), .26, (1, 1, .7), 1, .22, i)
    for i in range(3):
        p.ball("FloatOrange", (2.5 + i * .45, .55, deck(.5) + .45), .15, sub=2)
        p.box("Wood", -.9 - i * .05, -.3 - i * .05, .55 + i * .02, 1.15, z + i * .24, z + .22 + i * .24, .015)
    for x in (-3, -.8, 1.4, 3.3):  # old tyres for fenders
        for s in (-1, 1):
            p.tube("Rubber", [(x + .3 * math.cos(TAU * k / 12), s * 1.88, .55 + .3 * math.sin(TAU * k / 12)) for k in range(13)], .09, 6)
    p.done()


def m_puffer(c):  # a small steam coaster
    p = Part(c, "Ship")
    deck = hull(p, "Black", 11.0, 2.95, -2.0, 1.7, 1.1, .6, .8, 3.4)
    z = deck(0)
    p.box("Iron", -2.6, 5.6, -1.75, 1.75, z, z + .6, .04)  # the hold, open
    p.box("Groove", -2.4, 5.4, -1.55, 1.55, z + .3, z + .615, 0)
    for i in range(9):
        x = -2.0 + (i % 5) * 1.3
        y = -.75 if i < 5 else .7
        p.box("Wood", x - .48, x + .48, y - .55, y + .55, z + .5, z + 1.1, .03)
    z = deck(-.6)
    p.box("BarnRed", -8.6, -4.4, -1.6, 1.6, z, z + 1.5, .05)
    p.box("White", -7.0, -5.0, -1.3, 1.3, z + 1.5, z + 3.3, .05)
    p.box("RoofGrey", -7.2, -4.75, -1.5, 1.5, z + 3.3, z + 3.42, .03)
    for y in (-.8, 0, .8):
        p.box("Interior", -5.02, -4.95, y - .3, y + .3, z + 2.3, z + 2.95, .01)
    for s in (-1, 1):
        for x in (-6.5, -5.6):
            p.box("Interior", x - .28, x + .28, s * 1.31 - .02, s * 1.31 + .02, z + 2.3, z + 2.95, .01)
        for x in (-8.0, -7.2, -5.4, -4.8):
            p.cyl("Brass", (x, s * 1.61, z + .85), .17, .05, "y", seg=14)
            p.cyl("Interior", (x, s * 1.62, z + .85), .12, .06, "y", seg=14)
    p.lathe("BarnRed", (-7.7, 0, z + 1.5), [(.52, 0), (.5, 2.6), (.5, 2.6)], "z", 20)
    p.lathe("Black", (-7.7, 0, z + 4.0), [(.505, 0), (.52, .7), (.42, .7), (.4, .2), (0, .2)], "z", 20)
    p.tube("Wood", [(6.6, 0, deck(.6)), (6.6, 0, 9.0)], .14, 10)
    p.tube("Wood", [(6.4, 0, 2.9), (-.6, 0, 6.3)], .1, 8)
    for q in ((11.4, 0, 3.1), (5.2, 2.8, 1.9), (5.2, -2.8, 1.9), (-.5, 0, 6.3), (-6.0, 0, 5.4)):
        p.tube("Rope", [(6.6, 0, 8.8), q], .022, 4)
    p.cyl("Iron", (7.9, 0, deck(.7) + .45), .3, 1.7, "y", seg=14)
    for x in (-10.2, -9.4):
        p.tube("White", [(x, -1.7, 1.7), (x, -1.7, 2.6)], .03, 5), p.tube("White", [(x, 1.7, 1.7), (x, 1.7, 2.6)], .03, 5)
    p.tube("White", [(-8.8, -1.9, 2.55), (-10.2, -1.65, 2.65), (-10.9, 0, 2.7), (-10.2, 1.65, 2.65), (-8.8, 1.9, 2.55)], .035, 6)
    p.done()


def m_rowing_boat(c):
    p = Part(c, "Boat")
    deck = hull(p, "Limewash", 2.1, .74, -.22, .42, .22, .42, .2, 2.2, rim="BoatBlue")
    for x in (-1.2, -.1, .95):
        p.box("Wood", x - .14, x + .14, -.6, .6, .2, .25, .01)
    for s in (-1, 1):
        p.tube("Wood", [(-1.5, s * .22, .3), (1.2, s * .3, .34)], .03, 6)
    p.done()


def m_buoy(c):
    p = Part(c, "Buoy")
    p.lathe("FloatOrange", (0, 0, -.5), [(0, 0), (.5, .1), (.62, .5), (.55, .85), (.2, 1.05), (.14, 1.1)], "z", 20)
    for a in range(3):
        q = TAU * a / 3
        p.tube("Iron", [(.35 * math.cos(q), .35 * math.sin(q), .45), (.08 * math.cos(q), .08 * math.sin(q), 1.6)], .035, 6)
    p.ball("Lamp", (0, 0, 1.68), .12)
    p.done()


def m_serpent(c):  # rises out of the water; its length hangs below the origin
    p = Part(c, "Neck")
    pts = [Vector(q) for q in ((.3, 0, -5.0), (.25, 0, -2.5), (.1, 0, 0), (-.25, 0, 1.5), (-.32, 0, 2.9), (-.05, 0, 4.0), (.5, 0, 4.62), (1.15, 0, 4.66), (1.75, 0, 4.42), (2.15, 0, 4.24))]
    rad = (.85, .78, .62, .48, .38, .32, .33, .36, .24, .07)
    t = bmesh.new()
    rings, line = [], []
    n = len(pts)
    for i in range(n - 1):  # a smooth curve through the points, swelling and narrowing as it goes
        q = [pts[max(i - 1, 0)], pts[i], pts[i + 1], pts[min(i + 2, n - 1)]]
        for k in range(8 if i < n - 2 else 9):
            f = k / 8
            line.append((.5 * (2 * q[1] + (q[2] - q[0]) * f + (2 * q[0] - 5 * q[1] + 4 * q[2] - q[3]) * f * f + (3 * q[1] - q[0] - 3 * q[2] + q[3]) * f ** 3), rad[i] + (rad[i + 1] - rad[i]) * f * f * (3 - 2 * f)))
    for i, (o, r) in enumerate(line):
        d = (line[min(i + 1, len(line) - 1)][0] - line[max(i - 1, 0)][0]).normalized()
        u = Vector((0, 1, 0))
        w = d.cross(u)
        flat = .78 if i > len(line) - 22 else 1
        rings.append([t.verts.new(o + (u * math.cos(TAU * k / 20) + w * math.sin(TAU * k / 20) * flat) * r * (1 + .03 * math.sin(i * 1.9))) for k in range(20)])
    for a, b in zip(rings, rings[1:]):
        for k in range(20):
            t.faces.new((a[k], a[(k + 1) % 20], b[(k + 1) % 20], b[k]))
    t.faces.new(rings[0]), t.faces.new(rings[-1])
    p.take(t, "SeaGreen", True, True, 80)
    for s in (-1, 1):  # heavy brows and small dark eyes
        p.ball("SeaGreen", (1.12, s * .2, 4.88), .13, (1.5, .8, .7), 2)
        p.ball("Black", (1.22, s * .285, 4.82), .05, sub=2)
        p.ball("Black", (2.0, s * .08, 4.36), .025, sub=1)
    for i, (x, h) in enumerate(((-2.2, .55), (-4.1, .38), (-5.7, .2))):  # the back, showing here and there behind
        p.ball("SeaGreen", (x, .15 * (-1) ** i, -.25), .8, (1.25, .5, h + .35), 3)
    p.done()


def m_harbour_crane(c):  # the part that stands still; the jib goes on top, 3.1 up
    p = Part(c, "Base")
    p.box("Stone", -1.8, 1.8, -1.8, 1.8, -1.5, .5, .05)
    p.lathe("IronPaint", (0, 0, .5), [(1.35, 0), (1.35, .15), (.75, .4), (.6, 2.0), (.95, 2.45), (.95, 2.6), (0, 2.6)], "z", 24)
    for i in range(8):
        a = TAU * i / 8
        p.cyl("Iron", (1.18 * math.cos(a), 1.18 * math.sin(a), .7), .08, .12, seg=6)
    p.done()


def m_crane_jib(c):  # turns about Z; the rope hangs from x = 8.2, z = 6.6
    p = Part(c, "Jib")
    p.box("Iron", -2.5, 1.4, -.95, .95, 0, .28, .03)
    p.box("BarnRed", -2.3, .2, -.85, .85, .28, 2.3, .03)
    p.prism("RoofGrey", [(-1.0, 2.28), (1.0, 2.28), (0, 2.75)], -2.45, .35)
    for s in (-1, 1):
        p.box("Interior", -1.5, -.6, s * .86 - .02, s * .86 + .02, 1.2, 1.9, .01)
        p.tube("IronPaint", [(.9, s * .5, .3), (8.2, s * .14, 6.7)], .1, 8)
        for k in range(7):
            f, g = k / 7, (k + .9) / 7
            p.tube("IronPaint", [(.9 + 7.3 * f, s * (.5 - .36 * f), .3 + 6.4 * f), (.9 + 7.3 * g, -s * (.5 - .36 * g), .3 + 6.4 * g)], .045, 6)
        p.tube("Iron", [(-2.0, s * .5, 2.3), (-1.0, s * .3, 4.3), (8.1, s * .1, 6.7)], .035, 6)
        p.tube("IronPaint", [(0, s * .5, 2.3), (-1.0, s * .3, 4.3)], .07, 6)
    p.cyl("Iron", (8.2, 0, 6.62), .32, .2, "y", seg=18)
    p.cyl("Iron", (-1.0, 0, 4.3), .1, .8, "y", seg=10)
    p.cyl("Iron", (.75, 0, .75), .36, 1.0, "y", seg=16)
    p.cyl("Black", (-1.9, 0, 3.0), .16, 1.1, seg=12)
    p.done()


def crate(p, x, y, z, s=.5, turn=0.0):
    r = Matrix.Rotation(turn, 3, "Z")
    p.box("Wood", x - s + .04, x + s - .04, y - s + .04, y + s - .04, z + .03, z + 2 * s - .03, .01, r)
    for a in (-1, 1):
        for b in (-1, 1):
            q = r @ Vector((a * (s - .06), b * (s - .06), 0))
            p.box("WoodGrey", x + q.x - .07, x + q.x + .07, y + q.y - .07, y + q.y + .07, z, z + 2 * s, .01, r)
        for lo in (0, 2 * s - .13):
            q = r @ Vector((0, a * (s - .03), 0))
            p.box("WoodGrey", x + q.x - s, x + q.x + s, y + q.y - .04, y + q.y + .04, z + lo, z + lo + .13, .01, r)
            q = r @ Vector((a * (s - .03), 0, 0))
            p.box("WoodGrey", x + q.x - .04, x + q.x + .04, y + q.y - s, y + q.y + s, z + lo, z + lo + .13, .01, r)


def m_crate(c):  # hangs from its top, at the origin
    p = Part(c, "Crate")
    crate(p, 0, 0, -1.5, .5)
    for a in (-1, 1):
        for b in (-1, 1):
            p.tube("Rope", [(0, 0, 0), (a * .46, b * .46, -.5)], .02, 4)
    p.done()


def m_crates(c):
    p = Part(c, "Crates")
    for x, y, z, s, t in ((-.75, 0, 0, .5, .08), (.45, .1, 0, .55, -.15), (-.2, -.02, 1.05, .42, .3), (1.45, -.25, 0, .36, .5)):
        crate(p, x, y, z, s, t)
    p.done()


def barrel(p, x, y, z, lying=False):
    prof = [(0, -.5), (.27, -.5), (.34, -.2), (.35, 0), (.34, .2), (.27, .5), (0, .5)]
    p.lathe("Wood", (x, y, z + (.34 if lying else .5)), prof, "x" if lying else "z", 18, 50)
    for q, r in ((-.4, .305), (-.18, .345), (.18, .345), (.4, .305)):
        p.lathe("Iron", (x, y, z + (.34 if lying else .5)) if not lying else (x + q, y, z + .34), [(r, q - .03), (r + .012, q - .03), (r + .012, q + .03), (r, q + .03)] if not lying else [(r, -.03), (r + .012, -.03), (r + .012, .03), (r, .03)], "x" if lying else "z", 18)


def m_barrels(c):
    p = Part(c, "Barrels")
    barrel(p, -.5, .1, 0), barrel(p, .25, .25, 0), barrel(p, -.1, .2, 1.0), barrel(p, 1.25, -.1, 0, True)
    p.done()


def m_lobster_pots(c):
    p = Part(c, "Pots")
    for x, y, z in ((-.8, 0, 0), (0, .05, 0), (.8, -.04, 0), (-.4, .03, .48), (.42, 0, .48)):
        p.box("Wood", x - .34, x + .34, y - .5, y + .5, z, z + .05, .01)
        for q in (-.46, 0, .46):
            p.tube("Wood", [(x + .32 * math.cos(a), y + q, z + .05 + .4 * math.sin(a)) for a in span(0, PI, PI / 8)], .025, 5)
        for a in span(0, PI, PI / 6):
            p.tube("Net", [(x + .31 * math.cos(a), y - .46, z + .05 + .39 * math.sin(a)), (x + .31 * math.cos(a), y + .46, z + .05 + .39 * math.sin(a))], .018, 4)
    for i in range(4):
        p.ball("FloatOrange", (1.45 + .1 * (i % 2), -.3 + i * .2, .13), .13)
    p.tube("Rope", [(1.9 + .3 * math.cos(a), .2 + .3 * math.sin(a), .05 + a * .012) for a in span(0, TAU * 3, .5)], .045, 5)
    p.done()


def m_bicycle(c):  # on its stand, facing +X
    p = Part(c, "Bicycle")
    for x in (-.62, .62):
        p.tube("Rubber", [(x + .38 * math.cos(TAU * k / 24), 0, .4 + .38 * math.sin(TAU * k / 24)) for k in range(25)], .024, 6)
        for k in range(7):
            a = PI * k / 7
            p.tube("Steel", [(x + .37 * math.cos(a), 0, .4 + .37 * math.sin(a)), (x - .37 * math.cos(a), 0, .4 - .37 * math.sin(a))], .006, 3)
    f = "BoatBlue"
    for a, b in (((-.62, .4), (-.12, .38)), ((-.12, .38), (-.28, .98)), ((-.28, .98), (-.62, .4)), ((-.12, .38), (.44, .92)), ((-.24, .9), (.42, 1.0)), ((.62, .4), (.4, 1.12))):
        p.tube(f, [(a[0], 0, a[1]), (b[0], 0, b[1])], .027, 7)
    p.box("Leather", -.42, -.16, -.07, .07, 1.0, 1.06, .02)
    p.tube("Steel", [(.28, -.26, 1.14), (.42, -.12, 1.17), (.42, .12, 1.17), (.28, .26, 1.14)], .02, 6)
    p.cyl("Steel", (-.12, .05, .38), .1, .02, "y", seg=14)
    p.box("Wicker", .46, .78, -.18, .18, .92, 1.2, .03)
    for s in (-1, 1):
        p.tube("Iron", [(-.62, s * .03, .4), (-.72, s * .16, .0)], .018, 5)
    p.done()


def m_bench(c):
    p = Part(c, "Bench")
    for i in range(3):
        p.box("Wood", -1.05, 1.05, -.34 + i * .17, -.2 + i * .17, .5, .55, .012)
        p.box("Wood", -1.05, 1.05, .2 + i * .035, .24 + i * .035, .66 + i * .17, .79 + i * .17, .012)
    for x in (-.85, .85):
        p.tube("IronPaint", [(x, -.32, 0), (x, -.28, .5), (x, .18, .5), (x, .32, 1.16)], .045, 7)
        p.tube("IronPaint", [(x, .18, .5), (x, .3, 0)], .045, 7)
    p.done()


def m_hoarding(c):  # bills are stuck on by the game
    p = Part(c, "Board")
    for x in (-2.0, 2.0):
        p.box("Wood", x - .09, x + .09, .02, .2, -.6, 3.2, .02)
        p.tube("Wood", [(x, .15, 2.0), (x, 1.2, -.1)], .06, 6)
    p.box("TarBoard", -2.5, 2.5, -.03, .05, .7, 3.1, .02)
    p.box("Wood", -2.6, 2.6, -.09, .09, 3.08, 3.2, .02)
    p.box("Wood", -2.6, 2.6, -.09, .09, .6, .72, .02)
    for x0, x1, m in ((-2.35, -.95, "PaperCream"), (-.8, .8, "BoatBlue"), (.95, 2.35, "WashYellow")):
        p.box(m, x0, x1, -.05, -.02, .85, 2.95, .004)
    p.ball("WashYellow", (0, -.055, 2.25), .36, (1, .06, 1))  # a seaside bill: sun over waves
    for k in range(3):
        p.box("Limewash", -.7, .7, -.06, -.045, 1.25 + k * .2, 1.33 + k * .2, .003)
    p.done()


def m_phone_box(c):
    p = Part(c, "Kiosk")
    p.box("Flag", -.6, .6, -.6, .6, -.5, .1, .02)
    p.box("Interior", -.44, .44, -.44, .44, .3, 2.3, 0)
    for x in (-.47, .47):
        for y in (-.47, .47):
            p.box("PillarRed", x - .07, x + .07, y - .07, y + .07, .1, 2.6, .015)
    p.box("PillarRed", -.52, .52, -.52, .52, .1, .42, .015)
    p.box("PillarRed", -.56, .56, -.56, .56, 2.25, 2.62, .03)
    p.ball("PillarRed", (0, 0, 2.55), .58, (1, 1, .42), 3)
    for k in range(7):
        z = .42 + k * .262
        for s in (-1, 1):
            p.box("PillarRed", -.45, .45, s * .5 - .02, s * .5 + .02, z, z + .03, .004)
            p.box("PillarRed", s * .5 - .02, s * .5 + .02, -.45, .45, z, z + .03, .004)
    for s in (-1, 1):
        for q in (-.2, .2):
            p.box("PillarRed", q - .015, q + .015, s * .5 - .02, s * .5 + .02, .4, 2.3, .003)
            p.box("PillarRed", s * .5 - .02, s * .5 + .02, q - .015, q + .015, .4, 2.3, .003)
    p.box("Porcelain", -.4, .4, -.575, -.55, 2.34, 2.5, .005)
    p.done()


def m_post_box(c):
    p = Part(c, "Pillar")
    p.lathe("Black", (0, 0, -.2), [(.3, 0), (.3, .38), (.26, .4)], "z", 20)
    p.lathe("PillarRed", (0, 0, .18), [(.25, 0), (.25, 1.3), (.3, 1.34), (.31, 1.44), (.22, 1.53), (0, 1.58)], "z", 24)
    p.box("Groove", -.13, .13, -.262, -.2, 1.2, 1.24, .002)
    p.box("PaperCream", -.09, .09, -.258, -.2, .85, 1.05, .002)
    p.done()


def m_weeds(c):  # nettles, docks and dandelions, for the corners nobody sweeps
    p = Part(c, "Weeds")
    r = random.Random(3)
    t = bmesh.new()
    for i in range(130):
        o = Vector((r.gauss(0, .62), r.gauss(0, .28), -.05))
        tip = o + Vector((r.gauss(0, .2), r.gauss(0, .2), r.uniform(.25, .85)))
        w = Vector((r.gauss(0, 1), r.gauss(0, 1), 0)).normalized() * r.uniform(.03, .085)
        mid = o.lerp(tip, .6)
        t.faces.new([t.verts.new(v) for v in (o, mid + w, tip, mid - w)])
    p.take(t, "Leaves", True, False, 180)
    for i in range(9):
        p.ball("FlowerYellow" if i % 3 else "Limewash", (r.gauss(0, .6), r.gauss(0, .3), r.uniform(.3, .6)), .05, sub=1)
    p.done()


def m_churns(c):
    p = Part(c, "Churns")
    for x, y in ((-.5, 0), (.05, .15), (.55, -.05)):
        p.lathe("TankPaint", (x, y, 0), [(.22, 0), (.22, .55), (.13, .75), (.13, .85), (.19, .87), (.19, .93), (0, .95)], "z", 18)
    p.done()


def m_hay_cart(c):
    p = Part(c, "Cart")
    p.box("BarnRed", -1.9, 1.9, -.95, .95, 1.0, 1.15, .02)
    for s in (-1, 1):
        for k in range(3):
            p.box("Wood", -1.9, 1.9, s * (.97 + k * .07) - .03, s * (.97 + k * .07) + .03, 1.2 + k * .22, 1.32 + k * .22, .01)
    for x, r in ((-1.1, .62), (1.2, .5)):
        for s in (-1, 1):
            p.tube("Wood", [(x + r * math.cos(TAU * k / 20), s * 1.02, r + r * math.sin(TAU * k / 20)) for k in range(21)], .05, 6)
            for k in range(5):
                a = PI * k / 5
                p.tube("Wood", [(x + r * math.cos(a), s * 1.02, r + r * math.sin(a)), (x - r * math.cos(a), s * 1.02, r - r * math.sin(a))], .028, 4)
        p.cyl("Iron", (x, 0, r), .05, 2.1, "y", seg=8)
    r = random.Random(8)
    for i in range(34):
        x, y = r.uniform(-1.7, 1.7), r.uniform(-.8, .8)
        p.ball("Straw", (x, y, 1.45 + r.uniform(0, 1.0) * (1 - (x / 2.3) ** 2)), .42, (1.2, 1.1, .8), 1, .28, i)
    for s in (-1, 1):
        p.tube("Wood", [(1.9, s * .4, 1.05), (4.0, s * .4, .15)], .05, 6)
    p.done()


def m_bus(c):  # a country bus, facing +X
    p = Part(c, "Bus")
    p.box("Paint", -3.6, 2.4, -1.08, 1.08, .55, 1.6, .08)
    p.box("PaperCream", -3.6, 2.3, -1.06, 1.06, 1.6, 2.5, .05)
    p.box("PaperCream", -3.65, 2.5, -1.1, 1.1, 2.45, 2.75, .12)
    for s in (-1, 1):
        for i in range(7):
            x = -3.15 + i * .82
            p.box("Interior", x - .33, x + .33, s * 1.07 - .015, s * 1.07 + .015, 1.68, 2.35, .01)
    p.box("Interior", 2.28, 2.33, -.9, .9, 1.7, 2.35, .01)
    p.box("Interior", -3.63, -3.58, -.6, .6, 1.7, 2.35, .01)
    p.box("Paint", 2.3, 3.7, -.6, .6, .6, 1.55, .12)
    p.box("Steel", 3.68, 3.74, -.42, .42, .7, 1.45, .03)
    for s in (-1, 1):
        p.cyl("Lamp", (3.6, s * .78, 1.15), .17, .14, "x", seg=14)
        for x in (-2.3, 2.9):
            road_wheel(p, x, s * .95, .48)
            p.prism("Black", [(x + .68 * math.cos(a), .48 + .62 * math.sin(a)) for a in span(0, PI, PI / 8)], s * .72, s * 1.12, "y")
    p.box("Porcelain", 2.5, 2.54, -.6, .6, 2.5, 2.7, .005)
    p.done()


# --- people with something to do -------------------------------------------

def m_angler(c):  # his box and bucket; he and his rod are put with them
    p = Part(c, "Tackle")
    p.box("Wicker", -.32, .32, -.28, .28, 0, .56, .03)
    p.lathe("Steel", (-.75, -.1, 0), [(.17, 0), (.22, .4), (.2, .4), (.16, .05), (0, .05)], "z", 16)
    p.box("BarnRed", -.72, -.3, .35, .6, 0, .24, .02)
    p.done()


def m_rod(c):  # held at the origin, pointing along +X and up a little
    p = Part(c, "Rod")
    p.tube("Wood", [(-.3, 0, -.12), (1.2, 0, .45), (2.6, 0, .85), (3.9, 0, 1.05)], .022, 6)
    p.cyl("Brass", (.1, .05, .03), .08, .05, "y", seg=12)
    p.done()


def m_fish(c):  # hangs by its mouth from the origin
    p = Part(c, "Fish")
    p.ball("FishSilver", (0, 0, -.42), .2, (.45, 1.0, 2.1), 3)
    p.prism("FishSilver", [(0, -.72), (-.2, -1.05), (0, -.97), (.2, -1.05)], -.02, .02, "x")
    p.prism("FishSilver", [(.1, -.3), (.3, -.45), (.14, -.6)], -.015, .015, "x")
    p.ball("Black", (.08, 0, -.16), .03, sub=1)
    p.done()


def m_boot(c):
    p = Part(c, "Boot")
    p.cyl("Leather", (0, 0, -.35), .13, .5, r2=.15, seg=12)
    p.ball("Leather", (0, -.15, -.6), .14, (.9, 1.9, .75), 2)
    p.box("Black", -.12, .12, -.42, .14, -.74, -.69, .01)
    p.done()


def m_bride(c):
    from people import arm, person
    p = person(c, "Figure", (0, 0, 0), "White", "White", None, skirt="long", arms=False, hair="Straw")
    p.lathe("White", (0, 0, .02), [(0, 0), (.42, 0), (.43, .04), (.34, .3), (.24, .7), (.19, .9)], "z", 24, 60)
    for s in (-1, 1):
        arm(p, "White", (0, s * .185, 1.385), (.3, s * .06, 1.06), 1, "Skin", (.1, s * .27, 1.14))
    for i in range(7):
        p.ball("FlowerPink" if i % 2 else "Limewash", (.36 + .05 * math.cos(i), .07 * math.sin(i * 2.1), 1.12 + .05 * math.cos(i * 1.7)), .055, sub=1)
    p.prism("Porcelain", [(-.13, 1.78), (.0, 1.82), (-.17, 1.6), (-.36, .5), (-.46, .5), (-.24, 1.5)], -.19, .19, "y")
    p.done()


def m_wedding(c):  # an arch of flowers and a carpet; the people are put with them
    p = Part(c, "Arch")
    p.box("CoatRed", -.75, .75, -3.4, .9, .01, .05, .005)
    for y in (.95, 1.25):
        p.tube("Wood", [(1.25 * math.cos(a), y, 1.5 + 1.15 * math.sin(a)) for a in span(0, PI, PI / 14)], .045, 6)
        for s in (-1, 1):
            p.tube("Wood", [(s * 1.25, y, -.3), (s * 1.25, y, 1.5)], .045, 6)
    r = random.Random(6)
    line = [(s * 1.25, .2 + k * .16) for s in (-1, 1) for k in range(8)] + [(1.25 * math.cos(a), 1.5 + 1.15 * math.sin(a)) for a in span(0, PI, PI / 18)]
    for i, (x, z) in enumerate(line):
        p.ball("Hedge", (x, 1.1, z), .19, sub=1, rough=.3, seed=i)
        for k in range(3):
            a = r.uniform(0, TAU)
            p.ball(("Limewash", "FlowerPink", "FlowerYellow")[(i + k) % 3], (x + .15 * math.cos(a), 1.1 - r.uniform(.08, .2), z + .15 * math.sin(a)), .065, sub=1)
    p.done()


def m_groom(c):
    figure(c, "Black", "CoatGrey", "Black", .04)


def m_vicar(c):
    from people import Loft, arm, person
    p = person(c, "Figure", (0, 0, 0), "Black", "Black", None, skirt="long", arms=False, hair="GullGrey")
    Loft(p, "White", [(.5, 0, .235, .255), (.53, 0, .235, .255), (.9, .004, .18, .21), (1.25, .016, .155, .2), (1.38, .008, .132, .2), (1.45, 0, .1, .16)], (0, 0, 0), 1, 16)
    for s in (-1, 1):
        arm(p, "White", (0, s * .185, 1.385), (.28, s * .09, 1.06), 1.1, "Skin", (.1, s * .27, 1.14))
    p.box("Leather", .26, .4, -.14, .14, 1.08, 1.12, .01)
    p.done()


def bird(c, body, back, tips, beak, span, chord, fan, legs="Udder"):
    """Flying along +X. The wings are parts of their own: a broad inner half that rises, and a hand swept back to a point."""
    p = Part(c, "Body")
    flesh(p, [[(-.2, 0, .0, .07, .045, .035), (-.06, 0, 0, .1, .078, .07), (.1, 0, .0, .09, .075, .072), (.2, 0, .03, .05, .046, .046), (.26, 0, .045, .048, .044, .044)]], lambda q: body, .018, 500, soft=1)
    p.cyl(beak, (.335, 0, .035), .017, .08, "x", r2=.006, seg=6)
    p.prism(body, [(-.2, -.045), (-.38, -fan), (-.4, 0), (-.38, fan), (-.2, .045)], -.008, .006, "z")
    for s in (-1, 1):
        p.ball("Black", (.285, s * .038, .06), .008, sub=1)
        p.ball(legs, (-.16, s * .025, -.045), .018, (2.4, .6, .6), 1)
    p.done()
    for s, name in ((-1, "WingR"), (1, "WingL")):
        w = Part(c, name, (.04, s * .05, .03), p.obj)
        k = chord
        rows = [(0, .1 * k, -.13 * k, 0), (.28, .14 * k, -.11 * k, .07), (.48, .17 * k, -.08 * k, .085), (.74, .05 * k, -.11 * k, .05)]
        for mat, part in ((back, rows), (tips, [rows[-1], (.9, -.06 * k, -.15 * k, .02), (1.0, -.15 * k, -.19 * k, 0)])):
            part = [(y * span, a, b, z * span) for y, a, b, z in part]
            wing(w, mat, [(s * y, a, b, z) for y, a, b, z in part], .05, False)
        w.done()


def m_gull(c):  # herring gulls, after "File:00 0521 Möwen.jpg" on Wikimedia Commons
    bird(c, "Limewash", "GullGrey", "Black", "FlowerYellow", .78, 1.15, .1)


def m_pigeon(c):
    bird(c, "SlateBlue", "GullGrey", "CoatGrey", "Black", .5, 1.35, .13)


def m_dove(c):
    bird(c, "White", "White", "White", "Udder", .5, 1.35, .15)


def m_scarecrow(c):
    p = Part(c, "Figure")
    p.box("Wood", -.06, .06, -.06, .06, -.5, 1.9, .01)
    p.box("Wood", -.05, .05, -.95, .95, 1.36, 1.46, .01)
    p.ball("CoatTan", (0, 0, 1.1), .26, (.75, 1.1, 1.6), 2, .05, 3)
    for s in (-1, 1):
        p.tube("CoatTan", [(0, s * .1, 1.4), (0, s * .5, 1.38), (0, s * .82, 1.34)], .11, 8)
        for k in range(5):
            p.tube("Straw", [(0, s * .8, 1.36), (.08 * (k - 2), s * (1.02 + .02 * k), 1.28 + .05 * (k % 3))], .018, 4)
        p.tube("CoatGrey", [(0, s * .1, .85), (.03, s * .13, .35)], .1, 8)
    p.ball("Sack", (0, 0, 1.72), .18, (1, .95, 1.1), 2, .03, 1)
    for s in (-1, 1):
        p.ball("Black", (.165, s * .07, 1.77), .028, sub=1)
    p.ball("FruitOrange", (.22, 0, 1.7), .035, (2.0, 1, 1), 1)
    p.done()


def m_hat(c):  # the scarecrow's: it sits on the origin
    p = Part(c, "Hat")
    p.lathe("Leather", (0, 0, 0), [(.3, -.03), (.31, 0), (.18, .03), (.15, .26), (.1, .3), (0, .29)], "z", 18, 60)
    p.lathe("BarnRed", (0, 0, .03), [(.19, 0), (.18, .08)], "z", 18)
    p.done()


def m_tree3(c):  # birch: slight, with white bark
    tree(c, 12, 10.5, .62, .15, "birch")


def m_tree4(c):  # poplar: tall and narrow
    tree(c, 15, 17.0, .2, .26, "poplar")


def m_tree5(c):  # willow, trailing to the ground
    tree(c, 21, 8.5, 1.25, .36, "willow")


# --- the big station and its town -------------------------------------------

def m_platform(c):  # one face of a long platform; two stand back to back to make an island
    p = Part(c, "Platform")
    H, L, D = 1.75, 39, 3.16
    p.box("Stone", -L, L, .12, D, -.8, H - .06, .02)
    for x in span(-L, L - 1.2, 1.2):
        p.box("Flag", x + .01, x + 1.19, 0, .95, H - .12, H, .02)
        p.box("White", x + .01, x + 1.19, .03, .17, H - .05, H + .003, 0)
    p.box("Asphalt", -L, L, .95, D, H - .1, H - .012, .02)
    p.prism("Asphalt", [(-L, -.2), (-L, H - .02), (-L - 6, .1), (-L - 6, -.2)], .3, D, "y")
    for x in (-27, -6, 15):  # benches, trolleys and bins
        p.box("Wood", x - .9, x + .9, 2.45, 2.75, H + .45, H + .5, .01)
        p.box("Wood", x - .9, x + .9, 2.8, 2.86, H + .6, H + .95, .01)
        for q in (-.75, .75):
            p.box("IronPaint", x + q - .03, x + q + .03, 2.45, 2.85, H, H + .45, .01)
    for x in (-16, 6, 27):
        p.box("Wood", x - .8, x + .8, 2.1, 2.9, H + .3, H + .38, .01)
        for q in (-.55, .55):
            for y in (2.12, 2.88):
                p.cyl("Iron", (x + q, y, H + .16), .16, .05, "y", seg=12)
        p.tube("Iron", [(x + .8, 2.2, H + .36), (x + 1.0, 2.2, H + 1.0), (x + 1.0, 2.8, H + 1.0), (x + .8, 2.8, H + .36)], .025, 6)
        for i, (q, h, m) in enumerate(((-.45, .45, "Trunk"), (0, .6, "Leather"), (.4, .35, "Teak"))):
            p.box(m, x + q - .2, x + q + .2, 2.2, 2.75, H + .38, H + .38 + h, .02)
    p.done()


def m_train_shed(c):  # a glazed arch over four tracks, 62 cm long; the open end is towards -X
    W, L0, L1, SPR, RISE = 17.6, -31, 31, 5.6, 10.6
    def at(t, out=0.0):
        return ((W + out) * math.cos(t), SPR + (RISE + out) * math.sin(t))
    p = Part(c, "Ribs")
    bays = 12
    for k in range(bays + 1):
        x = L0 + (L1 - L0) * k / bays
        o = [at(t) for t in span(0, PI, PI / 36)] + [at(t, -.55) for t in span(PI, 0, -PI / 36)]
        p.prism("IronPaint", o, x - .11, x + .11)
        for t in span(PI / 18, PI - PI / 18, PI / 18):  # lacing in the depth of each rib
            a, b = at(t, -.55), at(t, -.95)
            p.box("IronPaint", x - .06, x + .06, b[0] - .05, b[0] + .05, b[1] - .05, b[1] + .05, .01)
        p.tube("IronPaint", [(x, *at(t, -.95)) for t in span(.05, PI - .05, PI / 36)], .07, 6)
        for s in (-1, 1):  # brick piers, with a stone cap
            p.box("Brick", x - .5, x + .5, *sorted((s * (W - .45), s * (W + .45))), -1.0, SPR - .2, .03)
            p.box("Flag", x - .6, x + .6, *sorted((s * (W - .55), s * (W + .55))), SPR - .2, SPR + .05, .03)
    for t in span(0, PI, PI / 18):  # purlins
        a = at(t, .02)
        p.box("IronPaint", L0, L1, a[0] - .05, a[0] + .05, a[1] - .05, a[1] + .05, 0)
    for k in range(bays):  # arches along the walls, left open so that the trains can be seen
        x0, x1 = L0 + (L1 - L0) * k / bays, L0 + (L1 - L0) * (k + 1) / bays
        m, h = (x0 + x1) / 2, (x1 - x0) / 2 - .5
        o = [(x0 + .5, SPR), (x0 + .5, 2.9)] + [(m + h * math.cos(t), 2.9 + 2.2 * math.sin(t)) for t in span(PI, 0, -PI / 14)] + [(x1 - .5, SPR)]
        for s in (-1, 1):
            p.prism("Brick", o, *sorted((s * (W - .3), s * (W + .3))), "y", 0)
    for t0, t1, m in ((PI / 2 - .2, PI / 2 + .2, "RoofGrey"), (.0, .17, "Slate"), (PI - .17, PI, "Slate")):
        o = [at(t, .1) for t in span(t0, t1, (t1 - t0) / 8)] + [at(t, .02) for t in span(t1, t0, -(t1 - t0) / 8)]
        p.prism(m, o, L0 - .2, L1 + .2)
    p.box("RoofGrey", L0, L1, -1.6, 1.6, SPR + RISE + .1, SPR + RISE + .6, .03)  # the smoke vent along the crown
    p.prism("RoofGrey", [(-2.0, SPR + RISE + .6), (2.0, SPR + RISE + .6), (0, SPR + RISE + 1.3)], L0 - .2, L1 + .2)
    for x in (L0, L1):  # a fan of glazing bars across each end
        for t in span(PI / 12, PI - PI / 12, PI / 12):
            a, b = at(t, -.3), (5.2 * math.cos(t), SPR + 2.9 + 3.0 * math.sin(t))
            p.tube("IronPaint", [(x, *a), (x, *b)], .06, 6)
        p.tube("IronPaint", [(x, 5.2 * math.cos(t), SPR + 2.9 + 3.0 * math.sin(t)) for t in span(0, PI, PI / 24)], .09, 8)
        p.box("White", x - .12, x + .12, -W + .3, W - .3, SPR + 2.5, SPR + 2.9, .02)
        p.prism("White", [(-5.2, SPR + 2.9), (5.2, SPR + 2.9), (5.2, SPR + 3.1), (-5.2, SPR + 3.1)], x - .1, x + .1)
        for y in span(-W + 1.2, W - 1.2, .6):
            p.prism("White", [(y, SPR + 2.55), (y + .55, SPR + 2.55), (y + .55, SPR + 2.2), (y + .275, SPR + 2.0), (y, SPR + 2.2)], x - .05, x + .05)
    p.done()
    p = Part(c, "Glazing")
    for t0, t1 in ((.17, PI / 2 - .2), (PI / 2 + .2, PI - .17)):
        t = bmesh.new()
        n = 20
        rows = [[t.verts.new((x, *at(t0 + (t1 - t0) * i / n, -.02))) for i in range(n + 1)] for x in (L0, L1)]
        for i in range(n):
            t.faces.new((rows[0][i], rows[0][i + 1], rows[1][i + 1], rows[1][i]))
        p.take(t, "ShedGlass", True, False, 180)
    p.done()


def arched_window(p, x, y, z, w, h, s=-1, mat="Interior"):
    """Round-headed, in a stone surround; z is the sill."""
    o = [(x - w, z), (x + w, z), (x + w, z + h)] + [(x + w * math.cos(t), z + h + w * math.sin(t)) for t in span(0, PI, PI / 10)] + [(x - w, z + h)]
    big = [(x + (u - x) * 1.28, z + (v - z) * 1.05 + .0) for u, v in o]
    p.prism("Stone", big, *sorted((y, y + s * .10)), "y", 0)
    p.prism(mat, o, *sorted((y, y + s * .13)), "y", 0)
    for q in (-.33, .33):
        p.box("White", x + q * w * 2 - .025, x + q * w * 2 + .025, *sorted((y, y + s * .17)), z, z + h + w * .7, 0)
    for v in span(z, z + h, h / 3):
        p.box("White", x - w, x + w, *sorted((y, y + s * .17)), v - .025, v + .025, 0)
    p.box("Stone", x - w - .15, x + w + .15, *sorted((y, y + s * .25)), z - .15, z, .02)


def m_terminus(c):  # the front of a great station, 44 cm wide, with a clock tower; the trains arrive behind
    p = Part(c, "Building")
    W, Y0, Y1, H = 21.5, -6.5, 6.5, 11.5
    p.box("Stone", -W - .1, W + .1, Y0 - .1, Y1 + .1, -1.5, 1.2, .03)
    p.box("Brick", -W, W, Y0, Y1, 1.1, H, .02)
    for z, d, h in ((5.9, .18, .3), (H - .25, .3, .45), (H + .2, .45, .2)):
        p.box("Stone", -W - d, W + d, Y0 - d, Y1 + d, z, z + h, .03)
    for s in (-1, 1):  # pavilions at the corners, and quoins
        p.box("Brick", *sorted((s * 15.2, s * (W + .6))), Y0 - .9, Y1 + .4, 0, H + 1.6, .02)
        p.box("Stone", *sorted((s * 15.0, s * (W + .8))), Y0 - 1.1, Y1 + .6, H + 1.5, H + 2.0, .03)
        x0, x1 = sorted((s * 15.0, s * (W + .8)))
        xm, ym = (x0 + x1) / 2, (Y0 + Y1) / 2 - .25
        t = bmesh.new()  # steep French roofs
        lo = [t.verts.new(q) for q in ((x0, Y0 - 1.1, H + 2), (x1, Y0 - 1.1, H + 2), (x1, Y1 + .6, H + 2), (x0, Y1 + .6, H + 2))]
        hi = [t.verts.new(q) for q in ((x0 + 1.6, Y0 + 1.2, H + 5.6), (x1 - 1.6, Y0 + 1.2, H + 5.6), (x1 - 1.6, Y1 - 1.6, H + 5.6), (x0 + 1.6, Y1 - 1.6, H + 5.6))]
        for i in range(4):
            t.faces.new((lo[i], lo[(i + 1) % 4], hi[(i + 1) % 4], hi[i]))
        t.faces.new(hi)
        p.take(t, "Slate", False, True)
        p.box("IronPaint", x0 + 1.6, x1 - 1.6, Y0 + 1.2, Y1 - 1.6, H + 5.6, H + 5.75, .02)
        for x in span(x0 + 1.7, x1 - 1.7, .45):
            for y in (Y0 + 1.25, Y1 - 1.65):
                p.tube("IronPaint", [(x, y, H + 5.7), (x, y, H + 6.2)], .03, 4)
        for z in (1.7, 6.7):
            for x in (xm - 1.9, xm + 1.9):
                arched_window(p, x, Y0 - .9, z, .62, 2.1)
            for y in (-3.6, 0, 3.6):  # down the sides too
                a, b = sorted((s * (W + .6), s * (W + .72)))
                p.box("Interior", a, b, y - .6, y + .6, z, z + 2.5, 0)
                p.box("Stone", *sorted((s * (W + .6), s * (W + .8))), y - .85, y + .85, z - .2, z, .02)
                p.box("Stone", *sorted((s * (W + .6), s * (W + .8))), y - .85, y + .85, z + 2.5, z + 2.75, .02)
                for q in (-.2, .2):
                    p.box("White", *sorted((s * (W + .6), s * (W + .75))), y + q - .025, y + q + .025, z, z + 2.5, 0)
        for x in (xm - 2.4, xm + 2.4):
            chimney(p, x, Y1 - 2.6, H + 3, H + 7.6, 4, .6)
    slates(p, -15.1, 15.1, 0, 6.5, H + .3, 3.4)
    for i in range(7):  # the long front
        x = -12.6 + i * 4.2
        if abs(x) > 3.5:
            arched_window(p, x, Y0, 6.7, .62, 2.1)
            p.prism("Brick", [(x - .8, H + .4), (x + .8, H + .4), (x + .8, H + 1.7), (x, H + 2.5), (x - .8, H + 1.7)], Y0 - .1, Y0 + 2.2, "y")
            p.box("Interior", x - .45, x + .45, Y0 - .16, Y0, H + .8, H + 1.8, .01)
        arched_window(p, x, Y1, 6.7, .62, 2.1, 1)
    for x in (-12.6, -8.4, 8.4, 12.6):
        door(p, x, Y0, .1, .75, 3.0, mat="DoorPaint")
    # the tower over the way in
    p.box("Brick", -3.1, 3.1, Y0 - 1.6, Y0 + 4.6, 0, 20.5, .03)
    for z in (5.9, H + .2, 15.2, 20.3):
        p.box("Stone", -3.35, 3.35, Y0 - 1.85, Y0 + 4.85, z, z + .45, .03)
    for x in (-3.1, 3.1):
        for y in (Y0 - 1.6, Y0 + 4.6):
            for k in range(16):
                p.box("Stone", x - .42, x + .42, y - .42, y + .42, .6 + k * 1.24, 1.15 + k * 1.24, .02)
    o = [(-1.7, 0), (1.7, 0), (1.7, 3.4)] + [(1.7 * math.cos(t), 3.4 + 1.7 * math.sin(t)) for t in span(0, PI, PI / 14)] + [(-1.7, 3.4)]
    p.prism("Stone", [(u * 1.22, v * 1.06) for u, v in o], Y0 - 1.75, Y0 - 1.6, "y")
    p.prism("Interior", o, Y0 - 1.8, Y0 - 1.6, "y")
    for x in (-.85, 0, .85):
        p.box("DoorPaint", x - .07, x + .07, Y0 - 1.86, Y0 - 1.8, 0, 3.4, .01)
    p.box("DoorPaint", -1.7, 1.7, Y0 - 1.88, Y0 - 1.8, 3.25, 3.5, .01)
    p.box("Stone", -2.9, 2.9, Y0 - 1.82, Y0 - 1.6, 6.5, 7.9, .02)  # its name goes here
    arched_window(p, -1.15, Y0 - 1.6, 8.6, .55, 1.9), arched_window(p, 1.15, Y0 - 1.6, 8.6, .55, 1.9)
    for s in (-1, 1):  # a stone ring for the clock on every face
        p.lathe("Stone", (0, Y0 - 1.6 if s < 0 else Y0 + 4.6, 17.9), [(1.75, 0), (2.1, 0), (2.1, s * .18), (1.75, s * .18)], "y", 40)
        p.lathe("Stone", (s * 3.1, Y0 + 1.5, 17.9), [(1.75, 0), (2.1, 0), (2.1, s * .18), (1.75, s * .18)], "x", 40)
    t = bmesh.new()
    lo = [t.verts.new(q) for q in ((-3.5, Y0 - 2, 20.75), (3.5, Y0 - 2, 20.75), (3.5, Y0 + 5, 20.75), (-3.5, Y0 + 5, 20.75))]
    mid = [t.verts.new(q) for q in ((-1.7, Y0 - .2, 24), (1.7, Y0 - .2, 24), (1.7, Y0 + 3.2, 24), (-1.7, Y0 + 3.2, 24))]
    hi = [t.verts.new(q) for q in ((-.12, Y0 + 1.38, 29), (.12, Y0 + 1.38, 29), (.12, Y0 + 1.62, 29), (-.12, Y0 + 1.62, 29))]
    for a, b in ((lo, mid), (mid, hi)):
        for i in range(4):
            t.faces.new((a[i], a[(i + 1) % 4], b[(i + 1) % 4], b[i]))
    t.faces.new(hi)
    p.take(t, "Slate", False, True)
    p.lathe("Brass", (0, Y0 + 1.5, 29), [(.1, 0), (.22, .25), (.05, .5), (.03, 1.6), (0, 1.7)], "z", 12)
    # the glazed canopy along the front, for cabs to draw up under
    for s in (-1, 1):
        x0, x1 = sorted((s * 3.4, s * 14.8))
        p.prism("CanopyGlass", [(Y0 - 3.6, 4.7), (Y0, 5.5), (Y0, 5.55), (Y0 - 3.6, 4.75)], x0, x1)
        for x in span(x0, x1, .95):
            p.prism("White", [(Y0 - 3.6, 4.66), (Y0, 5.46), (Y0, 5.6), (Y0 - 3.6, 4.8)], x - .03, x + .03)
        p.box("White", x0, x1, Y0 - 3.66, Y0 - 3.56, 4.5, 4.85, .02)
        for x in span(x0 + .6, x1 - .6, (x1 - x0 - 1.2) / 3):
            p.lathe("IronPaint", (x, Y0 - 3.2, 0), [(.22, 0), (.22, .15), (.13, .25), (.09, .5), (.08, 4.2), (.16, 4.4), (.16, 4.6)], "z", 14)
    # the concourse behind, level with the platforms
    p.box("Stone", -17.3, 17.3, Y1, 12.4, -1.0, 1.69, .02)
    p.box("Asphalt", -17.3, 17.3, Y1, 12.4, 1.68, 1.74, .01)
    for x in (-9, 9):  # a bookstall and a tea stall
        p.box("DoorPaint", x - 2.2, x + 2.2, 8.2, 9.8, 1.74, 2.9, .02)
        p.box("Interior", x - 2.0, x + 2.0, 8.3, 9.7, 2.9, 3.9, 0)
        p.box("DoorPaint", x - 2.35, x + 2.35, 8.05, 9.95, 3.9, 4.35, .03)
        for k in range(12):
            p.box(("PaperCream", "BoatBlue", "WashYellow", "BarnRed")[k % 4], x - 1.9 + k * .32, x - 1.66 + k * .32, 9.78, 9.84, 2.3, 2.75, 0)
    p.done()


def townhouse(c, w, wall, band, doormat, blind, seed):
    """Three floors of brick over a shop."""
    p = Part(c, "House")
    d, h = 3.3, 9.4
    p.box("Stone", -w - .05, w + .05, -d - .05, d + .05, -1.5, .25, .02)
    p.box(wall, -w, w, -d, d, .2, h, .01)
    for z in (3.35, 6.3, h - .2):
        p.box(band, -w - .08, w + .08, -d - .12, d + .08, z, z + .22, .02)
    n = max(2, round(w / 1.05))
    for z in (4.9, 7.75):
        for i in range(n):
            x = -w + .95 + (2 * w - 1.9) * i / (n - 1)
            sash(p, x, z, -d, .4, .72)
            sash(p, x, z, d, .4, .72, 1)
    p.box(band, -w - .2, w + .2, -d - .25, d + .2, h, h + .3, .02)
    slates(p, -w, w, 0, d, h + .25, 2.2)
    for s in (-1, 1):
        p.prism(wall, [(-d, h + .2), (d, h + .2), (0, h + 2.4)], *sorted((s * w, s * (w - .14))))
        chimney(p, s * (w - .5), 0, h + 1.2, h + 4.2, 4, .55)
    p.box(doormat, -w + .05, w - .05, -d - .18, -d, .1, 2.75, .02)
    p.box(doormat, -w - .02, w + .02, -d - .32, -d, 2.7, 3.35, .03)
    for s in (-1, 1):
        x0, x1 = sorted((s * .65, s * (w - .3)))
        p.box("Interior", x0, x1, -d - .22, -d, .7, 2.5, 0)
        for x in span(x0, x1, (x1 - x0) / 3):
            p.box("White", x - .035, x + .035, -d - .27, -d - .2, .7, 2.5, .005)
    door(p, 0, -d - .18, .2, .42, 2.2, mat="White")
    if blind:
        k = round(w * 3.4)
        for i in range(k):
            x0 = -w + .05 + i * (2 * w - .1) / k
            p.prism("White" if i % 2 else blind, [(-d - .25, 2.78), (-d - 1.5, 2.2), (-d - 1.5, 2.02), (-d - .25, 2.7)], x0, x0 + (2 * w - .1) / k)
    p.done()


def m_townhouse_red(c):
    townhouse(c, 3.5, "Brick", "Stone", "BoatBlue", "BarnRed", 1)


def m_townhouse_stone(c):
    townhouse(c, 4.4, "StoneWall", "Flag", "DoorPaint", None, 2)


def m_townhouse_white(c):
    townhouse(c, 3.1, "Limewash", "Stone", "BarnRed", "BoatBlue", 3)


def m_bandstand(c):
    p = Part(c, "Stand")
    ring = [(2.6 * math.cos(TAU * i / 8), 2.6 * math.sin(TAU * i / 8)) for i in range(8)]
    p.lathe("Stone", (0, 0, -.5), [(0, 0), (3.0, 0), (3.0, 1.1), (2.9, 1.2), (0, 1.2)], "z", 8, 20)
    for x, y in ring:
        p.lathe("IronPaint", (x, y, .7), [(.14, 0), (.14, .12), (.07, .25), (.06, 2.9), (.14, 3.05)], "z", 10)
    for z in (1.1, 1.5):
        for i in range(8):
            if i != 5:
                a, b = ring[i], ring[(i + 1) % 8]
                p.tube("IronPaint", [(*a, z), (*b, z)], .035, 6)
    p.lathe("RoofGrey", (0, 0, 3.75), [(3.2, -.05), (3.2, .05), (2.0, .75), (.5, 1.25), (.12, 1.7), (0, 1.75)], "z", 8, 20)
    p.lathe("Brass", (0, 0, 5.4), [(.05, 0), (.14, .15), (.03, .35), (0, .6)], "z", 10)
    p.done()


def cloud(c, seed, long):
    """Cotton wool, after photographs of clouds made from cushion stuffing and hung on thread: handfuls pulled into lumps, nearly
    flat below. The game draws the loose fibres; the depth of each hollow is in the vertex colours."""
    from mathutils import noise
    from mathutils.bvhtree import BVHTree
    r, K = random.Random(seed), 20.0  # shaped small, where the remesher is happy, and then blown up
    p = Part(c, "Body")
    lumps = []
    for k in range(int(9 * long)):  # the heap, highest in the middle
        x = r.uniform(-.62, .62) * long
        f = 1 - (x / (.78 * long)) ** 2
        s = r.uniform(.17, .25) * (.55 + .6 * f)
        lumps.append([(x, r.uniform(-.24, .24) * f, s * .62 + r.uniform(0, .26) * f, s * r.uniform(1, 1.25), s, s * r.uniform(.8, 1))])
    for k in range(int(26 * long)):  # smaller ones bulging out of it
        q = r.choice(lumps[:int(9 * long)])[0]
        a, b = r.uniform(0, TAU), r.uniform(-.1, 1.2)
        s = q[4] * r.uniform(.32, .55)
        lumps.append([(q[0] + q[3] * .92 * math.cos(a) * math.cos(b), q[1] + q[4] * .92 * math.sin(a) * math.cos(b), max(s * .5, q[2] + q[5] * .92 * math.sin(b)), s, s, s * .9)])
    for k in range(7):  # a layer that joins them underneath
        x = (k / 6 - .5) * 1.15 * long
        lumps.append([(x, r.uniform(-.06, .06), .09, .2, .2 * (1.15 - abs(k / 3 - 1) * .6), .085)])
    flesh(p, lumps, lambda q: "White", .022, 3000, .022, 2)
    for v in p.bm.verts:
        v.co *= K
    p.done()
    me = p.mesh
    tree = BVHTree.FromPolygons([v.co for v in me.vertices], [f.vertices for f in me.polygons])
    rays = []
    for k in range(40):
        z = 1 - (k + .5) / 20
        a = k * 2.39996
        rays.append(Vector((math.cos(a) * math.sqrt(1 - z * z), math.sin(a) * math.sqrt(1 - z * z), z)))
    col = me.color_attributes.new("Col", "FLOAT_COLOR", "POINT")
    for v in me.vertices:
        on = [d for d in rays if d.dot(v.normal) > .1]
        o = sum(d.dot(v.normal) * (1 if (hit := tree.ray_cast(v.co + v.normal * .15, d, 7.0)[3]) is None else .8 * hit / 7.0) for d in on) / sum(d.dot(v.normal) for d in on)
        col.data[v.index].color = (o, o, o, 1)
    me.color_attributes.active_color_index = 0


def m_cloud0(c):
    cloud(c, 11, 1.25)


def m_cloud1(c):
    cloud(c, 5, .95)


def m_cloud2(c):
    cloud(c, 23, 1.6)


def player(c, k, at, face, what):
    """One of a town band in navy and peaked caps, with the origin at the feet."""
    p = Part(c, "Player%d" % k, at)
    turn = Matrix.Rotation(face, 4, "Z")
    for y in (-.09, .09):
        p.tube("CoatNavy", [(0, y, .92), (.02, y, .5), (0, y, .07)], .075, 8)
        p.ball("Black", (.05, y, .05), .075, (1.6, .9, .7), 1)
    p.lathe("CoatNavy", (0, 0, .6), [(0, 0), (.17, 0), (.16, .3), (.15, .4)], "z", 14, 80)
    p.ball("CoatNavy", (0, 0, 1.18), .2, (.75, 1.05, 1.5))
    for z in (1.02, 1.14, 1.26, 1.36):
        p.ball("Brass", (.152, 0, z), .016, sub=1)
    p.cyl("Skin", (0, 0, 1.5), .055, .14, seg=8)
    p.ball("Skin", (.01, 0, 1.64), .105, (1, .85, 1.15))
    p.lathe("CoatNavy", (-.01, 0, 1.69), [(.11, 0), (.13, .06), (.13, .08), (0, .09)], "z", 16)
    p.lathe("Brass", (-.01, 0, 1.69), [(.112, .0), (.116, .018)], "z", 16)
    p.box("Black", .06, .19, -.08, .08, 1.685, 1.7, .005)
    hands = {"cornet": ((.34, 1.53), (.3, 1.58)), "trombone": ((.3, 1.55), (.62, 1.5)), "bass": ((.28, 1.2), (.26, 1.42)), "drum": ((.42, 1.3), (.3, 1.42)), "baton": ((.35, 1.25), (.4, 1.5))}[what]
    for s, (x, z) in zip((-1, 1), hands):
        y = s * (.05 if what in ("cornet", "trombone") else .2)
        p.tube("CoatNavy", [(0, s * .2, 1.42), (.1, s * .27, 1.2), (x - .04, y * 1.1, z - .03)], .055, 8)
        p.ball("Skin", (x, y, z), .05, sub=1)
    bell = lambda r, n: [(.022, 0), (.026, n * .5), (r * .4, n * .82), (r, n), (r * .95, n), (r * .36, n * .84), (.01, n * .6)]
    if what == "cornet":
        p.tube("Brass", [(.115, 0, 1.61), (.4, 0, 1.58)], .016, 7)
        p.lathe("Brass", (.3, 0, 1.59), bell(.095, .27), "x", 18)
        p.tube("Brass", [(.2, 0, 1.6), (.2, 0, 1.53), (.36, 0, 1.52), (.38, 0, 1.58)], .014, 7)
        for k_ in range(3):
            p.cyl("Brass", (.25 + .045 * k_, 0, 1.58), .018, .14, seg=8)
    elif what == "trombone":
        for y in (-.035, .035):
            p.tube("Brass", [(.12, y, 1.6), (.95, y, 1.5)], .013, 7)
        p.tube("Brass", [(.95, -.035, 1.5), (.99, 0, 1.495), (.95, .035, 1.5)], .013, 7)
        p.tube("Brass", [(.14, .035, 1.6), (-.16, .09, 1.66), (-.2, .13, 1.66), (-.14, .16, 1.65), (.2, .17, 1.6)], .016, 7)
        p.lathe("Brass", (.18, .17, 1.61), bell(.12, .32), "x", 18)
    elif what == "bass":
        p.lathe("Brass", (.24, .1, 1.1), [(.05, 0), (.075, .35), (.12, .62), (.25, .84), (.24, .84), (.1, .62), (.02, .4)], "z", 22)
        o = [(.24 + .0 * a, .0 + .14 * math.cos(a), 1.02 + .17 * math.sin(a)) for a in [TAU * i / 14 for i in range(15)]]
        p.tube("Brass", o, .05, 8)
        p.tube("Brass", [(.12, 0, 1.6), (.2, -.05, 1.56), (.25, -.13, 1.4), (.25, -.14, 1.05)], .022, 7)
        for k_ in range(3):
            p.cyl("Brass", (.31, -.05 + .05 * k_, 1.22), .022, .2, seg=8)
    elif what == "drum":
        p.cyl("CoatRed", (.36, 0, 1.06), .36, .28, "y", seg=28)
        for y in (-.15, .15):
            p.cyl("PaperCream", (.36, y, 1.06), .345, .012, "y", seg=28)
            p.cyl("Brass", (.36, y * .93, 1.06), .372, .03, "y", seg=28)
        p.tube("Wood", [(.42, -.2, 1.3), (.34, -.3, 1.12)], .012, 6)
        p.ball("Wool", (.34, -.3, 1.1), .045, sub=1)
    else:
        p.tube("White", [(.4, .2, 1.5), (.64, .24, 1.74)], .011, 5)
    p.bm.transform(turn)
    p.done()


def m_band(c):
    """Half a dozen of a town band and the conductor, ready to stand in the bandstand. Each is a part, to sway."""
    for k, (a, what) in enumerate((((-2.1), "cornet"), (-1.25, "cornet"), (-.4, "trombone"), (.45, "bass"), (1.3, "drum"), (2.1, "cornet"))):
        player(c, k, (1.55 * math.sin(a), 1.55 * math.cos(a), 0), -PI / 2 - a, what)
    player(c, 6, (0, -1.15, 0), PI / 2, "baton")
    p = Part(c, "Stand")  # his music, on a stand
    p.tube("Iron", [(0, -.5, .05), (0, -.5, 1.02)], .018, 6)
    for a in (.5, 2.6, 4.7):
        p.tube("Iron", [(0, -.5, .2), (.24 * math.cos(a), -.5 + .24 * math.sin(a), .02)], .014, 5)
    p.prism("Teak", [(-.66, .98), (-.64, .96), (-.38, 1.2), (-.4, 1.22)], -.26, .26)
    for s in (-1, 1):
        p.prism("PaperCream", [(-.645, 1.005), (-.415, 1.217), (-.42, 1.227), (-.65, 1.015)], *sorted((s * .012, s * .2)))
    p.done()


# --- the engineers' trains, and the gang that looks after the track -------------

def m_snowplough(c):
    """After North Eastern Railway No. 12 of 1891, kept by the Science Museum Group (object 1978-7123): a wooden
    giant on an old tender frame. Measured off a side view, in which 26 ft 9 in over the buffers fixes the scale.
    The prow is at +X."""
    p = Part(c, "Body")
    W, M = 1.5, "VanBrown"
    X0, X1, XC = -4.54, 1.9, -2.24  # back of the cabin, front of the running board, where the ramp begins
    rx = lambda z: 4.35 - (z - .12) / .56  # the ramp: how far forward it is at a height, and the other way about
    rz = lambda x: .12 + .56 * (4.35 - x)

    def faces(mat, rows, flip, smooth=True, sharp=40):
        t = bmesh.new()
        v = [[t.verts.new(q) for q in row] for row in rows]
        for a, b in zip(v, v[1:]):
            for k in range(len(a) - 1):
                f = (a[k], a[k + 1], b[k + 1], b[k])
                t.faces.new(f[::-1] if flip else f)
        p.take(t, mat, smooth, False, sharp)

    # the ramp: a worn steel plate at the rails, riveted plating above it, then boards up to the cabin
    def ramp(mat, x0, x1, lift=0.0, y0=0.0, y1=W + .06):
        for s in (-1, 1):
            faces(mat, [[(x0, s * y0, rz(x0) + lift), (x0, s * y1, rz(x0) + lift)], [(x1, s * y0, rz(x1) + lift), (x1, s * y1, rz(x1) + lift)]], s > 0, False)
    ramp("Steel", 3.8, 4.36)
    ramp(M, 1.95, 3.8, .012)
    n = 9
    for k in range(n):
        a = XC + (1.95 - XC) * k / n
        ramp(M, a + .014, XC + (1.95 - XC) * (k + 1) / n - .014, .02)
    ramp("Groove", XC, 1.95, 0)
    for s in (-1, 1):  # the lip of the plate, turned under, and the thickness of it all
        p.box("Steel", 4.2, 4.4, *sorted((0, s * (W + .06))), .07, .13, .015)
        g = Vector((.489, 0, .872))
        p.rivets(M, [(x, s * y, rz(x) + .016) for x in span(2.1, 3.72, .27) for y in (.5, .86, 1.22, 1.48)], g, .024)
        p.rivets("Steel", [(3.95, s * y, rz(3.95)) for y in (.3, .7, 1.1, 1.42)], g, .03)
        o = [(XC, 3.62), (XC, 3.82), (4.28, .2), (4.28, .07), (3.95, .07)]  # a coping down each edge
        p.prism(M, o, *sorted((s * (W - .03), s * (W + .1))), "y", .02)

    # the wedge: for each height, a board from the prow back to where the wedge runs into the ramp
    prow = ((.00, 4.02, .27), (.08, 3.74, .56), (.2, 3.45, .92), (.38, 3.13, 1.55), (.58, 3.05, 2.18), (.74, 3.09, 2.68), (.86, 3.18, 3.05), (.94, 3.30, 3.30), (1, 3.47, 3.50))

    def along(t):
        for a, b in zip(prow, prow[1:]):
            if t <= b[0]:
                f = (t - a[0]) / (b[0] - a[0])
                return a[1] + (b[1] - a[1]) * f, a[2] + (b[2] - a[2]) * f
        return prow[-1][1:]

    def nose(t):  # it is rounded, and opens out at the top
        q = max(0.0, (t - .6) / .4)
        return .085 + .03 * t + .36 * q * q

    def row(t, s, out=0.0, skip=0):
        x, z = along(t)
        r = nose(t)
        zb = .27 + 3.52 * t
        vx, vy = rx(zb) - .02, max(.02, (W - .02) * (zb - .27) / 3.52)
        a1 = 1.25
        pts = [(x - r + r * math.cos(a), s * (r * math.sin(a) + out * math.sin(a)), z) for a in span(0, a1, a1 / 6)]
        sx, sy = pts[-1][0], abs(pts[-1][1])
        for f in span(.1, 1, .1):
            y = sy + (vy + out - sy) * f - .16 * math.sin(f * PI) * (1 - abs(2 * t - 1)) * min(1, (vy - sy))  # dished a little
            pts.append((sx + (vx - sx) * f, s * max(y, .01), z + (zb - z) * f))
        return pts[skip:]

    ts = list(span(0, 1, 1 / 32))
    for s in (-1, 1):
        faces("Groove", [row(t, s) for t in ts], s < 0)
        K = 15
        for k in range(K):  # boards, with a dark line between
            a, b = k / K + .004, (k + 1) / K - .004
            faces(M, [row(a + (b - a) * j / 3, s, .022, 6) for j in range(4)], s < 0)
        faces(M, [row(t, s, .03)[:8] for t in ts], s < 0)  # the iron nose that holds their ends
        p.rivets(M, [(q[0], q[1], q[2]) for q in (row(t, s, .035)[7] for t in span(.16, .96, .1))], (.35, s, 0), .024)
        # an iron rib down the valley
        p.tube(M, [(lambda q: (q[0], q[1], q[2] + .03))(row(t, s)[-1]) for t in span(.06, 1, .094)], .05, 6)
    top = [q for q in row(1, 1)] + [q for q in row(1, -1)][::-1][:-1]  # the lid
    t = bmesh.new()
    lid = [t.verts.new((x, y, z + .02)) for x, y, z in top]
    mid = t.verts.new((1.2, 0, 3.66))
    for a, b in zip(lid, lid[1:] + lid[:1]):
        t.faces.new((a, b, mid))
    p.take(t, "RoofBlack", False, True)
    p.tube(M, [(x, y, z + .01) for x, y, z in top] + [(top[0][0], top[0][1], top[0][2] + .01)], .035, 6)

    # the sides: boards from the cabin to the ramp, a running board, and boarding down over the wheels
    for s in (-1, 1):
        y0, y1 = sorted((s * (W - .07), s * W))
        for z0, z1, k, back in ((1.5, 3.46, 9, X0), (.28, 1.34, 5, X0 - .05)):
            h = (z1 - z0) / k
            for i in range(k):
                a, b = z0 + i * h + .012, z0 + (i + 1) * h - .012
                e = lambda z: min(rx(z) - .03, 4.1)
                p.prism(M, [(back, a), (e(a), a), (e(b), b), (back, b)], y0, y1, "y", .008)
        p.prism("Groove", [(X0, .3), (rx(.3) - .08, .3), (rx(3.42) - .08, 3.42), (X0, 3.42)], *sorted((s * (W - .1), s * (W - .03))), "y")
        p.box(M, -4.72, X1, *sorted((s * (W - .1), s * (W + .17))), 1.36, 1.5, .015)
        for x in (X0 + .06, -3.72, XC, .25):  # battens
            p.box(M, x - .055, x + .055, *sorted((s * W, s * (W + .05))), 1.5, min(3.46, rz(x) - .1) if x > XC else 3.46, .01)
        for x in (-3.0,):  # a window in the cabin, and the door behind it
            p.box(M, x - .26, x + .26, *sorted((s * W, s * (W + .045))), 2.5, 3.16, .01)
            p.box("Interior", x - .19, x + .19, *sorted((s * W, s * (W + .055))), 2.57, 3.09, 0)
        p.box("Groove", -4.42, -3.84, *sorted((s * W, s * (W + .012))), 1.56, 3.34, 0)
        planks(p, M, -4.38, -3.88, *sorted((s * W, s * (W + .03))), 1.58, 2.5, 4, 90 + s)
        p.box(M, -4.38, -3.88, *sorted((s * W, s * (W + .03))), 3.2, 3.32, .008)
        p.box("Interior", -4.34, -3.92, *sorted((s * W, s * (W + .02))), 2.55, 3.16, 0)
        p.tube("White", [(-3.78, s * (W + .06), 1.7), (-3.78, s * (W + .13), 1.75), (-3.78, s * (W + .13), 2.9), (-3.78, s * (W + .06), 2.95)], .022, 6)
        for z, d in ((.62, .1), (1.02, .05)):  # footsteps
            p.box("Black", -4.4, -3.9, *sorted((s * W, s * (W + .2 + d))), z - .03, z, .008)
        p.box("White", -1.95, -.35, *sorted((s * W, s * (W + .036))), 1.86, 2.52, .03)  # the cast plate
        p.box("Black", -1.9, -.4, *sorted((s * W, s * (W + .046))), 1.91, 2.47, .02)
    p.box(M, X0, X0 + .08, -W + .02, W - .02, .5, 3.46, .01)  # the back
    for i in range(13):
        z = .52 + i * .226
        p.box(M, X0 - .03, X0, -W + .02, W - .02, z + .01, z + .216, .008)
    for s in (-1, 1):
        p.box("White", X0 - .05, X0, s * .8 - .3, s * .8 + .3, 2.5, 3.16, .01)
        p.box("Interior", X0 - .06, X0, s * .8 - .25, s * .8 + .25, 2.55, 3.11, 0)
    p.prism("RoofBlack", arch(W + .1, 3.46, .1, .05, 18), X0 - .1, XC + .05, sharp=30)
    p.box(M, XC - .03, XC + .05, -W + .02, W - .02, 3.3, 3.79, .01)  # the back of the wedge, above the cabin roof
    p.cyl("Black", (-4.0, .8, 3.85), .08, .7, seg=12), p.lathe("Black", (-4.0, .8, 4.16), [(.15, 0), (.15, .03), (.02, .12), (0, .12)], "z", 14)
    buffers(p, -4.62, -1, 1.2, M, 1.4)
    for y in (-.62, .62):  # the old tender frame
        p.box("Black", -4.5, 2.2, y - .05, y + .05, .75, 1.34, .012)
    p.tube("Iron", [(3.5, .0, 1.0), (3.78, 0, 1.0), (3.78, 0, 1.16)], .035, 6)  # a lamp on its iron, as she carries one now
    p.cyl("LampBody", (3.78, 0, 1.3), .12, .26, seg=14, bevel=.02)
    p.lathe("Brass", (3.9, 0, 1.3), [(.06, 0), (.085, 0), (.085, .05), (.06, .05)], "x", 16)
    p.cyl("Lamp", (3.91, 0, 1.3), .06, .03, "x", seg=14)
    p.done()
    for i, x in enumerate((-3.3, -1.3, 1.1)):
        wheelset(c, f"Axle{i}", x, .53, 10, "Wheel")


# --- diesels ---------------------------------------------------------------

def m_shunter(c):
    """After the Drewry 0-6-0 diesel shunters of 1952 to 1961 (later Class 04), from photographs of D2246 at Buckfastleigh.
    26 ft 0½ in over the buffers, 12 ft 1½ in high, a wheelbase of 9 ft and wheels of 3 ft 6 in fix the scale. The middle wheel
    is at the origin. The engine drives a shaft below the cab, and that the wheels, by rods."""
    p = Part(c, "Body")
    F, B, Z, W = 3.55, -4.22, 1.42, 1.43  # the buffer beams, the running plate, and half the width
    R, JACK = .613, -2.86
    for y in (-.56, .56):
        p.box("Black", B + .1, F, y - .04, y + .04, .62, Z - .05, .01)
    p.box("Black", B, F, -W, W, Z - .05, Z, .01)
    for x, d in ((F, 1), (B, -1)):  # deep plates behind the buffers
        buffers(p, x, d, 1.2, "Red", W)
        p.box("Red", *sorted((x, x + d * .12)), -W, W, .6, Z + .06, .015)
        p.rivets("Red", [(x + d * .12, y, z) for y in span(-1.32, 1.32, .22) for z in (.68, 1.4)], (d, 0, 0), .016)
        p.box("Red", *sorted((x + d * .115, x + d * .14)), -.3, .3, .92, 1.44, .01)
    # the bonnet: round-shouldered, its sides all doors with louvres pressed in them
    BW, x0, x1, top, q = .80, -.92, 2.98, 3.22, .24
    hood = [(-BW, Z), (BW, Z)] + [(BW - q + q * math.cos(t), top - q + q * math.sin(t)) for t in span(0, PI / 2, PI / 14)]
    hood += [(-BW + q + q * math.cos(t), top - q + q * math.sin(t)) for t in span(PI / 2, PI, PI / 14)]
    p.prism("Paint", hood, x0, x1, "x", 0, 40)
    doors = span(x0 + .06, x1 - .1, .93)
    for s in (-1, 1):
        o = s * BW
        for a, b in zip(doors, doors[1:]):
            p.box("Paint", a + .025, b - .025, *sorted((o, o + s * .018)), Z + .12, 2.92, .008)
            for e, g in ((a + .09, (a + b) / 2 - .04), ((a + b) / 2 + .04, b - .09)):  # two rows of louvres to a door
                for z in span(1.98, 2.72, .082):
                    p.prism("Paint", [(s * (BW + .012), z + .055), (s * (BW + .055), z + .01), (s * (BW + .055), z), (s * (BW + .012), z)], e, g, "x")
                    p.box("Groove", e + .01, g - .01, *sorted((o + s * .018, o + s * .021)), z - .018, z + .001, 0)
            p.box("Steel", b - .085, b - .055, *sorted((o + s * .018, o + s * .05)), 1.72, 1.86, .008)
            for z in (1.66, 2.84):
                p.box("Black", a + .02, a + .09, *sorted((o + s * .01, o + s * .03)), z, z + .04, .004)
        p.tube("Black", [(x0 + .1, s * (BW + .1), 3.02), (x1 - .1, s * (BW + .1), 3.02)], .02, 8)
        for x in span(x0 + .2, x1 - .2, 1.15):
            p.tube("Black", [(x, s * (BW - .03), 3.0), (x, s * (BW + .1), 3.02)], .016, 6)
        # boxes for sand and batteries along the running plate
        p.box("Paint", 2.16, 2.86, *sorted((s * .9, s * 1.33)), Z, 1.86, .03)
        p.cyl("Black", (2.66, s * 1.12, 1.88), .09, .05, "z", seg=16, bevel=.01)
        p.box("Paint", -.72, .32, *sorted((s * .9, s * 1.33)), Z, 1.78, .03)
        for x in (-.55, .15):
            p.box("Steel", x - .03, x + .03, *sorted((s * 1.33, s * 1.35)), 1.56, 1.68, .006)
        p.tube("Black", [(2.5, s * 1.05, Z), (2.3, s * .95, .9), (2.14, s * .87, .3)], .02, 6)
    # seams over the top, and the lids of the filler and the water
    for x in doors[1:-1]:
        seam = [(BW - q + (q + .004) * math.cos(t), top - q + (q + .004) * math.sin(t)) for t in span(0, PI / 2, PI / 14)]
        p.tube("Groove", [(x, BW + .004, 2.95)] + [(x, y, z) for y, z in seam] + [(x, -y, z) for y, z in seam[::-1]] + [(x, -BW - .004, 2.95)], .008, 4)
    p.lathe("Paint", (2.62, 0, top), [(.16, -.02), (.16, .05), (.18, .06), (.18, .1), (0, .12)], "z", 24)
    for s in (-1, 1):  # where the hose goes in
        p.lathe("Brass", (-.2, s * 1.2, 1.78), [(.1, -.02), (.1, .04), (.075, .05), (.075, .09), (0, .1)], "z", 18)
    p.lathe("Paint", (-.3, -.35, top), [(.11, -.02), (.11, .05), (.13, .06), (.13, .09), (0, .1)], "z", 20)
    # the radiator: a cast surround, black gauze in front of the tubes, and a lamp over it
    def ring(w, z0, z1, r):
        return [(w - r + r * math.cos(t), z1 - r + r * math.sin(t)) for t in span(0, PI / 2, PI / 14)] + \
               [(-w + r + r * math.cos(t), z1 - r + r * math.sin(t)) for t in span(PI / 2, PI, PI / 14)] + [(-w, z0), (w, z0)]
    p.prism("Paint", ring(BW + .05, Z, top + .05, .28), x1 - .06, x1 + .2, "x", .02)
    p.prism("Groove", ring(BW - .1, 1.62, top - .09, .2), x1 + .195, x1 + .206, "x", 0)
    for y in span(-BW + .15, BW - .15, .062):
        hi = top - .11 - max(0, abs(y) - (BW - .3)) * .9
        p.box("Iron", x1 + .204, x1 + .224, y - .009, y + .009, 1.64, hi, 0)
    for z in span(1.7, top - .17, .09):
        w = BW - .12 - max(0, z - (top - .29)) * .8
        p.box("Iron", x1 + .222, x1 + .234, -w, w, z - .008, z + .008, 0)
    p.cyl("Black", (x1 + .1, 0, top + .1), .04, .12, "z", seg=10)
    p.cyl("Black", (x1 + .1, 0, top + .27), .15, .24, "x", seg=24, bevel=.03)
    p.lathe("Steel", (x1 + .22, 0, top + .27), [(.12, 0), (.155, 0), (.155, .03), (.12, .03)], "x", 24)
    # the exhaust: a tall cone, narrowing upwards
    p.lathe("Black", (2.2, .36, top), [(.25, -.04), (.25, .02), (.2, .04), (.18, .1), (.1, 1.02), (.115, 1.03), (.115, 1.07), (.085, 1.07), (.085, .8), (0, .8)], "z", 28, 45)
    # the cab, down to the running plate, with a door each side at the back
    C0, C1, E = -3.72, -.92, 3.68
    for s in (-1, 1):
        o = s * W
        y = sorted((s * (W - .05), o))
        side = [(C0, Z), (C1, Z), (C1, E), (C0, E)]
        wins = ((-3.5, -2.82), (-2.5, -1.18))  # in the door, and ahead of it
        p.box("Paint", C0, C1, *y, Z - .3, 2.6, .008)
        p.box("Paint", C0, C1, *y, 3.42, E, .006)
        es = [C0] + [v for w in wins for v in w] + [C1]
        for a, b in zip(es[::2], es[1::2]):
            p.box("Paint", a, b, *y, 2.58, 3.44, .006)
        for a, b in wins:
            frame(p, "Paint", a, b, 2.59, 3.43, *sorted((s * (W - .05), s * (W + .006))), .12, .045)
            p.box("Glass", a + .03, b - .03, *sorted((s * (W - .03), s * (W - .025))), 2.62, 3.4, 0)
        p.box("Paint", -1.86, -1.82, *sorted((s * (W - .03), s * (W + .004))), 2.6, 3.42, .004)  # the sliding light
        for x in (-3.6, -2.7):
            p.box("Groove", x - .008, x + .008, *sorted((o, o + s * .004)), Z + .03, 3.6, 0)
        p.box("Groove", -3.6, -2.7, *sorted((o, o + s * .004)), Z + .03, Z + .046, 0)
        p.tube("Steel", [(-2.84, o, 2.28), (-2.84, o + s * .06, 2.28), (-2.97, o + s * .06, 2.28)], .016, 6)
        for x in (-3.67, -2.62):
            p.tube("Steel", [(x, o, Z + .2), (x, o + s * .07, Z + .23), (x, o + s * .07, 3.1), (x, o, 3.13)], .02, 6)
        for z in (.5, .92):  # steps
            p.box("Black", -3.5, -2.8, *sorted((s * 1.08, s * 1.46)), z, z + .04, .008)
        for x in (-3.5, -2.82):
            p.box("Black", x, x + .03, *sorted((s * 1.1, s * 1.16)), .5, Z - .05, .004)
        p.box("Black", F - .5, F - .06, *sorted((s * 1.1, s * 1.44)), .62, .66, .008)  # and the shunter's, in front
        for x in (F - .5, F - .09):
            p.box("Black", x, x + .03, *sorted((s * 1.1, s * 1.15)), .64, Z - .05, .004)
        p.box("Black", -2.4, F - .02, *sorted((s * (W - .05), s * W)), Z - .17, Z, .008)  # the valance
        p.box("Black", B + .02, C0, *sorted((s * (W - .05), s * W)), Z - .17, Z, .008)
        for a, b in ((F - .1, F - .1), ):  # a rail for whoever rides on the step
            p.tube("Steel", [(a, s * 1.36, Z), (b, s * 1.36, 2.3), (b - .3, s * 1.36, 2.36), (b - .42, s * 1.36, Z + .05)], .02, 8)
        p.tube("Black", [(-.72, s * 1.2, 1.15), (1.9, s * 1.2, 1.15)], .05, 10)  # air pipes, and a reservoir
        p.cyl("Black", (.79, s * .98, 1.14), .13, 1.0, "x", seg=18, bevel=.03)
    for x in (C0, C1 - .05):
        low = Z if x < -2 else top - .3
        p.box("Paint", x, x + .05, -W + .03, W - .03, low, 2.55 if x < -2 else 2.66, .006)
        p.box("Paint", x, x + .05, -.13 if x < -2 else -.2, .13 if x < -2 else .2, 2.5, 3.66, .006)
        for s in (-1, 1):
            p.box("Paint", x, x + .05, *sorted((s * .82, s * (W - .03))), Z, 2.68, .006)
            a, b = (.13, 1.24) if x < -2 else (.2, 1.28)
            z = 2.53 if x < -2 else 2.64
            p.box("Paint", x, x + .05, *sorted((s * b, s * (W - .03))), 2.5, 3.66, .006)
            t = [(y_, zz) for y_, zz in ((a, z), (b, z), (b, 3.5), (a, 3.58))]
            n = []
            for i, (u, v) in enumerate(t):  # a window with round corners: its frame
                (pu, pv), (nu, nv) = t[i - 1], t[(i + 1) % 4]
                for k in span(0, 1, .167):
                    d0, d1 = (1 - k) ** 2 * .17, k * k * .17
                    l0, l1 = math.hypot(pu - u, pv - v), math.hypot(nu - u, nv - v)
                    n.append((s * (u + (pu - u) / l0 * d0 + (nu - u) / l1 * d1), v + (pv - v) / l0 * d0 + (nv - v) / l1 * d1))
            for e in (-.012, .062):
                p.tube("Black", [(x + e, *v) for v in n + n[:1]], .026, 6)
            p.prism("Glass", n, x + .02, x + .026, "x")
            p.tube("Black", [(x + (.07 if x > -2 else -.02), s * .72, 3.5), (x + (.09 if x > -2 else -.04), s * .5, 2.9)], .012, 5)
        p.prism("Paint", under_roof(W - .03, W + .03, E, .42, 3.5), x, x + .05)
    p.prism("Paint", arch(W + .04, E, .42, .05, 30), C0 - .16, C1 + .2, sharp=30)
    for s in (-1, 1):
        p.tube("Paint", [(C0 - .16, s * (W + .02), E + .01), (C1 + .2, s * (W + .02), E + .01)], .028, 6)
    p.box("Paint", -2.75, -1.85, -.42, .42, 4.1, 4.17, .02)  # a ventilator in the roof
    p.lathe("Brass", (C1 + .12, .5, 4.0), [(.03, 0), (.035, .2), (.05, .3), (.1, .38), (.085, .385), (.03, .3), (0, .3)], "x", 18, 60)  # the horn
    p.box("Black", C1 + .1, C1 + .22, .46, .54, 3.9, 4.0, .006)
    p.box("Wood", C0 + .05, C1 - .05, -W + .06, W - .06, Z, Z + .05, .004)
    # inside: the desk, its dials and the seat
    p.box("CabBlack", -1.5, -1.0, -.62, .62, Z, 2.56, .04)
    for y in (-.32, 0, .32):
        p.cyl("Steel", (-1.5, y, 2.36), .11, .05, "x", seg=18, bevel=.01)
        p.cyl("White", (-1.53, y, 2.36), .09, .01, "x", seg=18)
    p.tube("Steel", [(-1.6, -.45, 2.1), (-1.75, -.45, 2.5)], .03), p.ball("Red", (-1.76, -.45, 2.52), .05)
    for s in (-1, 1):
        p.box("Leather", -2.5, -2.05, s * .95 - .22, s * .95 + .22, 2.12, 2.22, .04)
        p.cyl("Iron", (-2.28, s * .95, 1.8), .05, .66, seg=10)
    # a lamp on the back of the cab, and lamp irons
    p.cyl("Black", (C0 - .08, 0, 3.78), .14, .2, "x", seg=22, bevel=.03)
    p.lathe("Steel", (C0 - .18, 0, 3.78), [(.11, 0), (.145, 0), (.145, -.03), (.11, -.03)], "x", 24)
    for x in (-1.575, 0, 1.575):
        for s in (-1, 1):
            p.box("Black", x + .70, x + .77, s * .86 - .07, s * .86 + .07, .36, .86, .02)
            p.box("Black", x + .75, x + .79, s * .8 - .03, s * .8 + .03, .6, Z - .05, .006)
            p.box("Black", x - .16, x + .16, *sorted((s * .6, s * .72)), .4, .86, .01)
    p.box("Black", -3.3, -2.4, -.5, .5, .5, 1.3, .05)  # the gearbox
    p.done()
    xs = (-1.575, 0, 1.575)
    for i, x in enumerate(xs):
        wheelset(c, f"Drv{i}", x, R, 9, "WheelPaint", .26, axle=.11)
    j = Part(c, "Drv3", (JACK, 0, R))  # the shaft, with a crank and its balance weight on each end
    j.cyl("Steel", (0, 0, 0), .1, 2.0, "y", seg=14)
    for s in (-1, 1):
        px, pz = (0, -.26) if s > 0 else (-.26, 0)
        a = math.atan2(-pz, -px)
        arm = [(.38 * math.cos(a + t), .38 * math.sin(a + t)) for t in span(-.95, .95, .19)] + \
              [(px + .15 * math.cos(a + PI + t), pz + .15 * math.sin(a + PI + t)) for t in span(-1.1, 1.1, .3)]
        j.prism("WheelPaint", arm, *sorted((s * .92, s * 1.02)), "y", .01)
        j.cyl("Steel", (px, s * 1.1, pz), .075, .26, "y", seg=14, bevel=.012)
    j.done()
    for s, n in ((1, "L"), (-1, "R")):
        r = Part(c, "Coupling" + n, (0, s * 1.11, R))
        for a, b in ((JACK, xs[0]), (xs[0], 0), (0, xs[2])):
            r.box("Red", a, b, -.028, .028, -.058, .058, .012)
            r.box("Groove", a + .2, b - .2, *sorted((s * .027, s * .03)), -.022, .022, 0)
        for x in (JACK,) + xs:
            r.cyl("Red", (x, 0, 0), .125, .09, "y", seg=20, bevel=.012)
            r.cyl("Steel", (x, s * .05, 0), .06, .03, "y", seg=14, bevel=.006)
        r.done()


def m_railcar(c):
    """After the Great Western's streamlined diesel railcars of 1934, from photographs of No. 4 at York. 63 ft 7 in long, here
    shortened like the coaches. Its skin is one surface: at every height a plan with rounded ends, which grows longer towards
    the rails, and over that the roof."""
    W, WAIST, SILL, HEAD, GUT = 1.55, 2.5, 2.62, 3.46, 3.82
    END = [(.48, 8.78), (.62, 8.95), (.85, 9.05), (1.15, 9.02), (1.5, 8.84), (1.9, 8.52), (2.25, 8.14), (2.5, 7.84), (2.62, 7.76), (3.46, 7.46), (3.82, 7.24)]
    FLAT = 6.48  # as far as the sides are straight

    def curve(z):
        """How far out the end stands at this height: a smooth curve through END."""
        k = max(0, min(len(END) - 2, sum(z >= e[0] for e in END) - 1))
        (z0, a), (z1, b) = END[k], END[k + 1]
        g = lambda i: (END[min(i + 1, len(END) - 1)][1] - END[max(i - 1, 0)][1]) / (END[min(i + 1, len(END) - 1)][0] - END[max(i - 1, 0)][0])
        h, t = z1 - z0, (z - z0) / (z1 - z0)
        return a * (1 + 2 * t) * (1 - t) ** 2 + g(k) * h * t * (1 - t) ** 2 + b * t * t * (3 - 2 * t) - g(k + 1) * h * t * t * (1 - t)

    def at(u, v, inn=0.0):
        """u runs along the side to FLAT, across a joint one long, then round the end for another one; v is the height, and above
        the gutter, GUT to GUT + 1, over the roof. inn is how far below the skin."""
        if v <= GUT:
            z, w, e = v, W - .04 * max(0, 1.5 - v), curve(v)
            r, n = .8 + 1.35 * max(0, min(1, (WAIST + .1 - v) / 1.4)) ** .8, 3.0
        else:
            a = (v - GUT) * PI / 2
            z, w, e, r, n = GUT + .47 * math.sin(a), W * max(math.cos(a), 0) ** .8, curve(GUT) - 1.5 * (1 - math.cos(a)) ** 1.15, .8 + .3 * (v - GUT), 3.0 - (v - GUT)
            z -= inn
        r = min(r, e - FLAT - .02)
        w, e = max(w - inn, 0), e - inn
        if u <= FLAT:
            return Vector((u, w, z))
        x1 = e - r
        if u <= FLAT + 1:
            return Vector((FLAT + (x1 - FLAT) * (u - FLAT), w, z))
        t = (u - FLAT - 1) * PI / 2
        return Vector((x1 + r * math.sin(t) ** (2 / n), w * max(math.cos(t), 0) ** (2 / n), z))

    SIDE = [(-3.18, -1.98), (-1.9, -.7), (-.6, .6), (.7, 1.9), (1.98, 3.18), (4.5, 5.44), (5.52, 6.46)]
    wins = sorted(set(SIDE + [(-b, -a) for a, b in SIDE]))
    DOOR = (3.42, 4.28)
    J = FLAT + 1
    QUARTER, FRONT = (J + .06, J + .44), (J + .5, J + .985)  # the panes at each side of the driver, and before them

    def skin(p, sx, sy, us, vs, mat, keep, inn=0.0):
        t = bmesh.new()
        g = [[t.verts.new(Vector((sx * q.x, sy * q.y, q.z))) for q in (at(abs(u), v, inn) for v in vs)] for u in us]
        for i in range(len(us) - 1):
            for k in range(len(vs) - 1):
                if keep((us[i] + us[i + 1]) / 2, (vs[k] + vs[k + 1]) / 2):
                    q = (g[i][k], g[i + 1][k], g[i + 1][k + 1], g[i][k + 1])
                    if len({tuple(round(x, 4) for x in v.co) for v in q}) > 2:
                        t.faces.new(q if (sx * sy > 0) == (inn > 0) else q[::-1])
        bmesh.ops.remove_doubles(t, verts=t.verts[:], dist=.0004)
        bmesh.ops.delete(t, geom=[v for v in t.verts if not v.link_faces], context="VERTS")
        p.take(t, mat, True, False, 42)

    def fine(marks, step):
        out = [marks[0]]
        for a, b in zip(marks, marks[1:]):
            out += span(a, b, step)[1:]
        return out

    us = fine([0, .6, .7, 1.9, 1.98, 3.18, *DOOR, 4.5, 5.44, 5.52, 6.46, FLAT], .7) + span(FLAT, J, .5)[1:]
    us += fine([J, *QUARTER, *FRONT, J + 1], .05)[1:]
    vs = fine([.48, .62, 1.36, 1.795, WAIST, SILL, HEAD, 3.6, GUT], .1)

    def hole(u, v):
        if (u < 4.36 and v < .62) or (4.36 < u < J and v < 1.36):  # the bogies
            return True
        if DOOR[0] < u < DOOR[1] and 1.795 < v < 3.6:
            return True
        return SILL < v < HEAD and any(a < u < b for a, b in [w for w in wins if w[0] > -.7] + [QUARTER, FRONT])

    p = Part(c, "Body")
    us = [u for u in us if not 4.28 < u < 4.5 or True]
    us = sorted(set(us + [4.36]))
    for sx in (-1, 1):
        for sy in (-1, 1):
            skin(p, sx, sy, us, vs, "Paint", lambda u, v: v < WAIST and not hole(u, v))
            skin(p, sx, sy, us, vs, "Cream", lambda u, v: v > WAIST and not hole(u, v))
            skin(p, sx, sy, us, vs, "Cream", lambda u, v: not hole(u, v) and v > 1.4, .05)
            skin(p, sx, sy, us, span(GUT, GUT + 1, .07), "LampBody", lambda u, v: True)
            skin(p, sx, sy, us, span(GUT, GUT + 1, .07), "White", lambda u, v: True, .05)
            on = lambda u, v, out=.008: (lambda q: (sx * q.x, sy * q.y, q.z))(at(u, v, -out))
            run = span(0, FLAT, 1.6) + [J] + span(J, J + 1, .06)[1:]
            for v, r in ((WAIST, .016), (WAIST - .07, .007)):  # gold along the waist, and round the front
                p.tube("Lining", [on(u, v, .004) for u in run], r, 5)
            p.tube("RoofGrey", [on(u, GUT, .015) for u in run], .025, 6)
            # down the corner of the nose, and along above the wheels
            down = [(J + .62 * ((WAIST - .07 - v) / (WAIST - .57)) ** .75, v) for v in span(WAIST - .08, .5, .03)]
            for e in (0, .035):
                p.tube("Lining" if e == 0 else "Groove", [on(u + e, v, .012) for u, v in down], .014, 5)
            p.tube("Lining", [on(u, 1.44 - (.9 * max(0, (u - J) / .5) ** 1.6), .004) for u in span(0, FLAT, 1.3) + span(FLAT, J, .5)[1:] + span(J, J + .5, .05)[1:]], .012, 5)
            # the driver's panes, in a polished frame
            for a, b in (QUARTER, FRONT):
                m, h = .035, .05
                glass = bmesh.new()
                g = [[glass.verts.new(Vector(on(u, v, -.02))) for v in span(SILL, HEAD, .1)] for u in span(a, b, .04)]
                for i in range(len(g) - 1):
                    for k in range(len(g[0]) - 1):
                        q = (g[i][k], g[i + 1][k], g[i + 1][k + 1], g[i][k + 1])
                        glass.faces.new(q if sx * sy < 0 else q[::-1])
                p.take(glass, "Glass", True, False, 180)
                loop = [(u, SILL) for u in span(a + m, b - m, .04)] + [(b - m * .3, SILL + h * .3)] + [(b, v) for v in span(SILL + h, HEAD - h, .1)] + [(b - m * .3, HEAD - h * .3)]
                loop += [(u, HEAD) for u in span(b - m, a + m, .04)] + [(a + m * .3, HEAD - h * .3)] + [(a, v) for v in span(HEAD - h, SILL + h, .1)] + [(a + m * .3, SILL + h * .3)]
                p.tube("Steel", [on(u, v, .004) for u, v in loop + loop[:1]], .024, 6)
            if sy > 0:  # a wiper to the front pane on the driver's side
                p.tube("Black", [on(J + .8, SILL + .02, .03), on(J + .68, HEAD - .25, .03)], .012, 5)
            # the edges of the opening over the bogie
            for a, b in (((4.36, .5), (4.36, 1.36)), ((4.36, 1.36), (J, 1.36)), ((J, 1.36), (J, .5))):
                p.tube("Paint", [on(a[0] + (b[0] - a[0]) * k, a[1] + (b[1] - a[1]) * k, -.02) for k in span(0, 1, .1)], .03, 6)
            # the buffers stand clear of the nose on brackets; a shrouded stock and a small head
            y, z = sy * .98, 1.2
            p.box("Black", *sorted((sx * 8.3, sx * 8.94)), y - .19, y + .19, z - .2, z + .2, .03)
            p.lathe("Black", (sx * 8.9, y, z), [(.14, 0), (.14, sx * .2), (.12, sx * .23), (0, sx * .23)], "x", 20)
            p.lathe("Steel", (sx * 9.1, y, z), [(.06, 0), (.06, sx * .12), (.17, sx * .14), (.175, sx * .18), (.1, sx * .2), (0, sx * .205)], "x", 24)
            p.cyl("White", on(J + .78, .72, .02), .075, .05, "x", seg=16, bevel=.012)
        # a lamp low on the nose, and a pair of horns on the roof above the driver
        x = sx * (curve(1.72) + .02)
        p.cyl("LampBody", (x - sx * .04, 0, 1.72), .16, .2, "x", seg=24, bevel=.03)
        p.lathe("Steel", (x + sx * .06, 0, 1.72), [(.115, 0), (.155, 0), (.155, sx * .03), (.115, sx * .03)], "x", 24)
        p.box("Black", *sorted((sx * 8.75, sx * 9.16)), -.05, .05, 1.02, 1.1, .015)  # a hook that is hardly ever used
        for y, n in ((.13, 1.0), (-.13, .8)):
            p.lathe("Steel", (sx * 6.45, y, 4.36), [(.028, 0), (.032, sx * .34 * n), (.05, sx * .5 * n), (.1, sx * .6 * n), (.085, sx * .605 * n), (.028, sx * .5 * n), (0, sx * .5 * n)], "x", 18, 60)
            p.box("Black", *sorted((sx * 6.44, sx * 6.52)), y - .03, y + .03, 4.24, 4.36, .006)
    for s in (-1, 1):
        o = s * W
        for a, b in wins:
            frame(p, "Cream", a, b, SILL, HEAD, *sorted((s * (W - .05), s * (W + .004))), .07, .035)
            p.box("Steel", a + .05, b - .05, *sorted((s * (W - .035), s * (W - .015))), 3.17, 3.19, .003)  # the top slides
            p.box("Glass", a + .03, b - .03, *sorted((s * (W - .03), s * (W - .025))), SILL + .02, HEAD - .02, 0)
        for x in (-DOOR[0], DOOR[1]):  # the frame of each doorway
            a = x - .86 if x > 0 else x - .86
            for e in (a, x):
                p.box("Cream", e - .012, e + .012, *sorted((s * (W - .07), s * (W + .002))), WAIST, 3.61, .003)
                p.box("Groove", e - .008, e + .008, *sorted((s * (W - .07), s * (W + .002))), 1.79, WAIST, 0)
        # doors: hinged like those of the coaches, in the same places
        for n, a in ((1, -DOOR[1]), (2, DOOR[0])):
            d = Part(c, f"Door{n}{'R' if s < 0 else 'L'}", (a, s * W, 0))
            w, y = .854, sorted((-s * .06, 0))
            d.box("Paint", .006, w, *y, 1.8, WAIST, .006)
            d.box("Cream", .006, w, *y, WAIST, SILL + .02, .004)
            d.box("Cream", .006, w, *y, HEAD - .02, 3.595, .004)
            d.box("Cream", .006, .1, *y, SILL, HEAD, .004), d.box("Cream", w - .1, w, *y, SILL, HEAD, .004)
            frame(d, "Cream", .09, w - .09, SILL, HEAD, *sorted((-s * .05, s * .003)), .07, .03)
            d.box("Glass", .1, w - .1, *sorted((-s * .03, -s * .025)), SILL + .01, HEAD - .01, 0)
            d.box("Lining", .006, w, *sorted((0, s * .012)), WAIST - .012, WAIST + .012, .003)
            d.tube("Brass", [(w - .1, 0, 2.2), (w - .1, s * .05, 2.2), (w - .24, s * .05, 2.2)], .016, 6)
            d.done()
            p.tube("Brass", [(a + .97, o, 2.0), (a + .97, o + s * .06, 2.03), (a + .97, o + s * .06, 2.9), (a + .97, o, 2.93)], .014, 6)
            p.box("Black", a + .05, a + .81, *sorted((s * (W - .03), s * (W + .1))), 1.0, 1.04, .008)
        # the skirts between the wheels are panels, with grilles for the engines behind them
        for x in (-3.3, -2.2, -1.1, 0, 1.1, 2.2, 3.3):
            p.box("Groove", x - .007, x + .007, *sorted((s * (W - .035), s * (W - .005))), .64, 1.4, 0)
        for m in (-1.65, 1.65):
            for x in (m - .28, m + .28):
                p.box("Groove", x - .21, x + .21, *sorted((s * (W - .03), s * (W - .012))), .78, 1.28, 0)
                for z in span(.8, 1.24, .062):
                    p.box("Paint", x - .21, x + .21, *sorted((s * (W - .02), s * (W + .008))), z, z + .022, .003)
        p.box("Black", -4.3, 4.3, *sorted((s * (W - .3), s * (W - .2))), .8, 1.5, .01)
        for x0, x1, m in ((-6.9, 6.9, 3.5),):
            p.tube("Steel", [(x0, s * 1.2, 3.55), (x1, s * 1.2, 3.55)], .018)
        for k in range(8):  # seats in pairs at every window, as the passengers know them
            x = (-6.51, -5.04, -2.66, -1.19, 1.19, 2.66, 5.04, 6.51)[k]
            way = 1 if k % 2 == 0 else -1
            way = way if s < 0 else -way
            q0, q1 = sorted((s * .42, s * 1.42))
            m = x - .4 * way
            p.box("Seat", m - .2, m + .2, q0, q1, 2.2, 2.36, .05)
            p.box("Steel", m - .15, m + .15, q0 + .1, q1 - .1, 1.79, 2.2, .02)
            p.box("Seat", *sorted((m - way * .2, m - way * .3)), q0, q1, 2.26, 2.98, .05)
    # the engines, one on each side, and their works
    for s in (-1, 1):
        p.box("Iron", s * .1 - .9, s * .1 + .9, *sorted((s * .5, s * 1.15)), .62, 1.3, .06)
        p.cyl("Iron", (s * 2.2, s * .8, .9), .12, 2.0, "x", seg=14)
        p.cyl("Black", (-s * 2.3, s * .7, .98), .24, 1.5, "x", seg=18, bevel=.04)
    p.box("Black", -7.6, 7.6, -1.2, 1.2, 1.38, 1.5, .01)
    p.box("Wood", -7.5, 7.5, -W + .08, W - .08, 1.72, 1.79, 0)
    p.box("Leather", -6.9, 6.9, -.3, .3, 1.79, 1.796, 0)
    for s in (-1, 1):  # behind each driver a partition, half glass, and before them the desk
        for sy in (-1, 1):
            p.box("Cream", *sorted((s * 6.95, s * 6.99)), *sorted((sy * .36, sy * 1.46)), 1.79, 2.62, .006)
        p.box("CabBlack", *sorted((s * 7.3, s * 7.58)), -1.0, 1.0, 1.79, 2.5, .04)
        p.box("Leather", *sorted((s * 7.0, s * 7.14)), .3, .7, 2.1, 2.2, .03)
        p.lathe("Steel", (s * 7.28, .5, 2.52), [(.13, 0), (.15, .012), (.13, .024), (.12, .012), (.13, 0)], "z", 20, 60)
    for x in span(-6.0, 6.0, 1.5):
        p.cyl("Lamp", (x, 0, 4.2), .12, .03, seg=14)
    for x in span(-5.25, 5.25, 1.5):  # ventilators along the ridge, low and smooth
        p.lathe("LampBody", (x, 0, 4.27), [(.17, 0), (.16, .05), (.1, .09), (0, .1)], "z", 20, 60)
    p.done()
    for i, x in enumerate((-5.6, 5.6)):
        b = Part(c, f"Bogie{i}", (x, 0, 0))
        b.box("Black", -.25, .25, -1.1, 1.1, .7, .98, .03)
        for s in (-1, 1):
            y = s * 1.1
            b.prism("Black", [(-1.42, .5), (-1.36, .8), (-.6, .84), (-.45, 1.02), (.45, 1.02), (.6, .84), (1.36, .8), (1.42, .5), (1.0, .46), (.7, .62), (.42, .4), (-.42, .4), (-.7, .62), (-1.0, .46)], y - .035, y + .035, "y", .008)
            for xx in (-1.15, 1.15):
                b.box("Black", xx - .17, xx + .17, *sorted((y, s * 1.3)), .34, .72, .03)
                b.cyl("Iron", (xx, s * 1.3, .53), .11, .05, "y", seg=16, bevel=.012)
            for xx in (-.24, .24):
                b.lathe("Black", (xx, s * 1.18, .46), [(.1 if k % 2 else .07, k * .03) for k in range(14)], "z", 12, 80)
            b.box("Black", -.4, .4, *sorted((s * 1.08, s * 1.3)), .36, .44, .012)
        o = b.done()
        for j, xx in enumerate((-1.15, 1.15)):
            wheelset(c, f"Axle{i}{j}", xx, .53, 0, "Wheel", parent=o, disc=True)


def m_grinding_coach(c):
    """After the rail grinding train of the Nederlandse Spoorwegen, photographed at Maartensdijk (Het Utrechts Archief 169700 to
    169702, and 168389 for the inside): an old carriage with the stones hung between its bogies, each in a hood, and a water pipe
    along the side with a hose to every one. The stones are parts of their own, let down to work."""
    L, W, Z0, SILL, TOP = 7.0, 1.5, 1.42, 2.5, 3.72
    p = Part(c, "Body")
    p.box("Black", -L, L, -W + .1, W - .1, 1.28, 1.42, .01)
    doors = ((-6.55, -5.45), (5.45, 6.55))
    wins = []  # ten windows a side, in pairs
    for k in range(5):
        m = -4.2 + k * 2.1
        wins += [(m - .78, m - .06), (m + .06, m + .78)]
    for s in (-1, 1):
        y = sorted((s * (W - .07), s * W))
        o = s * W
        skin = sorted((o, o + s * .03))
        p.box("Paint", -L, L, *y, Z0, SILL, .01)
        p.box("Paint", -L, L, *y, 3.52, TOP, .008)
        edges = [-L] + sorted(v for q in wins + list(doors) for v in q) + [L]
        for a, b in zip(edges[::2], edges[1::2]):
            p.box("Paint", a, b, *y, SILL - .02, 3.54, .006)
        for x in span(-5.3, 5.3, .145):  # upright boards below the windows, with a dark line between
            p.box("Groove", x - .007, x + .007, *sorted((o, o + s * .004)), Z0 + .1, SILL - .08, 0)
        p.box("Paint", -L, L, *skin, SILL - .07, SILL, .01)
        p.box("Paint", -L, L, *skin, Z0, Z0 + .09, .01)
        glass = sorted((s * (W - .05), s * (W - .045)))
        for a, b in wins:
            frame(p, "Teak", a, b, SILL, 3.24, *sorted((s * (W - .055), s * (W - .004))), .05, .05)
            frame(p, "Teak", a, b, 3.22, 3.53, *sorted((s * (W - .055), s * (W - .004))), .03, .04)
            p.box("Glass", a + .03, b - .03, *glass, SILL + .03, 3.5, 0)
        for a, b in doors:  # a pair of narrow doors at each end
            m = (a + b) / 2
            for e, g in ((a, m), (m, b)):
                p.box("Paint", e + .01, g - .01, *sorted((s * (W - .09), s * (W - .03))), Z0, 3.53, .006)
                frame(p, "Teak", e + .09, g - .09, 2.55, 3.4, *sorted((s * (W - .035), s * (W - .02))), .04, .04)
                p.box("Glass", e + .12, g - .12, *sorted((s * (W - .03), s * (W - .026))), 2.58, 3.37, 0)
            p.cyl("Brass", (m + .06, s * (W - .02), 2.3), .03, .05, "y", seg=10)
            for x in (a - .07, b + .07):
                p.tube("Brass", [(x, o, 1.9), (x, o + s * .07, 1.93), (x, o + s * .07, 2.95), (x, o, 2.98)], .016, 6)
            for z, d in ((.58, .16), (.96, .1), (1.3, .05)):  # three deep steps
                p.box("WoodGrey", a, b, *sorted((s * (W - .28), s * (W + d))), z, z + .05, .006)
            for x in (a + .06, b - .06):
                p.box("Black", x - .02, x + .02, *sorted((s * (W - .2), s * (W - .16))), .6, 1.3, .004)
        p.box("Black", -L, L, *sorted((s * (W - .2), s * (W - .12))), 1.05, 1.42, .01)
        p.box("RoofBlack", -L - .03, L + .03, *sorted((o, o + s * .05)), TOP - .02, TOP + .03, .008)
        for m, e, g in (("Black", .005, .014), ("PaperCream", .009, 0)):
            p.text(m, "RAIL GRINDING TRAIN", (-s * g, s * (W + e), 1.98 - g), .25, s)
        # the water main, hung along the frame, and the brackets that hold it
        p.tube("Steel", [(-3.15, s * 1.33, 1.12), (3.15, s * 1.33, 1.12)], .05, 10)
        for x in (-2.95, 0, 2.95):
            p.box("Black", x - .04, x + .04, *sorted((s * 1.2, s * 1.36)), 1.1, 1.32, .006)
    for d in (-1, 1):
        x = d * L
        half = [(W * math.cos(t), TOP + .5 * math.sin(t)) for t in span(0, PI, PI / 24)]
        p.prism("Paint", half + [(-W, Z0), (W, Z0)], *sorted((x, x - d * .07)), "x", .008)
        for y in (-.85, .85):  # end windows, to look out along the line
            p.box("Teak", *sorted((x, x + d * .03)), y - .34, y + .34, 2.5, 3.44, .01)
            p.box("Glass", *sorted((x + d * .03, x + d * .036)), y - .28, y + .28, 2.56, 3.38, 0)
        for y in span(-1.35, 1.35, .15):
            p.box("Groove", *sorted((x, x + d * .004)), y - .007, y + .007, Z0 + .1, 2.44, 0)
        p.box("Teak", *sorted((x, x + d * .035)), -.34, .34, 1.5, 3.44, .01)
        buffers(p, x, d, 1.2, "Black", 1.35)
        p.tube("Rubber", [(x + d * .02, -.62, 1.5), (x + d * .25, -.62, 1.5), (x + d * .36, -.62, 1.3), (x + d * .4, -.62, 1.0)], .06, 8)
        p.cyl("LampBody", (x + d * .08, 0, 3.72), .12, .2, "x", seg=18, bevel=.02)
        p.cyl("Lamp", (x + d * .19, 0, 3.72), .09, .02, "x", seg=18)
    p.prism("RoofBlack", dome(W + .05, TOP, .55, .05), -L - .07, L + .07, "x", 0, 40)
    for x in (-5.2, -2.6, 0, 2.6, 5.2):
        p.lathe("RoofBlack", (x, 0, TOP + .58), [(.1, 0), (.1, .08), (.2, .1), (.2, .14), (.08, .2), (0, .22)], "z", 18, 50)
    p.cyl("RoofBlack", (-4.0, .6, TOP + .72), .07, .55, seg=12), p.lathe("RoofBlack", (-4.0, .6, TOP + 1.0), [(.13, 0), (.13, .03), (.02, .12), (0, .12)], "z", 14)
    # inside: the jacks that press the stones down, as they stand in the real one, and the pipes between them
    p.box("WoodGrey", -L + .08, L - .08, -W + .08, W - .08, 1.7, 1.76, 0)
    p.prism("White", dome(W - .03, TOP - .04, .5, .02), -L + .07, L - .07, "x", 0, 40)
    for x in (-2.7, -.9, .9, 2.7):
        for s in (-1, 1):
            p.cyl("Iron", (x, s * .88, 2.2), .24, .9, seg=20, bevel=.03)
            p.cyl("Steel", (x, s * .88, 2.95), .06, .7, seg=10)
            p.tube("Rubber", [(x, s * .7, 2.45), (x, s * .35, 2.35), (x, 0, 2.5)], .035, 6)
        p.cyl("Iron", (x, 0, 2.3), .1, 1.1, seg=14)
    p.tube("Iron", [(-3.2, 0, 2.55), (3.2, 0, 2.55)], .1, 12)
    for x in (-3.6, 3.6):
        p.cyl("Lamp", (x, 0, 4.12), .12, .03, seg=14)
    p.done()
    for i, x in enumerate((-4.95, 4.95)):
        b = Part(c, f"Bogie{i}", (x, 0, 0))
        truck_frame(b, (-1.2, 1.2))
        o = b.done()
        for j, q in enumerate((-1.2, 1.2)):
            wheelset(c, f"Axle{i}{j}", q, .53, 0, "Wheel", parent=o, disc=True)
    # two sets of stones on each side
    for i, at in enumerate((-1.5, 1.5)):
        g = Part(c, f"Grinder{i}", (at, 0, 0))
        for s in (-1, 1):
            y = s * .87
            g.box("Steel", -1.3, 1.3, *sorted((s * .8, s * .95)), .74, 1.0, .01)  # the beam, with its ribs in triangles
            for z in (.72, 1.0):
                g.box("Steel", -1.32, 1.32, *sorted((s * .78, s * 1.06)), z, z + .03, .005)
            for k in range(4):
                a = -1.3 + k * .65
                g.tube("Steel", [(a, s * 1.0, .75), (a + .325, s * 1.0, .99), (a + .65, s * 1.0, .75)], .018, 4)
            for k, x in enumerate((-1.02, -.34, .34, 1.02)):
                g.lathe("Ash", (x, y, .235), [(.06, -.1), (.215, -.1), (.215, .1), (.06, .1)], "y", 30, 50)
                g.cyl("Steel", (x, y + s * .1, .235), .1, .05, "y", seg=16, bevel=.01)
                for a in span(0, TAU - TAU / 5, TAU / 5):
                    g.ball("Iron", (x + .065 * math.cos(a), y + s * .13, .235 + .065 * math.sin(a)), .016, sub=1)
                hood = [(x + .27 * math.cos(t), .235 + .27 * math.sin(t)) for t in span(-.25, PI + .25, .22)]
                back = [(x + .245 * math.cos(t), .235 + .245 * math.sin(t)) for t in span(-.25, PI + .25, .22)][::-1]
                g.prism("Iron", hood + back, *sorted((s * .74, s * 1.06)), "y", 0, 50)
                g.box("Iron", x - .05, x + .05, *sorted((s * .8, s * .95)), .48, .75, .008)
                g.tube("Rubber", [(x + .1, s * 1.3, 1.08), (x + .14, s * 1.24, .85), (x + .05, s * 1.1, .7), (x + .06, s * 1.0, .5)], .03, 7)
            for x in (-.68, 0, .68):  # blocks of stone clamped between the wheels
                g.box("Ash", x - .07, x + .07, *sorted((s * .79, s * .95)), .02, .34, .01)
                g.box("Steel", x - .09, x + .09, *sorted((s * .77, s * 1.0)), .34, .5, .01)
                g.cyl("Iron", (x, s * 1.02, .42), .035, .08, "y", seg=6)
        g.box("Black", -.15, .15, -.8, .8, .78, .95, .01)
        g.done()


def m_water_tank(c):
    """The water carrier of the same train: the tender of a withdrawn engine, its tank built up with round corners and grey as lead."""
    L, M = 4.2, "TankPaint"
    xs = (2.95, 1.35, -1.35, -2.95)
    p = Part(c, "Body")
    for s in (-1, 1):
        p.box("Black", -L, L, *sorted((s * 1.22, s * 1.3)), 1.1, 1.42, .01)
        for z in (1.1, 1.39):
            p.box("Black", -L, L, *sorted((s * 1.2, s * 1.38)), z, z + .03, .004)
        p.rivets("Black", [(x, s * 1.3, 1.26) for x in span(-L + .15, L - .1, .3)], (0, s, 0), .018)
    p.box("Black", -L, L, -1.34, 1.34, 1.42, 1.5, .01)
    truck_frame(p, xs[:2]), truck_frame(p, xs[2:])
    # the tank: a tall middle with lower ends, all with rounded edges
    def loaf(w, z0, z1, r):
        q = [(-w, z0), (w, z0)]
        q += [(w - r + r * math.cos(t), z1 - r + r * math.sin(t)) for t in span(0, PI / 2, PI / 12)]
        return q + [(-w + r + r * math.cos(t), z1 - r + r * math.sin(t)) for t in span(PI / 2, PI, PI / 12)]
    p.prism(M, loaf(1.36, 1.5, 2.95, .42), -4.0, 4.0, "x", .09)
    p.prism(M, loaf(1.36, 1.5, 3.72, .3), -2.9, 2.9, "x", .07)
    for s in (-1, 1):
        o = s * 1.36
        for x in (-1.95, -.98, 0, .98, 1.95):  # seams, double riveted
            p.rivets(M, [(x + e, o, z) for e in (-.05, .05) for z in span(1.62, 3.36, .13)], (0, s, 0), .014)
        p.rivets(M, [(x, o, z) for x in span(-2.8, 2.8, .14) for z in (1.58, 2.5)], (0, s, 0), .014)
        for m, e, g in (("Black", .006, .014), ("White", .01, 0)):
            p.text(m, "WATER", (-s * g, s * (1.36 + e), 2.86 - g), .36, s)
            p.text(m, "FOR THE RAIL GRINDER", (-s * g * .6, s * (1.36 + e), 2.16 - g * .6), .13, s)
        for d in (-1, 1):
            p.tube("White", [(d * 3.1, s * 1.43, 1.5), (d * 3.1, s * 1.45, 3.3), (d * 2.8, s * 1.15, 3.95), (d * 1.9, s * 1.1, 3.95), (d * 1.8, s * 1.1, 3.7)], .022, 6)
        p.tube("Black", [(-3.9, s * 1.1, .96), (3.9, s * 1.1, .96)], .04, 8)
    for x in (-3.5, 3.5):
        p.lathe(M, (x, 0, 2.95), [(.3, 0), (.3, .1), (.33, .11), (.33, .15), (.08, .2), (0, .2)], "z", 24, 40)
    p.lathe(M, (0, 0, 3.72), [(.36, 0), (.36, .13), (.4, .14), (.4, .19), (.1, .24), (0, .24)], "z", 30, 40)
    p.box("WoodGrey", -2.6, -.5, -.28, .28, 3.74, 3.78, .005), p.box("WoodGrey", .5, 2.6, -.28, .28, 3.74, 3.78, .005)
    for d in (-1, 1):
        buffers(p, d * L, d, 1.2, "Black", 1.35)
        for z in span(1.7, 2.7, .25):
            p.box("Iron", *sorted((d * 4.0, d * 4.12)), .5, .84, z, z + .025, .003)
        for y in (.5, .84):
            p.tube("Iron", [(d * 4.1, y, 1.5), (d * 4.1, y, 2.95)], .018, 5)
        p.tube("Rubber", [(d * 4.02, -.62, 1.7), (d * 4.35, -.62, 1.62), (d * 4.5, -.62, 1.35), (d * 4.58, -.62, 1.0)], .06, 8)
    p.done()
    for i, x in enumerate(xs):
        wheelset(c, f"Axle{i}", x, .53, 9, "Wheel")


def handwheel(p, mat, at, r, axis="y"):
    """A spoked handwheel, facing along y or x."""
    x, y, z = at
    put = (lambda a, b: (x + a, y, z + b)) if axis == "y" else (lambda a, b: (x, y + a, z + b))
    p.tube(mat, [put(r * math.cos(t), r * math.sin(t)) for t in span(0, TAU, TAU / 20)], r * .11, 6)
    for k in range(5):
        t = TAU * k / 5
        p.tube(mat, [put(0, 0), put(r * .5 * math.cos(t + .25), r * .5 * math.sin(t + .25)), put(r * math.cos(t), r * math.sin(t))], r * .08, 5)
    p.cyl("Iron", (x, y, z), r * .2, .07, axis, seg=12)


def gear(p, mat, at, r, w, teeth, spokes=6):
    """An open gear wheel lying across y."""
    x, y, z = at
    p.lathe(mat, at, [(r * .84, -w / 2), (r * .97, -w / 2), (r * .97, w / 2), (r * .84, w / 2), (r * .84, -w / 2)], "y", 40, 50)
    for k in range(teeth):
        t = TAU * k / teeth
        rot = Matrix.Rotation(-t, 4, "Y")
        b = bmesh.new()
        bmesh.ops.create_cube(b, size=1)
        b.transform(Matrix.Translation(at) @ rot @ Matrix.Translation((r * .99, 0, 0)) @ Matrix.Diagonal((r * .09, w, TAU * r / teeth * .5, 1)))
        p.take(b, mat, False)
    for k in range(spokes):
        t = TAU * k / spokes
        p.tube(mat, [(x, y, z), (x + r * .86 * math.cos(t), y, z + r * .86 * math.sin(t))], r * .07, 6)
    p.cyl(mat, at, r * .2, w * 1.3, "y", seg=18, bevel=.01)


def m_ballast_hopper(c):
    """After British Railways' "Dogfish" hoppers Nos. 983290 and 993592 at Dunster. The wheelbase, 14 ft, is painted on the side."""
    L, M = 3.75, "BrakeGrey"
    p = Part(c, "Body")
    chassis(p, L, (2.45, -2.45), brake=False)
    X, W = -.25, 1.38  # the hopper sits towards one end, to leave room for the man who works the doors
    t = bmesh.new()
    top, mid, low, foot = 3.34, 2.95, 2.2, 1.42
    def v(*q):
        return t.verts.new((X + q[0], q[1], q[2]))
    sides = []
    for s in (-1, 1):
        sides.append([v(-3.0, s * W, top), v(3.0, s * W, top), v(3.0, s * W, mid), v(2.2, s * W, low), v(-2.2, s * W, low), v(-3.0, s * W, mid), v(1.25, s * .6, foot), v(-1.25, s * .6, foot)])
    a, b = sides
    for q in sides:
        t.faces.new(q[:6]), t.faces.new((q[4], q[3], q[6], q[7]))
    for i, j in ((0, 1), (1, 2), (0, 5), (6, 7)):
        t.faces.new((a[i], a[j], b[j], b[i]))
    for i, j, k in ((2, 3, 6), (5, 4, 7)):
        t.faces.new((a[i], a[k], b[k], b[i])), t.faces.new((a[i], a[j], a[k])), t.faces.new((b[i], b[j], b[k]))
    p.take(t, M, False, True)
    for s in (-1, 1):
        o = s * W
        p.box("Iron", X - 3.05, X + 3.05, *sorted((o - s * .04, o + s * .05)), top - .03, top + .05, .008)
        p.box("Iron", *sorted((X + s * 2.97, X + s * 3.06)), -W, W, top - .03, top + .05, .008)
        for x in (-1.5, -.1, 1.3):  # ribs down the side, and struts under the slope
            p.box(M, X + x - .07, X + x + .07, *sorted((o, o + s * .05)), low - .08, top, .008)
            p.prism("Black", [(s * (W + .02), low), (s * (W - .06), low), (s * .72, 1.5), (s * .8, 1.45)], X + x - .025, X + x + .025, "x")
            p.box("Black", X + x - .05, X + x + .05, *sorted((s * .95, s * 1.1)), 1.3, 1.78, .008)
        for x in (-3.0, -2.25, 2.25, 3.0):  # the legs it stands on
            p.box("Black", X + x - .05, X + x + .05, *sorted((s * 1.12, s * 1.24)), 1.3, mid if abs(x) > 2.5 else low + .05, .008)
        for d in (-1, 1):
            p.tube("Black", [(X + d * 3.0, s * 1.15, 1.35), (X + d * 2.3, s * 1.0, 2.15)], .035, 5)
        # chutes between the wheels, brown with stone dust
        p.prism("Iron", [(s * .3, 1.2), (s * .36, 1.24), (s * 1.3, .74), (s * 1.26, .68)], X - 1.25, X + 1.25, "x")
        for x in span(-1.15, 1.15, .23):
            p.prism("Iron", [(s * .36, 1.25), (s * 1.28, .76), (s * 1.28, .74), (s * .36, 1.23)], X + x - .012, X + x + .012, "x")
        for x in (-1.32, 1.32):
            p.box("Black", X + x - .05, X + x + .05, *sorted((s * 1.05, s * 1.2)), .6, 1.05, .008)
        handwheel(p, "White", (-s * 3.2, s * 1.36, .92), .24)
        p.box("WoodGrey", 2.95, 3.65, *sorted((s * 1.2, s * 1.48)), .6, .65, .008)
        for x in (3.05, 3.55):
            p.box("White", x - .03, x + .03, *sorted((s * 1.3, s * 1.34)), .6, 1.05, .004)
        p.tube("White", [(3.68, s * 1.2, 1.35), (3.68, s * 1.2, 2.55), (3.68, s * .75, 2.55), (3.68, s * .75, 1.35)], .028, 6)
        p.tube("White", [(2.98, s * 1.24, 1.35), (2.98, s * 1.24, 2.5), (3.2, s * 1.24, 2.62), (3.3, s * 1.24, 2.4), (3.3, s * 1.24, 1.35)], .028, 6)
    p.box("WoodGrey", 2.85, 3.75, -1.25, 1.25, 1.32, 1.38, .006)
    for y in (-.7, 0, .7):  # three wheels for three sets of doors
        p.cyl("Iron", (3.1, y, 1.85), .035, 1.0, seg=10)
        handwheel(p, "White", (3.16, y, 2.35), .3, "x")
    for s in (-1, 1):  # between the ribs, which are not the same on both sides
        for words, x, z, h in (("BALLAST", .35, 2.86, .17), ("24 Tons", -2.45, 2.98, .11)):
            p.text("Black", words, (x - s * h * .07, s * (W + .011), z - h * .07), h, s)
            p.text("White", words, (x, s * (W + .014), z), h, s)
    p.box("Ballast", X - 2.85, X + 2.85, -W + .08, W - .08, 3.0, 3.3, .05)
    r = random.Random(3)
    for i in range(330):
        x, y = r.uniform(-2.8, 2.8), r.uniform(-1.24, 1.24)
        p.ball("Ballast", (X + x, y, 3.28 + .33 * (1 - (y / 1.35) ** 2) * (1 - (x / 2.95) ** 4) + r.uniform(-.04, .05)), r.uniform(.07, .14), (1, r.uniform(.6, 1), r.uniform(.55, .9)), 1, .25, i)
    p.done()
    for i, x in enumerate((2.45, -2.45)):
        wheelset(c, f"Axle{i}", x, .53, 8, "Wheel")


def m_steam_crane(c):
    """After Ransomes & Rapier's steam breakdown cranes, from photographs of 81S and of those at the Nene Valley and Severn Valley
    Railways. The top turns about the origin; the jib is hinged at (1.0, 0, 2.5), points along +X, and its rope falls at 10.4."""
    L, M = 4.2, "PillarRed"
    xs = (2.25, .75, -.75, -2.25)
    p = Part(c, "Body")
    for s in (-1, 1):  # deep plate girders, with ribs and rows of rivets
        o = s * 1.28
        p.box(M, -L, L, *sorted((o - s * .07, o)), .98, 1.6, .012)
        for z in (.98, 1.57):
            p.box(M, -L, L, *sorted((o - s * .1, o + s * .1)), z, z + .04, .006)
        for x in span(-L + .15, L - .15, .78):
            p.box(M, x - .02, x + .02, *sorted((o, o + s * .09)), 1.0, 1.58, .004)
        p.rivets(M, [(x, o, z) for x in span(-L + .1, L - .1, .14) for z in (1.06, 1.52)], (0, s, 0), .014)
        for x in xs:
            p.box("Black", x - .17, x + .17, *sorted((s * 1.05, s * 1.34)), .36, .74, .03)
            p.box("Black", x - .1, x + .1, *sorted((s * 1.33, s * 1.37)), .42, .62, .012)
            for k in range(4):
                h = .5 - .1 * k
                q = span(-h, h, h / 3)
                leaf = [(x + t, .78 - k * .03 + .3 * t * t) for t in q]
                p.prism("Black", [(u, z + .026) for u, z in leaf] + leaf[::-1], s * 1.24 - .05, s * 1.24 + .05, "y", 0)
        for x in (-3.45, 0, 3.45):  # the ends of the outriggers, pushed in, and their jacks
            p.box("PaperCream", x - .2, x + .2, *sorted((s * .9, s * 1.44)), 1.1, 1.4, .02)
            p.cyl("Steel", (x, s * 1.36, .88), .07, .45, seg=12)
            p.cyl("Iron", (x, s * 1.36, .64), .17, .06, seg=18, bevel=.01)
        handwheel(p, "White", (1.5, s * 1.42, 1.28), .17)
        handwheel(p, "White", (-1.5, s * 1.42, 1.28), .17)
    p.box(M, -L, L, -1.3, 1.3, 1.58, 1.64, .01)
    for y in (-.5, .5):
        p.box("Black", -L, L, y - .05, y + .05, .9, 1.58, .01)
    for x, d in ((L, 1), (-L, -1)):
        buffers(p, x, d, 1.2, "Red", 1.33)
        p.box("Red", *sorted((x, x + d * .1)), -1.36, 1.36, .9, 1.62, .012)
    p.cyl("Iron", (0, 0, 1.7), 1.2, .14, seg=48, bevel=.015)
    for k in range(64):  # the ring it turns on, with teeth
        t = TAU * k / 64
        b = bmesh.new()
        bmesh.ops.create_cube(b, size=1)
        b.transform(Matrix.Rotation(t, 4, "Z") @ Matrix.Translation((1.22, 0, 1.7)) @ Matrix.Diagonal((.07, .06, .11, 1)))
        p.take(b, "Iron", False)
    p.done()
    for i, x in enumerate(xs):
        wheelset(c, f"Axle{i}", x, .53, 8, "Wheel")

    t = Part(c, "CraneTop", (0, 0, 1.78))
    t.box(M, -3.0, 1.35, -1.12, 1.12, 0, .16, .02)
    t.box("Black", -3.15, -1.5, -1.24, 1.24, .02, .62, .03)  # balance weights
    for s in (-1, 1):
        for x in (-2.7, -2.1):
            t.box("Black", x - .22, x + .22, *sorted((s * 1.24, s * 1.3)), .1, .55, .02)
    # the boiler house: a steel cab with round windows behind, a hipped roof and a stubby funnel
    t.box(M, -3.05, -1.45, -1.16, 1.16, .6, 2.0, .015)
    roof = [(1.16, 2.0), (1.0, 2.34), (.62, 2.56), (-.62, 2.56), (-1.0, 2.34), (-1.16, 2.0)]
    t.prism(M, roof, -3.05, -1.5, "x", .01)
    t.prism("RoofBlack", [(y * 1.05, z + .03) for y, z in roof[:3]] + [(-y * 1.05, z + .03) for y, z in roof[2::-1]], -2.9, -.55, "x", .01)
    for y in (-.66, .66):
        t.lathe("Iron", (-3.06, y, 1.9), [(.2, -.03), (.25, -.03), (.25, .03), (.2, .03), (.2, -.03)], "x", 26)
        t.cyl("Glass", (-3.07, y, 1.9), .2, .012, "x", seg=26)
    t.box("Black", -3.075, -3.05, -.36, .36, .7, 1.5, .01)
    t.cyl("SmokeboxBlack", (-2.35, .2, 2.72), .22, .5, seg=28)
    t.lathe("SmokeboxBlack", (-2.35, .2, 2.9), [(.22, 0), (.26, .05), (.26, .1), (.19, .1), (.18, -.1), (0, -.1)], "z", 28, 50)
    for s in (-1, 1):
        o = s * 1.16
        t.rivets(M, [(x, o, z) for x in span(-2.98, -1.52, .13) for z in (.66, 1.94)] + [(x, o, z) for x in (-2.98, -1.52) for z in span(.8, 1.85, .13)], (0, s, 0), .013)
        t.box(M, -2.55, -1.85, *sorted((o, o + s * .03)), 1.2, 1.72, .008)  # the coal door
        for x in (-2.4, -2.0):
            t.box("Iron", x - .03, x + .03, *sorted((o + s * .03, o + s * .05)), 1.18, 1.74, .004)
        # the side frames that carry the machinery and the foot of the jib
        t.prism(M, [(-1.45, .16), (1.35, .16), (1.3, .5), (1.18, .95), (.85, 1.25), (.5, 1.95), (.1, 2.0), (-.25, 1.7), (-.75, 1.55), (-1.45, 1.5)], *sorted((s * .8, s * .88)), "y", .015)
        t.rivets(M, [(x, s * .88, .24) for x in span(-1.35, 1.2, .14)], (0, s, 0), .014)
        gear(t, "Iron", (-.35, s * 1.0, 1.0), .52, .1, 34)
        gear(t, M, (.42, s * .98, .62), .3, .1, 20, 5)
        t.cyl(M, (-.95, s * 1.04, .48), .16, .8, "x", seg=24, bevel=.02)  # the engine, one cylinder a side
        t.cyl("Black", (-.53, s * 1.04, .48), .18, .05, "x", seg=24, bevel=.01)
        t.cyl("Steel", (-.2, s * 1.04, .5), .03, .65, "x", seg=10)
        t.tube("Copper", [(-1.45, s * .95, 1.2), (-1.1, s * 1.05, 1.1), (-1.0, s * 1.05, .64)], .035, 8)
        for x in (.2, .55):  # sheaves over the frame
            t.cyl(M, (x, s * .4, 2.05), .34, .07, "y", seg=28, bevel=.015)
            t.lathe("Iron", (x, s * .4, 2.05), [(.1, -.06), (.1, .06)], "y", 14)
        t.tube("Steel", [(-1.4, s * 1.12, .2), (-1.4, s * 1.12, 1.1)], .025, 6)
        for k in range(3):  # levers by the driver's place
            t.tube("Steel", [(-1.25 + .12 * k, s * .6, .2), (-1.2 + .12 * k, s * .62, 1.0)], .02, 6)
    t.cyl("Rope", (-.35, 0, 1.0), .36, 1.4, "y", seg=28)
    for k in range(13):
        t.lathe("Rope", (-.35, -.66 + .11 * k, 1.0), [(.355, -.05), (.395, 0), (.355, .05)], "y", 28, 80)
    t.cyl("Rope", (.42, 0, .62), .2, 1.4, "y", seg=24)
    t.cyl("Iron", (.38, 0, 2.05), .07, 1.9, "y", seg=14)
    top = t.done()

    j = Part(c, "CraneJib", (1.0, 0, .72), top)
    wide = lambda x: .66 - .036 * x
    # the jib: a pair of plate girders that deepen outwards and end in a swan neck, white inside the bend
    upper = [(-.05, .16), (2.0, .44), (5.0, .8), (8.2, 1.14), (9.3, 1.16), (9.95, 1.0), (10.4, .68), (10.68, .2), (10.78, -.4), (10.8, -1.0)]
    under = [(10.42, -1.05), (10.32, -.6), (10.1, -.15), (9.75, .14), (9.3, .28), (8.6, .32), (5.0, .1), (2.0, -.08), (-.05, -.14)]
    neck = [(10.66, -.95), (10.6, -.4), (10.42, .1), (10.1, .52), (9.6, .78), (9.05, .84), (8.75, .34), (9.3, .29), (9.75, .15), (10.1, -.14), (10.32, -.59), (10.42, -.98)]
    def plate_(mat, o, s, a, b):
        m = bmesh.new()
        e = [[m.verts.new((x, s * (wide(x) + d), z)) for x, z in o] for d in (a, b)]
        m.faces.new(e[0]), m.faces.new(e[1])
        for i in range(len(o)):
            k = (i + 1) % len(o)
            m.faces.new((e[0][i], e[0][k], e[1][k], e[1][i]))
        j.take(m, mat, False, True)
    for s in (-1, 1):
        plate_(M, upper + under, s, -.03, .03)
        plate_("White", neck, s, .03, .036)
        for o in (upper, under):
            j.tube(M, [(x, s * (wide(x) + .03), z) for x, z in o], .05, 6)
        j.rivets(M, [(x, s * (wide(x) + .03), .16 + .14 * x - .1 - .007 * x) for x in span(.2, 8.0, .17)] + [(x, s * (wide(x) + .03), -.06 + .034 * x + .02) for x in span(.2, 8.4, .17)], (0, s, 0), .016)
    for x in span(.8, 8.4, .76):  # lattice across the top and bottom between them
        for z in (.15 + .12 * x, -.12 + .05 * x):
            j.tube(M, [(x, -wide(x), z), (x + .6, wide(x + .6), z + .05)], .025, 5)
            j.tube(M, [(x, -wide(x), z), (x, wide(x), z)], .03, 5)
    for x, z, r in ((10.36, .32, .3), (10.0, .7, .24), (6.3, 1.25, .3)):  # sheaves at the head, and a pair halfway for the topping ropes
        for y in ((-.1, .1) if x > 9 else (-.34, .34)):
            j.cyl("Iron" if x > 9 else M, (x, y, z), r, .08, "y", seg=28, bevel=.015)
    j.cyl("Iron", (6.3, 0, 1.25), .06, .95, "y", seg=12)
    for s in (-1, 1):
        j.box(M, 6.18, 6.42, *sorted((s * .42, s * .47)), .85, 1.35, .01)
        for dz in (-.27, .27):  # the topping ropes, back to the frame, and the hoist rope to the head
            j.tube("Rope", [(6.3, s * .34, 1.25 + dz), (-.45, s * .4, 1.33 + dz)], .022, 5)
    j.tube("Rope", [(10.1, 0, .98), (6.3, 0, 1.6), (-.3, 0, 1.62)], .025, 5)
    j.cyl("Iron", (0, 0, 0), .12, 1.7, "y", seg=18)
    j.done()


def m_jib_runner(c):
    """The wagon that runs under the jib, as with the cranes at the Nene Valley Railway: a trestle for the jib to rest on, lockers and packing."""
    L, M = 4.4, "PillarRed"
    p = Part(c, "Body")
    chassis(p, L, (2.95, 0, -2.95), M)
    p.box("WoodGrey", -L, L, -1.32, 1.32, 1.32, 1.42, .008)
    for s in (-1, 1):
        for d in (-1, 1):  # the trestle
            p.tube(M, [(d * .75, s * .95, 1.42), (d * .2, s * .5, 3.42)], .07, 4)
            p.tube(M, [(d * .58, s * .8, 2.05), (-d * .32, s * .6, 2.95)], .035, 5)
        p.box(M, -.85, .85, *sorted((s * .84, s * 1.06)), 1.42, 1.5, .01)
        p.tube(M, [(-.6, s * .83, 2.0), (.6, s * .83, 2.0)], .045, 5)
    for x in (-.2, .2):
        p.tube(M, [(x, -.5, 3.42), (x, .5, 3.42)], .06, 5)
    for a, b in ((-.5, .5),):
        p.tube(M, [(0, -.83, 2.0), (0, .6, 3.0)], .035, 5), p.tube(M, [(0, .83, 2.0), (0, -.6, 3.0)], .035, 5)
    p.box("Wood", -.32, .32, -.56, .56, 3.46, 3.6, .03)
    for d in (-1, 1):  # low ends, and lockers for the tackle along both sides
        p.box(M, *sorted((d * (L - .06), d * L)), -1.3, 1.3, 1.42, 1.86, .01)
        for s in (-1, 1):
            p.box(M, *sorted((d * (L - 1.0), d * L)), *sorted((s * 1.26, s * 1.31)), 1.42, 1.86, .01)
            p.box(M, *sorted((d * 1.25, d * 3.05)), *sorted((s * .68, s * 1.28)), 1.42, 2.02, .02)
            p.box("Iron", *sorted((d * 1.22, d * 3.08)), *sorted((s * .64, s * 1.31)), 2.02, 2.06, .01)
            for x in (1.6, 2.7):
                p.box("Iron", d * x - .05, d * x + .05, *sorted((s * 1.28, s * 1.31)), 1.72, 2.03, .006)
            p.rivets(M, [(d * x, s * 1.28, z) for x in span(1.32, 2.98, .16) for z in (1.48, 1.96)], (0, s, 0), .013)
    r = random.Random(8)
    for k in range(7):  # timber packing, chains and a coil of wire rope
        y = -.5 + .3 * (k % 4)
        p.box("Sleeper", 1.35 + r.uniform(0, .15), 3.0 + r.uniform(0, .15), y - .13, y + .13, 1.42 + .24 * (k // 4), 1.65 + .24 * (k // 4), .01)
    p.tube("Rope", [(-3.75 + .34 * math.cos(a), .2 + .34 * math.sin(a), 1.48 + a * .012) for a in span(0, TAU * 4, .5)], .05, 5)
    for k in range(3):
        p.cyl("Iron", (-1.7 - k * .55, -.25, 1.66), .24, .5, "y", seg=20, bevel=.02)
    for y in (-.35, .1, .5):
        p.tube("Steel", [(-2.9, y, 1.5), (-1.4, y * .8, 1.5)], .05, 8)
    p.done()
    for i, x in enumerate((2.95, 0, -2.95)):
        wheelset(c, f"Axle{i}", x, .53, 8, "Wheel")


def m_shovel(c):  # held at the origin, the blade away down -Z
    p = Part(c, "Shovel")
    p.tube("Wood", [(0, 0, .45), (0, 0, -.75)], .03, 7)
    p.box("Wood", -.12, .12, -.03, .03, .43, .5, .01)
    p.prism("Steel", [(-.17, -.7), (.17, -.7), (.16, -1.02), (0, -1.12), (-.16, -1.02)], -.02, .02, "y")
    p.done()


def m_sack_truck(c):
    """A railway porter's two-wheeled barrow, after the Great Western ones: curved ash shafts, iron crossbars and a toe plate.
    It stands upright at the origin, between its wheels, with the load in front of it (+X)."""
    p = Part(c, "Truck")
    for s in (-1, 1):
        p.tube("Wood", [(.02, s * .2, .06), (-.02, s * .2, .7), (-.04, s * .21, 1.2), (-.14, s * .22, 1.5), (-.32, s * .22, 1.66)], .035, 8)
        p.cyl("Iron", (-.06, s * .3, .16), .16, .05, "y", seg=20, bevel=.01)
        p.cyl("Wood", (-.06, s * .3, .16), .11, .055, "y", seg=14)
        p.tube("Iron", [(-.05, s * .2, .16), (-.02, s * .2, .5)], .022, 6)
    p.cyl("Steel", (-.06, 0, .16), .025, .66, "y", seg=8)
    for z in (.3, .62, .94, 1.24):
        p.box("Iron", -.04, .0, -.2, .2, z - .035, z + .035, .006)
    p.box("Iron", .02, .34, -.24, .24, .03, .06, .006)
    p.done()


def m_wheelbarrow(c):
    """A yard barrow with one iron-tyred wheel at the front. The legs stand at the origin and it is pushed towards +X."""
    p = Part(c, "Barrow")
    for s in (-1, 1):
        p.tube("Wood", [(-.95, s * .3, .78), (-.3, s * .28, .5), (.75, s * .1, .24)], .035, 6)
        p.tube("Wood", [(-.05, s * .28, .5), (-.08, s * .32, .02)], .035, 6)
        p.prism("WoodGrey", [(-.42, .52), (.5, .36), (.78, .86), (-.5, .86)], *sorted((s * .36, s * .33)), "y")
    p.prism("WoodGrey", [(-.42, .5), (.5, .34), (.5, .38), (-.42, .54)], -.34, .34, "y")
    p.prism("WoodGrey", [(.48, .36), (.52, .36), (.8, .87), (.76, .87)], -.34, .34, "y")
    p.prism("WoodGrey", [(-.42, .52), (-.38, .52), (-.46, .86), (-.5, .86)], -.34, .34, "y")
    p.cyl("Iron", (.78, 0, .22), .22, .07, "y", seg=22, bevel=.01)
    p.cyl("WoodGrey", (.78, 0, .22), .17, .075, "y", seg=16)
    p.done()
    for name, mat, seed in (("Coal", "Coal", 3), ("Stone", "QuarryStone", 4)):
        q = Part(c, name)
        q.prism(mat, [(-.4, .6), (.5, .48), (.7, .84), (-.44, .84)], -.31, .31, "y")
        r = random.Random(seed)
        for i in range(60):
            x, y = r.uniform(-.4, .66), r.uniform(-.28, .28)
            q.ball(mat, (x, y, .84 + .2 * (1 - (y / .3) ** 2) * (1 - ((x - .12) / .62) ** 2)), r.uniform(.05, .1), (1, .8, .7), 1, .3, i)
        q.done()


def m_hand_trolley(c):  # pumped along by two men, and lifted off the line to let trains by
    p = Part(c, "Trolley")
    p.box("Wood", -1.5, 1.5, -.95, .95, .62, .74, .02)
    for x in (-.95, .95):
        p.cyl("Steel", (x, 0, .36), .05, 2.0, "y", seg=10)
        for s in (-1, 1):
            p.cyl("Iron", (x, s * .86, .36), .36, .1, "y", seg=22, bevel=.01)
    for s in (-1, 1):
        p.tube("Iron", [(-.35, s * .3, .74), (0, s * .2, 1.75), (.35, s * .3, .74)], .045, 7)
    p.tube("Iron", [(-1.35, 0, 1.95), (0, 0, 1.78), (1.35, 0, 1.61)], .05, 8)
    for x, z in ((-1.35, 1.95), (1.35, 1.61)):
        p.tube("Wood", [(x, -.55, z), (x, .55, z)], .045, 7)
    p.box("BarnRed", .5, 1.3, -.8, -.25, .74, 1.1, .02)
    p.done()


def m_slow_board(c):  # a yellow arrow-ended board with its word put on by the game
    p = Part(c, "Board")
    p.box("WoodGrey", -.05, .05, -.05, .05, -.4, 2.3, .01)
    p.prism("FlowerYellow", [(-.85, 1.7), (.6, 1.7), (.95, 2.05), (.6, 2.4), (-.85, 2.4), (-.5, 2.05)], -.1, -.05, "y", 0)
    p.prism("FlowerYellow", [(-.85, 1.7), (.6, 1.7), (.95, 2.05), (.6, 2.4), (-.85, 2.4), (-.5, 2.05)], -.03, .02, "y", 0)
    p.prism("Black", [(-.93, 1.65), (.63, 1.65), (1.03, 2.05), (.63, 2.45), (-.93, 2.45), (-.57, 2.05)], -.05, -.03, "y", 0)
    p.done()


def m_sleeper_stack(c):
    p = Part(c, "Stack")
    for k in range(7):
        z = .22 * (k // 3)
        p.box("Sleeper", -1.45, 1.45, -.45 + .32 * (k % 3) + .1 * (k // 3), -.2 + .32 * (k % 3) + .1 * (k // 3), z, z + .2, .012)
    r = random.Random(4)
    for i in range(70):
        a, q = r.uniform(0, TAU), r.uniform(0, 1) ** .5
        p.ball("Ballast", (2.3 + .75 * q * math.cos(a), .6 * q * math.sin(a), .42 * (1 - q) + .05), r.uniform(.08, .15), (1, .8, .7), 1, .25, i)
    p.done()


def m_water_crane(c):  # a column beside the line; its arm is a model of its own
    p = Part(c, "Column")
    p.box("Flag", -.75, .75, -.75, .75, -1.0, .12, .03)
    p.lathe("IronPaint", (0, 0, .1), [(.5, 0), (.5, .2), (.32, .35), (.26, .8), (.24, 4.3), (.34, 4.45), (.34, 4.75), (.2, 4.95), (.1, 5.15), (0, 5.2)], "z", 24)
    p.cyl("Brass", (0, -.42, 1.3), .22, .08, "y", seg=18)
    for k in range(4):
        a = PI * k / 4
        p.tube("Brass", [(.22 * math.cos(a), -.45, 1.3 + .22 * math.sin(a)), (-.22 * math.cos(a), -.45, 1.3 - .22 * math.sin(a))], .025, 5)
    p.box("PillarRed", -.5, -.3, .1, .3, .1, .75, .02)  # a fire-devil, to keep it from freezing
    p.done()


def m_water_arm(c):  # five centimetres along +X from its pivot, with a leather hose at the end
    p = Part(c, "Arm")
    p.cyl("IronPaint", (0, 0, 0), .3, .5, seg=20, bevel=.03)
    p.tube("IronPaint", [(0, 0, .05), (4.6, 0, .05)], .17, 14)
    p.tube("IronPaint", [(0, 0, .85), (2.9, 0, .2)], .04, 6)
    p.tube("IronPaint", [(0, 0, 0), (0, 0, .9)], .07, 8)
    p.tube("IronPaint", [(4.5, 0, .05), (4.85, 0, 0), (5.0, 0, -.25)], .18, 14)
    p.lathe("Leather", (5.0, 0, -1.25), [(.15, 0), (.19, .1), (.17, .35), (.2, .6), (.18, 1.0)], "z", 14, 80)
    p.tube("Iron", [(4.7, .1, -.1), (4.7, .1, -1.6)], .02, 5)
    p.done()


def m_tree3_far(c):
    tree(c, 12, 10.5, .62, .15, "birch", 5)


def m_tree4_far(c):
    tree(c, 15, 17.0, .2, .26, "poplar", 6)


def m_tree6(c):  # spruce, as it grows in a forest
    tree(c, 33, 16.5, 2.7, .2, "spruce")


def m_tree6_far(c):
    tree(c, 33, 16.5, 2.7, .2, "spruce", 6)


def m_tree5_far(c):
    tree(c, 21, 8.5, 1.25, .36, "willow", 6)


# --- the room the tables stand in: life size, standing on the floor with its back to the wall at y = 0 ------------------

BOOKS = ("BookRed", "BookGreen", "BookBlue", "BookTan", "BookCream", "BookBlack", "BookWine", "BookTeal")


def books(p, r, x0, x1, y, z, tall):
    """A row of books standing on a shelf, some leaning, with gaps."""
    x = x0
    while x < x1 - 2:
        if r.random() < .07:
            x += r.uniform(4, 11)
            continue
        kind = r.choice(BOOKS)
        h, d = r.uniform(.62, .95) * tall, r.uniform(13, 19)
        for _ in range(r.choice((1, 1, 2, 3, 6))):            # sets of the same
            w = r.uniform(1.6, 4.6)
            if x + w > x1:
                return
            p.box(kind, x, x + w - .12, -y - d, -y, z, z + h, .25)
            if r.random() < .6:
                p.box("Gilt", x + .25, x + w - .37, -y - d - .05, -y - d + .3, z + h * .78, z + h * .82, 0)
            x += w


def stock_boxes(p, r, x0, x1, y, z):
    """Boxes that models came in."""
    x = x0
    while x < x1 - 20:
        w = r.uniform(22, 31)
        if x + w > x1:
            break
        for k in range(r.choice((1, 2, 3, 3))):
            o = r.uniform(-1, 1)
            m = r.choice(("BoxRed", "BoxBlue", "BoxCream", "Card"))
            p.box(m, x + o, x + o + w, -y - 15, -y, z + k * 5.2, z + k * 5.2 + 5, .2)
            p.box("PaperCream", x + o + 3, x + o + w * .5, -y - 15.1, -y - 14.9, z + k * 5.2 + 1.4, z + k * 5.2 + 3.7, 0)
        x += w + r.uniform(1, 6)


def m_room_bookcase(c):
    """A tall open bookcase of stained pine, with the railway books, the magazines and the boxes the trains came in."""
    p, r = Part(c, "Bookcase"), random.Random(5)
    w, d, h = 56, 29, 198
    for s in (-1, 1):
        p.box("PineDark", *sorted((s * w, s * (w - 2.4))), -d, 0, 0, h, .3)
    p.box("PineDark", -w, w, -1, 0, 6, h, 0)
    p.box("PineDark", -w - 1.5, w + 1.5, -d - 1.5, 0, h, h + 3, .6)
    p.box("PineDark", -w, w, -d + 1, -d + 3, 0, 8, .2)
    for i, z in enumerate((8, 46, 82, 116, 148, 176)):
        p.box("PineDark", -w + 2, w - 2, -d + .5, -1, z - 2.2, z, .2)
        if i in (0, 3):
            stock_boxes(p, r, -w + 5, w - 4, 4, z)
        elif i < 5:
            books(p, r, -w + 3.5, w - 4, 3, z, 27 if i < 3 else 23)
    for k in range(7):                                        # old magazines in a heap
        p.box(r.choice(("PaperCream", "BookCream", "BookTan")), -40 + r.uniform(-1, 1), -18 + r.uniform(-1, 1), -25, -5, 176 + k * 1.1, 177 + k * 1.1, 0)
    p.cyl("TinGreen", (18, -14, 184), 8, 16, seg=28, bevel=.4)
    p.cyl("TinRed", (37, -13, 181.5), 6.5, 11, seg=28, bevel=.4)
    p.done()


def m_room_bench(c):
    """A workbench: a vice, drawers, tools hung on the board behind, a jointed lamp, and a wagon half painted."""
    p, r = Part(c, "Bench"), random.Random(9)
    p.box("PineWorn", -92, 92, -62, 0, 84, 89, .5)
    for x in (-86, 86):
        for y in (-57, -5):
            p.box("PineWorn", x - 4, x + 4, y - 4, y + 4, 0, 84, .4)
    p.box("PineWorn", -86, 86, -58, -55, 72, 84, .2), p.box("PineWorn", -86, 86, -56, -6, 16, 19, .2)
    for k in range(4):                                        # drawers at the right
        z = 24 + k * 14.5
        p.box("PineWorn", 36, 82, -59, -8, z, z + 13.3, .4)
        p.tube("Brass", [(53, -59, z + 7), (53, -61.5, z + 6.6), (65, -61.5, z + 6.6), (65, -59, z + 7)], .5, 8)
    p.box("PineWorn", 34, 36, -57, -6, 19, 84, .2)
    stock_boxes(p, r, -78, 20, 20, 19)
    # the vice
    p.box("EnamelBlue", -74, -60, -70, -52, 89, 94, .8), p.box("EnamelBlue", -73, -61, -62, -54, 94, 103, .8)
    p.box("EnamelBlue", -73, -61, -74, -67, 91, 103, .8)
    p.cyl("Steel", (-67, -78, 95), 1.3, 16, "y", seg=16), p.cyl("Steel", (-67, -84, 95), .6, 17, "x", seg=10)
    # a board of tools
    p.box("PineDark", -88, 88, -2.2, 0, 104, 166, .3)
    for x, n in ((-74, 0), (-60, 1), (-46, 2), (-33, 3)):     # screwdrivers
        p.cyl("HandleRed" if n % 2 else "HandleYellow", (x, -4, 152 - n), 1.5, 9 - n, seg=12, bevel=.4)
        p.cyl("Steel", (x, -4, 139 - n * .4), .35, 18 - n, seg=8)
    p.box("Ash", -17, -14.6, -5, -2.6, 118, 150, .5), p.box("Steel", -23, -9, -5.6, -2, 148, 153, .7)       # a hammer
    p.prism("Steel", [(4, 158), (48, 149), (48, 140), (6, 143)], -3.4, -3.1, "y"), p.prism("PineDark", [(-6, 161), (6, 160), (8, 142), (-4, 139), (-8, 150)], -4.6, -2.4, "y", .5)  # a saw
    p.tube("Steel", [(62, -3.5, 160), (62, -3.5, 126), (74, -3.5, 126)], .9, 8)                            # a square
    p.lathe("Steel", (80, -3, 148), [(4, -.5), (5, -.5), (5, .5), (4, .5), (4, -.5)], "y", 24)
    p.box("PineDark", -88, 88, -12, 0, 108, 110, .2)
    for k in range(17):                                       # tins of paint along the ledge
        x = -80 + k * 5.6 + r.uniform(-.5, .5)
        p.cyl("Tin", (x, -6.5, 112.6), 2.1, 5, seg=18, bevel=.2), p.cyl(r.choice(BOOKS), (x, -6.5, 112.4), 2.14, 3.4, seg=18)
    # the lamp
    p.cyl("EnamelBlack", (58, -20, 90.5), 9, 3, seg=36, bevel=.8)
    p.tube("EnamelBlack", [(58, -20, 92), (70, -18, 122)], .8, 8), p.tube("EnamelBlack", [(56.5, -20, 92), (68.5, -18, 122)], .5, 8)
    p.tube("EnamelBlack", [(70, -18, 122), (40, -28, 141)], .8, 8)
    p.ball("Brass", (69.5, -18, 122), 1.9), p.ball("Brass", (40, -28, 141), 1.7)
    p.lathe("EnamelBlack", (34, -30, 126), [(9.5, 0), (9.7, .2), (7.5, 8), (3.4, 12), (2.6, 16), (0, 16.5)], "z", 36)
    p.lathe("EnamelWhite", (34, -30, 126), [(9.3, .1), (7.2, 7.8), (3, 11.5)], "z", 36)
    p.ball("Bulb", (34, -30, 129.5), 3)
    # what is being made: a cutting mat, a wagon, a brush in a jar, a mug of tea
    p.box("MatGreen", -2, 46, -52, -20, 89, 89.4, 0)
    p.box("BoxCream", 12, 27, -40, -36.5, 91, 94.2, .1), p.box("EnamelBlack", 11.6, 27.4, -40.1, -36.4, 90.4, 91, 0)
    for x in (14, 25):
        for y in (-39.8, -36.8):
            p.cyl("EnamelBlack", (x, y, 90.1), .7, .25, "y", seg=14)
    p.lathe("JarGlass", (-22, -22, 89), [(0, 0), (4, 0), (4, 9), (3.4, 10.5), (3.4, 12)], "z", 24)
    for k in range(7):
        a = k * .9
        p.tube("Ash", [(-22 + 1.5 * math.cos(a), -22 + 1.5 * math.sin(a), 90), (-22 + 4 * math.cos(a), -22 + 4 * math.sin(a), 105 + k % 3 * 2)], .28, 6)
    p.lathe("EnamelWhite", (-38, -40, 89), [(0, .4), (3.9, 0), (4.1, .5), (4.1, 9.5), (3.75, 9.5), (3.7, 8.4)], "z", 32), p.cyl("Tea", (-38, -40, 97.2), 3.72, .1, seg=32)
    p.tube("EnamelWhite", [(-42, -40, 96.5), (-45, -40, 96), (-45.6, -40, 93.5), (-44.5, -40, 91), (-42, -40, 90.6)], .55, 10)
    p.box("PaperCream", 52, 80, -50, -30, 89, 89.3, 0), p.box("PaperCream", 49, 76, -53, -34, 89.3, 89.5, 0)
    p.done()


def m_room_chair(c):
    """A wheelback kitchen chair, which faces away from the bench."""
    p = Part(c, "Chair")
    t = [(21 * math.copysign(abs(math.cos(a)) ** .75, math.cos(a)), 20 * math.copysign(abs(math.sin(a)) ** .8, math.sin(a))) for a in (TAU * i / 36 for i in range(36))]
    p.prism("Elm", t, 43, 46.5, "z", .9)
    for x in (-1, 1):
        for y in (-1, 1):
            a, b = Vector((x * 14, y * 13, 43)), Vector((x * 20, y * 19, 0))
            for k, q in ((0, 1.3), (.25, 2.0), (.5, 1.5), (.75, 1.9)):
                p.tube("Elm", [a.lerp(b, k), a.lerp(b, k + .25)], q, 12)
        p.tube("Elm", [(x * 17.3, -15.6, 20), (x * 17.3, 15.6, 20)], 1.1, 10)
    p.tube("Elm", [(-17, 0, 20), (17, 0, 20)], 1.1, 10)
    bow = [(18 * math.cos(a), 15 + 7 * math.sin(a), 46 + 47 * math.sin(a) ** .8) for a in (PI * i / 22 for i in range(23))]
    p.tube("Elm", bow, 1.3, 10)
    for x in (-12, -7.5, 7.5, 12):
        top = 46 + 47 * math.sqrt(1 - (x / 18) ** 2) ** .8
        p.tube("Elm", [(x * .85, 15, 46), (x, 15 + 7 * (top - 46) / 47, top)], .65, 8)
    p.box("Elm", -3.5, 3.5, 17, 18.3, 46, 92, .3, Matrix.Rotation(-.14, 3, "X"))
    p.done()


def m_room_armchair(c):
    """A wing armchair, a little worn, with a folded rug over one arm."""
    p = Part(c, "Armchair")
    for x in (-30, 30):
        for y in (-64, -10):
            p.lathe("PineDark", (x, y, 0), [(1.6, 0), (2.6, 6), (3, 14)], "z", 16)
    p.box("Cloth", -36, 36, -68, -8, 13, 32, 3.5, seg=4)
    p.box("Cloth", -25, 25, -71, -18, 31, 46, 5.5, seg=5)
    p.box("Cloth", -27, 27, -24, -6, 30, 104, 7, Matrix.Rotation(.13, 3, "X"), 5)
    for s in (-1, 1):
        p.box("Cloth", *sorted((s * 25, s * 38)), -68, -8, 28, 57, 5, seg=5)
        p.cyl("Cloth", (s * 32, -38, 57), 6.8, 60, "y", seg=24, bevel=2)
        p.prism("Cloth", [(-34, 55), (-8, 55), (-2, 102), (-20, 103), (-31, 86)], *sorted((s * 26, s * 33)), "x", 2.6)
    p.box("RugRed", 24, 41, -52, -26, 62.5, 64.5, .8), p.box("RugRed", 38.6, 40.8, -52, -26, 34, 64, .8)
    p.box("RugCream", 24, 41.3, -46, -43, 62.6, 64.8, .5), p.box("RugCream", 38.5, 41.1, -46, -43, 34, 64, .5)
    p.done()


def m_room_door(c):
    """A four-panelled door in its frame."""
    p = Part(c, "Door")
    for s in (-1, 1):
        p.box("Gloss", *sorted((s * 41, s * 51)), -3, 0, 0, 212, .8)
    p.box("Gloss", -51, 51, -3, 0, 203, 213, .8)
    p.box("Gloss", -41, 41, -1.4, 0, .6, 203, 0)
    for x0, x1 in ((-41, -30), (-5.5, 5.5), (30, 41)):
        p.box("Gloss", x0, x1, -3, -1, .6, 203, .25)
    for z0, z1 in ((.6, 22), (84, 104), (190, 203)):
        p.box("Gloss", -41, 41, -3.04, -1, z0, z1, .25)
    for x in (-17.7, 17.7):
        for z0, z1 in ((26, 80), (108, 186)):
            p.box("Gloss", x - 9, x + 9, -2.4, -1, z0, z1, .9)
    p.cyl("Brass", (34.5, -3.4, 94), 2.6, 1, "y", seg=24), p.ball("Brass", (34.5, -8, 94), 2.9), p.cyl("Brass", (34.5, -5, 94), 1, 4, "y", seg=14)
    p.done()


def m_room_shed_door(c):
    """A ledged and braced door of matchboard, with strap hinges and a thumb latch; an old coat hangs on it."""
    p = Part(c, "Door")
    for s in (-1, 1):
        p.box("Deal", *sorted((s * 42, s * 50)), -4, 0, 0, 200, .4)
    p.box("Deal", -50, 50, -4, 0, 196, 204, .4)
    for k in range(7):
        p.box("Deal", -42 + k * 12, -42 + k * 12 + 11.7, -2.4, 0, 1, 196, .35)
    for z in (22, 98, 172):
        p.box("Deal", -40, 40, -5, -2.4, z, z + 14, .4)
    for z in (36, 112):
        p.prism("Deal", [(-40, z), (-28, z), (40, z + 60), (28, z + 60)], -4.8, -2.4, "y", .3)
    for z in (29, 179):
        p.prism("EnamelBlack", [(-44, z - 2.5), (-44, z + 2.5), (8, z + 1), (10, z), (8, z - 1)], -5.5, -5, "y")
    p.box("EnamelBlack", 33, 36, -5.8, -5, 92, 108, .2), p.tube("EnamelBlack", [(34.5, -5.4, 105), (34.5, -9, 103), (34.5, -9, 97), (34.5, -5.4, 95)], .6, 8)
    p.tube("Brass", [(-4, -5, 183), (-4, -11, 182), (-4, -12, 185)], .6, 8)
    for k, x in enumerate((-15, -9, -3.5, 2, 7.5)):           # the coat
        p.tube("CoatTan", [(-4 + (x + 4) * .2, -9, 182), (x, -11 - k % 2 * 2, 158), (x * 1.25, -11 - k % 2 * 3, 92)], 4.3 - .2 * abs(k - 2), 10)
    for s in (-1, 1):
        p.tube("CoatTan", [(-4 + s * 6, -9, 172), (-4 + s * 15, -10, 150), (-4 + s * 17, -11, 116)], 3.6, 10)
    p.done()


def m_room_curtains(c):
    """A pair of lined curtains on a wooden pole, drawn back. The window goes in the middle, 104 wide."""
    p = Part(c, "Curtains")
    p.cyl("PineDark", (0, -9, 205), 1.7, 176, "x", seg=16)
    for s in (-1, 1):
        p.ball("PineDark", (s * 90, -9, 205), 3.4)
        p.box("PineDark", *sorted((s * 84, s * 86)), -10, 0, 203, 207, .4)
        for k in range(8):
            p.lathe("PineDark", (s * (56 + k * 3.7), -9, 205), [(2.2, -.4), (2.9, -.4), (2.9, .4), (2.2, .4), (2.2, -.4)], "x", 14)
        t = bmesh.new()
        rows = []
        for i, z in enumerate((202, 190, 160, 128, 112, 104, 96, 76, 40, 9)):
            tie = math.exp(-((z - 104) / 24) ** 2)            # gathered in by a band
            row = []
            for j in range(97):
                u = j / 96
                wide = 31 * (1 - .52 * tie)
                x = s * (84 - wide * u)
                y = -9 - (3.0 - 1.1 * tie) * math.sin(u * TAU * 7 + .5 * math.sin(i * .8)) * (.55 + .45 * min(1, (205 - z) / 40))
                row.append(t.verts.new((x, y, z)))
            rows.append(row)
        for a, b in zip(rows, rows[1:]):
            for j in range(96):
                t.faces.new((a[j], a[j + 1], b[j + 1], b[j]))
        bmesh.ops.recalc_face_normals(t, faces=t.faces)
        if sum(f.normal.y for f in t.faces) > 0:
            bmesh.ops.reverse_faces(t, faces=t.faces[:])
        p.take(t, "Curtain", True, False, 80)
        p.tube("RugCream", [(s * 85, -3, 106), (s * 84, -12.5, 104), (s * 70, -13, 102), (s * 67, -6, 105)], 1.5, 10)
    p.done()


def m_room_radiator(c):
    """A cast-iron column radiator on feet."""
    p = Part(c, "Radiator")
    for k in range(15):
        x = -49 + k * 7
        for y in (-16, -11.5, -7):
            p.cyl("Gloss", (x, y, 37), 1.9, 50, seg=12)
        p.box("Gloss", x - 2.5, x + 2.5, -18.2, -4.8, 60, 66, 2.2, seg=4), p.box("Gloss", x - 2.5, x + 2.5, -18.2, -4.8, 8, 14, 2.2, seg=4)
    for x in (-49, 49):
        for y in (-16, -7):
            p.cyl("Gloss", (x, y, 4.5), 1.6, 9, seg=12)
    p.cyl("Gloss", (0, -11.5, 63), 1.3, 104, "x", seg=12), p.cyl("Gloss", (0, -11.5, 11), 1.3, 104, "x", seg=12)
    p.tube("Copper", [(54, -11.5, 11), (57, -11.5, 11), (57, -11.5, 0)], .8, 10), p.cyl("Gloss", (57, -11.5, 13), 2.2, 6, seg=16, bevel=.5)
    p.done()


def picture(p, sky, hills, scene):
    w, h = 31, 42
    for a, b, z0, z1 in ((-w - 4, w + 4, h, h + 4), (-w - 4, w + 4, -h - 4, -h), (-w - 4, -w, -h, h), (w, w + 4, -h, h)):
        p.box("FrameWood", a, b, -3, 0, z0, z1, .6)
    p.box("PaperCream", -w, w, -1.2, 0, -h, h, 0)
    f = lambda m, pts, k: p.prism(m, pts, -1.3 - k * .05, -1.2, "y")
    W, B = w - 4, -h + 15
    f(sky, [(-W, B), (W, B), (W, h - 4), (-W, h - 4)], 0)
    scene(f, W, B)
    p.text("PosterNavy", hills, (0, -1.3, -h + 7.6), 5.2, -1)


def m_room_picture0(c):
    """A framed print in the manner of the old railway posters, of the harbour."""
    p = Part(c, "Picture")

    def scene(f, W, B):
        f("PosterSun", [(9 + 5 * math.cos(a), 24 + 5 * math.sin(a)) for a in (TAU * i / 28 for i in range(28))], 1)
        f("PosterBlue", [(-W, B), (W, B), (W, 0), (-W, 0)], 2)
        f("PosterGreen", [(-W, 0), (-W, 18), (-20, 15), (-10, 5), (2, 0)], 3)
        f("PosterSand", [(-W, B), (-W, -6), (-12, -9), (2, -17), (8, B)], 4)
        f("PosterCream", [(6, -10), (22, -10), (19, -14), (9, -14)], 5), f("PosterCream", [(13, -9), (13, 10), (23, -9)], 5), f("PosterRed", [(12, -9), (12, 7), (5, -9)], 5)
        for x, z in ((-24, 2), (-18, -1), (-12, -4)):
            f("PosterCream", [(x, z - 5), (x + 5, z - 5), (x + 5, z), (x, z)], 6), f("PosterRed", [(x - .6, z), (x + 5.6, z), (x + 2.5, z + 3)], 6)
    picture(p, "PosterSky", "GULL HAVEN", scene)
    p.done()


def m_room_picture1(c):
    """And one of the mountain line."""
    p = Part(c, "Picture")

    def scene(f, W, B):
        f("PosterBlue", [(-W, 2), (-14, 27), (-6, 18), (4, 33), (20, 12), (W, 20), (W, 0), (-W, 0)], 1)
        f("PosterCream", [(-20.5, 15), (-14, 27), (-9, 21), (-13, 20), (-15, 17)], 2), f("PosterCream", [(-2, 24), (4, 33), (11, 24), (6, 25), (3, 21), (1, 25)], 2)
        f("PosterGreen", [(-W, 4), (-8, 8), (W, 0), (W, B), (-W, B)], 3)
        for k in range(5):                                    # a viaduct
            x = -25 + k * 10.5
            f("PosterSand", [(x, -18), (x + 2.6, -18), (x + 2.6, -5), (x, -5)], 4)
        f("PosterSand", [(-W, -5), (W, -5), (W, -1.5), (-W, -1.5)], 4)
        f("PosterRed", [(-8, -1.5), (12, -1.5), (12, 3.5), (9, 3.5), (9, 5.5), (7.5, 5.5), (7.5, 3.2), (-2, 3.2), (-2, 5), (-8, 5)], 5)
        f("PosterCream", [(-27, -1), (-10, -1), (-10, 4), (-27, 4)], 5)
        f("PosterCream", [(8 + 1.5 * math.cos(a) - q * 4, 9 + q * 1.5 + (1.5 + q) * math.sin(a)) for q in (0,) for a in (TAU * i / 16 for i in range(16))], 5)
    picture(p, "PosterSky", "STORMFELL", scene)
    p.done()


def m_room_clock(c):
    """A round station clock in a mahogany case. The hands are put on by the game."""
    p = Part(c, "Clock")
    p.lathe("Mahogany", (0, -4, 0), [(0, 4), (20, 4), (21.5, 2), (21.5, -1), (19, -3.5), (17, -3.5), (16.4, -1)], "y", 64)
    p.lathe("Brass", (0, -4, 0), [(16.9, -3), (16.9, -3.9), (15.9, -3.9), (15.9, -1)], "y", 64)
    p.cyl("Dial", (0, -3.6, 0), 16.4, 1, "y", seg=64)
    for k in range(60):
        a = TAU * k / 60
        big = k % 5 == 0
        r0 = 14 if big else 14.5
        t = bmesh.new()
        bmesh.ops.create_cube(t, size=1)
        t.transform(Matrix.Translation(((r0 + 15.2) / 2 * math.sin(a), -4.15, (r0 + 15.2) / 2 * math.cos(a))) @ Matrix.Rotation(a, 4, "Y") @ Matrix.Diagonal((.45 if big else .16, .08, 15.2 - r0, 1)))
        p.take(t, "EnamelBlack", False)
    for k, w in enumerate(("XII", "I", "II", "III", "IIII", "V", "VI", "VII", "VIII", "IX", "X", "XI")):
        a = TAU * k / 12
        p.text("EnamelBlack", w, (11.6 * math.sin(a), -4.15, 11.6 * math.cos(a)), 2.3, -1)
    p.done()


def m_room_bulb(c):
    """A bare bulb on its flex; the origin is where it hangs from."""
    p = Part(c, "Bulb")
    p.cyl("EnamelBlack", (0, 0, -1), 4.5, 2, seg=24, bevel=.5), p.tube("EnamelBlack", [(0, 0, 0), (0, 0, -62)], .35, 8)
    p.lathe("EnamelBlack", (0, 0, -69), [(1.6, 0), (2, 1), (2, 6), (.6, 8)], "z", 20)
    p.lathe("Bulb", (0, 0, -80), [(0, 0), (1.8, .5), (3, 2.3), (3.1, 4), (2.4, 7), (1.4, 9.5), (1.4, 11)], "z", 24)
    p.done()


def m_room_pendant(c):
    """An enamelled workshop shade on a flex."""
    p = Part(c, "Pendant")
    p.cyl("EnamelBlack", (0, 0, -1), 5, 2, seg=24, bevel=.5), p.tube("EnamelBlack", [(0, 0, 0), (0, 0, -50)], .4, 8)
    p.lathe("EnamelGreen", (0, 0, -72), [(20, 0), (20.3, .3), (18, 6), (11, 11), (4.6, 14), (4, 21), (.8, 23)], "z", 48)
    p.lathe("EnamelWhite", (0, 0, -72), [(19.8, .2), (17.6, 5.6), (10.6, 10.5), (3, 13)], "z", 48)
    p.ball("Bulb", (0, 0, -68), 3.6)
    p.done()


def m_room_boxes(c):
    """What ends up in an attic: a trunk, suitcases, tea chests and a rolled rug."""
    p = Part(c, "Boxes")
    p.box("TrunkNavy", -50, 42, -52, -4, 2, 46, 1.2), p.box("TrunkNavy", -51, 43, -53, -3, 46, 58, 2.4, seg=4)
    for x in (-34, -4, 26):
        p.box("FrameWood", x - 2.4, x + 2.4, -54, -2.6, 1.6, 59, .5)
    for z in (4, 44, 48):
        p.box("Brass", -51.4, 43.4, -53.3, -2.8, z, z + 1.2, .2)
    p.box("Brass", -7, -1, -55, -53, 40, 52, .4)
    for z, w, m in ((59, 36, "Leather"), (77, 31, "SuitGreen")):
        p.box(m, -w - 4, w - 4, -46, -10, z, z + 17, 2, seg=4)
        for s in (-1, 1):
            p.box("Card", *sorted((-4 + s * w * .55, -4 + s * w * .55 + 3)), -46.4, -9.6, z - .2, z + 17.2, .3)
        p.tube("Leather", [(-10, -46, z + 9), (-10, -49, z + 10), (2, -49, z + 10), (2, -46, z + 9)], .9, 8)
    for x, y, h, t in ((74, -30, 52, .12), (76, -28, 44, -.1)):
        z = 0 if h == 52 else 52
        p.box("Deal", x - 22, x + 22, y - 22, y + 22, z, z + h, .4, Matrix.Rotation(t, 3, "Z"))
        for s in (-1, 1):
            p.box("Tin", x + s * 21.4 - 1, x + s * 21.4 + 1, y - 22.4, y - 20.6, z, z + h, .1, None)
    p.tube("RugRed", [(104, -12, 0), (110, -7, 150)], 8, 24), p.tube("RugCream", [(106.2, -10, 54), (106.5, -9.8, 62)], 8.2, 24)
    p.done()


def m_room_garden(c):
    """And in a shed: spade, fork, rake, a watering can, pots and a sack, and a folded deckchair."""
    p = Part(c, "Garden")
    p.box("Deal", -70, 70, -3, 0, 128, 136, .4)
    for x, kind in ((-58, "spade"), (-36, "fork"), (-14, "rake")):
        p.tube("Ash", [(x, -5, 46), (x, -3.6, 150)], 1.6, 12)
        if kind == "spade":
            p.prism("Steel", [(x - 9, 12), (x - 9, 44), (x - 2, 46), (x + 2, 46), (x + 9, 44), (x + 9, 12), (x, 8)], -6.5, -5.5, "y", .2), p.box("Ash", x - 7, x + 7, -5, -2.2, 149, 152, .8)
        elif kind == "fork":
            for k in (-7.5, -2.5, 2.5, 7.5):
                p.tube("Steel", [(x + k, -6, 10), (x + k, -5.5, 38), (x + k * .2, -5, 47)], .7, 8)
            p.box("Ash", x - 7, x + 7, -5, -2.2, 149, 152, .8)
        else:
            p.box("Steel", x - 20, x + 20, -6.5, -4, 44, 46.5, .4)
            for k in range(13):
                p.tube("Steel", [(x - 19 + k * 3.17, -5.5, 44), (x - 19 + k * 3.17, -7.5, 36)], .4, 6)
    # the watering can
    p.lathe("Zinc", (18, -22, 0), [(0, 1), (13, 0), (13.2, 1), (13, 30), (12.4, 31), (0, 31.5)], "z", 36)
    p.tube("Zinc", [(5, -22, 6), (-9, -22, 20), (-17, -22, 38)], 1.8, 12), p.lathe("Zinc", (-18, -22, 40), [(1.8, -3), (5.4, 2), (0, 2.6)], "z", 20)
    p.tube("Zinc", [(18, -22, 31), (18, -22, 41), (28, -22, 43), (35, -22, 34), (31, -22, 16)], 1.1, 10)
    for x, y, n, r in ((48, -24, 7, 9), (66, -18, 4, 7), (56, -44, 2, 11)):   # pots, one inside another
        for k in range(n):
            z = k * r * .55
            p.lathe("Terracotta", (x + math.sin(k * 2.1) * .5, y, z), [(0, .4), (r * .68, 0), (r * .92, r * 1.25), (r, r * 1.25), (r * 1.03, r * 1.65), (r * .93, r * 1.65), (r * .86, r * 1.3)], "z", 28)
    p.ball("Sack", (96, -24, 20), 21, (1, .8, 1.05), 4, .025, 4), p.ball("Sack", (97, -24, 43), 7, (1, .8, .8), 3, .05, 2)
    # the deckchair, folded against the wall
    for x in (126, 176):
        p.box("Ash", x - 1.6, x + 1.6, -9, -5, 0, 138, .4, None)
    for k in range(9):
        p.box("PosterRed" if k % 2 else "RugCream", 128 + k * 5.1, 133.1 + k * 5.1, -7.4, -6.2, 16, 128, 0)
    for z in (4, 130):
        p.cyl("Ash", (151, -7, z), 1.4, 54, "x", seg=12)
    p.done()


def m_room_rug(c):
    """A worn Turkey rug, 300 by 190."""
    p = Part(c, "Rug")
    p.box("RugRed", -150, 150, -95, 95, 0, 1, .2)
    for w, m in ((141, "RugNavy"), (135, "RugCream"), (133, "RugRed"), (112, "RugNavy"), (110, "RugWine")):
        d = w - 55
        p.box(m, -w, w, -d, d, .5, 1.2 + (150 - w) * .008, 0)
    for k in range(23):
        x = -121 + k * 11
        for s in (-1, 1):
            p.prism("RugCream" if k % 2 else "RugNavy", [(x - 3.6, s * 67), (x, s * 67 + 5), (x + 3.6, s * 67), (x, s * 67 - 5)], 1, 1.75, "z")
    for x in (-66, 0, 66):
        for r, m in ((40, "RugNavy"), (35, "RugCream"), (32, "RugRed"), (19, "RugNavy"), (10, "RugCream")):
            p.prism(m, [(x - r * .85, 0), (x, r), (x + r * .85, 0), (x, -r)], 1, 1.75 + (40 - r) * .02, "z")
    for s in (-1, 1):
        for k in range(64):
            y = -94 + k * 3
            p.tube("RugCream", [(s * 150, y, .5), (s * 156, y + math.sin(k * 5.), .2)], .5, 4)
    p.done()


# --- the quarry --------------------------------------------------------------
# Its own little railway is two feet between the rails, .69 cm here, so its rails are .345 either side.

def sheeting(p, mat, x0, x1, y, z0, z1, axis="y", thick=.03, step=.16):
    """Corrugated iron, upright: a wall along X at y, or along Y at x = y if axis is "x"."""
    n = max(4, int((x1 - x0) / step) * 4)
    wave = [(x0 + (x1 - x0) * i / n, .028 * math.sin(i * PI / 2 + .4)) for i in range(n + 1)]
    line = [(a, y + b + thick) for a, b in wave] + [(a, y + b - thick) for a, b in reversed(wave)]
    p.prism(mat, line if axis == "y" else [(b, a) for a, b in line], z0, z1, "z", 0, 70)


def sheet_roof(p, mat, x0, x1, ymid, half, eave, rise, over=.25, step=.2):
    """A corrugated iron roof, its ridge along X."""
    n = max(4, int((x1 - x0 + 2 * over) / step) * 4)
    k = rise / half
    for s in (-1, 1):
        t = bmesh.new()
        rows = []
        for i in range(n + 1):
            x = x0 - over + (x1 - x0 + 2 * over) * i / n
            w = .03 * math.sin(i * PI / 2 + .4)
            rows.append([t.verts.new((x, ymid + s * d, eave + rise - d * k + w + e)) for e in (.05, 0) for d in (0, half + over)])
        for a, b in zip(rows, rows[1:]):
            for i, j in ((0, 1), (1, 3), (3, 2)):
                t.faces.new((a[i], a[j], b[j], b[i]))
        t.faces.new([rows[0][i] for i in (0, 1, 3, 2)]), t.faces.new([rows[-1][i] for i in (0, 1, 3, 2)])
        p.take(t, mat, True, True, 70)
    p.tube(mat, [(x0 - over, ymid, eave + rise + .05), (x1 + over, ymid, eave + rise + .05)], .08, 8)


def gable(p, mat, x, ymid, half, z0, rise, thick=.05):
    p.prism(mat, [(ymid - half, z0), (ymid + half, z0), (ymid, z0 + rise)], x - thick, x + thick)


def rubble(p, r, x0, x1, y0, y1, z, rise, n, small, big, mat="QuarryStone"):
    """Broken stone heaped in a box."""
    for i in range(n):
        x, y = r.uniform(x0, x1), r.uniform(y0, y1)
        u, v = (2 * x - x0 - x1) / (x1 - x0), (2 * y - y0 - y1) / (y1 - y0)
        p.ball(mat, (x, y, z + rise * (1 - u ** 4) * (1 - v * v) + r.uniform(-.04, .04)), r.uniform(small, big), (1, r.uniform(.6, 1), r.uniform(.5, .9)), 1, .3, i)


def small_wheels(c, name, x, r, parent=None, half=.345, mat="Iron"):
    p = Part(c, name, (x, 0, r), parent)
    p.cyl("Iron", (0, 0, 0), .035, half * 2 + .1, "y", seg=8)
    for s in (-1, 1):
        o = (0, s * half, 0)
        p.lathe("Tyre", o, [(r - .05, -.05), (r, -.05), (r, .03), (r + .04, .04), (r + .04, .065), (r - .05, .065), (r - .05, -.05)] if s < 0 else
                [(r - .05, -.065), (r + .04, -.065), (r + .04, -.04), (r, -.03), (r, .05), (r - .05, .05), (r - .05, -.065)], "y", 24)
        p.cyl(mat, o, .07, .12, "y", seg=12)
        for i in range(6):
            a = TAU * i / 6
            p.tube(mat, [(0, s * half, 0), (math.cos(a) * (r - .04), s * half, math.sin(a) * (r - .04))], .025, 5)
    p.done()


def m_quarry_engine(c):
    """After the Quarry Hunslets of Dinorwic and Penrhyn: no cab, a saddle tank, and the driver out in all weathers."""
    p = Part(c, "Body")
    p.box("Black", -1.95, 1.95, -.27, .27, .28, .62, .01)
    p.box("Black", -2.0, 2.05, -.86, .86, .6, .65, .008)
    for s in (-1, 1):
        p.box("Red", *sorted((s * 1.98, s * 2.08)), -.88, .88, .36, .68, .01)
        p.box("Wood", *sorted((s * 2.08, s * 2.22)), -.2, .2, .36, .62, .03)       # a block for a buffer
        p.tube("Steel", [(s * 2.2, 0, .36), (s * 2.32, 0, .3), (s * 2.3, 0, .2)], .025, 6)
    p.cyl("SmokeboxBlack", (1.5, 0, 1.24), .46, .62, "x", seg=32, bevel=.015)
    p.lathe("SmokeboxBlack", (1.81, 0, 1.24), [(.47, 0), (.42, .03), (.3, .07), (0, .09)], "x", 30)
    p.tube("Steel", [(1.92, 0, 1.24), (1.93, .07, 1.06)], .018)
    for a in span(0, TAU, TAU / 12)[:-1]:
        p.ball("SmokeboxBlack", (1.83, .4 * math.cos(a), 1.24 + .4 * math.sin(a)), .022, sub=1)
    p.lathe("SmokeboxBlack", (1.5, 0, 1.68), [(.27, -.03), (.19, .05), (.15, .14), (.15, 1.16), (.19, 1.2), (.19, 1.27), (.13, 1.3), (.11, 1.0), (0, 1.0)], "z", 26, 45)
    tank = [(-.62, .86), (-.66, 1.2), (-.6, 1.52), (-.42, 1.74), (-.18, 1.84), (.18, 1.84), (.42, 1.74), (.6, 1.52), (.66, 1.2), (.62, .86), (.5, .84), (-.5, .84)]
    p.prism("Paint", tank, -.62, 1.16, "x", .03)
    for s in (-1, 1):
        for x0, x1, z0, z1 in ((-.5, 1.04, 1.02, 1.035), (-.5, 1.04, 1.42, 1.435), (-.5, -.485, 1.02, 1.435), (1.025, 1.04, 1.02, 1.435)):
            p.box("Lining", x0, x1, *sorted((s * .6, s * .672)), z0, z1, 0)
        p.box("Brass", .02, .55, *sorted((s * .62, s * .69)), 1.15, 1.29, .006)
        p.text("Black", "BETSY", (.285, s * .694, 1.22), .085, s)
        p.tube("Steel", [(-.6, s * .5, 1.78), (1.1, s * .5, 1.78)], .016, 6)
        # cylinders and slidebars, out in front of the wheels
        p.cyl("Black", (1.28, s * .66, .46), .17, .5, "x", seg=20, bevel=.02)
        p.box("Black", 1.05, 1.5, *sorted((s * .5, s * .8)), .58, .74, .01)
        p.box("Steel", .5, 1.04, *sorted((s * .62, s * .7)), .5, .53, .004)
        p.box("Paint", -1.98, -.95, *sorted((s * .8, s * .85)), .65, 1.5, .01)          # the coal bunkers either side of him
        p.box("Paint", -.99, -.94, *sorted((s * .5, s * .85)), .65, 1.5, .01)
        p.box("Coal", -1.92, -1.02, *sorted((s * .56, s * .8)), 1.0, 1.44, .05)
        p.tube("Brass", [(-1.98, s * .825, 1.52), (-.95, s * .825, 1.52)], .018, 6)
        for x in (-.79, .79):
            p.tube("Steel", [(x, s * .8, .65), (x, s * .8, .55)], .02, 5)
    p.cyl("Black", (-.9, 0, 1.3), .47, .6, "x", seg=28, bevel=.02)                       # the firebox end, with its fittings
    p.lathe("Brass", (-.83, 0, 1.72), [(.25, -.05), (.2, .05), (.19, .3), (.15, .42), (.06, .48), (0, .5)], "z", 24, 60)
    for s in (-1, 1):
        p.cyl("Brass", (-.83 + s * .07, 0, 2.3), .035, .22, seg=10)
    p.tube("Brass", [(-1.05, .2, 1.72), (-1.05, .2, 2.12)], .028, 8)
    p.lathe("Brass", (-1.05, .2, 2.12), [(.05, 0), (.07, .05), (.07, .15), (0, .19)], "z", 12)
    p.cyl("Brass", (-1.22, -.14, 1.5), .08, .03, "x", seg=14)
    p.tube("Steel", [(-1.45, -.38, .65), (-1.52, -.38, 1.35)], .022, 6)
    p.done()
    for i, x in enumerate((.79, -.79)):
        small_wheels(c, f"Axle{i}", x, .3, None, .345, "Red")
    for s, n in ((-1, "RodL"), (1, "RodR")):                                            # round the wheel pins, which are .12 out
        q = Part(c, n, (0, 0, .3))
        q.box("Steel", -.85, .85, *sorted((s * .46, s * .5)), -.035, .035, .008)
        for x in (-.79, .79):
            q.cyl("Steel", (x, s * .47, 0), .06, .09, "y", seg=12)
        q.done()


def m_skip(c):
    """A side-tipping wagon of the sort made by Hudson of Leeds: a steel V that rolls over on its frame."""
    p = Part(c, "Body")
    for s in (-1, 1):
        p.box("Iron", -.98, .98, *sorted((s * .22, s * .28)), .24, .36, .008)
        p.box("Iron", *sorted((s * .92, s * 1.0)), -.3, .3, .22, .38, .01)
        p.cyl("Iron", (s * 1.05, 0, .3), .1, .1, "x", seg=14, bevel=.02)
        for y in (-1, 1):
            p.tube("Iron", [(s * .86, y * .25, .34), (s * .86, 0, .78)], .03, 6)
        p.box("Iron", *sorted((s * .82, s * .9)), -.3, .3, .5, .55, .005)
    p.done()
    for i, x in enumerate((.42, -.42)):
        small_wheels(c, f"Axle{i}", x, .2)
    tub = Part(c, "Tub", (0, 0, .78))
    out = [(-.74, .62), (-.74, .4), (-.2, -.28), (.2, -.28), (.74, .4), (.74, .62)]
    inn = [(.69, .62), (.69, .42), (.17, -.23), (-.17, -.23), (-.69, .42), (-.69, .62)]
    tub.prism("RustPaint", out + inn, -.76, .76, "x", 0, 25)
    for s in (-1, 1):
        tub.prism("RustPaint", out, *sorted((s * .74, s * .79)), "x", 0, 25)
        tub.tube("RustPaint", [(-.8, s * .74, .62), (.8, s * .74, .62)], .03, 6)
        tub.tube("RustPaint", [(s * .78, -.74, .62), (s * .78, .74, .62)], .03, 6)
        tub.box("Iron", *sorted((s * .78, s * .86)), -.1, .1, -.1, .12, .01)
    o = tub.done()
    q = Part(c, "Load", (0, 0, 0), o)
    q.box("QuarryStone", -.7, .7, -.55, .55, .2, .52, .05)
    rubble(q, random.Random(4), -.68, .68, -.62, .62, .5, .3, 70, .08, .17)
    q.done()


def m_incline_wagon(c):
    """One of the pair that balance each other on the rope: level on top, with long legs on the downhill side, like those on
    the Vivian incline at Llanberis. +X is uphill, and the slope is .444."""
    K = .444
    p = Part(c, "Body")
    for s in (-1, 1):
        y = s * .8
        p.box("Iron", -2.5, 2.5, *sorted((y - s * .08, y + s * .05)), 1.5, 1.72, .01)
        p.tube("Iron", [(-2.35, y, 1.5), (-2.05, y, -.6)], .07, 6)
        p.tube("Iron", [(2.1, y, 1.5), (2.05, y, 1.2)], .07, 6)
        p.tube("Iron", [(-2.3, y, -.68), (2.3, y, 1.36)], .08, 6)                        # the frame that follows the slope
        p.tube("Iron", [(-2.2, y, .2), (.6, y, 1.5)], .05, 6)
        p.tube("Iron", [(-.2, y, .24), (-2.2, y, 1.5)], .05, 6)
        p.box("White", 2.45, 2.52, *sorted((y - s * .08, y + s * .05)), 1.72, 2.3, .01)
    for x in span(-2.4, 2.4, .4):
        p.box("WoodGrey", x - .17, x + .17, -.95, .95, 1.72, 1.79, .01)
    for x in (-1.9, 1.9):
        z = x * K + .3
        p.cyl("Iron", (x, 0, z), .05, 1.8, "y", seg=10)
        for s in (-1, 1):
            p.lathe("Tyre", (x, s * .8, z), [(.1, -.05), (.3, -.05), (.3, .05), (.1, .05), (.1, -.05)], "y", 22)
    for x in (-1.2, 1.2):                                                               # two little slate wagons ride on it
        for s in (-1, 1):
            for z in (2.3, 2.55, 2.8):
                p.box("Red", x - .95, x + .95, *sorted((s * .56, s * .62)), z, z + .09, .008)
            for d in (-.9, 0, .9):
                p.box("Red", x + d - .035, x + d + .035, *sorted((s * .54, s * .63)), 2.14, 2.9, .008)
            p.box("Iron", x - .98, x + .98, *sorted((s * .3, s * .4)), 2.06, 2.18, .008)
            for d in (-.45, .45):
                p.cyl("Iron", (x + d, s * .345, 1.97), .17, .07, "y", seg=16)
        p.box("WoodGrey", x - .95, x + .95, -.58, .58, 2.16, 2.22, .006)
    p.done()
    q = Part(c, "Load")
    r = random.Random(8)
    for x in (-1.2, 1.2):
        for y in (-.27, .27):
            for d in span(-.78, .78, .06):
                q.box("Slate", x + d - .022, x + d + .022, y - .24, y + .24, 2.22, 2.84 + r.uniform(-.05, .05), 0)
    q.done()


def m_drum_house(c):
    """At the head of the incline: a drum between two walls of slate waste, under a roof. The rope goes down towards -Y."""
    p = Part(c, "Walls")
    for s in (-1, 1):
        p.box("DryStone", *sorted((s * 2.3, s * 3.2)), -1.6, 1.8, -.8, 4.4, .05)
        p.prism("DryStone", [(s * 3.2, -.8), (s * 3.9, -.8), (s * 3.2, 2.6)], -1.2, 1.4, "y")
        p.box("Wood", *sorted((s * 2.1, s * 3.1)), -.2, .2, 2.0, 2.4, .02)
    slates(p, -3.2, 3.2, .1, 1.7, 4.4, 1.5, .3)
    for s in (-1, 1):
        gable(p, "DryStone", s * 2.9, .1, 1.7, 4.4, 1.45, .25)
    p.box("Iron", 3.2, 4.0, -1.5, -1.3, .9, 1.0, .01)
    p.tube("Steel", [(3.5, -1.7, .0), (3.6, -1.9, 1.7)], .05, 6)                          # the brake
    p.done()
    d = Part(c, "Drum", (0, 0, 2.6))
    for x in (-2.1, 0, 2.1):
        for a in span(0, TAU, TAU / 8)[:-1]:
            d.tube("Iron", [(x, 0, 0), (x, math.cos(a) * 1.2, math.sin(a) * 1.2)], .05, 5)
    for a in span(0, TAU, TAU / 20)[:-1]:
        d.box("WoodGrey", -2.15, 2.15, -.13, .13, 1.16, 1.24, .01, None) if False else d.prism("WoodGrey", [(math.cos(a + e) * q, math.sin(a + e) * q) for e, q in ((-.14, 1.16), (.14, 1.16), (.14, 1.26), (-.14, 1.26))], -2.15, 2.15)
    d.cyl("Iron", (0, 0, 0), .12, 4.5, "x", seg=12)
    for x in span(-1.9, -.5, .12):
        d.tube("Rope", [(x, math.cos(a) * 1.3, math.sin(a) * 1.3) for a in span(0, TAU, .3)], .045, 5)
    d.done()


def m_steam_shovel(c):
    """After the Ruston steam navvy of 1931 at Threlkeld Quarry. House turns, Stick swings on the jib, and Load is in the bucket."""
    p = Part(c, "Tracks")
    for s in (-1, 1):
        y0, y1 = sorted((s * 1.05, s * 1.75))
        oval = [(1.75 + .58 * math.cos(a), .6 + .58 * math.sin(a)) for a in span(-PI / 2, PI / 2, .26)] + [(-1.75 + .58 * math.cos(a), .6 + .58 * math.sin(a)) for a in span(PI / 2, PI * 1.5, .26)]
        p.prism("Iron", oval, y0 + .06, y1 - .06, "y")
        for i in range(len(oval)):                                                      # the plates
            a, b = Vector(oval[i]), Vector(oval[(i + 1) % len(oval)])
            for k in range(max(1, round((b - a).length / .3))):
                m = a + (b - a) * (k + .5) / max(1, round((b - a).length / .3))
                d = (b - a).normalized()
                p.prism("Iron", [(m.x + d.x * u - d.y * v, m.y + d.y * u + d.x * v) for u, v in ((-.12, .02), (.12, .02), (.12, -.06), (-.12, -.06))], y0, y1, "y")
        for x in span(-1.5, 1.5, .6):
            p.cyl("Steel", (x, s * 1.78, .42), .2, .06, "y", seg=16)
    p.box("Iron", -1.6, 1.6, -1.2, 1.2, .6, 1.05, .03)
    p.cyl("Iron", (0, 0, 1.2), 1.3, .36, seg=36, bevel=.03)
    p.done()
    h = Part(c, "House")
    h.box("Iron", -4.2, 2.3, -1.6, 1.6, 1.38, 1.62, .02)
    for s in (-1, 1):
        sheeting(h, "Corrugated", -4.1, .7, s * 1.58, 1.62, 4.5)
        h.box("Interior", -3.1, -1.9, *sorted((s * 1.57, s * 1.64)), 3.0, 3.9, 0)
        h.box("Iron", -3.16, -1.84, *sorted((s * 1.58, s * 1.68)), 2.92, 3.0, .01)
        h.box("Interior", -.9, .2, *sorted((s * 1.57, s * 1.635)), 1.64, 3.9, 0)
        h.box("DoorPaint", -1.66, -1.62 + .6, *sorted((s * 1.6, s * 1.69)), 3.3, 4.1, .01)
        h.text("White", "No 3", (-1.34, s * 1.697, 3.7), .3, s)
    sheeting(h, "Corrugated", -1.56, 1.56, -4.08, 1.62, 4.5, "x")
    sheeting(h, "Corrugated", -1.56, 1.56, .68, 2.9, 4.5, "x")
    h.prism("Corrugated", arch(1.78, 4.5, .55, .05), -4.3, .95, sharp=40)
    for x in (-4.08, .68):
        h.prism("Corrugated", under_roof(1.56, 1.78, 4.5, .55, 4.45), x - .03, x + .03)
    h.cyl("Black", (-.2, 0, 2.7), .75, 2.1, seg=28, bevel=.03)                           # the boiler, upright, seen through the doors
    h.lathe("SmokeboxBlack", (-3.3, 0, 4.9), [(.3, 0), (.24, .1), (.24, 1.7), (.3, 1.74), (.3, 1.86), (.2, 1.88), (.18, 1.5), (0, 1.5)], "z", 22, 45)
    foot, tip = Vector((1.9, 0, 1.75)), Vector((7.3, 0, 8.3))
    for s in (-1, 1):                                                                   # the jib, two deep girders laced together
        a, b = foot + Vector((0, s * .5, 0)), tip + Vector((0, s * .26, 0))
        for e in (0, .5):
            n = Vector((-.77, 0, .63)) * e
            m = (a + b) / 2 + Vector((-.2, 0, .18)) * (1 if e else -1)
            h.tube("Iron", [a + n * .6, m + n, b + n * .5], .09, 6)
        for t in span(.05, .95, .09):
            q = a + (b - a) * t
            h.tube("Iron", [q, q + Vector((-.3, 0, .36)) + (b - a) * .045], .035, 5)
        h.tube("Steel", [(-.4, s * .9, 6.2), b], .03, 5)
        h.tube("Iron", [(.5, s * 1.0, 1.6), (-.4, s * .9, 6.2), (-2.6, s * 1.1, 1.6)], .08, 6)
    h.tube("Iron", [(-.4, -.95, 6.2), (-.4, .95, 6.2)], .08, 6)
    h.cyl("Iron", tuple(tip), .5, .22, "y", seg=26, bevel=.03)
    h.cyl("Iron", (4.5, 0, 4.95), .36, 1.2, "y", seg=20, bevel=.03)
    gear(h, "Iron", (4.5, .72, 4.95), .55, .12, 22)
    o = h.done()
    a = Part(c, "Stick", (4.5, 0, 4.95), o)
    for s in (-1, 1):
        a.box("Iron", -2.2, 4.0, *sorted((s * .58, s * .76)), -.14, .14, .02)
    a.box("Iron", -2.2, -2.0, -.7, .7, -.14, .14, .02)
    # the bucket: open at the top, which is towards +Z when the stick is level, with teeth at the lip
    a.prism("RustPaint", [(3.5, .9), (3.5, -.85), (5.0, -1.1), (5.25, -.95), (5.25, -.85), (3.62, -.68), (3.62, .9)], -.85, .85, "y", .015)
    a.prism("RustPaint", [(5.05, -1.08), (5.5, .9), (5.38, .9), (4.95, -.98)], -.85, .85, "y", .01)
    for s in (-1, 1):
        a.prism("RustPaint", [(3.5, .9), (3.5, -.85), (5.05, -1.08), (5.5, .9)], *sorted((s * .78, s * .87)), "y", .01)
    for y in span(-.7, .7, .35):
        a.prism("Steel", [(5.36, .8), (5.52, .8), (5.5, 1.35)], y - .08, y + .08, "y")
    a.tube("Iron", [(4.4, -.85, .7), (4.4, -.6, 1.7), (4.4, .6, 1.7), (4.4, .85, .7)], .06, 6)
    b = a.done()
    q = Part(c, "Load", (0, 0, 0), b)
    q.box("QuarryStone", 3.64, 5.25, -.76, .76, -.5, .62, .05)
    rubble(q, random.Random(5), 3.7, 5.3, -.7, .7, .6, .35, 50, .14, .27)
    q.done()


def m_crusher(c):
    """The mill, after those at Cliffe Hill and Threlkeld: skips tip into it from the floor of the quarry behind, six centimetres
    up, and broken stone runs down through the bins into wagons in front."""
    p = Part(c, "Mill")
    C = "Corrugated"
    r = random.Random(6)
    # the bins, standing on legs beside the line
    for s in (.6, 5.6):
        sheeting(p, C, -7.0, 4.0, s, 4.3, 9.4)
    for x in (-7.0, 4.0):
        sheeting(p, C, .6, 5.6, x, 4.3, 9.4, "x")
        gable(p, C, x, 3.1, 2.5, 9.4, 1.9)
    sheet_roof(p, "RoofIron", -7.0, 4.0, 3.1, 2.5, 9.4, 1.9)
    p.box("WoodGrey", -7.1, 4.1, .5, 5.7, 4.0, 4.35, .02)
    for x in span(-6.9, 3.9, 2.7):
        for y in (.8, 5.4):
            p.box("Wood", x - .19, x + .19, y - .19, y + .19, -.8, 4.1, .02)
        p.tube("Wood", [(x, .8, 2.6), (x, 2.2, 4.0)], .1, 6)
        p.tube("Wood", [(x, .8, .2), (x, 5.4, 3.4)], .07, 6)
    for x in (-5.5, -2.8, -.1, 2.6):                                                     # a chute for each size of stone
        p.prism("Iron", [(1.4, 4.1), (-.4, 3.95), (-.95, 3.55), (-.85, 3.42), (1.0, 3.35), (1.4, 3.5)], x - .6, x + .6)
        p.tube("Steel", [(x + .7, -.3, 3.8), (x + .7, -.5, 4.6)], .035, 6)
        for d in (-.55, .55):
            sash(p, x + d * .1, 6.3, .55, .5, .6) if d > 0 else None
    p.box("White", -5.2, 2.2, .46, .53, 8.1, 9.2, .01)
    p.text("Black", "CRAGWELL GRANITE", (-1.5, .45, 8.65), .62, -1)
    # the crusher house behind, as high as the quarry floor and the same again
    for y in (5.7, 11.4):
        sheeting(p, C, -7.4, -.6, y, 5.9 if y > 6 else 5.0, 11.8)
    for x in (-7.4, -.6):
        sheeting(p, C, 5.7, 11.4, x, 4.6, 11.8, "x")
        gable(p, C, x, 8.55, 2.85, 11.8, 2.1)
    sheet_roof(p, "RoofIron", -7.4, -.6, 8.55, 2.85, 11.8, 2.1)
    p.box("StoneWall", -7.6, -.4, 5.6, 11.6, -.8, 4.7, .03)
    for x in (-6.2, -4.0, -1.8):
        sash(p, x, 8.3, 11.45, .8, 1.0, 1)
        sash(p, x, 10.2, 5.62, .7, .8, -1)
        sash(p, x, 2.2, 5.55, .6, .9, -1)
    # where the skips are tipped: a dark mouth with a sloping lip and a stout baulk
    p.box("Interior", -6.6, -1.4, 11.3, 11.52, 5.95, 7.6, 0)
    p.box("Iron", -6.9, -1.1, 11.36, 11.62, 7.55, 7.75, .02)
    p.prism("Iron", [(11.4, 5.5), (12.5, 6.1), (12.5, 6.0), (11.4, 5.3)], -6.6, -1.4, "x")
    p.box("Sleeper", -6.9, -1.1, 12.45, 12.75, 5.85, 6.3, .03)
    p.box("DryStone", -10.5, 9.5, 11.6, 12.5, -.8, 5.95, .05)                            # the wall that holds the quarry floor up
    # elevator up to the screens, in a slanting gallery on a trestle, and what falls from the end of it
    a, b = Vector((-.6, 8.4, 6.4)), Vector((8.0, 8.4, 11.2))
    d = (b - a).normalized()
    n = Vector((-d.z, 0, d.x))
    for z, mat, w in ((0, "WoodGrey", 1.0), (1.7, "RoofIron", 1.15)):
        p.prism(mat, [((a + n * z).x, (a + n * z).z), ((b + n * z).x, (b + n * z).z), ((b + n * (z + .12)).x, (b + n * (z + .12)).z), ((a + n * (z + .12)).x, (a + n * (z + .12)).z)], 8.4 - w, 8.4 + w, "y")
    for s in (-1, 1):
        y = 8.4 + s * .95
        p.prism(C, [((a + n * .1).x, (a + n * .1).z), ((b + n * .1).x, (b + n * .1).z), ((b + n * 1.7).x, (b + n * 1.7).z), ((a + n * 1.7).x, (a + n * 1.7).z)], y - .03, y + .03, "y")
        for t in span(.06, .98, .115):
            q = a + (b - a) * t
            p.tube("WoodGrey", [(q + n * .1).to_tuple()[:1] + (8.4 + s * .99,) + ((q + n * .1).z,), (q + n * 1.7).to_tuple()[:1] + (8.4 + s * .99,) + ((q + n * 1.7).z,)], .05, 4)
        for x, z in ((3.4, 8.5), (6.9, 10.4)):
            p.tube("Wood", [(x, y, z), (x, 8.4 + s * 1.7, -.8)], .13, 6)
    for x, z in ((3.4, 8.5), (6.9, 10.4)):
        for k in (.25, .6):
            p.tube("Wood", [(x, 8.4 - 1.7 + .7 * k, z * k), (x, 8.4 + 1.7 - .7 * k, z * k)], .08, 5)
        p.tube("Wood", [(x, 6.9, 1.0), (x, 9.4, z * .6)], .06, 5)
    p.prism("Iron", [(8.0, 11.0), (8.7, 10.4), (8.7, 9.2), (8.3, 9.2), (7.7, 10.6)], 7.9, 8.9, "y")
    t = bmesh.new()                                                                     # the heap under it
    bmesh.ops.create_cone(t, cap_ends=True, segments=30, radius1=3.7, radius2=.1, depth=3.9)
    for v in t.verts:
        k = 1 + r.uniform(-.07, .07)
        v.co = Vector((8.5 + v.co.x * k, 8.0 + v.co.y * k, 1.15 + v.co.z))
    p.take(t, "QuarryStone", True, True, 80)
    for i in range(330):
        e, f = r.uniform(0, TAU), math.sqrt(r.random())
        p.ball("QuarryStone", (8.5 + 3.8 * f * math.cos(e), 8.0 + 3.8 * f * math.sin(e), 3.0 * (1 - f) + .02), r.uniform(.09, .2), (1, r.uniform(.6, 1), .8), 1, .3, i)
    # the engine house, its chimney banded with iron
    p.box("Brick", 5.2, 9.2, 1.0, 4.4, -.8, 3.4, .03)
    slates(p, 5.2, 9.2, 2.7, 1.7, 3.4, 1.3, .25)
    for s, x in ((-1, 5.2), (1, 9.2)):
        gable(p, "Brick", x - s * .08, 2.7, 1.7, 3.4, 1.28, .07)
    sash(p, 6.2, .9, .95, .6, 1.3)
    door(p, 8.0, .95, 0, .5, 2.0)
    p.lathe("Brick", (-8.9, 3.2, -.8), [(.85, 0), (.85, 1.6), (.72, 1.8), (.5, 13.6), (.62, 13.8), (.62, 14.3), (.42, 14.4), (.4, 13.0), (0, 13.0)], "z", 24, 40)
    for z in (4, 7, 10):
        p.lathe("Iron", (-8.9, 3.2, z), [(.74 - z * .019, 0), (.76 - z * .019, 0), (.76 - z * .019, .12), (.74 - z * .019, .12)], "z", 24)
    p.done()


def m_stone_shed(c):
    """Where setts and kerbs are dressed: open arches along the front, and a man at a bench in every one."""
    p = Part(c, "Shed")
    W, D, H = 8.4, 2.6, 3.0
    p.box("DryStone", -W, W, D - .5, D, -.8, H, .04)
    for s in (-1, 1):
        p.box("DryStone", *sorted((s * (W - .5), s * W)), -D, D, -.8, H, .04)
        gable(p, "DryStone", s * (W - .25), 0, D, H, 1.9, .25)
    p.box("Interior", -W + .4, W - .4, D - .56, D - .5, 0, H, 0)
    for k in range(6):
        x = -W + .4 + k * (2 * W - .8) / 5
        p.box("DryStone", x - .38, x + .38, -D, -D + .6, -.8, H, .04)
    p.box("Wood", -W + .1, W - .1, -D - .02, -D + .5, H - .32, H + .02, .02)
    slates(p, -W, W, 0, D, H, 1.95, .35)
    r = random.Random(12)
    for k in range(5):
        x = -W + .4 + (k + .5) * (2 * W - .8) / 5
        p.box("Wood", x - .8, x + .5, -.5, .1, .7, .84, .02)
        for d in (-.7, .4):
            p.box("Wood", x + d - .07, x + d + .07, -.4, 0, 0, .7, .01)
        p.box("QuarryStone", x - .4, x + .05, -.42, 0, .84, 1.1, .04)
        for j in range(3):                                                              # finished setts, stacked outside
            for i in range(5 - j):
                p.box("QuarryStone", x - .95 + .3 * i + .15 * j, x - .68 + .3 * i + .15 * j, -D - .95, -D - .6, .26 * j, .25 + .26 * j, .03)
    for i in range(150):
        p.ball("QuarryStone", (r.uniform(-W, W), -D - .4 - abs(r.gauss(0, .9)), .03), r.uniform(.05, .13), (1, .8, .7), 1, .3, i)
    p.done()


def m_caban(c):
    """Where the men eat and the hooter lives, after the cabans of the Welsh quarries."""
    p = Part(c, "Caban")
    p.box("DryStone", -2.5, 2.5, -1.7, 1.7, -.8, 2.5, .05)
    slates(p, -2.5, 2.5, 0, 1.7, 2.5, 1.4, .25)
    for s in (-1, 1):
        gable(p, "DryStone", s * 2.3, 0, 1.7, 2.5, 1.38, .2)
    door(p, -.9, -1.72, 0, .45, 1.9)
    sash(p, .9, 1.0, -1.72, .55, .8)
    chimney(p, 2.1, 0, 2.6, 4.9, 1)
    p.tube("Iron", [(-2.2, 0, 3.4), (-2.2, 0, 5.3)], .07, 8)                               # the hooter, on a pipe of its own
    p.lathe("Brass", (-2.2, 0, 5.3), [(.12, 0), (.16, .1), (.16, .5), (.28, .62), (.3, .68), (.1, .7), (0, .74)], "z", 20, 50)
    p.box("Wood", -.1, 2.0, -2.5, -2.1, .55, .64, .01)
    for x in (.1, 1.8):
        p.box("Wood", x - .06, x + .06, -2.45, -2.15, 0, .55, .01)
    p.done()


def m_stone_stack(c):
    """Kerbs and blocks waiting for a wagon."""
    p = Part(c, "Stack")
    r = random.Random(14)
    for j in range(4):
        for i in range(4):
            if j == 3 and i in (0, 3):
                continue
            x = -1.5 + i * .95
            p.box("QuarryStone", x, x + .88, -.6 + r.uniform(-.04, .04), .6 + r.uniform(-.04, .04), .34 * j, .34 * j + .32, .04)
    for x in (-1.2, 1.9):
        p.box("QuarryStone", x, x + .7, -1.3, -.75, 0, .5, .05, Matrix.Rotation(.3 * x, 3, "Z"))
    p.done()


def m_rock_fall(c):
    """What a blast brings down."""
    p = Part(c, "Rocks")
    r = random.Random(15)
    for i in range(130):
        a, d = r.uniform(0, TAU), r.random() ** .7
        s = r.uniform(.2, .75) * (1.1 - .6 * d)
        p.ball("QuarryStone", (4.2 * d * math.cos(a), 2.6 * d * math.sin(a), 1.5 * (1 - d) ** 1.3 + s * .3), s, (1, r.uniform(.6, 1), r.uniform(.5, .85)), 1, .28, i)
    p.done()


def m_stone_wagon(c):
    """A quarry company's own low wagon, after the granite wagons of Cliffe Hill and Enderby: granite is heavy, so four planks will do."""
    L, W, Z, T = 2.60, 1.27, 1.36, 2.28
    p = Part(c, "Body")
    chassis(p, L, (1.43, -1.43), "WagonGrey", False, False)
    p.box("WoodGrey", -L, L, -W + .05, W - .05, 1.3, Z + .03, .006)
    for s in (-1, 1):
        o = s * W
        for x0, x1, k in ((-L, -.66, 5), (.66, L, 6), (-.64, .64, 8)):
            planks(p, "WagonGrey", x0, x1, *sorted((s * (W - .085), o)), Z - .04, T, 4, k + s)
        planks(p, "WagonGrey", *sorted((s * (L - .085), s * L)), -W + .08, W - .08, Z - .04, T, 4, 9 + s)
        for x in (-L, L):
            d = 1 if x > 0 else -1
            p.box("Iron", *sorted((x + d * .016, x - d * .3)), *sorted((o - s * .02, o + s * .016)), Z - .03, T + .01, .006)
            p.box("Iron", *sorted((x - d * .02, x + d * .016)), *sorted((o + s * .016, o - s * .3)), Z - .03, T + .01, .006)
            p.rivets("Iron", [(x - d * e, o + s * .016, z) for e in (.06, .24) for z in span(Z + .06, T, .2)], (0, s, 0), .022)
        for x in (-.7, .7, -1.65, 1.65):
            p.box("Iron", x - .04, x + .04, *sorted((o - s * .01, o + s * .04)), 1.02, T, .008)
            p.rivets("Iron", [(x, o + s * .04, z) for z in span(Z + .05, T, .2)], (0, s, 0), .02)
        for x in (-.4, .4):
            p.box("Iron", x - .035, x + .035, *sorted((o - s * .01, o + s * .03)), 1.26, T - .06, .006)
        for y in (-.5, .5):
            p.box("WagonGrey", *sorted((s * L, s * (L + .11))), y - .085, y + .085, .98, T - .02, .015)
    lettering(p, [["CRAGWELL", 0, 1.98, .27], ["GRANITE", -1.6, 1.62, .16], ["10 Tons", 1.62, 1.62, .13]], W + .05)
    p.done()
    p = Part(c, "Load")
    p.box("QuarryStone", -L + .09, L - .09, -W + .09, W - .09, 1.42, 2.1, .05)
    rubble(p, random.Random(17), -L + .17, L - .17, -W + .17, W - .17, 2.1, .42, 330, .08, .18)
    p.done()
    for i, x in enumerate((1.43, -1.43)):
        wheelset(c, f"Axle{i}", x, .53, 8, "Wheel")


# --- the forest --------------------------------------------------------------
# The loggers' railway is three feet between the rails, 1.05 cm here, so its rails are .525 either side.

def log_(p, a, b, r, seed=0, bark="Bark"):
    """A felled trunk from a to b, a little crooked, its sawn ends pale."""
    k = random.Random(seed)
    a, b = Vector(a), Vector(b)
    d = (b - a).normalized()
    side = d.cross(Vector((0, 0, 1)) if abs(d.z) < .9 else Vector((1, 0, 0))).normalized()
    up = side.cross(d)
    n = 5
    pts = [a + (b - a) * i / n + side * k.uniform(-.05, .05) * r * 2 + up * k.uniform(-.05, .05) * r * 2 for i in range(n + 1)]
    p.tube(bark, [q.to_tuple() for q in pts], r, 11)
    for q, s in ((pts[0], -1), (pts[-1], 1)):
        t = bmesh.new()
        ring = [t.verts.new(q + d * s * .012 + (side * math.cos(TAU * i / 11) + up * math.sin(TAU * i / 11)) * r * .9) for i in range(11)]
        t.faces.new(ring if s > 0 else ring[::-1])
        p.take(t, "Wood", False, True)


def truck(c, name, x, parent=None, r=.38, half=.525, gears=False):
    """Two axles in a frame that turns under what it carries."""
    o = Part(c, name, (x, 0, r), parent)
    for s in (-1, 1):
        y = s * .74
        o.box("Iron", -.98, .98, *sorted((y - .05, y + .05)), .10, .2, .01)
        o.box("Iron", -.85, .85, *sorted((y - .04, y + .04)), -.18, -.1, .01)
        for d in (-.55, .55):
            o.box("Iron", d - .13, d + .13, *sorted((y - .07, y + .09)), -.15, .16, .02)
        for d in (-.14, 0, .14):
            o.cyl("Iron", (d, y, 0), .055, .22, seg=8)
    o.box("Iron", -.2, .2, -.78, .78, .12, .26, .02)
    if gears:                                       # the bevel gears are on the outside, on the shaft's side
        for d in (-.55, .55):
            o.lathe("Steel", (d, -.86, 0), [(0, -.05), (.33, -.05), (.3, .03), (.1, .06), (0, .06)], "y", 26, 30)
    b = o.done()
    for i, d in enumerate((.55, -.55)):
        small_wheels(c, f"{name}Axle{i}", d, r, b, half)
        bpy.data.objects[f"{name}Axle{i}"].location.z = 0
    return b


def m_log_engine(c):
    """A two-truck Shay, after Cass and the West Side Lumber Company's: the boiler set over to the left to make room for three upright
    cylinders on the right, which turn a shaft along the outside of all the wheels."""
    p = Part(c, "Body")
    B, Z, L = .2, 2.0, .58                                    # boiler: how far over, how high, how thick
    for s in (-1, 1):
        p.box("Black", -4.0, 3.9, *sorted((s * .42, s * .56)), .82, 1.12, .015)
        p.box("Wood", *sorted((s * 4.0 - .05, s * 4.15 - .05)), -1.25, 1.25, .62, 1.0, .03)
        p.box("Iron", *sorted((s * 4.1, s * 4.4)), -.12, .12, .66, .86, .03)
        p.tube("Steel", [(s * 4.12, .8, .95), (s * 4.25, .8, 1.3), (s * 4.25, 1.15, 1.3)], .025, 5)
    p.box("Black", -4.0, 3.95, -1.18, 1.18, 1.1, 1.17, .01)
    # boiler, smokebox, and a wide spark-arresting chimney
    p.cyl("Black", (1.25, B, Z), L, 3.5, "x", seg=36, bevel=.015)
    for x in (.2, 1.1, 2.0):
        p.cyl("Steel", (x, B, Z), L + .012, .05, "x", seg=36)
    p.cyl("SmokeboxBlack", (3.25, B, Z), L + .02, .75, "x", seg=36, bevel=.015)
    p.lathe("SmokeboxBlack", (3.62, B, Z), [(.57, 0), (.5, .05), (.35, .09), (0, .11)], "x", 32)
    for a in span(0, TAU, TAU / 14)[:-1]:
        p.ball("SmokeboxBlack", (3.66, B + .5 * math.cos(a), Z + .5 * math.sin(a)), .024, sub=1)
    p.box("SmokeboxBlack", 2.95, 3.55, B - .4, B + .4, 1.15, 1.6, .04)
    p.lathe("SmokeboxBlack", (3.25, B, Z + L - .05), [(.3, 0), (.22, .08), (.19, .2), (.19, .5), (.46, .95), (.5, 1.05), (.5, 1.15), (.34, 1.38), (.27, 1.4), (.25, 1.3), (0, 1.3)], "z", 30, 35)
    for x, r, h in ((2.25, .27, .5), (1.05, .3, .62)):         # sand, and steam
        p.lathe("Black", (x, B, Z + L - .06), [(r + .1, 0), (r, .1), (r, h * .7), (r * .75, h * .92), (0, h)], "z", 28, 55)
    p.lathe("Brass", (.35, B, Z + L - .03), [(.07, 0), (.07, .2), (.13, .25), (.2, .5), (.22, .52), (0, .6)], "z", 20)          # bell
    p.tube("Steel", [(.35, B - .24, Z + L), (.35, B - .24, 3.06), (.35, B + .24, 3.06), (.35, B + .24, Z + L)], .03, 6)
    p.cyl("Brass", (.72, B, 2.85), .05, .42, seg=10)
    p.box("SmokeboxBlack", 3.5, 3.82, B - .17, B + .17, Z + .62, Z + .66, .01)
    p.cyl("SmokeboxBlack", (3.68, B, Z + .85), .2, .3, "x", seg=20, bevel=.02)
    p.cyl("Lamp", (3.835, B, Z + .85), .15, .02, "x", seg=20)
    p.tube("Steel", [(-.1, B + .7, Z + .25), (3.3, B + .7, Z + .25)], .025, 6)
    # the three cylinders, standing up against the side of the boiler
    for i, x in enumerate((.95, .42, -.11)):
        p.cyl("Black", (x, -.86, 2.12), .21, .62, seg=20, bevel=.02)
        for z in (1.79, 2.45):
            p.cyl("Steel", (x, -.86, z), .235, .05, seg=20)
        p.cyl("Black", (x + .02, -.62, 2.2), .12, .5, seg=12)
        for s in (-1, 1):
            p.box("Steel", x + s * .16 - .03, x + s * .16 + .03, -.92, -.8, .8, 1.8, .005)
        p.tube("Copper", [(x, -.72, 2.42), (x, -.5, 2.66), (x, B - .3, 2.58)], .035, 6)
    p.box("Black", -.42, 1.26, -1.1, -.62, .46, .58, .01)
    p.box("Black", -.42, 1.26, -.72, -.58, .5, 2.2, .01)
    # cab and bunker
    C0, C1 = -2.3, -.5
    for s in (-1, 1):
        y = s * 1.18
        p.box("Paint", C0, C1, *sorted((y, y - s * .05)), 1.15, 2.1, .008)
        for x in (C0 + .05, -1.4, C1 - .05):
            p.box("Paint", x - .05, x + .05, *sorted((y, y - s * .05)), 2.05, 3.05, .005)
        p.box("Paint", C0, C1, *sorted((y, y - s * .05)), 2.95, 3.12, .005)
        p.box("Cream", C0 + .55, C1 - .5, *sorted((y, y + s * .008)), 1.45, 1.8, .003)
        p.text("Black", "3", ((C0 + C1) / 2, y + s * .012, 1.62), .24, s)
        p.tube("Brass", [(C0 - .06, y, 1.25), (C0 - .06, y, 2.5)], .02, 5)
    p.box("Paint", C1 - .05, C1, -1.18, 1.18, 1.15, 1.6, .008)
    p.box("Paint", C1 - .05, C1, -1.18, 1.18, 2.75, 3.12, .008)
    roof = [(1.34 * math.sin(a), 3.0 + .3 * math.cos(a * 1.15)) for a in span(-1.35, 1.35, .15)]
    p.prism("Black", roof + [(y, z - .06) for y, z in reversed(roof)], C0 - .28, C1 + .25, "x", 0, 60)
    p.cyl("Black", (-.75, B, 1.95), .5, .55, "x", seg=24)
    p.box("Paint", -3.95, -2.42, -1.15, 1.15, 1.17, 2.15, .03)
    for s in (-1, 1):
        p.text("Lining", "PINEHOLT", (-3.18, s * 1.158, 1.68), .2, s)
        p.tube("Brass", [(-3.95, s * 1.15, 2.18), (-2.42, s * 1.15, 2.18)], .022, 5)
    k = random.Random(5)
    for i in range(46):                                       # it burns what the mill cannot use
        a = (k.uniform(-3.75, -3.0), k.uniform(-.95, .95), k.uniform(2.0, 2.55))
        p.box("Wood", a[0], a[0] + .62, a[1], a[1] + .13, a[2], a[2] + .12, .01)
    o = p.done()
    for i, x in enumerate((2.75, -2.75)):
        truck(c, f"Truck{i}", x, None, .38, .525, True)
    q = Part(c, "Shaft", (0, -.93, .38))                      # cranks in the middle, and a shaft to either end
    q.cyl("Steel", (0, 0, 0), .045, 7.0, "x", seg=10)
    for x in (-3.2, -2.1, 2.1, 3.2):
        q.lathe("Steel", (x, 0, 0), [(0, -.06), (.07, -.06), (.17, .05), (0, .05)], "x", 16, 30)
    for x in (-1.3, 1.9):
        q.box("Steel", x - .14, x + .14, -.09, .09, -.05, .05, .01)
        q.box("Steel", x - .14, x + .14, -.05, .05, -.09, .09, .01)
    for i, x in enumerate((.95, .42, -.11)):
        a = TAU * i / 3
        for s in (-1, 1):
            w = [(-.14 * math.sin(a) * g + .07 * h * math.cos(a), .14 * math.cos(a) * g + .07 * h * math.sin(a)) for g, h in ((-.5, -1), (-.5, 1), (1.5, 1), (1.5, -1))]
            q.prism("Steel", w, x + s * .09 - .025, x + s * .09 + .025)
        q.cyl("Steel", (x, -.14 * math.sin(a), .14 * math.cos(a)), .06, .2, "x", seg=10)
        q.cyl("Steel", (x, 0, 0), .2, .05, "x", seg=18)
    q.done()
    for i, x in enumerate((.95, .42, -.11)):
        q = Part(c, f"Piston{i}", (x, -.93, .38))
        q.box("Steel", -.035, .035, -.045, .045, 0, 1.0, .01)
        q.cyl("Steel", (0, 0, 1.25), .035, .55, seg=8)
        q.done()


def m_log_car(c):
    """A skeleton log car: one stout beam, a bunk over each truck, and the load held on by chains."""
    p = Part(c, "Body")
    p.box("Sleeper", -3.1, 3.1, -.17, .17, .74, 1.02, .02)
    for s in (-1, 1):
        p.box("Sleeper", *sorted((s * 2.2 - .16, s * 2.2 + .16)), -1.2, 1.2, 1.0, 1.24, .02)
        p.box("Iron", *sorted((s * 2.2 - .17, s * 2.2 + .17)), -1.2, 1.2, 1.24, 1.27, .003)
        for y in (-1.1, 1.1):
            p.prism("Iron", [(y - .1, 1.26), (y + .1, 1.26), (y + (.1 if y > 0 else -.1), 1.55)], s * 2.2 - .08, s * 2.2 + .08)
        p.box("Iron", *sorted((s * 3.1, s * 3.5)), -.09, .09, .78, .94, .03)
        p.cyl("Iron", (s * 2.2 + .35, .3, 1.15), .025, .7, seg=6)
        p.lathe("Iron", (s * 2.2 + .35, .3, 1.5), [(.15, -.02), (.18, 0), (.15, .02), (.13, 0), (.15, -.02)], "z", 14)
    p.done()
    for i, x in enumerate((2.2, -2.2)):
        truck(c, f"Truck{i}", x)
    q = Part(c, "Load")
    for i, (y, z, r) in enumerate(((-.68, 1.68, .41), (.1, 1.66, .39), (.82, 1.62, .34), (-.3, 2.3, .36), (.44, 2.26, .35))):
        log_(q, (-3.55 + .12 * i, y, z), (3.6 - .1 * ((i * 3) % 5), y, z), r, i)
    for s in (-1, 1):
        q.tube("Iron", [(s * 1.6, -1.15, 1.3), (s * 1.6, -1.12, 1.8), (s * 1.6, -.7, 2.52), (s * 1.6, -.1, 2.68), (s * 1.6, .55, 2.62), (s * 1.6, 1.1, 2.0), (s * 1.6, 1.15, 1.3)], .03, 5)
    q.done()


def m_log(c):
    p = Part(c, "Log")
    log_(p, (-3.55, 0, 0), (3.55, 0, 0), .4, 3)
    p.done()


def m_log_pile(c):
    p = Part(c, "Pile")
    k = 0
    for row, n in enumerate((6, 5, 4, 2)):
        for i in range(n):
            k += 1
            y = (i - (n - 1) / 2) * .84 + .1 * math.sin(k * 3)
            log_(p, (-3.5 + .35 * math.sin(k * 7), y, .4 + row * .72), (3.5 + .35 * math.cos(k * 5), y, .4 + row * .72), .33 + .07 * math.sin(k * 2.3), k)
    p.done()


def boards_(p, x0, x1, y0, y1, z0, rows, seed):
    """Sawn planks stacked to dry, with laths between."""
    k = random.Random(seed)
    for r in range(rows):
        z = z0 + r * .19
        for x in (x0 + .3, (x0 + x1) / 2, x1 - .3):
            p.box("WoodGrey", x - .05, x + .05, y0, y1, z, z + .05, 0)
        n = max(2, int((y1 - y0) / .3))
        for i in range(n):
            a = y0 + (y1 - y0) * i / n
            p.box("Wood", x0 + k.uniform(-.08, .08), x1 + k.uniform(-.08, .08), a + .012, a + (y1 - y0) / n - .012, z + .05, z + .19, .005)


def m_plank_stack(c):
    p = Part(c, "Stack")
    for x in (-1.7, 0, 1.7):
        p.box("Sleeper", x - .12, x + .12, -1.0, 1.0, -.1, .22, .01)
    boards_(p, -2.3, 2.3, -.95, .95, .22, 10, 3)
    p.done()


def m_boulder(c):
    """One lump of granite, about a centimetre through."""
    p = Part(c, "Boulder")
    p.ball("QuarryStone", (0, 0, 0), .55, (1, .85, .8), 2, .22, 5)
    p.done()


def m_alphorn(c):
    """Four metres of hollowed spruce, bound with cane and turned up at the far end. It is held to the lips at the origin."""
    p = Part(c, "Horn")
    way = [(0, 0), (.9, -.37), (1.9, -.78), (2.9, -1.16), (3.5, -1.33), (3.85, -1.34), (4.1, -1.2), (4.28, -.98)]
    for i, ((x0, z0), (x1, z1)) in enumerate(zip(way, way[1:])):
        p.tube("Teak", [(x0, 0, z0), (x1, 0, z1)], .03 + .011 * i, 10)
        p.ball("Teak", (x1, 0, z1), .035 + .011 * i, sub=2)
    d = Vector((.18, 0, .22)).normalized()
    for k in range(6):
        q = Vector((4.28, 0, -.98)) + d * .06 * k
        p.ball("Teak", q, .1 + .018 * k, sub=2)
    p.ball("Interior", Vector((4.28, 0, -.98)) + d * .4, .15, sub=2)
    for i in (1, 2, 3):
        p.ball("Rope", (way[i][0], 0, way[i][1]), .07 + .01 * i, (.6, 1, 1), 2)
    p.done()


def m_stump(c):
    p = Part(c, "Stump")
    k = random.Random(8)
    prof = [(.95, -.3), (.72, .05), (.56, .3), (.5, .75)]
    p.lathe("Bark", (0, 0, 0), prof + [(0, .76)], "z", 15, 40)
    p.cyl("Wood", (0, 0, .765), .47, .02, seg=15)
    for i in range(5):
        a = TAU * i / 5 + k.uniform(-.3, .3)
        p.tube("Bark", [(.45 * math.cos(a), .45 * math.sin(a), .35), (.95 * math.cos(a), .95 * math.sin(a), .0), (1.3 * math.cos(a), 1.3 * math.sin(a), -.2)], .16, 6)
    for i in range(14):                                       # chips
        a, d = k.uniform(0, TAU), k.uniform(.8, 1.7)
        p.box("Wood", d * math.cos(a), d * math.cos(a) + .16, d * math.sin(a), d * math.sin(a) + .08, .0, .05, 0)
    p.done()


def board_wall(p, mat, x0, x1, y, z0, z1, axis="y", seed=0, out=-1):
    """Upright boards with a batten over every joint. `out` is the way it faces."""
    k = random.Random(seed)
    n = max(3, int((x1 - x0) / .42))
    w = (x1 - x0) / n
    for i in range(n):
        a = x0 + i * w
        d = k.uniform(0, .025)
        u, v = sorted((y - out * .06, y + out * d))
        e, f = sorted((y, y + out * .05))
        if axis == "y":
            p.box(mat, a + .006, a + w - .006, u, v, z0, z1 + k.uniform(-.03, .03), 0)
            p.box(mat, a - .035, a + .035, e, f, z0, z1, 0)
        else:
            p.box(mat, u, v, a + .006, a + w - .006, z0, z1 + k.uniform(-.03, .03), 0)
            p.box(mat, e, f, a - .035, a + .035, z0, z1, 0)


def m_sawmill(c):
    """After the mills at Tigerton, Clearwater and on countless log ponds: logs ride up a wet slide out of the water into the end of an
    upper floor, go to and fro past the saw, and come out as planks on the dock in front."""
    p = Part(c, "Mill")
    X, D, F, E, R = 11.0, 4.2, 2.3, 6.4, 2.6                 # half length, half depth, floor, eaves, rise of the roof
    M = "BarnRed"
    for x in span(-X + .2, X - .2, (2 * X - .4) / 8):          # it stands on posts, on a bank of stones
        for y in (-D + .15, 0, D - .15):
            p.box("Sleeper", x - .16, x + .16, y - .16, y + .16, -1.6, F, .02)
        p.tube("Sleeper", [(x, -D + .15, .2), (x, 0, F - .2)], .07, 5)
    p.box("WoodGrey", -X - .1, X + .1, -D - .1, D + .1, F - .22, F, .01)
    board_wall(p, M, -X, X, D, F, E, "y", 2, 1)
    board_wall(p, M, 1.5, X, -D, F, E, "y", 3, -1)             # the front is open where the saw is
    board_wall(p, M, -X, 1.5, -D, E - .9, E, "y", 4, -1)
    for x in (-X + .15, -6.9, -2.7, 1.4):
        p.box("Wood", x - .14, x + .14, -D - .02, -D + .26, F, E, .01)
    board_wall(p, M, -D, D, X, F, E, "x", 5, 1)
    board_wall(p, M, -D, -1.1, -X, F, E, "x", 6, -1)           # and there is a hole in the end for the logs
    board_wall(p, M, 1.1, D, -X, F, E, "x", 7, -1)
    board_wall(p, M, -1.1, 1.1, -X, F + 2.5, E, "x", 8, -1)
    for s in (-1, 1):
        gable(p, M, s * (X - .05), 0, D, E, R * .98)
    sheet_roof(p, "RoofIron", -X, X, 0, D, E, R, .5)
    board_wall(p, M, -4.5, 4.5, -1.25, E + 1.7, E + 3.1, "y", 9, -1)       # a lantern along the ridge, to let out dust and steam
    board_wall(p, M, -4.5, 4.5, 1.25, E + 1.7, E + 3.1, "y", 10, 1)
    for s in (-1, 1):
        gable(p, M, s * 4.45, 0, 1.25, E + 1.7, 2.1)
        for x in span(-3.6, 3.6, 1.8):
            sash(p, x, E + 2.55, s * 1.3, .7, .55, s)
    sheet_roof(p, "RoofIron", -4.5, 4.5, 0, 1.25, E + 3.1, .8, .3)
    for x in (3.0, 5.4, 7.8, 10.0):
        sash(p, x, 4.9, -D - .06, .8, 1.1)
    for x in span(-9, 9, 3):
        sash(p, x, 4.9, D + .06, .8, 1.1, 1)
    for y in (-2.4, 2.4):
        p.box("Interior", X + .04, X + .06, y - .5, y + .5, 4.2, 5.4, 0)
    p.box("White", 1.6, 10.6, -D + .3, -D + .37, 7.25, 8.35, .01)                         # its name on the roof, clear of the eaves
    p.text("Black", "PINEHOLT SAWMILL", (6.1, -D + .29, 7.8), .62, -1)
    for x in (2.0, 4.7, 7.5, 10.2):
        p.box("Wood", x - .06, x + .06, -D + .37, -D + .49, 6.3, 8.35, .01)
        p.tube("Wood", [(x, -D + .45, 8.1), (x, -D + 1.7, 7.35)], .045, 5)
    # inside, where it can be seen: rails for the carriage, the saw bench and its belt
    p.box("WoodGrey", -X + .2, 1.2, .4, .46, F, E, 0)
    for y in (-2.9, -2.1):
        p.box("Steel", -10.5, 1.0, y - .04, y + .04, F, F + .1, 0)
    p.box("Sleeper", -5.4, -3.6, -1.75, -.5, F, F + .75, .02)
    p.tube("Leather", [(-4.5, -.9, F + .9), (-3.2, .2, E - .4)], .09, 4)
    p.cyl("Iron", (-4.5, -1.0, F + .9), .3, .22, "y", seg=18)
    # the dock, at the height of a wagon's floor, and planks on it
    p.box("WoodGrey", 1.8, X + 5.6, -D - 2.3, -D - .05, 1.12, 1.3, .01)
    for x in span(2.1, X + 5.3, 2.2):
        for y in (-D - 2.1, -D - .3):
            p.box("Sleeper", x - .12, x + .12, y - .12, y + .12, -.6, 1.12, .01)
    for i, x in enumerate((3.0, 7.0, 12.0)):
        boards_(p, x, x + 3.2, -D - 2.0, -D - .9, 1.3, (5, 8, 6)[i], 20 + i)
    p.prism("WoodGrey", [(1.8, 1.25), (1.8, 1.1), (.0, -.2), (-.2, -.1)], -D - 1.6, -D - .6, "y")
    door(p, 4.2, -D - .06, 2.3, .5, 2.0)
    for k in range(4):                                                                     # steps down to the dock
        p.box("WoodGrey", 3.6, 4.8, -D - .32 - .2 * k, -D - .06 - .2 * k, 2.02 - .24 * k, 2.1 - .24 * k, .01)
    for x in (3.58, 4.82):
        p.prism("Wood", [(-D - .05, 2.12), (-D - .95, 1.3), (-D - .75, 1.3), (-D - .05, 1.9)], x - .03, x + .03)
    # boiler house at the far end, with two iron chimneys held by wires
    p.box("Brick", X + .1, X + 5.1, -2.2, 3.4, -.8, 3.6, .03)
    sheet_roof(p, "RoofIron", X + .1, X + 5.1, .6, 2.8, 3.6, 1.3, .25)
    for x in (X + .2, X + 5.0):
        gable(p, "Brick", x, .6, 2.8, 3.6, 1.25, .08)
    p.box("Interior", X + 2.0, X + 3.6, -2.24, -2.18, 0, 2.3, 0)
    sash(p, X + 4.35, 2.2, -2.24, .5, .9)
    for x in (X + 1.6, X + 3.4):
        p.lathe("Scorched", (x, 1.4, 3.6), [(.42, 0), (.42, 9.2), (.5, 9.25), (.5, 9.5), (.36, 9.5), (.34, 8.0), (0, 8.0)], "z", 20, 40)
        for z in (6.4, 9.2, 11.8):
            p.cyl("Iron", (x, 1.4, z), .46, .08, seg=20)
        for a in (.4, 2.6, 4.5):
            p.tube("Steel", [(x, 1.4, 11.8), (x + 2.2 * math.cos(a), 1.4 + 1.9 * math.sin(a), 4.1)], .012, 3)
    # the slide, out of the pond and in at the end
    a, b = (-X - 10.2, -1.9), (-X + .6, F + .3)
    k = (b[1] - a[1]) / (b[0] - a[0])
    for y0, y1, h in ((-.95, .95, 0), (-1.05, -.8, .55), (.8, 1.05, .55)):
        p.prism("WoodGrey", [(a[0], a[1] - .15), (b[0], b[1] - .15), (b[0], b[1] + h), (a[0], a[1] + h)], y0, y1, "y")
    for y in (-.06, .06):
        p.tube("Iron", [(a[0], y, a[1] + .04), (b[0], y, b[1] + .04)], .035, 4)
    for x in span(a[0] + 2.4, -X - .8, 2.3):
        z = a[1] + k * (x - a[0])
        for s in (-1, 1):
            p.tube("Sleeper", [(x, s * .9, z - .1), (x, s * 1.35, -2.6)], .13, 6)
        p.box("Sleeper", x - .1, x + .1, -1.2, 1.2, z - .32, z - .12, .01)
    p.box("WoodGrey", a[0] + 2.5, -X - .1, -1.95, -1.1, 1.0, 1.1, .005)                    # a plank for the man with the pole
    for x in span(a[0] + 2.8, -X - .4, 2.6):
        p.box("Sleeper", x - .09, x + .09, -1.9, -1.72, -2.6, 1.0, .01)
    p.done()
    q = Part(c, "Saw", (-4.5, -1.95, F + .95))
    q.cyl("Steel", (0, 0, 0), 1.0, .035, "y", seg=48)
    for i in range(36):
        a = TAU * i / 36
        q.box("Steel", 1.0 * math.cos(a) - .05, 1.0 * math.cos(a) + .05, -.02, .02, 1.0 * math.sin(a) - .05, 1.0 * math.sin(a) + .05, 0)
    q.cyl("Iron", (0, 0, 0), .2, .09, "y", seg=14)
    q.done()
    q = Part(c, "Carriage", (-4.5, -2.5, F + .1))
    q.box("WoodGrey", -2.6, 2.6, -.5, .45, .12, .3, .01)
    for x in (-2.1, 2.1):
        q.cyl("Iron", (x, -.4, .1), .12, .06, "y", seg=12)
        q.cyl("Iron", (x, .4, .1), .12, .06, "y", seg=12)
        q.box("Iron", x - .08, x + .08, -.5, -.38, .3, 1.15, .01)
    log_(q, (-3.1, .05, .7), (3.1, .05, .7), .38, 31)
    q.done()


def m_burner(c):
    """A wigwam burner, for the sawdust and slabs: riveted plates in a tall cone, rusty, with a dome of wire netting."""
    p = Part(c, "Burner")
    H, a, b = 9.5, 3.7, 1.55
    p.lathe("Scorched", (0, 0, 0), [(a, -.6), (a, 0), (b, H), (b - .08, H), (a - .1, 0), (0, .02)], "z", 32, 20)
    for z in (1.9, 3.8, 5.7, 7.6):
        r = a + (b - a) * z / H
        p.lathe("Scorched", (0, 0, z), [(r, -.06), (r + .05, -.05), (r + .04, .05), (r - .02, .06)], "z", 32)
    for i in range(16):
        e = TAU * i / 16
        p.tube("Scorched", [(a * 1.005 * math.cos(e), a * 1.005 * math.sin(e), 0), (b * 1.01 * math.cos(e), b * 1.01 * math.sin(e), H)], .045, 4)
    p.ball("Interior", (0, 0, H - .75), b * .9, (1, 1, .4), 2)                                # the glow of it, through the netting
    for i in range(12):
        e = TAU * i / 12
        p.tube("Iron", [(b * math.cos(t) * math.cos(e), b * math.cos(t) * math.sin(e), H + 1.25 * math.sin(t)) for t in span(0, PI / 2, PI / 12)], .03, 4)
    for t in (.3, .6, .9, 1.2):
        r = b * math.cos(t)
        p.tube("Iron", [(r * math.cos(e), r * math.sin(e), H + 1.25 * math.sin(t)) for e in span(0, TAU, TAU / 24)], .022, 4)
    p.box("Interior", -.7, .7, -a - .02, -a + .5, 0, 1.5, 0)
    p.box("Iron", -.95, -.7, -a - .14, -a + .4, 0, 1.7, .02)
    p.box("Iron", .7, .95, -a - .14, -a + .4, 0, 1.7, .02)
    # the trough that brings the waste over from the mill
    p.prism("WoodGrey", [(-9.0, 4.6), (-2.0, 6.0), (-2.0, 6.25), (-9.0, 4.85)], -.4, .4, "y")
    for x, z in ((-8.5, 4.6), (-5.2, 5.3)):
        for s in (-1, 1):
            p.tube("Sleeper", [(x, s * .35, z), (x, s * .8, -.4)], .09, 5)
        p.tube("Sleeper", [(x, -.7, .6), (x, .45, z - .5)], .05, 4)
    p.done()


def m_donkey(c):
    """A steam donkey, after the Willamette and Empire engines: an upright boiler and a pair of winding drums on a sled of two great logs,
    so that it could drag itself through the woods."""
    p = Part(c, "Sled")
    for y in (-1.15, 1.15):
        log_(p, (-4.4, y, .3), (4.4, y, .3), .42, 4 if y > 0 else 9)
    for x in (-3.9, -1.0, 1.3, 3.9):
        p.box("Sleeper", x - .2, x + .2, -1.5, 1.5, .55, .85, .02)
    p.box("WoodGrey", -4.0, -.2, -1.4, 1.4, .85, .93, .01)
    p.lathe("Scorched", (-2.3, 0, .9), [(.98, 0), (.98, 3.1), (.9, 3.2), (.42, 4.0), (.42, 5.3), (.5, 5.35), (.5, 5.5), (.36, 5.5), (.34, 4.6), (0, 4.6)], "z", 30, 35)
    for z in (1.1, 2.4, 3.85):
        p.cyl("Iron", (-2.3, 0, z), 1.01, .09, seg=30)
        p.rivets("Iron", [(-2.3 + 1.01 * math.cos(e), 1.01 * math.sin(e), z + .12) for e in span(0, TAU, TAU / 20)[:-1]], (0, 0, 1), .025)
    p.box("Interior", -3.34, -3.2, -.35, .35, 1.2, 1.8, 0)
    p.cyl("Brass", (-2.3, -1.0, 3.2), .15, .06, "y", seg=16)
    p.tube("Steel", [(-1.75, -.7, 4.2), (-1.3, -1.15, 3.9), (-.6, -1.25, 1.6)], .06, 7)
    p.cyl("Brass", (-2.0, .6, 4.45), .05, .5, seg=8)
    for s in (-1, 1):
        y = s * 1.25
        p.box("Iron", -.6, 3.7, *sorted((y - .1, y + .1)), .85, 1.15, .02)
        p.cyl("Black", (-.1, y, 1.45), .26, .9, "x", seg=18, bevel=.02)
        for x in (1.3, 2.9):
            p.box("Iron", x - .2, x + .2, *sorted((y - .11, y + .11)), 1.1, 1.75, .03)
    p.tube("Iron", [(-1.5, 1.0, 3.3), (1.0, 1.25, 1.1)], .05, 6)
    p.tube("Steel", [(2.1, -.7, .9), (2.0, -.72, 2.6)], .035, 5)
    p.tube("Steel", [(2.1, -.35, .9), (2.15, -.35, 2.5)], .035, 5)
    k = random.Random(4)
    for i in range(30):
        x, y = k.uniform(-4.0, -3.5), k.uniform(-1.2, .9)
        p.box("Wood", x, x + .5, y, y + .14, .93 + .13 * (i % 5), 1.05 + .13 * (i % 5), .01)
    p.done()
    for i, (x, r) in enumerate(((1.3, .62), (2.9, .5))):
        q = Part(c, f"Drum{i}", (x, 0, 1.55))
        q.cyl("Rope", (0, 0, 0), r * .72, 1.7, "y", seg=20)
        for s in (-1, 1):
            q.lathe("Iron", (0, s * .92, 0), [(0, -.06), (r, -.06), (r, .06), (0, .06)], "y", 28, 30)
            for a in span(0, TAU, TAU / 6)[:-1]:
                q.tube("Steel", [(0, s * 1.0, 0), (r * .9 * math.cos(a), s * 1.0, r * .9 * math.sin(a))], .035, 4)
        q.done()


SPAR = 25.0


def m_spar(c):
    """A spar tree: the tallest fir on the hill, its top and branches cut off by a climber, held upright by wires, with the blocks the
    hauling ropes run through."""
    p = Part(c, "Spar")
    n = 9
    pts = [(.12 * math.sin(i * 1.3), .1 * math.cos(i * 1.9), -.4 + (SPAR + .4) * i / n) for i in range(n + 1)]
    for i in range(n):
        p.tube("Bark", [pts[i], pts[i + 1]], .62 - .3 * i / n, 12)
    p.cyl("Wood", (pts[-1][0], pts[-1][1], SPAR + .02), .3, .06, seg=12)
    k = random.Random(11)
    for i in range(26):                                       # stubs, where the branches were
        z, a = k.uniform(6, SPAR - 1), k.uniform(0, TAU)
        r = .6 - .3 * z / SPAR
        p.tube("Bark", [(r * math.cos(a) * .8, r * math.sin(a) * .8, z), ((r + .16) * math.cos(a), (r + .16) * math.sin(a), z + .05)], .06, 5)
    for z, w in ((SPAR - 1.0, .42), (SPAR - 2.6, .44), (SPAR - 8.0, .5)):
        p.cyl("Iron", (0, 0, z), w, .3, seg=14)
    for i in range(6):                                        # down to stumps all round
        a = TAU * (i + .5) / 6
        f = (17 * math.cos(a), 17 * math.sin(a), -.5)
        p.tube("Steel", [(.3 * math.cos(a), .3 * math.sin(a), SPAR - 1.0), (8.5 * math.cos(a), 8.5 * math.sin(a), SPAR * .47), f], .028, 4)
    for x, z in ((.75, SPAR - 2.9), (-.75, SPAR - 8.3)):
        p.cyl("Iron", (x, 0, z), .42, .2, "y", seg=20, bevel=.03)
        p.cyl("Steel", (x, 0, z), .14, .28, "y", seg=10)
        p.box("Iron", x - .08, x + .08, -.14, .14, z, z + .55, .02)
    p.done()


def m_bunkhouse(c):
    """Where the loggers sleep: a long hut of boards on skids, tarred roof, a stovepipe and washing on the porch."""
    p = Part(c, "Hut")
    W, D, H = 4.6, 1.9, 2.5
    for y in (-1.3, 1.3):
        log_(p, (-W - .3, y, .05), (W + .3, y, .05), .25, 3)
    p.box("WoodGrey", -W, W, -D - 1.1, D, .28, .42, .01)
    M = "WoodGrey"
    board_wall(p, M, -W, W, -D, .4, H, "y", 1, -1)
    board_wall(p, M, -W, W, D, .4, H, "y", 2, 1)
    for s in (-1, 1):
        board_wall(p, M, -D, D, s * W, .4, H, "x", 3 + s, s)
        gable(p, M, s * (W - .05), 0, D, H, 1.3)
    slates(p, -W, W, 0, D, H, 1.35, .35, "TarBoard")
    for x in (-3.3, -1.1, 3.3):
        sash(p, x, 1.65, -D - .06, .6, .75)
    for x in (-3, 0, 3):
        sash(p, x, 1.65, D + .06, .6, .75, 1)
    door(p, 1.1, -D - .06, .42, .5, 1.8)
    p.prism("TarBoard", [(-D - .1, 2.5), (-D - 1.35, 2.15), (-D - 1.35, 2.08), (-D - .1, 2.42)], -W - .1, W + .1)
    for x in span(-W + .1, W - .1, (2 * W - .2) / 4):
        p.box("Wood", x - .07, x + .07, -D - 1.1, -D - .96, .4, 2.15, .01)
    p.tube("Rope", [(-W + .1, -D - 1.02, 1.9), (-3.4, -D - 1.02, 1.78), (-W + 2.3, -D - 1.02, 1.9)], .012, 3)
    for i, x in enumerate((-4.1, -3.55, -3.0)):
        p.box(("CoatRed", "Cream", "SlateBlue")[i], x - .2, x + .2, -D - 1.035, -D - 1.0, 1.15, 1.8, .01)
    p.cyl("Iron", (2.4, .7, 3.9), .15, 1.9, seg=12)
    p.lathe("Iron", (2.4, .7, 4.85), [(.26, 0), (.05, .2), (0, .2)], "z", 12)
    p.box("Sleeper", -.5, .6, -D - .5, -D - .15, .42, .72, .02)
    p.done()


def m_cookhouse(c):
    """The cookhouse, with its iron triangle to ring for dinner, and a long table outside."""
    p = Part(c, "Hut")
    W, D, H = 3.4, 2.1, 2.7
    for k in range(9):                                        # built of logs, notched at the corners
        z = .2 + k * .29
        for y in (-D, D):
            log_(p, (-W - .35, y, z), (W + .35, y, z), .16, k, "Log")
        for x in (-W, W):
            log_(p, (x, -D - .35, z + .14), (x, D + .35, z + .14), .16, k + 20, "Log")
    for s in (-1, 1):
        gable(p, "WoodGrey", s * W, 0, D + .1, H, 1.55, .08)
    slates(p, -W, W, 0, D + .1, H, 1.6, .5, "WoodGrey")
    p.box("Interior", -.6, .2, -D - .2, -D - .12, .2, 2.2, 0)
    door(p, -.2, -D - .17, .2, .5, 1.95)
    for x in (-2.1, 1.7):
        sash(p, x, 1.6, -D - .18, .8, .8)
        p.box("BoatBlue", x - .62, x - .42, -D - .22, -D - .16, 1.15, 2.05, .01)
        p.box("BoatBlue", x + .42, x + .62, -D - .22, -D - .16, 1.15, 2.05, .01)
    p.box("StoneWall", W + .1, W + 1.0, -.7, .7, -.5, 4.9, .05)
    p.box("StoneWall", W + .02, W + 1.08, -.78, .78, 4.7, 4.95, .03)
    for x in (-4.4, -2.6):                                    # table and benches
        p.box("Wood", x - .07, x + .07, -D - 2.9, -D - 2.2, 0, .82, .01)
    p.box("Wood", -5.0, -2.0, -D - 2.95, -D - 2.15, .8, .9, .01)
    for y in (-D - 3.5, -D - 1.65):
        p.box("Wood", -4.9, -2.1, y - .17, y + .17, .42, .5, .01)
        for x in (-4.4, -2.6):
            p.box("Wood", x - .05, x + .05, y - .14, y + .14, 0, .42, .01)
    for i in range(6):
        p.lathe("Porcelain", (-4.6 + i * .45, -D - 2.55 + .18 * (-1) ** i, .9), [(.06, 0), (.13, .03), (0, .012)], "z", 12)
    p.box("Wood", 1.0, 1.14, -D - 1.5, -D - 1.36, 0, 2.5, .01)
    p.box("Wood", 1.0, 2.1, -D - 1.5, -D - 1.36, 2.4, 2.54, .01)
    p.done()
    q = Part(c, "Triangle", (1.8, -D - 1.43, 2.4))
    q.tube("Rope", [(0, 0, 0), (0, 0, -.35)], .015, 4)
    q.tube("Steel", [(.0, 0, -.35), (-.42, 0, -1.08), (.42, 0, -1.08), (.06, 0, -.42)], .035, 6)
    q.done()


def m_bear(c):
    """A brown bear on all fours: a hump over the shoulders, a low broad head with a dished face, darker legs and a shaggy coat.
    The body turns at the hips and the arms at the shoulders, so that it can stand up."""
    fur = lambda q: "BearDark" if q.z < -.42 else "BearFur"
    h = Part(c, "Hind")
    flesh(h, both((-.62, .26, .86, .31, .21, .36), (-.58, .29, .55, .2, .16, .24), (-.66, .3, .3, .14, .13, .2), (-.62, .3, .1, .19, .14, .1), (-.5, .3, .07, .16, .13, .07)),
          lambda q: "BearDark" if q.z < .5 else "BearFur", .032, 1800, .03, 1)
    for s in (-1, 1):
        for j in (-1, 0, 1):
            h.tube("Black", [(-.37, s * .3 + j * .07, .08), (-.29, s * .3 + j * .07, .03)], .018, 4)
    h.done()
    p = Part(c, "Body", (-.6, 0, .95))
    flesh(p, [[(-.1, 0, 0, .36, .38, .4), (.35, 0, -.02, .42, .43, .45), (.85, 0, .05, .42, .42, .48), (1.12, 0, .1, .3, .36, .42)],
              [(.85, 0, .4, .3, .24, .22), (1.3, 0, .26, .28, .28, .3)], [(-.45, 0, .1, .1, .08, .1)]], lambda q: "BearFur", .04, 3200, .05, 1)
    b = p.done()
    for s in (-1, 1):
        a = Part(c, f"Arm{0 if s < 0 else 1}", (.95, s * .27, .1), b)
        flesh(a, [[(0, 0, 0, .25, .17, .32), (.03, s * .04, -.35, .17, .14, .22), (.03, s * .05, -.68, .13, .12, .18), (.08, s * .05, -.95, .18, .14, .09)]], fur, .032, 1000, .03, 1)
        for j in (-1, 0, 1):
            a.tube("Black", [(.22, s * .05 + j * .07, -.96), (.32, s * .05 + j * .07, -1.02)], .018, 4)
        a.done()
    q = Part(c, "Head", (1.5, 0, .3), b)
    flesh(q, [[(-.1, 0, -.02, .3, .29, .31), (.2, 0, .02, .27, .28, .26), (.34, 0, -.02, .2, .2, .19)], *both((.1, .22, .25, .05, .09, .1))], lambda q: "BearFur", .026, 2000, .025, 1)
    flesh(q, [[(.42, 0, -.07, .16, .15, .14), (.66, 0, -.1, .12, .105, .1)]], lambda q: "BearSnout", .022, 500)
    q.ball("Black", (.77, 0, -.05), .06, (.8, 1.1, .8), 2)
    for s in (-1, 1):
        q.ball("Black", (.43, s * .125, .09), .03, sub=2)
    q.done()


def m_timber_wagon(c):
    """A bolster wagon, for long timber: no sides at all, a bolster near either end with iron stanchions, and the load chained down."""
    L, W, Z = 3.05, 1.24, 1.36
    p = Part(c, "Body")
    chassis(p, L, (1.72, -1.72), "WagonGrey", False, False)
    for i in range(20):
        x = -L + .02 + i * (2 * L - .04) / 20
        p.box("WoodGrey", x + .005, x + (2 * L - .04) / 20 - .005, -W + .03, W - .03, Z - .05, Z + .05, .004)
    for s in (-1, 1):
        p.box("WagonGrey", -L, L, *sorted((s * (W - .08), s * W)), Z - .28, Z + .07, .01)
        p.box("Wood", *sorted((s * 1.95 - .13, s * 1.95 + .13)), -W + .02, W - .02, Z + .05, Z + .28, .015)
        for y in (-1.12, 1.12):
            p.box("Iron", s * 1.95 - .045, s * 1.95 + .045, y - .045, y + .045, Z, Z + 1.45, .01)
            p.cyl("Iron", (s * 1.95, y, Z + 1.47), .07, .06, seg=10)
        for x in (-2.6, -.9, .9, 2.6):
            p.tube("Iron", [(x - .07, s * (W + .02), Z - .1), (x, s * (W + .06), Z - .19), (x + .07, s * (W + .02), Z - .1)], .018, 4)
    lettering(p, [["PINEHOLT", 0, Z - .1, .2], ["10 Tons", 1.62, Z - .1, .12]], W + .005)
    p.done()
    for k in range(6):                                           # put on a bundle at a time
        q = Part(c, f"Load{k}")
        y = (-1.02, .04)[k % 2]
        boards_(q, (-2.85, -2.75)[k % 2], (2.85, 2.9)[k % 2], y, y + .98, Z + .28 + (k // 2) * .38, 2, 50 + k)
        q.done()
    q = Part(c, "LoadChains")
    for x in (-.95, .95):
        q.tube("Iron", [(x, -W, Z), (x, -1.05, Z + 1.0), (x, -.95, Z + 1.47), (x, .95, Z + 1.47), (x, 1.05, Z + 1.0), (x, W, Z)], .028, 4)
    q.done()
    for i, x in enumerate((1.72, -1.72)):
        wheelset(c, f"Axle{i}", x, .53, 8, "Wheel")


def build():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    sys.path.insert(0, HERE)
    import metro  # the subway, the elevated line and the streetcars
    import docks  # the container dock
    import downtown
    import fair
    import places  # what is in the catalogue besides; they use what is above
    import things
    for name, fn in list(globals().items()) + list(vars(things).items()) + list(vars(places).items()) + list(vars(fair).items()) + list(vars(docks).items()) + list(vars(downtown).items()) + list(vars(metro).items()):
        if name.startswith("m_") and re.fullmatch(os.environ.get("ONLY", ".*"), name[2:]):  # ONLY: just these models, to look at
            col = bpy.data.collections.new(name[2:])
            bpy.context.scene.collection.children.link(col)
            fn(col)


# Each material of an object is another thing to draw, so the plain ones are folded into one, "Mix", and a
# second set of UVs tells the shader which is which: the numbers are places in assets/models/slots.json,
# which is only ever added to. These stay apart: see-through, growing, or dark inside.
APART = ("Glass", "CanopyGlass", "ShedGlass", "Leaves", "Conifer", "Grass", "Bore")
WHOLE = ("cab_controls", "desk_controls", "motor_controls", "lever_frame")  # the game changes these surfaces one by one


def fold(o, slots):
    names = [m.name for m in o.data.materials]
    plain = [i for i, n in enumerate(names) if n not in APART]
    if len(plain) < 2:
        return None
    was = o.data
    me = was.copy()
    layer = me.uv_layers.new(name="Slot")
    me.uv_layers.active_index = 0
    for n in names:
        if n not in APART and n not in slots:
            slots.append(n)
    kept = [i for i in range(len(names)) if i not in plain]
    index = [p.material_index for p in me.polygons]
    limb = me.attributes.get("limb")  # which limb each face is of, and how high it is hung: ten for each, and 2 to keep clear of the edge
    swing = [v.value // 1000 * 10 + 2 + v.value % 1000 / 100 if v.value else 0 for v in limb.data] if limb else [0] * len(me.polygons)
    for p, i in zip(me.polygons, index):
        if i in plain:
            for k in p.loop_indices:
                layer.data[k].uv = (slots.index(names[i]), swing[p.index])
    me.materials.clear()
    mix = "Folk" if any(swing) else "Mix"  # those who can walk
    me.materials.append(bpy.data.materials.get(mix) or bpy.data.materials.new(mix))
    for i in kept:
        me.materials.append(was.materials[i])
    for p, i in zip(me.polygons, index):
        p.material_index = 0 if i in plain else 1 + kept.index(i)
    o.data = me
    return was


def export():
    os.makedirs(OUT, exist_ok=True)
    book = os.path.join(OUT, "slots.json")
    slots = json.load(open(book)) if os.path.exists(book) else []
    for c in bpy.context.scene.collection.children:
        for o in bpy.data.objects:
            o.select_set(o.name in c.objects)
        folded = [(o, fold(o, slots)) for o in c.objects if c.name not in WHOLE and not c.name.startswith("room_")]       # the room is put together by the game (room.gd)
        bpy.ops.export_scene.gltf(filepath=os.path.join(OUT, c.name + ".glb"), export_format="GLB",
                                  use_selection=True, export_animations=False,
                                  export_vertex_color="ACTIVE" if c.name.startswith(("ballast", "cloud")) else "NONE")
        print("MODEL", c.name, sum(len(o.data.loop_triangles) or (o.data.calc_loop_triangles() or len(o.data.loop_triangles)) for o in c.objects))
        for o, was in folded:
            if was:
                me, o.data = o.data, was
                bpy.data.meshes.remove(me)
    json.dump(slots, open(book, "w"), indent=0)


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
        if "ONLY" not in os.environ:
            bpy.ops.wm.save_as_mainfile(filepath=os.path.join(HERE, "models.blend"), compress=True)
    export()
