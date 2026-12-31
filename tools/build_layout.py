"""Track plan, terrain and scatter for the layout. Units are centimetres at HO scale (1:87).

Writes assets/layout.json, assets/models/{terrain,rails,bed}.glb and assets/scatter/*.bin
(MultiMesh buffers: 12 transform floats then 4 colour floats per instance).
"""
import json
import math
import os
import sys

import bpy
import bmesh
import numpy as np
from scipy.ndimage import gaussian_filter
from scipy.spatial import cKDTree

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
from textures import spectral  # noqa: E402

ASSETS = os.path.join(HERE, "..", "assets")
GAUGE = 1.65
RAIL_TOP = .80
SLEEPER_TOP = .57
BED_TOP = .42
X0, X1, Z0, Z1 = -122, 122, -61, 66
R = 46.0
rng = np.random.default_rng(5)


# --- track plan ------------------------------------------------------------

def line(a, b, step=.25):
    a, b = np.array(a, float), np.array(b, float)
    n = max(2, int(np.linalg.norm(b - a) / step) + 1)
    return a + (b - a) * np.linspace(0, 1, n)[:, None]


def crossover(x0, x1, z0, z1):
    """Two equal and opposite arcs that shift the line sideways, tangent at both ends."""
    lx, d = x1 - x0, z1 - z0
    rad = (lx * lx + d * d) / (4 * abs(d))
    th = math.asin(lx / 2 / rad)
    t = np.linspace(0, th, 70)
    s = math.copysign(1, d)
    a = np.stack([x0 + rad * np.sin(t), z0 + s * rad * (1 - np.cos(t))], 1)
    b = np.stack([x1 - rad * np.sin(t[::-1]), z1 - s * rad * (1 - np.cos(t[::-1]))], 1)
    return np.concatenate([a, b[1:]])


def arc(cx, a0, a1):
    t = np.radians(np.linspace(a0, a1, 600))
    return np.stack([cx + R * np.cos(t), R * np.sin(t)], 1)


def join(*parts):
    out = [parts[0]]
    for p in parts[1:]:
        out.append(p[1:])
    return np.concatenate(out)


EDGES = [
    line((-62, 46), (62, 46)),                                                          # 0 platform line
    join(crossover(-62, -27, 46, 51.2), line((-27, 51.2), (-22, 51.2))),                 # 1 loop, west
    join(line((-22, 51.2), (27, 51.2)), crossover(27, 62, 51.2, 46)),                    # 2 loop, east
    join(crossover(-22, 13, 51.2, 56.4), line((13, 56.4), (60, 56.4))),                  # 3 goods siding
    join(line((62, 46), (66, 46)), arc(66, 90, -90), line((66, -46), (-66, -46)),
         arc(-66, 270, 90), line((-66, 46), (-62, 46))),                                # 4 round the back
]
# (edge, end) -> the edge ends it can run on to
LINKS = {(0, 0): [(4, 1)], (0, 1): [(4, 0)], (1, 0): [(4, 1)], (1, 1): [(2, 0), (3, 0)], (2, 0): [(1, 1)],
         (2, 1): [(4, 0)], (3, 0): [(1, 1)], (3, 1): [], (4, 0): [(0, 1), (2, 1)], (4, 1): [(0, 0), (1, 0)]}


def arclen(p):
    return np.concatenate([[0], np.cumsum(np.linalg.norm(np.diff(p, axis=0), axis=1))])


def resample(p, step):
    s = arclen(p)
    n = max(2, int(round(s[-1] / step)) + 1)
    q = np.linspace(0, s[-1], n)
    return np.stack([np.interp(q, s, p[:, 0]), np.interp(q, s, p[:, 1])], 1)


def tangents(p):
    t = np.gradient(p, axis=0)
    return t / np.linalg.norm(t, axis=1, keepdims=True)


TUNNEL = (4 + 92, 4 + math.pi * R + 34)  # distance along edge 4
trackpts, trackopen = [], []
for k, e in enumerate(EDGES):
    q = resample(e, .25)
    s = arclen(q)
    trackpts.append(q)
    trackopen.append(~((k == 4) & (s > TUNNEL[0]) & (s < TUNNEL[1])))
ALL = np.concatenate(trackpts)
OPEN = np.concatenate(trackopen)
tree_all, tree_open = cKDTree(ALL), cKDTree(ALL[OPEN])
PORTALS = []
_q = resample(EDGES[4], .25)
_t = tangents(_q)
for s, sign in ((TUNNEL[0], -1), (TUNNEL[1], 1)):
    i = int(s / .25)
    d = _t[i] * sign  # points out of the tunnel
    PORTALS.append((_q[i], d))


# --- mesh helpers ----------------------------------------------------------

def grid_mesh(name, verts, cols, mats, smooth=True, uv=None, color=None, hole=None):
    """verts: (rows, cols, 3) in Godot axes (x, y up, z towards the viewer)."""
    v = verts.reshape(-1, 3)
    rows = verts.shape[0]
    i = np.arange((rows - 1) * cols).reshape(rows - 1, cols)[:, :-1].ravel()
    f = np.stack([i, i + 1, i + cols + 1, i + cols], 1)
    if hole is not None:  # drop the squares that would hang like a curtain across a tunnel mouth
        f = f[~(hole.ravel()[f].any(1) & (v[f, 1].max(1) > .6) & (v[f, 1].min(1) < 7.4))]
    return raw_mesh(name, v, f, mats, smooth, uv, color)


def raw_mesh(name, v, f, mat, smooth=True, uv=None, color=None):
    me = bpy.data.meshes.new(name)
    b = np.stack([v[:, 0], -v[:, 2], v[:, 1]], 1)
    me.from_pydata(b.tolist(), [], f.tolist())
    if uv is None:
        uv = v[:, [0, 2]]
    loops = np.empty(len(me.loops), int)
    me.loops.foreach_get("vertex_index", loops)
    me.uv_layers.new(name="UVMap").data.foreach_set("uv", uv[loops].astype(np.float32).ravel())
    if color is not None:
        me.color_attributes.new("Col", "FLOAT_COLOR", "POINT").data.foreach_set("color", color.astype(np.float32).ravel())
        me.color_attributes.active_color_index = 0
        me.color_attributes.render_color_index = 0
    m = bpy.data.materials.get(mat) or bpy.data.materials.new(mat)
    me.materials.append(m)
    me.polygons.foreach_set("use_smooth", [smooth] * len(me.polygons))
    o = bpy.data.objects.new(name, me)
    bpy.context.scene.collection.objects.link(o)
    return o


def export(name, objs):
    for o in bpy.data.objects:
        o.select_set(o in objs)
    bpy.ops.export_scene.gltf(filepath=os.path.join(ASSETS, "models", name + ".glb"), export_format="GLB",
                              use_selection=True, export_animations=False, export_vertex_color="ACTIVE",
                              export_all_vertex_colors=False, export_active_vertex_color_when_no_material=True)


def sweep(name, path, profile, mat):
    """Sweep a closed profile [(side, up)] along a path; profile runs clockwise seen from the start."""
    t = tangents(path)
    side = np.stack([-t[:, 1], t[:, 0]], 1)
    pr = np.array(profile + profile[:1], float)
    n = len(pr)
    v = np.empty((len(path), n, 3))
    v[..., 0] = path[:, None, 0] + side[:, None, 0] * pr[:, 0]
    v[..., 2] = path[:, None, 1] + side[:, None, 1] * pr[:, 0]
    v[..., 1] = pr[:, 1]
    s = arclen(path)
    u = np.concatenate([[0], np.cumsum(np.linalg.norm(np.diff(pr, axis=0), axis=1))])
    uv = np.stack([np.repeat(s, n), np.tile(u, len(path))], 1)
    # Split the profile corners so that the rail keeps crisp edges.
    objs_v, objs_f, objs_uv, base = [], [], [], 0
    for k in range(n - 1):
        vv = v[:, k:k + 2].reshape(-1, 3)
        i = np.arange(len(path) - 1) * 2
        objs_v.append(vv)
        objs_uv.append(uv.reshape(len(path), n, 2)[:, k:k + 2].reshape(-1, 2))
        objs_f.append(np.stack([i, i + 2, i + 3, i + 1], 1) + base)
        base += len(vv)
    vv = np.concatenate(objs_v)
    k = daylight(vv[:, [0, 2]])
    return raw_mesh(name, vv, np.concatenate(objs_f), mat, True, np.concatenate(objs_uv), np.stack([k, k, k, np.ones_like(k)], 1))


def daylight(p):
    """1 in the open, falling to near darkness inside the tunnel."""
    hid = ~tree_all_open(p)
    deep = np.min([np.hypot(p[:, 0] - q[0], p[:, 1] - q[1]) for q, _ in PORTALS], 0)
    return np.where(hid, np.maximum(np.exp(-np.maximum(deep - 2.0, 0) / 12.0), .012), 1.0)


def tree_all_open(p):
    return OPEN[tree_all.query(p)[1]]


def write_bin(name, pos, scale, yaw, color, tilt=0.0, along=None):
    """pos (n,3), scale (n,) or (n,3), yaw about Y, random tilt in radians."""
    n = len(pos)
    scale = np.broadcast_to(np.asarray(scale, float).reshape(n, -1) if np.ndim(scale) else np.full((n, 1), scale), (n, 3))
    c, s = np.cos(yaw), np.sin(yaw)
    m = np.zeros((n, 3, 3))
    m[:, 0, 0], m[:, 0, 2], m[:, 1, 1], m[:, 2, 0], m[:, 2, 2] = c, s, 1, -s, c
    if tilt:
        a, b = rng.normal(0, tilt, n), rng.uniform(0, 2 * np.pi, n)
        ux, uz = np.cos(b), np.sin(b)
        ca, sa, k = np.cos(a), np.sin(a), 1 - np.cos(a)
        t = np.empty((n, 3, 3))
        t[:, 0] = np.stack([ca + ux * ux * k, -uz * sa, ux * uz * k], 1)
        t[:, 1] = np.stack([uz * sa, ca, -ux * sa], 1)
        t[:, 2] = np.stack([ux * uz * k, ux * sa, ca + uz * uz * k], 1)
        m = t @ m
    m = m * scale[:, None, :]
    out = np.concatenate([np.concatenate([m, pos[:, :, None]], 2).reshape(n, 12), color], 1)
    out.astype("<f4").tofile(os.path.join(ASSETS, "scatter", name + ".bin"))
    print(name, n)


# --- terrain ---------------------------------------------------------------

STEP = .75
gx, gz = np.arange(X0, X1 + .01, STEP), np.arange(Z0, Z1 + .01, STEP)
GX, GZ = np.meshgrid(gx, gz)
P = np.stack([GX.ravel(), GZ.ravel()], 1)
smooth = lambda a, b, v: (lambda t: t * t * (3 - 2 * t))(np.clip((v - a) / (b - a), 0, 1))
n1 = spectral(512, 2.1, 40)[:len(gz), :len(gx)]
n2 = spectral(512, 1.5, 41, lo=6)[:len(gz), :len(gx)]
do = tree_open.query(P)[0].reshape(GX.shape)

POND = (-38, -8, 21, 11)
ROAD = [(-122, 22), (-80, 24), (-45, 26), (-10, 24), (25, 22), (52, 12), (56, -12), (20, -22), (-20, -29), (-60, -28)]
road_pts = []
for i in range(len(ROAD) - 1):  # Catmull-Rom
    p = [np.array(ROAD[min(max(j, 0), len(ROAD) - 1)], float) for j in (i - 1, i, i + 1, i + 2)]
    for t in np.linspace(0, 1, 60, endpoint=False):
        road_pts.append(.5 * (2 * p[1] + (p[2] - p[0]) * t + (2 * p[0] - 5 * p[1] + 4 * p[2] - p[3]) * t * t
                              + (3 * p[1] - p[0] - 3 * p[2] + p[3]) * t ** 3))
road_pts = resample(np.array(road_pts), .4)
droad = cKDTree(road_pts).query(P)[0].reshape(GX.shape)
YARD = (-34, 40, 26, 43.5)  # flat ground under the station
dyard = np.hypot(np.maximum(np.maximum(YARD[0] - GX, GX - YARD[1]), 0), np.maximum(np.maximum(YARD[2] - GZ, GZ - YARD[3]), 0))

hills = 6.5 * smooth(8, 45, do) * (n1 - .25) + 1.1 * (n2 - .5) * smooth(2.5, 9, do)
hill = 25 * np.exp(-(((GX - 92) / 36) ** 2 + ((GZ + 42) / 30) ** 2) ** 1.4) * (.86 + .28 * n1) + 3.5 * (n2 - .5) * smooth(60, 90, GX) * smooth(10, -20, GZ)
H = hills + hill * smooth(2.6, 7.5, do)
flat = np.minimum(smooth(1.6, 9, droad), smooth(0, 9, dyard))
H = H * (.12 + .88 * flat)
pr = np.sqrt(((GX - POND[0]) / POND[2]) ** 2 + ((GZ - POND[1]) / POND[3]) ** 2) + (n1 - .5) * .5
H = np.where(pr < 1.5, H * smooth(.9, 1.5, pr) - 2.4 * smooth(1.12, .7, pr), H)
H = H * smooth(1.9, 5, do)
MOUTH, OUTSIDE = np.zeros_like(H, bool), np.zeros_like(H, bool)
for (p, d) in PORTALS:  # keep the ground just behind each portal above its arch
    along = (GX - p[0]) * d[0] + (GZ - p[1]) * d[1]
    across = np.abs(-(GX - p[0]) * d[1] + (GZ - p[1]) * d[0])
    behind = (along < -1.9) & (along > -14) & (across < 9)
    H = np.where(behind, np.maximum(H, 8.6 + n2 * 1.6 - np.maximum(across - 5, 0) * .5), H)
    front = (along >= -1.9) & (along < 7) & (across < np.where(along < .6, 5.6, 3.1))
    H = np.where(front, 0, H)
    OUTSIDE |= (along >= -1.9) & (along < 8) & (across < 9)
    MOUTH |= (along > -4.2) & (along < .2) & (across < 3.4)
# The hill has to clear the bore all the way through.
dhid = cKDTree(ALL[~OPEN]).query(P)[0].reshape(GX.shape)
H = np.where((dhid < 4.5) & ~MOUTH & ~OUTSIDE, np.maximum(H, 8.4 + n2), H)
H = np.maximum(H, -3.2)
gy, gxs = np.gradient(H, STEP)
slope = np.hypot(gy, gxs)
grass = smooth(1.25, .75, slope + (n2 - .5) * .5) * smooth(1.9, 3.4, do + (n2 - .5) * 2.4)
grass *= smooth(1.6, 2.3, droad + (n2 - .5) * .8) * smooth(.98, 1.12, pr)
grass *= smooth(-.5, 2.5, dyard + (n2 - .3) * 3)
rockm = smooth(.95, 1.35, slope + (n2 - .5) * .4)
grass = np.where(MOUTH, 0, grass)
gravel = np.maximum(smooth(2.1, 1.5, droad), smooth(1.5, -.5, dyard) * .8)


def height(p):
    fx, fz = (p[:, 0] - X0) / STEP, (p[:, 1] - Z0) / STEP
    i, j = np.clip(fx.astype(int), 0, len(gx) - 2), np.clip(fz.astype(int), 0, len(gz) - 2)
    u, v = fx - i, fz - j
    return (H[j, i] * (1 - u) + H[j, i + 1] * u) * (1 - v) + (H[j + 1, i] * (1 - u) + H[j + 1, i + 1] * u) * v


def sample(a, p):
    return a[np.clip(((p[:, 1] - Z0) / STEP + .5).astype(int), 0, len(gz) - 1), np.clip(((p[:, 0] - X0) / STEP + .5).astype(int), 0, len(gx) - 1)]


def main():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    os.makedirs(os.path.join(ASSETS, "scatter"), exist_ok=True)

    col = np.stack([grass, rockm, gravel, np.ones_like(H)], -1).reshape(-1, 4)
    V = np.stack([GX, H, GZ], -1)[:, ::1]
    terr = grid_mesh("Terrain", V[::-1], len(gx), "Terrain", color=col.reshape(len(gz), len(gx), 4)[::-1].reshape(-1, 4), hole=MOUTH[::-1])
    # Skirt: the cut edge of the scenery, then the framed baseboard.
    loop = np.concatenate([np.stack([gx, np.full_like(gx, Z1)], 1), np.stack([np.full_like(gz, X1), gz[::-1]], 1)[1:],
                           np.stack([gx[::-1], np.full_like(gx, Z0)], 1)[1:], np.stack([np.full_like(gz, X0), gz], 1)[1:]])
    hl = height(loop)
    per = arclen(loop)
    v = np.stack([np.stack([loop[:, 0], y, loop[:, 1]], 1) for y in (np.full_like(hl, -3.4), hl)])
    uv = np.concatenate([np.stack([per, np.full_like(hl, -3.4)], 1), np.stack([per, hl], 1)])
    skirt = grid_mesh("Skirt", v, len(loop), "Fascia", uv=uv)
    export("terrain", [terr, skirt])

    # Rails: a flat-bottomed section, with a bright head on rusty sides.
    top, b = RAIL_TOP, SLEEPER_TOP
    objs = []
    for k, e in enumerate(EDGES):
        q = resample(e, .8)
        t = tangents(q)
        nrm = np.stack([-t[:, 1], t[:, 0]], 1)
        for s in (-1, 1):
            p = q + nrm * s * (GAUGE / 2 + .035)
            objs.append(sweep(f"Side{k}{s}", p, [(-.1, b), (-.1, b + .025), (-.018, b + .055), (-.018, top - .07), (-.04, top - .05),
                                                (-.04, top - .012), (.04, top - .012), (.04, top - .05), (.018, top - .07),
                                                (.018, b + .055), (.1, b + .025), (.1, b)], "RailSide"))
            objs.append(sweep(f"Head{k}{s}", p, [(-.04, top - .014), (-.032, top), (.032, top), (.04, top - .014)], "RailHead"))
    export("rails", objs)

    # Ballast bed under the loose stones.
    beds = []
    for k, e in enumerate(EDGES):
        beds.append(sweep(f"Bed{k}", resample(e, 1.0), [(-2.75, -.12), (-1.9, BED_TOP - k * .002), (1.9, BED_TOP - k * .002), (2.75, -.12)], "Ballast"))
    s = arclen(_q)
    bore = _q[(s >= TUNNEL[0] + 2.4) & (s <= TUNNEL[1] - 2.4)][::4]
    a = np.radians(np.linspace(180, 0, 13))
    ring = [(-2.45, -.2)] + [(2.45 * math.cos(t), 3.9 + 2.6 * math.sin(t)) for t in a] + [(2.45, -.2)]
    beds.append(sweep("Bore", bore, ring, "Bore"))
    export("bed", beds)

    # Sleepers; those at a turnout are lengthened to carry both roads.
    pos, sc, yaw, chairs, cyaw = [], [], [], [], []
    for k, e in enumerate(EDGES):
        q = resample(e, .64)
        t = tangents(q)
        nrm = np.stack([-t[:, 1], t[:, 0]], 1)
        others = [resample(EDGES[j], .1) for j in range(len(EDGES)) if j != k]
        ot = cKDTree(np.concatenate(others))
        lower = cKDTree(np.concatenate([resample(EDGES[j], .1) for j in range(k)])) if k else None
        own_end = arclen(q)
        for i in range(len(q)):
            c, l = q[i].copy(), 2.95
            near = min(own_end[i], own_end[-1] - own_end[i]) > .5
            if lower is not None and lower.query(q[i])[0] < 2.75:
                if near or lower.query(q[i])[0] < .3:
                    cd = lower.query(q[i])[0]
                    if cd > .55:
                        for s in (-1, 1):
                            chairs.append(q[i] + nrm[i] * s * (GAUGE / 2 + .035)), cyaw.append(t[i])
                    continue
            d, j = ot.query(q[i])
            if .25 < d < 2.75 and near:
                off = (ot.data[j] - q[i]) @ nrm[i]
                c, l = q[i] + nrm[i] * off / 2, 2.95 + abs(off)
            pos.append(c), sc.append((1, 1, l / 2.95)), yaw.append(math.atan2(-t[i, 1], t[i, 0]))
            for s in (-1, 1):
                chairs.append(q[i] + nrm[i] * s * (GAUGE / 2 + .035)), cyaw.append(t[i])
    pos = np.array(pos)
    n = len(pos)
    tone = rng.uniform(.72, 1.15, n)[:, None] * np.array([1, .97, .93])
    tone = tone * daylight(pos)[:, None]
    write_bin("sleepers", np.stack([pos[:, 0], np.full(n, SLEEPER_TOP), pos[:, 1]], 1), np.array(sc),
              np.array(yaw) + rng.normal(0, .012, n), np.concatenate([tone, rng.random((n, 1))], 1))
    chairs, cyaw = np.array(chairs), np.array(cyaw)
    write_bin("chairs", np.stack([chairs[:, 0], np.full(len(chairs), SLEEPER_TOP), chairs[:, 1]], 1), 1.0,
              np.arctan2(-cyaw[:, 1], cyaw[:, 0]), np.concatenate([np.repeat(daylight(chairs)[:, None], 3, 1), np.ones((len(chairs), 1))], 1))

    # Loose ballast.
    per_cm = 330
    out = []
    for k, e in enumerate(EDGES):
        q = resample(e, .1)
        t = tangents(q)
        nrm = np.stack([-t[:, 1], t[:, 0]], 1)
        m = int(arclen(q)[-1] * per_cm)
        i = rng.integers(0, len(q), m)
        w = rng.uniform(-1, 1, m) * 2.75 + rng.normal(0, .12, m)
        p = q[i] + nrm[i] * w[:, None] + rng.uniform(-.05, .05, (m, 2))
        y = np.interp(np.abs(w), [0, 1.9, 2.75, 4], [BED_TOP + .035, BED_TOP + .035, -.06, .03])
        keep = np.ones(m, bool)
        if k:
            keep = cKDTree(np.concatenate([resample(EDGES[j], .2) for j in range(k)])).query(p)[0] > 2.3
        # keep the rail heads and the sleeper tops mostly clean
        near = np.abs(np.abs(w) - GAUGE / 2) < .13
        out.append(np.stack([p[:, 0], y + rng.uniform(-.02, .05, m), p[:, 1]], 1)[keep & ~near])
    p = np.concatenate(out)
    sl = cKDTree(pos)
    n = len(p)
    d, i = sl.query(p[:, [0, 2]])
    ya = np.array(yaw)[i]
    dx = (p[:, 0] - pos[i, 0]) * np.cos(ya) - (p[:, 2] - pos[i, 1]) * np.sin(ya)
    on = np.abs(dx) < .15
    p = p[~on | (rng.random(n) < .03)]
    n = len(p)
    g = rng.beta(2.2, 2.2, n)[:, None]
    tone = (np.array([.055, .050, .045]) * (1 - g) + np.array([.235, .215, .190]) * g) * np.where(rng.random((n, 1)) < .12, [1.15, .9, .7], [1, 1, 1])
    tone = tone * daylight(p[:, [0, 2]])[:, None]
    size = rng.lognormal(math.log(.078), .24, (n, 1)) * rng.uniform(.7, 1.3, (n, 3))
    write_bin("ballast", p, size, rng.uniform(0, 6.28, n), np.concatenate([tone, np.ones((n, 1))], 1), .7)

    # Static grass, in tiles so that hidden ones can be skipped.
    m = 250000
    p = np.stack([rng.uniform(X0, X1, m), rng.uniform(Z0, Z1, m)], 1)
    g = sample(grass, p)
    p = p[rng.random(m) < g]
    n = len(p)
    y = height(p)
    dry = sample(n1, p) * .6 + sample(n2, p) * .4 + rng.normal(0, .12, n)
    dry = smooth(.35, .85, dry)[:, None]
    tone = (np.array([.105, .165, .035]) * (1 - dry) + np.array([.36, .32, .13]) * dry) * rng.uniform(.75, 1.3, (n, 1))
    long = .55 + .9 * smooth(.4, .8, sample(n2, p)) * smooth(3, 8, tree_open.query(p)[0])
    long *= np.where(sample(pr, p) < 1.35, 1.6, 1)
    tx, tz = np.minimum(((p[:, 0] - X0) / 30.5).astype(int), 7), np.minimum(((p[:, 1] - Z0) / 31.75).astype(int), 3)
    sz = long * rng.uniform(.7, 1.3, n)
    for a in range(8):
        for b_ in range(4):
            k = (tx == a) & (tz == b_)
            write_bin(f"grass_{a}_{b_}", np.stack([p[k, 0], y[k] - .03, p[k, 1]], 1), np.stack([.8 + .3 * sz[k], sz[k], .8 + .3 * sz[k]], 1),
                      rng.uniform(0, 6.28, k.sum()), np.concatenate([tone[k], np.ones((k.sum(), 1))], 1), .16)

    # Trees and bushes: woodland on the hill, hedgerow by the road, a few alone.
    cand = np.stack([rng.uniform(X0 + 4, X1 - 4, 9000), rng.uniform(Z0 + 3, Z1 - 5, 9000)], 1)
    dt, dr = tree_open.query(cand)[0], cKDTree(road_pts).query(cand)[0]
    ok = (dt > 6.5) & (dr > 4.5) & (sample(pr, cand) > 1.25) & (sample(dyard, cand) > 5) & (sample(slope, cand) < 1.0)
    for hx, hz in HOUSES:
        ok &= np.hypot(cand[:, 0] - hx, cand[:, 1] - hz) > 12
    ok &= cand[:, 1] < 40
    wood = np.exp(-(((cand[:, 0] - 92) / 40) ** 2 + ((cand[:, 1] + 34) / 30) ** 2)) + .55 * np.exp(-(((cand[:, 0] + 95) / 22) ** 2 + ((cand[:, 1] + 5) / 24) ** 2)) + .07
    ok &= rng.random(9000) < wood
    chosen = []
    for q_ in cand[ok]:
        if all(np.hypot(*(q_ - c)) > 5.2 for c in chosen):
            chosen.append(q_)
    trees = np.array(chosen)
    kind = np.where((trees[:, 0] > 60) & (rng.random(len(trees)) < .6), 2, rng.integers(0, 2, len(trees)))
    th = height(trees)
    for k in range(3):
        s_ = kind == k
        c = rng.uniform(.8, 1.15, (s_.sum(), 1)) * np.array([1, 1, 1]) * np.stack([rng.uniform(.9, 1.25, s_.sum()), np.ones(s_.sum()), rng.uniform(.8, 1.1, s_.sum())], 1)
        write_bin(f"tree{k}", np.stack([trees[s_, 0], th[s_] - .1, trees[s_, 1]], 1), rng.uniform(.72, 1.15, s_.sum()),
                  rng.uniform(0, 6.28, s_.sum()), np.concatenate([c, np.ones((s_.sum(), 1))], 1), .04)
    cand = np.stack([rng.uniform(X0 + 2, X1 - 2, 5000), rng.uniform(Z0 + 2, Z1 - 3, 5000)], 1)
    dt, dr = tree_open.query(cand)[0], cKDTree(road_pts).query(cand)[0]
    ok = (dt > 4.2) & (dr > 2.9) & (sample(grass, cand) > .7) & (sample(dyard, cand) > 2.5)
    ok &= (rng.random(5000) < np.where((dr < 4.6), .5, .05))
    cand = cand[ok]
    n = len(cand)
    write_bin("bush", np.stack([cand[:, 0], height(cand) - .1, cand[:, 1]], 1), rng.uniform(.5, 1.2, n), rng.uniform(0, 6.28, n),
              np.concatenate([rng.uniform(.7, 1.2, (n, 1)) * np.array([1, 1, .9]), np.ones((n, 1))], 1), .1)

    data = {
        "edges": [np.round(resample(e, .25), 4).ravel().tolist() for e in EDGES],
        "links": [[list(a), [list(x) for x in b_]] for a, b_ in LINKS.items()],
        "rail_top": RAIL_TOP,
        "portals": [[p[0], p[1], math.atan2(-d[1], d[0])] for p, d in PORTALS],
        "tunnel": TUNNEL,
        "houses": [[x, float(height(np.array([[x, z]], float))[0]), z] for x, z in HOUSES],
        "pond": [POND[0], -.75, POND[1], POND[2] * 1.6, POND[3] * 1.6],
        "poles": [], "fence": [],
    }
    back = resample(EDGES[4], .25)
    t = tangents(back)
    for s in np.arange(TUNNEL[1] + 12, arclen(back)[-1] - 6, 24):
        i = int(s / .25)
        nn = np.array([-t[i, 1], t[i, 0]])
        a, b_ = back[i] + nn * 4.3, back[i] - nn * 4.3
        c = a if np.hypot(*(a * [.6, 1])) < np.hypot(*(b_ * [.6, 1])) else b_
        data["poles"].append([c[0], float(height(c[None])[0]), c[1], math.atan2(-t[i, 1], t[i, 0])])
    rt = tangents(road_pts)
    cum = arclen(road_pts)
    for side in (-1, 1):  # field fences beside the lane, in 4 cm bays
        for d_ in np.arange(6, cum[-1] - 6, 4.0):
            i, j = np.searchsorted(cum, d_), np.searchsorted(cum, d_ + 4)
            a, b_ = (road_pts[q] + np.array([-rt[q][1], rt[q][0]]) * side * 2.9 for q in (i, j))
            m = (a + b_) / 2
            if tree_open.query(m)[0] < 5.5 or rng.random() < .12 or min(np.hypot(m[0] - h[0], m[1] - h[1]) for h in HOUSES) < 8:
                continue
            if YARD[0] - 3 < m[0] < YARD[1] + 3 and m[1] > 20:
                continue
            ya, yb = height(a[None])[0], height(b_[None])[0]
            data["fence"].append([a[0], float(ya), a[1], b_[0], float(yb), b_[1]])
    json.dump(data, open(os.path.join(ASSETS, "layout.json"), "w"))


HOUSES = [(-62, 33), (20, -10), (-4, -14), (34, 30)]
if __name__ == "__main__":
    main()
