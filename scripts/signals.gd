extends RefCounted
## The signalling. The track is cut into blocks, where trains may stand, and junctions between them. A
## junction is given to one train at a time, and no train is let on to a line that another is coming along
## unless there is somewhere ahead for them to pass. Crews keep to it everywhere. Signal posts show it: the
## arm lies level for stop, and is raised when the road is set for whoever is coming.

const SHORT := 46.0           # anything shorter between two sets of points is part of the junction
const CLEAR := 3.9            # from the middle of one track to another that is out of the way
const SIGHT := 78.0           # how far off a train asks for the road
const PATIENT := 45.0         # after this long, trains going the other way have to let one through

var game
var known := 0
var chain_of := {}            # edge -> block or connecting piece it is part of
var chains: Array = []        # { "edges", "len", "ends", "zone" }; zone >= 0 for a connecting piece
var zone_of := {}             # end of a block that leads into a junction -> which junction
var exits := {}               # the same ends -> the ends by which a train comes into the next block
var stops := {}               # the same ends -> how far short of the points a train has to wait
var locks := {}               # junction -> train
var roads := {}               # train -> { "from", "into", "ahead": [[block, way in]], "in" }
var waits := {}               # train -> [seconds kept waiting, the blocks it wants]
var asked := {}               # end -> train that was last refused there
var posts := {}               # signal item -> the end it stands for
var warned := Vector2i(-1, -1)


func _init(g) -> void:
	game = g


func forget() -> void:
	locks.clear()
	roads.clear()
	waits.clear()
	asked.clear()
	known = 0


# --- how the track is made up ---------------------------------------------

func _far(end: Vector2i) -> Vector2i:
	return Vector2i(end.x, 1 - end.y)


func _points_at(end: Vector2i) -> bool:
	var to: Array = game.plan.links[end]
	return to.size() > 1 or to.size() == 1 and game.plan.links[to[0]].size() > 1


func measure() -> void:
	rounds.clear()
	chain_of.clear()
	chains.clear()
	zone_of.clear()
	exits.clear()
	stops.clear()
	posts.clear()
	locks.clear()
	roads.clear()
	asked.clear()
	var plan = game.plan
	for e in plan.alive():
		if chain_of.has(e):
			continue
		# back to one end of the run of plain track, then along to the other
		var from := Vector2i(e, 0)
		var seen := {e: true}
		while plan.links[from].size() == 1 and not _points_at(from) and not seen.has(plan.links[from][0].x):
			from = _far(plan.links[from][0])
			seen[from.x] = true
		var c := {"edges": [], "len": 0.0, "ends": [from, from], "zone": -1}
		var at := from
		while true:
			c.edges.append(at.x)
			c.len += plan.edges[at.x].len
			chain_of[at.x] = chains.size()
			c.ends[1] = _far(at)
			var out := _far(at)
			if plan.links[out].size() != 1 or _points_at(out) or chain_of.has(plan.links[out][0].x):
				break
			at = plan.links[out][0]
		chains.append(c)
	# junctions: points, and the short pieces between them
	var zone := {}
	var n := 0
	for end in plan.links:
		if not plan.edges[end.x] or zone.has(end) or not _points_at(end):
			continue
		var todo := [end]
		while not todo.is_empty():
			var at: Vector2i = todo.pop_back()
			if zone.has(at):
				continue
			zone[at] = n
			for to in plan.links[at]:
				todo.append(to)
			var c: Dictionary = chains[chain_of[at.x]]
			if c.len < SHORT and c.ends.all(func(q): return _points_at(q)):
				c.zone = n
				todo.append_array(c.ends)
		n += 1
	for end in zone:
		if chains[chain_of[end.x]].zone < 0:
			zone_of[end] = zone[end]
	for end in zone_of:
		exits[end] = _through(end, [])
		stops[end] = _wait_at(end)


func _through(end: Vector2i, been: Array) -> Array:
	var out := []
	for to in game.plan.links[end]:
		if to in been:
			continue
		var c: Dictionary = chains[chain_of[to.x]]
		if c.zone < 0:
			out.append(to)
		else:
			out.append_array(_through(c.ends[1] if c.ends[0] == to else c.ends[0], been + [to]))
	return out


## How far back from the points a train has to stop to be clear of the other roads.
func _wait_at(end: Vector2i) -> float:
	var plan = game.plan
	var z: int = zone_of[end]
	var others := PackedVector2Array()
	var up: float = plan.end_up(end)
	for e in plan.alive():
		if chain_of[e] == chain_of[end.x]:
			continue
		var c: Dictionary = chains[chain_of[e]]
		if c.zone != z and not c.ends.any(func(q): return zone_of.get(q, -1) == z):
			continue
		var d := 0.0
		while d <= plan.edges[e].len:
			if absf(plan.up(e, d) - up) < 4.0:
				others.append(plan.at(e, d))
			d += 2.0
	var l: float = plan.edges[end.x].len
	var back := 4.0
	while back < minf(l - 2.0, 60.0):
		var p: Vector2 = plan.at(end.x, l - back if end.y == 1 else back)
		var near := false
		for q in others:
			if absf(q.x - p.x) < CLEAR and q.distance_to(p) < CLEAR:
				near = true
				break
		if not near:
			break
		back += 1.5
	return back + 2.0


# --- who is where ---------------------------------------------------------

## The blocks a train stands in, as block -> the end it is making for, or null if it is going nowhere.
func _standing(t) -> Dictionary:
	var out := {}
	var go: float = game.crew._going(t) if t.speed != 0.0 or game.crew._driver(t) != null else 0.0
	for s in t.segs:
		var c: int = chain_of.get(s[0], -1)
		if c < 0 or chains[c].zone >= 0:
			continue
		out[c] = null if go == 0.0 else _leaving(s[0], 1 if s[1] * go > 0.0 else -1)
	if go != 0.0:                 # with its nose on the points, the line it is going on to is as good as its own
		var nose: int = chain_of.get(t.end_at(go > 0.0)[0], -1)
		var e = game.crew._driver(t)
		if nose >= 0 and chains[nose].zone >= 0 and e and game.crew.state.has(e):
			var hops: Dictionary = game.crew.state[e].get("hops", {})
			var near := INF
			var next := -1
			for h in hops:
				var c: int = chain_of.get(h, -1)
				if c >= 0 and chains[c].zone < 0 and hops[h][1] > 0.0 and hops[h][1] < near:
					near = hops[h][1]
					next = h
			if next >= 0 and near < 60.0 and not out.has(chain_of[next]):
				out[chain_of[next]] = _leaving(next, hops[next][0])
	return out


## The end of its block that a train running this way along an edge will leave by.
func _leaving(edge: int, out: int) -> Vector2i:
	var at := Vector2i(edge, 1 if out > 0 else 0)
	var n := 0
	while not at in chains[chain_of[edge]].ends and n < 60:
		at = _far(game.plan.links[at][0])
		n += 1
	return at


const BACK := Vector2i(-9, -9)        # makes for neither end: it will stop, and come back the way it came

## Will this train come back out of this block the way it went in? It may be on its way past some points to set back through them,
## or at the end of the line with its tail still out here. Then nobody may follow it in.
func returns(t, block: int) -> bool:
	var here: Dictionary = where.get(t, {})
	var on_: Array = here.values()
	if roads.has(t):
		on_ = on_ + roads[t].ahead.map(func(a): return a[1])
	if here.size() > 1 and absf(t.speed) < 0.1 and here.values().any(func(out): return out != null and not zone_of.has(out)):
		return true
	if on_.size() > 1 and on_.any(func(out): return out != null and not zone_of.has(out) and space(_out_of(out), out) < t.length + 30.0):      # it stops well short of the buffers
		return true
	var e = game.crew._driver(t)
	var trip: Array = game.crew.state.get(e, {}).get("trip", []) if e else []
	if trip.size() < 2 or trip[0].is_empty():
		return false
	var leg: Array = trip[0]
	var last: int = chain_of.get(leg[0], -1)
	if last == block:
		return true
	if last < 0 or not here.has(block):
		return false
	if chains[last].zone >= 0:                  # it stops with its nose on the points
		return true
	# its tail may not have left this one by the time it stops
	var ahead: Array = roads[t].ahead if roads.has(t) else []
	if not here.has(last) and (ahead.is_empty() or ahead[0][0] != last):
		return false
	var into := _out_of(_leaving(leg[0], leg[2]))
	return _to_end([leg[0], leg[1]], into) < t.length + 4.0


## The way in to the block that this train is about to set back into, once it is nearly past the points, or (-1, -1).
func setting_back(t) -> Vector2i:
	var e = game.crew._driver(t)
	var s: Dictionary = game.crew.state.get(e, {}) if e else {}
	if s.get("trip", []).size() < 2 or s.trip[0].size() < 4 or s.may.size() < 2 or s.may[1] != "leg" or s.may[0] > 60.0:
		return Vector2i(-1, -1)
	var into: Vector2i = s.trip[0][3]
	return into if zone_of.has(into) else Vector2i(-1, -1)


## Is somebody coming the other way where this train wants to set back?
func met_setting_back(t, into: Vector2i) -> bool:
	return zone_of.has(into) and _users(chain_of[into.x], t).any(func(u): return u[1] == into or u[1] == BACK)


## Every train in a block or promised it, other than this one: [train, the end it is making for, there yet?].
func _users(block: int, but) -> Array:
	var out := []
	for t in game.railway.trains:
		if t == but:
			continue
		var s: Dictionary = where.get(t, {})
		if s.has(block):
			out.append([t, BACK if s[block] != null and returns(t, block) else s[block], true])
		elif roads.has(t):
			for a in roads[t].ahead:
				if a[0] == block:
					out.append([t, BACK if returns(t, block) else a[1], false])
					break
			if out.is_empty() or out[-1][0] != t:
				var into := setting_back(t)
				if into.x >= 0 and chain_of[into.x] == block:
					out.append([t, _out_of(into), false])
		else:
			var into := setting_back(t)
			if into.x >= 0 and chain_of[into.x] == block:
				out.append([t, _out_of(into), false])
	return out


var where := {}


# --- asking for the road --------------------------------------------------

## The other end of the block that is entered here.
func _out_of(into: Vector2i) -> Vector2i:
	var ends: Array = chains[chain_of[into.x]].ends
	return ends[1] if ends[0] == into else ends[0]


## Is there room between the points at either end for the whole of this train?
func _fits(t, into: Vector2i, out: Vector2i) -> bool:
	return chains[chain_of[into.x]].len - stops.get(into, 3.0) - stops.get(out, 3.0) > t.length - 2.0


## Is this train in the same block as `t` and going the same way, but behind it?
func _after(o, t) -> bool:
	for b in where.get(t, {}):
		var out = where[t][b]
		if out != null and where.get(o, {}).get(b) == out:
			return minf(_to_end(o.end_at(true), out), _to_end(o.end_at(false), out)) > minf(_to_end(t.end_at(true), out), _to_end(t.end_at(false), out))
	return false


## Would this train meet somebody head on if it turned round where it is? Somebody is coming along behind, or has been promised the line here.
func followed(t):
	for b in where.get(t, {}):
		var out = where[t][b]
		if out == null:
			continue
		for u in _users(b, t):
			if u[1] == out and (not u[2] or _after(u[0], t)):
				return u[0]
	return null


## It is not going that way after all: what it was promised beyond there is for somebody else.
func trim(t, road: Array) -> void:
	if not roads.has(t) or roads[t].in or roads[t].from.x != -2:
		return
	var r: Dictionary = roads[t]
	r.ahead = r.ahead.filter(func(a): return road.any(func(q): return q[0] == a[0] and q[2] == a[1]))
	if r.ahead.is_empty():
		roads.erase(t)


## How much of a block trains can stand in without fouling the points at either end.
func space(into: Vector2i, out: Vector2i) -> float:
	return chains[chain_of[into.x]].len - stops.get(into, 3.0) - stops.get(out, 3.0)


## How far along its block from the end of a train to one end of the block.
func _to_end(nose: Array, end: Vector2i) -> float:
	var gone := 0.0
	var at := end
	for n in 60:
		var l: float = game.plan.edges[at.x].len
		if at.x == nose[0]:
			return gone + (l - nose[1] if at.y == 1 else nose[1])
		gone += l
		var on: Array = game.plan.links[_far(at)]
		if on.size() != 1 or chain_of.get(on[0].x, -1) != chain_of[end.x]:
			break
		at = on[0]
	return INF


var rounds := {}              # end of a block -> the ways in beside it that come out behind it


## The ways past a block, for somebody coming towards this end of it: those that lead round to where it began. A fork is not enough, or
## two trains that each want the road the other one stands on would wait for ever. At the end of a line, any other platform will do.
func ways_round(out: Vector2i, block: int) -> Array:
	if rounds.has(out):
		return rounds[out]
	var found := []
	var other: Vector2i = _out_of(out)
	var goal: int = zone_of.get(other, -1)
	for end in zone_of:
		if end == out or zone_of[end] != zone_of[out] or chain_of[end.x] == block or not exits[end].any(func(q): return q in exits[out]):
			continue
		if goal < 0:
			if not zone_of.has(_out_of(end)):
				found.append(end)
			continue
		var open := [[end, 0]]
		var seen := {}
		while not open.is_empty():
			var now: Array = open.pop_front()
			var far: Vector2i = _out_of(now[0])
			if zone_of.get(far, -1) == goal:
				found.append(end)
				break
			if now[1] >= 3 or not exits.has(far) or seen.has(far):
				continue
			seen[far] = true
			for q in exits[far]:
				if chain_of[q.x] != block:
					open.append([q, now[1] + 1])
	rounds[out] = found
	return found


## Can another train get by while this one waits at the far end of the block?
func _passing(out: Vector2i, block: int, t) -> bool:
	if not zone_of.has(out):
		return false
	for end in ways_round(out, block):
		# the other road has to be open to somebody coming, not full of trains going our way
		if not _users(chain_of[end.x], t).any(func(u): return u[1] == null or u[1] == end or u[1] == BACK):
			return true
	return false


## Is this where a maintenance train goes when it has done? It is let in, however short the siding.
func _home(t, block: int) -> bool:
	return t.engines().any(func(e): return e.duty != "" and not e.called and _home_edge(e) in chains[block].edges)


func _home_edge(e) -> int:
	var road: Array = game.crew._road_home(e)
	return road[1] if not road.is_empty() else -1


## The blocks this train must have to itself to go in here: as far as somewhere it can be passed. Gives
## [the blocks, null], or [null, the train that is in the way].
func _need(into: Vector2i, t, first := true, been := []) -> Array:
	var block: int = chain_of[into.x]
	var out := _out_of(into)
	if block in been:
		return [[], null]
	var room: float = space(into, out) - t.length
	for u in _users(block, t):
		var coming: bool = u[1] != out
		if u[1] == null:                          # left standing: only as far as it allows
			if first and roads_to_work.has(t):
				continue
			return [null, u[0]]
		if coming:
			return [null, u[0]]
		if first and not zone_of.has(out):
			return [null, u[0]]                   # the end of the line: that one will be coming back
		if not u[2] and _after(u[0], t):          # it has been promised the line, but comes along behind this one
			continue
		room -= u[0].length + 13.0
		if first and room < 0.0:
			return [null, u[0]]
	var mine := [[block, out]]
	if _fits(t, into, out) and _passing(out, block, t) or been.size() > 5:
		return [mine, null]
	if not zone_of.has(out):                    # the end of the line: all right for one, if it is worth going to
		if first or _users(block, t).is_empty() and (chains[block].len > 120.0 or game.crew.stops.values().any(func(q): return q[1] in chains[block].edges) or _home(t, block)):
			return [mine, null]
		return [null, null]
	var by = null
	for q in exits[out]:
		var rest := _need(q, t, false, been + [block])
		if rest[0] == null and exits[out].size() == 1 and not zone_of.has(_out_of(q)) and _users(chain_of[q.x], t).is_empty():
			rest = [[[chain_of[q.x], _out_of(q)]], null]      # nothing else beyond but this
		if rest[0] != null:
			return [mine + rest[0], null]
		if rest[1] != null:                     # one way may be a dead end, but there is somebody in the other
			by = rest[1]
	return [null, by]


var roads_to_work := {}       # trains on their way to load or unload, which may go in beside standing wagons


## Somebody else has waited long enough for some of these, going the other way.
func _owed(blocks: Array, t) -> bool:
	var mine: float = waits.get(t, [0.0, []])[0]
	for o in waits:
		var shunting: bool = game.crew.leaves.keys().any(func(e): return e.train == o)
		if o == t or waits[o][0] < (6.0 if shunting else PATIENT) or waits[o][0] <= mine and not shunting:
			continue
		for a in waits[o][1]:
			for b in blocks:
				if a[0] == b[0] and a[1] != b[1]:
					return true
	return false


## May a train go this way? Gives [how far it may go, the train it is waiting for], and holds the road for it
## if it is near enough to want it. `ask` is false when only wondering.
func road(t, way: Dictionary, ask := true) -> Array:
	var from := Vector2i(-1, -1)
	var dist := 0.0
	# standing on the points already, having turned round there: it is past the signal, but not to set off into the face of somebody
	if absf(t.speed) < 0.3 and not way.hops.is_empty() and chains[chain_of[way.hops[0][0]]].zone >= 0:
		for h in way.hops:
			if chains[chain_of[h[0]]].zone >= 0:
				continue
			var into := Vector2i(h[0], 0 if h[2] > 0 else 1)
			if zone_of.has(into) and not (roads.has(t) and roads[t].in and roads[t].into == into):
				for u in _users(chain_of[h[0]], t):
					if u[1] == into or u[1] == BACK:
						return [0.0, u[0]]
			break
	for h in way.hops:
		var end := Vector2i(h[0], 1 if h[2] > 0 else 0)
		var left: float = h[3] + (game.plan.edges[h[0]].len - h[1] if h[2] > 0 else h[1])
		if from.x < 0:
			if zone_of.has(end):
				from = end
				dist = left
			continue
		if chains[chain_of[h[0]]].zone >= 0:
			continue
		var into := Vector2i(h[0], 0 if h[2] > 0 else 1)
		return _ask(t, from, into, dist - stops[from], dist, ask)
	return [INF, null]


## Does this way keep to the road the train has been given? Once it is on the points, or too near to stop
## short of them, there is no changing its mind.
func keeps(t, way: Dictionary) -> bool:
	if not roads.has(t) or roads[t].from.x < 0:
		return true
	var r: Dictionary = roads[t]
	for h in way.hops:                     # the next block it comes to has to be the right one
		var c: int = chain_of[h[0]]
		if chains[c].zone < 0 and c != chain_of[r.from.x] or c == chain_of[r.into.x]:
			if c == chain_of[r.into.x]:
				return true
			break
	if r.in:
		return false
	var h: Array = way.hops[0]
	var left: float = game.plan.edges[h[0]].len - h[1] if h[2] > 0 else h[1]
	return Vector2i(h[0], 1 if h[2] > 0 else 0) != r.from or left > stops[r.from] + 32.0


func _ask(t, from: Vector2i, into: Vector2i, stop: float, dist: float, ask: bool) -> Array:
	var z: int = zone_of[from]
	# not with somebody else standing between it and the signal
	for o in where:
		if o != t and where[o].has(chain_of[from.x]) and minf(_to_end(o.end_at(true), from), _to_end(o.end_at(false), from)) < dist - 1.0:
			return [INF, null]
	var has: bool = roads.has(t) and roads[t].from == from and roads[t].into == into and locks.get(z) == t
	if has:
		return [INF, null]
	if stop > SIGHT:
		return [INF, null]
	var holder = locks.get(z)
	var need := _need(into, t)
	var by = null
	var shut := false                     # nowhere to go on that road, whoever is or is not in the way
	if holder != null and holder != t:
		by = holder
	elif need[0] == null:
		by = need[1]
		shut = by == null
	elif ask and game.crew.control.waits_for(t) != null:      # the controller wants somebody else through first
		by = game.crew.control.waits_for(t)
	elif ask and _owed(need[0], t):
		by = waits.keys().filter(func(o): return o != t)[0]
	if by == null and not shut:
		if ask:
			locks[z] = t
			roads[t] = {"from": from, "into": into, "ahead": need[0], "in": false}
			waits.erase(t)
			asked.erase(from)
		return [INF, null]
	if ask:
		if roads.has(t) and not roads[t].in and roads[t].from == from:      # it has given up the other road it had
			drop(t)
		asked[from] = t
		if stop < 30.0:
			var w: Array = waits.get(t, [0.0, []])
			w[1] = need[0] if need[0] != null else [[chain_of[into.x], _out_of(into)]]
			waits[t] = w
	return [stop, by]


## Every moment: note where trains are, and give back what they have done with.
func run(delta: float) -> void:
	where.clear()
	for t in game.railway.trains:
		where[t] = _standing(t)
	for t in waits.keys():
		if not t in game.railway.trains or absf(t.speed) > 2.0:
			waits.erase(t)
		else:
			waits[t][0] += delta
	for t in roads.keys():
		if not t in game.railway.trains or t.held:
			_give_back(t)
			continue
		var r: Dictionary = roads[t]
		r.ahead = r.ahead.filter(func(a): return not where[t].has(a[0]))
		if _over(t, zone_of.get(r.from, -1)):
			r.in = true
		elif r.in:
			_give_back(t, r.ahead)
	for z in locks.keys():
		if not locks[z] in game.railway.trains or not roads.has(locks[z]) and not _over(locks[z], z):
			locks.erase(z)
	# whoever is standing on a junction has it, asked or not
	for t in game.railway.trains:
		for s in t.segs:
			var c: int = chain_of.get(s[0], -1)
			if c < 0:
				continue
			for z in ([chains[c].zone] if chains[c].zone >= 0 else chains[c].ends.map(func(q): return zone_of.get(q, -1))):
				if z >= 0 and not locks.has(z) and _over(t, z):
					locks[z] = t
	_player()
	_show(delta)


func _give_back(t, keep := []) -> void:
	for z in locks.keys():
		if locks[z] == t and not _over(t, z):
			locks.erase(z)
	if keep.is_empty():
		roads.erase(t)
	else:                          # it is through, and on single line: that stays promised to it
		roads[t].from = Vector2i(-2, -2)
		roads[t].in = false


## Is any part of the train on this junction, or too near it to be passed?
func _over(t, z: int) -> bool:
	if z < 0 or not t in game.railway.trains:
		return false
	for i in t.segs.size():
		var c: int = chain_of.get(t.segs[i][0], -1)
		if c >= 0 and chains[c].zone == z:
			return true
		if i > 0:
			var joint := Vector2i(t.segs[i][0], 0 if t.segs[i][1] > 0 else 1)
			if zone_of.get(joint, -1) == z:
				return true
	for front in [true, false]:
		var e: Array = t.end_at(front)
		for k in 2:
			var end := Vector2i(e[0], k)
			if zone_of.get(end, -1) == z:
				var off: float = game.plan.edges[e[0]].len - e[1] if k == 1 else e[1]
				if off < stops[end] - 4.0:
					return true
	return false


## The crew have changed their minds, or turned back.
func drop(t) -> void:
	waits.erase(t)
	if roads.has(t) and not roads[t].in:
		_give_back(t)


## May these points be moved? Not under a train that has been given the road over them.
func locked(end: Vector2i, by) -> bool:
	if not _points_at(end) or not chain_of.has(end.x):
		return false
	var z: int = zone_of.get(end, chains[chain_of[end.x]].zone)
	return locks.get(z) != null and locks[z] != by and roads.has(locks[z]) and locks[z] in game.railway.trains


# --- the player's own train -----------------------------------------------

## The road as the points are set, for a train with nobody but the player to ask for it.
func _player() -> void:
	var e = game.engine()
	if e.crew or e.train == null or e.train.held or zone_of.is_empty():
		return
	var t = e.train
	var front: bool = (t.speed > 0.0) if absf(t.speed) > 0.05 else signf(e.reverser) * e.face >= 0.0
	var nose: Array = t.end_at(front)
	var hops := []
	var edge: int = nose[0]
	var x: float = nose[1]
	var out: int = nose[2]
	var gone := 0.0
	while gone < 220.0 and hops.size() < 12:
		hops.append([edge, x, out, gone])
		gone += game.plan.edges[edge].len - x if out > 0 else x
		var to: Vector2i = game.plan.onward(Vector2i(edge, 1 if out > 0 else 0))
		if to.x < 0:
			break
		edge = to.x
		out = 1 if to.y == 0 else -1
		x = 0.0 if to.y == 0 else game.plan.edges[edge].len
	if roads.has(t) and not roads[t].in and roads[t].from.x >= 0 and not hops.any(func(h): return Vector2i(h[0], 1 if h[2] > 0 else 0) == roads[t].from):
		drop(t)
	var may := road(t, {"hops": hops}, e.regulator > 0.0 or absf(t.speed) > 0.05)
	for z in locks:
		if locks[z] != t and absf(t.speed) > 1.0 and _over(t, z) and warned != Vector2i(-9, z):
			warned = Vector2i(-9, z)
			game.say("You have passed a signal at danger")
			game.sounds.touch("refuse")
	if warned.x == -9 and locks.has(warned.y) and locks[warned.y] != t:
		return
	if may[0] == INF:
		warned = Vector2i(-1, -1)
		return
	var where_ := Vector2i(-1, -1)
	for h in hops:
		if zone_of.has(Vector2i(h[0], 1 if h[2] > 0 else 0)):
			where_ = Vector2i(h[0], 1 if h[2] > 0 else 0)
			break
	if absf(t.speed) > 1.0 and may[0] < 45.0 and may[0] > 0.0 and warned != where_:
		warned = where_
		game.say("The signal is against you")


# --- the posts ------------------------------------------------------------

## Where a post stands beside the track for drivers coming along `way`: on their left. [place, turn]
static func beside(at: Vector2, way: Vector2) -> Array:
	return [at + Vector2(way.y, -way.x) * 2.6, atan2(way.y, -way.x)]


## Put posts where the junctions of these tables want them and have none.
func plant(tables: Array) -> void:
	measure()
	_fit_posts()
	for end in zone_of:
		if end in posts.values():
			continue
		var l: float = game.plan.edges[end.x].len
		var stood := false
		for side in [1.0, -1.0]:                # on the driver's left if there is room, or else on the right
			for back in [0.0, 5.0, 10.0, 16.0, 24.0]:
				var off: float = stops[end] + back
				if stood or off > l - 4.0:
					continue
				var d: float = l - off if end.y == 1 else off
				var at: Vector2 = game.plan.at(end.x, d)
				var way: Vector2 = game.plan.heading(end.x, d) * (1.0 if end.y == 1 else -1.0)
				var p: Array = beside(at, way)
				p[0] = at + (p[0] - at) * side
				if not game.land.table_at(p[0]) in tables or not game.land.on_board(p[0], 1.5) or game.plan.way(end.x, d) != 0:
					continue
				var hit: Array = game.plan.nearest(p[0], 2.2)
				if not hit.is_empty() or game.scenery.under(p[0], 0.5) >= 0 or absf(game.land.at(p[0].x, p[0].y) - game.plan.up(end.x, d)) > 1.2:
					continue
				game.scenery.add("signal", p[0].x, p[0].y, p[1])
				stood = true


func _fit_posts() -> void:
	posts.clear()
	for i in game.scenery.of("signal"):
		var face := Vector2(cos(i.turn), -sin(i.turn))      # the arm is read from this side
		var best := 42.0
		for end in zone_of:
			var l: float = game.plan.edges[end.x].len
			var p: Vector2 = game.plan.at(end.x, clampf(l - stops[end] if end.y == 1 else stops[end], 0.0, l))
			var d := minf(p.distance_to(Vector2(i.x, i.z)), game.plan.end_pos(end).distance_to(Vector2(i.x, i.z)))
			if d < best and game.plan.end_heading(end).dot(-face) > 0.5:
				best = d
				posts[i.id] = end


## Is the arm off for whoever comes up to this end?
func clear(end: Vector2i) -> bool:
	for t in roads:
		if roads[t].from == end and not roads[t].in:
			return true
	return false


var post_due := 0.0


func _show(delta: float) -> void:
	post_due -= delta
	if post_due < 0.0:
		post_due = 2.0
		_fit_posts()
	for i in game.scenery.of("signal"):
		if not game.scenery.nodes.has(i.id):
			continue
		if not arms.has(i.id) or not is_instance_valid(arms[i.id]):
			arms[i.id] = game.scenery.nodes[i.id].find_child("Arm*", true, false)
		var up: bool = posts.has(i.id) and clear(posts[i.id])
		arms[i.id].rotation.x = lerpf(arms[i.id].rotation.x, 0.75 if up else 0.0, 1.0 - exp(-delta * 7.0))


var arms := {}
