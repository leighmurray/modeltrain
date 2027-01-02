extends Node3D
## Water. Engines boil it away as they work, and fill up again at a tower or a water crane beside the line.
## Diesels burn oil instead, which they get at a pump (`fuelling.gd`); `water` in an engine is how full it is of either.
## Crews see to it in good time. An engine whose driver lets it run dry loses its steam, and has to be
## hauled to water by another.

const Fuelling = preload("res://scripts/fuelling.gd")
const LASTS := 1750.0         # how much work a full tank does, for an engine with an ordinary one
const LOW := 0.34             # when a crew looks out for water
const DRY := 0.18             # and when it makes straight for it
const ARM := 7.6              # how far from the line a tower or crane may stand
const FILL := 9.0             # seconds to fill from empty
const HAUL := 3.2             # the pace at which a rescue engine comes up

var game
var taps: Array = []          # { "item", "edge", "along", "at" (on the track), "pivot" }
var fuel: Fuelling
var arms := {}                # item -> { "node", "out", "for", "stream", "rest" }
var look := 0.0
var warned := 0
var hinted := false          # the driver has been told, at this stop, why nothing is happening
var help := {}                # the rescue: { "engine", "stage", "time", "front" }
var going := []               # engines being lifted away again


func setup(g) -> void:
	game = g
	fuel = Fuelling.new()
	add_child(fuel)
	fuel.setup(g)


func reset() -> void:
	for a in arms.values():
		a.node.queue_free()
		a.stream.queue_free()
	arms.clear()
	taps.clear()
	fuel.reset()
	help = {}
	going.clear()
	look = 0.0
	warned = 0


# --- where it is to be had ------------------------------------------------

# Cranes where the engines come to a stand at the platforms, just off the ends, so that they fill up while people get on and off.
# [table, near here]. Elderwick keeps what it has always had.
const CRANES := [
	[Vector2i(1, 1), Vector2(264, 168)], [Vector2i(1, 1), Vector2(311, 168)],
	[Vector2i(2, 0), Vector2(446, 34)], [Vector2i(2, 0), Vector2(494, 34)],
	[Vector2i(0, 1), Vector2(-35, 157)], [Vector2i(0, 1), Vector2(-81, 157)],
	[Vector2i(1, -1), Vector2(157, -104)], [Vector2i(1, -1), Vector2(157, -57)],
	[Vector2i(1, -1), Vector2(311, -78)], [Vector2i(1, -1), Vector2(311, -124)],
	[Vector2i(2, 1), Vector2(489, 112)],
	[Vector2i(2, 0), Vector2(510, 41.2), "fuel_point"],                # at the depot, for the diesels, and on the quay, where they live
	[Vector2i(1, 1), Vector2(250, 180.4), "fuel_point"],
]


## Put them up, wherever there is track for them and nothing in the way. Gives how many.
static func bring_cranes(game, only := "") -> int:
	var n := 0
	for c in CRANES:
		var kind: String = c[2] if c.size() > 2 else "water_crane"
		if not c[0] in game.land.boards or only != "" and kind != only or kind == "fuel_point" and game.scenery.of(kind).any(func(i): return Vector2(i.x, i.z).distance_to(c[1]) < 12.0):
			continue
		var s: Array = game.scenery.beside_track(kind, c[1])
		var why := "" if not s.is_empty() else "no track"
		if why == "" and s[0].distance_to(c[1]) > 4.0:
			why = "the track is elsewhere"
		if why == "":
			why = game.scenery.track_unfit(kind, s[3])
		if why == "" and not game.plan.nearest(s[0], 2.4, 1 << 30, -1, s[2]).is_empty():
			why = "too near another line"
		var box: Array = game.scenery.KINDS[kind].box
		for q in [Vector2.ZERO] if kind == "water_crane" else [Vector2(-2.6, -0.8), Vector2(0, -0.8), Vector2(2.6, -0.8), Vector2(-2.6, -2.6), Vector2(0, -2.6), Vector2(2.6, -2.6)]:
			var at: Vector2 = s[0] + q.rotated(-s[1]) if not s.is_empty() else Vector2.ZERO
			for again in 9:
				if why != "" or game.scenery.under(at, 0.7) < 0:
					break
				var k: String = game.scenery.items[game.scenery.under(at, 0.7)].kind
				if k in ["bush", "weeds", "sheep"]:
					game.scenery.remove(game.scenery.under(at, 0.7))
				else:
					why = k
		if why == "":
			game.land.level(s[0], s[1], box, s[2])
			game.scenery.add(kind, s[0].x, s[0].y, s[1], {"y": s[2], "name": ""})
			n += 1
		elif OS.has_environment("MODELTRAIN_TEST"):
			print("no %s at " % kind.replace("_", " "), c[1], ": ", why, " ", s.slice(0, 1))
	return n


func _find() -> void:
	fuel.find()
	taps.clear()
	for kind in ["water_tower", "water_crane"]:
		for i in game.scenery.of(kind):
			var p := Vector2(i.x, i.z)
			var y: float = game.scenery.ground(i) + (5.5 if kind == "water_tower" else 5.4)
			var seen := []
			for e in game.plan.alive():
				if game.plan.edges[e].has("bridge"):
					continue
				var best := ARM
				var at := -1.0
				var x := 2.0                   # not right at the end, where it joins the next
				while x <= game.plan.edges[e].len - 2.0:
					var d: float = game.plan.at(e, x).distance_to(p)
					if d < best:
						best = d
						at = x
					x += 0.5 if d < ARM + 2.0 else maxf(0.5, (d - ARM) * 0.9)
				if at < 0.0 or best < 2.2 or absf(game.plan.up(e, at) - (y - 5.4)) > 2.5:
					continue
				var on: Vector2 = game.plan.at(e, at)
				if seen.any(func(q): return q.distance_to(on) < 1.5):
					continue
				seen.append(on)
				var to := (on - p).normalized()
				var from := p + to * (1.75 if kind == "water_tower" else 0.0)
				taps.append({"item": i.id, "edge": e, "along": at, "at": Vector3(on.x, game.plan.up(e, at), on.y), "pivot": Vector3(from.x, y, from.y)})
	for id in arms.keys():
		if not game.scenery.items.has(id):
			arms[id].node.queue_free()
			arms[id].stream.queue_free()
			arms.erase(id)
	for t in taps:
		if not arms.has(t.item):
			var along: Vector2 = game.plan.heading(t.edge, t.along)
			var n: Node3D = game._put("water_arm", t.pivot, -along.angle(), self)
			var s := MeshInstance3D.new()
			s.mesh = CylinderMesh.new()
			s.mesh.top_radius = 0.11
			s.mesh.bottom_radius = 0.16
			s.mesh.height = 1.0
			s.mesh.radial_segments = 10
			s.material_override = game.surf.get_material("CanopyGlass")
			s.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			s.visible = false
			add_child(s)
			arms[t.item] = {"node": n, "out": 0.0, "for": null, "stream": s, "rest": -along.angle(), "tap": t, "drip": 0.0}


# --- in the engine --------------------------------------------------------

## What holds an engine's water: itself, or the tender behind it.
static func tank_of(e):
	if e.spec.has("with") and e.train:
		var i: int = e.train.cars.find(e)
		for k in [i - 1, i + 1]:
			if k >= 0 and k < e.train.cars.size() and e.train.cars[k].kind == e.spec.with:
				return e.train.cars[k]
	return e


func _use(e, delta: float) -> void:
	if e.wrecked or e.train == null or e.lift < 1.0:
		return
	if e.is_diesel:                # where there is nowhere to fill up, it goes on for ever
		if not fuel.taps.is_empty() and not e.stopped:
			e.water = maxf(e.water - (e.effort() * minf(absf(e.rim), 32.0) + 0.04) * delta / LASTS / 4.0, 0.03 if e.crew else 0.0)
		return
	var work: float = e.effort() * minf(absf(e.rim), 32.0) + 0.06 + (0.5 if e.blowing else 0.0)
	e.water = maxf(e.water - work * delta / LASTS / e.spec.get("tank", 1.0), 0.0)
	if e.crew:                     # a crew would never let it come to that
		e.water = maxf(e.water, 0.03)


## The engine in this train that most needs water, or null.
func thirsty(t, below := LOW):
	var who = null
	for e in t.engines():
		if (not e.is_diesel or not fuel.taps.is_empty()) and e.water < below and (who == null or e.water < who.water):
			who = e
	return who


# --- what the crews ask ---------------------------------------------------

## Where they may fill this engine: [edge, place along it] for each.
func places(e) -> Array:
	return (fuel.taps if e != null and e.is_diesel else taps).map(func(t): return [t.edge, t.along, t.item])


## A train in need makes straight for water.
func desperate(t) -> bool:
	var e = thirsty(t, DRY)
	return e != null and not places(e).is_empty()


# --- every moment ---------------------------------------------------------

func run(delta: float) -> void:
	look -= delta
	if look < 0.0:
		look = 2.0
		_find()
	for e in game.engines:
		_use(e, delta)
	for id in arms:
		arms[id].for = null
	for t in game.railway.trains:
		if absf(t.speed) > 0.05 or t.held:
			if absf(t.speed) > 0.5 and game.engine() in t.cars:
				hinted = false
			continue
		for e in t.engines():
			_fill(t, e, delta)
	_hint()
	for id in arms:
		_swing(arms[id], delta)
	fuel.run(delta)
	_warn()
	_help(delta)
	for v in going.duplicate():
		v.body.global_position.y += 16.0 * delta
		if v.body.global_position.y > 46.0:
			going.erase(v)
			game.discard(v)


func _fill(t, e, delta: float) -> void:
	if e.is_diesel:
		fuel.fill(e)
		return
	if e.water > 0.985 or e.regulator > 0.02:
		return
	var tank = tank_of(e)
	for tap in taps:
		if not arms.has(tap.item) or arms[tap.item].for != null or _short_of(tank, tap) > REACH:
			continue
		if e.crew and e.water > 0.9 and arms[tap.item].out < 0.1:
			continue                  # not worth stopping for
		var a: Dictionary = arms[tap.item]
		a.for = tank
		a.tap = tap
		if a.out >= 1.0:
			var was: float = e.water
			e.water = minf(1.0, e.water + delta / FILL)
			if was < 0.985 and e.water >= 0.985:
				warned = 0
				if e == game.engine() and not e.crew:
					game.say("Full of water")
		return


const REACH := 4.0            # how far from it the lid, or the middle of the tank, may be


## How far along the line a tank is from a tap, by its lid or its middle, whichever is nearer.
func _short_of(tank, tap: Dictionary) -> float:
	var p: Vector3 = tank.body.global_position
	if absf(p.y - game.plan.rail_top - tap.at.y) > 2.0:
		return INF
	var q: Vector3 = tank.body.to_global(Vector3(tank.spec.get("filler", Vector3.ZERO).x, 0, 0))
	return minf(Vector2(p.x - tap.at.x, p.z - tap.at.z).length(), Vector2(q.x - tap.at.x, q.z - tap.at.z).length())


## You have stopped close to a tower or a pump, and nothing is happening: say why.
func _hint() -> void:
	var e = game.engine()
	if hinted or e.crew or e.wrecked or e.train == null or e.train.held or absf(e.train.speed) > 0.05 or e.water > 0.9:
		return
	var tank = tank_of(e)
	var best := 14.0
	var at = null
	for tap in (fuel.taps if e.is_diesel else taps):
		var d := _short_of(tank, tap)
		if d < best:
			best = d
			at = tap.at
	if at == null:
		return
	var it: String = "fuel" if e.is_diesel else "water"
	if best > (Fuelling.REACH if e.is_diesel else REACH):
		hinted = true
		var ahead: bool = e.body.to_local(at).x > e.body.to_local(tank.body.to_global(Vector3(tank.spec.get("filler", Vector3.ZERO).x, 0, 0))).x
		game.say("To take %s, draw %s a little, until the %s is beside it" % [it, "forward" if ahead else "back", "tender" if tank != e else "engine"])
	elif e.regulator > 0.02:
		hinted = true
		game.say("To take %s, shut the %s" % [it, "throttle" if e.is_diesel else "regulator"])


## The lid of its tank: on the nearer side, if it has one each side.
func _filler(a: Dictionary) -> Vector3:
	var f: Vector3 = a.for.spec.get("filler", Vector3(0, 3.4, 0))
	var side: float = signf(a.for.body.to_local(a.tap.pivot).z)
	return a.for.body.to_global(Vector3(f.x, f.y, f.z * side))


func _swing(a: Dictionary, delta: float) -> void:
	a.out = move_toward(a.out, 1.0 if a.for != null else 0.0, delta / 1.6)
	var to := Vector3(a.tap.at.x, 0, a.tap.at.z)
	if a.for != null:
		to = _filler(a)
	var flat := Vector2(to.x - a.tap.pivot.x, to.z - a.tap.pivot.z)
	var k := smoothstep(0.0, 1.0, a.out)
	a.node.position = a.tap.pivot
	a.node.rotation.y = lerp_angle(a.rest, -flat.angle(), k)
	a.node.scale = Vector3(lerpf(0.9, flat.length() / 5.0, k), 1, 1)
	var pouring: bool = a.for != null and a.out >= 1.0
	a.stream.visible = pouring
	if not pouring:
		return
	var top: Vector3 = a.node.to_global(Vector3(5.0, -1.2, 0))
	var low: float = to.y
	a.stream.global_position = Vector3(top.x, (top.y + low) / 2.0, top.z)
	a.stream.scale = Vector3(1.0 + 0.12 * sin(Time.get_ticks_msec() * 0.03), maxf(top.y - low, 0.1), 1.0 + 0.12 * cos(Time.get_ticks_msec() * 0.037))
	a.drip -= delta
	if a.drip <= 0.0:
		a.drip = 0.42
		var at := Vector3(top.x, low + 0.4, top.z)
		game.sounds._play("splash", game.near(at) - 18.0, randf_range(0.55, 0.8), at)
		for n in 2:
			game.plume.puff(at, Vector3(randf_range(-1.2, 1.2), randf_range(0.8, 1.8), randf_range(-1.2, 1.2)), 0.7, 0.16, 0.5, 0.0, 0.4, 0.0)


func _warn() -> void:
	var e = game.engine()
	if e.crew or e.train == null or e.wrecked:
		return
	if e.water <= 0.0 and warned < 2:
		warned = 2
		game.say("The tank is empty, and the engine has stopped. You can call for help" if e.is_diesel else "The water has run out, and the steam with it. You can call for help")
		game.sounds.touch("refuse")
	elif e.water < 0.2 and warned < 1:
		warned = 1
		game.say("Fuel is getting low. Stop beside the pump at the depot" if e.is_diesel else "Water is getting low. Stop beside a water tower")
	elif e.water > 0.3:
		warned = 0


# --- a rescue -------------------------------------------------------------

func stranded() -> bool:
	var e = game.engine()
	return e.water <= 0.0 and not e.crew and e.train != null and not e.wrecked and help.is_empty() and absf(e.train.speed) < 0.05 and arms.values().all(func(a): return a.for == null or a.for != tank_of(e))


## Another engine is set down a little way along the line, and comes up to couple on.
func call_help() -> bool:
	if not stranded():
		return false
	var t = game.engine().train
	_find()
	if taps.is_empty() or game.engine().is_diesel:             # nowhere on the layout to haul it to
		return _by_road()
	var best := []
	for front in [true, false]:
		var end: Array = t.end_at(front)
		for w in game.crew._ways(end[0], end[1], end[2]):
			if not game.crew._met(w, t).is_empty() and game.crew._met(w, t).values().any(func(m): return m[0] < 75.0):
				continue
			for h in w.hops:
				var l: float = game.plan.edges[h[0]].len
				var long: float = l - h[1] if h[2] > 0 else h[1]
				var from := maxf(h[3], 26.0)
				if h[3] > 90.0 or from + 15.0 > h[3] + long or game.hidden(game.plan.at(h[0], h[1] + (from + 7.0 - h[3]) * h[2])):
					continue
				if best.is_empty() or from < best[0]:
					best = [from, h, front, w]
	if best.is_empty():
		return _by_road()
	var h: Array = best[1]
	var near: float = h[1] + (best[0] - h[3]) * h[2]      # where its nearer end will be
	var v = game.make_vehicle("loco", randi_range(60, 99), "26272b")
	v.water = 1.0
	# nose towards the train it has come for
	var r = game.railway.Train.new(game.plan, [v], h[0], -h[2], near if h[2] < 0 else game.plan.edges[h[0]].len - near)
	r.held = true
	game.railway.trains.append(r)
	v.lift = 0.0
	v.lift_wait = 0.4
	var p: Vector3 = r.place(r.origins[0])
	v.lift_from = Transform3D(Basis(Vector3.UP, -r.heading(r.origins[0]).angle()), p + Vector3.UP * 30.0)
	for pick in best[3].picks:
		if pick[2] < h[3] + 0.1:
			game.set_points(pick[0], pick[1])
	help = {"engine": v, "stage": "coming", "time": 0.0, "for": game.engine()}
	game.say("Help is on its way")
	return true


func _by_road() -> bool:
	game.engine().water = 0.5
	warned = 0
	game.say("Somebody has driven out with fuel in cans" if game.engine().is_diesel else "No engine can help you, so they have sent water by road")
	return true


func _help(delta: float) -> void:
	if help.is_empty():
		return
	help.time += delta
	var v = help.engine
	var mine = help.for
	if not v in game.railway.vehicles or not mine in game.railway.vehicles or v.wrecked or mine.wrecked or v.train == null or mine.train == null:
		help = {}
		return
	match help.stage:
		"coming":
			if v.train.held:
				return
			if v.train == mine.train:
				help.stage = "hauling"
				help.time = 0.0
				v.reverser = 1.0
				v.crew = true
				game.crew.forget()
				return
			v.regulator = 0.0
			v.brake = 0.0
			v.train.vacuum = 21.0
			v.train.speed = move_toward(v.train.speed, HAUL, delta * 2.5)
			if help.time > 60.0:          # something has got in between
				_dismiss(v)
		"hauling":
			mine.regulator = 0.0
			mine.brake = 0.0
			if help.time > 300.0:         # it cannot get there, for whatever reason
				mine.water = maxf(mine.water, 0.5)
			if help.time > 300.0 and absf(v.train.speed) < 0.05 or mine.water >= 0.985 and absf(v.train.speed) < 0.05:
				var t = v.train
				var i: int = t.cars.find(v)
				if i == 0 and t.cars.size() > 1:
					game.railway.trains.append(t.cut(0))
				elif i > 0:
					game.railway.trains.append(t.cut(i - 1))
				game.choose(game.engines.find(mine))
				mine.pressure = maxf(mine.pressure, 120.0)
				game.say("Away you go again")
				_dismiss(v)


## Lifted off the table again, as it was set down.
func _dismiss(v) -> void:
	help = {}
	game.railway.trains.erase(v.train)
	v.crew = false
	v.train = null
	v.wrecked = true                # out of use, as far as anything else is concerned
	v.pressure = 0.0
	going.append(v)
