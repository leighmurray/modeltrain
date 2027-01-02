extends RefCounted
## The controller. One mind for the whole railway, where the crews each have only their own train to think of. It knows the
## road every train means to take, block by block, and runs them all on ahead in its head to see who would be kept waiting,
## and for how long. From that it gives the orders, and the crews only drive:
##
##   where each passenger train goes next, and whose turn it is to shunt
##   which road a train takes: the one that is best for everybody, not for that train alone
##   who waits at a passing place for whom, before either has got in the way of the other
##   who turns back, and when. No crew does that of its own accord, but at the end of the line or before a wreck
##
## The signals lie underneath, and still let nobody into danger whatever the controller thinks.

const PACE := 9.0             # centimetres a second, near enough, with starts and slow places
const DWELL := 11.0           # seconds at a platform
const STUCK := 400.0          # what it is worth not to have a train that never gets through
const FAR := 14               # blocks looked ahead
const LONGEST := 70.0         # no train is held longer than this for the sake of another

var game
var crew
var roads := {}               # train -> the blocks it means to run through: [[block, end it goes in by, end it comes out by, seconds]]
var holds := {}               # train -> [the train it waits for, the blocks that one has to be through with, since when]
var turns := {}               # train that is to set back -> when that was decided
var rested := {}              # train -> until when it is not to be held again
var clock := 0.0
var turned := {}              # train -> [when it last turned back, why, for whom]
var said := ""
var with_it := []
const GIVEN := 75.0           # seconds for which a train that has made way for others is left to do it
var thought := {}             # train -> [what things were like, what was decided]
var off := false              # for measuring how they get on without it
var looks := 0                # how many times it has run the railway forward


func _init(g, c) -> void:
	game = g
	crew = c


func forget() -> void:
	roads.clear()
	holds.clear()
	turns.clear()
	rested.clear()
	thought.clear()
	turned.clear()


func run(delta: float) -> void:
	clock += delta
	var all: Array = game.railway.trains
	for d in [roads, holds, turns, rested, thought, turned]:
		for t in d.keys():
			if not t in all:
				d.erase(t)
	for t in holds.keys():
		var h: Array = holds[t]
		if not h[0] in all or clock - h[2] > LONGEST or not _still_to_come(h[0], h[1]):
			if clock - h[2] > LONGEST:
				rested[t] = clock + 60.0
			holds.erase(t)
	for t in turns.keys():
		if clock - turns[t] > 6.0:
			turns.erase(t)


## Is this train still to go through any of these blocks, or in one of them?
func _still_to_come(t, blocks: Array) -> bool:
	var here: Dictionary = crew.signals.where.get(t, {})
	for b in blocks:
		if here.has(b) or roads.get(t, []).any(func(r): return r[0] == b):
			return true
	return false


# --- the roads they mean to take --------------------------------------------------

## A way, as the crews see it, in blocks. `cut` is how far along it the train has to go, if it is to stop there.
func road_of(t, way: Dictionary, cut := INF) -> Array:
	var s = crew.signals
	var out := []
	var last := -1
	var coaches: bool = t.cars.any(func(c): return c.spec.has("seats"))
	for h in way.hops:
		if h[3] > cut or out.size() >= FAR:
			break
		var b: int = s.chain_of.get(h[0], -1)
		if b < 0 or s.chains[b].zone >= 0:
			continue
		var l: float = game.plan.edges[h[0]].len
		var run: float = l - h[1] if h[2] > 0 else h[1]
		var stops := 0.0
		if coaches:
			for i in crew.stops:
				var at: Array = crew.stops[i]
				if at.size() > 2 and at[1] == h[0] and (at[2] - h[1]) * h[2] > 0.0:
					stops = DWELL
		if b == last:
			out[-1][3] += run / PACE + stops
			continue
		last = b
		var into := Vector2i(h[0], 0 if h[2] > 0 else 1)
		out.append([b, into, s._leaving(h[0], h[2]), run / PACE + stops])
	# from the end of the line it has to come back the same way, and nobody else can use it until it has
	if cut == INF and not out.is_empty() and not s.zone_of.has(out[-1][2]):
		for k in range(out.size() - 1, -1, -1):
			if out.size() >= FAR + 4:
				break
			var q: Array = out[k]
			var whole: float = s.chains[q[0]].len / PACE
			out.append([q[0], q[2], q[1], whole + (4.0 if k == out.size() - 1 else 0.0)])
			if k > 0 and s._fits(t, q[2], q[1]) and s.chains[q[0]].len < 400.0 and s.zone_of.has(q[1]) and not s.ways_round(q[1], q[0]).is_empty():
				break
	return out


## Where a train that nobody here is driving will go, as the points lie.
func _drifting(t) -> Array:
	var go := signf(t.speed)
	if absf(t.speed) < 0.5:
		return []
	var nose: Array = t.end_at(go > 0.0)
	var edge: int = nose[0]
	var x: float = nose[1]
	var out: int = nose[2]
	var way := {"hops": []}
	var gone := 0.0
	while gone < 250.0:
		way.hops.append([edge, x, out, gone])
		gone += game.plan.edges[edge].len - x if out > 0 else x
		var to: Vector2i = game.plan.onward(Vector2i(edge, 1 if out > 0 else 0))
		if to.x < 0:
			break
		edge = to.x
		out = 1 if to.y == 0 else -1
		x = 0.0 if to.y == 0 else game.plan.edges[edge].len
	return road_of(t, way)


# --- running it forward -----------------------------------------------------------

## Play the railway on from now. `mine` is the road to suppose for train `who`, `held` is who waits for whom, and `back` says that
## `who` has turned round. Gives { "cost", "stuck": trains that never get through, "by": train -> who it was first kept waiting by }.
func look(who, mine: Array, held: Dictionary, back := false) -> Dictionary:
	looks += 1
	var s = crew.signals
	var all: Array = game.railway.trains
	var n: int = all.size()
	var road := []
	var at := PackedInt32Array()           # which block of its road each is in; -1 if it is not in the first yet
	var ready := PackedFloat32Array()      # when it will be at the end of it
	var weight := PackedFloat32Array()
	var due := PackedFloat32Array()        # how long it would take with nobody in the way
	var occ := {}                          # block -> [[train, the end it is making for or null, until]]
	var said := []                         # blocks promised to each
	var locks := {}                        # junction -> [train, until]
	var open := []
	var late := 0.0
	for i in n:
		var t = all[i]
		var r: Array = mine if t == who else roads.get(t, [])
		if crew._driver(t) == null:
			r = _drifting(t)
		elif crew._going(t) == 0.0:
			r = []                            # standing by
		road.append(r)
		said.append([])
		at.append(0)
		ready.append(0.0)
		weight.append(1.0)
		var free := 0.0
		for q in r:
			free += q[3]
		due.append(free)
		var here: Dictionary = s.where.get(t, {})
		for b in here:
			occ.get_or_add(b, []).append([i, null if r.is_empty() else r[0][2] if b == r[0][0] else here[b] if not (back and t == who) else s._out_of(here[b]) if here[b] != null else null, INF])
		if r.is_empty():
			continue
		var e = crew._driver(t)
		var st: Dictionary = crew.state.get(e, {}) if e else {}
		weight[i] = 1.0 + minf(st.get("kept", 0.0) / 40.0, 3.0) + (0.6 if not st.get("trip", []).is_empty() else 0.0)
		ready[i] = r[0][3]
		if st.get("hold", -1) >= 0 or st.get("drink") != null or not st.get("task", {}).is_empty():
			ready[i] += 6.0
		open.append(i)
		if not here.has(r[0][0]):
			occ.get_or_add(r[0][0], []).append([i, r[0][2], INF])
		for b in here:
			if b != r[0][0]:                  # its tail is still to follow
				_let_go(occ, b, i, t.length / PACE + 1.0)
		if not (back and t == who):
			for a in s.roads.get(t, {}).get("ahead", []):
				said[i].append(a[0])
				occ.get_or_add(a[0], []).append([i, a[1], INF])
	for z in s.locks:
		var i: int = all.find(s.locks[z])
		if i >= 0:
			locks[z] = [i, INF if road[i].is_empty() else all[i].length / PACE + 2.0]
	var now := 0.0
	var by := {}
	for step in 400:
		var moved := false
		for i in open.duplicate():
			if ready[i] > now + 0.01:
				continue
			var r: Array = road[i]
			if at[i] + 1 >= r.size():                    # out of sight, or where it wanted to be
				open.erase(i)
				late += maxf(0.0, now - due[i]) * weight[i]
				var later := now + (40.0 if s.returns(all[i], r[at[i]][0]) else 4.0)     # or it is only there to set back
				for b in occ:
					_let_go(occ, b, i, later)
				moved = true
				continue
			if r[at[i] + 1][0] == r[at[i]][0]:           # it turns round
				at[i] += 1
				for o in occ.get(r[at[i]][0], []):
					if o[0] == i:
						o[1] = r[at[i]][2]
				ready[i] = now + r[at[i]][3]
				moved = true
				continue
			var stop = _may_go(i, all, road, at, occ, said, locks, held, now)
			if stop != null:
				if stop >= 0 and not by.has(all[i]):
					by[all[i]] = all[stop]
				continue
			var was: Array = r[at[i]]
			at[i] += 1
			var into: Array = r[at[i]]
			var clear: float = now + all[i].length / PACE + 2.0
			_let_go(occ, was[0], i, clear)
			var z: int = s.zone_of.get(was[2], -1)
			if z >= 0:
				locks[z] = [i, clear]
			if into[0] in said[i]:
				said[i].erase(into[0])
			ready[i] = now + into[3]
			moved = true
		if open.is_empty():
			break
		if moved:
			continue
		# on to the next thing that happens
		var next := INF
		for i in open:
			if ready[i] > now + 0.01:
				next = minf(next, ready[i])
		for b in occ:
			for o in occ[b]:
				if o[2] > now + 0.01:
					next = minf(next, o[2])
		for z in locks:
			if locks[z][1] > now + 0.01:
				next = minf(next, locks[z][1])
		if next == INF or now > 400.0:
			break
		now = next
	var stuck := []
	for i in open:
		if ready[i] <= now + 0.01:
			stuck.append(all[i])
			late += STUCK * weight[i]
	return {"cost": late, "stuck": stuck, "by": by}


func _let_go(occ: Dictionary, b: int, i: int, when: float) -> void:
	for o in occ.get(b, []):
		if o[0] == i:
			o[2] = minf(o[2], when)


## May this one leave its block for the next, as far as somewhere it can be passed? Gives null, or who is in the way (-1 for nobody).
func _may_go(i: int, all: Array, road: Array, at: PackedInt32Array, occ: Dictionary, said: Array, locks: Dictionary, held: Dictionary, now: float):
	var s = crew.signals
	var r: Array = road[i]
	var here: Array = r[at[i]]
	var z: int = s.zone_of.get(here[2], -1)
	if z >= 0 and locks.has(z) and locks[z][0] != i and locks[z][1] > now + 0.01:
		return locks[z][0]
	if r[at[i] + 1][0] in said[i]:
		return null
	if at[i] == 0 and held.has(all[i]):                 # told to wait for somebody
		var j: int = all.find(held[all[i]][0])
		if j >= 0:
			for b in held[all[i]][1]:
				for o in occ.get(b, []):
					if o[0] == j and o[2] > now + 0.01:
						return j
				for k in range(at[j], road[j].size()):
					if road[j][k][0] == b:
						return j
	var mine := []
	var room: float = s.space(r[at[i] + 1][1], r[at[i] + 1][2]) - all[i].length
	for k in range(at[i] + 1, r.size()):
		var b: int = r[k][0]
		for o in occ.get(b, []):
			if o[0] == i or o[2] <= now + 0.01:
				continue
			if o[1] == null or o[1] != r[k][2]:
				return o[0]
			if k == at[i] + 1:
				if not s.zone_of.has(r[k][2]):
					return o[0]
				room -= all[o[0]].length + 13.0
				if room < 0.0:
					return o[0]
		mine.append([b, r[k][2]])
		if s._fits(all[i], r[k][1], r[k][2]) and _passes(r[k][2], b, i, occ, now):
			break
	for m in mine:
		occ.get_or_add(m[0], []).append([i, m[1], INF])
		said[i].append(m[0])
	return null


## Could somebody coming the other way get past a train waiting here?
func _passes(out: Vector2i, block: int, i: int, occ: Dictionary, now: float) -> bool:
	var s = crew.signals
	if not s.zone_of.has(out):
		return false
	for end in s.ways_round(out, block):
		if not occ.get(s.chain_of[end.x], []).any(func(o): return o[0] != i and o[2] > now + 0.01 and (o[1] == null or o[1] == end)):
			return true
	return false


# --- deciding ---------------------------------------------------------------------

## Which way is this train to go? `could` is every way there is, [[how well it suits the crew, the way, what is met on it, how far it still is to where
## the train is bound, or INF if that is not the way there]]. The crew have no say: the controller takes the one that costs the whole railway least
## time, settles who waits for whom, and turns the train round if that is the quickest for everybody. Gives the number of the way.
func choose(t, could: Array, cut: float, bound := {}) -> int:
	if off:
		return 0
	var s = crew.signals
	var all: Array = game.railway.trains
	var led: bool = could.any(func(c): return c[3] < INF)
	var options := []                                  # [number, road, seconds to where it is bound, turned round?]
	var order := range(could.size())
	if led:
		order.sort_custom(func(a, b): return could[a][3] < could[b][3] if could[a][3] != could[b][3] else could[a][0] > could[b][0])
	for k in order:
		if options.size() >= 5:
			break
		if not s.keeps(t, could[k][1]) and could.any(func(c): return s.keeps(t, c[1])):
			continue
		if led and could[k][3] == INF or not led and could[k][0] < could[0][0] - 500.0:
			continue
		var r := road_of(t, could[k][1], cut)
		if not options.any(func(o): return o[1] == r):
			options.append([k, r, (could[k][3] if led else could[0][0] - could[k][0]) / PACE, false])
	if options.is_empty():
		return 0
	# nothing has changed since the last time it was asked? Then the answer is the same.
	var now := [options.map(func(o): return o[1].map(func(q): return q[2])), all.map(func(o): return [s.where.get(o, {}).keys(), s.roads.get(o, {}).get("ahead", []), crew._going(o) == 0.0])].hash()
	var was: Array = thought.get(t, [])
	if not was.is_empty() and was[0] == now and clock - was[2] < 3.0:
		for o in options:
			if o[1].map(func(q): return q[0]) == was[1]:
				roads[t] = o[1]
				return o[0]
	var e = crew._driver(t)
	var st: Dictionary = crew.state.get(e, {})
	var nearest: float = options[0][2]
	if absf(t.speed) < 0.1 and led and st.get("kept", 0.0) > 3.0 and st.get("trip", []).is_empty() and not bound.is_empty() and clock > rested.get(t, 0.0) and s.followed(t) == null:
		options.append_array(_backward(t, e, bound))
	var others := holds.duplicate()
	others.erase(t)
	var best := {}
	var least := INF
	for o in options:
		var lost: float = o[2] - nearest
		if not was.is_empty() and o[1].map(func(q): return q[0]) != was[1]:
			lost += 6.0                                   # not for the sake of a few seconds
		var plain := look(t, o[1], others, o[3])
		if plain.cost + lost < least:
			least = plain.cost + lost
			best = {"take": o, "hold": [], "then": plain}
		if clock < rested.get(t, 0.0) or o[1].size() < 2 or o[3] or plain.cost < 5.0:
			continue
		# or would it be better for everybody to let somebody by first?
		for other in all:
			if other == t or others.has(other) and others[other][0] == t or roads.get(other, []).is_empty() or crew._driver(other) == null or crew._going(other) == 0.0:
				continue
			var blocks := _contested(o[1], roads[other])
			if blocks.is_empty():
				continue
			var with := others.duplicate()
			with[t] = [other, blocks, clock]
			var so := look(t, o[1], with)
			var extra := 4.0 if holds.get(t, [null])[0] != other else 0.0
			if so.cost + lost + extra < least:
				least = so.cost + lost + extra
				best = {"take": o, "hold": [other, blocks], "then": so}
	if best.take[3]:                                      # it is to go back the other way
		turns[t] = clock
		holds.erase(t)
		thought.erase(t)
		return options[0][0]
	roads[t] = best.take[1]
	s.trim(t, best.take[1])
	if best.hold.is_empty():
		holds.erase(t)
	elif holds.get(t, [null])[0] == best.hold[0]:
		holds[t][1] = best.hold[1]
	else:
		holds[t] = [best.hold[0], best.hold[1], clock]
	thought[t] = [now, best.take[1].map(func(q): return q[0]), clock]
	if t in best.then.stuck:
		_untangle(best.then)
	return best.take[0]


## The ways it could take to the same place if it turned round where it stands.
func _backward(t, e, bound: Dictionary) -> Array:
	var out := []
	var tail: Array = t.end_at(signf(e.reverser) * e.face < 0.0)
	for w in crew._ways(tail[0], tail[1], tail[2]):
		var far: float = crew._by_road(w, bound.goal, bound.far)
		var met: Dictionary = crew._met(w, t)
		if far == INF or w.dead < 25.0 or met.keys().any(func(o): return met[o][0] < 25.0):
			continue
		out.append([-1, road_of(t, w), far / PACE + 18.0, true])
	out.sort_custom(func(a, b): return a[2] < b[2])
	return out.slice(0, 2)


## Whose turn is it to shunt? One at a time in any one part of the railway, and the one that has waited longest first.
func may_shunt(e) -> bool:
	if crew.leaves.size() >= 3 or crew._free(e).is_empty():
		return false
	for o in crew.state:
		if o != e and not crew.leaves.has(o) and o.train != null and crew.state[o].wish > crew.state[e].wish and crew.state[o].rest <= 0.0 and not game.supply.desperate(o.train) and not crew._free(o).is_empty():
			return false
	return true


## The blocks that both mean to run through in opposite directions, before this one's next few are behind it.
func _contested(mine: Array, its: Array) -> Array:
	var out := []
	for k in range(1, mini(mine.size(), 7)):
		for q in its:
			if q[0] == mine[k][0] and q[2] != mine[k][2]:
				out.append(q[0])
	return out


## However they go on from here, some of them never get through. Who should set back, to cost everybody the least?
func _untangle(then: Dictionary) -> void:
	if not turns.is_empty():
		return
	var best = null
	var least: float = then.cost - 60.0
	for t in then.stuck:
		var e = crew._driver(t)
		if e == null or absf(t.speed) > 0.1 or crew.signals.followed(t) != null or crew.state.get(e, {}).get("stuck", 0.0) < 4.0 or clock < rested.get(t, 0.0) - 50.0:
			continue
		var tail: Array = t.end_at(signf(e.reverser) * e.face < 0.0)
		var tried := []
		for w in crew._ways(tail[0], tail[1], tail[2]):
			var met: Dictionary = crew._met(w, t)
			if met.keys().any(func(o): return met[o][0] < 25.0) or w.dead < 25.0 or tried.size() >= 3:
				continue
			var r := road_of(t, w)
			if r in tried:
				continue
			tried.append(r)
			var so := look(t, r, {}, true)
			var extra: float = 20.0 * crew.state[e].get("gave", 0)        # they take it in turns
			if so.cost + extra < least:
				least = so.cost + extra
				best = t
	if best != null:
		turns[best] = clock


## A train stands with something in the way. Is it the one to go back? 1 if it is, -1 if it is for another to, 0 if that is not settled, and
## it must use its own sense: a wreck ahead, or nobody else concerned.
func back_out(e, t, s: Dictionary, patience: float) -> int:
	if s.stuck > 7.0 and patience > 7.0:
		var ring := _ring(t)
		if not ring.is_empty() and not t in ring:     # only if it is hemming them in, and none of them can move until it does
			if ring.any(func(o): return crew._room_behind(o) >= 25.0):
				ring = []
		elif not ring.is_empty() and s.stuck < 20.0 and ring.any(func(o): return o != t and _sooner(o, t)):
			return -1                                 # somebody else should be the one, if it is ready to
		if not ring.is_empty() and crew._room_behind(t) >= 25.0:
			s.gave = s.get("gave", 0) + 1
			said = "ring"
			with_it = ring
			return 1
	if turns.has(t):                                  # settled beforehand, in choosing the roads
		turns.erase(t)
		rested[t] = clock + 30.0
		said = "told"
		s.gave = s.get("gave", 0) + 1
		return 1
	return 0


## Has this train lately turned back for another, or another for it? Then it is not to turn as well, so long as the one that is making way
## is getting on with it.
func sent_back(t) -> bool:
	for o in turned:
		var a: Array = turned[o]
		if clock - a[0] > GIVEN or not a[1] in ["ring", "told", "own"] or crew._driver(a[2]) == null and a[3].is_empty():
			continue
		if o == t or a[2] == t or t in a[3]:
			if crew.state.get(crew._driver(o), {}).get("stuck", 0.0) < 15.0:
				return true
	return false


## The trains that are all standing waiting for one another, or []. This one may be among them, or waiting behind them.
func _ring(t) -> Array:
	var all := [t]
	var at = t
	for i in 6:
		var e = crew._driver(at)
		if e == null or not crew.state.has(e) or absf(at.speed) > 0.1 or crew.state[e].may.size() < 3 or crew.state[e].hold >= 0:
			return []
		at = crew.state[e].may[2] if crew.state[e].may[2] != null else crew.state[e].wait_for
		if at == null or not at in game.railway.trains:
			return []
		if at == t:
			return all if all.size() > 1 else []
		if at in all:
			return all.slice(all.find(at))        # this train is only behind it
		all.append(at)
	return []


## Of two trains in a ring, should `a` back out of it sooner than `b`? They take turns, or the one with the most room would
## be sent back for ever and never get its work done; between equals, it is the one with more room.
func _sooner(a, b) -> bool:
	var room := [crew._room_behind(a), crew._room_behind(b)]
	if (room[0] < 25.0) != (room[1] < 25.0):
		return room[1] < 25.0
	var gave := [crew.state[crew._driver(a)].get("gave", 0), crew.state[crew._driver(b)].get("gave", 0)]
	if gave[0] != gave[1]:
		return gave[0] < gave[1]
	return room[0] > room[1] if absf(room[0] - room[1]) > 0.1 else a.cars[0].id < b.cars[0].id


## Where should this passenger train go next? `could` is [[how much it is wanted there, the place, which way the train sets off]], and what
## it would cost everybody in waiting is taken off: so they do not all make for the same piece of single line at once.
func bound_for(t, could: Array) -> int:
	could.sort_custom(func(a, b): return a[0] > b[0])
	if off or could.size() < 2:
		return could[0][1] if not could.is_empty() else -1
	var best := -INF
	var to: int = could[0][1]
	var e = crew._driver(t)
	var front: bool = signf(e.reverser) * e.face > 0.0
	if crew.signals.followed(t) != null and could.any(func(c): return c[2] == front):      # not back into the one behind
		could = could.filter(func(c): return c[2] == front)
		to = could[0][1]
	for c in could.slice(0, 7):
		if c[0] < could[0][0] - 400.0:
			break
		var road := _road_to(t, c[2], crew.stops[c[1]])
		if road.is_empty():
			continue
		var worth: float = c[0] - look(t, road, {}, c[2] != front).cost * 3.0
		if worth > best:
			best = worth
			to = c[1]
	return to


## The shortest way to a place, all of it, in blocks.
func _road_to(t, front: bool, goal: Array) -> Array:
	var far: Dictionary = crew.roads_to(goal)
	var nose: Array = t.end_at(front)
	var edge: int = nose[0]
	var x: float = nose[1]
	var out: int = nose[2]
	var gone := 0.0
	var way := {"hops": []}
	for n in 60:
		way.hops.append([edge, x, out, gone])
		if edge == goal[1] and (goal[2] - x) * out >= 0.0:
			break
		gone += game.plan.edges[edge].len - x if out > 0 else x
		var best := INF
		var next := Vector2i(-1, 0)
		for o in game.plan.links[Vector2i(edge, 1 if out > 0 else 0)]:
			var d: float = far.get(Vector2i(o.x, 1 if o.y == 0 else -1), INF)
			if d < best:
				best = d
				next = o
		if next.x < 0:                                   # the end of the line, from where it will come back
			break
		edge = next.x
		out = 1 if next.y == 0 else -1
		x = 0.0 if next.y == 0 else game.plan.edges[edge].len
	return road_of(t, way)


## For the signals: is this train to wait here, and for whom?
func waits_for(t):
	return holds[t][0] if holds.has(t) else null
