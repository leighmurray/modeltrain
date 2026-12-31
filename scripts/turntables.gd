extends Node3D
## Turntables. The bridge is an ordinary piece of track in the plan, marked with the turntable it
## belongs to. Turning it moves the track, and whatever stands on it goes round too. It joins up
## with an approach track only when the two are in line.

const TrackPlan = preload("res://scripts/track.gd")
const Sounds = preload("res://scripts/sounds.gd")
const R := 9.9
const PACE := 0.42            # radians a second at full swing: half a turn in about nine seconds

var game
var moving := {}              # turntable -> { "from", "to", "gone" }
var rumble := {}              # turntable -> the sound of it turning


func setup(g) -> void:
	game = g


func ids() -> Array:
	return game.scenery.of("turntable").map(func(i): return i.id)


func centre(id: int) -> Vector2:
	var i: Dictionary = game.scenery.items[id]
	return Vector2(i.x, i.z)


func bridge(id: int) -> int:
	for e in game.plan.alive():
		if game.plan.edges[e].get("bridge", -1) == id:
			return e
	return -1


func angle(id: int) -> float:
	var p: PackedVector2Array = game.plan.edges[bridge(id)].pts
	return (p[-1] - p[0]).angle()


## After a layout is loaded or something is added or taken away.
func refresh() -> void:
	moving.clear()
	game.plan.rims.clear()
	for id in ids():
		game.plan.rims.append(centre(id))
		if bridge(id) < 0:
			_lay(id, -game.scenery.items[id].turn)
		_swing(id, angle(id))
		_dock(id)
	var pits := PackedVector2Array(game.plan.rims)
	pits.resize(16)
	game.water.set_shader_parameter("pits", pits)
	game.water.set_shader_parameter("pit_count", mini(game.plan.rims.size(), 16))


func _lay(id: int, a: float) -> void:
	var c := centre(id)
	var d := Vector2.from_angle(a) * R
	var e: int = game.plan.add_edge(TrackPlan.even(PackedVector2Array([c - d, c + d])), false)
	game.plan.edges[e].bridge = id
	game.plan.refresh()


## `a` is the direction of the bridge on the plan, which runs the other way round from the turn
## of a model.
func add(id: int, a: float) -> void:
	game.scenery.items[id].turn = -a
	_lay(id, a)
	refresh()


func remove(id: int) -> void:
	var e := bridge(id)
	if e >= 0:
		game.plan.remove(e)
	if rumble.has(id):
		rumble[id].queue_free()
		rumble.erase(id)


func _swing(id: int, a: float) -> void:
	var c := centre(id)
	var d := Vector2.from_angle(a) * R
	var e: Dictionary = game.plan.edges[bridge(id)]
	e.pts = TrackPlan.even(PackedVector2Array([c - d, c + d]))
	e.len = TrackPlan.measure(e.pts)
	if game.scenery.nodes.has(id):
		var b: Node3D = game.scenery.nodes[id].find_child("Bridge*", true, false)
		if b:
			b.global_rotation = Vector3(0, -a, 0)


## Track ends that stop at the rim, pointing at the middle.
func approaches(id: int) -> Array:
	var c := centre(id)
	var out := []
	for end in game.plan.links:
		var e: Dictionary = game.plan.edges[end.x]
		if e.has("bridge"):
			continue
		var p: Vector2 = game.plan.end_pos(end)
		if absf(p.distance_to(c) - R) < 0.2 and game.plan.end_heading(end).dot((c - p).normalized()) > 0.97:
			out.append(end)
	return out


func _undock(id: int) -> void:
	var e := bridge(id)
	for k in 2:
		var mine := Vector2i(e, k)
		for o in game.plan.links[mine].duplicate():
			game.plan.links[o].erase(mine)
		game.plan.links[mine] = []


func _dock(id: int) -> void:
	_undock(id)
	var e := bridge(id)
	for k in 2:
		var mine := Vector2i(e, k)
		for o in approaches(id):
			if game.plan.end_pos(o).distance_to(game.plan.end_pos(mine)) < 0.12:
				game.plan.connect_ends(mine, o)
	game.plan.refresh()


## Is there nothing standing on it?
func is_free(id: int) -> bool:
	var e := bridge(id)
	return not game.railway.trains.any(func(t): return t.segs.any(func(s): return s[0] == e))


## What stops it turning, or "".
func why_not(id: int) -> String:
	var e := bridge(id)
	for t in game.railway.trains:
		if not t.segs.any(func(s): return s[0] == e):
			continue
		if t.speed != 0.0:
			return "Stop on the turntable first"
		if t.segs.size() > 1:
			return "The train is not clear of the edge. Uncouple the engine and draw it right on"
	return ""


## Turn to the next track round, or half way round if there is only one.
func turn(id: int, way := 1.0) -> bool:
	if moving.has(id):
		return false
	var why := why_not(id)
	if why != "":
		game.say(why)
		game.sounds.touch("refuse")
		return false
	var now := angle(id)
	var c := centre(id)
	var least := PI if approaches(id).is_empty() else INF
	for end in approaches(id):
		var a: float = (game.plan.end_pos(end) - c).angle()
		for half in 2:
			var by := fposmod((a + PI * half - now) * way, TAU)
			if by > 0.02 and by < TAU - 0.02:
				least = minf(least, by)
	moving[id] = {"from": now, "by": least * way, "gone": 0.0, "speed": 0.0}
	_undock(id)
	game.plan.refresh()
	game.sounds.clunk()
	return true


func turning(edge: int) -> bool:
	return moving.keys().any(func(id): return bridge(id) == edge)


func run(delta: float) -> void:
	for id in moving.keys():
		if not game.scenery.items.has(id):
			moving.erase(id)
			continue
		var m: Dictionary = moving[id]
		var left: float = absf(m.by) - m.gone
		# heavy, so it gathers way slowly and is eased up to the mark
		m.speed = move_toward(m.speed, minf(PACE, sqrt(maxf(left, 0.0) * 0.30) + 0.012), delta * 0.22)
		m.gone = minf(absf(m.by), m.gone + m.speed * delta)
		_swing(id, m.from + signf(m.by) * m.gone)
		_sound(id, m.speed / PACE)
		if m.gone >= absf(m.by):
			moving.erase(id)
			_dock(id)
			game.scenery.items[id].turn = -angle(id)
			_sound(id, 0.0)
			game.sounds.clunk()
			game.changed()


func _sound(id: int, amount: float) -> void:
	if not rumble.has(id):
		var p: AudioStreamPlayer3D = Sounds.source(game.sounds.bank.turntable)
		add_child(p)
		p.position = Vector3(centre(id).x, 0.5, centre(id).y)
		rumble[id] = p
	var p: AudioStreamPlayer3D = rumble[id]
	if amount <= 0.0:
		p.stop()
		return
	p.volume_db = game.near(p.global_position) - 14.0 + linear_to_db(clampf(amount, 0.05, 1.0))
	p.pitch_scale = 0.75 + 0.3 * amount
	if not p.playing:
		p.play()


## The turntable under a place on the board, or -1.
func under(p: Vector2) -> int:
	for id in ids():
		if centre(id).distance_to(p) < R + 1.4:
			return id
	return -1


## The one nearest to a place, or -1.
func nearest(p: Vector2) -> int:
	var all := ids()
	all.sort_custom(func(a, b): return centre(a).distance_to(p) < centre(b).distance_to(p))
	return all[0] if not all.is_empty() else -1
