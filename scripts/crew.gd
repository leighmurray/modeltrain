extends RefCounted
## Drives an engine without the player: keeps a steady pace, stops at stations, waits behind
## other trains, and turns back at the end of the line.

const Scenery = preload("res://scripts/scenery.gd")
const PACE := 11.0
const LOOK := 130.0

var game
var wait := 0.0
var state := {}               # engine -> { "served", "wait", "stuck" }


func _init(g) -> void:
	game = g


func run(delta: float) -> void:
	wait += delta
	if wait < 0.1:
		return
	delta = wait
	wait = 0.0
	for t in game.railway.trains:
		if t.held:
			continue
		var driven := false
		for e in t.engines():
			if e.crew and not driven and e.boiler_ready():
				_drive(e, t, delta)
				driven = true


## Distance along the route from one spot to another, or INF if it is not reached.
func _to(edge: int, x: float, out: int, goal: int, goal_x: float) -> float:
	var gone := 0.0
	for hop in 12:
		if edge == goal and (goal_x - x) * out >= 0.0:
			return gone + absf(goal_x - x)
		gone += game.plan.edges[edge].len - x if out > 0 else x
		if gone > LOOK:
			return INF
		var to: Vector2i = game.plan.onward(Vector2i(edge, 1 if out > 0 else 0))
		if to.x < 0:
			return INF
		edge = to.x
		out = 1 if to.y == 0 else -1
		x = 0.0 if to.y == 0 else game.plan.edges[edge].len
	return INF


func _dead_end(edge: int, x: float, out: int) -> float:
	var gone := 0.0
	for hop in 12:
		gone += game.plan.edges[edge].len - x if out > 0 else x
		if gone > LOOK:
			return INF
		var to: Vector2i = game.plan.onward(Vector2i(edge, 1 if out > 0 else 0))
		if to.x < 0:
			return gone
		edge = to.x
		out = 1 if to.y == 0 else -1
		x = 0.0 if to.y == 0 else game.plan.edges[edge].len
	return INF


func _drive(e, t, delta: float) -> void:
	if not state.has(e):
		state[e] = {"served": -1, "wait": 0.0, "stuck": 0.0, "hold": -1}
	var s: Dictionary = state[e]
	if e.reverser == 0.0:
		e.reverser = 1.0
	var front: bool = signf(e.reverser) * e.face > 0.0
	var nose: Array = t.end_at(front)
	var room := INF
	var last := _dead_end(nose[0], nose[1], nose[2])
	if last < INF:
		room = last - 3.0
	for o in game.railway.trains:
		if o == t:
			continue
		for k in 2:
			var b: Array = o.end_at(k == 0)
			var d := _to(nose[0], nose[1], nose[2], b[0], b[1])
			if d < INF:
				room = minf(room, d - 11.0)
	for v in game.railway.vehicles:
		if v.wrecked and v.body.global_position.distance_to(Vector3(t.behind(0.0 if front else t.length).x, 1, t.behind(0.0 if front else t.length).y)) < 45.0:
			room = 0.0
	# stations, for a train with seats: bring the middle of the coaches to the middle of the platform
	var coaches: Array = range(t.cars.size()).filter(func(i): return t.cars[i].spec.has("seats"))
	var stopping := false
	if not coaches.is_empty():
		var mid: float = (t.origins[coaches[0]] + t.origins[coaches[-1]]) / 2.0
		var p: Vector2 = t.behind(mid)
		var here: Array = game.plan.nearest(p, 1.0)
		if not here.is_empty():
			var way: Vector2 = t.heading(mid) * (1.0 if front else -1.0)
			var out := 1 if game.plan.heading(here[1], here[2]).dot(way) > 0.0 else -1
			for i in game.jobs.places("station"):
				var spot: Vector2 = Vector2(i.x, i.z) + Vector2(0, Scenery.KINDS[i.kind].snap).rotated(-i.turn)
				var far := p.distance_to(spot)
				if i.id == s.served:
					if far > 45.0:
						s.served = -1
					continue
				var st: Array = game.plan.nearest(spot, 1.5)
				if st.is_empty():
					continue
				var d := _to(here[1], here[2], out, st[1], st[2])
				if d < room:
					room = d
					stopping = true
				if far < 3.0 and absf(t.speed) < 2.5:
					s.hold = i.id        # close enough: stand here until everyone is aboard
				if s.hold == i.id:
					stopping = true
					room = 0.0
					if absf(t.speed) < 0.05:
						s.wait += delta
					if s.wait > 4.5 and (not game.jobs.busy(t) and game.guards.ready(t) or s.wait > 60.0):
						s.served = i.id
						s.hold = -1
						s.wait = 0.0
						game.sounds.toot(e)
	var pace := minf(PACE, sqrt(maxf(0.0, room - 0.3) * 5.0))
	var v := absf(t.speed)
	if pace < 0.4:
		e.regulator = 0.0
		e.brake = 0.35
		s.stuck = s.stuck + delta if v < 0.05 and last < 8.0 and not stopping else 0.0
		if s.stuck > 3.0:       # the end of the line: run round the other way
			e.reverser = -e.reverser
			s.stuck = 0.0
		return
	if v < pace - 0.4:
		e.brake = 0.0
		e.regulator = move_toward(e.regulator, clampf(0.16 + t.mass() / 700.0 + (pace - v) * 0.02, 0.0, 0.7), delta * 0.5)
	elif v > pace + 0.5:
		e.regulator = 0.0
		e.brake = clampf((v - pace) * 0.22, 0.0, 0.7)
	else:
		e.brake = 0.0
		e.regulator = move_toward(e.regulator, 0.12 + t.mass() / 1400.0, delta * 0.5)
