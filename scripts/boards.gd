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
	if land.boards.size() == 1 and land.deep.is_empty():
		game._solid(game._put("baseboard", Vector3.ZERO, 0.0, frames))
	else:
		for b in land.boards:
			_frame(b)
	var skirt := MeshInstance3D.new()
	skirt.mesh = _skirt()
	frames.add_child(skirt)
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


func _frame(b: Vector2i) -> void:
	var all: Array = game.land.boards
	var r: Rect2 = game.land.rect(b)
	var mid := r.get_center()
	var drop: float = game.land.floor_of(b) - game.land.FLOOR        # a table cut low for a valley
	_box(Vector3(mid.x, -4.0 + drop, mid.y), Vector3(r.size.x, 1.2, r.size.y), true)
	for d in SIDES:
		if b + d in all:
			continue
		var long: float = r.size.y if d.x else r.size.x
		var shift := 0.0
		var side := Vector2i(d.y, d.x).abs()
		for e in [-1, 1]:                 # carried round an outside corner
			if not b + side * e in all and not b + side * e + d in all:
				long += RAIL
				shift += e * RAIL / 2.0
		var at := mid + Vector2(d) * (r.size + Vector2.ONE * RAIL) / 2.0 + Vector2(side) * shift
		_box(Vector3(at.x, -6.75 + drop, at.y), Vector3(RAIL, 12.5, long) if d.x else Vector3(long, 12.5, RAIL), true)
	for x in [r.position.x + 8.0, r.end.x - 8.0]:
		for z in [r.position.y + 8.0, r.end.y - 8.0]:
			_box(Vector3(x, -48.0 + drop / 2.0, z), Vector3(7, 88 + drop, 7))
		_box(Vector3(x, -68.0, mid.y), Vector3(3, 8, r.size.y - 16.0))


## The painted face where the land is cut off at the edge.
func _skirt() -> ArrayMesh:
	var land = game.land
	var v := PackedVector3Array()
	var n := PackedVector3Array()
	var uv := PackedVector2Array()
	var idx := PackedInt32Array()
	for b in land.boards:
		var r: Rect2 = land.rect(b)
		for d in SIDES:
			if b + d in land.boards:
				continue
			var count: int = land.DEEP if d.x else land.ACROSS
			var o := v.size()
			for i in count + 1:
				var p := r.position + (Vector2(r.size.x if d.x > 0 else 0.0, i * land.STEP) if d.x else Vector2(i * land.STEP, r.size.y if d.y > 0 else 0.0))
				var inside := p - Vector2(d) * 0.01
				var h: float = land.at(inside.x, inside.y)
				for y in [game.land.floor_of(b) - 0.2, h]:
					v.append(Vector3(p.x, y, p.y))
					n.append(Vector3(d.x, 0, d.y))
					uv.append(Vector2(i * land.STEP, y))
			var turn: bool = d.x > 0 or d.y < 0
			for i in count:
				var a := o + i * 2
				idx.append_array([a, a + 1, a + 2, a + 1, a + 3, a + 2] if turn else [a, a + 2, a + 1, a + 1, a + 2, a + 3])
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = v
	arr[Mesh.ARRAY_NORMAL] = n
	arr[Mesh.ARRAY_TEX_UV] = uv
	arr[Mesh.ARRAY_INDEX] = idx
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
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
	pond.position = Vector3(r.get_center().x, game.land.sea(b), r.get_center().y)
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
