extends Node3D
## People in the gardens: they stand and watch something for a while, and then stroll along the paths to something else.

const Fair = preload("res://scripts/fair.gd")
const LOOKS := ["figure1", "figure2", "figure0", "pupil0", "pupil1"]
const EACH := [26, 26, 14, 15, 15]

var game
var known := -1                          # how many things there were when the places to stand were last looked for
var spots: Array = []                    # [where, what it is that they look at]
var folk: Array = []
var draw: Array = []
var net: AStar2D                         # the paths


func setup(g) -> void:
	game = g


func reset() -> void:
	known = -1
	folk.clear()
	spots.clear()
	for m in draw:
		m.queue_free()
	draw.clear()


func _pave() -> void:
	net = AStar2D.new()
	var lines := []
	for q in Fair.paths():
		var mine := []
		var pts: Array = q[1]
		for i in pts.size() - 1:
			var n := maxi(1, ceili(pts[i].distance_to(pts[i + 1]) / 2.0))
			for k in n + (1 if i == pts.size() - 2 else 0):
				var id := net.get_point_count()
				net.add_point(id, pts[i].lerp(pts[i + 1], float(k) / n))
				if not mine.is_empty():
					net.connect_points(mine[-1], id)
				mine.append(id)
		lines.append(mine)
	for a in lines.size():                   # where one path comes to another
		for b in a:
			for i in lines[a]:
				for j in lines[b]:
					if net.get_point_position(i).distance_to(net.get_point_position(j)) < 1.9:
						net.connect_points(i, j)


func _find() -> void:
	if net == null:
		_pave()
	known = game.scenery.items.size()
	spots.clear()
	for q in Fair.RIDES:
		for i in game.scenery.of(q[0]):
			if game.land.table_at(Vector2(i.x, i.z)) != Fair.PLACE:
				continue
			var box: Array = game.scenery.KINDS[i.kind].box
			for k in 7:
				var p := Vector2(box[0] * (k - 3) / 3.2, box[2] + 1.1 + 0.55 * (k % 3))
				var at := Vector2(i.x, i.z) + p.rotated(-i.turn)
				# only what they can walk straight to from a path
				var on: Vector2 = net.get_point_position(net.get_closest_point(at))
				var clear: bool = at.distance_to(on) < 14.0 and Fair.off_lake(at) > 1.2
				for s in 9:
					var id: int = game.scenery.under(on.lerp(at, s / 8.0), 0.3)
					clear = clear and (id < 0 or game.scenery.KINDS[game.scenery.items[id].kind].box[0] < 1.0)
				if clear:
					spots.append([at, Vector2(i.x, i.z)])


func run(delta: float) -> void:
	if not Fair.PLACE in game.land.boards:
		if not folk.is_empty():
			reset()
		return
	if known != game.scenery.items.size():
		_find()
	if spots.is_empty():
		return
	if draw.is_empty():
		_gather()
	var k := 0
	for m in draw:
		for j in m.multimesh.instance_count:
			_stroll(folk[k], delta)
			var p: Dictionary = folk[k]
			var y: float = game.land.at(p.at.x, p.at.y) + (0.045 * absf(sin(p.step)) if p.going else 0.0)
			m.multimesh.set_instance_transform(j, Transform3D(Basis(Vector3.UP, -p.face) * Basis(Vector3.RIGHT, 0.05 * sin(p.step) if p.going else 0.0), Vector3(p.at.x, y, p.at.y)))
			k += 1


func _gather() -> void:
	for l in LOOKS.size():
		var n := MultiMeshInstance3D.new()
		n.multimesh = MultiMesh.new()
		n.multimesh.transform_format = MultiMesh.TRANSFORM_3D
		n.multimesh.mesh = game._mesh_of(LOOKS[l])
		n.multimesh.instance_count = EACH[l]
		n.custom_aabb = AABB(Vector3(-366, -2, -61), Vector3(244, 12, 127))
		add_child(n)
		draw.append(n)
		for j in EACH[l]:
			var s: Array = spots.pick_random()
			folk.append({"at": s[0] + Vector2(randf_range(-0.4, 0.4), randf_range(-0.3, 0.3)), "to": [], "see": s[1], "face": randf() * TAU, "step": randf() * 6.0, "wait": randf_range(1.0, 25.0), "going": false, "pace": randf_range(1.0, 1.5) * (1.25 if l > 2 else 1.0)})


func _stroll(p: Dictionary, delta: float) -> void:
	if p.to.is_empty():
		p.going = false
		p.wait -= delta
		p.face = lerp_angle(p.face, (p.see - p.at).angle() + 0.25 * sin(p.wait * 0.7), minf(1.0, delta * 3.0))
		if p.wait < 0.0:                    # along the middle to somewhere else
			var s: Array = spots.pick_random()
			var off := Vector2(randf_range(-1.0, 1.0), randf_range(-1.0, 1.0))
			p.to = []
			for q in net.get_point_path(net.get_closest_point(p.at), net.get_closest_point(s[0])):
				p.to.append(q + off)
			p.to.append(s[0] + Vector2(randf_range(-0.4, 0.4), randf_range(-0.3, 0.3)))
			p.see = s[1]
			p.wait = randf_range(8.0, 30.0)
		return
	p.going = true
	var go: Vector2 = p.to[0] - p.at
	if go.length() < 0.2:
		p.to.pop_front()
		return
	p.face = lerp_angle(p.face, go.angle(), minf(1.0, delta * 6.0))
	p.at += go.normalized() * minf(go.length(), p.pace * delta)
	p.step += delta * p.pace * 6.0
