extends RefCounted
## Drives an engine without the player. The crew keep a steady pace, stop at stations and turn back
## at the end of the line. They look about a lap ahead, set their own points, go round a train that
## is standing in the way if there is another track, and where the line is single they wait in the
## loop for a train coming the other way and take turns with it. If they still meet nose to nose,
## the one with more room behind it backs away.
##
## With wagons on, they work the jobs on the board. A trip is a list of legs: run until the leading
## end is at a certain spot, then go back the other way, and so on to the loading dock. Only one
## train at a time may do this in any one part of the railway, the one that has waited longest; the rest
## keep out of its way.

const Scenery = preload("res://scripts/scenery.gd")
const Signals = preload("res://scripts/signals.gd")
const Controller = preload("res://scripts/control.gd")
const Alpine = preload("res://scripts/alpine.gd")
const PACE := 11.0
const SNOW := 1                # what else may lie across the line
const SEA := 2
const LOOK := 130.0
var horizon := 600.0          # how far ahead they plan: further on a long line
const APART := 170.0          # sidings at least this far from each other can be worked at the same time
const CLEAR := 3.4            # nearer than this, trains on neighbouring tracks would touch

var game
var wait := 0.0
var leaves := {}              # engines with the signalman's leave to shunt -> how long they have had it
var state := {}               # engine -> what its crew have in mind
var on := {}                  # edge -> what is standing on it or too near it
var spots := {}               # edge -> points along it, two centimetres apart, and the box they fill
var shorts := {}              # points -> how far short of them is clear
var fresh := 0.0
var known := 0                # what the track was like when it was last measured
var turn := 0                 # whose go it is to think
var signals                   # who has the road over each junction
var control                   # who sees to it that they fit in with each other
var stops := {}               # station -> where its platform is on the track


func _init(g) -> void:
	game = g
	signals = Signals.new(g)
	control = Controller.new(g, self)


func run(delta: float) -> void:
	wait += delta
	if wait < 0.1:
		return
	delta = wait
	wait = 0.0
	clock += delta
	if not game.railway.trains.any(func(t): return _driver(t) != null):
		return
	fresh -= delta
	if fresh < 0.0:                # the track may have been changed
		fresh = 0.5
		var now: Array = game.jobs.places("station").map(func(i): return [i.id, i.x, i.z, i.turn])
		for e in game.plan.alive():
			now.append([e, game.plan.edges[e].len, game.plan.edges[e].pts[0], game.plan.edges[e].pts[-1]])
		if now.hash() != known:
			known = now.hash()
			maps.clear()
			_measure()
			signals.measure()
			control.forget()
	_survey()
	signals.run(delta)
	control.run(delta)
	turn += 1
	var n := 0
	var many: int = game.railway.trains.filter(func(t): return _driver(t) != null).size()
	for e in state.keys():
		if not e in game.engines or e.train == null or not e.crew:
			state.erase(e)
		elif state[e].wish > 0.0 and _errands(e.train).is_empty():
			state[e].wish = 0.0
	for t in game.railway.trains:
		if t.held:
			continue
		var driven := false
		for e in t.engines():
			if e.crew and not driven and e.boiler_ready():
				_drive(e, t, delta, posmod(turn, many) == n)      # one of them plans at a time
				n += 1
				driven = true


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
	if not s.trip.is_empty() and s.has("goal") and is_instance_valid(s.goal[0].body):
		return _errand(s.goal[0], game.scenery.items.get(s.goal[1], {}))
	var errands := _errands(t)
	if not errands.is_empty() and s.trip.is_empty():
		if s.idle > 0 and not s.why.is_empty():              # they have looked, and there is no way there
			var place: String = game.jobs.title(s.why[0].id).to_lower()
			if s.why.size() > 2:
				return "Too long to reach the %s. Take some wagons off" % place
			var o = s.why[1]
			if o != null:
				return "Cannot reach the %s: No. %d is in the way" % [place, (o.engines()[0] if not o.engines().is_empty() else o.cars[0]).number]
			return "Can find no way to the %s" % place
		var after = _before(e)
		if after != null:
			return "After No. %d: %s" % [after.number, _errand(errands[0][0], errands[0][1]).to_lower()]
		return _errand(errands[0][0], errands[0][1])
	if t.cars.any(func(c): return c.spec.has("seats")):
		var next := _next_stop(t, s)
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
	maps.clear()
	called.clear()
	leaves.clear()
	signals.forget()
	control.forget()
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


## Is the siding at the end of this way already somebody's? Two trains cannot pass in one, so the
## second must not follow the first in, but come back later. Gives the train, or null.
func _taken(way: Dictionary, d: float, t):
	if way.dead >= horizon:
		return null
	var mouth := 0.0
	for p in way.picks:
		if p[2] < d:
			mouth = p[2]
	for h in way.hops:
		if h[3] > mouth - 0.1 and h[3] < d:
			for o in game.railway.trains:
				if o != t and o.segs.any(func(q): return q[0] == h[0]):
					return o
	var edge: int = _spot(way, d)[0]
	for e in state:
		if e.train == null or e.train == t or state[e].trip.is_empty() or state[e].trip[-1].is_empty():
			continue
		if state[e].trip[-1][0] == edge:
			return e.train                        # on its way there already
	return null


## The shortest way to do any of them, allowing for running past points and setting back.
func _choose(t, front: bool, s: Dictionary) -> Dictionary:
	var spots_for := {}
	var jobs := []
	var e = _driver(t)
	for a in _errands(t):
		var i: Dictionary = a[1]
		if _busy_near(e, i):
			continue
		if not spots_for.has(i.id):
			var p: Vector2 = Vector2(i.x, i.z) + Vector2(0, Scenery.KINDS[i.kind].get("snap", 1.9)).rotated(-i.turn)
			spots_for[i.id] = game.plan.nearest(p, 2.5, 1 << 30, -1, i.y)
		if not spots_for[i.id].is_empty():
			jobs.append([a[0], i, spots_for[i.id]])
	s.why = []
	if jobs.is_empty():
		return {}
	var a: Array = t.end_at(front)
	var b: Array = t.end_at(not front)
	# where the leading end is, which end that is, the cost so far, and the legs before this one
	var starts := [[a, front, 0.0, []], [b, not front, 45.0, [[]]]]
	if control.sent_back(t) or signals.followed(t) != null:      # somebody is getting out of its way, or it out of theirs: not round again
		starts.pop_back()
	var aboard: Array = jobs.filter(func(j): return not j[0].load.is_empty()).map(func(j): return j[0].load.cargo)
	var seen := {}
	var best := {}
	var least := INF
	s.why = [jobs[0][1], null]
	for depth in 3:
		var after := []
		for st in starts:
			for w in _ways(st[0][0], st[0][1], st[0][2]):
				var met := _met(w, t)
				var wall := INF
				for o in met:
					if _driver(o) == null:
						wall = minf(wall, met[o][0] - 1.0)
				for j in jobs:
					var here := _along(w, j[2][1], j[2][2])
					if here == INF:
						continue
					var n: int = t.cars.find(j[0])
					var want: float = here + (t.origins[n] if st[1] else t.length - t.origins[n])
					var d := minf(want, w.dead - 3.4)
					# as near as the buffers allow, so long as the engine at least is alongside
					if want - d > Scenery.KINDS[j[1].kind].reach + game.jobs.ALONG - 1.0 or d - here > t.length + 4.0 or d < here - 4.0 or d < 0.0:
						if want > w.dead - 3.4 and s.why[1] == null:
							s.why = [j[1], null, j[0]]      # the buffers are in the way
						continue
					var by = _taken(w, d, t)
					if by != null or d > wall:
						for o in met:
							if by == null and o != null and _driver(o) == null and met[o][0] <= d + 1.0:
								by = o
						s.why = [j[1], by]
						continue
					var cost: float = st[2] + d
					if j[0].load.is_empty() and aboard.any(func(c): return c != j[0].spec.carries):
						cost += 500.0                 # what is on the train already goes first
					for o in met:
						if met[o][1] and met[o][0] < d:
							cost += 250.0                 # there is a train coming, or waiting, on that road
					if not st[3].is_empty() and not st[3][0].is_empty():
						var turns_in: int = signals.chain_of.get(st[3][0][0], -1)       # not where somebody is to come along behind
						if turns_in >= 0 and signals._users(turns_in, t).any(func(u): return not u[2]):
							cost += 400.0
					if cost < least:
						least = cost
						best = {"legs": st[3] + [_spot(w, d)], "wagon": j[0], "place": j[1].id}
				for m in w.merges:
					var clear: float = m[2] + t.length + 5.0
					var key := [m[0], m[1], st[1]]
					if clear > w.dead - 3.4 or clear > wall or clear > horizon - 2.0 or seen.has(key):
						continue
					seen[key] = true
					var to: Vector2i = m[0]
					var l: float = game.plan.edges[to.x].len
					var tail := _spot(w, m[2] + 5.0)
					var back: Array = _spot(w, clear)
					var far: float = clear + (900.0 if nowhere.has(Vector2i(back[0], back[2])) else 0.0)       # only if there is nowhere else to set back from
					after.append([[tail[0], tail[1], -tail[2]], not st[1], st[2] + far + 45.0, st[3] + [_spot(w, clear) + [m[0]]]])      # and the points it will set back through
		starts = after
	return best


## The place a distance along a way: [edge, distance along it, direction].
func _spot(way: Dictionary, d: float) -> Array:
	var h: Array = way.hops[0]
	for k in way.hops:
		if k[3] <= d:
			h = k
	return [h[0], h[1] + (d - h[3]) * h[2], h[2]]


## Decide on a trip if there is none, and see to it when a leg is done. True while standing to load.
func _work(e, t, s: Dictionary, front: bool, delta: float) -> bool:
	s.rest -= delta
	if leaves.has(e) and s.task.is_empty() and game.supply.desperate(t):      # the job can wait, and water cannot
		_done(e, s)
		return false
	if leaves.has(e):
		leaves[e] += delta
	elif not _may_shunt(e, t, s, delta):
		if not s.trip.is_empty():
			s.trip = []
			s.may = []
		return false
	if not s.task.is_empty():               # alongside the dock
		s.task.time += delta
		var v = s.task.wagon
		if absf(t.speed) < 0.05 and v in t.cars and v.load.is_empty() == s.task.empty and s.task.time < (200.0 if v.spec.get("carries", "") == "boxes" else 26.0):
			return true
		s.rest = 0.0 if s.task.time < 26.0 else 12.0
		# everything delivered: somebody else's turn
		if v in t.cars and v.load.is_empty() and t.cars.all(func(c): return c.load.is_empty()) and not _errands(t).any(func(a): return game.jobs.dock(a[0], a[1])):
			_done(e, s)
			return false
		s.task = {}
		s.trip = []
		s.may = []
	if s.trip.is_empty():
		if s.rest > 0.0:
			return false
		s.rest = 0.5
		if absf(t.speed) < 0.05:              # there may be something to do right here
			for a in _errands(t):
				if game.jobs.dock(a[0], a[1]):
					s.task = {"wagon": a[0], "empty": a[0].load.is_empty(), "time": 0.0}
					return true
		s.rest = 3.0
		var c := _choose(t, front, s)
		if c.is_empty():
			_explain(e, s)
			_done(e, s)
			return false
		s.idle = 0
		s.trip = c.legs
		s.goal = [c.wagon, c.place]
		s.may = []
	# has it been called off, or done by somebody else?
	if not _errands(t).any(func(a): return a[0] == s.goal[0] and a[1].id == s.goal[1]):
		s.trip = []
		s.may = []
		return false
	var leg: Array = s.trip[0]
	var nose: Array = t.end_at(front)
	var there: bool = leg.is_empty()
	if not there and nose[0] == leg[0] and nose[2] == leg[2]:
		var left: float = (leg[1] - nose[1]) * leg[2]
		there = left < 1.3
	if there and absf(t.speed) < 0.05 and s.trip.size() > 1 and leg.size() > 3 and signals.met_setting_back(t, leg[3]):
		s.clear = s.get("clear", 0.0) + delta       # not into the face of somebody coming: wait for them to go by, or leave it for now
		if s.clear < 20.0:
			return true
		s.clear = 0.0
		s.trip = []
		s.may = []
		s.rest = 15.0
		return false
	if there and absf(t.speed) < 0.05:
		s.clear = 0.0
		s.trip = s.trip.slice(1)
		s.may = []
		s.served = -1
		if s.trip.is_empty():
			s.task = {"wagon": s.goal[0], "empty": s.goal[0].load.is_empty(), "time": 0.0}
			return true
		control.turned[t] = [control.clock, "shunt" if leg.size() > 0 else "set out", null, []]
		e.reverser = -e.reverser; signals.drop(t)
		s.merge({"stuck": 0.0, "wait_for": null, "waited": 0.0, "go": {}, "picked": {}}, true)
	return false


## Give up the leave to shunt.
func _done(e, s: Dictionary) -> void:
	leaves.erase(e)
	s.wish = 0.0
	s.trip = []
	s.task = {}
	s.may = []


## Ask leave to shunt. Trains may work at the same time so long as their sidings are well apart.
func _may_shunt(e, t, s: Dictionary, delta: float) -> bool:
	if s.rest > 0.0 or game.supply.desperate(t) or _errands(t).is_empty():
		return false
	s.wish += delta
	for o in leaves.keys():
		if not state.has(o) or o.train == null or not o.crew or leaves[o] > 240.0:
			if state.has(o):
				_done(o, state[o])
			leaves.erase(o)
	if not control.may_shunt(e):
		return false
	leaves[e] = 0.0
	return true


## The place an engine with leave is working at, or is about to.
func _place_of(o) -> Dictionary:
	var s: Dictionary = state.get(o, {})
	if s.has("goal") and (not s.trip.is_empty() or not s.task.is_empty()) and game.scenery.items.has(s.goal[1]):
		return game.scenery.items[s.goal[1]]
	return {}


## Is somebody else shunting there, or near there?
func _busy_near(e, place: Dictionary) -> bool:
	for o in leaves:
		if o == e or o.train == null:
			continue
		var at := _place_of(o)
		if at.is_empty() or Vector2(at.x - place.x, at.z - place.z).length() < APART:
			return true
	return false


## What there is for this engine's train to do where nobody else is at work.
func _free(e) -> Array:
	return _errands(e.train).filter(func(a): return not _busy_near(e, a[1]))


## Whose turn it is before this one's, or null.
func _before(e):
	if leaves.has(e):
		return null
	for a in _errands(e.train):
		for o in leaves:
			var at := _place_of(o)
			if o != e and (at.is_empty() or Vector2(at.x - a[1].x, at.z - a[1].z).length() < APART):
				return o
	return null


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
	elif o == null:
		game.say("The crew can find no way to the %s" % place)
	elif _driver(o) == null:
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
	shorts.clear()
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
	_find_nowhere()


## Track that leads to buffers, or a turntable, and to nothing else. Crews have no business there unless there is a platform to call at, or
## water or a wagon to be had: a train standing on it usually has its tail across the points of a station. Every [edge, direction] from
## which there is no other way on. `nowhere` is for a goods train, or one that is bound for somewhere else; `idle` leaves out the platforms.
func _find_nowhere() -> void:
	nowhere = {}
	idle = {}
	maps.clear()
	if shun:
		nowhere = _dead_ends([])
		idle = _dead_ends(stops.values().map(func(h): return h[1]))


func _dead_ends(but: Array) -> Dictionary:
	var plan = game.plan
	var dead := {}
	for e in plan.alive():
		if plan.edges[e].has("bridge"):
			dead[Vector2i(e, 1)] = true
			dead[Vector2i(e, -1)] = true
	var more := true
	while more:
		more = false
		for end in plan.links:
			var way := Vector2i(end.x, 1 if end.y == 1 else -1)
			if not dead.has(way) and not way.x in but and plan.links[end].all(func(to): return dead.has(Vector2i(to.x, 1 if to.y == 0 else -1))):
				dead[way] = true
				more = true
	return dead


## Does this way turn off into such a place?
func _strays(way: Dictionary, dead: Dictionary) -> bool:
	return not dead.is_empty() and way.hops.any(func(h): return dead.has(Vector2i(h[0], h[2])))


## Is there room in there for the whole of this train?
func _fits_in(way: Dictionary, dead: Dictionary, t) -> bool:
	for h in way.hops:
		if dead.has(Vector2i(h[0], h[2])):
			return way.dead - h[3] > t.length + 14.0 and not way.hops.any(func(q): return game.plan.edges[q[0]].has("bridge"))      # and never on a turntable
	return true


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


## How far short of these points a train has to stop to stay clear of the other track.
func _short_of(merge: Array) -> float:
	var mine: Vector2i = merge[1]
	if shorts.has(mine):
		return shorts[mine]
	var l: float = game.plan.edges[mine.x].len
	var back := 3.0
	while back < minf(l, 40.0):
		var p: Vector2 = game.plan.at(mine.x, l - back if mine.y == 1 else back)
		var near := false
		for o in game.plan.links[merge[0]]:
			if o == mine:
				continue
			var e: Dictionary = game.plan.edges[o.x]
			for k in range(0, 44, 2):
				if k <= e.len and p.distance_to(game.plan.at(o.x, e.len - k if o.y == 1 else float(k))) < CLEAR + 0.5:
					near = true
					break
			if near:
				break
		if not near:
			break
		back += 1.5
	shorts[mine] = back + 1.5
	return back + 1.5


## Choose the way on, set the points for it, and say how far we may go: [distance, why, which train].
func _plan(e, t, s: Dictionary, front: bool) -> Array:
	var nose: Array = t.end_at(front)
	var coaches: bool = t.cars.any(func(c): return c.spec.has("seats"))
	var could := []
	var goals := _goals(t)
	var dry = game.supply.thirsty(t)
	s.missed = not goals.is_empty()
	var bound: Array = _bound(e, t, s) if coaches and goals.is_empty() else []
	if dry != null and dry.is_diesel and game.supply.desperate(t) and not goals.is_empty():     # there are few pumps: it may be a long way off
		bound = []
		for g in goals:
			var it := [0, g[0], g[1]]
			if bound.is_empty() or _out_of(nose[0], nose[1], nose[2], it, roads_to(it)) < _out_of(nose[0], nose[1], nose[2], bound, roads_to(bound)):
				bound = it
		goals = []
		s.missed = false
	var roads: Dictionary = roads_to(bound) if not bound.is_empty() else {}
	if s.stuck > 28.0:       # kept waiting too long for that road: take any that is clear, and come round again
		s.detour = clock + 25.0
	var firm: float = pull if clock > s.get("detour", 0.0) else 0.1
	for w in _ways(nose[0], nose[1], nose[2]):
		var met := _met(w, t)
		var reach: float = minf(horizon, w.dead)
		for o in met:
			var far: float = met[o][0]
			if o != null and not met[o][1] and _going(o) != 0.0:
				far += 150.0                      # it is going our way, and will move on
			reach = minf(reach, far)
		var score := reach - (220.0 if w.dead < horizon else 0.0)
		if signals.road(t, w, false)[0] < INF:          # the signal is against it that way
			score -= 260.0
		if not signals.keeps(t, w):
			score -= 50000.0
		# into a dead end, however clear it is, only for a platform that it is to call at, for water, or for a wagon
		var calls: bool = coaches and (bound.is_empty() or _along(w, bound[1], bound[2]) < INF)
		var strays: bool = _strays(w, idle if calls else nowhere) and not (dry != null and game.supply.places(dry).any(func(g): return _along(w, g[0], g[1]) < reach))
		var shut: bool = signals.road(t, w, false)[0] < INF or met.keys().any(func(o): return o == null or met[o][1] or _driver(o) == null)
		if not s.trip.is_empty() and not s.trip[0].is_empty():
			var d := _leg(w, s.trip[0])
			if d < INF:
				score += 20000.0 - d * 10.0      # by the shortest road, not some time after the next station
				if w.dead < horizon:
					score += 220.0
		if goals.is_empty() and not roads.is_empty():
			score += (6000.0 - minf(_by_road(w, bound, roads), 6000.0)) * firm
		var nearest := INF                    # somewhere it has to get to, whatever else
		for g in goals:
			nearest = minf(nearest, _along(w, g[0], g[1]))
		if nearest < INF:
			score += 20000.0 - nearest * 10.0
			s.missed = false
		elif dry != null and game.supply.places(dry).any(func(g): return _along(w, g[0], g[1]) < reach):
			score += 160.0
		if coaches:
			for i in stops:
				var d := _along(w, stops[i][1], stops[i][2])
				if d < reach and i != s.served:
					score += 120.0
		for p in w.picks:
			if game.plan.points.get(p[0], 0) == p[1]:
				score += 8.0
			if p[2] < 200.0:
				if s.picked.get(p[0], -1) == p[1]:
					score += 25.0
				# another crew is nearer to that track, and coming the other way along it
				var into: Vector2i = game.plan.links[p[0]][p[1]]
				for o in state:
					if o != e and is_instance_valid(o.body) and o.train != null and state[o].hops.has(into.x):
						var its: Array = state[o].hops[into.x]
						if its[0] == (-1 if into.y == 0 else 1) and its[1] < p[2]:
							score -= 130.0
		# and how far it is to where the controller wants it, by this way
		var left := INF
		if not s.trip.is_empty() and not s.trip[0].is_empty():
			left = _leg(w, s.trip[0])
		elif not goals.is_empty():
			left = nearest
		elif not roads.is_empty():
			left = _by_road(w, bound, roads)
		could.append([score, w, met, left, strays, strays and _fits_in(w, idle if calls else nowhere, t), shut])
	could.sort_custom(func(a, b): return a[0] > b[0])
	# if every other way is shut it may step aside into one, to let somebody by, so long as all of it goes in and its tail is clear of the points
	if goals.is_empty() and s.trip.is_empty() and could.any(func(c): return not c[4]):
		var aside: bool = could.all(func(c): return c[4] or c[6])
		could = could.filter(func(c): return not c[4] or aside and c[5])
	var cut := INF
	if not s.trip.is_empty() and not s.trip[0].is_empty():
		cut = _leg(could[0][1], s.trip[0])
	var pick: int = control.choose(t, could, cut, {"goal": bound, "far": roads} if not roads.is_empty() else {})
	var best: Dictionary = could[pick][1]
	var best_met: Dictionary = could[pick][2]
	s.hops = {}
	for h in best.hops:
		if h[3] < 260.0 and not s.hops.has(h[0]):
			s.hops[h[0]] = [h[2], h[3]]
	s.merges = {}
	for m in best.merges:
		if not s.merges.has(m[0]):
			s.merges[m[0]] = [m[1], m[2]]
	s.picked = {}
	var bar: float = INF
	for p in best.picks:
		if not s.picked.has(p[0]):           # the first time round, if it comes this way twice
			s.picked[p[0]] = p[1]
		if p[2] < 55.0 and game.plan.points.get(p[0], 0) != p[1] and not game.set_points(p[0], p[1], t):
			bar = minf(bar, p[2] - 5.0)       # someone is standing on them: wait
	var may := [best.dead - 3.0, "end", null]
	if bar < may[0]:
		may = [bar, "points", null]
	if not s.trip.is_empty():
		var d: float = 0.0 if s.trip[0].is_empty() else _leg(best, s.trip[0])
		if d < INF and s.trip.size() == 1 and _taken(best, d, t) != null:
			s.trip = []
			s.rest = 3.0
			d = INF
		if d == INF:
			s.trip = []                          # gone past it, or the track has been changed
		elif d < may[0]:
			may = [d, "leg", null]
	for o in best_met:
		var gap: float = best_met[o][0] - 11.0
		if best_met[o][1] and o != null and absf(o.speed) > 0.5:
			gap *= 0.5                            # it needs its half of what lies between us to stop in
		if gap < may[0]:
			may = [gap, "tide" if best_met[o][2] == SEA else "facing" if best_met[o][1] else "behind", o]

	# A train ahead that is about to set back through some points needs them clear behind it.
	for m in best.merges:
		for o in state:
			if o == e or o.train == null or o.train == t or not best_met.has(o.train) or state[o].trip.is_empty():
				continue
			var leg: Array = state[o].trip[0]
			var ahead: float = best_met[o.train][0]
			if leg.size() > 3 and leg[3] == m[0] and ahead < m[2] + 150.0 and not best_met[o.train][1]:
				var stop: float = m[2] - _short_of(m)
				if stop > -2.0 and stop < may[0]:
					may = [stop, "behind", o.train]

	# What the signals say. They see to who goes first, and that nobody meets where they cannot pass.
	var was = s.wait_for
	s.wait_for = null
	if s.trip.is_empty():
		signals.roads_to_work.erase(t)
	else:
		signals.roads_to_work[t] = true
	# while it is standing at a platform, or taking water, others may have the road
	var busy: bool = s.hold >= 0 or s.get("drink") != null or not s.task.is_empty()
	if busy:
		signals.drop(t)
	var road: Array = signals.road(t, best, not busy)
	# the breakdown train is called on past a signal, up to the wagons it has come for
	if road[0] < INF and road[1] != null and road[1].engines().is_empty() and not game.upkeep.call_out(t).is_empty():
		road = [INF, null]
	if road[0] < INF:
		if road[0] < may[0]:
			may = [road[0], "signal", road[1]]
		if road[0] < 60.0:
			s.wait_for = road[1]
	if was != s.wait_for and s.wait_for != null:
		s.waited = 0.0
	return may


## Distance along a way to the end of a leg, which has to be reached going the right way.
func _leg(way: Dictionary, leg: Array) -> float:
	for h in way.hops:
		if h[0] == leg[0] and h[2] == leg[2] and (leg[1] - h[1]) * h[2] >= -1.4:
			return h[3] + maxf(0.0, (leg[1] - h[1]) * h[2])
	return INF


## Distance along a way to a spot on the track, or INF.
func _along(way: Dictionary, edge: int, x: float) -> float:
	for h in way.hops:
		if h[0] == edge and (x - h[1]) * h[2] >= 0.0:
			return h[3] + (x - h[1]) * h[2]
	return INF


## Clear track in the other direction.
func _behind(t, front: bool) -> float:
	var tail: Array = t.end_at(not front)
	var most := 0.0
	for w in _ways(tail[0], tail[1], tail[2]):
		var far: float = w.dead
		var met := _met(w, t)
		for o in met:
			far = minf(far, met[o][0])
		most = maxf(most, minf(far, horizon))
	return most


## How much clear line it has to set back into, as far as it matters.
func _room_behind(t) -> float:
	var e = _driver(t)
	var back := _behind(t, signf(e.reverser) * e.face > 0.0)
	return back if back >= 25.0 else -1.0


## Standing with something in the way. Is it for us to turn back?
func _give_way(e, t, s: Dictionary, front: bool, may: Array) -> bool:
	if may[1] == "tide":                          # it will go out again
		return false
	var patience := 5.0                           # a wreck, or a train nobody is moving
	if may[1] == "turn":
		patience = 150.0
	elif may[1] == "points":                      # whoever is standing on them may be waiting for us to go
		patience = 60.0
	elif may[1] == "signal":
		patience = 75.0 if _driver(may[2]) != null else 5.0
	elif may[2] != null and _going(may[2]) != 0.0:
		patience = 2.5 if may[1] == "facing" else 60.0
	# if somebody has been kept waiting behind this train all the while, it may be one of a ring, each
	# waiting for the next, and whoever has clear line behind should back out of it
	if patience > 30.0 and state.keys().any(func(o): return o != e and o.train != null and state[o].stuck > 25.0 and state[o].may.size() > 2 and state[o].may[2] == t):
		patience = 30.0
	control.said = ""
	control.with_it = []
	if control.sent_back(t) and may[1] != "points":    # one of the two is enough, and it does not change its mind
		return false
	var told: int = control.back_out(e, t, s, patience)
	if told != 0:
		return told > 0
	if s.stuck < patience:
		return false
	var mine := _behind(t, front)
	if mine < 25.0 or s.stuck < 60.0 and signals.followed(t) != null:
		return false
	var other = _driver(may[2])
	if may[1] == "facing" and other:
		var o = may[2]
		var its := _behind(o, _going(o) > 0.0)
		if leaves.has(e) and not leaves.has(other) and its >= 25.0:
			return s.stuck > 25.0
		if leaves.has(other) and not leaves.has(e):
			return true
		if its >= 25.0 and (its > mine + 20.0 or its > mine - 20.0 and other.id > e.id):
			return s.stuck > 12.0                 # it has more room behind it, so it should be the one
	return true


## Where this train has to get to before anything else: a crash, for the breakdown train, or water.
func _goals(t) -> Array:
	var crash: Array = game.upkeep.call_out(t)
	if not crash.is_empty():
		return [[crash[1], crash[2]]]
	for e in t.engines():
		if e.duty != "" and not e.called:
			var road := _road_home(e)
			return [[road[1], road[2]]] if not road.is_empty() else []
		if e.duty == "ballast":
			var worst: Array = game.upkeep.worst(ENOUGH)
			return [worst] if not worst.is_empty() else []
		if e.duty == "grind":
			var rough: Array = game.grinding.goal(t)
			return [rough] if not rough.is_empty() else []
	var heap: Dictionary = game.alpine.heap
	if not heap.is_empty() and t.cars.any(func(c): return c.kind == "snowplough"):
		return [[heap.edge, heap.along]]
	return game.supply.places(game.supply.thirsty(t)) if game.supply.desperate(t) else []


# --- where the passenger trains go --------------------------------------------------

var called := {}              # station -> when a train last stood at it
var clock := 0.0
var spread := true
var pull := 2.0               # how hard a train makes for where it is bound, against taking whatever road is clear
var shun := true              # keep out of dead ends (false: as they once did, to measure by)
var nowhere := {}             # track that leads to nothing else: [edge, direction]
var idle := {}                # the same, without what leads to a platform
var maps := {}                # edge and place -> how far it is from everywhere, as the track lies now


## The place this passenger train is making for, as [edge, along]: of all the stations, the one that has gone longest
## without a train, is not too far off, and that nobody else is on the way to. So they spread out over the whole railway.
func _bound(e, t, s: Dictionary) -> Array:
	if not spread or stops.size() < 3 or game.land.boards.size() < 2:
		return []
	var to: int = s.get("bound", -1)
	if to >= 0 and (not stops.has(to) or clock > s.get("bound_by", 0.0) or s.served >= 0 and _same(s.served, to)):
		to = -1
	if to < 0:
		var could := {}
		var others := []
		for o in state:
			if o != e and state[o].get("bound", -1) >= 0:
				others.append(state[o].bound)
		var riders := {}
		for c in t.cars:
			for d in c.riders:
				riders[d] = riders.get(d, 0) + c.riders[d]
		for front in [true, false]:
			var nose: Array = t.end_at(front)
			for id in stops:
				if stops[id].size() < 3 or s.served >= 0 and _same(id, s.served) or not game.scenery.items.has(id):
					continue
				var far := _out_of(nose[0], nose[1], nose[2], stops[id], roads_to(stops[id]))
				if far == INF:
					continue
				var who: int = game.jobs.head(game.scenery.items[id])
				var worth: float = minf(clock - called.get(who, -240.0), 1800.0) + 12.0 * riders.get(who, 0) - far * 0.06
				if game.land.table_at(Vector2(game.scenery.items[id].x, game.scenery.items[id].z)) == game.Fair.PLACE:
					worth += 240.0               # everybody likes an outing to the gardens
				if (signf(e.reverser) * e.face > 0.0) != front:
					worth -= 400.0                # only if there is no other way
				if others.any(func(o): return _same(o, id)):
					worth -= 500.0
				if not could.has(id) or worth > could[id][0]:
					could[id] = [worth, id, front]
		to = control.bound_for(t, could.values())
		s.bound = to
		s.bound_by = clock + 480.0
	return stops[to] if to >= 0 else []


func _same(a: int, b: int) -> bool:
	var i: Dictionary = game.scenery.items
	return a == b or i.has(a) and i.has(b) and game.jobs.head(i[a]) == game.jobs.head(i[b])


## How far it is to a place from the start of every length of track, each way along it: [edge, direction] -> distance.
## At the end of the line a train can turn back, which takes a while.
func roads_to(goal: Array) -> Dictionary:
	var key := Vector3(goal[1], goal[2], 0)
	if maps.has(key):
		return maps[key]
	var plan = game.plan
	var far := {}
	var open := [[goal[2], Vector2i(goal[1], 1)], [plan.edges[goal[1]].len - goal[2], Vector2i(goal[1], -1)]]
	while not open.is_empty():
		var k := 0
		for i in open.size():
			if open[i][0] < open[k][0]:
				k = i
		var now: Array = open.pop_at(k)
		var q: Vector2i = now[1]
		if far.has(q):
			continue
		far[q] = now[0]
		var start := Vector2i(q.x, 0 if q.y > 0 else 1)       # the end that it is entered by
		for b in plan.links[start]:                          # what leads in there
			var from := Vector2i(b.x, 1 if b.y == 1 else -1)
			if not far.has(from):
				open.append([now[0] + plan.edges[b.x].len, from])
		if plan.links[start].is_empty() and not far.has(Vector2i(q.x, -q.y)):      # at a platform for choice: elsewhere only if it must
			open.append([now[0] + plan.edges[q.x].len + (3000.0 if idle.has(Vector2i(q.x, -q.y)) else 300.0), Vector2i(q.x, -q.y)])
	maps[key] = far
	return far


## And from a place part of the way along one.
func _out_of(edge: int, x: float, out: int, goal: Array, far: Dictionary) -> float:
	if edge == goal[1] and (goal[2] - x) * out >= 0.0:
		return absf(goal[2] - x)
	var l: float = game.plan.edges[edge].len
	var left := l - x if out > 0 else x
	var ons: Array = game.plan.links[Vector2i(edge, 1 if out > 0 else 0)]
	if ons.is_empty():
		return left + 300.0 + far.get(Vector2i(edge, -out), INF)
	var best := INF
	for o in ons:
		best = minf(best, far.get(Vector2i(o.x, 1 if o.y == 0 else -1), INF))
	return left + best


func _by_road(w: Dictionary, goal: Array, far: Dictionary) -> float:
	var on_it := _along(w, goal[1], goal[2])
	if on_it < INF:
		return on_it
	var h: Array = w.hops[-1]
	return h[3] + _out_of(h[0], h[1], h[2], goal, far)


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
			s.may = []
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
	signals.drop(t)
	s.trip = []
	s.wait_for = null
	s.stuck = 0.0
	s.at_home = true
	return true


## What it has to get to lies the other way: stop, and go back.
func _wrong_way(e, t, s: Dictionary, front: bool, delta: float) -> bool:
	if not s.get("missed", false):
		s.lost = 0.0
		return false
	s.lost = s.get("lost", 0.0) + delta
	if s.lost < 1.5:
		return false
	var goals := _goals(t)
	var tail: Array = t.end_at(not front)
	if goals.is_empty() or not _ways(tail[0], tail[1], tail[2]).any(func(w): return goals.any(func(g): return _along(w, g[0], g[1]) < INF)):
		return false
	e.regulator = 0.0
	e.brake = 0.5
	if absf(t.speed) < 0.05:
		control.turned[t] = [control.clock, "wrong way", null, []]
		e.reverser = -e.reverser; signals.drop(t)
		s.merge({"stuck": 0.0, "served": -1, "wait_for": null, "waited": 0.0, "go": {}, "picked": {}, "may": [], "trip": [], "rest": 0.0, "missed": false, "lost": 0.0}, true)
	return true


func _drive(e, t, delta: float, think: bool) -> void:
	if not state.has(e):
		state[e] = {"served": -1, "wait": 0.0, "stuck": 0.0, "hold": -1, "wait_for": null, "waited": 0.0, "go": {}, "picked": {}, "may": [], "trip": [], "task": {}, "why": [], "idle": 0, "wish": 0.0, "linger": 0.0, "press": 0.0, "rest": 0.0, "hops": {}, "merges": {}}
	var s: Dictionary = state[e]
	if e.duty != "" and _standing_by(e, t, s, delta):
		return
	if e.reverser == 0.0:
		e.reverser = 1.0
	var front: bool = signf(e.reverser) * e.face > 0.0
	if _work(e, t, s, front, delta):
		e.regulator = 0.0
		e.brake = 0.35
		s.stuck = 0.0
		return
	if game.upkeep.lifting(t):              # the crane is at work
		e.regulator = 0.0
		e.brake = 0.6
		s.stuck = 0.0
		return
	if _wrong_way(e, t, s, front, delta):
		return
	front = signf(e.reverser) * e.face > 0.0
	if think or s.may.is_empty():
		s.may = _plan(e, t, s, front)
	else:
		s.may[0] -= absf(t.speed) * delta
	var may: Array = s.may
	var room: float = may[0]
	s.kept = s.get("kept", 0.0) + delta if absf(t.speed) < 0.1 and s.hold < 0 and s.get("drink") == null else maxf(0.0, s.get("kept", 0.0) - delta * 2.0)
	if s.wait_for != null:
		s.waited += delta
		s.press = minf(s.press + delta, 14.0)
	else:
		s.press = maxf(0.0, s.press - delta * 0.6)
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
						s.may = []           # and ask for the road
						s.wait = 0.0
						game.sounds.toot(e)
	# water, in good time
	if s.get("drink") != null:
		if not is_instance_valid(s.drink.body) or not s.drink in t.cars or s.drink.water > 0.985 and not game.supply.fuel.busy(s.drink) or game.supply.places(s.drink).is_empty():
			s.drink = null
			s.may = []
		else:
			room = 0.0
			stopping = true
	else:
		var dry = game.supply.thirsty(t, game.supply.LOW if s.trip.is_empty() else game.supply.DRY)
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
		var turn: bool = s.stuck > 3.0 if may[1] == "end" else _give_way(e, t, s, front, may)
		if turn:                # the end of the line, or no way through: go back the other way
			control.turned[t] = [control.clock, "end" if may[1] == "end" else control.said if control.said != "" else "own", may[2], control.with_it]
			e.reverser = -e.reverser; signals.drop(t)
			s.merge({"stuck": 0.0, "served": -1, "wait_for": null, "waited": 0.0, "go": {}, "picked": {}, "may": [], "trip": [], "rest": 0.0 if may[1] == "end" else 15.0}, true)
			if may[1] != "end":
				game.sounds.toot(e)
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
