extends RefCounted
## The crews. They find their own work, ask the dispatcher for a path to it, and drive: a steady pace, a stop at each station, water in good
## time. They never choose their own way or settle who goes first: that is all in the path (see `dispatch.gd`).

const Scenery = preload("res://scripts/scenery.gd")
const Signals = preload("res://scripts/signals.gd")
const Dispatch = preload("res://scripts/dispatch.gd")
const Alpine = preload("res://scripts/alpine.gd")
const PACE := 11.0
const SNOW := 1                # what else may lie across the line
const SEA := 2
const LOOK := 130.0
var horizon := 600.0          # how far ahead they plan: further on a long line
const CLEAR := 3.4            # nearer than this, trains on neighbouring tracks would touch

var game
var wait := 0.0
var state := {}               # engine -> what its crew have in mind
var on := {}                  # edge -> what is standing on it or too near it
var spots := {}               # edge -> points along it, two centimetres apart, and the box they fill
var fresh := 0.0
var known := 0                # what the stations were when they were last looked for
var turn := 0                 # whose go it is to think
var signals                   # how the track is made up, and the signal posts
var dispatch                  # who goes where, and when
var stops := {}               # station -> where its platform is on the track


func _init(g) -> void:
	game = g
	signals = Signals.new(g)
	dispatch = Dispatch.new(g, self)


func run(delta: float) -> void:
	wait += delta
	if wait < 0.1:
		return
	delta = wait
	wait = 0.0
	clock += delta
	fresh -= delta
	if fresh < 0.0:                # the track may have been changed
		fresh = 0.5
		var now: Array = game.jobs.places("station").map(func(i): return [i.id, i.x, i.z, i.turn])
		if signals.measure() or now.hash() != known:
			known = now.hash()
			_measure()
	_survey()
	for e in state.keys():
		if not e in game.engines or e.train == null or not e.crew:
			state.erase(e)
	var who := []
	for t in game.railway.trains:
		if not t.held and _driver(t) != null:
			who.append(t)
	dispatch.run(delta, who)
	signals.run(delta)
	turn += 1
	for n in who.size():
		var t = who[n]
		if t in game.railway.trains and dispatch.plans.has(t):
			_drive(_driver(t), t, delta, posmod(turn, who.size()) == n)      # one of them looks for work at a time


# --- what they are about, in words --------------------------------------------

## What this train is doing just now, for the order slip by the cab.
func orders(t) -> String:
	if t == null or t.cars.any(func(c): return c.wrecked):
		return "Off the rails"
	if t.held:
		return "Being put on the track"
	var all: Array = t.engines()
	if all.is_empty():
		return "Waiting for an engine"
	var e = _driver(t)
	if e == null:
		var due := _errands(t)
		if due.is_empty():
			return "You have the engine"
		return "You have the engine. %s" % _errand(due[0][0], due[0][1])
	var s: Dictionary = state.get(e, {})
	if s.is_empty():
		return ("Starting the engine" if e.is_diesel else "Raising steam") if not e.boiler_ready() else "Getting ready"
	var still: bool = absf(t.speed) < 0.05
	if e.duty != "" and not e.called:
		if e.duty == "boxes":
			return "Standing by under the crane" if e.reverser == 0.0 else "Going back to the dock"
		return "Standing by at the depot" if e.reverser == 0.0 else "Going back to the depot"
	if e.duty != "" and e.stoked < 0.95:
		return "Starting the engine" if e.is_diesel else "Building up the fire"
	if game.upkeep.lifting(t):
		return "Lifting a train back on to the rails"
	if s.get("drink") != null:
		return "Filling up with fuel" if s.drink.is_diesel else "Filling up with water"
	if not s.task.is_empty() and is_instance_valid(s.task.wagon.body):
		var what: String = s.task.wagon.spec.get("carries", "goods")
		return ("Loading %s" if s.task.empty else "Unloading %s") % what
	if s.hold >= 0:
		return "At %s, for passengers" % game.jobs.title(s.hold)
	if still and s.wait_for != null and not s.wait_for.cars.is_empty():
		var o = s.wait_for.engines()
		if _driver(s.wait_for) == null:
			return "No. %d is standing in the way" % (o if not o.is_empty() else s.wait_for.cars)[0].number
		return "Waiting for No. %d to pass" % o[0].number
	if still and s.may.size() > 1 and s.may[1] == "tide":
		return "Waiting for the tide"
	if still and s.may.size() > 1 and s.may[1] in ["signal", "points"]:
		return "Waiting at a signal"
	if not game.upkeep.call_out(t).is_empty():
		return "Going to clear up the crash"
	if game.supply.desperate(t):
		return "Going for fuel" if game.supply.thirsty(t).is_diesel else "Looking for water"
	var goal := _goal_of(t)
	if goal.get("kind", "") == "job" and is_instance_valid(goal.wagon.body):
		return _errand(goal.wagon, game.scenery.items.get(goal.place, {}))
	var errands := _errands(t)
	if not errands.is_empty():
		if s.idle > 0 and not s.why.is_empty():              # they have looked, and there is no way there
			var place: String = game.jobs.title(s.why[0].id).to_lower()
			if s.why.size() > 2:
				return "Too long to reach the %s. Take some wagons off" % place
			var o = s.why[1]
			if o != null:
				return "Cannot reach the %s: No. %d is in the way" % [place, (o.engines()[0] if not o.engines().is_empty() else o.cars[0]).number]
			return "Can find no way to the %s" % place
		return _errand(errands[0][0], errands[0][1])
	if t.cars.any(func(c): return c.spec.has("seats")):
		var next: int = goal.place if goal.get("kind", "") == "station" and game.scenery.items.has(goal.place) else _next_stop(t, s)
		return "Next stop %s" % game.jobs.title(next) if next >= 0 else "Running through with passengers"
	if t.cars.any(func(c): return c.kind == "snowplough") and not game.alpine.heap.is_empty():
		return "Going to clear the mountain line"
	if t.cars.any(func(c): return c.kind == "snowplough"):
		return "Clearing the snow" if game.weather.snow > 0.05 else "Waiting for the snow"
	if t.cars.any(func(c): return c.kind == "ballast_hopper"):
		return "Mending the track"
	if t.cars.any(func(c): return c.kind == "grinding_coach"):
		return "Grinding the rails smooth"
	if t.cars.any(func(c): return c.kind == "steam_crane"):
		return "On call for breakdowns"
	if t.cars.any(func(c): return c.spec.has("carries")):
		return "No goods to carry just now"
	return "Running light"


func _errand(v, place: Dictionary) -> String:
	if place.is_empty():
		return "Working the goods"
	var what: String = v.spec.get("carries", "goods")
	return ("Fetching %s from the %s" if v.load.is_empty() else "Taking %s to the %s") % [what, Scenery.label(place.kind).to_lower()]


## The station it will come to next, as the points now lie, or -1.
func _next_stop(t, s: Dictionary) -> int:
	var e = _driver(t)
	var nose: Array = t.end_at(signf(e.reverser) * e.face > 0.0)
	var edge: int = nose[0]
	var x: float = nose[1]
	var out: int = nose[2]
	for hop in 30:
		var best := INF
		var who := -1
		for id in stops:
			var at: Array = stops[id]
			if at.size() < 3 or at[1] != edge or id == s.served or not game.scenery.items.has(id):
				continue
			var d: float = (at[2] - x) * out
			if d > 0.0 and d < best:
				best = d
				who = id
		if who >= 0:
			return who
		var to: Vector2i = game.plan.onward(Vector2i(edge, 1 if out > 0 else 0))
		if to.x < 0:
			return -1
		edge = to.x
		out = 1 if to.y == 0 else -1
		x = 0.0 if to.y == 0 else game.plan.edges[edge].len
	return -1


## Distance along the route from one spot to another, or INF if it is not reached.
func forget() -> void:
	state.clear()
	called.clear()
	signals.forget()
	dispatch.forget()
	known = 0
	fresh = 0.0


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


# --- working the jobs -----------------------------------------------------

## What there is for these wagons to do: [wagon, place].
func _errands(t) -> Array:
	var out := []
	if t.engines().any(func(e): return not e.duty in ["", "boxes"]):       # maintenance trains have work of their own
		return out
	var items: Dictionary = game.scenery.items
	for v in t.cars:
		if not v.spec.has("carries"):
			continue
		if v.load.is_empty():
			for c in game.jobs.calls:
				if c.cargo == v.spec.carries and c.loaded < c.n and items.has(c.from):
					out.append([v, items[c.from]])
		else:
			var job: Array = game.jobs.calls.filter(func(c): return c.id == v.load.get("job", -1))
			if not job.is_empty():
				if items.has(job[0].to):
					out.append([v, items[job[0].to]])
			else:
				for i in game.jobs.places("goods"):
					if v.load.cargo in Scenery.KINDS[i.kind].wants:
						out.append([v, i])
	return out


## If they have had work for a while and cannot get to it, the driver's own crew say why.
func _explain(e, s: Dictionary) -> void:
	if s.why.is_empty():
		s.idle = 0
		return
	s.idle += 1
	if e != game.engine() or s.idle % 20 != 5:       # after a quarter of a minute, then once a minute
		return
	var place: String = game.jobs.title(s.why[0].id)
	var o = s.why[1]
	if s.why.size() > 2:
		game.say("With this train the %s cannot reach the %s. Take some coaches or wagons off" % [s.why[2].spec.label.to_lower(), place])
	elif o == null or _driver(o) != null:
		game.say("The crew can find no way to the %s" % place)
	else:
		var who: String = "No. %d" % o.cars[0].number if o.engines().is_empty() else "No. %d" % o.engines()[0].number
		game.say("%s is standing in the way at the %s" % [who, place])


# --- looking ahead --------------------------------------------------------

## Where every train and wreck lies, as [distance along the edge, train or null, distance back
## along that train], for each edge. Anything close enough to foul the rails counts.
func _survey() -> void:
	var all := 0.0
	for id in game.plan.alive():
		all += game.plan.edges[id].len
	horizon = clampf(all * 0.6, 600.0, 1100.0)
	on = {}
	var things := []
	for t in game.railway.trains:
		var p: PackedVector3Array = t.spots()
		for i in p.size():
			things.append([Vector2(p[i].x, p[i].z), t, t.length * i / maxf(p.size() - 1, 1), p[i].y])
	for v in game.railway.vehicles:
		if v.wrecked:
			var c: Transform3D = v.body.global_transform
			for x in [-3.5, 0.0, 3.5]:
				var q: Vector3 = c * Vector3(x, 0, 0)
				things.append([Vector2(q.x, q.z), null, 0.0, q.y - game.plan.rail_top])
	var heap: Dictionary = game.alpine.heap
	if not heap.is_empty() and heap.gone < 0.0:
		for x in [-5.0, 0.0, 5.0]:
			var w: Vector2 = game.plan.heading(heap.edge, heap.along) * x
			things.append([Vector2(heap.at.x, heap.at.z) + w, null, 0.0, heap.at.y, SNOW])
	if game.tide.shut:                          # nobody sets out over the sands with the sea coming in
		for g in game.tide.gates:
			things.append([g[2], null, 0.0, game.plan.up(g[0], g[1]), SEA])
	for e in spots:
		on[e] = []
		var p: PackedVector2Array = spots[e][0]
		var box: Rect2 = spots[e][1]
		for thing in things:
			if not box.has_point(thing[0]):
				continue
			var k := 0
			while k < p.size():
				var d: float = p[k].distance_to(thing[0])
				if d < CLEAR and absf(game.plan.up(e, k * 2.0) - thing[3]) > 4.0:
					k += 1                                    # it is on the line above, or below
				elif d < CLEAR:
					on[e].append([k * 2.0, thing[1], thing[2], thing[4] if thing.size() > 4 else 0])
					k += 1
				else:
					k += maxi(1, int((d - CLEAR) / 2.0))      # nothing can be nearer than this


func _measure() -> void:
	spots.clear()
	stops.clear()
	for e in game.plan.alive():
		var p := PackedVector2Array()
		for k in int(game.plan.edges[e].len / 2.0) + 1:
			p.append(game.plan.at(e, k * 2.0))
		var box := Rect2(p[0], Vector2.ZERO)
		for q in p:
			box = box.expand(q)
		spots[e] = [p, box.grow(CLEAR)]
	for i in game.jobs.places("station"):
		var hit: Array = game.plan.nearest(Vector2(i.x, i.z) + Vector2(0, Scenery.KINDS[i.kind].snap).rotated(-i.turn), 1.5, 1 << 30, -1, i.y)
		if not hit.is_empty():
			stops[i.id] = hit
	dispatch.stations = {}
	for h in stops.values():
		dispatch.stations[signals.chain_of.get(h[1], -1)] = true


## Every way on from here, through either side of each set of points, for about one lap:
## { "hops": [edge, from, direction, distance], "picks": facing points, "merges": points met from
## behind, "dead": distance to the end of the line }.
## The nearest track is looked at first, and once there are two ways to the same place a good way off, others that
## lead there too are left out: or the loops and sidings close by would use up all the ways there are room for, and the
## line that leads out of them would never be thought of.
func _ways(edge: int, x: float, out: int) -> Array:
	var found := []
	var open := [[0.0, {"hops": [], "picks": [], "merges": [], "dead": INF}, edge, x, out]]
	var seen := {}
	while not open.is_empty() and found.size() < 48:
		var k := 0
		for i in range(1, open.size()):
			if open[i][0] < open[k][0]:
				k = i
		var now: Array = open[k]
		open.remove_at(k)
		var gone: float = now[0]
		var so_far: Dictionary = now[1]
		edge = now[2]
		x = now[3]
		out = now[4]
		var place := Vector2i(edge, out)
		if gone > 260.0 and seen.get(place, 0) >= 2:
			continue
		seen[place] = seen.get(place, 0) + 1
		so_far.hops.append([edge, x, out, gone])
		gone += game.plan.edges[edge].len - x if out > 0 else x
		var end := Vector2i(edge, 1 if out > 0 else 0)
		var tos: Array = game.plan.links[end]
		if tos.is_empty():
			so_far.dead = gone
		if tos.is_empty() or gone >= horizon:
			found.append(so_far)
			continue
		for i in tos.size():
			var to: Vector2i = tos[i]
			var next := so_far
			if tos.size() > 1:
				next = {"hops": so_far.hops.duplicate(), "picks": so_far.picks.duplicate(), "merges": so_far.merges.duplicate(), "dead": INF}
				next.picks.append([end, i, gone])
			if game.plan.links[to].size() > 1:
				next.merges.append([to, end, gone])
			open.append([gone, next, to.x, 0.0 if to.y == 0 else game.plan.edges[to.x].len, 1 if to.y == 0 else -1])
	return found


## The first place each other train is met with on a way: train (or null for a wreck) ->
## [distance, coming towards us?].
func _met(way: Dictionary, t) -> Dictionary:
	var met := {}
	for h in way.hops:
		for o in on.get(h[0], []):
			if o[3] == SEA and game.tide.astride(t):
				continue
			if o[1] == t or o[3] == SNOW and Alpine.ploughs(t, _going(t) >= 0.0):      # snow is nothing to a plough
				continue
			var d: float = h[3] + (o[0] - h[1]) * h[2]
			if d < h[3] - 0.5 or met.has(o[1]) and met[o[1]][0] <= d:
				continue
			var facing := false
			if o[1] != null:
				var go := _going(o[1])
				facing = go != 0.0 and (o[1].heading(o[2]) * go).dot(game.plan.heading(h[0], o[0]) * h[2]) < 0.0
			met[o[1]] = [d, facing, o[3]]
	return met


## Which way a train is going, or means to: 1 for its front, -1 for its back, 0 if it is only standing.
func _going(t) -> float:
	if t.speed != 0.0:
		return signf(t.speed)
	for e in t.engines():
		if e.crew and e.reverser != 0.0:
			return signf(e.reverser) * e.face
	return 0.0


func _driver(t):
	if t == null:
		return null
	for e in t.engines():
		if e.crew and e.boiler_ready():
			return e
	return null


# --- what to do next --------------------------------------------------

var called := {}              # station -> when a train last stood at it
var clock := 0.0


## Where a train is going, as it was asked for.
func _goal_of(t) -> Dictionary:
	var p = dispatch.plans.get(t)
	return p.gate.goal if p != null and not p.gate.is_empty() and not p.gate.done else {}


## What this train might do, the most pressing first. Each is [the places that would do, whether it must end somewhere out of the way, what
## it costs to turn round on the line, in seconds].
func _wants(e, t, s: Dictionary) -> Array:
	var out := []
	var coaches: bool = t.cars.any(func(c): return c.spec.has("seats"))
	# maintenance trains, and what stops everything else
	var crash: Array = game.upkeep.call_out(t)
	if not crash.is_empty():
		return [[_near_to(crash[1], crash[2], 80.0), false, 12.0]]
	if e.duty != "" and not e.called:
		var road := _road_home(e)
		return [[[dispatch.goal_on(road[1], road[2], 0.0, {"lead": true, "slack": 6.0, "home": true, "kind": "home"})], true, 25.0]] if not road.is_empty() else []
	if e.duty == "ballast":
		var worst: Array = game.upkeep.worst(ENOUGH)
		return [[_near_to(worst[0], worst[1], 0.0), true, 25.0]] if not worst.is_empty() else []
	if e.duty == "grind":
		var rough: Array = game.grinding.goal(t)
		return [[_near_to(rough[0], rough[1], 0.0), true, 25.0]] if not rough.is_empty() else []
	var heap: Dictionary = game.alpine.heap
	if not heap.is_empty() and t.cars.any(func(c): return c.kind == "snowplough"):
		return [[_near_to(heap.edge, heap.along, 0.0), false, 25.0]]
	if game.supply.desperate(t):
		var dry = game.supply.thirsty(t)
		var back: float = t.origins[t.cars.find(game.supply.tank_of(dry))]
		out.append([game.supply.places(dry).map(func(g): return dispatch.goal_on(g[0], g[1], back, {"id": g[2], "dwell": 20.0, "kind": "water"})), true, 60.0 if coaches else 25.0])
	if s.rest <= 0.0:
		var jobs := _work_for(t)
		if not jobs.is_empty():
			out.append([jobs, true, 25.0])
	if coaches:
		out.append([_calls(e, t, s), true, 90.0])
	elif e.duty == "":
		out.append([_stroll(t), true, 40.0])
	elif e.duty == "plough":                         # up and down, until the line is clear of snow
		out.append([_stroll(t), true, 40.0])
	return out


## A place, and others short of it, for when it cannot be reached itself.
func _near_to(edge: int, x: float, far: float) -> Array:
	var out := [dispatch.goal_on(edge, x, 0.0, {"lead": true, "slack": 30.0, "kind": "spot"})]
	var p: Vector2 = game.plan.at(edge, x)
	if far > 0.0:
		for o in game.plan.alive():
			for d in range(4, int(game.plan.edges[o].len), 14):
				var off: float = game.plan.at(o, d).distance_to(p)
				if off < far:
					out.append(dispatch.goal_on(o, d, 0.0, {"lead": true, "slack": 30.0, "kind": "spot", "pen": off * 2.0, "id": o * 100 + d / 14}))
	return out


## The loading and unloading there is to do, as places to stand.
func _work_for(t) -> Array:
	var out := []
	var aboard: Array = t.cars.filter(func(v): return v.spec.has("carries") and not v.load.is_empty()).map(func(v): return v.load.cargo)
	var n := 0
	for a in _errands(t):
		var i: Dictionary = a[1]
		var spot: Vector2 = Vector2(i.x, i.z) + Vector2(0, Scenery.KINDS[i.kind].get("snap", 1.9)).rotated(-i.turn)
		var hit: Array = game.plan.nearest(spot, 2.5, 1 << 30, -1, i.y)
		if hit.is_empty():
			continue
		var pen := 0.0
		if a[0].load.is_empty() and aboard.any(func(c): return c != a[0].spec.carries):
			pen += 50.0                               # what is on the train already goes first
		if dispatch.plans.keys().any(func(o): return o != t and _goal_of(o).get("kind", "") == "job" and _goal_of(o).place == i.id):
			pen += 90.0                               # there is somebody on the way to it
		n += 1
		out.append(dispatch.goal_on(hit[1], hit[2], t.origins[t.cars.find(a[0])], {"id": n, "pen": pen, "dwell": 30.0, "kind": "job", "wagon": a[0], "place": i.id,
			"slack": Scenery.KINDS[i.kind].reach + game.jobs.ALONG - 1.0}))
	return out


## Stations to call at next. The one that has gone longest without a train is wanted most, and nobody else should be on the way to it, so that
## they spread out over the whole railway.
func _calls(e, t, s: Dictionary) -> Array:
	var seats: Array = range(t.cars.size()).filter(func(i): return t.cars[i].spec.has("seats"))
	var mid: float = (t.origins[seats[0]] + t.origins[seats[-1]]) / 2.0
	var riders := {}
	for c in t.cars:
		for d in c.riders:
			riders[d] = riders.get(d, 0) + c.riders[d]
	var could := []
	for id in stops:
		if stops[id].size() < 3 or not game.scenery.items.has(id):
			continue
		var i: Dictionary = game.scenery.items[id]
		var who: int = game.jobs.head(i)
		var worth: float = minf(clock - called.get(who, -240.0), 1800.0) + 12.0 * riders.get(who, 0)
		if game.Fair.within(game.land, Vector2(i.x, i.z)) or game.land.table_at(Vector2(i.x, i.z)) == game.Downtown.PLACE:
			worth += 240.0                            # everybody likes an outing to the gardens, or to town
		if s.served >= 0 and _same(id, s.served):
			worth -= 300.0                            # only if there is nowhere else
		if dispatch.plans.keys().any(func(o): return o != t and _goal_of(o).get("kind", "") == "station" and _same(_goal_of(o).place, id)):
			worth -= 500.0
		could.append([worth, id])
	could.sort_custom(func(a, b): return a[0] > b[0])
	var out := []
	for c in could:
		var g: Dictionary = dispatch.goal_on(stops[c[1]][1], stops[c[1]][2], mid, {"id": c[1], "pen": (could[0][0] - c[0]) * 0.4, "dwell": Dispatch.DWELL, "kind": "station", "place": c[1]})
		if s.served >= 0 and _same(c[1], s.served):
			g.again = true
		out.append(g)
	return out


func _same(a: int, b: int) -> bool:
	var i: Dictionary = game.scenery.items
	return a == b or i.has(a) and i.has(b) and game.jobs.head(i[a]) == game.jobs.head(i[b])


## No work: a run to somewhere else, for the sake of it.
func _stroll(t) -> Array:
	var all: Array = dispatch.aside(t)
	all.shuffle()
	for g in all:
		g.dwell = 25.0
		g.again = true
		g.kind = "stroll"
	return all.slice(0, 4)


## Somebody with nothing to do just now, who could be asked to move over.
func _idle(o) -> bool:
	var e = _driver(o)
	var s: Dictionary = state.get(e, {})
	var p = dispatch.plans[o]
	return not s.is_empty() and p.runs.size() - 1 == p.r and p.runs[p.r].end - p.pos < 3.0 and s.hold < 0 and s.task.is_empty() and s.get("drink") == null and e.reverser != 0.0 and not game.upkeep.lifting(o)


## See that the train has somewhere to go.
func _think(e, t, s: Dictionary) -> void:
	var p = dispatch.plans[t]
	if not s.task.is_empty() or s.get("drink") != null or game.upkeep.lifting(t):
		return
	var goal := _goal_of(t)
	if not goal.is_empty() and not s.get("ask", false):
		# has it been called off, or is there something more pressing?
		var off: bool = goal.kind == "job" and not _errands(t).any(func(a): return a[0] == goal.wagon and a[1].id == goal.place)
		off = off or goal.kind in ["job", "station", "stroll"] and game.supply.desperate(t)
		off = off or goal.kind == "stroll" and not _errands(t).is_empty() and s.rest <= 0.0
		off = off or (e.duty != "" and not e.called) != (goal.kind == "home") and e.duty != ""
		off = off or goal.kind != "spot" and not game.upkeep.call_out(t).is_empty()
		if not off:
			if p.by != null and absf(t.speed) < 0.1 and s.waited > 8.0 and clock > s.get("again", 0.0):      # kept waiting: is there a better way?
				s.again = clock + 9.0
				for w in _wants(e, t, s):
					if w[0].any(func(g): return g.get("kind", "") == goal.kind):
						dispatch.better(t, w[0], w[1], w[2])
						break
			return
	if clock < s.get("next", 0.0):
		return
	s.ask = false
	s.next = clock + 2.5
	var wants := _wants(e, t, s)
	for k in wants.size():
		var w: Array = wants[k]
		if w[0].is_empty():
			continue
		if dispatch.give(t, w[0], w[1], w[2], 8.0 if s.hold >= 0 else 0.0):
			s.idle = 0
			s.why = []
			s.failed = 0
			return
		if w[0][0].get("kind", "") == "job":
			_ask_why(t, s, w[0])
		if clock > s.get("push", 0.0):
			s.push = clock + 6.0
			if dispatch.make_way(t, w[0], _idle, w[2]):
				s.next = clock + 0.5
				return
	# nowhere to go just now. If it is in the way where it is, it had better move; and if it has been long, anywhere will do
	s.failed = s.get("failed", 0) + 1
	s.next = clock + 2.5
	if s.failed > 2 and e.duty == "" and not wants.is_empty() and p.runs[-1].end - p.pos < 3.0:
		if not dispatch.give(t, dispatch.aside(t), true, 20.0) and s.failed > 6:
			for w in wants:
				if dispatch.give(t, w[0], false, w[2]):
					s.failed = 0
					return


## They have work and cannot get to it. Is it somebody in the way, or is the train too long?
func _ask_why(t, s: Dictionary, goals: Array) -> void:
	s.idle += 1
	if s.idle % 8 != 2:
		_explain(_driver(t), s)
		return
	var place: Dictionary = game.scenery.items.get(goals[0].place, {})
	if place.is_empty():
		return
	var o = dispatch.hit
	s.why = [place, o if o != null and _driver(o) == null else null]
	if s.why[1] == null and dispatch.could(t, goals, false):
		s.why = []                                   # only other trains, and they will move
	elif s.why[1] == null and dispatch.could(t, goals, true):
		s.why = [place, null, goals[0].wagon]


# --- on call ------------------------------------------------------------------------

## The end of the road where a maintenance train lives, as a place on the track, or [].
func _road_home(e) -> Array:
	if e.home == Vector2.INF:
		return []
	var hit: Array = game.plan.nearest(e.home, 3.0)
	if hit.is_empty():
		return []
	var l: float = game.plan.edges[hit[1]].len
	return [hit[0], hit[1], clampf(hit[2], 2.0, l - 2.0)]


## Is there something for it to do out on the line?
func _wanted(e) -> bool:
	match e.duty:
		"boxes":                                  # the box train, which lives under the crane at the dock
			return e.train != null and not _errands(e.train).is_empty()
		"plough":
			return not game.alpine.heap.is_empty() or game.weather.snow > 0.3 and game.upkeep.unswept() > (0.25 if e.called else 0.6)
		"breakdown":
			return game.railway.is_wrecked()
		"ballast":
			return not game.upkeep.worst(ENOUGH if e.called else 0.9).is_empty()
		"grind":
			return game.grinding.due(e.called)
	return false


const ENOUGH := 0.65          # wear that the ballast train goes looking for; it mends less than that in passing
const CALLS := {"plough": "The snowplough has been called out", "breakdown": "The breakdown train has been called out", "ballast": "The ballast train is going out to mend the track",
	"grind": "The rail grinder is going out"}


## Waiting at home until there is a call. True while it should stand still.
func _standing_by(e, t, s: Dictionary, delta: float) -> bool:
	var due := _wanted(e)
	if due != e.called:
		s.turn_out = s.get("turn_out", 0.0) + delta
		if s.turn_out > 2.0:
			s.turn_out = 0.0
			e.called = due
			s.ask = true
			if due and CALLS.has(e.duty):
				game.say(CALLS[e.duty])
				game.sounds.toot(e)
	else:
		s.turn_out = 0.0
	if e.called:
		e.stoked = minf(1.0, e.stoked + delta / 6.0)
		if e.stoked < 0.95 and absf(t.speed) < 0.1:          # raising steam
			e.regulator = 0.0
			e.brake = 0.7
			return true
		return false
	var road := _road_home(e)
	if road.is_empty():
		return false
	var there := false
	for front in [true, false]:
		var end: Array = t.end_at(front)
		there = there or end[0] == road[1] and absf(end[1] - road[2]) < 7.0
	if not there or absf(t.speed) > 0.5:
		return false
	e.regulator = 0.0
	e.brake = 0.7
	e.reverser = 0.0
	e.stoked = maxf(0.0, e.stoked - delta / 15.0)
	e.water = minf(1.0, e.water + delta * 0.02)        # kept in steam, with a full tank
	s.wait_for = null
	s.stuck = 0.0
	return true


func _drive(e, t, delta: float, think: bool) -> void:
	if not state.has(e):
		state[e] = {"served": -1, "wait": 0.0, "stuck": 0.0, "hold": -1, "wait_for": null, "waited": 0.0, "may": [], "task": {}, "why": [], "idle": 0, "linger": 0.0, "rest": 0.0}
	var s: Dictionary = state[e]
	if e.duty != "" and _standing_by(e, t, s, delta):
		return
	s.rest = maxf(0.0, s.rest - delta)
	var path = dispatch.plans[t]
	if dispatch.arrived(t):
		if path.gate.goal.get("kind", "") == "job" and s.task.is_empty():
			s.task = {"wagon": path.gate.goal.wagon, "empty": path.gate.goal.wagon.load.is_empty(), "time": 0.0}
		elif path.gate.goal.get("kind", "") != "stroll" or path.gate.get("left", 0.0) <= 3.0:
			path.gate.done = true
	if not s.task.is_empty():                # alongside the dock
		s.task.time += delta
		var v = s.task.wagon
		if absf(t.speed) < 0.05 and v in t.cars and v.load.is_empty() == s.task.empty and s.task.time < (200.0 if v.spec.get("carries", "") == "boxes" else 26.0):
			e.regulator = 0.0
			e.brake = 0.35
			s.stuck = 0.0
			return
		s.rest = 0.0 if s.task.time < 26.0 or v in t.cars and v.load.is_empty() != s.task.empty else 12.0
		s.task = {}
		if not path.gate.is_empty():
			path.gate.done = true
	if game.upkeep.lifting(t):              # the crane is at work
		e.regulator = 0.0
		e.brake = 0.6
		s.stuck = 0.0
		return
	if think:
		_think(e, t, s)
		path = dispatch.plans[t]
	if dispatch.at_turn(t):
		dispatch.turn(t)
	var front: bool = path.runs[path.r].front
	var way_: float = 1.0 if front == (e.face > 0) else -1.0
	if signf(e.reverser) != way_:
		if absf(t.speed) > 0.05:
			e.regulator = 0.0
			e.brake = 0.5
			return
		e.reverser = way_ * maxf(absf(e.reverser), 1.0)
	# as far as it has leave to go, and never up to anything that it can see on the line
	var may: Array = dispatch.authority(t)
	var met := _met(dispatch.way(t), t)
	for o in met:
		var gap: float = met[o][0] - 11.0
		if gap < may[0]:
			may = [gap, "tide" if met[o][2] == SEA else "facing" if met[o][1] else "behind", o]
	s.may = may
	s.wait_for = may[2] if may[1] != "leg" and may[0] < 60.0 else null
	var room: float = may[0]
	if s.wait_for != null:
		s.waited += delta
	else:
		s.waited = 0.0
	# stations, for a train with seats: bring the middle of the coaches to the middle of the platform
	var coaches: Array = range(t.cars.size()).filter(func(i): return t.cars[i].spec.has("seats"))
	var stopping := false
	if not coaches.is_empty():
		var mid: float = (t.origins[coaches[0]] + t.origins[coaches[-1]]) / 2.0
		var p: Vector2 = t.behind(mid)
		var here: Array = game.plan.nearest(p, 1.0, 1 << 30, -1, t.place(mid).y)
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
				var st: Array = stops.get(i.id, [])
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
						called[game.jobs.head(i)] = clock
						s.hold = -1
						s.wait = 0.0
						game.sounds.toot(e)
	# water, in good time
	if s.get("drink") != null:
		if not is_instance_valid(s.drink.body) or not s.drink in t.cars or s.drink.water > 0.985 and not game.supply.fuel.busy(s.drink) or game.supply.places(s.drink).is_empty():
			s.drink = null
		else:
			room = 0.0
			stopping = true
	else:
		var dry = game.supply.thirsty(t, game.supply.LOW if s.task.is_empty() and _goal_of(t).get("kind", "") != "job" else game.supply.DRY)
		if dry != null:
			var tank = game.supply.tank_of(dry)
			var back: float = t.origins[t.cars.find(tank)]
			var q: Vector2 = t.behind(back)
			var on_: Array = game.plan.nearest(q, 1.0, 1 << 30, -1, t.place(back).y)
			if not on_.is_empty():
				var ahead: Vector2 = t.heading(back) * (1.0 if front else -1.0)
				var out_ := 1 if game.plan.heading(on_[1], on_[2]).dot(ahead) > 0.0 else -1
				for tap in game.supply.places(dry):
					var d := _to(on_[1], on_[2], out_, tap[0], tap[1])
					if d < room:
						room = d
						stopping = true
					if on_[1] == tap[0] and absf(on_[2] - tap[1]) < 2.6 and absf(t.speed) < 2.5:
						s.drink = dry
						room = 0.0
						stopping = true
	# Never away while the guard is down on the platform, whatever it was that we stopped for.
	if absf(t.speed) < 0.05 and not game.guards.ready(t) and s.linger < 60.0:
		s.linger += delta
		room = 0.0
		stopping = true
	elif absf(t.speed) > 1.0:
		s.linger = 0.0
	var cap := minf(PACE, minf(game.upkeep.pace(t, front), game.grinding.pace(t, front)))
	var pace := minf(cap, sqrt(maxf(0.0, room - 0.3) * 5.0))
	var v := absf(t.speed)
	if pace >= 0.4:
		s.stuck = 0.0
	if pace < 0.4:
		e.regulator = 0.0
		e.brake = 0.35
		s.stuck = s.stuck + delta if v < 0.05 and not stopping and may[1] != "leg" else 0.0
		return
	# What it takes to hold this speed here is known from the weight, the slope and the speed. A good driver
	# sets the regulator for that and leaves it alone, and only moves it when something has really changed.
	var climb: float = t.slope() * (1.0 if front else -1.0) * t.GRAVITY
	var closing := pace < cap - 0.05                 # coming up to somewhere it has to stop or slow down
	if t.speed * (1.0 if front else -1.0) < -0.3:     # running back: stop first
		e.regulator = 0.0
		e.brake = 0.5
		return
	if v > pace + 0.5:                                # the brake is never spared
		e.regulator = 0.0
		e.brake = clampf((v - pace) * 0.22, 0.0, 0.7)
		s.set = 0.0
		return
	e.brake = 0.0
	# Wheels that spin hardly pull at all. Shut off until they bite, and then open up again with a lighter hand.
	var most: float = minf(0.7 * game.upkeep.grip(e), s.get("bite", 1.0))
	s.bite = minf(1.0, s.get("bite", 1.0) + delta * 0.008)
	if e.slip > 0.0:
		if s.get("spun", 0.0) <= 0.0:
			s.bite = maxf(minf(e.regulator, most) * 0.9, clampf(climb, 0.0, 9.0) * t.mass() / e.spec.pull * 1.08 + 0.03)
		s.spun = 0.4
		s.set = 0.0
		e.regulator = move_toward(e.regulator, 0.0, delta * 3.0)
		return
	s.spun = s.get("spun", 0.0) - delta
	var change := clampf((pace - v) * 0.30, -0.5, 1.2)
	var push: float = (0.15 + 0.004 * v * v + climb + change) * t.mass() / (e.spec.pull * maxf(1.0 - v / t.TOP_SPEED, 0.2))
	var want := clampf(push / pow(absf(e.reverser), 0.6), 0.0, most)
	if closing and v > pace * 0.85 and climb < 0.1:   # shut off and roll in, but never on a hill, or it would roll back
		want = 0.0
	if v < minf(1.5, pace * 0.85):                    # getting away takes a good pull, however little is needed after
		want = clampf(maxf(want, 0.16 + t.mass() / 700.0 + maxf(climb, 0.0) * t.mass() / e.spec.pull * 1.25), 0.0, most)
	if absf(want - s.get("set", 0.0)) > 0.05 or want == 0.0:
		s.set = want
	e.regulator = move_toward(e.regulator, s.set, delta * (0.5 if s.set == 0.0 or v < 2.0 or climb > 0.1 else 0.16))
