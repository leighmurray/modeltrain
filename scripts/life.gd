extends Node3D
## The small things that keep going by themselves: people getting on and off, traffic in the
## lane, crossing gates, signals, grazing animals, and the time of day.

const HOUR := 24.0            # seconds in a game hour by day; nights pass at double speed

var game
var walkers: Array = []       # [figure, from, to, seconds so far, seconds in all, getting on a train?]
var traffic: Array = []       # { node, k (place along the lane), way, wait, speed }
var grazers := {}             # item -> [target, rest]
var hour := 9.0
var ticking := false


func setup(g) -> void:
	game = g


func reset() -> void:
	for w in walkers:
		w[0].queue_free()
	walkers.clear()
	for t in traffic:
		t.node.queue_free()
	traffic.clear()
	grazers.clear()
	if game.scenery.road.size() > 60:
		for row in [["car", "27405e", 30.0, 1.0], ["lorry", "3a4f2f", 170.0, -1.0], ["car", "5c1f1c", 110.0, 1.0]]:
			var n: Node3D = game._put(row[0], Vector3.ZERO, 0.0, self, {"Paint": row[1]})
			traffic.append({"node": n, "k": row[2], "way": row[3], "wait": 0.0, "speed": 0.0, "top": randf_range(6.0, 8.0)})


func clock_text() -> String:
	if not ticking:
		return "Evening" if game.evening_on else "Daytime"
	return "%02d:%02d" % [int(hour), int(fmod(hour, 1.0) * 60.0)]


## How dark it is at this hour, 0 to 1.
func dusk() -> float:
	return 1.0 - smoothstep(5.2, 7.4, hour) * (1.0 - smoothstep(18.2, 20.6, hour))


func run(delta: float) -> void:
	if ticking:
		hour = fmod(hour + delta / HOUR * (2.0 if hour > 21.0 or hour < 5.0 else 1.0), 24.0)
	_walk(delta)
	_gates(delta)
	_drive(delta)
	_signals(delta)
	_graze(delta)


# --- people ---------------------------------------------------------------

func _send(from: Vector3, to: Vector3, boarding := false) -> void:
	var f: Node3D = game._put("figure%d" % randi_range(1, 3), from, 0.0, self)
	walkers.append([f, from, to, 0.0, maxf(from.distance_to(to) / 3.4, 0.4), boarding])


func board(from: Vector3, door: Vector3) -> void:
	_send(from, Vector3(door.x, from.y, door.z).lerp(from, 0.08), true)


func alight(s: Dictionary, door: Vector3) -> void:
	var back := Vector2(randf_range(-8, 8), -4.1).rotated(-s.turn)
	_send(Vector3(door.x, 1.75, door.z), Vector3(s.x + back.x, 1.75, s.z + back.y))


func _walk(delta: float) -> void:
	for w in walkers:
		w[3] += delta
		var k: float = clampf(w[3] / w[4], 0.0, 1.0)
		var go: Vector3 = w[2] - w[1]
		w[0].position = w[1].lerp(w[2], k) + Vector3.UP * absf(sin(w[3] * 9.0)) * 0.05
		w[0].rotation.y = atan2(-go.z, go.x)
		if k >= 1.0:
			w[0].queue_free()
	walkers = walkers.filter(func(w): return w[3] < w[4])


# --- the lane -------------------------------------------------------------

func _gates(delta: float) -> void:
	for c in game.scenery.crossings:
		var coming := false
		for t in game.railway.trains:
			var reach := 34.0 if t.speed != 0.0 else 5.0
			var pts: PackedVector2Array = [t.behind(0.0), t.behind(t.length * 0.5), t.behind(t.length)]
			for p in pts:
				if p.distance_to(c.at) < reach:
					coming = true
		var on_it := traffic.any(func(t): return absf(t.k - c.k) < 4.0)
		c.shut = move_toward(c.shut, 1.0 if coming and not on_it else 0.0, delta * 0.7)
		c.coming = coming
		for g in c.gates:
			g[0].rotation.y = lerp_angle(g[2], g[1], smoothstep(0.0, 1.0, c.shut))


func _drive(delta: float) -> void:
	var road: PackedVector2Array = game.scenery.road
	if road.size() < 10:
		return
	for t in traffic:
		if t.wait > 0.0:
			t.wait -= delta
			t.node.visible = t.k > 4.0
			continue
		var top: float = t.top
		for c in game.scenery.crossings:   # stop short of the gates
			var ahead: float = (c.k - t.k) * t.way
			if ahead > 3.0 and ahead < 22.0 and (c.shut > 0.02 or c.get("coming", false)):
				top = minf(top, sqrt(maxf(0.0, (ahead - 7.5) * 5.0)))
		for o in traffic:
			if o != t and o.way == t.way and o.node.visible:
				var ahead: float = (o.k - t.k) * t.way
				if ahead > 0.0 and ahead < 16.0:
					top = minf(top, sqrt(maxf(0.0, (ahead - 7.0) * 4.0)))
		t.speed = move_toward(t.speed, top, delta * (9.0 if top < t.speed else 3.0))
		t.k += t.speed * delta * t.way
		if t.k < 3.0 or t.k > road.size() - 4.0:
			t.k = clampf(t.k, 3.0, road.size() - 4.0)
			t.way = -t.way
			t.wait = randf_range(3.0, 12.0)
			t.speed = 0.0
		var i := clampi(int(t.k), 1, road.size() - 3)
		var p := road[i].lerp(road[i + 1], t.k - i)
		var h: Vector2 = (road[i + 1] - road[i - 1]).normalized() * t.way
		p += Vector2(h.y, -h.x) * 0.85       # keep to the left
		var y: float = game.land.at(p.x, p.y)
		var slope: float = game.land.at(p.x + h.x, p.y + h.y) - game.land.at(p.x - h.x, p.y - h.y)
		for c in game.scenery.crossings:
			y = maxf(y, 0.78 * (1.0 - smoothstep(2.0, 6.0, p.distance_to(c.at))))
		t.node.visible = t.k > 4.0
		t.node.transform = Transform3D(Basis(Vector3.UP, -h.angle()) * Basis(Vector3.BACK, atan(slope / 2.0)), Vector3(p.x, y + 0.05, p.y))


# --- signals and animals --------------------------------------------------

func _signals(delta: float) -> void:
	for i in game.scenery.of("signal"):
		if not game.scenery.nodes.has(i.id):
			continue
		var here := Vector2(i.x, i.z)
		var coming = null
		var near := 75.0
		for t in game.railway.trains:
			if t.speed != 0.0:
				var d := minf(t.behind(0.0).distance_to(here), t.behind(t.length).distance_to(here))
				if d < near:
					near = d
					coming = t
		var clear: bool = coming != null and not game.railway.trains.any(func(t): return t != coming and t.behind(t.length * 0.5).distance_to(here) < 42.0 and t.segs[0][0] == coming.segs[-1][0])
		var arm: Node3D = game.scenery.nodes[i.id].find_child("Arm*", true, false)
		if arm:
			arm.rotation.x = lerpf(arm.rotation.x, 0.75 if clear else 0.0, 1.0 - exp(-delta * 7.0))


func _graze(delta: float) -> void:
	for i in game.scenery.of("cow") + game.scenery.of("sheep"):
		if not game.scenery.nodes.has(i.id):
			continue
		if not grazers.has(i.id):
			grazers[i.id] = [Vector2(i.x, i.z), randf_range(0.0, 9.0)]
		var g: Array = grazers[i.id]
		g[1] -= delta
		var n: Node3D = game.scenery.nodes[i.id]
		if g[1] < 0.0:
			g[1] = randf_range(5.0, 16.0)
			g[0] = Vector2(i.x, i.z) + Vector2.from_angle(randf() * TAU) * randf_range(0.5, 3.2)
		var at := Vector2(n.position.x, n.position.z)
		var go: Vector2 = g[0] - at
		if go.length() > 0.1:
			n.rotation.y = lerp_angle(n.rotation.y, -go.angle(), delta * 2.0)
			at += go.normalized() * delta * 0.45
			n.position = Vector3(at.x, game.land.at(at.x, at.y), at.y)
