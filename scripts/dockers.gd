extends Node3D
## Work at the container dock: the two cranes on the quay and the one over the yard, the tractors that go round between them, and the reach
## stacker in the city. Every box is always somewhere: in a stack, on a trailer, hanging from a crane, or away on a train (`v.load.look`).

const Docks = preload("res://scripts/docks.gd")
const Narrow = preload("res://scripts/narrow.gd")
const HIGH := 3.33
const LOOKS := 6
const ROOM := 120                         # boxes of each look that can be drawn
const GONE := Transform3D(Basis(Vector3.ZERO, Vector3.ZERO, Vector3.ZERO), Vector3(0, -500, 0))
const LOOP := [Vector2(192, 286), Vector2(305, 286), Vector2(305, 250.5), Vector2(192, 250.5)]
const ROUND := 11.0
const TRACTORS := 3
const PIN := 5.9                          # from the pin of a trailer back to the middle of its box
const BED := 1.64
const WAGON := 1.42
const HATCH := 5.72                       # from the water up to a ship's hatches
const APART := 21.0                       # the cranes on the quay keep so far from each other
const FAST := 7.0


class Crane:
	var node: Node3D
	var trolley: Node3D
	var spreader: Node3D
	var ropes: Array = []
	var at: Vector2                          # along the rails, and across them: both as on the map
	var foot: float                          # the height of the bottom of the box, if there is one
	var go := Vector3.ZERO                   # how fast each of them is moving
	var top: float                           # of the trolley's sheaves
	var carry: float                         # how high boxes travel
	var span: Vector2                        # as far as it may go along
	var held := -1                           # the box
	var task := {}                           # { from, to, move }, each end a place, and how far it has got
	var stage := 0
	var wait := 0.0
	var sway := 0.0
	var swing := 0.0
	var shove := INF                         # where another crane would like it to go


var game
var known := []
var root: Node3D
var drawn: Array = []                     # a MultiMesh for each look
var free: Array = []                      # which places in each are not in use
var boxes := {}                           # box -> [look, place in the mesh]
var next_box := 0
var yard: Array = []                      # columns: { at, stack, out, due, most }
var hold: Array = []                      # and those on the ship, six to a bay
var cranes: Array = []                    # of the quay, from west to east
var gantry: Crane = null
var tractors: Array = []
var moves: Array = []
var loading := false                      # is the ship being loaded, or emptied?
var path := PackedVector2Array()
var along := PackedFloat32Array()
var wants := {}                           # wagon -> what the train has asked the crane to do
var stackers := {}                        # reach stacker -> what it is doing
var look := 0.0
var done := 0                             # boxes moved between ship and yard, for the checks
var meshes := {}


func setup(g) -> void:
	game = g


func reset() -> void:
	known = []
	wants = {}
	look = 0.0
	_clear()


func _clear() -> void:
	if root:
		root.queue_free()
	root = null
	cranes = []
	gantry = null
	tractors = []
	moves = []
	yard = []
	hold = []
	boxes = {}
	drawn = []
	for s in stackers.values():
		if is_instance_valid(s.root):
			s.root.queue_free()
	stackers = {}


func _here(kind: String) -> Array:
	return game.scenery.of(kind).filter(func(i): return game.land.table_at(Vector2(i.x, i.z)) == Docks.PLACE)


func open() -> bool:
	return Docks.PLACE in game.land.boards


func _look() -> void:
	var now := [open()]
	for k in ["container_ship", "quay_crane", "yard_crane", "reach_stacker"]:
		now.append(game.scenery.of(k).map(func(i): return [i.id, i.x, i.z, i.turn]))
	if now == known or game.land.hush:
		return
	known = now
	_clear()
	root = Node3D.new()
	add_child(root)
	if open():
		_pave()
	_set_out()


func run(delta: float) -> void:
	look -= delta
	if look < 0.0:
		look = 1.0
		_look()
	if root == null:
		return
	for v in wants.keys():
		wants[v].seen += delta
		if wants[v].seen > 1.5 and wants[v].stage != "busy":
			wants.erase(v)
	if gantry:
		_ask()
		_plan_moves()
		for c in cranes:
			_pick(c)
		_pick_yard()
		for c in cranes + [gantry]:
			_work(c, delta)
		_drive(delta)
	for s in stackers.values():
		_stack(s, delta)


# --- concrete ---------------------------------------------------------------------

func _quad(t: SurfaceTool, a: Vector2, b: Vector2, wide: float, y: float) -> void:
	var n := (b - a).normalized().orthogonal() * wide / 2.0
	var q := [a + n, b + n, b - n, a - n]
	for k in [0, 1, 2, 0, 2, 3]:
		t.set_normal(Vector3.UP)
		t.add_vertex(Vector3(q[k].x, y, q[k].y))


func _pave() -> void:
	var r := Docks.APRON
	var slab := MeshInstance3D.new()
	slab.mesh = BoxMesh.new()
	slab.mesh.size = Vector3(r.size.x, 0.6, r.size.y)
	slab.position = Vector3(r.get_center().x, Docks.TOP - 0.3, r.get_center().y)
	slab.material_override = game.surf.get_material("Concrete")
	root.add_child(slab)
	var joints := SurfaceTool.new()
	joints.begin(Mesh.PRIMITIVE_TRIANGLES)
	var x := r.position.x + 12.0
	while x < r.end.x:
		_quad(joints, Vector2(x, r.position.y), Vector2(x, r.end.y), 0.07, Docks.TOP + 0.015)
		x += 12.5
	for z in [260.6, 272.6, 284.5]:
		_quad(joints, Vector2(r.position.x, z), Vector2(r.end.x, z), 0.07, Docks.TOP + 0.015)
	_flat(joints, "Groove")
	var paint := SurfaceTool.new()
	paint.begin(Mesh.PRIMITIVE_TRIANGLES)
	for s in [-1.0, 1.0]:                      # the way that the tractors go, and the places for boxes
		var p := Narrow.rounded([LOOP[0] + Vector2(-2.3, 2.3) * s, LOOP[1] + Vector2(2.3, 2.3) * s, LOOP[2] + Vector2(2.3, -2.3) * s, LOOP[3] + Vector2(-2.3, -2.3) * s], ROUND + 2.3 * s)
		for i in p.size() - 1:
			if p[i].distance_to(p[i + 1]) < 20.0:
				_quad(paint, p[i], p[i + 1], 0.16, Docks.TOP + 0.025)
			else:
				for k in int(p[i].distance_to(p[i + 1]) / 3.0):
					var a := p[i].move_toward(p[i + 1], k * 3.0)
					_quad(paint, a, a.move_toward(p[i + 1], 1.7), 0.16, Docks.TOP + 0.025)
	for b in 5:
		for q in 4:
			var c := _slot(b, q)
			for e in [[Vector2(-7.1, -1.45), Vector2(-6.0, -1.45)], [Vector2(-7.1, -1.45), Vector2(-7.1, -0.7)], [Vector2(7.1, 1.45), Vector2(6.0, 1.45)], [Vector2(7.1, 1.45), Vector2(7.1, 0.7)],
					[Vector2(-7.1, 1.45), Vector2(-6.0, 1.45)], [Vector2(-7.1, 1.45), Vector2(-7.1, 0.7)], [Vector2(7.1, -1.45), Vector2(6.0, -1.45)], [Vector2(7.1, -1.45), Vector2(7.1, -0.7)]]:
				_quad(paint, c + e[0], c + e[1], 0.13, Docks.TOP + 0.025)
	_flat(paint, "White")
	_row("crane_rail", 194.0, 302.0, [241.5, 269.5], Docks.TOP)
	_row("crane_rail", 198.0, 300.0, [279.0, 293.0], Docks.TOP)
	_row("quay_front", Docks.WALL + 4.0, 364.0, [Docks.EDGE], Docks.TOP)


func _flat(t: SurfaceTool, paint: String) -> void:
	var m := MeshInstance3D.new()
	m.mesh = t.commit()
	m.material_override = game.surf.get_material(paint)
	m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(m)


## Lengths of something laid end to end, eight centimetres each.
func _row(model: String, from: float, to: float, rows: Array, y: float) -> void:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = _mesh(model)
	var n := int((to - from) / 8.0) + 1
	mm.instance_count = n * rows.size()
	for k in mm.instance_count:
		mm.set_instance_transform(k, Transform3D(Basis.IDENTITY, Vector3(from + 8.0 * (k % n), y, rows[k / n])))
		mm.set_instance_color(k, Color.WHITE)
	var i := MultiMeshInstance3D.new()
	i.multimesh = mm
	root.add_child(i)


func _mesh(model: String) -> Mesh:
	if not meshes.has(model):
		meshes[model] = game._mesh_of(model)
	return meshes[model]


# --- boxes ------------------------------------------------------------------------

func _slot(bay: int, row: int) -> Vector2:
	return Vector2(216.0 + 15.5 * bay, 256.0 + 3.2 * row)


func _make_box(which: int) -> int:
	for k in LOOKS:
		var l := (which + k) % LOOKS
		if not free[l].is_empty():
			next_box += 1
			boxes[next_box] = [l, free[l].pop_back()]
			return next_box
	return -1


func _put_box(b: int, t: Transform3D) -> void:
	if boxes.has(b):
		drawn[boxes[b][0]].set_instance_transform(boxes[b][1], t)


func _drop_box(b: int) -> void:
	if boxes.has(b):
		_put_box(b, GONE)
		free[boxes[b][0]].append(boxes[b][1])
		boxes.erase(b)


func _set_out() -> void:
	for l in LOOKS:
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_colors = true
		mm.mesh = _mesh("box%d" % l)
		mm.instance_count = ROOM
		mm.custom_aabb = AABB(Vector3(150, -10, 230), Vector3(200, 50, 100)) if open() else AABB(Vector3(-2000, -50, -2000), Vector3(4000, 100, 4000))
		for k in ROOM:
			mm.set_instance_transform(k, GONE)
			mm.set_instance_color(k, Color.WHITE)
		var i := MultiMeshInstance3D.new()
		i.multimesh = mm
		root.add_child(i)
		drawn.append(mm)
	free = range(LOOKS).map(func(_l): return range(ROOM))
	for i in game.scenery.of("reach_stacker"):
		_set_stacker(i)
	if not open():
		return
	var r := RandomNumberGenerator.new()
	r.seed = 5
	for b in 5:
		for q in 4:
			var c := _slot(b, q)
			yard.append({"at": Vector3(c.x, Docks.TOP, c.y), "stack": [], "out": 0, "due": 0, "most": 3})
			_fill(yard[-1], r.randi_range(0, 3), r)
	var ships := _here("container_ship")
	if not ships.is_empty():
		var s: Node3D = game.scenery.nodes[ships[0].id]
		if absf(wrapf(ships[0].turn, -PI, PI)) < 0.05 and absf(ships[0].z - Docks.SHIP.y) < 2.0:
			for b in 6:
				for q in 6:
					hold.append({"at": s.position + Vector3(-38.0 + 15.3 * b, HATCH, (q - 2.5) * 2.9), "stack": [], "out": 0, "due": 0, "most": 4, "bay": b})
					_fill(hold[-1], clampi(roundi(r.randfn(2.9, 0.8)), 1, 4), r)
	var found := _here("quay_crane").filter(func(i): return absf(i.z - 286.0) < 1.0)
	found.sort_custom(func(a, b): return a.x < b.x)
	for i in found:
		cranes.append(_crane(i, 23.5, 12.4, Vector2(208, 288)))
	found = _here("yard_crane").filter(func(i): return absf(i.z - Docks.YARD.y) < 1.0)
	if not found.is_empty():
		gantry = _crane(found[0], 16.6, 4.9, Vector2(208, 286))
	_set_tractors()
	loading = false


func _fill(c: Dictionary, n: int, r: RandomNumberGenerator) -> void:
	for k in n:
		c.stack.append(_make_box(r.randi() % LOOKS))
	_tidy(c)


func _tidy(c: Dictionary) -> void:
	for k in c.stack.size():
		_put_box(c.stack[k], Transform3D(Basis.IDENTITY, c.at + Vector3(0, HIGH * k, 0)))


## May one be taken from it, or put on it, with what else is going to be?
func _spare(c: Dictionary) -> bool:
	return c.due == 0 and c.stack.size() > c.out


func _space(c: Dictionary) -> bool:
	return c.out == 0 and c.stack.size() + c.due < c.most


# --- cranes -----------------------------------------------------------------------

func _crane(i: Dictionary, top: float, carry: float, span: Vector2) -> Crane:
	var c := Crane.new()
	c.node = game.scenery.nodes[i.id]
	c.trolley = c.node.find_child("Trolley*", true, false)
	c.top = c.node.position.y + top + 2.5
	c.carry = carry
	c.foot = carry
	c.span = span
	c.at = Vector2(i.x, i.z)
	c.spreader = game._put("spreader", Vector3.ZERO, 0.0, root)
	for k in 4:
		c.ropes.append(game.stories._rope(root, 0.07))
	_show(c)
	return c


func _show(c: Crane) -> void:
	c.node.position.x = c.at.x
	var t := c.node.to_local(Vector3(c.at.x, 0, c.at.y))
	c.trolley.position.z = t.z
	var y := c.foot + HIGH
	c.spreader.position = Vector3(c.at.x, y, c.at.y + c.sway)
	c.spreader.rotation.x = -c.sway / maxf(c.top - y, 4.0) * 0.6
	for k in 4:
		var off := Vector3(1.9 if k % 2 else -1.9, 0, 0.62 if k > 1 else -0.62)
		var low := c.spreader.position + off + Vector3.UP * 1.25
		var high := Vector3(c.at.x, c.top, c.at.y) + off
		var rope: MeshInstance3D = c.ropes[k]
		rope.position = (low + high) / 2.0
		rope.scale.y = maxf(low.distance_to(high), 0.1)
		rope.rotation.x = atan2(high.z - low.z, high.y - low.y)
	if c.held >= 0:
		_put_box(c.held, Transform3D(Basis(Vector3.RIGHT, c.spreader.rotation.x), c.spreader.position - Vector3(0, HIGH, 0)))


## Towards a place, gathering speed and slowing down in time to stop there. Gives [where it is now, how fast].
static func ease_to(x: float, v: float, to: float, most: float, pull: float, delta: float) -> Array:
	var left := to - x
	var want := signf(left) * minf(most, sqrt(2.0 * pull * absf(left)) * 0.92)
	v = move_toward(v, want, pull * delta * 1.6)
	if absf(left) < 0.04 or absf(v * delta) >= absf(left) and v * left > 0.0:
		return [to, 0.0]
	return [x + v * delta, v]


## Where the bottom of a box is when it stands at one end of a task.
func _spot(end: Dictionary, putting: bool) -> Vector3:
	match end.what:
		"stack":
			var n: int = end.col.stack.size() - (0 if putting else 1)
			return end.col.at + Vector3(0, HIGH * n, 0)
		"tractor":
			return _bed(end.by).origin
		"wagon":
			return end.v.body.global_position + Vector3(0, WAGON, 0) if is_instance_valid(end.v.body) else Vector3(216, 0, 245)
	return Vector3.ZERO


func _work(c: Crane, delta: float) -> void:
	var goal := Vector3(c.at.x, c.carry, c.at.y)
	if c.shove < INF and c.task.is_empty():
		goal.x = clampf(c.shove, c.span.x, c.span.y)
	var moving := true
	if not c.task.is_empty():
		var end: Dictionary = c.task.from if c.stage < 3 else c.task.to
		var spot := _spot(end, c.stage >= 3)
		goal = Vector3(clampf(spot.x, c.span.x, c.span.y), c.carry, spot.z)
		var over := Vector2(c.at.x - goal.x, c.at.y - goal.z).length() < 0.05
		match c.stage:
			0, 3:                                # up, and along
				if over and absf(c.sway) < 0.12:
					c.stage += 1
			1, 4:                                # down
				moving = false
				goal.y = spot.y
				if c.foot <= spot.y + 0.01:
					c.stage += 1
					c.wait = 0.55
					_hear("box_land", c, -5.0 if c.stage == 2 else 0.0)
			2, 5:                                # the pins turn
				moving = false
				goal.y = spot.y
				c.wait -= delta
				if c.wait <= 0.0:
					_hear("box_lock", c, -3.0)
					if c.stage == 2:
						c.held = _take(c.task.from)
						c.stage = 3
						if c.held < 0:              # there is nothing there after all
							c.task = {}
							c.stage = 0
					else:
						_give(c.task.to, c.held)
						c.held = -1
						c.stage = 6
			6:                                   # clear of it, before anything may move
				moving = false
				goal.y = spot.y + 2.6
				if c.foot >= goal.y - 0.05 or c.foot >= c.carry - 0.05:
					_ended(c.task)
					c.task = {}
					c.stage = 0
	c.shove = INF
	var was := c.go.z
	if moving and c.foot > c.carry - 0.6:
		var x := ease_to(c.at.x, c.go.x, goal.x, FAST * 0.8, 3.0, delta)
		if c in cranes:                        # never into the next one
			for o in cranes:
				if o != c and absf(x[0] - o.at.x) < APART - 0.4 and absf(x[0] - o.at.x) < absf(c.at.x - o.at.x):
					x = [c.at.x, 0.0]
		c.at.x = x[0]
		c.go.x = x[1]
		var z := ease_to(c.at.y, c.go.z, goal.z, FAST, 4.5, delta)
		c.at.y = z[0]
		c.go.z = z[1]
	else:
		c.go.x = 0.0
		c.go.z = 0.0
	var y := ease_to(c.foot, c.go.y, goal.y, FAST * (0.8 if c.held >= 0 else 1.0), 6.0, delta)
	c.foot = y[0]
	c.go.y = y[1]
	# what hangs on ropes swings a little when the trolley starts and stops
	for k in 2:
		c.swing += (-5.0 * c.sway - 1.5 * c.swing) * delta / 2.0 - (c.go.z - was) * 0.03
		c.sway += c.swing * delta / 2.0
	if c.go.length() > 1.0:
		_hum(c, delta)
	_show(c)


func _take(end: Dictionary) -> int:
	match end.what:
		"stack":
			end.col.out = maxi(end.col.out - 1, 0)
			return end.col.stack.pop_back() if not end.col.stack.is_empty() else -1
		"tractor":
			var b: int = end.by.box
			end.by.box = -1
			return b
		"wagon":
			if not is_instance_valid(end.v.body) or end.v.load.is_empty():
				return -1
			var b := _make_box(end.v.load.get("look", 0))
			end.v.load.gone = true               # the crane has it, though the job is not done until it is clear
			game.show_load(end.v)
			return b
	return -1


func _give(end: Dictionary, b: int) -> void:
	match end.what:
		"stack":
			end.col.due = maxi(end.col.due - 1, 0)
			end.col.stack.append(b)
			_tidy(end.col)
		"tractor":
			end.by.box = b
		"wagon":
			if boxes.has(b):
				end.ask.look = boxes[b][0]
				if is_instance_valid(end.v.body):
					dress(end.v, end.ask.look, true)
			_drop_box(b)


func _ended(task: Dictionary) -> void:
	if task.has("ask"):
		task.ask.stage = "done"
	if task.has("move"):
		_next(task.move)


func _near(p: Vector3) -> float:
	return game.near(p)


func _hear(id: String, c: Crane, db: float) -> void:
	if game.sounds.bank.has(id):
		var p := c.spreader.position
		game.sounds._play(id, _near(p) - 15.0 + db, randf_range(0.93, 1.07), p)


var hums := {}

## Its motors: one sound, as long as it is on the move, and then another.
func _hum(c: Crane, delta: float) -> void:
	hums[c] = hums.get(c, 0.0) - delta
	if hums[c] <= 0.0 and game.sounds.bank.has("crane_motor"):
		hums[c] = 2.6
		var p := c.trolley.global_position
		game.sounds._play("crane_motor", _near(p) - 24.0, randf_range(0.94, 1.06) * (1.0 if c == gantry else 0.85), p)


# --- what there is to do ------------------------------------------------------------

## The next boxes to go between the ship and the yard.
func _plan_moves() -> void:
	if hold.is_empty() or cranes.is_empty():
		return
	var aboard := 0
	for c in hold:
		aboard += c.stack.size()
	var ashore := 0
	for c in yard:
		ashore += c.stack.size()
	if loading and (aboard >= 118 or ashore <= 20):       # there is always room left for the train to be emptied
		loading = false
	elif not loading and (aboard <= 50 or ashore >= 46):
		loading = true
	for t in tractors:
		if not t.move.is_empty():
			continue
		var few: Crane = null
		for c in cranes:
			if few == null or _busy(c) < _busy(few):
				few = c
		var k := cranes.find(few)
		var mine := hold.filter(func(h): return cranes.size() == 1 or (h.bay < 3) == (k == 0))
		var a: Array = (yard if loading else mine).filter(_spare)
		var b: Array = (mine if loading else yard).filter(_space)
		if a.is_empty() or b.is_empty():
			continue
		# a few from the same bay one after another, as it is done, and the fullest first
		a.sort_custom(func(p, q): return p.stack.size() > q.stack.size())
		b.sort_custom(func(p, q): return p.stack.size() < q.stack.size())
		var near: Array = (b if loading else a).filter(func(h): return absf(h.at.x - few.at.x) < 2.0)
		var from: Dictionary = a[randi() % mini(a.size(), 4)]
		var to: Dictionary = b[randi() % mini(b.size(), 4)]
		if not near.is_empty() and randf() < 0.75:
			if loading:
				to = near[0]
			else:
				from = near[0]
		from.out += 1
		to.due += 1
		t.move = {"by": t, "crane": few, "from": from, "to": to, "ship": to if loading else from, "yard": from if loading else to, "stage": 0, "set": false}
		moves.append(t.move)
		t.stop = _stop_at(t.move.from.at.x, loading)


func _busy(c: Crane) -> int:
	return moves.filter(func(m): return m.crane == c).size()


func _next(m: Dictionary) -> void:
	m.stage += 1
	m.set = false
	if m.stage == 1:
		m.by.stop = _stop_at(m.to.at.x, m.yard == m.to)
	else:
		m.by.move = {}
		m.by.stop = -1.0
		moves.erase(m)
		done += 1


## Does this move now want the yard crane, or the one on the quay?
func _in_yard(m: Dictionary) -> bool:
	return (m.stage == 0) == (m.yard == m.from)


func _task_of(m: Dictionary) -> Dictionary:
	m.set = true
	var t := {"what": "tractor", "by": m.by}
	if m.stage == 0:
		return {"from": {"what": "stack", "col": m.from}, "to": t, "move": m}
	return {"from": t, "to": {"what": "stack", "col": m.to}, "move": m}


func _pick(c: Crane) -> void:
	if not c.task.is_empty():
		return
	for m in moves:
		if m.crane != c or m.set or _in_yard(m) or not m.by.there:
			continue
		var x: float = m.ship.at.x
		var clear := true
		for o in cranes:
			if o == c:
				continue
			var side := 1.0 if cranes.find(c) > cranes.find(o) else -1.0
			if not o.task.is_empty() and absf(o.task.move.ship.at.x - x) < APART:
				clear = false
			elif (x - o.at.x) * side < APART and o.task.is_empty():
				o.shove = x - side * (APART + 0.5)
				clear = false
		if clear:
			c.task = _task_of(m)
			c.stage = 0
			return


## The train comes first.
func _pick_yard() -> void:
	if not gantry.task.is_empty():
		return
	for v in wants:
		var w: Dictionary = wants[v]
		if w.stage != "wait" or w.item != "yard_crane":
			continue
		var all: Array = yard.filter(_space if w.out else _spare)
		if all.is_empty():
			continue
		all.sort_custom(func(a, b): return absf(a.at.x - w.x) < absf(b.at.x - w.x))
		var on := {"what": "wagon", "v": v, "ask": w}
		var col := {"what": "stack", "col": all[0]}
		if w.out:
			all[0].due += 1
		else:
			all[0].out += 1
		w.stage = "busy"
		gantry.task = {"from": on, "to": col, "ask": w} if w.out else {"from": col, "to": on, "ask": w}
		gantry.stage = 0
		return
	for m in moves:
		if not m.set and _in_yard(m) and m.by.there:
			gantry.task = _task_of(m)
			gantry.stage = 0
			return


## Wagons that have been waiting too long, because their train has gone, are let go of.
func _ask() -> void:
	for v in wants.keys():
		if wants[v].stage == "busy" and not is_instance_valid(v.body):
			wants.erase(v)


## Asked again and again by `jobs.gd` while a wagon stands at a place for boxes. True when the box is on, or off, and clear.
func serve(v, i: Dictionary, unloading: bool) -> bool:
	if not wants.has(v):
		if wants.values().any(func(w): return w.id == i.id):        # one at a time
			return false
		if i.kind == "yard_crane" and (gantry == null or gantry.node != game.scenery.nodes.get(i.id)):
			return false
		wants[v] = {"id": i.id, "item": i.kind, "out": unloading, "stage": "wait", "seen": 0.0, "x": v.body.global_position.x, "look": -1, "v": v}
	var w: Dictionary = wants[v]
	w.seen = 0.0
	if w.stage != "done":
		return false
	wants.erase(v)
	if not unloading:
		v.load = {"look": w.look}
	return true


## Put the right box on a wagon.
func dress(v, which: int, on: bool) -> void:
	for m in v.body.find_children("Load0*", "MeshInstance3D", true, false):
		m.visible = on
		if on:
			m.mesh = _mesh("box%d" % clampi(which, 0, LOOKS - 1))
			m.position.y = WAGON


# --- tractors -----------------------------------------------------------------------

func _set_tractors() -> void:
	path = Narrow.rounded(LOOP, ROUND)
	along = PackedFloat32Array([0.0])
	for k in range(1, path.size()):
		along.append(along[-1] + path[k].distance_to(path[k - 1]))
	if gantry == null or cranes.is_empty():
		return
	for k in TRACTORS:
		var t := {"node": game._put("dock_tractor", Vector3.ZERO, 0.0, root), "trailer": game._put("dock_trailer", Vector3.ZERO, 0.0, root), "s": along[-1] * k / TRACTORS, "v": 0.0, "stop": -1.0, "there": false, "box": -1, "move": {}, "rear": Vector2.INF}
		t.node.set_meta("carries", true)
		tractors.append(t)
		_show_tractor(t)


func _at(s: float) -> Vector2:
	s = fposmod(s, along[-1])
	var k := clampi(along.bsearch(s) - 1, 0, path.size() - 2)
	return path[k].lerp(path[k + 1], (s - along[k]) / maxf(along[k + 1] - along[k], 0.001))


## How far round a tractor stops, for its box to be at x: in the yard, or on the quay.
func _stop_at(x: float, in_yard: bool) -> float:
	var z: float = LOOP[2].y if in_yard else LOOP[0].y
	var pin := x + (-PIN if in_yard else PIN)
	for k in path.size() - 1:
		if absf(path[k].y - z) < 0.05 and absf(path[k + 1].y - z) < 0.05 and pin >= minf(path[k].x, path[k + 1].x) and pin <= maxf(path[k].x, path[k + 1].x):
			return along[k] + absf(pin - path[k].x)
	return 0.0


func _drive(delta: float) -> void:
	var round := along[-1]
	for t in tractors:
		var left := INF
		if t.stop >= 0.0:
			left = fposmod(t.stop - t.s + 0.3, round) - 0.3
			if t.there and absf(left) > 0.5:
				t.there = false
		var ahead := INF
		for o in tractors:
			if o != t:
				ahead = minf(ahead, fposmod(o.s - t.s, round) - 20.5)
		var room := maxf(minf(left, ahead), 0.0)
		var want := minf(8.0 if t.stop >= 0.0 else 2.5, sqrt(2.0 * 2.6 * room) * 0.95)
		t.v = move_toward(t.v, want, delta * (2.6 if want > t.v else 9.0))
		if t.stop >= 0.0 and left < 0.06:
			t.v = 0.0
			t.s = t.stop
			t.there = true
		t.s = fposmod(t.s + minf(t.v * delta, room), round)
		_show_tractor(t)


func _show_tractor(t: Dictionary) -> void:
	var p := _at(t.s)
	var way := (_at(t.s + 1.6) - _at(t.s - 1.2)).normalized()
	t.node.position = Vector3(p.x, Docks.TOP, p.y)
	t.node.rotation.y = -way.angle()
	if not t.rear.is_finite():
		t.rear = _at(t.s - 10.8)
	t.rear = p + (t.rear - p).normalized() * 10.8        # the trailer's wheels follow on behind
	t.trailer.position = t.node.position
	t.trailer.rotation.y = -(p - t.rear).angle()
	if t.box >= 0:
		_put_box(t.box, _bed(t))


func _bed(t: Dictionary) -> Transform3D:
	return Transform3D(t.trailer.basis, t.trailer.position) * Transform3D(Basis.IDENTITY, Vector3(-PIN, BED, 0))


# --- the reach stacker ----------------------------------------------------------------

const PILES := [Vector2(-1.0, -4.0), Vector2(14.2, -4.0)]      # the line to Downtown passes close behind them
const ARM := 8.5                          # from the middle of it out to the box
const RAILS := 13.6                       # and from where it stands to the track

func _set_stacker(i: Dictionary) -> void:
	var n: Node3D = game.scenery.nodes[i.id]
	var holder := Node3D.new()
	add_child(holder)
	holder.transform = n.transform
	var s := {"item": i, "node": n, "root": holder, "boom": n.find_child("Boom*", true, false), "arm": n.find_child("Arm*", true, false), "spreader": game._put("spreader", Vector3.ZERO, 0.0, holder),
		"piles": [[], []], "held": null, "held_look": 0, "steps": [], "t": 0.0, "at": Vector2(0, 5.2), "head": -PI / 2.0, "high": 3.6, "from": [], "ask": null, "clicks": 0}
	for k in PILES.size():
		for j in [2, 1][k]:
			_pile(s, k, (i.id + k * 2 + j) % LOOKS)
	stackers[i.id] = s
	_show_stacker(s)


func _a_box(s: Dictionary, which: int) -> MeshInstance3D:
	var m := MeshInstance3D.new()
	m.mesh = _mesh("box%d" % which)
	m.set_meta("look", which)
	s.root.add_child(m)
	return m


func _pile(s: Dictionary, k: int, which: int) -> void:
	var m := _a_box(s, which)
	m.position = Vector3(PILES[k].x, 0.1 + HIGH * s.piles[k].size(), PILES[k].y)
	s.piles[k].append(m)


## Steps: [seconds, where to, which way to face, height of the box's foot, what is done at the end of it].
func _stack(s: Dictionary, delta: float) -> void:
	if not is_instance_valid(s.node):
		return
	if s.steps.is_empty():
		for v in wants:
			var w: Dictionary = wants[v]
			if w.id == s.item.id and w.stage == "wait":
				w.stage = "busy"
				s.ask = w
				_plan_stacker(s, v, w)
				break
	if s.steps.is_empty():
		return
	if s.t == 0.0:
		s.from = [s.at, s.head, s.high]
	s.t += delta
	var step: Array = s.steps[0]
	var k := smoothstep(0.0, 1.0, s.t / step[0])
	s.at = s.from[0].lerp(step[1], k)
	s.head = lerpf(s.from[1], step[2], k)
	s.high = lerpf(s.from[2], step[3], k)
	_show_stacker(s)
	if s.t >= step[0]:
		s.t = 0.0
		s.steps.pop_front()
		_stacked(s, step[4])


func _stacker_hear(s: Dictionary, id: String, db: float) -> void:
	if game.sounds.bank.has(id):
		var p: Vector3 = s.node.global_position + Vector3.UP * 2.0
		game.sounds._play(id, _near(p) - 15.0 + db, randf_range(0.95, 1.05), p)


func _plan_stacker(s: Dictionary, v, w: Dictionary) -> void:
	var on: Vector3 = s.root.to_local(v.body.global_position if v else s.root.to_global(Vector3(0, 0, RAILS)))
	var pile := 0
	if w.out:                                 # the lowest pile, or the newest box goes off by road to make room
		for k in PILES.size():
			if s.piles[k].size() < s.piles[pile].size():
				pile = k
		if s.piles[pile].size() >= 2:
			s.piles[pile].pop_back().queue_free()
	else:
		for k in PILES.size():
			if s.piles[k].size() > s.piles[pile].size() or s.piles[k].size() == s.piles[pile].size() and absf(PILES[k].x - on.x) < absf(PILES[pile].x - on.x):
				pile = k
		if s.piles[pile].is_empty():
			_pile(s, pile, randi() % LOOKS)
	w.pile = pile
	w.v = v
	var wagon := [Vector2(on.x, on.z - ARM), PI / 2.0, on.y + WAGON]
	var level: float = 0.1 + HIGH * (s.piles[pile].size() - (0 if w.out else 1))
	var stack := [Vector2(PILES[pile].x, PILES[pile].y + ARM), -PI / 2.0, level]
	var a: Array = wagon if w.out else stack
	var b: Array = stack if w.out else wagon
	s.steps = _way(s.at, s.head, a, "take") + _way(a[0], a[1], b, "give")
	s.steps.append([2.2, b[0] - Vector2.from_angle(b[1]) * 4.0, b[1], 3.6, ""])
	_stacker_hear(s, "reverse_beep", -4.0)


## Back away, turning to one side as it goes, and then round and up to the other place.
func _way(at: Vector2, head: float, to: Array, what: String) -> Array:
	var out := []
	var back := Vector2.from_angle(to[1])
	out.append([1.4, at, head, 8.4, ""])
	if absf(wrapf(head - to[1], -PI, PI)) > 0.3:
		var mid: Vector2 = (at + to[0]) / 2.0
		mid.y = clampf(mid.y, 3.0, 5.0)
		out.append([2.6, Vector2(mid.x + 2.0, 5.0), (head + to[1]) / 2.0, 8.4, "beep"])
	out.append([2.6, to[0] - back * 2.2, to[1], 8.4, ""])
	out.append([1.5, to[0], to[1], to[2] + 1.0, ""])
	out.append([1.2, to[0], to[1], to[2], what])
	out.append([1.5, to[0], to[1], to[2] + 1.6, "clear" if what == "give" else ""])
	return out


func _stacked(s: Dictionary, what: String) -> void:
	var w = s.ask
	match what:
		"beep":
			_stacker_hear(s, "reverse_beep", -4.0)
		"take":
			_stacker_hear(s, "box_lock", -2.0)
			if w.out:
				if w.v and is_instance_valid(w.v.body):
					s.held = _a_box(s, w.v.load.get("look", 0))
					w.v.load.gone = true
					game.show_load(w.v)
			else:
				s.held = s.piles[w.pile].pop_back()
			_show_stacker(s)
		"give":
			_stacker_hear(s, "box_land", 0.0)
			if s.held:
				if w.out:
					s.held.transform = Transform3D(Basis.IDENTITY, Vector3(PILES[w.pile].x, 0.1 + HIGH * s.piles[w.pile].size(), PILES[w.pile].y))
					s.piles[w.pile].append(s.held)
				else:
					w.look = s.held.get_meta("look")
					if w.v and is_instance_valid(w.v.body):
						dress(w.v, w.look, true)
					s.held.queue_free()
				s.held = null
		"clear":
			w.stage = "done"
		"lift0", "lift1":
			_stacker_hear(s, "box_lock", -2.0)
			s.held = s.piles[int(what.right(1))].pop_back()
			_show_stacker(s)


func _show_stacker(s: Dictionary) -> void:
	var base := Transform3D(Basis(Vector3.UP, -s.head), Vector3(s.at.x, 0.1, s.at.y))
	s.node.transform = s.root.transform * base
	var tip := Vector2(ARM + 3.5, s.high + HIGH + 1.2 - 0.1 - 3.95)       # from where the boom is hung
	s.boom.rotation.z = tip.angle()
	s.arm.position.x = tip.length() - 8.0
	var t := base * Transform3D(Basis(Vector3.UP, PI / 2.0), Vector3(ARM, s.high + HIGH - 0.1, 0))
	s.spreader.transform = t
	if s.held:
		s.held.transform = t * Transform3D(Basis.IDENTITY, Vector3(0, -HIGH, 0))


## Somebody clicked it: if there is nothing else to do, it takes a box from one pile to another.
func show_off(id: int) -> void:
	if not stackers.has(id) or not stackers[id].steps.is_empty():
		return
	var s: Dictionary = stackers[id]
	var from := 0
	var to := 0
	for k in PILES.size():
		if s.piles[k].size() > s.piles[from].size():
			from = k
		if s.piles[k].size() < s.piles[to].size():
			to = k
	if from == to or s.piles[from].is_empty():
		return
	s.ask = {"out": true, "v": null, "pile": to, "stage": "busy", "look": 0}
	var a := [Vector2(PILES[from].x, PILES[from].y + ARM), -PI / 2.0, 0.1 + HIGH * (s.piles[from].size() - 1)]
	var b := [Vector2(PILES[to].x, PILES[to].y + ARM), -PI / 2.0, 0.1 + HIGH * s.piles[to].size()]
	s.steps = _way(s.at, s.head, a, "") + _way(a[0], a[1], b, "give")
	s.steps[0][4] = "beep"
	for q in s.steps:
		if q[1] == a[0] and q[3] == a[2]:
			q[4] = "lift%d" % from
			break
	s.steps.append([2.2, b[0] + Vector2(0, 4.0), b[1], 3.6, ""])
