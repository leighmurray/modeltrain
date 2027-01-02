extends Node3D
## Everybody at work in the forest: logs dragged down the hill on a cable and swung on to the cars, the geared engine that takes
## them to the pond, the men who pole them to the slide, and the saw.

const Forest = preload("res://scripts/forest.gd")
const Narrow = preload("res://scripts/narrow.gd")
const CARS := 4
const GAP := 7.5
const LOAD := Vector2(-71, -143)          # where a car stands to be loaded, and to be emptied
const DUMP := Vector2(20, -143)
const ON_CAR := [[-0.68, 1.68, 0.41], [0.1, 1.66, 0.39], [0.82, 1.62, 0.34], [-0.3, 2.3, 0.36], [0.44, 2.26, 0.35]]      # where each log of a load lies: across, up, how thick
const LIFT := 2.5                         # seconds to swing one over
const SPAR_TOP := 22.0
const MOST := 24                          # logs in the pond

var game
var known := false
var clock := 0.0
var look := 0.0
var root: Node3D
var train: Narrow
var pistons: Array = []
var shaft: Node3D
var loose: Array = []                     # the five logs of the car being seen to
var load_of: Array = []
var doing := ""
var which := 0
var t := 0.0
var rolling: Array = []                   # [log, from, seconds]
var pond: Array = []                      # logs afloat
var slide: Node3D
var climbing := -1.0
var mill: Node3D
var cut := 0.0
var haul: Dictionary = {}
var boom: MeshInstance3D
var drums: Array = []
var donkey: Node3D
var poler: Node3D


func setup(g) -> void:
	game = g


func reset() -> void:
	known = false
	_forget()


func _forget() -> void:
	if root:
		root.queue_free()
	root = null
	train = null
	pond = []
	rolling = []
	doing = ""
	climbing = -1.0


func near_rails(p: Vector2, far: float) -> bool:
	return Forest.near_rails(game, p, far)


func open() -> bool:
	return Forest.PLACE in game.land.boards and game.scenery.of("sawmill").any(func(i): return Vector2(i.x, i.z).distance_to(Forest.MILL) < 0.5)


func _look() -> void:
	if game.land.hush:
		return
	var now := open()
	if now == known and (not now or is_instance_valid(mill) and mill == game.scenery.nodes.get(_mill_id())):
		return
	known = now
	_forget()
	if not now:
		return
	root = Node3D.new()
	add_child(root)
	mill = game.scenery.nodes[_mill_id()]
	_lay_train()
	_rig()
	for k in 15:
		_afloat(Vector3(Forest.POND.x + randf_range(-20, 14), 0, Forest.POND.y + randf_range(-5, 6)), randf_range(-0.5, 0.5))
	slide = _log()
	slide.visible = false
	poler = game._put("railwayman", Vector3(Forest.MILL.x - 15.0, 1.1, Forest.MILL.y + 1.5), PI, root)


func _mill_id() -> int:
	return game.scenery.of("sawmill").filter(func(i): return Vector2(i.x, i.z).distance_to(Forest.MILL) < 0.5)[0].id


func _log(thick := 0.4) -> Node3D:
	var n: Node3D = game._put("log", Vector3.ZERO, 0.0, root)
	n.scale = Vector3(1, thick / 0.4, thick / 0.4)
	return n


func glide(delta: float) -> void:
	if train == null:
		return
	train.run(delta)
	var a := train.run_far / 0.38 * 2.2                     # geared down, so it always sounds busier than it is
	shaft.rotation.x = a
	for i in pistons.size():
		pistons[i].position.y = 0.38 + 0.14 * cos(a + TAU * i / 3.0)


func run(delta: float) -> void:
	clock += delta
	look -= delta
	if look < 0.0:
		look = 1.0
		_look()
	if train == null:
		return
	_work(delta)
	_roll(delta)
	_float(delta)
	_saw(delta)
	_haul(delta)
	_smoke(delta)


# --- the train ---------------------------------------------------------------------

func _lay_train() -> void:
	train = Narrow.new()
	root.add_child(train)
	var path := Forest.rails()
	var ups := PackedFloat32Array()
	for p in path:
		ups.append(Forest.up(p))
	train.top_speed = 6.5
	train.setup(game, path, 0.0, "log_engine", "log_car", CARS, GAP, 8.2, {"ups": ups, "half": 0.525, "apart": [2.75, 2.2], "wheel": [0.38, 0.38], "driver": Vector3(-1.5, 1.17, -0.5)})
	train.chimney = Vector3(3.25, 4.1, -0.2)
	train.every = 0.55
	train.reached = _stopped
	shaft = train.engine.find_child("Shaft*", true, false)
	pistons = []
	for i in 3:
		pistons.append(train.engine.find_child("Piston%d*" % i, true, false))
	load_of = []
	for w in train.wagons:
		load_of.append(w.node.find_child("Load*", true, false))
	var a := train.along(LOAD)
	var b := train.along(DUMP)
	for k in CARS:
		train.marks.append([fposmod(a + train.wagons[k].back, train.long), "load", k])
	for k in CARS:
		train.marks.append([fposmod(b + train.wagons[k].back, train.long), "dump", k])
	train.next = CARS                          # on its way down, full
	train.at = fposmod(train.marks[CARS][0] - 60.0, train.long)
	loose = []
	for q in ON_CAR:
		loose.append(_log(q[2]))
		loose[-1].visible = false


func _stopped(what: String, k: int) -> void:
	doing = what
	which = k
	t = 0.0
	if what == "dump":
		load_of[k].visible = false
		for i in 5:
			loose[i].visible = true
			loose[i].global_transform = _lies(k, i)


## Where a log lies on a car.
func _lies(k: int, i: int) -> Transform3D:
	var q: Array = ON_CAR[i]
	var at: Transform3D = train.wagons[k].node.global_transform * Transform3D(Basis(), Vector3(0, q[1], -q[0]))
	return Transform3D(at.basis.scaled_local(Vector3(1, q[2] / 0.4, q[2] / 0.4)), at.origin)


func _work(delta: float) -> void:
	if doing == "":
		boom.visible = false
		return
	t += delta
	if doing == "dump":
		for i in 5:                            # the top ones first, and each one kicks the next
			var when: float = 0.8 + [3.0, 2.3, 1.6, 0.9, 0.2][i]
			if t - delta < when and t >= when:
				loose[i].visible = false
				var l := _log(ON_CAR[i][2])
				l.global_transform = loose[i].global_transform
				rolling.append([l, l.position, 0.0])
				if i % 2 == 0:
					game.sounds._play("impact_%d" % (i % 3), game.near(l.position) - 15.0, 0.7, l.position)
		if t > 5.6:
			_done()
		return
	var n := int(t / LIFT)
	var f := fposmod(t, LIFT) / LIFT
	if n >= 5:
		for l in loose:
			l.visible = false
		load_of[which].visible = true
		_done()
		return
	var l: Node3D = loose[n]
	var to := _lies(which, n)
	var away := Vector3(Forest.LANDING.x, Forest.HIGH + 2.2, Forest.LANDING.y)
	var g := smoothstep(0.1, 0.95, f)
	l.visible = true
	l.global_transform = Transform3D(to.basis, away.lerp(to.origin, g) + Vector3.UP * 3.4 * sin(PI * clampf(g, 0.0, 1.0)) * (1.0 - 0.2 * g))
	l.rotate_y(0.5 * sin(PI * g))
	boom.visible = true
	_span(boom, Vector3(Forest.SPAR.x, Forest.HIGH + SPAR_TOP, Forest.SPAR.y), l.position + Vector3.UP * 0.4)
	if f > 0.9 and fposmod(t - delta, LIFT) / LIFT <= 0.9:
		game.sounds._play("impact_%d" % (n % 3), game.near(l.position) - 17.0, 0.8, l.position)


func _done() -> void:
	doing = ""
	boom.visible = false
	train.go_on()


# --- the pond -----------------------------------------------------------------------

## Off the car, down the bank and in.
func _roll(delta: float) -> void:
	for row in rolling.duplicate():
		row[2] += delta
		var l: Node3D = row[0]
		var s: float = row[2]
		var z: float = row[1].z + 0.9 * s + 3.1 * s * s
		var ground: float = game.land.at(l.position.x, z)
		var fall: float = row[1].y - 7.0 * s * s
		l.position = Vector3(row[1].x, maxf(fall, maxf(ground, -1.2) + 0.42), z)
		l.rotate_object_local(Vector3.RIGHT, delta * 7.0)
		if z > Forest.POND.y - 7.5 and l.position.y < 0.2:
			rolling.erase(row)
			var p := Vector3(l.position.x, -0.7, z)
			l.queue_free()
			_afloat(p, randf_range(-0.25, 0.25))
			pond[-1].push = 3.0
			game.sounds._play("splash", game.near(p) - 11.0, randf_range(0.6, 0.75), p)
			for i in 10:
				game.plume.puff(p + Vector3(randf_range(-3, 3), 0, 0), Vector3(randf_range(-1, 1), randf_range(3.0, 6.0), randf_range(-0.5, 2.5)), 0.8, 0.22, 0.5, 0.0, 0.8, 0.0)


func _afloat(p: Vector3, turn: float) -> void:
	if pond.size() >= MOST:
		pond.pop_front().node.queue_free()
	var l := _log(randf_range(0.34, 0.46))
	pond.append({"node": l, "at": Vector2(p.x, p.z), "turn": turn, "push": 0.0, "bob": randf() * 9.0})


## They drift towards the slide, nudging one another along.
func _float(delta: float) -> void:
	var foot := Vector2(Forest.MILL.x - 22.5, Forest.MILL.y)
	for a in pond:
		var to: Vector2 = foot - a.at
		a.at += to.normalized() * minf(to.length(), 0.7 * delta) + Vector2(0, a.push * delta)
		a.push = move_toward(a.push, 0.0, 2.0 * delta)
		a.turn = lerp_angle(a.turn, 0.25 * sin(a.bob * 7.0) * clampf(to.length() / 14.0, 0.0, 1.0), 0.25 * delta)
		for b in pond:
			if b == a:
				continue
			var d: Vector2 = a.at - b.at
			var e := (d / Vector2(7.5, 1.0)).length()
			if e < 1.0:
				a.at += Vector2(signf(d.x) * 0.25, signf(d.y) if d.y != 0.0 else 1.0) * (1.0 - e) * 2.4 * delta
		var q: Vector2 = (a.at - Forest.POND) / (Forest.WIDE - Vector2(4.6, 1.9))      # not up the bank
		if a.at.x > foot.x - 1.0:
			a.at = Vector2(minf(a.at.x, foot.x + 0.5), clampf(a.at.y, foot.y - 5.0, foot.y + 1.5))
		elif q.length() > 1.0:
			a.at = Forest.POND + q.normalized() * (Forest.WIDE - Vector2(4.6, 1.9))
		a.bob += delta
		a.node.position = Vector3(a.at.x, -0.72 + 0.04 * sin(a.bob * 1.3), a.at.y)
		a.node.rotation = Vector3(0.06 * sin(a.bob * 0.9), a.turn, 0.012 * sin(a.bob))
	# one at a time up the slide
	var top := Vector3(Forest.MILL.x - 10.4, 2.75, Forest.MILL.y)
	var low := Vector3(foot.x, -0.72, foot.y)
	if climbing < 0.0:
		for a in pond:
			if a.at.distance_to(foot) < 1.2:
				pond.erase(a)
				slide.scale = a.node.scale
				a.node.queue_free()
				climbing = 0.0
				slide.visible = true
				break
	else:
		climbing += delta
		var f := climbing / 8.0
		slide.position = low.lerp(top, minf(f, 1.0)) + Vector3(maxf(0.0, f - 1.0) * 14.0, 0, 0)
		slide.rotation.z = atan2(4.2, 10.8) * smoothstep(0.0, 0.2, f) * smoothstep(1.15, 0.95, f)
		if f > 1.35:
			climbing = -1.0
			slide.visible = false
	poler.rotation.y = PI + 0.25 * sin(clock * 0.9)
	poler.rotation.x = 0.1 * maxf(0.0, sin(clock * 0.9))


# --- the mill -----------------------------------------------------------------------

func _saw(delta: float) -> void:
	var saw: Node3D = mill.find_child("Saw*", true, false)
	var car: Node3D = mill.find_child("Carriage*", true, false)
	if saw == null or car == null:
		return
	var was := cut
	cut = fposmod(cut + delta, 6.4)
	var f := smoothstep(0.4, 4.0, cut) - smoothstep(4.6, 6.2, cut)      # slowly through, and quickly back
	car.position.x = -7.6 + 5.4 * f
	saw.rotation.z -= delta * (17.0 if cut < 4.0 and cut > 0.6 else 23.0)
	var p := saw.global_position
	if was < 0.7 and cut >= 0.7 and game.evening < 0.9:
		var near: float = game.near(p)
		if near > -14.0:
			game.sounds._play("saw_cut", near - 17.0, randf_range(0.96, 1.04), p)
	if cut > 0.7 and cut < 4.0 and randf() < delta * 9.0:
		game.plume.puff(p + Vector3(0, -0.9, 0), Vector3(randf_range(1.0, 3.0), randf_range(-0.6, 0.5), randf_range(-0.3, 0.6)), 0.8, 0.12, 0.35, 0.0, 0.35, 0.0)


func whistle() -> void:
	if mill:
		var a := {"node": mill}
		for row in [[0.0, 1.2], [1.7, 0.4], [2.5, 0.4]]:
			game.stories._after(a, row[0], func():
				game.stories._blast(a, row[1], 0.72, 2.0)
				for i in 6:
					game.plume.puff(mill.to_global(Vector3(13.6, 7.6, 0.6)), Vector3(randf_range(-0.6, 0.6), 6.0, randf_range(-0.6, 0.6)), 1.6, 0.3, 1.2, 0.0, 0.8, 1.0))


func _smoke(delta: float) -> void:
	for x in [12.6, 14.4]:
		if randf() < delta * 2.4:
			game.plume.puff(mill.to_global(Vector3(x, 13.3, -1.4)), Vector3(0.3, 3.6, 0.1), 4.4, 0.5, 1.1, 0.35, 0.5, 1.0)
	for i in game.scenery.of("burner"):
		if randf() < delta * 4.0:
			game.plume.puff(Vector3(i.x + randf_range(-0.6, 0.6), game.land.at(i.x, i.z) + 10.9, i.z + randf_range(-0.6, 0.6)), Vector3(0.4, 2.4, 0.15), 5.5, 0.9, 1.7, 0.12, 0.45, 0.6)
	if randf() < delta * (7.0 if haul.busy or doing == "load" else 1.5):
		game.plume.puff(donkey.to_global(Vector3(-2.3, 6.5, 0)), Vector3(randf_range(-0.3, 0.3), 4.5, randf_range(-0.3, 0.3)), 2.4, 0.4, 1.0, 0.35, 0.55, 1.0)


# --- hauling -----------------------------------------------------------------------

func _rig() -> void:
	var y := Forest.HIGH - 0.1
	game._put("spar", Vector3(Forest.SPAR.x, y, Forest.SPAR.y), 0.0, root)
	donkey = game._put("donkey", Vector3(-57, game.land.at(-57, -157.5) - 0.1, -157.5), PI, root)
	drums = [donkey.find_child("Drum0*", true, false), donkey.find_child("Drum1*", true, false)]
	game._put("log_pile", Vector3(Forest.LANDING.x, y, Forest.LANDING.y), 0.0, root)
	game._put("railwayman", Vector3(-58.6, donkey.position.y + 0.9, -156.0), PI, root)
	boom = game.stories._rope(root, 0.04)
	boom.visible = false
	haul = {"t": 6.0, "busy": false, "line": game.stories._rope(root, 0.05), "choker": game.stories._rope(root, 0.035), "main": game.stories._rope(root, 0.04), "log": _log(0.44)}
	var tail := Vector3(Forest.TAIL.x, game.land.at(Forest.TAIL.x, Forest.TAIL.y) + 7.0, Forest.TAIL.y)
	haul.top = Vector3(Forest.SPAR.x, y + SPAR_TOP, Forest.SPAR.y)
	haul.tail = tail
	_span(haul.line, haul.top, tail)
	_span(haul.main, haul.top + Vector3.DOWN * 5.5, donkey.to_global(Vector3(1.3, 2.1, 0)))


## A log comes down the hill hanging from the cable, and the hook goes back for another.
func _haul(delta: float) -> void:
	haul.t += delta
	var c := fposmod(haul.t, 34.0)
	var f := 1.0
	var full := true
	if c < 15.0:
		f = smoothstep(0.0, 15.0, c)
	elif c < 18.5:
		pass
	elif c < 27.0:
		f = 1.0 - smoothstep(18.5, 27.0, c)
		full = false
	else:
		f = 0.0
		full = c > 30.5
	haul.busy = f > 0.01 and f < 0.99
	var on: Vector3 = (haul.tail as Vector3).lerp(haul.top, f * 0.74)
	var sag := 1.6 * sin(PI * f * 0.74)
	on.y -= sag
	var low := on.y - (Forest.HIGH + 3.0)
	var long := clampf(low, 3.0, 5.0) + maxf(0.0, low - 5.0) * smoothstep(0.82, 1.0, f)
	var at := on + Vector3.DOWN * long
	at.y = maxf(at.y, game.land.at(at.x, at.z) + 0.6)
	haul.log.visible = full
	haul.log.position = at
	haul.log.rotation = Vector3(0, 0.5 + 0.25 * sin(haul.t * 0.7) * f, 0.16 * (1.0 - f) + 0.04 * sin(haul.t * 1.9))
	_span(haul.choker, on, at + Vector3.UP * 0.3)
	if haul.busy:
		drums[0].rotation.z += delta * (3.0 if full else -5.0)
		drums[1].rotation.z -= delta * (3.0 if full else -5.0)
	var was := fposmod(haul.t - delta, 34.0)
	if was > c:                                # the whistle boy signals: haul away
		var a := {"node": donkey}
		for row in [[0.0, 0.12], [0.45, 0.12], [0.9, 0.12]]:
			game.stories._after(a, row[0], func(): game.stories._blast(a, row[1], 1.35, -9.0))


func _span(rope: Node3D, a: Vector3, b: Vector3) -> void:
	var d := b - a
	var y := d.normalized()
	var x := y.cross(Vector3(0.3, 0.1, 0.95)).normalized()
	rope.global_transform = Transform3D(Basis(x, y * d.length(), x.cross(y)), (a + b) / 2.0)
