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


func _initialize() -> void:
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
	print("%d failed" % fails)
	quit(1 if fails else 0)
