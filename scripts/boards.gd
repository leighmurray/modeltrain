extends Node3D
## The tables themselves: varnished frames on legs, the cut edge of the scenery, and the grass and
## water that go with each.

const RAIL := 1.8             # thickness of the frame
const SIDES := [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]

var game
var tuft: Mesh
var tufts: Array = []         # the grass of one table, shared by them all
var frames: Node3D
var ponds := {}               # table -> its water
var lawns := {}               # table -> its grass
var legs: Array = []          # where they stand
var rims := {}                # points of the outline -> the way out from there


func setup(g) -> void:
	game = g
	tuft = g._mesh_of("tuft")
	for x in 8:
		for z in 4:
			tufts.append([g.scatter_mesh("grass_%d_%d" % [x, z], tuft, 0.4 if g.web else 1.0), AABB(Vector3(-122 + x * 30.5, -14, -61 + z * 31.75), Vector3(31, 74, 32))])


## Put everything where the tables now are.
func rebuild() -> void:
	var land = game.land
	if land.hush:
		return
	if frames:
		frames.queue_free()
		ponds.clear()
	frames = Node3D.new()
	add_child(frames)
	var skirt := MeshInstance3D.new()
	skirt.mesh = _skirt()
	frames.add_child(skirt)
	if land.boards.size() == 1 and land.deep.is_empty() and land.odd.is_empty():
		game._solid(game._put("baseboard", Vector3.ZERO, 0.0, frames))
	else:
		legs.clear()
		for b in land.boards:             # whole tables first: the rest stand theirs clear of them
			if not land.odd.has(b):
				_frame(b)
		for b in land.boards:
			if land.odd.has(b):
				_frame(b)
		for ring in land.loops:
			_rail(ring)
	for b in land.boards:
		_water(b)
	for b in lawns.keys():
		if not b in land.boards:
			lawns[b].queue_free()
			lawns.erase(b)
	for b in land.boards:
		if not lawns.has(b):
			lawns[b] = _lawn(b)


func _box(at: Vector3, size: Vector3, solid := false) -> void:
	game._box(frames, at, size, "Varnish")
	if solid:
		var body := StaticBody3D.new()
		var c := CollisionShape3D.new()
		c.shape = BoxShape3D.new()
		c.shape.size = size
		body.position = at
		body.add_child(c)
		frames.add_child(body)


## The board under one table, and its legs, which stand wherever there is something for them to hold up.
func _frame(b: Vector2i) -> void:
	var land = game.land
	var r: Rect2 = land.rect(b)
	var mid := r.get_center()
	var drop: float = land.floor_of(b) - land.FLOOR        # a table cut low for a valley
	var odd: bool = land.odd.has(b)
	if odd:
		_underside(b, -4.6 + drop)
	else:
		_box(Vector3(mid.x, -4.0 + drop, mid.y), Vector3(r.size.x, 1.2, r.size.y), true)
	for x in [r.position.x + 8.0, r.end.x - 8.0]:
		var pair := []
		for z in [r.position.y + 8.0, r.end.y - 8.0]:
			var at := Vector2(x, z)
			if odd and not land.on_board(at, 6.0):
				at = _footing(b, at)
			if at == Vector2.INF or odd and legs.any(func(p): return p.distance_to(at) < 45.0):
				continue
			legs.append(at)
			_box(Vector3(at.x, -48.0 + drop / 2.0, at.y), Vector3(7, 88 + drop, 7))
			pair.append(at)
		if pair.size() == 2 and pair[0].x == pair[1].x:
			_box(Vector3(x, -68.0, (pair[0].y + pair[1].y) / 2.0), Vector3(3, 8, pair[1].y - pair[0].y))


## The nearest place on this table where a leg would be under the land.
func _footing(b: Vector2i, want: Vector2) -> Vector2:
	var r: Rect2 = game.land.rect(b)
	var best := Vector2.INF
	for i in range(1, 16):
		for j in range(1, 9):
			var p := r.position + Vector2(i, j) * Vector2(r.size.x / 16.0, r.size.y / 9.0)
			if signf(p.x - r.get_center().x) == signf(want.x - r.get_center().x) and p.distance_to(want) < best.distance_to(want) and game.land.on_board(p, 5.0):
				best = p
	return best


## A sheet of rectangles that fills what there is of a table, with the smoothed outline round it.
func _sheet(b: Vector2i, y: float, up: bool, inset := 0.0) -> ArrayMesh:
	var land = game.land
	var w: int = land.W
	var o: Vector2i = (b - land.low) * Vector2i(land.ACROSS, land.DEEP)
	var v := PackedVector3Array()
	var idx := PackedInt32Array()
	for j in range(o.y, o.y + land.DEEP):
		var runs: PackedInt32Array = land._runs(j)
		for n in range(0, runs.size(), 2):
			var a := maxi(runs[n], o.x)
			var z := mini(runs[n + 1], o.x + land.ACROSS)
			while a < z:
				var e := a + 1                   # one square at a time along the outline, and the rest in one piece
				if not (rims.has(j * w + a) or rims.has(j * w + a + 1) or rims.has((j + 1) * w + a) or rims.has((j + 1) * w + a + 1)):
					while e < z and not rims.has(j * w + e + 1) and not rims.has((j + 1) * w + e + 1):
						e += 1
				var c := v.size()
				for k in [j * w + a, j * w + e, (j + 1) * w + a, (j + 1) * w + e]:
					var p: Vector2 = land.spot(k) - rims.get(k, Vector2.ZERO) * inset
					v.append(Vector3(p.x, y, p.y))
				idx.append_array([c, c + 1, c + 2, c + 1, c + 3, c + 2] if up else [c, c + 2, c + 1, c + 1, c + 2, c + 3])
				a = e
	var n := PackedVector3Array()
	n.resize(v.size())
	n.fill(Vector3.UP if up else Vector3.DOWN)
	return _mesh(v, n, PackedVector2Array(), idx)


func _mesh(v: PackedVector3Array, n: PackedVector3Array, uv: PackedVector2Array, idx: PackedInt32Array) -> ArrayMesh:
	var m := ArrayMesh.new()
	if idx.is_empty():
		return m
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = v
	arr[Mesh.ARRAY_NORMAL] = n
	if not uv.is_empty():
		arr[Mesh.ARRAY_TEX_UV] = uv
	arr[Mesh.ARRAY_INDEX] = idx
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	return m


func _add(mesh: ArrayMesh, paint: String) -> void:
	if mesh.get_surface_count() == 0:
		return
	var m := MeshInstance3D.new()
	m.mesh = mesh
	m.material_override = game.surf.get_material(paint)
	frames.add_child(m)
	var body := StaticBody3D.new()
	var c := CollisionShape3D.new()
	c.shape = mesh.create_trimesh_shape()
	c.shape.backface_collision = true
	body.add_child(c)
	frames.add_child(body)


func _underside(b: Vector2i, y: float) -> void:
	_add(_sheet(b, y, false), "Varnish")


## The outline as corners to draw between: [point of the grid, place, the way out before it, the way out after it, distance along].
## Before and after are the same where it bends gently, and differ at a real corner.
func _walk(ring: PackedInt32Array) -> Array:
	var land = game.land
	var size := ring.size()
	var at := PackedVector2Array()
	for k in ring:
		at.append(land.spot(k))
	var out := PackedVector2Array()
	for n in size:
		var way := (at[(n + 1) % size] - at[n]).normalized()
		out.append(Vector2(way.y, -way.x))
	var walk := []
	var along := 0.0
	for n in size:
		var a := out[posmod(n - 1, size)]
		var b := out[n]
		var sharp: bool = absf(a.angle_to(b)) > 1.2
		if not sharp and not a.is_equal_approx(b):
			var sum := Vector2.ZERO
			for d in range(-3, 3):
				sum += out[posmod(n + d, size)]
			a = sum.normalized()
			b = a
		walk.append([ring[n], at[n], a, b, along])
		along += at[n].distance_to(at[(n + 1) % size])
	return walk


## The table on the land side of the outline between two points.
func _beside(a: int, b: int) -> Vector2i:
	var land = game.land
	var w: int = land.W
	var i := mini(a % w, b % w)
	var j := mini(a / w, b / w)
	if b - a == -1:                       # the land is on the right of the way it goes
		j -= 1
	elif b - a == w:
		i -= 1
	return land.low + Vector2i(i / land.ACROSS, j / land.DEEP)


## The varnished rail round the edge.
func _rail(ring: PackedInt32Array) -> void:
	var land = game.land
	var v := PackedVector3Array()
	var n := PackedVector3Array()
	var idx := PackedInt32Array()
	var quad := func(a: Vector3, b: Vector3, c: Vector3, d: Vector3, na: Vector3, nb: Vector3) -> void:
		var o := v.size()
		v.append_array([a, b, c, d])
		n.append_array([na, nb, na, nb])
		idx.append_array([o, o + 1, o + 2, o + 1, o + 3, o + 2])
	var walk := _walk(ring)
	var size := walk.size()
	var drops := PackedFloat32Array()
	for k in size:
		drops.append(land.floor_of(_beside(walk[k][0], walk[(k + 1) % size][0])) - land.FLOOR)
	var first := 0                        # begin at a corner, so that no straight is cut in two without need
	while first < size - 1 and walk[first][2].is_equal_approx(walk[first][3]):
		first += 1
	var k := 0
	while k < size:
		var s := (first + k) % size
		var far := 1                        # a straight is one long piece
		while k + far < size:
			var m := (s + far) % size
			if drops[m] != drops[s] or not walk[m][2].is_equal_approx(walk[m][3]) or not walk[m][2].is_equal_approx(walk[s][3]):
				break
			far += 1
		var e := (s + far) % size
		k += far
		var p: Vector2 = walk[s][1]
		var q: Vector2 = walk[e][1]
		var np: Vector2 = walk[s][3]
		var nq: Vector2 = walk[e][2]
		var po := p + _mitre(walk[s]) * RAIL
		var qo := q + _mitre(walk[e]) * RAIL
		var top: float = -0.5 + drops[s]
		var low: float = -13.0 + drops[s]
		var a := Vector3(np.x, 0, np.y)
		var b := Vector3(nq.x, 0, nq.y)
		quad.call(Vector3(po.x, top, po.y), Vector3(qo.x, top, qo.y), Vector3(p.x, top, p.y), Vector3(q.x, top, q.y), Vector3.UP, Vector3.UP)
		quad.call(Vector3(p.x, low, p.y), Vector3(q.x, low, q.y), Vector3(po.x, low, po.y), Vector3(qo.x, low, qo.y), Vector3.DOWN, Vector3.DOWN)
		quad.call(Vector3(qo.x, top, qo.y), Vector3(po.x, top, po.y), Vector3(qo.x, low, qo.y), Vector3(po.x, low, po.y), b, a)
		quad.call(Vector3(p.x, top, p.y), Vector3(q.x, top, q.y), Vector3(p.x, low, p.y), Vector3(q.x, low, q.y), -a, -b)
		if drops[e] != drops[s]:            # the end of a length that is higher or lower than the next
			var face := Vector3(-nq.y, 0, nq.x)
			quad.call(Vector3(qo.x, top, qo.y), Vector3(q.x, top, q.y), Vector3(qo.x, low, qo.y), Vector3(q.x, low, q.y), face, face)
			top = -0.5 + drops[e]
			low = -13.0 + drops[e]
			quad.call(Vector3(q.x, top, q.y), Vector3(qo.x, top, qo.y), Vector3(q.x, low, q.y), Vector3(qo.x, low, qo.y), -face, -face)
	_add(_mesh(v, n, PackedVector2Array(), idx), "Varnish")


static func _mitre(w: Array) -> Vector2:
	return (w[2] + w[3]) / (1.0 + w[2].dot(w[3]))


## The painted face where the land is cut off at the edge.
func _skirt() -> ArrayMesh:
	var land = game.land
	var v := PackedVector3Array()
	var n := PackedVector3Array()
	var uv := PackedVector2Array()
	var idx := PackedInt32Array()
	rims.clear()
	for ring in land.loops:
		var walk := _walk(ring)
		for k in walk.size():
			var a: Array = walk[k]
			var b: Array = walk[(k + 1) % walk.size()]
			rims[a[0]] = _mitre(a)
			var foot: float = land.floor_of(_beside(a[0], b[0])) - 0.2
			var o := v.size()
			for row in [[a, a[3], a[4]], [b, b[2], a[4] + a[1].distance_to(b[1])]]:
				for y in [foot, land.height[row[0][0]]]:
					v.append(Vector3(row[0][1].x, y, row[0][1].y))
					n.append(Vector3(row[1].x, 0, row[1].y))
					uv.append(Vector2(row[2], y))
			idx.append_array([o, o + 2, o + 1, o + 1, o + 2, o + 3])
	var m := _mesh(v, n, uv, idx)
	m.surface_set_material(0, game.surf.get_material("Fascia"))
	return m


func sea_level(b: Vector2i, y: float) -> void:
	if ponds.has(b) and is_instance_valid(ponds[b]):
		ponds[b].position.y = y


## A sheet of water lies under each table and shows wherever the land dips below it.
func _water(b: Vector2i) -> void:
	var r: Rect2 = game.land.rect(b)
	for d in SIDES:                       # kept just inside the painted edge
		if not b + d in game.land.boards:
			r = r.grow_individual(-0.17 if d.x < 0 else 0.0, -0.17 if d.y < 0 else 0.0, -0.17 if d.x > 0 else 0.0, -0.17 if d.y > 0 else 0.0)
	var pond := MeshInstance3D.new()
	if game.land.odd.has(b):
		pond.mesh = _sheet(b, 0.0, true, 0.17)
	else:
		pond.mesh = PlaneMesh.new()
		pond.mesh.size = r.size
	pond.material_override = game.water
	if game.land.deep.has(b):             # the sea is livelier than a pond, and clearer
		pond.material_override = game.water.duplicate()
		pond.material_override.set_shader_parameter("body", Vector3(0.030, 0.085, 0.095))
		pond.material_override.set_shader_parameter("chop", 2.6)
	pond.material_override.render_priority = -1      # before the smoke, which would be hidden by it
	if game.land.tides.has(b) or game.land.deep.has(b) and game.land.deep[b].size() > 2 and game.land.deep[b][2] == "tidal":
		pond.material_override.set_shader_parameter("clear", 1.0)      # the sands show through it, and it breaks white along its edge
		pond.material_override.set_shader_parameter("land_h", game.land.height_tex)
		pond.material_override.set_shader_parameter("origin", Vector2(game.land.X0, game.land.Z0))
		pond.material_override.set_shader_parameter("size", Vector2i(game.land.W, game.land.D))
	ponds[b] = pond
	pond.position = Vector3(0, game.land.sea(b), 0) if game.land.odd.has(b) else Vector3(r.get_center().x, game.land.sea(b), r.get_center().y)
	pond.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	frames.add_child(pond)


## The same grass on every table, turned about on every other one so that it does not look so.
func _lawn(b: Vector2i) -> Node3D:
	var n := Node3D.new()
	add_child(n)
	var home: Vector2 = game.land.rect(Vector2i.ZERO).get_center()
	var mid: Vector2 = game.land.rect(b).get_center()
	var turn := PI if posmod(b.x + b.y, 2) == 1 else 0.0
	n.transform = Transform3D(Basis(Vector3.UP, turn), Vector3(mid.x, 0, mid.y)) * Transform3D(Basis(), Vector3(-home.x, 0, -home.y))
	for row in tufts:
		var g := MultiMeshInstance3D.new()
		g.multimesh = row[0]
		g.custom_aabb = row[1]
		g.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		n.add_child(g)
	return n
