extends Node3D
## The small things that keep going by themselves: traffic in the lane, crossing
## gates, signals, grazing animals, and the time of day.

const Roads = preload("res://scripts/roads.gd")
const HOUR := 24.0            # seconds in a game hour by day; nights pass at double speed

var game
var traffic: Array = []       # { node, k (place along the lane), way, wait, speed }
var grazers := {}             # item -> [target, rest]
var hour := 9.0
var ticking := false


func setup(g) -> void:
	game = g


func reset() -> void:
	for t in traffic:
		t.node.queue_free()
	traffic.clear()
	grazers.clear()
	var lanes: Array = game.scenery.lanes()
	for l in lanes.size():
		var long: int = lanes[l].size()
		if long < 30:
			continue
		for i in mini(3, 1 + long / 90):
			if traffic.size() >= 9:
				break
			var row: Array = [["car", "27405e", 0.093, 1.0], ["lorry", "3a4f2f", 0.528, -1.0], ["car", "5c1f1c", 0.342, 1.0]][(i + l) % 3]
			var n: Node3D = game._put(row[0], Vector3.ZERO, 0.0, self, {"Paint": ["27405e", "3a4f2f", "5c1f1c", "6d6146", "22232a"][(traffic.size() * 2 + l) % 5] if l else row[1]})
			traffic.append({"node": n, "lane": l, "k": clampf(row[2] * long, 4.0, long - 5.0), "way": row[3], "wait": 0.0, "speed": 0.0, "top": randf_range(6.0, 8.0)})


func clock_text() -> String:
	if not ticking:
		return "Evening" if game.evening_on else "Daytime"
	return "%02d:%02d" % [int(hour), int(fmod(hour, 1.0) * 60.0)]


## How dark it is at this hour, 0 to 1.
func dusk() -> float:
	return 1.0 - smoothstep(5.2, 7.4, hour) * (1.0 - smoothstep(18.2, 20.6, hour))


func pass_time(delta: float) -> void:
	if ticking:
		hour = fmod(hour + delta / HOUR * (2.0 if hour > 21.0 or hour < 5.0 else 1.0), 24.0)


func run(delta: float) -> void:
	_gates(delta)
	_drive(delta)
	_signals(delta)
	_graze(delta)


# --- the lane -------------------------------------------------------------

func _gates(delta: float) -> void:
	for c in game.scenery.crossings:
		var coming := false
		for t in game.railway.trains:
			var reach := 34.0 if t.speed != 0.0 else 5.0
			for q in [t.place(0.0), t.place(t.length * 0.5), t.place(t.length)]:
				if Vector2(q.x, q.z).distance_to(c.at) < reach and absf(q.y - game.plan.up(c.edge, c.along)) < 3.0:
					coming = true
		var on_it := traffic.any(func(t): return t.lane == c.lane and absf(t.k - c.k) < 4.0)
		c.shut = move_toward(c.shut, 1.0 if coming and not on_it else 0.0, delta * 0.7)
		c.coming = coming
		for g in c.gates:
			g[0].rotation.y = lerp_angle(g[2], g[1], smoothstep(0.0, 1.0, c.shut))


func _drive(delta: float) -> void:
	var lanes: Array = game.scenery.lanes()
	for t in traffic:
		if t.lane >= lanes.size() or lanes[t.lane].size() < 10:
			continue
		var road: PackedVector2Array = lanes[t.lane]
		var loop := Roads.is_loop(road)
		if t.wait > 0.0:
			t.wait -= delta
			_stand_on_road(t, road, delta)
			continue
		var top: float = t.top
		for c in game.scenery.crossings:   # stop short of the gates
			if c.lane != t.lane:
				continue
			var ahead: float = (c.k - t.k) * t.way
			if ahead > 3.0 and ahead < 22.0 and (c.shut > 0.02 or c.get("coming", false)):
				top = minf(top, sqrt(maxf(0.0, (ahead - 7.5) * 5.0)))
		for o in traffic:
			if o == t or not o.node.visible:
				continue
			if o.lane == t.lane and o.way == t.way:
				var ahead: float = (o.k - t.k) * t.way
				if ahead > 0.0 and ahead < 16.0:
					top = minf(top, sqrt(maxf(0.0, (ahead - 7.0) * 4.0)))
			elif o.lane < t.lane:          # where roads meet, the older one goes first
				var off: Vector3 = o.node.position - t.node.position
				if off.length() < 8.0 and off.dot(t.node.basis.x) > 1.0:
					top = 0.0
		t.speed = move_toward(t.speed, top, delta * (9.0 if top < t.speed else 3.0))
		t.k += t.speed * delta * t.way
		if loop:
			t.k = fposmod(t.k - 1.0, road.size() - 3.0) + 1.0
		elif t.k < 3.0 or t.k > road.size() - 4.0:
			t.k = clampf(t.k, 3.0, road.size() - 4.0)
			t.way = -t.way
			t.wait = randf_range(3.5, 12.0)
			t.speed = 0.0
		_stand_on_road(t, road, delta)


## Put it on the left of the road, turning it about if it has come to the end.
func _stand_on_road(t: Dictionary, road: PackedVector2Array, delta: float) -> void:
	var i := clampi(int(t.k), 1, road.size() - 3)
	var p := road[i].lerp(road[i + 1], t.k - i)
	var way: float = ((road[i + 1] - road[i - 1]).normalized() * t.way).angle()
	var turn: float = angle_difference(t.get("face", way), way)
	if absf(turn) > 0.5:
		t.face = t.face + signf(turn) * minf(absf(turn), delta * 1.3)
	else:
		t.face = lerp_angle(t.get("face", way), way, 1.0 - exp(-delta * 12.0))
	var h := Vector2.from_angle(t.face)
	p += Vector2(h.y, -h.x) * 0.85       # keep to the left
	var y: float = game.land.at(p.x, p.y)
	var slope: float = game.land.at(p.x + h.x, p.y + h.y) - game.land.at(p.x - h.x, p.y - h.y)
	for c in game.scenery.crossings:
		var far: float = p.distance_to(c.at)
		if far < 6.0 and c.lane == t.lane:
			y = maxf(y, game.plan.up(c.edge, c.along) + 0.78 * (1.0 - smoothstep(2.0, 6.0, far)))
	# a road that runs off the table takes its traffic with it
	t.node.visible = game.land.on_board(p, 2.6)
	t.node.transform = Transform3D(Basis(Vector3.UP, -t.face) * Basis(Vector3.BACK, atan(slope / 2.0)), Vector3(p.x, y + 0.05, p.y))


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
