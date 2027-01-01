extends Node3D
## Aeroplanes. Those standing at the aerodrome taxi out, go for a flight over the railway and come home to where they
## stood, one at a time on the ground, in daylight and decent weather. Click one to send it up.

const Airfield = preload("res://scripts/airfield.gd")
const Sounds = preload("res://scripts/sounds.gd")
const KINDS := ["rapide", "tiger_moth", "autogiro"]
const GRAIN := 1.2            # centimetres between the points of a flight
const EAST := 590.0           # where they turn to take off, always towards the west
# over the harbour, Elderwick, the sea and the city, and the smaller one round its own field with a loop on the way
const TOUR := [[470, 2, 0.6], [405, 2, 13], [325, -4, 29], [195, 20, 45], [60, -24, 56], [-66, -38, 58], [-116, 22, 57], [-58, 92, 54], [62, 122, 50], [205, 150, 46], [335, 165, 44], [470, 158, 43], [588, 118, 39], [655, 52, 30], [664, 8, 20], [632, 2, 10.5], [600, 2, 4.2]]
const HOP := [[478, 2, 0.8], [418, 2, 13], [362, -22, 24], [366, -76, 32], [430, -98, 35], [LOOP, 0, 0], [560, -96, 36], [630, -76, 33], [660, -32, 24], [646, -2, 14], [616, 2, 7.5], [598, 2, 3.8]]
const GIRO := [[540, 2, 1.0], [512, 2, 10], [470, -4, 20], [418, -20, 27], [392, -62, 30], [440, -98, 30], [520, -98, 29], [596, -92, 27], [634, -52, 23], [628, -12, 15], [610, 1, 8.0], [598, 2, 3.8]]
const LOOP := -999

var game
var planes := {}              # item -> { "node", "kind", "props", "path", "up", "pace", "d", "away", "rest", "voice" }
var busy = null               # the one moving about on the ground
var clock := 0.0


func setup(g) -> void:
	game = g


func reset() -> void:
	for p in planes.values():
		if is_instance_valid(p.voice):
			p.voice.queue_free()
	planes.clear()
	busy = null


func fit_to_fly() -> bool:
	return game.evening < 0.45 and game.weather.fall < 0.25 and Airfield.PLACE in game.land.boards


func run(delta: float) -> void:
	clock += delta
	for id in planes.keys():
		if not game.scenery.nodes.has(id) or planes[id].node != game.scenery.nodes[id]:
			if is_instance_valid(planes[id].voice):
				planes[id].voice.queue_free()
			if busy == id:
				busy = null
			planes.erase(id)
	for kind in KINDS:
		for i in game.scenery.of(kind):
			if not planes.has(i.id) and game.scenery.nodes.has(i.id):
				var node: Node3D = game.scenery.nodes[i.id]
				planes[i.id] = {"node": node, "kind": kind, "item": i, "props": node.find_children("Prop*", "MeshInstance3D", true, false), "rotor": node.find_child("Rotor*", true, false), "d": 0.0, "away": false, "spin": 0.0, "rest": 25.0 + 31.0 * (planes.size() % 4), "voice": null}
	for id in planes:
		_fly(id, planes[id], delta)
	for i in game.scenery.of("windsock"):
		if game.scenery.nodes.has(i.id):
			var sock: Node3D = game.scenery.nodes[i.id].find_child("Sock*", true, false)
			if sock:
				var blow: float = clampf(0.35 + game.weather.gale, 0.0, 1.0)
				sock.rotation = Vector3(0, 0.12 * sin(clock * 0.7) + 0.05 * sin(clock * 2.9), lerpf(-1.1, -0.06, blow) + 0.07 * sin(clock * 3.7))


## Is this one at the aerodrome, and so able to go anywhere?
func _based(i: Dictionary) -> bool:
	return game.land.table_at(Vector2(i.x, i.z)) == Airfield.PLACE and i.z < 20.0


## Send one up. Says whether it went.
func go(id: int) -> bool:
	if not planes.has(id) or planes[id].away or busy != null or not fit_to_fly() or not _based(planes[id].item):
		return false
	var p: Dictionary = planes[id]
	_route(p)
	p.d = 0.0
	p.away = true
	busy = id
	if DisplayServer.get_name() != "headless":
		var a: AudioStreamPlayer3D = Sounds.source(game.sounds.bank.aero)
		p.node.add_child(a)
		a.bus = "World"
		a.volume_db = -50.0
		a.play()
		p.voice = a
	return true


func _ground(x: float, z: float) -> Vector3:
	return Vector3(x, game.land.at(x, z) + 0.06, z)


## The whole flight, as points a little way apart, with the way up at each and how fast it goes there.
func _route(p: Dictionary) -> void:
	var i: Dictionary = p.item
	var stand := _ground(i.x, i.z)
	var out := Vector2.RIGHT.rotated(-i.turn)             # the way it is facing
	var marks := [[stand, 0.0], [_ground(i.x + out.x * 7.0, i.z + out.y * 7.0), 5.0]]
	for q in [[i.x + 24.0, -13.0], [520.0, -11.0], [EAST - 14.0, -9.0], [EAST + 1.0, -4.0], [EAST - 1.5, Airfield.RUNWAY]]:
		if q[0] > i.x + 12.0:
			marks.append([_ground(q[0], q[1]), 7.0])
	marks.append([_ground(EAST - 14.0, Airfield.RUNWAY), 7.0])
	marks.append([_ground(EAST - 60.0, Airfield.RUNWAY), 22.0])
	var fast: float = {"rapide": 31.0, "tiger_moth": 26.0, "autogiro": 17.0}[p.kind]
	for q in {"rapide": TOUR, "tiger_moth": HOP, "autogiro": GIRO}[p.kind]:
		if q[0] == LOOP:
			for k in range(-1, 10):
				var a := TAU * clampf(k, 0, 8) / 8.0
				marks.append([Vector3(498.0 + k * 2.2 + 13.0 * sin(a), 35.0 + 13.0 * (1.0 - cos(a)), -98.0 - 0.25 * k), 28.0 - 8.0 * sin(a / 2.0)])
			continue
		marks.append([Vector3(q[0], q[2], q[1]), fast])
	marks.append([_ground(572.0, Airfield.RUNWAY), 22.0])
	marks.append([_ground(520.0, Airfield.RUNWAY), 15.0])
	marks.append([_ground(462.0, Airfield.RUNWAY), 7.0])
	marks.append([_ground(444.0, -3.0), 6.0])
	# it swings round in front of its stand, and is pushed back on to it by hand
	var side := Vector2(-out.y, out.x)
	for q in [[17.0, 6.0], [11.0, 6.0], [7.6, 3.2], [9.4, 0.2], [11.5, 0.0]]:
		var w: Vector2 = Vector2(i.x, i.z) + out * q[0] + side * q[1]
		marks.append([_ground(w.x, w.y), 4.5])
	var turned := marks.size() - 1
	marks.append([stand, 2.0])
	var path := PackedVector3Array()
	var pace := PackedFloat32Array()
	for k in marks.size() - 1:
		if k == turned:
			p.pushed = path.size()
		var a: Vector3 = marks[k][0]
		var b: Vector3 = marks[k + 1][0]
		var n := maxi(1, int(a.distance_to(b) / GRAIN))
		var before: Vector3 = marks[maxi(k - 1, 0)][0]
		var after: Vector3 = marks[mini(k + 2, marks.size() - 1)][0]
		# tangents scaled to the gaps either side, so that near points do not make it overshoot
		if k == turned:
			before = a
		if k == turned - 1:
			after = b
		var ta := (b - before).normalized() * a.distance_to(b)
		var tb := (after - a).normalized() * a.distance_to(b)
		for s in n:
			var t := float(s) / n
			var t2 := t * t
			var t3 := t2 * t
			var q := a * (2 * t3 - 3 * t2 + 1) + ta * (t3 - 2 * t2 + t) + b * (-2 * t3 + 3 * t2) + tb * (t3 - t2)
			if game.land.on_board(Vector2(q.x, q.z)):
				q.y = maxf(q.y, game.land.at(q.x, q.z) + 0.06)
			path.append(q)
			pace.append(maxf(lerpf(marks[k][1], marks[k + 1][1], t), 2.0))
	path.append(stand)
	pace.append(2.0)
	# it leans into its turns, and hangs upside down at the top of a loop
	var lean := []
	for k in path.size():
		var a := path[maxi(k - 9, 0)]
		var b := path[mini(k + 9, path.size() - 1)]
		var bend := (a + b - path[k] * 2.0) / pow(9.0 * GRAIN, 2.0)
		lean.append(Vector3.UP if path[k].y < 3.0 else (Vector3.UP * 24.0 + bend * pace[k] * pace[k]).normalized())
	p.path = path
	p.pace = pace
	p.up = lean


func _fly(id: int, p: Dictionary, delta: float) -> void:
	if not p.away:
		p.rest -= delta
		if p.rest < 0.0:
			p.rest = randf_range(45.0, 110.0) if go(id) else 6.0
		return
	var path: PackedVector3Array = p.path
	var k := clampi(int(p.d), 0, path.size() - 2)
	p.d += p.pace[k] * delta / maxf(path[k].distance_to(path[k + 1]), 0.05)
	p.spin += delta * (16.0 if p.pace[k] > 10.0 else 9.0 if k < p.pushed else 0.0)
	if p.d >= path.size() - 1.5:
		p.away = false
		p.rest = randf_range(70.0, 150.0)
		if busy == id:
			busy = null
		if is_instance_valid(p.voice):
			p.voice.queue_free()
		p.node.transform = game.scenery.place(p.item)
		return
	var high: float = path[k].y - game.land.at(path[k].x, path[k].z)
	if busy == id and high > 6.0:
		busy = null                          # clear of the field: somebody else may go
	elif busy == null and p.d > path.size() * 0.5 and high < 9.0:
		busy = id
	var f: float = p.d - k
	var at: Vector3 = path[k].lerp(path[k + 1], f)
	var ahead: Vector3 = path[mini(k + 4, path.size() - 1)] - path[maxi(k - 2, 0)]
	if k >= p.pushed:
		ahead = path[p.pushed] - path[-1]
	elif k > p.pushed - 5:
		ahead = path[p.pushed - 1] - path[p.pushed - 4]
	var up: Vector3 = p.up[k].lerp(p.up[k + 1], f).normalized()
	var x := ahead.normalized()
	var z := x.cross(up).normalized()
	p.node.transform = Transform3D(Basis(x, z.cross(x), z), at)
	for prop in p.props:
		prop.rotation.x = p.spin * 2.1
	if p.rotor:
		p.rotor.rotation.y = p.spin * 0.55
	if is_instance_valid(p.voice):
		p.voice.volume_db = game.near(at) - (17.0 if high > 1.0 else 24.0)
		p.voice.pitch_scale = (0.86 if p.kind == "rapide" else 1.06 if p.kind == "tiger_moth" else 0.95) * lerpf(0.55, 1.0, clampf(p.pace[k] / 24.0, 0.0, 1.0))
