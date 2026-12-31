extends SceneTree
## Drives the trains about and checks that nothing derails, jumps or collides.
##   godot --headless --path . --fixed-fps 60 -s tests/check.gd

var fails := 0


func ok(good: bool, what: String) -> void:
	print(("ok    " if good else "FAIL  ") + what)
	if not good:
		fails += 1


const Train = preload("res://scripts/train.gd")
const DT := 1.0 / 60.0
var passenger: Array = []
var goods: Array = []


## Put trains on the track: rows of [vehicles, edge, direction, distance of the front].
func lay(m, rows: Array) -> void:
	var r = m.railway
	for l in r.links:
		l[0].queue_free()
	r.links.clear()
	r.wrecks.clear()
	r.trains.clear()
	for row in rows:
		for v in row[0]:
			v.face = 1
			v.lift = 1.0
			v.shift = 0.0
			v.surge = 0.0
			v.body.freeze = true
			v.regulator = 0.0
			v.reverser = 1.0
			v.brake = 0.0
			v.pressure = 192.0
		r.trains.append(Train.new(m.plan, row[0].duplicate(), row[1], row[2], row[3]))
	m._pose_all()


func run(m, seconds: float) -> void:
	for i in int(seconds / DT):
		m.railway.step(DT)


## Run with the physics engine going too.
func watch(m, seconds: float) -> void:
	for i in int(seconds / DT):
		m.railway.step(DT)
		m._pose_all()
		await physics_frame


func gap(a, b) -> float:
	var best := INF
	var bs: PackedVector2Array = b.samples()
	for p in a.samples():
		for q in bs:
			best = minf(best, p.distance_to(q))
	return best


func _shunting(m) -> void:
	var r = m.railway
	var a = null
	lay(m, [[passenger, 4, 1, 120.0], [goods, 4, 1, 175.0]])
	a = r.trains[0]
	a.speed = 4.0
	run(m, 8.0)
	ok(r.trains.size() == 1 and r.trains[0].cars.size() == 7, "a gentle touch couples the trains")
	ok(r.trains[0].cars[0] == goods[0] and r.trains[0].cars[4] == passenger[0], "in the right order")
	var before: Vector2 = r.trains[0].behind(r.trains[0].origins[4])
	r.trains.append(r.trains[0].cut(3))
	ok(r.trains[1].cars == passenger and before.distance_to(r.trains[1].behind(r.trains[1].origins[0])) < 0.01, "uncoupling parts them without moving anything")
	# back on to it, buffers first, from the other end and facing the other way
	lay(m, [[passenger, 4, 1, 120.0], [goods, 4, -1, m.plan.edges[4].len - 145.0]])
	r.trains[0].speed = 4.0
	run(m, 8.0)
	ok(r.trains.size() == 1 and goods[0].face * passenger[0].face == -1, "engines couple nose to nose")
	var t = r.trains[0]
	var worst := 0.0
	for i in t.cars.size():
		var pv: Array = t.pivots(i)
		worst = maxf(worst, absf(pv[0].distance_to(pv[1]) - 2.0 * t.cars[i].spec.pivots[0]))
	ok(worst < 0.25, "and stay in line (%.3f cm)" % worst)
	lay(m, [[passenger, 4, 1, 120.0], [goods, 4, 1, 160.0]])
	a = r.trains[0]
	a.speed = 9.0
	r.trains[1].vacuum = 21.0
	var hit := false
	for i in 120:
		var p: float = r.trains[0].mass() * r.trains[0].speed + r.trains[1].mass() * r.trains[1].speed
		var still: bool = r.trains[1].speed == 0.0
		r.step(DT)
		if still and r.trains[1].speed > 0.5:
			var q: float = r.trains[0].mass() * r.trains[0].speed + r.trains[1].mass() * r.trains[1].speed
			hit = absf(q - p) < 0.05 * p and r.trains[1].speed > r.trains[0].speed
			break
	ok(hit and r.trains.size() == 2 and not r.is_wrecked(), "a rough shunt knocks the other train on, momentum kept")
	var left = r.trains[0].cut(0)
	r.trains.append(left)
	left.speed = 3.0
	r.trains[0].speed = 6.0
	run(m, 3.0)
	ok(left.speed == 0.0, "vehicles cut loose brake themselves")


## Sweep a train-sized space along every track: nothing solid may stand in it.
func _clearance(m) -> void:
	await physics_frame
	var space: PhysicsDirectSpaceState3D = m.get_world_3d().direct_space_state
	var skip: Array = m.railway.vehicles.map(func(v): return v.body.get_rid())
	skip.append(m.railway.stops.get_rid())
	var found := {}
	for e in m.plan.edges.size():
		var x := 0.0
		while x < m.plan.edges[e].len - 1.0:
			var a: Vector2 = m.plan.at(e, x)
			var b: Vector2 = m.plan.at(e, x + 1.0)
			var n := (b - a).orthogonal().normalized()
			for w in [-1.6, 0.0, 1.6]:
				for y in [1.2, 3.0, 4.6]:
					var q := PhysicsRayQueryParameters3D.create(Vector3(a.x + n.x * w, y, a.y + n.y * w), Vector3(b.x + n.x * w, y, b.y + n.y * w))
					q.exclude = skip
					if space.intersect_ray(q):
						found["track %d at %d cm" % [e, x]] = true
			x += 1.0
	ok(found.is_empty(), "every track is clear of scenery, tunnel included %s" % [found.keys().slice(0, 6)])


## The tunnel's darkness and echo follow the track, not just a rough box.
func _tunnel(m) -> void:
	var from: float = m.layout.tunnel[0]
	var to: float = m.layout.tunnel[1]
	var worst := 0.0
	for i in 200:
		var d := lerpf(from - 20.0, to + 20.0, i / 199.0)
		var p: Vector2 = m.plan.at(4, d)
		var want := minf(d - from, to - d)
		if want > 0.0:
			worst = maxf(worst, absf(m.depth(Vector3(p.x, 1, p.y)) - want))
		elif m.depth(Vector3(p.x, 1, p.y)) > 0.2:
			worst = 99.0
	ok(worst < 0.3, "tunnel depth follows the line (within %.2f cm)" % worst)
	lay(m, [[passenger, 4, 1, 145.0], [goods, 3, 1, 70.0]])
	passenger[0].regulator = 0.5
	m.fug = 0.0
	for i in 90:
		m._process(DT)
	ok(m.gloom > 0.5 and not passenger[0].steam.emitting and m.fug > 0.05 and m.mouths[0].emitting, "the cab darkens and smoke gathers under the hill")
	ok(passenger[0].headlamp.visible and not goods[0].headlamp.visible, "its headlamp lights in the tunnel, and only there by day")
	lay(m, [[passenger, 4, 1, 300.0], [goods, 3, 1, 70.0]])
	for i in 60 * 40:
		m._tunnel_smoke(DT)
	ok(not m.mouths[0].emitting, "and clears once the train has gone")


func _crashes(m) -> void:
	var r = m.railway
	seed(5)
	lay(m, [[passenger, 4, 1, 120.0], [goods, 4, -1, m.plan.edges[4].len - 145.0]])
	r.trains[0].speed = 18.0
	r.trains[1].speed = 16.0
	await watch(m, 7.0)
	var down: Array = r.vehicles.filter(func(v): return v.wrecked)
	ok(down.size() >= 3, "a head-on crash derails them (%d vehicles)" % down.size())
	ok(down.all(func(v): return v.body.global_position.is_finite() and v.body.global_position.y > -1.5 and v.body.global_position.y < 9.0), "wreckage comes to rest on the layout, not through it")
	ok(down.all(func(v): return v.body.linear_velocity.length() < 2.0), "and settles")
	var tilt: float = down.map(func(v): return rad_to_deg(v.body.global_basis.y.angle_to(Vector3.UP))).max()
	print("      worst tilt %.0f degrees, couplings left %d" % [tilt, r.links.size()])
	r.rerail()
	await watch(m, 4.0)
	ok(r.trains.size() == 2 and not r.is_wrecked() and r.trains.all(func(t): return t.cars.size() in [3, 4] and not t.held), "re-railing rebuilds both trains")
	ok(gap(r.trains[0], r.trains[1]) > 4.0 and r.vehicles.all(func(v): return v.body.freeze and v.body.global_position.y < 1.0), "clear of each other and down on the rails")

	lay(m, [[passenger, 4, 1, 60.0], [goods, 3, 1, 70.0]])
	passenger[0].regulator = 1.0
	r.trains[0].speed = 21.0
	await watch(m, 6.0)
	ok(passenger[0].wrecked, "full regulator into the curve puts the engine off")
	var z: float = passenger[0].body.global_position.length()
	r.rerail()
	await watch(m, 4.0)
	ok(not r.is_wrecked() and z > 0.0, "and it goes back on")

	lay(m, [[passenger, 4, 1, 200.0], [goods, 3, 1, 50.0]])
	r.trains[1].speed = 4.0
	run(m, 3.0)
	ok(not r.is_wrecked(), "the buffer stops hold a slow train")
	lay(m, [[passenger, 4, 1, 200.0], [goods, 3, 1, 50.0]])
	r.trains[1].speed = 14.0
	await watch(m, 4.0)
	ok(goods[0].wrecked and not r.stops.freeze, "a fast one goes through them")
	r.rerail()
	await watch(m, 4.0)
	r.derailing = false
	lay(m, [[passenger, 4, 1, 120.0], [goods, 4, -1, m.plan.edges[4].len - 145.0]])
	r.trains[0].speed = 18.0
	r.trains[1].speed = 16.0
	run(m, 4.0)
	ok(not r.is_wrecked(), "with crashes off, nothing derails")
	r.derailing = true


## Work the levers on screen with a mouse.
func _controls(m) -> void:
	var cab = m.ui.get_children().filter(func(c): return "kind" in c and c.kind == "cab")[0]
	var frame = m.ui.get_children().filter(func(c): return "kind" in c and c.kind == "frame")[0]
	m.choose(0)
	var t = m.engine()
	t.regulator = 0.0
	t.brake = 0.0
	t.reverser = 1.0
	for i in 40:
		cab._process(0.05)
	for row in [["Regulator", 0.75], ["Brake", 0.8], ["Reverser", -0.6]]:
		var lever: Dictionary = cab.LEVERS[row[0]]
		var reach: float = lever.reach * 0.9
		var pivot: Vector3 = cab.parts[row[0]].global_position
		var from: float = cab._angle_of(row[0])
		var to := remap(row[1], lever.from, lever.to, lever.a0, lever.a1)
		_mouse(cab, pivot + Vector3(sin(from), cos(from), 0) * reach, "down")
		for i in 9:
			var a := lerpf(from, to, i / 8.0)
			_mouse(cab, pivot + Vector3(sin(a), cos(a), 0) * reach, "move")
		_mouse(cab, pivot + Vector3(sin(to), cos(to), 0) * reach, "up")
		ok(absf(cab._value(row[0]) - row[1]) < 0.06, "dragging the %s sets it (%.2f)" % [row[0].to_lower(), cab._value(row[0])])
	_mouse(cab, Vector3(-12.4, 2.6, 0.5), "down")
	var blowing: bool = m.whistling
	_mouse(cab, Vector3(-12.4, 2.6, 0.5), "up")
	m.whistling = true
	m._process(DT)
	ok(m.engine().whistle.emitting, "steam shows at the engine's whistles")
	m.whistling = false
	ok(blowing and not m.whistling, "the whistle blows while its chain is held")
	lay(m, [[passenger, 4, 1, 200.0], [goods, 4, 1, 300.0]])   # clear of the points
	var was: Array = m.plan.points.values()
	for i in 3:
		_mouse(frame, frame.parts["Lever%d" % i].global_position + Vector3(0, 3, 0), "down")
		_mouse(frame, frame.parts["Lever%d" % i].global_position + Vector3(0, 3, 0), "up")
	ok(range(3).all(func(i): return m.plan.points.values()[i] != was[i]), "each signal-box lever throws its points")


func _mouse(on, spot: Vector3, what: String) -> void:
	var e: InputEventMouse = InputEventMouseMotion.new() if what == "move" else InputEventMouseButton.new()
	e.position = on.global_position + on._on_screen(spot)
	e.global_position = e.position
	if what != "move":
		e.button_index = MOUSE_BUTTON_LEFT
		e.pressed = what == "down"
	root.push_input(e, true)


func _initialize() -> void:
	root.size = Vector2i(1600, 900)
	var m = load("res://main.tscn").instantiate()
	root.add_child(m)
	await process_frame
	m.set_process(false)
	var plan = m.plan
	var r = m.railway
	passenger = r.trains[0].cars.duplicate()
	goods = r.trains[1].cars.duplicate()
	for from in plan.links:
		for to in plan.links[from]:
			if plan.end_pos(from).distance_to(plan.end_pos(to)) > 0.02:
				ok(false, "edges %s and %s meet" % [from, to])
	ok(r.trains.size() == 2 and passenger.size() == 3, "two trains on the layout")

	var t = r.trains[0]
	passenger[0].regulator = 0.6
	var seen := {}
	var worst := 0.0
	for i in 60 * 75:
		var was: Vector2 = t.behind(0.0)
		r.step(DT)
		worst = maxf(worst, was.distance_to(t.behind(0.0)))
		for s in t.segs:
			seen[s[0]] = true
	ok(seen.has(0) and seen.has(4) and not r.is_wrecked(), "the passenger train laps the main line")
	ok(worst < 0.6 and worst > 0.1, "it moves smoothly (largest step %.2f cm)" % worst)
	passenger[0].regulator = 0.0
	passenger[0].brake = 1.0
	run(m, 10.0)
	ok(t.speed == 0.0, "the brake stops it")

	# Both engines at random with the points thrown about and crashes off: nothing may overlap.
	seed(3)
	r.derailing = false
	lay(m, [[passenger, 4, 1, 470.0], [goods, 3, 1, 70.0]])
	var closest := INF
	var stretch := 0.0
	var moved := 0.0
	var most := 0
	for i in 60 * 480:
		if i % 240 == 0:
			for e in m.engines:
				e.regulator = randf()
				e.brake = 0.0
				if randf() < 0.4:
					e.regulator = 0.0
					e.brake = 1.0
				if e.speed == 0.0:
					e.reverser = -e.reverser
			for p in plan.points:
				if randf() < 0.5:
					m.throw_points(p)
			if randf() < 0.3:
				var x = r.trains.pick_random()
				if x.cars.size() > 1 and absf(x.speed) < 3.0:
					r.trains.append(x.cut(randi() % (x.cars.size() - 1)))
		r.step(DT)
		most = maxi(most, r.trains.size())
		if i % 12 == 0:
			for x in r.trains:
				moved += absf(x.speed) * 0.2
				for y in r.trains:
					if x != y:
						for p in x.cars.size():
							for q in y.cars.size():
								closest = minf(closest, x.behind(x.origins[p]).distance_to(y.behind(y.origins[q])))
				for c in x.cars.size():
					var pv: Array = x.pivots(c)
					stretch = maxf(stretch, absf(pv[0].distance_to(pv[1]) - 2.0 * x.cars[c].spec.pivots[0]))
	var count: int = r.trains.reduce(func(a, x): return a + x.cars.size(), 0)
	ok(moved > 500.0, "random running and shunting covers %d cm, up to %d separate trains" % [moved, most])
	ok(count == 7, "no vehicle is lost or duplicated")
	ok(closest > 2.6, "nothing overlaps (closest centres %.2f cm)" % closest)
	ok(stretch < 0.25, "every vehicle stays on the rails (%.3f cm)" % stretch)
	r.derailing = true

	_shunting(m)
	await _crashes(m)
	lay(m, [[passenger, 4, 1, 200.0], [goods, 4, 1, 300.0]])
	ok(passenger[0].rods.size() == 6, "the valve gear is connected")
	await _clearance(m)
	_tunnel(m)
	await _controls(m)
	print("%d failed" % fails)
	quit(1 if fails else 0)
