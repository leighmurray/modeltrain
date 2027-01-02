extends RefCounted
## Bridges, built to fit wherever a piece of track is carried over the land: a viaduct of stone
## arches where it is high and long, timber trestles where it is low, and a plate girder for a
## single short span. Piers keep clear of any track that runs underneath.

const Trackwork = preload("res://scripts/trackwork.gd")
const WIDE := 2.7             # half the width of the stonework
const SPAN := 8.6             # from one pier to the next
const PIER := 0.62            # half the thickness of a pier
const CROWN := 0.75           # from the top of an arch up to the track

var game
var plan
var id: int
var parts := {}               # material -> surfaces for it
var node: Node3D


func _init(g, edge: int, into: Node3D) -> void:
	game = g
	plan = g.plan
	id = edge
	node = into


## Every stretch of the edge that is on a bridge: [from, to].
static func runs(e: Dictionary) -> Array:
	var out := []
	var from := -1
	for i in e.span.size():
		if e.span[i] == 1 and from < 0:
			from = i
		if from >= 0 and (e.span[i] != 1 or i == e.span.size() - 1):
			var k: float = e.len / (e.span.size() - 1)
			if i - from > 8:
				out.append([from * k, i * k])
			from = -1
	return out


## Which points of some new track need a bridge: where it would be far above the land.
static func needed(pts: PackedVector2Array, ups: PackedFloat32Array, land) -> PackedByteArray:
	var out := PackedByteArray()
	out.resize(pts.size())
	for i in pts.size():
		out[i] = 1 if ups[i] - land.shaped(pts[i]) > 2.9 else 0
	if land.painted:                     # and over a river, however low the banks
		for i in pts.size():
			if land.pool[land.point(pts[i])] > land.DRY + 1.0 and land.shaped(pts[i]) < land.water_at(pts[i]) and ups[i] - land.water_at(pts[i]) > 0.5:
				for k in range(maxi(i - 15, 0), mini(i + 16, pts.size())):
					out[k] = 1
	# no bridge shorter than a wagon, and no bank shorter than that between two bridges
	for fill in [[0, 28], [1, 24]]:
		var i := 0
		while i < out.size():
			var j := i
			while j < out.size() and out[j] == out[i]:
				j += 1
			if out[i] == fill[0] and j - i < fill[1] and (fill[0] == 1 or i > 0 and j < out.size()):
				for k in range(i, j):
					out[k] = 1 - fill[0]
			i = j
	return PackedByteArray() if not 1 in out else out


func build() -> void:
	for r in runs(plan.edges[id]):
		var tall := 0.0
		for k in 21:
			var d: float = lerpf(r[0], r[1], k / 20.0)
			tall = maxf(tall, plan.up(id, d) - _floor(d, 0.0))
		if tall < 5.4 and _wet(r[0], r[1]):
			_girder(r[0], r[1])
		elif tall < 5.4:
			_trestle(r[0], r[1])
		elif r[1] - r[0] < 15.0:
			_girder(r[0], r[1])
		else:
			_viaduct(r[0], r[1])
	for m in parts:
		var mesh := ArrayMesh.new()
		Trackwork.surface(mesh, parts[m], game.surf.get_material(m))
		var n := MeshInstance3D.new()
		n.mesh = mesh
		node.add_child(n)
		if m in ["Stone", "Sleeper", "IronPaint"]:       # for wreckage to fall on
			var body := StaticBody3D.new()
			var c := CollisionShape3D.new()
			c.shape = mesh.create_trimesh_shape()
			c.shape.backface_collision = true
			body.add_child(c)
			node.add_child(body)


## Does a painted river go under this?
func _wet(d0: float, d1: float) -> bool:
	if not game.land.painted:
		return false
	return range(1, 10).any(func(k):
		var p: Vector2 = plan.at(id, lerpf(d0, d1, k / 10.0))
		return game.land.pool[game.land.point(p)] > -98.0 and game.land.is_wet(p))


func _at(d: float, side: float, y: float) -> Vector3:
	var p: Vector2 = plan.at(id, d)
	var h: Vector2 = plan.heading(id, d)
	return Vector3(p.x - h.y * side, y, p.y + h.x * side)


func _floor(d: float, side: float) -> float:
	var p := _at(d, side, 0.0)
	return game.land.at(p.x, p.z)


## Would something standing here be in the way of a train on a line below?
func _fouls(d: float) -> bool:
	var level: float = plan.up(id, d)
	for side in [-WIDE, 0.0, WIDE]:
		var p := _at(d, side, 0.0)
		if not plan.nearest(Vector2(p.x, p.z), 3.3, 1 << 30, id, level - 13.0, 9.0).is_empty():
			return true
	var mid := _at(d, 0.0, 0.0)
	for lane in game.scenery.lanes():          # nor in the middle of the road
		for q in lane:
			if absf(q.x - mid.x) < 3.6 and absf(q.y - mid.z) < 3.6 and q.distance_to(Vector2(mid.x, mid.z)) < 3.6:
				return true
	return false


## Is this spot by the track clear of every other line at the same height? Where two part on a bridge, neither has a wall over the other.
func _open(d: float, side: float) -> bool:
	var p := _at(d, side, 0.0)
	return plan.nearest(Vector2(p.x, p.z), WIDE - 0.2, 1 << 30, id, plan.up(id, d), 3.0).is_empty()


## The stretches between two places where a wall can stand at this side: [from, to].
func _walls(d0: float, d1: float, side: float) -> Array:
	var out := []
	var n := maxi(2, roundi((d1 - d0) / 0.3))
	var from := -1.0
	for i in n + 1:
		var d := lerpf(d0, d1, float(i) / n)
		if _open(d, side):
			if from < 0.0:
				from = d
			if i == n and d - from > 0.5:
				out.append([from, d])
		else:
			if from >= 0.0 and d - from > 0.5:
				out.append([from, d])
			from = -1.0
	return out


func _add(m: String, part: Array) -> void:
	if not parts.has(m):
		parts[m] = []
	parts[m].append(part)


## Strips between two lines of points that run side by side, with a normal for each pair.
func _strip(m: String, a: PackedVector3Array, b: PackedVector3Array, normals: PackedVector3Array, ua: PackedVector2Array, ub: PackedVector2Array) -> void:
	var v := PackedVector3Array()
	var n := PackedVector3Array()
	var uv := PackedVector2Array()
	var idx := PackedInt32Array()
	for i in a.size():
		v.append_array([a[i], b[i]])
		n.append_array([normals[i], normals[i]])
		uv.append_array([ua[i], ub[i]])
	for i in a.size() - 1:
		var k := i * 2
		# whichever way round faces outwards
		if (b[i] - a[i]).cross(a[i + 1] - a[i]).dot(normals[i]) > 0.0 or (b[i + 1] - a[i + 1]).cross(a[i + 1] - a[i]).dot(normals[i]) > 0.0:
			idx.append_array([k, k + 2, k + 1, k + 1, k + 2, k + 3])
		else:
			idx.append_array([k, k + 1, k + 2, k + 1, k + 3, k + 2])
	_add(m, [v, n, uv, idx])


func _quad(m: String, a: Vector3, b: Vector3, c: Vector3, d: Vector3, n: Vector3, size: Vector2) -> void:
	_strip(m, [a, b], [d, c], [n, n], [Vector2(0, a.y), Vector2(size.x, b.y)], [Vector2(0, d.y if absf(n.y) < 0.5 else size.y), Vector2(size.x, c.y if absf(n.y) < 0.5 else size.y)])


## A block standing across the track: from d0 to d1 along it, and s0 to s1 across.
func _block(m: String, d0: float, d1: float, s0: float, s1: float, y0: float, y1: float) -> void:
	var h: Vector2 = plan.heading(id, (d0 + d1) / 2.0)
	var mid := _at((d0 + d1) / 2.0, 0.0, 0.0)
	_beam(m, mid + Vector3(-h.y, 0, h.x) * (s0 + s1) / 2.0 + Vector3.UP * (y0 + y1) / 2.0, Basis(Vector3(h.x, 0, h.y), Vector3.UP, Vector3(-h.y, 0, h.x)), Vector3(d1 - d0, y1 - y0, s1 - s0))


func _beam(m: String, at: Vector3, b: Basis, size: Vector3) -> void:
	var s := size / 2.0
	for k in 3:
		for way in [-1.0, 1.0]:
			var i := (k + 1) % 3
			var j := (k + 2) % 3
			var q := []
			for c in [[-1, -1], [1, -1], [1, 1], [-1, 1]]:
				var p := Vector3.ZERO
				p[k] = s[k] * way
				p[i] = s[i] * c[0]
				p[j] = s[j] * c[1]
				q.append(at + b * p)
			var n: Vector3 = b[k] * way
			var across := [Vector2(size.z, size.y), Vector2(size.x, size.z), Vector2(size.x, size.y)][k] as Vector2
			if k == 0:      # keep the height upright on every face
				_strip(m, [q[0], q[3]], [q[1], q[2]], [n, n], [Vector2(0, q[0].y), Vector2(across.x, q[3].y)], [Vector2(0, q[1].y), Vector2(across.x, q[2].y)])
			elif k == 1:
				_strip(m, [q[0], q[3]], [q[1], q[2]], [n, n], [Vector2(0, 0), Vector2(across.x, 0)], [Vector2(0, across.y), Vector2(across.x, across.y)])
			else:
				_strip(m, [q[0], q[1]], [q[3], q[2]], [n, n], [Vector2(0, q[0].y), Vector2(across.x, q[1].y)], [Vector2(0, q[3].y), Vector2(across.x, q[2].y)])


func _path(d0: float, d1: float) -> Array:
	var p := PackedVector2Array()
	var y := PackedFloat32Array()
	var n := maxi(3, roundi((d1 - d0) / 0.8))
	for i in n + 1:
		var d := lerpf(d0, d1, float(i) / n)
		p.append(plan.at(id, d))
		y.append(plan.up(id, d))
	return [p, y]


# --- stone arches ---------------------------------------------------------

func _viaduct(d0: float, d1: float) -> void:
	var l := d1 - d0
	var n := maxi(2, roundi(l / SPAN))
	var even := true
	for k in [0, 1, -1, 2, -2, 3, -3]:
		var tried := maxi(2, roundi(l / SPAN) + k)
		if range(1, tried).all(func(i): return not _fouls(d0 + l * i / tried)):
			n = tried
			break
		even = k != -3
	var at := PackedFloat32Array()
	for i in n + 1:
		var d := d0 + l * i / n
		if not even and i > 0 and i < n and _fouls(d):       # this one steps aside, and its arches are uneven
			var clear := false
			for shift in [0.7, -0.7, 1.4, -1.4, 2.1, -2.1, 2.8, -2.8, 3.5, -3.5, 4.2, -4.2]:
				if not _fouls(d + shift) and d + shift - at[-1] > 4.6:
					d += shift
					clear = true
					break
			if not clear:                      # nowhere for it to stand: one wide arch goes right over
				continue
		at.append(d)
	n = at.size() - 1
	for i in n:
		_arch(at[i], at[i + 1] - at[i], (at[i + 1] - at[i]) / 2.0 - PIER)
	for i in n + 1:
		var d := at[i]
		var half := minf(at[mini(i + 1, n)] - at[mini(i, n - 1)], at[maxi(i, 1)] - at[maxi(i - 1, 0)]) / 2.0 - PIER
		var end := i == 0 or i == n
		var top: float = plan.up(id, d) - CROWN - half
		var big := 1.3 if end else PIER
		var foot := INF
		for side in [-WIDE, 0.0, WIDE]:
			for along in [-big, big]:
				foot = minf(foot, _floor(d + along, side))
		foot -= 0.6
		if end:
			_block("Stone", d - big, d + big, -WIDE - 0.22, WIDE + 0.22, foot, plan.up(id, d) - 0.2)
			for s in [-1.0, 1.0].filter(func(q): return _open(d, q * WIDE)):             # and a pillar at each corner, with a cap on it
				_block("Stone", d - 0.75, d + 0.75, s * (WIDE + 0.02) - 0.42, s * (WIDE + 0.02) + 0.42, plan.up(id, d) - 0.4, plan.up(id, d) + 1.75)
				_block("Flag", d - 0.9, d + 0.9, s * (WIDE + 0.02) - 0.56, s * (WIDE + 0.02) + 0.56, plan.up(id, d) + 1.75, plan.up(id, d) + 1.98)
			continue
		if top > foot:
			_block("Stone", d - PIER, d + PIER, -WIDE, WIDE, foot, top)
			_block("Flag", d - PIER - 0.13, d + PIER + 0.13, -WIDE - 0.13, WIDE + 0.13, top - 0.12, top + 0.14)
			_block("Stone", d - PIER - 0.2, d + PIER + 0.2, -WIDE - 0.2, WIDE + 0.2, foot, foot + 1.3)
		if i % 4 == 0:                        # every fourth pier is carried up to the parapet
			for s in [-1.0, 1.0].filter(func(q): return _open(d, q * WIDE)):
				_block("Stone", d - 0.5, d + 0.5, s * WIDE - 0.2, s * WIDE + 0.2, maxf(foot, top - 0.1), plan.up(id, d) + 1.0)
	_parapets(d0, d1, "Stone", "Flag")


func _parapets(d0: float, d1: float, wall: String, cap: String) -> void:
	var deck := _path(d0, d1)
	_add(wall, Trackwork.sweep(deck[0], 0.0, [Vector2(-WIDE, -0.16), Vector2(WIDE, -0.16)], deck[1]))
	for s in [-1.0, 1.0]:
		var wallside := [Vector2(-0.16, -0.2), Vector2(-0.16, 1.0), Vector2(0.16, 1.0), Vector2(0.16, -0.5)]
		var coping := [Vector2(-0.24, 1.0), Vector2(-0.24, 1.15), Vector2(0.24, 1.15), Vector2(0.24, 1.0), Vector2(-0.24, 1.0)]
		var course := [Vector2(0.0, -0.18), Vector2(0.3, -0.18), Vector2(0.3, -0.42), Vector2(0.0, -0.48)]
		if s < 0.0:
			course = [Vector2(0.0, -0.48), Vector2(-0.3, -0.42), Vector2(-0.3, -0.18), Vector2(0.0, -0.18)]
			wallside = [Vector2(-0.16, -0.5), Vector2(-0.16, 1.0), Vector2(0.16, 1.0), Vector2(0.16, -0.2)]
		for q in _walls(d0, d1, s * (WIDE - 0.16)):
			var run := _path(q[0], q[1])
			_add(wall, Trackwork.sweep(run[0], s * (WIDE - 0.16), wallside, run[1]))
			_add(cap, Trackwork.sweep(run[0], s * (WIDE - 0.16), coping, run[1]))
			_add(cap, Trackwork.sweep(run[0], s * WIDE, course, run[1]))
			for d in q:                       # where it stops short at another line, it is finished with a block
				if d > d0 + 0.1 and d < d1 - 0.1:
					var side: float = s * (WIDE - 0.16)
					_block(wall, d - 0.3, d + 0.3, side - 0.26, side + 0.26, plan.up(id, d) - 0.2, plan.up(id, d) + 1.1)
					_block(cap, d - 0.42, d + 0.42, side - 0.36, side + 0.36, plan.up(id, d) + 1.1, plan.up(id, d) + 1.3)


func _arch(from: float, w: float, half: float) -> void:
	const N := 18
	var c := from + w / 2.0
	var ds := PackedFloat32Array([from, from + PIER])
	var ys := PackedFloat32Array([-INF, -INF])
	for k in N + 1:
		var a := PI - PI * k / N
		ds.append(c + cos(a) * half)
		ys.append(plan.up(id, c) - CROWN - half + sin(a) * half)
	ds.append_array([from + w - PIER, from + w])
	ys.append_array([-INF, -INF])
	var spring: float = plan.up(id, c) - CROWN - half
	for s in [-1.0, 1.0]:
		var low := PackedVector3Array()
		var high := PackedVector3Array()
		var normals := PackedVector3Array()
		var ul := PackedVector2Array()
		var uh := PackedVector2Array()
		for k in ds.size():
			var top: float = plan.up(id, ds[k]) - 0.3
			var y := spring if ys[k] == -INF else ys[k]
			low.append(_at(ds[k], s * WIDE, y))
			high.append(_at(ds[k], s * WIDE, top))
			var h: Vector2 = plan.heading(id, ds[k])
			normals.append(Vector3(-h.y, 0, h.x) * s)
			ul.append(Vector2(ds[k], y))
			uh.append(Vector2(ds[k], top))
		_strip("Stone", low, high, normals, ul, uh)
		# the ring of cut stones round the arch stands a little proud
		var inner := PackedVector3Array()
		var outer := PackedVector3Array()
		var facing := PackedVector3Array()
		var ui := PackedVector2Array()
		var uo := PackedVector2Array()
		for k in N + 1:
			var a := PI - PI * k / N
			var big := half + 0.42
			inner.append(_at(c + cos(a) * half, s * (WIDE + 0.07), spring + sin(a) * half))
			outer.append(_at(c + cos(a) * big, s * (WIDE + 0.07), spring + sin(a) * big))
			facing.append(normals[k + 2])
			ui.append(Vector2(k * 0.7, 0))
			uo.append(Vector2(k * 0.7, 0.42))
		_strip("Flag", inner, outer, facing, ui, uo)
	var left := PackedVector3Array()
	var right := PackedVector3Array()
	var down := PackedVector3Array()
	var u0 := PackedVector2Array()
	var u1 := PackedVector2Array()
	for k in N + 1:
		var a := PI - PI * k / N
		var d := c + cos(a) * half
		var y := spring + sin(a) * half
		left.append(_at(d, -WIDE - 0.07, y))
		right.append(_at(d, WIDE + 0.07, y))
		var h: Vector2 = plan.heading(id, d)
		down.append((-Vector3(h.x, 0, h.y) * cos(a) + Vector3.DOWN * sin(a)).normalized())
		u0.append(Vector2(0, a * half))
		u1.append(Vector2(WIDE * 2.0, a * half))
	_strip("Brick", left, right, down, u0, u1)


# --- timber and iron ------------------------------------------------------

func _trestle(d0: float, d1: float) -> void:
	var n := maxi(2, roundi((d1 - d0) / 4.6))
	for i in n + 1:
		var d := lerpf(d0, d1, float(i) / n)
		for shift in [0.0, 1.2, -1.2, 2.2, -2.2]:
			if not _fouls(d + shift):
				d += shift
				break
		var top: float = plan.up(id, d) - 0.75
		var h: Vector2 = plan.heading(id, d)
		var b := Basis(Vector3(h.x, 0, h.y), Vector3.UP, Vector3(-h.y, 0, h.x))
		if i == 0 or i == n:
			_block("Stone", d - 0.9, d + 0.9, -2.8, 2.8, minf(_floor(d, -2.5), _floor(d, 2.5)) - 1.5, top + 0.35)
			continue
		for s in [-2.35, -0.86, 0.86, 2.35]:
			var foot := _floor(d, s) - 0.6
			var lean: float = 0.10 * signf(s) if absf(s) > 2.0 else 0.0      # the outer piles are raked
			var long := top - foot
			_beam("Sleeper", _at(d, s + lean * long / 2.0, foot + long / 2.0), b * Basis(Vector3.RIGHT, lean), Vector3(0.36, long, 0.36))
		_block("Sleeper", d - 0.24, d + 0.24, -2.75, 2.75, top, top + 0.36)
		var low: float = maxf(_floor(d, 0.0), game.land.water_at(plan.at(id, d))) + 0.3
		if top - low > 1.2:
			for s in [-1.0, 1.0]:
				var tall := top - low
				_beam("Sleeper", _at(d + 0.24 * s, 0.0, low + tall / 2.0), b * Basis(Vector3.RIGHT, s * atan2(4.4, tall)), Vector3(0.1, Vector2(4.4, tall).length(), 0.24))
	var run := _path(d0, d1)
	for s in [-1.9, -0.86, 0.86, 1.9]:
		_add("Sleeper", Trackwork.sweep(run[0], s, [Vector2(-0.18, -0.42), Vector2(-0.18, -0.1), Vector2(0.18, -0.1), Vector2(0.18, -0.42), Vector2(-0.18, -0.42)], run[1]))
	_add("Sleeper", Trackwork.sweep(run[0], 0.0, [Vector2(-2.85, -0.2), Vector2(-2.85, 0.02), Vector2(2.85, 0.02), Vector2(2.85, -0.2), Vector2(-2.85, -0.2)], run[1]))
	for s in [-2.72, 2.72]:                   # a plain handrail
		for q in _walls(d0, d1, s):
			var rail := _path(q[0], q[1])
			for y in [0.75, 1.3]:
				_add("WoodGrey", Trackwork.sweep(rail[0], s, [Vector2(-0.05, y), Vector2(-0.05, y + 0.12), Vector2(0.05, y + 0.12), Vector2(0.05, y), Vector2(-0.05, y)], rail[1]))
		var posts := maxi(2, roundi((d1 - d0) / 2.3))
		for i in posts + 1:
			var d := lerpf(d0, d1, float(i) / posts)
			if _open(d, s):
				_block("WoodGrey", d - 0.07, d + 0.07, s - 0.07, s + 0.07, plan.up(id, d), plan.up(id, d) + 1.45)


func _girder(d0: float, d1: float) -> void:
	var room := 9.0                       # down to the water, which the girders have to clear
	for k in 11:
		var d := lerpf(d0, d1, k / 10.0)
		var p: Vector2 = plan.at(id, d)
		if game.land.painted and game.land.is_wet(p):
			room = minf(room, plan.up(id, d) - game.land.water_at(p))
	var low := clampf(room - 0.18, 0.42, 0.75)
	for d in [d0, d1]:
		_block("Stone", d - 1.1, d + 1.1, -3.1, 3.1, minf(_floor(d, -2.5), _floor(d, 2.5)) - 1.5, plan.up(id, d) - 0.35)
	var bays := ceili((d1 - d0) / 21.0)    # a long one rests on piers of stone, with a cap on each
	for i in range(1, bays):
		var d := lerpf(d0, d1, float(i) / bays)
		var top: float = plan.up(id, d) - low - 0.04
		var foot := minf(_floor(d, -2.5), _floor(d, 2.5)) - 0.8
		_block("Stone", d - 0.7, d + 0.7, -2.9, 2.9, foot, top - 0.25)
		_block("Flag", d - 0.9, d + 0.9, -3.1, 3.1, top - 0.25, top)
	var run := _path(d0, d1)
	_add("IronPaint", Trackwork.sweep(run[0], 0.0, [Vector2(-2.86, -0.4), Vector2(-2.86, -0.1), Vector2(2.86, -0.1), Vector2(2.86, -0.4), Vector2(-2.86, -0.4)], run[1]))
	for s in [-2.86, 2.86]:
		for q in _walls(d0, d1, s):
			var part := _path(q[0], q[1])
			_add("IronPaint", Trackwork.sweep(part[0], s, [Vector2(-0.06, 0.05 - low), Vector2(-0.06, 1.0), Vector2(0.06, 1.0), Vector2(0.06, 0.05 - low)], part[1]))
			for y in [-low, 0.98]:
				_add("IronPaint", Trackwork.sweep(part[0], s, [Vector2(-0.26, y), Vector2(-0.26, y + 0.09), Vector2(0.26, y + 0.09), Vector2(0.26, y), Vector2(-0.26, y)], part[1]))
		var ribs := maxi(3, roundi((d1 - d0) / 1.5))
		for i in ribs + 1:
			var d := lerpf(d0, d1, float(i) / ribs)
			if _open(d, s):
				_block("IronPaint", d - 0.05, d + 0.05, s - 0.2, s + 0.2, plan.up(id, d) + 0.05 - low, plan.up(id, d) + 1.0)
