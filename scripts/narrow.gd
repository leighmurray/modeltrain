extends Node3D
## A little railway that belongs to a place and runs by itself: round and round, up hill and down if need be, stopping wherever
## there is something to do. What happens at each stop is for whoever made it to say.

const Trackwork = preload("res://scripts/trackwork.gd")
const HALF := 0.345                       # from the middle to either rail, where they are two feet apart
const TOP := 0.22                         # and how high they stand
const RAIL := [Vector2(-0.045, 0.1), Vector2(-0.035, 0.22), Vector2(0.035, 0.22), Vector2(0.045, 0.1)]
const PICK := 1.6                         # how hard it starts and stops

var game
var pts := PackedVector2Array()
var long := 0.0
var level := 0.0                          # of the track, or how high it is at each of `pts`
var ups := PackedFloat32Array()
var from := PackedFloat32Array()          # how far round each of `pts` is
var apart := [0.79, 0.42]                 # from the middle of the engine, and of a wagon, to the wheels or trucks it rides on
var wheel := [0.3, 0.2]
var trucks: Array = []                    # [truck, whose, how far from the middle of the engine]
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
var every := 1.3                          # how far between puffs, and where they come from
var chimney := Vector3(1.5, 3.0, 0)
var beat := 0


## Corners given, with a curve at each.
static func rounded(corners: Array, r: float) -> PackedVector2Array:
	var out := PackedVector2Array()
	var n := corners.size()
	for i in n:
		var b: Vector2 = corners[i]
		var back: Vector2 = corners[(i + n - 1) % n] - b       # no more than half way to the next, or the curves run past each other
		var on: Vector2 = corners[(i + 1) % n] - b
		var a: Vector2 = b + back.limit_length(minf(r, back.length() / 2.0))
		var c: Vector2 = b + on.limit_length(minf(r, on.length() / 2.0))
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


## Timber under the track wherever the ground falls away from it: legs, braces and beams.
static func trestle(g, path: PackedVector2Array, y: PackedFloat32Array, into: Node3D, half: float) -> void:
	var spots: Array[Transform3D] = []
	var beam := func(a: Vector3, b: Vector3, w: float, h: float) -> void:
		var x := (b - a).normalized()
		var z := x.cross(Vector3.UP if absf(x.y) < 0.95 else Vector3.RIGHT).normalized()
		spots.append(Transform3D(Basis(x * a.distance_to(b), z.cross(x) * h, z * w), (a + b) / 2.0))
	var gone := 0.0
	var was := Vector3.INF
	for i in path.size() - 1:
		gone += path[i].distance_to(path[i + 1])
		if gone < 2.7:
			continue
		gone = 0.0
		var at := Vector3(path[i].x, y[i], path[i].y)
		var foot: float = g.land.at(at.x, at.z)
		if at.y - foot < 0.9:
			was = Vector3.INF
			continue
		var on := (path[i + 1] - path[i]).normalized()
		var side := Vector3(-on.y, 0, on.x)
		for s in [-1.0, 1.0]:
			for k in [[0.55, 0.0], [1.1, 0.2]]:        # an upright leg and a leaning one
				var top: Vector3 = at + side * s * half * k[0] * 1.5 + Vector3.DOWN * 0.42
				var low: Vector3 = top + side * s * k[1] * (top.y - foot)
				low.y = g.land.at(low.x, low.z) - 0.4
				beam.call(low, top, 0.24, 0.24)
			if was != Vector3.INF:
				beam.call(was + side * s * half + Vector3.DOWN * 0.16, at + side * s * half + Vector3.DOWN * 0.16, 0.24, 0.3)
		beam.call(at - side * half * 2.0 + Vector3.DOWN * 0.42, at + side * half * 2.0 + Vector3.DOWN * 0.42, 0.28, 0.26)
		var h := at.y - foot
		var step := minf(h, 4.5)
		for k in int(h / step):                        # crossed braces, one pair above another
			var a := 0.5 + k * step
			var b := minf(a + step, h)
			for s in [-1.0, 1.0]:
				beam.call(at + side * s * half * (1.5 + 0.35 * a) + Vector3.DOWN * a, at - side * s * half * (1.5 + 0.35 * b) + Vector3.DOWN * b, 0.1, 0.16)
		was = at
	if spots.is_empty():
		return
	var box := BoxMesh.new()
	box.material = g.surf.get_material("Sleeper")
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = box
	mm.instance_count = spots.size()
	for i in spots.size():
		mm.set_instance_transform(i, spots[i])
	var m := MultiMeshInstance3D.new()
	m.multimesh = mm
	into.add_child(m)


## `more` may have: ups, half, apart, wheel, driver (where he stands, or null).
func setup(g, path: PackedVector2Array, y: float, loco: String, stock: String, n: int, gap: float, first: float, more := {}) -> void:
	game = g
	pts = path
	level = y
	long = 0.0
	apart = more.get("apart", apart)
	wheel = more.get("wheel", wheel)
	ups = more.get("ups", PackedFloat32Array())
	var half: float = more.get("half", HALF)
	if ups.is_empty():
		ups.resize(pts.size())
		ups.fill(y)
	from.clear()
	for i in pts.size():
		if i:
			long += pts[i].distance_to(pts[i - 1])
		from.append(long)
	lay(g, pts, ups, self, half)
	if more.has("ups"):
		trestle(g, pts, ups, self, half)
	engine = g._put(loco, Vector3.ZERO, 0.0, self)
	g._put("railwayman", more.get("driver", Vector3(-1.45, 0.66, 0.1)), 0.0, engine)
	axles = engine.find_children("Axle*", "MeshInstance3D", true, false)
	_find_trucks(engine, 0.0)
	rods = engine.find_children("Rod*", "MeshInstance3D", true, false)
	for k in n:
		var w: Node3D = g._put(stock, Vector3.ZERO, 0.0, self)
		_find_trucks(w, first + k * gap)
		wagons.append({"node": w, "back": first + k * gap, "axles": w.find_children("Axle*", "MeshInstance3D", true, false)})
	_place()


func _find_trucks(n: Node3D, back: float) -> void:
	for t in n.find_children("Truck*", "MeshInstance3D", true, false):
		if not "Axle" in t.name:
			trucks.append([t, n, t.position.x - back])


## Where it is so far round, which way it is going there, and how high it is.
func spot(d: float) -> Array:
	d = fposmod(d, long)
	var i := clampi(from.bsearch(d) - 1, 0, pts.size() - 2)
	while i < pts.size() - 2 and from[i + 1] <= from[i]:
		i += 1
	var l := maxf(from[i + 1] - from[i], 0.0001)
	var f := clampf((d - from[i]) / l, 0.0, 1.0)
	return [pts[i].lerp(pts[i + 1], f), (pts[i + 1] - pts[i]) / l, lerpf(ups[i], ups[i + 1], f)]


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
	_stand(engine, at, apart[0])
	for w in wagons:
		_stand(w.node, at - w.back, apart[1])
	for t in trucks:
		t[0].rotation.y = angle_difference(t[1].rotation.y, -(spot(at + t[2])[1] as Vector2).angle())


func _stand(n: Node3D, d: float, half: float) -> void:
	var q := spot(d + half)
	var r := spot(d - half)
	var a: Vector2 = q[0]
	var b: Vector2 = r[0]
	n.position = Vector3((a.x + b.x) / 2.0, (q[2] + r[2]) / 2.0 + TOP, (a.y + b.y) / 2.0)
	n.rotation = Vector3(0.0, -(a - b).angle(), atan2(q[2] - r[2], a.distance_to(b)))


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
	var turn: float = -run_far / wheel[0]
	for x in axles:
		x.rotation.z = turn
	for x in rods:
		x.position = Vector3(cos(turn) * 0.12, 0.3 + sin(turn) * 0.12, 0)
	for w in wagons:
		for x in w.axles:
			x.rotation.z = -run_far / wheel[1]
	puffed += d
	if puffed > every:
		puffed = 0.0
		beat += 1
		var p := engine.to_global(chimney)
		var hard := clampf((top_speed * 1.3 - speed) / top_speed, 0.3, 1.0)
		game.plume.puff(p, Vector3(randf_range(-0.3, 0.3), 5.0 + 4.0 * hard, randf_range(-0.3, 0.3)), 1.5, 0.22, 0.75, 0.2, 0.5 * hard + 0.15, 1.0)
		var near: float = game.near(p)
		if near > -11.0:
			game.sounds._play("chuff_mid_%d" % (beat % 4), near - 17.0 + 5.0 * hard, 1.55, p)
