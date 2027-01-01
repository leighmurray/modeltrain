extends Node3D
## A little railway that belongs to a place and runs by itself, two feet between its rails: round and round, stopping wherever
## there is something to do. What happens at each stop is for whoever made it to say.

const Trackwork = preload("res://scripts/trackwork.gd")
const HALF := 0.345                       # from the middle to either rail
const TOP := 0.22                         # and how high they stand
const RAIL := [Vector2(-0.045, 0.1), Vector2(-0.035, 0.22), Vector2(0.035, 0.22), Vector2(0.045, 0.1)]
const PICK := 1.6                         # how hard it starts and stops

var game
var pts := PackedVector2Array()
var long := 0.0
var level := 0.0
var top_speed := 5.5
var engine: Node3D
var axles: Array = []
var rods: Array = []
var wagons: Array = []                    # { "node", "back" (how far behind the engine), "axles" }
var marks: Array = []                     # [how far round, what is done there, for which wagon], in order
var next := 0
var at := 0.0
var speed := 0.0
var waiting := false                      # at a stop, until it is told to go on
var reached := Callable()                 # called with [what, which] when it has stopped
var run_far := 0.0
var puffed := 0.0
var beat := 0


## Corners given, with a curve at each.
static func rounded(corners: Array, r: float) -> PackedVector2Array:
	var out := PackedVector2Array()
	var n := corners.size()
	for i in n:
		var b: Vector2 = corners[i]
		var a: Vector2 = b + (corners[(i + n - 1) % n] - b).limit_length(r)
		var c: Vector2 = b + (corners[(i + 1) % n] - b).limit_length(r)
		for k in 13:
			var t := k / 12.0
			out.append(a.lerp(b, t).lerp(b.lerp(c, t), t))
	out.append(out[0])
	return out


## Lay track along a path, with all its sleepers, and hang it on a node.
static func lay(g, path: PackedVector2Array, y: PackedFloat32Array, into: Node3D, half := HALF, each := 0.72) -> void:
	var mesh := ArrayMesh.new()
	Trackwork.surface(mesh, [Trackwork.sweep(path, -half, RAIL, y), Trackwork.sweep(path, half, RAIL, y)], g.surf.get_material("Tyre"))
	var m := MeshInstance3D.new()
	m.mesh = mesh
	into.add_child(m)
	var spots: Array[Transform3D] = []
	var carry := 0.0
	for i in path.size() - 1:
		var a := Vector3(path[i].x, y[i], path[i].y)
		var b := Vector3(path[i + 1].x, y[i + 1], path[i + 1].y)
		var l := a.distance_to(b)
		if l < 0.0001:
			continue
		var x := (b - a) / l
		var z := x.cross(Vector3.UP).normalized()
		while carry < l:
			spots.append(Transform3D(Basis(x * 0.55, z.cross(x) * 0.5, z * half * 1.55), a + x * carry + Vector3.UP * 0.12))
			carry += each
		carry -= l
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true                      # as all the others that share this mesh do
	mm.mesh = g.works.sleeper
	mm.instance_count = spots.size()
	for i in spots.size():
		mm.set_instance_transform(i, spots[i])
		mm.set_instance_color(i, Color(1, 0.97, 0.93) * randf_range(0.7, 1.1))
	var ties := MultiMeshInstance3D.new()
	ties.multimesh = mm
	into.add_child(ties)


func setup(g, path: PackedVector2Array, y: float, loco: String, stock: String, n: int, gap: float, first: float) -> void:
	game = g
	pts = path
	level = y
	long = 0.0
	var flat := PackedFloat32Array()
	for i in pts.size():
		flat.append(y)
		if i:
			long += pts[i].distance_to(pts[i - 1])
	lay(g, pts, flat, self)
	engine = g._put(loco, Vector3.ZERO, 0.0, self)
	g._put("railwayman", Vector3(-1.45, 0.66, 0.1), 0.0, engine)
	axles = engine.find_children("Axle*", "MeshInstance3D", true, false)
	rods = engine.find_children("Rod*", "MeshInstance3D", true, false)
	for k in n:
		var w: Node3D = g._put(stock, Vector3.ZERO, 0.0, self)
		wagons.append({"node": w, "back": first + k * gap, "axles": w.find_children("Axle*", "MeshInstance3D", true, false)})
	_place()


## Where it is so far round, and which way it is going there.
func spot(d: float) -> Array:
	d = fposmod(d, long)
	for i in pts.size() - 1:
		var l := pts[i].distance_to(pts[i + 1])
		if d <= l and l > 0.0001:
			return [pts[i].lerp(pts[i + 1], d / l), (pts[i + 1] - pts[i]) / l]
		d -= l
	return [pts[0], (pts[1] - pts[0]).normalized()]


## How far round the place nearest to this is.
func along(p: Vector2) -> float:
	var best := INF
	var out := 0.0
	var gone := 0.0
	for i in pts.size() - 1:
		var q := Geometry2D.get_closest_point_to_segment(p, pts[i], pts[i + 1])
		if q.distance_to(p) < best:
			best = q.distance_to(p)
			out = gone + pts[i].distance_to(q)
		gone += pts[i].distance_to(pts[i + 1])
	return out


func _place() -> void:
	_stand(engine, at, 0.79)
	for w in wagons:
		_stand(w.node, at - w.back, 0.42)


func _stand(n: Node3D, d: float, half: float) -> void:
	var a: Vector2 = spot(d + half)[0]
	var b: Vector2 = spot(d - half)[0]
	n.position = Vector3((a.x + b.x) / 2.0, level + TOP, (a.y + b.y) / 2.0)
	n.rotation.y = -(a - b).angle()


func go_on() -> void:
	waiting = false
	next = (next + 1) % marks.size()


func run(delta: float) -> void:
	if waiting or marks.is_empty():
		return
	var gap := fposmod(marks[next][0] - at, long)
	speed = minf(minf(speed + PICK * delta, top_speed), sqrt(2.0 * PICK * gap) + 0.06)
	var d := minf(speed * delta, gap)
	at = fposmod(at + d, long)
	run_far += d
	if gap - d < 0.02:
		speed = 0.0
		waiting = true
		reached.call(marks[next][1], marks[next][2])
	_place()
	var turn := -run_far / 0.3
	for x in axles:
		x.rotation.z = turn
	for x in rods:
		x.position = Vector3(cos(turn) * 0.12, 0.3 + sin(turn) * 0.12, 0)
	for w in wagons:
		for x in w.axles:
			x.rotation.z = -run_far / 0.2
	puffed += d
	if puffed > 1.3:
		puffed = 0.0
		beat += 1
		var p := engine.to_global(Vector3(1.5, 3.0, 0))
		var hard := clampf((top_speed * 1.3 - speed) / top_speed, 0.3, 1.0)
		game.plume.puff(p, Vector3(randf_range(-0.3, 0.3), 5.0 + 4.0 * hard, randf_range(-0.3, 0.3)), 1.5, 0.22, 0.75, 0.2, 0.5 * hard + 0.15, 1.0)
		var near: float = game.near(p)
		if near > -11.0:
			game.sounds._play("chuff_mid_%d" % (beat % 4), near - 17.0 + 5.0 * hard, 1.55, p)
