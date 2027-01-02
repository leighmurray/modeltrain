extends RefCounted
## The dispatcher. No train moves until it has been given a whole path, timed to fit between everybody else's, to where it is going and on
## to somewhere it can stand without being in the way. This is how it is done on real lines and in the planners that win the railway
## scheduling contests, and there are three rules to it:
##
##   1. A path is only given if it can be run to the end along with all those given already (`_project` plays them all through to see).
##   2. For every piece of track there is a list of who goes over it and in what order, and a train goes in when those before it have left.
##      A late train makes others wait, but it can never make them wait for each other.
##   3. Every path ends in a haven: a loop, platform or siding with a way round it that no other train is standing on.
##
## So nobody meets nose to nose, and there is nothing to sort out afterwards. The track is in pieces: junctions, each of them one piece, and
## the blocks between them, the long ones cut into sections so that trains can follow one another. Trains that the crews do not drive are
## not in the plan, and it goes round them.

const PACE := 9.0              # centimetres a second, near enough, with starts and slow places
const DWELL := 11.0            # seconds at a platform
const TURN := 4.0              # to stop and set off the other way
const GAP := 1.5               # between one train leaving a piece of track and the next going in
const SECTION := 95.0          # the shortest that a long block is cut into
const AHEAD := 75.0            # how far off a train is given the next piece
const MOST := 900              # steps tried in looking for a path
const FIRST := 1000            # sections are numbered from here, junctions from 0

var game
var crew
var clock := 0.0
var orient := {}               # edge -> which way it lies in its chain
var base := {}                 # edge -> how far along its chain it begins
var secs := {}                 # chain -> [[piece, from, to]]
var block_of := {}             # section -> chain
var closed := {}               # chains with a turntable in them
var routes := {}               # end of a block -> the ways through the junction: [[chain, direction], ...]
var plans := {}                # train -> Plan
var order := {}                # piece -> the entries for it, in the order they are to go
var foreign := {}              # piece -> a train that no crew drives, or a claim by the player's
var walls := {}                # chain -> [[how far along, train or null, what]]: things standing on it
var cleared := {}              # end of a block -> the train for which the signal there is off
var turned := {}               # train -> [when it last turned round on its path, where]
var tried := 0                 # how many searches there have been, for measuring
var steps := 0
var hit = null                 # what stood in the way in the last search


## Leave to be on one piece of track, for one train.
class Entry:
	var t
	var res := 0
	var run := 0
	var rel := INF             # where its nose is when its tail has left
	var from := 0.0
	var to := -1.0
	var ok := false
	var done := false


class Plan:
	var t
	var runs: Array = []       # { "front", "pieces": [[chain, direction, from, to]], "end" }
	var steps: Array = []      # { "run", "at", "limit", "claims", "ok", "turn" }
	var r := 0
	var pos := 0.0
	var gate := {}             # where it is going: { "run", "pos", "dwell", "goal", "done" }
	var arrive := 0.0
	var finish := 0.0
	var pen := 0.0
	var long := 0.0
	var by = null              # who it is waiting for
	var why := ""


class Step:
	var time := 0.0
	var pen := 0.0
	var f := 0.0
	var pieces: Array = []
	var pos := 0.0
	var limit := 0.0
	var front := true
	var stage := 0
	var held := {}             # piece -> [until when it may have it, where its nose is when it leaves]
	var prev: Step = null
	var kind := ""
	var at := 0.0              # where it had to have leave
	var claims: Array = []
	var goal := {}
	var start := 0.0


func _init(g, c) -> void:
	game = g
	crew = c


func forget() -> void:
	plans.clear()
	order.clear()
	foreign.clear()
	cleared.clear()
	turned.clear()


# --- the track in pieces ----------------------------------------------------------

func measure() -> void:
	forget()
	var s = crew.signals
	orient.clear()
	base.clear()
	secs.clear()
	block_of.clear()
	closed.clear()
	routes.clear()
	havens.clear()
	var next := FIRST
	for c in s.chains.size():
		var ch: Dictionary = s.chains[c]
		var at: Vector2i = ch.ends[0]
		var gone := 0.0
		for e in ch.edges:
			orient[e] = 1 if at.y == 0 else -1
			base[e] = gone
			gone += game.plan.edges[e].len
			if game.plan.edges[e].has("bridge"):
				closed[c] = true
			var on: Array = game.plan.links[Vector2i(at.x, 1 - at.y)]
			if on.size() == 1:
				at = on[0]
		if ch.zone >= 0:
			secs[c] = [[ch.zone, 0.0, ch.len]]
			continue
		var n := maxi(1, int(ch.len / SECTION))
		secs[c] = []
		for k in n:
			secs[c].append([next, ch.len * k / n, ch.len * (k + 1) / n])
			block_of[next] = c
			next += 1


## A place on the track as [chain, how far along it].
func _spot(edge: int, x: float) -> Array:
	return [crew.signals.chain_of[edge], base[edge] + (x if orient[edge] > 0 else game.plan.edges[edge].len - x)]


## And back again: [edge, how far along it, direction].
func _edge_at(c: int, u: float, dir: int) -> Array:
	for e in crew.signals.chains[c].edges:
		var l: float = game.plan.edges[e].len
		if u <= base[e] + l + 0.001:
			return [e, clampf(u - base[e] if orient[e] > 0 else base[e] + l - u, 0.0, l), dir * orient[e]]
	var last: int = crew.signals.chains[c].edges[-1]
	return [last, game.plan.edges[last].len if orient[last] > 0 else 0.0, dir * orient[last]]


func _end(c: int, dir: int) -> Vector2i:
	return crew.signals.chains[c].ends[1 if dir > 0 else 0]


## The ways on from the end of a block, each of them as the chains it goes through, up to the next block.
func _routes(end: Vector2i) -> Array:
	if routes.has(end):
		return routes[end]
	var s = crew.signals
	var found := []
	var open := [[end, []]]
	while not open.is_empty():
		var now: Array = open.pop_front()
		for to in game.plan.links[now[0]]:
			var c: int = s.chain_of[to.x]
			var dir := 1 if s.chains[c].ends[0] == to else -1
			if closed.has(c) or now[1].any(func(q): return q[0] == c):
				continue
			var way: Array = now[1] + [[c, dir]]
			if s.chains[c].zone < 0:
				found.append(way)
			else:
				open.append([_end(c, dir), way])
	routes[end] = found
	return found


## Where a train stops short of the end of a section, measured along the piece.
func _stop(c: int, k: int, dir: int) -> float:
	var l: float = crew.signals.chains[c].len
	var all: Array = secs[c]
	if dir > 0 and k < all.size() - 1:
		return all[k][2] - 3.0
	if dir < 0 and k > 0:
		return l - all[k][1] - 3.0
	var end := _end(c, dir)
	if crew.signals.zone_of.has(end):
		return l - crew.signals.stops[end]
	return l - (3.4 if game.plan.links[end].is_empty() else 3.0)


func _section(c: int, u: float) -> int:
	var all: Array = secs[c]
	for k in all.size():
		if u <= all[k][2]:
			return k
	return all.size() - 1


## What a train has, standing with its nose at `pos` on a path: piece -> where its nose will be when it has left.
func _has(pieces: Array, pos: float, long: float) -> Dictionary:
	var s = crew.signals
	var out := {}
	var tail := pos - long
	for i in pieces.size():
		var p: Array = pieces[i]
		if p[3] < tail - 40.0 or p[2] > pos + 1.0:
			continue
		var z: int = s.chains[p[0]].zone
		if z >= 0:
			if p[3] > tail and p[2] < pos:
				out[z] = INF
				for k in range(i + 1, pieces.size()):
					if s.chains[pieces[k][0]].zone < 0:
						out[z] = pieces[k][2] + s.stops.get(_end(pieces[k][0], -pieces[k][1]), 3.0) - 2.0 + long
						break
			continue
		for q in secs[p[0]]:
			var a: float = p[2] + (q[1] if p[1] > 0 else p[3] - p[2] - q[2])
			var b: float = a + q[2] - q[1]
			if b > tail and a < pos:
				out[q[0]] = b + long + 1.0
		var ahead: int = s.zone_of.get(_end(p[0], p[1]), -1)
		if ahead >= 0 and p[3] > tail and pos > p[3] - s.stops[_end(p[0], p[1])] + 3.0 and not out.has(ahead):
			out[ahead] = INF
			if i + 1 < pieces.size() and s.chains[pieces[i + 1][0]].zone < 0:
				out[ahead] = pieces[i + 1][2] + s.stops.get(_end(pieces[i + 1][0], -pieces[i + 1][1]), 3.0) - 2.0 + long
		var back: int = s.zone_of.get(_end(p[0], -p[1]), -1)
		if back >= 0 and p[2] < pos:
			var free: float = p[2] + s.stops[_end(p[0], -p[1])] - 2.0
			if tail < free and p[3] > tail:
				out[back] = free + long
	return out


## The track a train stands on, as a path with its nose at the end.
func _path(t, front: bool) -> Array:
	var segs: Array = t.segs.duplicate()
	if not front:
		segs.reverse()
	var s = crew.signals
	var out := []
	var tail: Array = t.end_at(not front)
	for q in segs:
		var c: int = s.chain_of[q[0]]
		var dir: int = q[1] * orient[q[0]] * (1 if front else -1)
		if not out.is_empty() and out[-1][0] == c and out[-1][1] == dir:
			continue
		var l: float = s.chains[c].len
		if out.is_empty():
			var at: Array = _spot(tail[0], tail[1])
			var gone: float = at[1] if dir > 0 else l - at[1]
			out.append([c, dir, -gone, l - gone])
		else:
			out.append([c, dir, out[-1][3], out[-1][3] + l])
	return out


# --- who goes when ----------------------------------------------------------------

func _add(e: Entry, first := false) -> void:
	var all: Array = order.get_or_add(e.res, [])
	if first:
		all.insert(0, e)
		return
	var k := all.size()
	while k > 0 and all[k - 1].from > e.from + 0.001:
		k -= 1
	all.insert(k, e)


func _drop(t, kept := []) -> void:
	for res in order:
		order[res] = order[res].filter(func(e): return e.t != t or e in kept)


## Take a train into the plan where it stands. It keeps the track under it, and goes nowhere until it is given a path.
func _stand(t, front: bool) -> Plan:
	_drop(t)
	var p := Plan.new()
	p.t = t
	p.pos = t.length
	p.long = t.length
	var pieces := _path(t, front)
	p.runs = [{"front": front, "pieces": pieces, "end": t.length}]
	var claims := []
	var has := _has(pieces, t.length, t.length)
	for res in has:
		# two that stand over the edge of the same junction cannot both have it: the second has to ask like anybody else
		if res < FIRST and order.get(res, []).any(func(e): return e.ok and not e.done) and not pieces.any(func(q): return crew.signals.chains[q[0]].zone == res):
			continue
		claims.append(_entry(t, res, 0, has[res], true))
	p.steps = [{"run": 0, "at": t.length, "limit": t.length, "claims": claims, "ok": true, "turn": false}]
	for e in claims:
		_add(e, true)
	plans[t] = p
	return p


func _entry(t, res: int, run: int, rel: float, ok: bool) -> Entry:
	var e := Entry.new()
	e.t = t
	e.res = res
	e.run = run
	e.rel = rel
	e.ok = ok
	e.from = -1.0 if ok else 0.0
	return e


## Play all the paths through from now, keeping to the order. Gives the trains that would never get to the end: there are none, unless
## something has happened that was not in the plan.
func _project() -> Array:
	var open := []
	for t in plans:
		var p: Plan = plans[t]
		for s in p.steps:
			for e in s.claims:
				e.to = -1.0
		open.append({"p": p, "time": clock, "run": p.r, "pos": p.pos, "k": 0, "gate": p.gate.is_empty() or p.gate.done})
	var more := true
	while more:
		more = false
		for o in open.duplicate():
			var p: Plan = o.p
			while o.k < p.steps.size():
				var s: Dictionary = p.steps[o.k]
				if not s.ok:
					_go(o, s.run, s.at)
					if not s.turn:
						var late: float = o.time
						var known := true
						for e in s.claims:
							var before = _before(e)
							if before != null and not (before.to >= 0.0 and before.to < INF):
								known = false
								break
							if before != null:
								late = maxf(late, before.to + GAP)
						if not known:
							break
						o.time = late
					for e in s.claims:
						e.from = o.time
				o.k += 1
				more = true
			if o.k >= p.steps.size():
				_go(o, p.runs.size() - 1, p.runs[-1].end)
				for s in p.steps:
					for e in s.claims:
						if e.to < 0.0:
							e.to = INF
				p.finish = o.time
				open.erase(o)
				more = true
	return open.map(func(o): return o.p.t)


func _before(e: Entry):
	var all: Array = order[e.res]
	for k in range(all.find(e) - 1, -1, -1):
		if all[k].t != e.t and not all[k].done:
			return all[k]
	return null


## On to a place further along its path, letting go of the track behind it.
func _go(o: Dictionary, run: int, pos: float) -> void:
	var p: Plan = o.p
	while o.run < run:
		_roll(o, p.runs[o.run].end)
		o.time += TURN
		for s in p.steps:
			for e in s.claims:
				if e.run == o.run and e.to < 0.0:
					e.to = o.time
		o.run += 1
	_roll(o, pos)


func _roll(o: Dictionary, pos: float) -> void:
	var p: Plan = o.p
	if not o.gate and p.gate.run == o.run and p.gate.pos <= pos + 0.01:
		o.gate = true
		_roll(o, p.gate.pos)
		p.arrive = o.time
		o.time += p.gate.left if p.gate.has("left") else p.gate.dwell
	for s in p.steps:
		for e in s.claims:
			if e.run == o.run and e.to < 0.0 and e.rel <= pos:
				e.to = o.time + maxf(0.0, e.rel - o.pos) / PACE
	o.time += maxf(0.0, pos - o.pos) / PACE
	o.pos = maxf(pos, o.pos)


## Everything that is to come after what it has already been given leave for is taken back.
func _cut(t) -> Array:
	var p: Plan = plans[t]
	var was := [p.runs.duplicate(), p.steps.duplicate(), p.gate, {}, []]
	for s in p.steps:
		for e in s.claims:
			was[4].append([e, e.rel])
	for res in order:
		if order[res].any(func(e): return e.t == t and not e.ok):
			was[3][res] = order[res].duplicate()
			order[res] = order[res].filter(func(e): return e.t != t or e.ok)
	p.runs = p.runs.slice(0, p.r + 1)
	p.runs[-1] = p.runs[-1].duplicate()
	p.steps = p.steps.filter(func(s): return s.ok)
	p.runs[-1].end = maxf(p.pos, p.steps.filter(func(s): return s.run == p.r).map(func(s): return s.limit).max())
	p.runs[-1].pieces = p.runs[-1].pieces.filter(func(q): return q[2] < p.runs[-1].end)
	p.gate = {}
	return was


func _put_back(t, was: Array) -> void:
	var p: Plan = plans[t]
	for s in p.steps:
		for e in s.claims:
			if not e.ok:
				order[e.res].erase(e)
	p.runs = was[0]
	p.steps = was[1]
	p.gate = was[2]
	for res in was[3]:
		order[res] = was[3][res]
	for q in was[4]:
		q[0].rel = q[1]


# --- looking for a path -------------------------------------------------------------

var busy := {}                 # piece -> [[from, to, train]] while looking

func _busy(res: int, t) -> Array:
	if busy.has(res):
		return busy[res]
	var out := []
	for e in order.get(res, []):
		if e.t != t and not e.done and not e.t in through:
			out.append([e.from, e.to, e.t])
	if foreign.has(res) and foreign[res] != t and foreign[res] != null:
		out.push_front([-1.0, clock + 25.0, foreign[res]])
	if game.tide.shut and _sands(res) and not game.tide.astride(t):
		out.push_front([-1.0, clock + 90.0, null])
	busy[res] = out
	return out


## When can it have all of these, from `when` on? [the time, until when], or [].
func _fit(claims: Array, when: float, t) -> Array:
	var again := true
	while again:
		again = false
		for res in claims:
			for b in _busy(res, t):
				if b[0] - GAP <= when and b[1] + GAP > when:
					if b[1] == INF:
						return []
					when = b[1] + GAP
					again = true
	return [when]


func _until(res: int, when: float, t) -> float:
	var out := INF
	for b in _busy(res, t):
		if b[0] - GAP > when:
			out = minf(out, b[0] - GAP)
	return out


var through: Array = []        # trains to be left out, when finding out who is in the way
var avoid := {}                # pieces that it is not to come to rest on

## Find a path for a train from where it is (or from as far as it has leave to go) to any of these goals, and on to a haven.
##   goal: { "chain", "u", "off": how far from the front of the train what is to stand there is, "pen", "dwell", "slack", ... }
## Gives the last Step of the path, or null.
func _search(t, goals: Array, strict: bool, turn_pen: float, wait := 0.0) -> Step:
	tried += 1
	hit = null
	busy.clear()
	var p: Plan = plans[t]
	var s = crew.signals
	var run: Dictionary = p.runs[-1]
	var long: float = t.length
	var far := _estimate(goals, turn_pen)
	var first := Step.new()
	first.time = clock + wait
	first.pieces = run.pieces
	first.front = run.front
	first.pos = minf(p.pos + (t.speed * t.speed / 5.0 + 2.0 if absf(t.speed) > 0.3 else 0.0), run.end)
	first.limit = maxf(run.end, p.pos)
	var has := _has(run.pieces, first.pos, long)
	for st in p.steps:
		for e in st.claims:
			if not e.done and e.run == p.r:
				first.held[e.res] = [_until(e.res, clock, t), e.rel]
	for res in has:
		if not first.held.has(res) and res >= FIRST:
			first.held[res] = [_until(res, clock, t), has[res]]
	var heap := []
	var best := {}
	if absf(t.speed) < 0.1:
		_reach(first, goals, t, strict, heap, far, true)
		if not p.runs[-1].end > p.pos + 1.0 or p.steps.size() <= 1:
			_turn(first, t, turn_pen, heap, far)
		else:
			_turn(first, t, turn_pen + 10.0, heap, far)
	_emit(first, first.pos, first.limit, first.time, goals, t, strict, turn_pen, heap, far)
	var n := 0
	while not heap.is_empty() and n < MOST:
		var l: Step = _pop(heap)
		if l.kind == "done":
			steps += n
			return l
		var nose: Array = l.pieces[-1]
		var key := [nose[0], nose[1], int(l.pos - nose[2]), l.pos < l.limit - 0.01, l.front, l.stage, l.goal.get("id", 0) if l.stage else 0]
		var seen: Array = best.get_or_add(key, [])
		var until := INF
		for res in l.held:
			until = minf(until, l.held[res][0])
		if seen.any(func(q): return q[0] <= l.time + l.pen + 0.01 and q[1] >= until):
			continue
		seen.append([l.time + l.pen, until])
		n += 1
		_expand(l, goals, t, strict, turn_pen, heap, far)
	steps += n
	return null


## How long it is at least from the end of each chain, going each way, to a goal.
func _estimate(goals: Array, turn_pen: float) -> Dictionary:
	var s = crew.signals
	var far := {}
	var open := []
	for g in goals:
		for dir in [1, -1]:
			_push(open, [g.pen, Vector2i(g.chain, dir), true])
			far[Vector3i(g.chain, dir, 2)] = minf(g.pen, far.get(Vector3i(g.chain, dir, 2), INF))
	while not open.is_empty():
		var now: Array = _pop_row(open)
		var q: Vector2i = now[1]
		if now[2]:                                        # it is on this one: what leads to it?
			if far.has(Vector3i(q.x, q.y, 1)):
				continue
			far[Vector3i(q.x, q.y, 1)] = now[0]
			for to in game.plan.links[_end(q.x, -q.y)]:
				var c: int = s.chain_of[to.x]
				_push(open, [now[0], Vector2i(c, 1 if s.chains[c].ends[1] == to else -1), false])
			_push(open, [now[0] + TURN + (6.0 if game.plan.links[_end(q.x, -q.y)].is_empty() else turn_pen), Vector2i(q.x, -q.y), false])
		elif not far.has(Vector3i(q.x, q.y, 0)):          # the least there is to do from the far end of it
			far[Vector3i(q.x, q.y, 0)] = now[0]
			_push(open, [now[0] + s.chains[q.x].len / PACE, q, true])
	return far


func _hope(l: Step, far: Dictionary) -> float:
	if l.stage > 0:
		return 0.0
	var p: Array = l.pieces[-1]
	var on: float = far.get(Vector3i(p[0], p[1], 0), 9999.0) + maxf(0.0, p[3] - l.pos) / PACE
	return minf(minf(on, far.get(Vector3i(p[0], -p[1], 0), 9999.0) + 10.0), far.get(Vector3i(p[0], p[1], 2), INF))


func _offer(l: Step, heap: Array, far: Dictionary) -> void:
	l.f = l.time + l.pen + _hope(l, far)
	if l.f < clock + 5000.0:
		_push(heap, [l.f, l])


static func _push(heap: Array, row: Array) -> void:
	heap.append(row)
	var i := heap.size() - 1
	while i > 0:
		var up := (i - 1) >> 1
		if heap[up][0] <= row[0]:
			break
		heap[i] = heap[up]
		i = up
	heap[i] = row


static func _pop_row(heap: Array) -> Array:
	var top: Array = heap[0]
	var row: Array = heap.pop_back()
	var n := heap.size()
	if n == 0:
		return top
	var i := 0
	while true:
		var k := i * 2 + 1
		if k >= n:
			break
		if k + 1 < n and heap[k + 1][0] < heap[k][0]:
			k += 1
		if heap[k][0] >= row[0]:
			break
		heap[i] = heap[k]
		i = k
	heap[i] = row
	return top


static func _pop(heap: Array) -> Step:
	return _pop_row(heap)[1]


## Is it all right for it to have what it holds until its nose gets from `from` to `to`?
func _may(held: Dictionary, from: float, to: float, time: float) -> bool:
	for res in held:
		var h: Array = held[res]
		if time + maxf(0.0, minf(h[1], to) - from) / PACE > h[0]:
			return false
	return true


func _next(l: Step, kind: String, pos: float, time: float) -> Step:
	var n := Step.new()
	n.prev = l
	n.kind = kind
	n.pieces = l.pieces
	n.pos = pos
	n.limit = l.limit
	n.front = l.front
	n.stage = l.stage
	n.goal = l.goal
	n.pen = l.pen
	n.time = time
	n.start = time
	n.at = pos
	for res in l.held:
		if l.held[res][1] > pos:
			n.held[res] = l.held[res]
	return n


## Everywhere that it might stop on the way from one place to another where it has leave to be.
func _emit(l: Step, from: float, to: float, time: float, goals: Array, t, strict: bool, turn_pen: float, heap: Array, far: Dictionary) -> void:
	var s = crew.signals
	var long: float = t.length
	var wall := _wall(l.pieces, from, to, t)
	var stop: float = minf(to, wall)
	if stop < from - 0.5:
		return
	if l.stage == 0:
		for g in goals:
			for p in l.pieces:
				if p[0] != g.chain:
					continue
				var c: float = p[2] + (g.u if p[1] > 0 else p[3] - p[2] - g.u)
				var want: float = c + _off(g, l.front, long)
				if want > to and wall == INF and p[0] == l.pieces[-1][0] and game.plan.links[_end(p[0], p[1])].is_empty() and to > p[3] - 5.0 and want - to <= g.slack and c <= to + 4.0:
					want = to
				if want > from + (20.0 if l.prev == null and g.has("again") else 0.01) and want <= stop + 0.01 and _may(l.held, from, want, time):
					var n := _next(l, "goal", want, time + (want - from) / PACE)
					n.goal = g
					n.pen += g.pen
					_arrive(n, t, strict, heap, far)
	# far enough to set back through the points behind it
	for i in range(1, l.pieces.size()):
		var p: Array = l.pieces[i]
		var end := _end(p[0], -p[1])
		if s.chains[p[0]].zone >= 0 or not s.zone_of.has(end):
			continue
		var clear: float = p[2] + s.stops[end] + long + 0.5
		if clear > from + 0.5 and clear <= stop and _may(l.held, from, clear, time):
			_turn(_next(l, "stop", clear, time + (clear - from) / PACE), t, turn_pen, heap, far)
	if wall < to or not _may(l.held, from, to, time):
		return
	var n := _next(l, "stop", to, time + (to - from) / PACE)
	_offer(n, heap, far)
	if n.stage > 0 and _haven(n, t):
		_finish(n, heap, far)
	if game.plan.links[_end(n.pieces[-1][0], n.pieces[-1][1])].is_empty() and to > n.pieces[-1][3] - 5.0:
		_turn(n, t, 6.0, heap, far)


## How far the nose has to be past the place.
func _off(g: Dictionary, front: bool, long: float) -> float:
	return 0.0 if g.has("lead") else g.off if front else long - g.off


## It is where it was going: from here to somewhere out of the way.
func _arrive(n: Step, t, strict: bool, heap: Array, far: Dictionary) -> void:
	n.stage = 1
	n.time += n.goal.dwell
	for res in n.held:
		if n.held[res][0] < n.time:
			return
	if not strict or n.goal.get("home", false) or _haven(n, t):
		_finish(n, heap, far)
		return
	_offer(n, heap, far)
	_turn(n, t, 12.0, heap, far)


## Perhaps it is there already.
func _reach(l: Step, goals: Array, t, strict: bool, heap: Array, far: Dictionary, _still: bool) -> void:
	for g in goals:
		if g.has("again"):
			continue
		for p in l.pieces:
			if p[0] != g.chain:
				continue
			var c: float = p[2] + (g.u if p[1] > 0 else p[3] - p[2] - g.u)
			var want: float = c + _off(g, l.front, t.length)
			if absf(want - l.pos) < 1.4:
				var n := _next(l, "goal", l.pos, l.time)
				n.goal = g
				n.pen += g.pen
				_arrive(n, t, strict, heap, far)


func _finish(n: Step, heap: Array, _far: Dictionary) -> void:
	for res in n.held:
		if n.held[res][0] < INF:
			return
	var d := _next(n, "done", n.pos, n.time)
	d.limit = n.pos
	_push(heap, [d.time + d.pen, d])


## The other way about from here.
func _turn(l: Step, t, pen: float, heap: Array, far: Dictionary) -> void:
	var long: float = t.length
	var n := _next(l, "turn", l.pos, l.time + TURN)
	n.front = not l.front
	n.pen += pen
	n.pieces = []
	var twice := 2.0 * l.pos - long
	for i in range(l.pieces.size() - 1, -1, -1):
		var p: Array = l.pieces[i]
		if p[2] < l.pos and p[3] > l.pos - long:
			n.pieces.append([p[0], -p[1], twice - p[3], twice - p[2]])
	if n.pieces.is_empty():
		return
	var has := _has(n.pieces, n.pos, long)
	n.held = {}
	for res in has:
		if not l.held.has(res):
			if res < FIRST and l.prev == null:
				continue
			return
		if l.held[res][0] < n.time:
			return
		n.held[res] = [l.held[res][0], has[res]]
	n.claims = n.held.keys()
	n.limit = n.pos
	var q: Array = n.pieces[-1]
	if crew.signals.chains[q[0]].zone < 0:
		var along: float = n.pos - q[2]
		var k := _section(q[0], along if q[1] > 0 else q[3] - q[2] - along)
		n.limit = maxf(n.pos, q[2] + _stop(q[0], k, q[1]))
	if _wall(n.pieces, n.pos, n.limit, t) < n.limit:
		return
	_offer(n, heap, far)


func _expand(l: Step, goals: Array, t, strict: bool, turn_pen: float, heap: Array, far: Dictionary) -> void:
	if l.pos < l.limit - 0.01:
		_emit(l, l.pos, l.limit, l.time, goals, t, strict, turn_pen, heap, far)
		return
	var s = crew.signals
	var long: float = t.length
	var nose: Array = l.pieces[-1]
	var c: int = nose[0]
	var along: float = l.pos - nose[2]
	var ways := []                                       # [pieces added, what it needs, how far it may go then]
	var k := _section(c, along if nose[1] > 0 else nose[3] - nose[2] - along)
	if s.chains[c].zone < 0 and k + nose[1] >= 0 and k + nose[1] < secs[c].size():
		ways.append([[], [secs[c][k + nose[1]][0]], nose[2] + _stop(c, k + nose[1], nose[1])])
	else:
		var end := _end(c, nose[1])
		var z: int = s.zone_of.get(end, s.chains[c].zone)
		for way in _routes(end):
			var more := []
			var gone: float = nose[3]
			for q in way:
				var len_: float = s.chains[q[0]].len
				more.append([q[0], q[1], gone, gone + len_])
				gone += len_
			var b: Array = more[-1]
			var i: int = 0 if b[1] > 0 else secs[b[0]].size() - 1
			ways.append([more, ([z] if z >= 0 and not (l.held.has(z) and l.held[z][1] == INF) else []) + [secs[b[0]][i][0]], b[2] + _stop(b[0], i, b[1])])
	var last := INF
	for res in l.held:
		if l.held[res][1] > l.pos:
			last = minf(last, l.held[res][0])
	for way in ways:
		if way[1].any(func(r): return l.held.has(r)) or way[1].any(func(r): return foreign.has(r) and foreign[r] == null and r < FIRST):
			continue
		var when := l.time
		for gap in 4:
			var fit := _fit(way[1], when, t)
			if fit.is_empty() or fit[0] > last:
				break
			when = fit[0]
			var n := _next(l, "go", l.pos, when)
			n.at = l.pos
			n.claims = way[1]
			n.pieces = l.pieces + way[0]
			while n.pieces.size() > 1 and n.pieces[0][3] < l.pos - long - 60.0:
				n.pieces = n.pieces.slice(1)
			n.limit = way[2]
			var until := INF
			for r in way[1]:
				var u := _until(r, when, t)
				until = minf(until, u)
				n.held[r] = [u, INF]
			var into: Array = n.pieces[-1]                       # where its nose will be when it has left each of them
			var off: float = into[2] + s.stops.get(_end(into[0], -into[1]), 3.0) - 2.0 + long
			for r in n.held:
				if r < FIRST and n.held[r][1] == INF:
					n.held[r] = [n.held[r][0], off]
			for q in secs[into[0]]:
				if n.held.has(q[0]) and q[0] in way[1]:
					n.held[q[0]][1] = into[2] + (q[2] if into[1] > 0 else into[3] - into[2] - q[1]) + long + 1.0
			_emit(n, n.pos, n.limit, when + _dwells(way[0], t), goals, t, strict, turn_pen, heap, far)
			if until == INF:
				break
			when = until + GAP * 2.0


## Platforms that a passenger train will call at on the way.
func _dwells(more: Array, t) -> float:
	var out := 0.0
	if t.cars.any(func(c): return c.spec.has("seats")):
		for q in more:
			if stations.has(q[0]):
				out += DWELL
	return out


var stations := {}             # chains with a platform

# --- what stands in the way -----------------------------------------------------------

## The first thing that nobody is going to move between two places on a path, and how far short of it to stop.
func _wall(pieces: Array, from: float, to: float, t) -> float:
	var out := INF
	for p in pieces:
		if p[3] < from or p[2] > to + 12.0 or not walls.has(p[0]):
			continue
		for w in walls[p[0]]:
			if w[1] == t or w[2] == crew.SNOW and crew.Alpine.ploughs(t, crew._going(t) >= 0.0):
				continue
			var at: float = p[2] + (w[0] if p[1] > 0 else p[3] - p[2] - w[0])
			if at > from - 2.0 and at - 11.0 < to and at - 11.0 < out:
				out = at - 11.0
				hit = w[1]
	return out


func _sands(res: int) -> bool:
	if res < FIRST or game.tide.gates.size() < 2 or not block_of.has(res):
		return false
	var c: int = block_of[res]
	var at := []
	for g in game.tide.gates:
		if crew.signals.chain_of.get(g[0], -1) != c:
			return false
		at.append(_spot(g[0], g[1])[1])
	for q in secs[c]:
		if q[0] == res:
			return q[1] < at.max() and q[2] > at.min()
	return false


## What there is on the track that is not in the plan.
func _look_about() -> void:
	walls.clear()
	foreign.clear()
	var g = game.railway
	for t in g.trains:
		if plans.has(t):
			continue
		var moving: bool = absf(t.speed) > 0.3
		if moving or t.held:
			var go: bool = t.speed >= 0.0
			var pieces := _path(t, go)
			for res in _has(pieces, t.length, t.length):
				foreign[res] = t
			if game.engine() in t.cars and not t.held:
				for z in _has(pieces, t.length, t.length):
					if z < FIRST and order.get(z, []).any(func(e): return e.ok and not e.done):
						passed = z
				_player(t, pieces)
	for e in crew.on:
		for o in crew.on[e]:
			if o[1] != null and (plans.has(o[1]) or absf(o[1].speed) > 0.3) or o[3] == crew.SEA:
				continue
			var at := _spot(e, o[0])
			walls.get_or_add(at[0], []).append([at[1], o[1], o[3]])
			if crew.signals.chains[at[0]].zone >= 0:
				foreign[crew.signals.chains[at[0]].zone] = null


## The player's own train has the road as the points lie, if nobody else has been given it.
func _player(t, pieces: Array) -> void:
	var s = crew.signals
	var nose: Array = pieces[-1]
	if s.chains[nose[0]].zone >= 0:
		return
	var end := _end(nose[0], nose[1])
	if nose[3] - t.length > AHEAD + 20.0 or not s.zone_of.has(end):
		return
	var z: int = s.zone_of[end]
	var at := end
	for n in 8:
		var to: Vector2i = game.plan.onward(at)
		if to.x < 0:
			return
		var c: int = s.chain_of[to.x]
		var dir := 1 if s.chains[c].ends[0] == to else -1
		if s.chains[c].zone < 0:
			var res: int = secs[c][0 if dir > 0 else -1][0]
			if [z, res].all(func(r): return not order.get(r, []).any(func(e): return e.ok and not e.done)):
				foreign[z] = t
				foreign[res] = t
				cleared[end] = t
			else:
				refused = end
			return
		at = _end(c, dir)


var passed := -1               # a junction that the player's train is on, and somebody else has the road over
var refused := Vector2i(-1, -1)     # where the player's train has a signal against it
var havens := {}               # block -> the ways round it: each a list of the blocks it goes through


# --- havens -----------------------------------------------------------------------------

## May it stand here for as long as it likes? Clear of every junction, in one block, and with a way round it that has nobody else standing on it.
func _haven(l: Step, t) -> bool:
	var here := {}
	for res in _has(l.pieces, l.pos, t.length):
		if res < FIRST or avoid.has(res):
			return false
		here[block_of[res]] = true
	if here.size() != 1:
		return false
	return _open_round(here.keys()[0], t)


func _resting(t) -> Dictionary:
	var out := {}
	for res in order:
		if res >= FIRST:
			for e in order[res]:
				if e.t != t and not e.done and e.to == INF and not e.t in through:
					out[block_of[res]] = true
	return out


func _open_round(b: int, t) -> bool:
	var s = crew.signals
	var full := _resting(t)
	if full.has(b):
		return false
	var ends: Array = s.chains[b].ends
	if ends.any(func(e): return game.plan.links[e].is_empty()):       # the end of a line: nobody has to get past
		return true
	for way in _rounds(b):
		if not way.any(func(c): return full.has(c)):
			return true
	return false


## The ways from one end of a block to the other that do not go through it.
func _rounds(b: int) -> Array:
	if havens.has(b):
		return havens[b]
	var s = crew.signals
	var found := []
	var ends: Array = s.chains[b].ends
	var goal: int = s.zone_of.get(ends[1], -1)
	for from in s.zone_of:                                     # start from every way out of the junction at one end
		if s.zone_of[from] != s.zone_of.get(ends[0], -2) or from == ends[0]:
			continue
		var c0: int = s.chain_of[from.x]
		if c0 == b or closed.has(c0) or found.size() >= 6:
			continue
		var open := [[[c0], 1 if s.chains[c0].ends[0] == from else -1, s.chains[c0].len]]
		while not open.is_empty() and found.size() < 6:
			var now: Array = open.pop_front()
			var out := _end(now[0][-1], now[1])
			if s.zone_of.get(out, -3) == goal:
				found.append(now[0])
				continue
			if now[0].size() >= 5 or now[2] > 1100.0:
				continue
			for way in _routes(out):
				var q: Array = way[-1]
				if q[0] != b and not q[0] in now[0]:
					open.append([now[0] + [q[0]], q[1], now[2] + s.chains[q[0]].len])
	havens[b] = found
	return found


# --- giving out paths --------------------------------------------------------------------

## Look for a path and, if there is one, give it. `wait` is how long it will be before the train can set off.
func give(t, goals: Array, strict := true, turn_pen := 40.0, wait := 0.0) -> bool:
	if goals.is_empty() or not plans.has(t):
		return false
	var p: Plan = plans[t]
	var was := _cut(t)
	if not _project().is_empty():
		_put_back(t, was)
		return false
	var l := _search(t, goals, strict, turn_pen, wait)
	if l == null:
		_put_back(t, was)
		_project()
		return false
	_take(p, l)
	if not _project().is_empty():                      # rule 1: it has to work for everybody, or it is not given
		game.set_meta("dispatch_refused", game.get_meta("dispatch_refused", 0) + 1)
		_put_back(t, was)
		_project()
		return false
	p.pen = l.pen
	return true


## Kept waiting: is there a better way, for everybody taken together?
func better(t, goals: Array, strict: bool, turn_pen: float) -> bool:
	var p: Plan = plans[t]
	if goals.is_empty() or p.gate.is_empty() or p.gate.done:
		return false
	_project()
	var cost := _cost() + p.pen
	var was := _cut(t)
	if _project().is_empty():
		var l := _search(t, goals, strict, turn_pen)
		if l != null:
			_take(p, l)
			if _project().is_empty() and _cost() + l.pen < cost - 6.0:
				p.pen = l.pen
				return true
	_put_back(t, was)
	_project()
	return false


func _cost() -> float:
	var out := 0.0
	for t in plans:
		if not plans[t].gate.is_empty() and not plans[t].gate.done:
			out += plans[t].arrive - clock
	return out


## Write a path into the plan.
func _take(p: Plan, l: Step) -> void:
	var all := []
	var at := l
	while at.prev != null:
		all.push_front(at)
		at = at.prev
	var run: int = p.runs.size() - 1
	for n in all:
		match n.kind:
			"go":
				var claims := []
				for res in n.claims:
					var e := _entry(p.t, res, run, n.held[res][1], false)
					e.from = n.start
					claims.append(e)
				for e in claims:
					_add(e)
				p.steps.append({"run": run, "at": n.at, "limit": n.limit, "claims": claims, "ok": false, "turn": false})
				for q in n.pieces:
					if not p.runs[run].pieces.any(func(o): return o[0] == q[0] and absf(o[2] - q[2]) < 0.5):
						p.runs[run].pieces = p.runs[run].pieces + [q]
				for st in p.steps:                               # where it leaves a junction that it stood on the edge of
					for e in st.claims:
						if e.run == run and e.rel == INF and n.held.has(e.res):
							e.rel = n.held[e.res][1]
			"turn":
				p.runs[run].end = n.pos
				run += 1
				p.runs.append({"front": n.front, "pieces": n.pieces, "end": n.pos})
				var claims := []
				for res in n.claims:
					var e := _entry(p.t, res, run, n.held[res][1], false)
					e.from = n.start
					claims.append(e)
				for e in claims:                                 # straight after what it has there already
					var line: Array = order.get_or_add(e.res, [])
					var k := line.size()
					while k > 0 and line[k - 1].t != p.t:
						k -= 1
					line.insert(k, e)
				p.steps.append({"run": run, "at": n.pos, "limit": n.limit, "claims": claims, "ok": false, "turn": true})
			"goal":
				p.gate = {"run": run, "pos": n.pos, "dwell": n.goal.dwell, "goal": n.goal, "done": false}
			"done":
				p.runs[run].end = n.pos


## Somebody who has nowhere to go is standing in the way of this one: have them move over, so long as there is somewhere for them.
func make_way(t, goals: Array, can: Callable, turn_pen: float) -> bool:
	var idle := []
	for o in plans:
		if o != t and can.call(o):
			idle.append(o)
	if idle.is_empty():
		return false
	var was := _cut(t)
	_project()
	through = idle
	var l := _search(t, goals, false, turn_pen)
	through = []
	busy.clear()
	var wanted := {}
	while l != null and l.prev != null:
		for res in l.claims:
			wanted[res] = true
		l = l.prev
	_put_back(t, was)
	_project()
	var moved := false
	for o in idle:
		if not order.keys().any(func(res): return wanted.has(res) and order[res].any(func(e): return e.t == o and not e.done)):
			continue
		avoid = wanted
		moved = give(o, aside(o), true, 20.0) or moved
		avoid = {}
	return moved


## Could it get there if there were nobody else about? Or if it were as short as could be?
func could(t, goals: Array, short: bool) -> bool:
	var was := _cut(t)
	through = plans.keys()
	var any := goals
	if short:
		any = goals.map(func(g): return g.merged({"slack": 500.0}, true))
	var l := _search(t, any, false, 25.0)
	through = []
	busy.clear()
	_put_back(t, was)
	_project()
	return l != null


## Anywhere at all that is out of the way.
func aside(t) -> Array:
	var out := []
	for c in secs:
		if crew.signals.chains[c].zone >= 0 or closed.has(c) or secs[c].any(func(q): return avoid.has(q[0])):
			continue
		if crew.signals.chains[c].len > t.length + 20.0:
			out.append(goal_at(c, crew.signals.chains[c].len / 2.0, t.length / 2.0, {"id": -c - 1, "kind": "aside"}))
	return out


func goal_at(c: int, u: float, off: float, more := {}) -> Dictionary:
	var g := {"id": 0, "chain": c, "u": u, "off": off, "pen": 0.0, "dwell": 0.0, "slack": 0.0}
	g.merge(more, true)
	return g


func goal_on(edge: int, x: float, off: float, more := {}) -> Dictionary:
	var at := _spot(edge, x)
	return goal_at(at[0], at[1], off, more)


# --- every moment --------------------------------------------------------------------------

func run(delta: float, driven: Array) -> void:
	clock += delta
	refused = Vector2i(-1, -1)
	passed = -1
	for t in plans.keys():
		if not t in driven:
			_drop(t)
			plans.erase(t)
	for t in driven:
		if not plans.has(t):
			_stand(t, crew._going(t) >= 0.0)
	cleared.clear()
	for t in driven:
		_follow(t)
	_look_about()
	var late := _project()
	if not late.is_empty():                                  # something has happened that was not in the plan: those it touches are given new paths
		for t in late:
			_cut(t)
		for t in _project():
			_stand(t, plans[t].runs[plans[t].r].front)
	for t in driven:
		_leave(t)


## Where it has got to on its path, and what it has left behind.
func _follow(t) -> void:
	var p: Plan = plans[t]
	var run: Dictionary = p.runs[p.r]
	var nose: Array = t.end_at(run.front)
	var at := _spot(nose[0], nose[1])
	var dir: int = nose[2] * orient[nose[0]]
	var found := INF
	for q in run.pieces:
		if q[0] == at[0] and q[1] == dir:
			var d: float = q[2] + (at[1] if dir > 0 else q[3] - q[2] - at[1])
			if absf(d - p.pos) < absf(found - p.pos):
				found = d
	var most := p.pos
	for s in p.steps:
		if s.ok and s.run == p.r:
			most = maxf(most if most != p.pos else s.limit, s.limit)
	if absf(found - p.pos) > 40.0 or absf(t.length - p.long) > 0.1 or found > most + 3.0:                           # it has been moved, or made up differently
		_stand(t, run.front)
		return
	p.pos = found
	if arrived(t):
		p.gate.left = maxf(3.0, p.gate.get("left", p.gate.dwell) - 0.1)
	for s in p.steps:
		if s.ok:
			for e in s.claims:
				if not e.done and (e.run < p.r or e.rel <= p.pos):
					e.done = true
					order[e.res].erase(e)
	while p.steps.size() > 1 and p.steps[0].ok and p.steps[0].claims.all(func(e): return e.done) and p.steps[1].ok and p.steps[1].run == p.r and p.steps[0].limit <= p.pos:
		p.steps.pop_front()


## Leave to go on, if it is its turn.
func _leave(t) -> void:
	var p: Plan = plans[t]
	p.by = null
	p.why = ""
	for s in p.steps:
		if s.ok:
			_show(p, s)
			continue
		if s.run != p.r or s.at - p.pos > AHEAD + absf(t.speed) * 3.0 or not p.gate.is_empty() and not p.gate.done and p.gate.run == p.r and p.gate.pos <= s.at + 0.01:
			return
		for e in s.claims:
			var before = _before(e)
			if before != null:
				p.by = before.t
				p.why = "signal"
				return
			if foreign.has(e.res) and foreign[e.res] != t:
				if foreign[e.res] != null or e.res < FIRST:
					p.by = foreign[e.res]
					p.why = "signal"
					return
			if game.tide.shut and _sands(e.res) and not game.tide.astride(t):
				p.why = "tide"
				return
		for q in _points(p, s):
			if game.plan.points.get(q[0], 0) != q[1] and not game.set_points(q[0], q[1], t):
				p.why = "points"
				return
		s.ok = true
		for e in s.claims:
			e.ok = true
		_show(p, s)


## The points on one step of a path, and how they have to lie: [[end, which way]].
func _points(p: Plan, s: Dictionary) -> Array:
	var out := []
	var pieces: Array = p.runs[s.run].pieces
	for i in pieces.size() - 1:
		if pieces[i][3] < s.at - 0.5 or pieces[i][3] > s.limit:
			continue
		var end := _end(pieces[i][0], pieces[i][1])
		var to := _end(pieces[i + 1][0], -pieces[i + 1][1])
		if game.plan.links[end].size() > 1:
			out.append([end, game.plan.links[end].find(to)])
	return out


func _show(p: Plan, s: Dictionary) -> void:
	if s.turn or s.run != p.r or p.pos > s.at + 2.0:
		return
	for q in p.runs[s.run].pieces:
		if s.at > q[2] - 0.5 and s.at < q[3]:
			cleared[_end(q[0], q[1])] = p.t


# --- what the crews ask ----------------------------------------------------------------------

## How far it may go: [distance, why no further, who is in the way].
func authority(t) -> Array:
	var p: Plan = plans[t]
	var limit: float = p.pos
	for s in p.steps:
		if s.ok and s.run == p.r:
			limit = maxf(limit, s.limit)
	var end: float = p.runs[p.r].end
	if not p.gate.is_empty() and not p.gate.done and p.gate.run == p.r:
		end = minf(end, p.gate.pos)
	if end <= limit + 0.01:
		return [end - p.pos, "leg", null]
	return [limit - p.pos, p.why if p.why != "" else "signal", p.by]


## The way it has leave to go, as the crews see one.
func way(t) -> Dictionary:
	var p: Plan = plans[t]
	var out := {"hops": [], "dead": INF, "picks": [], "merges": []}
	var to: float = p.pos + authority(t)[0] + 14.0
	for q in p.runs[p.r].pieces:
		if q[3] <= p.pos or q[2] >= to:
			continue
		var edges: Array = crew.signals.chains[q[0]].edges.duplicate()
		if q[1] < 0:
			edges.reverse()
		for e in edges:
			var l: float = game.plan.edges[e].len
			var a: float = q[2] + (base[e] if q[1] > 0 else q[3] - q[2] - base[e] - l)
			if a + l <= p.pos or a >= to:
				continue
			var d: int = q[1] * orient[e]
			var x: float = maxf(0.0, p.pos - a)
			out.hops.append([e, x if d > 0 else l - x, d, maxf(0.0, a - p.pos)])
	return out


## Is it where it was going?
func arrived(t) -> bool:
	var p: Plan = plans[t]
	return not p.gate.is_empty() and not p.gate.done and p.gate.run == p.r and absf(t.speed) < 0.05 and p.gate.pos - p.pos < 1.5


## Has it come to where it turns round?
func at_turn(t) -> bool:
	var p: Plan = plans[t]
	return p.r < p.runs.size() - 1 and absf(t.speed) < 0.05 and p.runs[p.r].end - p.pos < 1.5 and (p.gate.is_empty() or p.gate.done or p.gate.run > p.r)


func turn(t) -> void:
	var p: Plan = plans[t]
	p.pos = 2.0 * p.runs[p.r].end - p.pos
	p.r += 1
	for s in p.steps:
		if s.run == p.r and s.turn:
			s.ok = true
			for e in s.claims:
				e.ok = true
	turned[t] = [clock, t.end_at(true)[0]]
	_follow(t)


## Is somebody standing on this block, or going to run through it?
func used(c: int) -> bool:
	return secs.get(c, []).any(func(q): return foreign.has(q[0]) or order.get(q[0], []).any(func(e): return not e.done))


## Has anybody other than `by` been given the road over this junction?
func locked(z: int, by) -> bool:
	return order.get(z, []).any(func(e): return e.ok and not e.done and e.t != by)
