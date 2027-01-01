extends Node3D
## The guard of a passenger train. He rides at the end furthest from the engine, gets down at a
## station, and watches until everyone is on or off. Then he blows his whistle and waves his flag
## to the driver (or, in the dark, his lamp), and steps back aboard.

const Scenery = preload("res://scripts/scenery.gd")
const PATIENCE := 25.0        # after this he lets no more on, however many keep coming
const WALK := 0.9
const SIGNAL := 2.2

var game
var out := {}                 # train -> { "phase", "time", "quiet", "coach", ... }


func setup(g) -> void:
	game = g


func reset() -> void:
	for t in out.keys():
		_drop(t)


func _drop(t) -> void:
	if out[t].node:
		out[t].node.queue_free()
	out.erase(t)


## The doors of this train are shut: nobody else may get on.
func shut(v) -> bool:
	for t in out:
		if v in t.cars:
			return out[t].shut
	return false


## May the driver go? Yes once the guard is back aboard.
func ready(t) -> bool:
	return not out.has(t) or out[t].phase == "aboard"


## The coach he rides in, [coach, station], if the train is standing at one.
func _post(t) -> Array:
	var eng: int = -1
	for i in t.cars.size():
		if t.cars[i].spec.has("seats"):
			continue
		if t.cars[i] in t.engines():
			eng = i
	if eng < 0:
		return []
	var best := []
	var far := 0
	for i in t.cars.size():
		if not t.cars[i].spec.has("seats") or absi(i - eng) <= far:
			continue
		for s in game.jobs.places("station"):
			if game.jobs.at(t.cars[i], s):
				best = [t.cars[i], s, t.cars[eng]]
				far = absi(i - eng)
	return best


func run(delta: float) -> void:
	for t in out.keys():
		if not t in game.railway.trains or not out[t].coach in t.cars or not out[t].engine in t.cars or not game.scenery.items.has(out[t].station.id):
			_drop(t)
	for t in game.railway.trains:
		if t.held:
			continue
		if not out.has(t):
			if t.speed == 0.0:
				var p := _post(t)
				if not p.is_empty():
					out[t] = {"phase": "stopping", "time": 0.0, "quiet": 0.0, "coach": p[0], "station": p[1], "engine": p[2],
						"node": null, "shut": false, "whistles": 0}
			continue
		_step(t, out[t], delta)


func _step(t, g: Dictionary, delta: float) -> void:
	g.time += delta
	if t.speed != 0.0:
		if g.phase in ["aboard", "stopping"]:
			_drop(t)
			return
		if g.phase != "up":        # left without him: he jumps for the door
			g.shut = true
			_go(g, "up")
	match g.phase:
		"stopping":
			if g.time > 0.5:
				g.shut = false
				_get_down(g)
				_go(g, "down")
		"down":
			_walk(g, _door(g), g.spot, delta)
			if g.time >= WALK:
				_go(g, "watch")
		"watch":
			if g.time > PATIENCE:
				g.shut = true
			g.quiet = 0.0 if game.jobs.busy(t) or _boarding(g) else g.quiet + delta
			# he looks along the train one way and the other
			_face(g, _to_engine(g) + sin(g.time * 0.9) * 0.7, delta)
			if g.quiet > 1.4:
				g.shut = true
				g.whistles += 1
				_go(g, "signal")
				var at: Vector3 = g.node.global_position + Vector3.UP * 1.6
				game.sounds.guard(at, game.near(at))
		"signal":
			_face(g, _to_engine(g), delta)
			if g.time >= SIGNAL:
				_go(g, "up")
		"up":
			_walk(g, g.spot, _door(g), delta)
			if g.time >= WALK:
				g.node.queue_free()
				g.node = null
				_go(g, "aboard")
		"aboard":
			# still here, and more people have come: down he gets again
			if g.time > 6.0 and t.cars.any(func(v): return v.spec.has("seats") and game.jobs.at(v, g.station) and game.jobs._next_move(v, g.station, true) != ""):
				g.time = 0.0
				g.phase = "stopping"
	if g.node:
		_hold(g, delta)


func _go(g: Dictionary, phase: String) -> void:
	g.phase = phase
	g.time = 0.0
	g.quiet = 0.0


## Is anyone still crossing the platform to this train, or getting down?
func _boarding(g: Dictionary) -> bool:
	return game.people.crossing(g.coach.train)


## The end door of his coach, at the height of the platform.
func _door(g: Dictionary) -> Vector3:
	var b: Node3D = g.coach.body
	var e: Vector3 = g.engine.body.global_position
	var one := b.to_global(Vector3(7.7, 0, 0))
	var two := b.to_global(Vector3(-7.7, 0, 0))
	var d := one if one.distance_to(e) > two.distance_to(e) else two
	return Vector3(d.x, 1.75 + g.station.y, d.z)


func _to_engine(g: Dictionary) -> float:
	var d: Vector3 = g.engine.body.global_position - g.node.global_position
	return atan2(-d.z, d.x)


func _get_down(g: Dictionary) -> void:
	var s: Dictionary = g.station
	var door := _door(g)
	var q: Vector2 = game.scenery.local(s, Vector2(door.x, door.z))
	var wide: float = Scenery.KINDS[s.kind].box[0] - 1.2
	var p := Vector2(s.x, s.z) + Vector2(clampf(q.x, -wide, wide), -0.75).rotated(-s.turn)
	g.spot = Vector3(p.x, 1.75 + s.y, p.y)
	var n := Node3D.new()
	add_child(n)
	n.position = door
	game._put("railwayman", Vector3.ZERO, 0.0, n)
	g.node = n
	g.arm = game._put("arm", Vector3(0, 1.42, 0.2), 0.0, n)
	g.flag = game._put("flag", Vector3(0.0, -0.56, 0), PI / 2.0, g.arm)      # flat side to the driver
	g.lamp = game.jobs.lantern(n)
	g.lift = 0.15


func _walk(g: Dictionary, from: Vector3, to: Vector3, delta: float) -> void:
	var here: Vector3 = g.coach.body.to_local(_door(g))
	if game.people.hold(g.coach, 3 if here.x > 0.0 else 0, game.people._side(g.coach, g.spot)) < 0.7:
		g.time = 0.0       # until the door is open
		return
	g.node.position = from.lerp(to, clampf(g.time / WALK, 0.0, 1.0)) + Vector3.UP * absf(sin(g.time * 9.0)) * 0.05
	var go := to - from
	_face(g, atan2(-go.z, go.x), delta)


func _face(g: Dictionary, a: float, delta: float) -> void:
	g.node.rotation.y = lerp_angle(g.node.rotation.y, a, 1.0 - exp(-delta * 7.0))


## His arm: down by his side, or up and waving. A flag by day and a lamp after dark.
func _hold(g: Dictionary, delta: float) -> void:
	var up: bool = g.phase == "signal"
	g.lift = move_toward(g.lift, 2.75 if up else 0.15, delta * 7.0)
	var wave := sin(g.time * 8.5) * 0.5 if up else 0.0
	g.arm.rotation = Vector3(wave, 0, g.lift)
	var dark: bool = game.evening > 0.5
	g.flag.visible = not dark
	g.lamp.hand.visible = dark
	g.lamp.hand.position = g.arm.transform * Vector3(0, -0.56, 0)
	g.lamp.hand.rotation.x = wave
	var c := Color("5dffa0") if up else Color("ffd98a")
	g.lamp.glass.emission = c
	g.lamp.light.light_color = c
	g.lamp.light.light_energy = 4.5 if up else 1.5
