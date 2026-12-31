extends SceneTree
## Drives the trains about and checks that nothing derails, jumps or collides.
##   godot --headless --path . --fixed-fps 60 -s tests/check.gd

var fails := 0


func ok(good: bool, what: String) -> void:
	print(("ok    " if good else "FAIL  ") + what)
	if not good:
		fails += 1


func gap(a, b) -> float:
	var best := INF
	var bs: PackedVector2Array = b.samples()
	for p in a.samples():
		for q in bs:
			best = minf(best, p.distance_to(q))
	return best


## Work the levers on screen with a mouse.
func _controls(m) -> void:
	var cab = m.ui.get_children().filter(func(c): return "kind" in c and c.kind == "cab")[0]
	var frame = m.ui.get_children().filter(func(c): return "kind" in c and c.kind == "frame")[0]
	var t = m.trains[0]
	m.choose(0)
	t.speed = 0.0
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
	ok(blowing and not m.whistling, "the whistle blows while its chain is held")
	for x in m.trains:  # clear of the points
		x.segs = [[4, 1]]
		x.offset = 150.0 + 90.0 * m.trains.find(x)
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
	for from in plan.links:
		for to in plan.links[from]:
			if plan.end_pos(from).distance_to(plan.end_pos(to)) > 0.02:
				ok(false, "edges %s and %s meet" % [from, to])
	ok(m.trains.size() == 2 and m.stock[0].size() == 3, "two trains on the layout")

	var t = m.trains[0]
	t.regulator = 0.6
	var seen := {}
	var worst := 0.0
	for i in 60 * 75:
		var was: Vector2 = t.behind(0.0)
		t.step(1.0 / 60.0, m.trains)
		worst = maxf(worst, was.distance_to(t.behind(0.0)))
		for s in t.segs:
			seen[s[0]] = true
	ok(seen.has(0) and seen.has(4), "the passenger train laps the main line")
	ok(worst < 0.6 and worst > 0.1, "it moves smoothly (largest step %.2f cm)" % worst)
	t.regulator = 0.0
	t.brake = 1.0
	for i in 600:
		t.step(1.0 / 60.0, m.trains)
	ok(t.speed == 0.0, "the brake stops it")
	t.brake = 0.0

	# Both trains at random, with the points thrown about behind them.
	seed(3)
	var closest := INF
	var stretch := 0.0
	var moved := 0.0
	for i in 60 * 480:
		if i % 240 == 0:
			for x in m.trains:
				x.regulator = randf()
				x.brake = 0.0
				if randf() < 0.4:  # stop now and then, so that they turn back and meet
					x.regulator = 0.0
					x.brake = 1.0
				if x.speed == 0.0:
					x.reverser = -x.reverser
			for p in plan.points:
				if randf() < 0.5:
					m.throw_points(p)
		for x in m.trains:
			x.step(1.0 / 60.0, m.trains)
			moved += absf(x.speed) / 60.0
		if i % 6 == 0:
			closest = minf(closest, gap(m.trains[0], m.trains[1]))
			for x in m.trains:
				for c in x.cars.size():
					var pv: Array = x.pivots(c)
					var want: float = 2.0 * x.STOCK[x.cars[c]].pivots[0]
					stretch = maxf(stretch, absf(pv[0].distance_to(pv[1]) - want))
	ok(moved > 500.0, "random running covers %d cm" % moved)
	ok(closest > 2.3 and closest < 6.0, "the trains meet but never touch (closest %.2f cm between centre lines)" % closest)
	ok(stretch < 0.25, "every vehicle stays on the rails (%.3f cm)" % stretch)

	m._pose_all()
	var rods: Dictionary = m.stock[0][0].rods
	ok(rods.size() == 6, "the valve gear is connected")
	await _controls(m)
	print("%d failed" % fails)
	quit(1 if fails else 0)
