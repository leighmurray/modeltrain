extends Node3D
## Builds what you see for each edge of the plan: rails, sleepers, chairs and ballast.

const Bridges = preload("res://scripts/bridges.gd")
const TILE := 3.84          # length of a ballast tile: six sleepers
const HEAD := 0.86          # rail centre from the track centre
const SIDE := [Vector2(-0.1, 0.57), Vector2(-0.1, 0.595), Vector2(-0.018, 0.625), Vector2(-0.018, 0.73), Vector2(-0.04, 0.75),
	Vector2(-0.04, 0.788), Vector2(0.04, 0.788), Vector2(0.04, 0.75), Vector2(0.018, 0.73), Vector2(0.018, 0.625), Vector2(0.1, 0.595), Vector2(0.1, 0.57)]
const TOP := [Vector2(-0.04, 0.786), Vector2(-0.032, 0.8), Vector2(0.032, 0.8), Vector2(0.04, 0.786)]

var game
var made := {}              # edge -> Node3D
var stops := {}             # open end -> [body, resting place]
var levers := {}            # points -> { "node", "arm", "arrow", "over", "turn" }: the hand lever beside them
var sleeper: Mesh
var chair: Mesh
var stone: Mesh
var tiles: Array = []
var far_tiles: Array = []     # the same with fewer, bigger stones
const NEAR := 80.0            # where the one gives way to the other
const FAR := 210.0            # beyond this the painted bed does by itself
var loose := PackedFloat32Array()


func setup(g) -> void:
	game = g
	sleeper = g._mesh_of("sleeper")
	chair = g._mesh_of("chair")
	stone = g._mesh_of("stone")
	tiles = [g._mesh_of("ballast0"), g._mesh_of("ballast1")]
	far_tiles = [g._mesh_of("ballast0_far"), g._mesh_of("ballast1_far")]
	loose = FileAccess.get_file_as_bytes("res://assets/scatter/stones.bin").to_float32_array()


func rebuild() -> void:
	if game.land.hush:
		return
	for e in made.keys():
		_drop(e)
	for e in game.plan.alive():
		_make(e)
	_fit_stops()
	_fit_levers()
	game.tunnels.refresh()


## Rebuild some edges, and any that share a turnout with them.
func touch(which: Array) -> void:
	if game.land.hush:
		return
	var todo := {}
	for e in which:
		todo[e] = true
		if e < game.plan.edges.size() and game.plan.edges[e]:
			for end in [Vector2i(e, 0), Vector2i(e, 1)]:
				for a in game.plan.links[end]:
					todo[a.x] = true
					for b in game.plan.links[a]:
						todo[b.x] = true
	for e in todo:
		_drop(e)
		if e < game.plan.edges.size() and game.plan.edges[e]:
			_make(e)
	_fit_stops()
	_fit_levers()
	game.tunnels.refresh()


func _drop(e: int) -> void:
	if made.has(e):
		made[e].queue_free()
		made.erase(e)


## Sweep a profile, given as [side, up] running over the top from left to right, along a path.
## `ups` is how high each point of the path is, if it is not all level.
static func sweep(path: PackedVector2Array, shift: float, profile: Array, ups := PackedFloat32Array()) -> Array:
	var v := PackedVector3Array()
	var n := PackedVector3Array()
	var uv := PackedVector2Array()
	var idx := PackedInt32Array()
	var rows := path.size()
	var along := 0.0
	var run := PackedFloat32Array()
	var across := PackedVector2Array()
	for r in rows:
		if r:
			along += path[r].distance_to(path[r - 1])
		run.append(along)
		var t := (path[mini(r + 1, rows - 1)] - path[maxi(r - 1, 0)]).normalized()
		across.append(Vector2(-t.y, t.x))
	var u := 0.0
	for k in profile.size() - 1:
		var a: Vector2 = profile[k]
		var b: Vector2 = profile[k + 1]
		var d := (b - a).normalized()
		var base := v.size()
		for r in rows:
			var s := across[r]
			var normal := Vector3(s.x * -d.y, d.x, s.y * -d.y)
			for q in 2:
				var c := a if q == 0 else b
				var p := path[r] + s * (shift + c.x)
				v.append(Vector3(p.x, c.y if ups.is_empty() else c.y + ups[r], p.y))
				n.append(normal)
				uv.append(Vector2(run[r], u + (0.0 if q == 0 else a.distance_to(b))))
			if r < rows - 1:
				var i := base + r * 2
				idx.append_array([i, i + 2, i + 1, i + 1, i + 2, i + 3])
		u += a.distance_to(b)
	return [v, n, uv, idx]


static func surface(mesh: ArrayMesh, parts: Array, m: Material) -> void:
	var v := PackedVector3Array()
	var n := PackedVector3Array()
	var uv := PackedVector2Array()
	var idx := PackedInt32Array()
	for p in parts:
		var o := v.size()
		v.append_array(p[0])
		n.append_array(p[1])
		uv.append_array(p[2])
		for i in p[3]:
			idx.append(i + o)
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = v
	arr[Mesh.ARRAY_NORMAL] = n
	arr[Mesh.ARRAY_TEX_UV] = uv
	arr[Mesh.ARRAY_INDEX] = idx
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	mesh.surface_set_material(mesh.get_surface_count() - 1, m)


## `until` is how far off they are too small to see; the painted bed underneath does instead.
func _many(mesh: Mesh, rows: PackedFloat32Array, shadow := true, until := 0.0, from := 0.0) -> MultiMeshInstance3D:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = mesh
	mm.instance_count = rows.size() / 16
	var mid := Vector3.ZERO
	if rows.size():
		for k in range(0, rows.size(), 16):
			mid += Vector3(rows[k + 3], rows[k + 7], rows[k + 11])
		mid /= rows.size() / 16
		var about := rows.duplicate()
		for k in range(0, rows.size(), 16):
			about[k + 3] -= mid.x
			about[k + 7] -= mid.y
			about[k + 11] -= mid.z
		mm.buffer = about
	var n := MultiMeshInstance3D.new()
	n.position = mid
	if until > 0.0 or from > 0.0:
		n.set_meta("from", from)
		n.set_meta("until", until)
		n.add_to_group("fine")
		game.settings.fine(n)
	n.multimesh = mm
	n.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadow else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return n


static func _row(out: PackedFloat32Array, at: Vector3, along: Vector2, sx: float, sz: float, tone: Color, grade := 0.0) -> void:
	# local X runs along the track, local Z across it
	out.append_array([along.x * sx, 0.0, -along.y * sz, at.x, grade * sx, 1.0, 0.0, at.y, along.y * sx, 0.0, along.x * sz, at.z, tone.r, tone.g, tone.b, 1.0])


func _make(id: int) -> void:
	var plan = game.plan
	var e: Dictionary = plan.edges[id]
	if e.has("bridge"):
		return        # a turntable's rails are part of its model
	var node := Node3D.new()
	add_child(node)
	made[id] = node
	var path := PackedVector2Array()
	var n := maxi(3, roundi(e.len / 0.8))
	var ups := PackedFloat32Array()
	for i in n + 1:
		path.append(plan.at(id, e.len * i / n))
		ups.append(plan.up(id, e.len * i / n))
	var steel := ArrayMesh.new()
	surface(steel, [sweep(path, -HEAD, SIDE, ups), sweep(path, HEAD, SIDE, ups)], game.surf.get_material("RailSide"))
	surface(steel, [sweep(path, -HEAD, TOP, ups), sweep(path, HEAD, TOP, ups)], game.surf.get_material("RailHead"))
	var rails := MeshInstance3D.new()
	rails.mesh = steel
	node.add_child(rails)
	var y := 0.42 - 0.002 * (id % 9)
	var bed := ArrayMesh.new()
	surface(bed, [sweep(path, 0.0, [Vector2(-2.75, -0.12), Vector2(-1.9, y), Vector2(1.9, y), Vector2(2.75, -0.12)], ups)], game.surf.get_material("Ballast"))
	var ground := MeshInstance3D.new()
	ground.mesh = bed
	node.add_child(ground)
	var body := StaticBody3D.new()
	var c := CollisionShape3D.new()
	c.shape = bed.create_trimesh_shape()
	c.shape.backface_collision = true
	body.add_child(c)
	node.add_child(body)
	Bridges.new(game, id, node).build()
	game.tunnels.build(id, node)

	var r := RandomNumberGenerator.new()
	r.seed = 100 + id
	var tiles_n := maxi(1, roundi(e.len / TILE))
	var span: float = e.len / tiles_n
	var ties := PackedFloat32Array()
	var irons := PackedFloat32Array()
	for i in tiles_n * 6:
		var d: float = e.len * (i + 0.5) / (tiles_n * 6)
		var p: Vector2 = plan.at(id, d)
		var h: Vector2 = plan.heading(id, d)
		var side := Vector2(-h.y, h.x)
		var tone := Color(1, 0.97, 0.93) * r.randf_range(0.72, 1.15)
		var high: float = plan.up(id, d)
		var tilt: float = plan.grade(id, d)
		var under: Array = _beneath(p, 2.75, id, high)
		if not under.is_empty():
			# the other road's timbers carry this one through the turnout
			if under[0] > 0.55:
				for s in [-HEAD, HEAD]:
					_row(irons, Vector3(p.x + side.x * s, 0.57 + high, p.y + side.y * s), h, 1, 1, Color.WHITE, tilt)
			continue
		var beside: Array = plan.nearest(p, 2.75, 1 << 30, id, high)
		var middle := p
		var long := 1.0
		if not beside.is_empty() and beside[0] > 0.25:
			var off: float = (beside[3] - p).dot(side)
			middle = p + side * off / 2.0
			long = (2.95 + absf(off)) / 2.95
		_row(ties, Vector3(middle.x, 0.57 + high, middle.y), h.rotated(r.randfn(0.0, 0.012)), 1, long, tone, tilt)
		for s in [-HEAD, HEAD]:
			_row(irons, Vector3(p.x + side.x * s, 0.57 + high, p.y + side.y * s), h, 1, 1, Color.WHITE, tilt)
	for a in range(0, ties.size(), 16 * 40):      # in short batches, so that only those in view are drawn
		node.add_child(_many(sleeper, ties.slice(a, a + 16 * 40)))
	for a in range(0, irons.size(), 16 * 80):
		node.add_child(_many(chair, irons.slice(a, a + 16 * 80), false, 130.0))

	# Whole tiles of ballast in the open; stone by stone where another track is close.
	var plain := [PackedFloat32Array(), PackedFloat32Array()]
	var stones := PackedFloat32Array()
	for i in tiles_n:
		var d := span * (i + 0.5)
		var p: Vector2 = plan.at(id, d)
		var h: Vector2 = plan.heading(id, d)
		var clear := true
		var high: float = plan.up(id, d)
		for q in [-0.5, 0.0, 0.5]:
			if not plan.nearest(plan.at(id, d + span * q), 5.2, id, -1, high).is_empty():
				clear = false
		if clear:
			var flip := -1.0 if r.randf() < 0.5 else 1.0
			_row(plain[r.randi() % 2], Vector3(p.x, high, p.y), h * flip, span / TILE, 1, Color.WHITE, plan.grade(id, d) * flip)
			continue
		var turn := Transform3D(Basis(Vector3(h.x, 0, h.y), Vector3.UP, Vector3(-h.y, 0, h.x)), Vector3(p.x, high, p.y))
		var found := {}             # asked once for each third of a centimetre, not for every stone
		for k in range(0, loose.size(), 16):
			var at := turn * Vector3(loose[k + 3], loose[k + 7], loose[k + 11])
			var cell := Vector2i(roundi(at.x * 3.0), roundi(at.z * 3.0))
			if not found.has(cell):
				found[cell] = _beneath(Vector2(cell) / 3.0, 2.3, id, high).is_empty()
			if not found[cell]:
				continue
			var b := turn.basis * Basis(Vector3(loose[k], loose[k + 4], loose[k + 8]), Vector3(loose[k + 1], loose[k + 5], loose[k + 9]), Vector3(loose[k + 2], loose[k + 6], loose[k + 10]))
			stones.append_array([b.x.x, b.y.x, b.z.x, at.x, b.x.y, b.y.y, b.z.y, at.y, b.x.z, b.y.z, b.z.z, at.z, loose[k + 12], loose[k + 13], loose[k + 14], 1.0])
	for k in 2:
		for a in range(0, plain[k].size(), 16 * 6):
			node.add_child(_many(tiles[k], plain[k].slice(a, a + 16 * 6), not game.web, NEAR))
			node.add_child(_many(far_tiles[k], plain[k].slice(a, a + 16 * 6), false, FAR, NEAR))
	for a in range(0, stones.size(), 16 * 2000):
		var near := stones.slice(a, a + 16 * 2000)
		node.add_child(_many(stone, near, not game.web, NEAR))
		var few := PackedFloat32Array()
		for k in range(0, near.size(), 16 * 4):
			var one := near.slice(k, k + 16)
			for q in [0, 1, 2, 4, 5, 6, 8, 9, 10]:
				one[q] *= 2.0
			few.append_array(one)
		node.add_child(_many(stone, few, false, FAR, NEAR))


## An earlier track running alongside or under this spot. One that merely ends here, where ours
## carries on from it, does not count.
func _beneath(p: Vector2, reach: float, id: int, level: float) -> Array:
	var hit: Array = game.plan.nearest(p, reach, id, -1, level)
	if not hit.is_empty() and hit[0] > 0.02 and (hit[2] < 0.05 or hit[2] > game.plan.edges[hit[1]].len - 0.05):
		return []
	return hit


## Buffer stops stand at every loose end. A hard knock can carry them away.
func _fit_stops() -> void:
	var want: Array = game.plan.open_ends()
	for end in stops.keys():
		stops[end][0].queue_free()
	stops.clear()
	for end in want:
		var b := RigidBody3D.new()
		b.mass = 3.0
		b.freeze = true
		var h: Vector2 = game.plan.end_heading(end)
		var p: Vector2 = game.plan.end_pos(end) + h * 0.6
		b.transform = Transform3D(Basis(Vector3.UP, -h.angle()), Vector3(p.x, game.plan.rail_top + game.plan.end_up(end), p.y))
		var c := CollisionShape3D.new()
		c.shape = BoxShape3D.new()
		c.shape.size = Vector3(1.6, 1.5, 2.6)
		c.position = Vector3(-0.9, 0.85, 0)
		b.add_child(c)
		add_child(b)
		game._put("buffer_stop", Vector3.ZERO, 0.0, b)
		stops[end] = [b, b.global_transform]


## A hand lever stands beside every set of points, with an arrow on it that shows which way they lie.
func _fit_levers() -> void:
	for l in levers.values():
		l.node.queue_free()
	levers.clear()
	var plan = game.plan
	for end in plan.points:
		var h: Vector2 = plan.end_heading(end)
		var at: Vector2 = plan.end_pos(end)
		var best := Vector2.INF
		var most := -INF
		for back in [0.6, 3.0, 6.0]:
			for side in [1.0, -1.0]:
				# clear of every track, and of what stands beside them
				var p: Vector2 = at - h * back + Vector2(-h.y, h.x) * 3.1 * side
				var near: Array = plan.nearest(p, 6.0)
				var score: float = (near[0] if not near.is_empty() else 6.0) * 2.0 - back * 0.25
				if game.scenery and game.scenery.under(p, 0.6) >= 0:
					score -= 4.0
				if score > most:
					most = score
					best = p
		var n: Node3D = game._put("point_lever", Vector3(best.x, plan.end_up(end), best.y), 0.0, self)
		var over := (at - h * 1.0 - best).dot(Vector2(-h.y, h.x)) > 0.0
		n.rotation.y = -h.angle() + (0.0 if over else PI)      # its rod reaches towards the points
		var l := {"node": n, "arm": n.find_child("Arm*", true, false), "arrow": n.find_child("Arrow*", true, false), "ways": [], "lean": 0.0}
		for i in plan.links[end].size():
			var to: Vector2i = plan.links[end][i]
			var far: float = minf(16.0, plan.edges[to.x].len)
			var d: Vector2 = plan.at(to.x, far if to.y == 0 else plan.edges[to.x].len - far) - at
			l.ways.append([h.angle_to(d), h.angle()])
		levers[end] = l
		_set_lever(end, 1000.0)


func run(delta: float) -> void:
	if levers.size() != game.plan.points.size():
		_fit_levers()
	for end in levers:
		if game.plan.points.has(end):
			_set_lever(end, delta)


func _set_lever(end: Vector2i, delta: float) -> void:
	var l: Dictionary = levers[end]
	var on: int = clampi(game.plan.points[end], 0, l.ways.size() - 1)
	# left or right of the others, shown plainly rather than at the slight angle of the track itself
	var mine: float = l.ways[on][0]
	var middle: float = l.ways.reduce(func(a, w): return a + w[0], 0.0) / l.ways.size()
	var hand := 1.0 if mine > middle else -1.0
	l.lean = move_toward(l.lean, hand, delta * 6.0)
	var back: bool = absf(angle_difference(l.node.rotation.y, -l.ways[on][1])) > 1.0
	l.arm.rotation.z = l.lean * 0.85 * (1.0 if back else -1.0)
	l.arrow.global_rotation = Vector3(0, -(l.ways[on][1] + l.lean * 0.62), 0)


## The points whose lever, or whose blades, are nearest to a place on the screen, or (-1, -1).
func points_at(cam: Camera3D, spot: Vector2) -> Vector2i:
	var found := Vector2i(-1, -1)
	var best := 26.0
	for end in levers:
		var p: Vector2 = game.plan.end_pos(end)
		for w in [levers[end].node.global_position + Vector3.UP * 1.6, Vector3(p.x, 0.7 + game.plan.end_up(end), p.y)]:
			if cam.is_position_behind(w) or game.hidden(Vector2(w.x, w.z)):
				continue
			# as big a target as the lever looks, and never too small to hit
			var reach := maxf(20.0, cam.unproject_position(w).distance_to(cam.unproject_position(w + cam.global_basis.y * 1.6)))
			var d := cam.unproject_position(w).distance_to(spot) * 26.0 / reach
			if d < best:
				best = d
				found = end
	return found
