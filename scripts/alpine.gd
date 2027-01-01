extends Node3D
## Life on the mountain: the stream falling down the cliff, cable cars between any two of their stations,
## and snow that comes down on the ledge where the line shows itself between the two tunnels. It never falls
## with a train near. What has fallen blocks the line until a snowplough has been through, or the gang has
## dug it out.

const Mountain = preload("res://scripts/mountain.gd")
const Scenery = preload("res://scripts/scenery.gd")
const SIDE := 1.06            # from the middle of a cable car station to either of its ropes
const HANG := 3.2             # from the rope to the floor of a car
const TRIP := 34.0            # seconds from one end to the other
const STAND := 11.0
const DIG := 150.0            # how long the gang takes
const LATER := 300.0          # they hold off so long if there is a plough on call
const LEDGE := Vector2(264.5, -117.8)
const FALL := [Vector2(262, -147), Vector2(256, -142), Vector2(250, -137), Vector2(244, -132), Vector2(239, -128), Vector2(235, -125)]

var game
var known := []
var lines: Array = []         # { "a", "b" (where each pair of ropes ends), "cars", "node" }
var stream: MeshInstance3D
var pool := Vector3.ZERO
var clock := 0.0
var look := 0.0
var due := 120.0              # seconds of winter until the next slip
var slide := -1.0             # since the snow began to come down, or -1
var heap := {}                # what lies on the line: { "edge", "along", "at", "node", "time", "men", "gone" }
var track := []               # where the line crosses under the slope, [] if it does not


func setup(g) -> void:
	game = g


func reset() -> void:
	known = []
	slide = -1.0
	due = 120.0
	_clear()


func alps() -> bool:
	var d: Array = game.land.deep.get(Mountain.PLACE, [])
	return d.size() > 2 and Mountain.PLACE in game.land.boards


func run(delta: float) -> void:
	clock += delta
	look -= delta
	if look < 0.0:
		look = 1.0
		_look()
	for l in lines:
		_ride(l)
	if stream and randf() < delta * 5.0 and game.weather.snow < 0.5:       # spray where it lands
		game.plume.puff(pool + Vector3(randf_range(-0.8, 0.8), 0.2, randf_range(-0.8, 0.8)), Vector3(randf_range(-0.6, 0.6), randf_range(0.5, 1.4), randf_range(-0.2, 0.8)), 1.6, 0.35, 0.9, 0.0, 0.35, 0.0)
	_snow(delta)


func _look() -> void:
	var now := [alps(), game.land.hush]
	for i in game.scenery.of("cable_station"):
		now.append([i.id, i.x, i.z, i.turn])
	now.append(game.plan.edges.size())
	if now == known or game.land.hush:
		return
	known = now
	for l in lines:
		l.node.queue_free()
	lines.clear()
	var all: Array = game.scenery.of("cable_station")
	for k in range(0, all.size() - 1, 2):
		_string(all[k], all[k + 1])
	if stream:
		stream.queue_free()
		stream = null
	track = []
	if alps():
		_pour()
		track = game.plan.nearest(LEDGE, 3.0, 1 << 30, -1, 16.0, 4.0)
	if not heap.is_empty() and track.is_empty():
		_clear()


# --- the stream --------------------------------------------------------------

func _pour() -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rows := []
	var long := 0.0
	var before := Vector3.ZERO
	var n := 60
	for i in n + 1:
		var f := float(i) / n * (FALL.size() - 1)
		var k := mini(int(f), FALL.size() - 2)
		var p: Vector2 = FALL[k].lerp(FALL[k + 1], f - k)
		var way: Vector2 = (FALL[k + 1] - FALL[k]).normalized().orthogonal()
		var y := INF
		var row := []
		for s in [-1.0, 1.0]:
			var q: Vector2 = p + way * s * (0.9 + 0.5 * float(i) / n)
			row.append(Vector3(q.x, game.land.at(q.x, q.y), q.y))
		y = maxf(maxf(row[0].y, row[1].y), game.land.at(p.x, p.y)) + 0.22
		y = maxf(y, game.land.water(Mountain.PLACE) + 0.05)
		for s in 2:
			row[s].y = y
		if i > 0:
			long += before.distance_to(row[0])
		before = row[0]
		rows.append([row[0], row[1], long])
	for i in n:
		for c in [[0, 0], [1, 0], [0, 1], [1, 0], [1, 1], [0, 1]]:
			var r: Array = rows[i + c[0]]
			st.set_uv(Vector2(c[1], r[2]))
			st.set_normal(Vector3(-0.3, 0.6, 0.7).normalized())
			st.add_vertex(r[c[1]])
	stream = MeshInstance3D.new()
	stream.mesh = st.commit()
	stream.material_override = material(game)
	stream.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(stream)
	pool = (rows[-1][0] + rows[-1][1]) / 2.0


static func material(g) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = preload("res://shaders/waterfall.gdshader")
	m.set_shader_parameter("noise_map", g.surf.noise)
	return m


# --- cable cars ----------------------------------------------------------------

func _string(a: Dictionary, b: Dictionary) -> void:
	var node := Node3D.new()
	add_child(node)
	var l := {"node": node, "ropes": [], "cars": []}
	for s in [-1.0, 1.0]:
		var ends := _ends(game, a, b, s)
		l.ropes.append(ends)
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		var side: Vector3 = (ends[1] - ends[0]).cross(Vector3.UP).normalized() * 0.035
		for i in 24:
			var p := _on(ends, i / 24.0)
			var q := _on(ends, (i + 1) / 24.0)
			for o in [[side, Vector3.UP * 0.05], [Vector3.UP * 0.05, -side], [-side, side]]:
				st.set_normal(Vector3.UP)
				for v in [p + o[0], p + o[1], q + o[1], p + o[0], q + o[1], q + o[0]]:
					st.add_vertex(v)
		var m := MeshInstance3D.new()
		m.mesh = st.commit()
		m.material_override = game.surf.get_material("Iron")
		node.add_child(m)
		var car: Node3D = game._put("cable_car", ends[0], 0.0, node)
		car.rotation.y = -atan2(ends[1].z - ends[0].z, ends[1].x - ends[0].x)
		l.cars.append(car)
	lines.append(l)


## Where one of the two ropes begins and ends.
static func _ends(g, a: Dictionary, b: Dictionary, s: float) -> Array:
	return [g.scenery.place(a) * Vector3(2.6, 4.12, SIDE * s), g.scenery.place(b) * Vector3(2.6, 4.12, -SIDE * s)]


## How far the cars clear the land, at the tightest place on the whole ride.
static func clearance(g, a: Dictionary, b: Dictionary) -> float:
	var least := INF
	for s in [-1.0, 1.0]:
		var ends := _ends(g, a, b, s)
		var way := Vector2(ends[1].x - ends[0].x, ends[1].z - ends[0].z).normalized()
		for k in 201:
			var p := _on(ends, lerpf(0.015, 0.985, k / 200.0))
			for off in [Vector2.ZERO, way, -way, way.orthogonal() * 0.75, -way.orthogonal() * 0.75]:
				least = minf(least, p.y - HANG - g.land.at(p.x + off.x, p.z + off.y))
	return least


## Cut the edge of the cliff back, where the cars come up over it.
static func clear_ropes(g) -> void:
	var all: Array = g.scenery.of("cable_station")
	var land = g.land
	for n in range(0, all.size() - 1, 2):
		if clearance(g, all[n], all[n + 1]) > 0.45:
			continue
		for s in [-1.0, 1.0]:
			var ends := _ends(g, all[n], all[n + 1], s)
			for k in 161:
				var p := _on(ends, k / 160.0)
				var c: Rect2i = land._cells(Vector2(p.x, p.z), 4.2)
				for j in range(c.position.y, c.end.y):
					for i in range(c.position.x, c.end.x):
						var far := Vector2(land.X0 + i * land.STEP, land.Z0 + j * land.STEP).distance_to(Vector2(p.x, p.z))
						var most := p.y - HANG - 0.75 + maxf(0.0, far - 2.2) * 1.5
						var at: int = j * land.W + i
						if far < 4.2 and land.base[at] > most:
							land.base[at] = most
							land._settle(at)
	land.push()
	land.solidify()


## A rope sags a little, and more in the middle.
static func _on(ends: Array, t: float) -> Vector3:
	return ends[0].lerp(ends[1], t) + Vector3.DOWN * ends[0].distance_to(ends[1]) * 0.035 * 4.0 * t * (1.0 - t)


## The two cars balance one another, so that one comes down as the other goes up.
func _ride(l: Dictionary) -> void:
	var t := fposmod(clock, 2.0 * (TRIP + STAND))
	var up := smoothstep(0.0, TRIP, t) if t < TRIP + STAND else 1.0 - smoothstep(0.0, TRIP, t - TRIP - STAND)
	for s in 2:
		var at: float = lerpf(0.015, 0.985, up if s == 0 else 1.0 - up)
		var car: Node3D = l.cars[s]
		car.position = _on(l.ropes[s], at)
		car.rotation.z = 0.035 * sin(clock * 1.1 + s * 2.0) * smoothstep(0.0, 0.1, at) * smoothstep(1.0, 0.9, at)


# --- avalanches ------------------------------------------------------------------

func _train_near() -> bool:
	if track.is_empty():
		return true
	var at := Vector3(track[3].x, game.plan.up(track[1], track[2]), track[3].y)
	for t in game.railway.trains:
		for k in 7:
			if t.place(t.length * k / 6.0).distance_to(at) < 75.0:
				return true
	return game.railway.is_wrecked()


## Bring the snow down, if that is safe. True if it came.
func slip() -> bool:
	if slide >= 0.0 or not heap.is_empty() or _train_near():
		return false
	slide = 0.0
	var p := Vector3(track[3].x, 26.0, track[3].y)
	game.sounds._play("thunder", game.near(p) - 10.0, 0.62, p)
	return true


func _snow(delta: float) -> void:
	if game.weather.snow > 0.55 and game.weather.season == 3:
		due -= delta
		if due < 0.0:
			due = randf_range(240.0, 480.0) if slip() else 12.0
	if slide >= 0.0:
		slide += delta
		_tumble()
		if slide > 2.6 and heap.is_empty():
			_pile()
		if slide > 5.0:
			slide = -1.0
	if heap.is_empty():
		return
	heap.time += delta
	var full := smoothstep(0.0, 1.4, heap.time)
	if heap.gone < 0.0:
		for v in game.railway.vehicles:
			if v.train != null and not v.wrecked:
				_meet(v)
				if heap.is_empty():
					return
		if heap.time < DIG * 0.3 and heap.get("held", 0.0) < LATER and game.engines.any(func(e): return e.duty == "plough" and e.crew):
			heap.held = heap.get("held", 0.0) + delta
			heap.time = minf(heap.time, DIG * 0.25)
		if heap.time > DIG * 0.35:                  # the gang climbs up to it with shovels
			_dig(delta)
		if heap.time > DIG:
			heap.gone = 0.0
			game.say("The gang has dug the mountain line clear")
	else:
		heap.gone += delta
		full = 1.0 - smoothstep(0.0, 1.0, heap.gone)
		if heap.gone > 1.0:
			_clear()
			return
	var left: float = full * (1.0 - 0.55 * smoothstep(DIG * 0.35, DIG, heap.time))
	heap.node.scale = Vector3(1.0, maxf(left * 1.35, 0.02), lerpf(0.6, 1.0, full))


## Powder and blocks coming down the face.
func _tumble() -> void:
	var foot := Vector2(track[3].x, track[3].y)
	var front := smoothstep(0.0, 2.9, slide)
	for k in 7:
		var f := clampf(front - randf() * 0.45, 0.0, 1.0)
		var p: Vector2 = Vector2(266, -140).lerp(foot, f) + Vector2(randf_range(-1, 1) * lerpf(2.0, 7.0, f), 0)
		var y: float = game.land.at(p.x, p.y) if f < 0.96 else game.plan.up(track[1], track[2])
		game.plume.puff(Vector3(p.x, y + randf_range(0.3, 2.2), p.y), Vector3(randf_range(-2, 2), randf_range(-3, 2), randf_range(4, 12) * (1.0 - front * 0.6)), 2.6, 1.2, 1.7, 0.0, 0.9, 0.0)


func _pile() -> void:
	var node: Node3D = game._put("snow_slip", Vector3(track[3].x, game.plan.up(track[1], track[2]) + 0.1, track[3].y), -game.plan.heading(track[1], track[2]).angle(), self)
	heap = {"edge": track[1], "along": track[2], "at": node.position, "node": node, "time": 0.0, "men": [], "gone": -1.0}
	game.say("Snow has come down on the mountain line. A plough will clear it")


func _clear() -> void:
	if heap.is_empty():
		return
	heap.node.queue_free()
	for m in heap.men:
		m.node.queue_free()
	heap = {}


## Can this train go through it? Only with its plough in front.
static func ploughs(t, front: bool) -> bool:
	var v = t.cars[0] if front else t.cars[-1]
	return v.kind == "snowplough" and (v.face > 0) == front


## A train that gets as far as the snow.
func _meet(v) -> void:
	var t = v.train
	if absf(t.speed) < 0.05 or not v in [t.cars[0], t.cars[-1]]:
		return
	var front: bool = t.speed > 0.0
	if v != (t.cars[0] if front else t.cars[-1]):
		return
	var nose: Vector3 = t.place(0.0 if front else t.length)
	var far := nose.distance_to(heap.at)
	if far > 9.5:
		return
	if ploughs(t, front):
		for k in 9:
			game.plume.puff(nose + Vector3(randf_range(-2, 2), randf_range(0.6, 2.6), randf_range(-2, 2)), Vector3(randf_range(-4, 4), randf_range(3, 8), randf_range(2, 9)), 1.8, 0.9, 1.5, 0.0, 0.9, 0.0)
		if far < 3.5:
			heap.gone = 0.0
			game.say("The plough is through")
		return
	if (nose - heap.at).dot(t.place(t.length * 0.5) - heap.at) > 0.0 and far < 8.0:      # running into it, not away from it
		t.speed = move_toward(t.speed * 0.6, 0.0, 0.4)


func _dig(_delta: float) -> void:
	var way: Vector2 = game.plan.heading(heap.edge, heap.along)
	if heap.men.is_empty():
		for k in 4:
			var n := Node3D.new()
			add_child(n)
			game._put("railwayman", Vector3.ZERO, 0.0, n)
			var arm: Node3D = game._put("arm", Vector3(0, 1.42, 0.2), 0.0, n)
			game._put("shovel", Vector3(0, -0.56, 0), 0.0, arm)
			heap.men.append({"node": n, "arm": arm, "beat": k * 1.3, "end": -1.0 if k < 2 else 1.0, "off": -0.9 if k % 2 else 0.9})
	for m in heap.men:
		var in_by: float = lerpf(8.6, 4.5, smoothstep(DIG * 0.35, DIG, heap.time))
		var q: Vector2 = Vector2(heap.at.x, heap.at.z) + way * in_by * m.end + way.orthogonal() * m.off
		var beat: float = clock * 3.2 + m.beat
		m.node.position = Vector3(q.x, heap.at.y + game.plan.rail_top, q.y)
		m.node.rotation = Vector3(0, -(way * -m.end).angle(), -0.25 * (0.6 + 0.4 * sin(beat)))
		m.arm.rotation.z = 0.75 + 0.55 * sin(beat)
