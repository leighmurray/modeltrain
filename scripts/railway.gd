extends Node3D
## Runs every train on the layout and decides what happens when they meet: buffers touch and
## couple, clash and rebound, or the vehicles leave the rails and become loose solid bodies.

const TrackPlan = preload("res://scripts/track.gd")
const Train = preload("res://scripts/train.gd")
const Vehicle = preload("res://scripts/vehicle.gd")

# Closing speeds in cm/s. Multiply by 3.1 for km/h to scale.
const COUPLE_BELOW := 5.0
const CRASH_ABOVE := 10.0
const STOPS_HOLD := 8.0      # what the buffer stops will take
const FOUL := 3.1            # vehicles on converging tracks touch inside this

signal said(text: String)
signal clash(at: Vector3, force: float)      # buffers meeting
signal crash(at: Vector3, force: float)      # something has come off
signal knock(at: Vector3, force: float)      # wreckage hitting something

var plan: TrackPlan
var trains: Array = []
var vehicles: Array = []
var links: Array = []        # couplings still holding between wrecked vehicles
var wrecks: Array = []       # [[vehicle, face], ...] for each train as it was before it crashed
var derailing := true
var game                     # for the buffer stops and to know what is out of sight
var recent := {}             # vehicle -> time of its last knock


## Couple some vehicles together on the track.
func put(cars: Array, edge: int, dir: int, front_at: float):
	for c in cars:
		if not c in vehicles:
			vehicles.append(c)
	var t := Train.new(plan, cars, edge, dir, front_at)
	trains.append(t)
	return t


## Cut an edge of the plan in two, keeping every train where it stands.
func split_edge(edge: int, dist: float) -> int:
	var id := plan.split(edge, dist)
	for t in trains:
		var run := []
		for g in t.segs:
			if g[0] != edge:
				run.append(g)
			elif g[1] > 0:
				run.append_array([[edge, 1], [id, 1]])
			else:
				run.append_array([[id, -1], [edge, -1]])
		t.segs = run
		t.settle()
	return id


func to_dict() -> Dictionary:
	var rows := vehicles.map(func(v): return {"kind": v.kind, "id": v.id, "number": v.number, "colour": v.colour, "face": v.face, "load": v.load.duplicate(),
		"riders": v.riders.duplicate(), "crew": v.crew, "reverser": v.reverser, "pressure": v.pressure, "water": v.water, "duty": v.duty, "home": v.home, "called": v.called})
	return {"vehicles": rows, "trains": trains.map(func(t): return {"cars": t.cars.map(func(c): return vehicles.find(c)), "segs": t.segs.duplicate(true), "offset": t.offset})}


func is_wrecked() -> bool:
	return not wrecks.is_empty()


func step(delta: float) -> void:
	for v in vehicles:
		if v.is_engine:
			v.boil(delta)
			v.footing = game.upkeep.grip(v)
		v.ride(delta)
		if v.lift < 1.0:
			v.lift_wait -= delta
			if v.lift_wait <= 0.0:
				v.lift = minf(1.0, v.lift + delta / v.lift_time)
	for t in trains.duplicate():
		if not t in trains:
			continue
		if t.held:
			t.held = t.cars.any(func(c): return c.lift < 1.0)
			t.waited += delta
			if t.waited > 50.0:              # nothing takes so long: whatever has gone wrong, it is let go
				for c in t.cars:
					c.lift = 1.0
				t.held = false
			if not t.held:
				t.waited = 0.0
			continue
		if game.tables.turning(t.segs[0][0]):
			t.speed = 0.0
			_shut_off(t)
			continue
		t.pull_away(delta)
		if t.speed != 0.0:
			_move(t, delta)
	_check_links()


func _move(t, delta: float) -> void:
	var front: bool = t.speed > 0.0
	var way := 1.0 if front else -1.0
	var travel := absf(t.speed) * delta
	if derailing and _too_fast(t, front):
		return
	if _hit_wreckage(t, front):
		return
	var ends_on := []
	for o in trains:
		if o == t or o.held:
			continue
		var hit := _gap(t, front, o)
		if hit.is_empty():
			continue
		ends_on.append(o)
		if hit[0] <= travel:
			var vo: float = o.speed * (1.0 if hit[1] else -1.0)   # positive when it is coming at us
			var closing := absf(t.speed) + vo
			if closing <= 0.0:
				continue
			if hit[0] > 0.0:
				t.advance(way * hit[0])
			_meet(t, front, o, hit[1], closing)
			return
	var lead: float = 0.0 if front else t.length
	var before: Vector3 = t.place(lead)
	var was := [t.segs.duplicate(), t.offset]
	var on_rails: bool = t.advance(way * travel)
	if not on_rails:
		_end_of_line(t, front)
		return
	var after: Vector3 = t.place(lead)
	for o in trains:
		if o == t or o in ends_on:
			continue
		if after.distance_to(o.place(o.length * 0.5)) > o.length * 0.5 + FOUL + 1.0:
			continue                              # no part of it can be near enough to matter
		var near: PackedVector3Array = o.spots()
		for i in near.size():
			var d := after.distance_to(near[i])
			if d < FOUL and d < before.distance_to(near[i]):
				t.segs = was[0]
				t.offset = was[1]
				_sideswipe(t, front, o, int(o.length * i / maxf(near.size() - 1, 1)))
				return


## How far along the rails from this end of t to an end of o that faces it: [distance, which end].
func _gap(t, front: bool, o) -> Array:
	const REACH := 4.0
	var e: Array = t.end_at(front)
	var edge: int = e[0]
	var x: float = e[1]
	var out: int = e[2]
	var gone := 0.0
	var ends := [o.end_at(true), o.end_at(false)]
	for hop in 3:
		for k in 2:
			var b: Array = ends[k]
			if b[0] == edge and b[2] == -out:
				var d: float = gone + (b[1] - x) * out
				if d > -0.7 and d < REACH:
					return [d, k == 0]
		gone += plan.edges[edge].len - x if out > 0 else x
		if gone > REACH:
			break
		var to := plan.onward(Vector2i(edge, 1 if out > 0 else 0))
		if to.x < 0:
			break
		edge = to.x
		out = 1 if to.y == 0 else -1
		x = 0.0 if to.y == 0 else plan.edges[edge].len
	return []


func _spot(t, d: float) -> Vector3:
	return t.place(d) + Vector3.UP * (plan.rail_top + 1.3)


func _meet(t, front: bool, o, its_front: bool, closing: float) -> void:
	var at := _spot(t, 0.0 if front else t.length)
	var way := 1.0 if front else -1.0
	var its_way := -1.0 if its_front else 1.0      # our direction of travel, in its terms
	var mt: float = t.mass()
	var mo: float = o.mass()
	if derailing and closing >= CRASH_ABOVE:
		var share := clampf(mo / (mt + mo), 0.25, 0.75)
		_derail(t, front, closing * share)
		_derail(o, its_front, closing * (1.0 - share))
		_burst(at, closing)
		return
	clash.emit(at, closing)
	t.jolt(front, -way * closing * 0.85)
	o.jolt(its_front, its_way * closing * 0.85)
	var ut := absf(t.speed)
	var uo: float = o.speed * its_way
	var common := (mt * ut + mo * uo) / (mt + mo)
	if closing < COUPLE_BELOW:
		t.join(o, front, its_front)
		trains.erase(o)
		t.speed = common * way
		said.emit("Coupled up")
		return
	const BOUNCE := 0.35
	t.speed = way * (common - BOUNCE * closing * mo / (mt + mo))
	o.speed = its_way * (common + BOUNCE * closing * mt / (mt + mo))
	said.emit("Rough shunt! Come up slower than %d km/h to couple" % roundi(COUPLE_BELOW * 3.13))


func _sideswipe(t, front: bool, o, along: int) -> void:
	var at := _spot(t, 0.0 if front else t.length)
	var hard := absf(t.speed)
	if not derailing or hard < CRASH_ABOVE * 0.6:
		clash.emit(at, hard)
		t.speed = 0.0
		_shut_off(t)
		said.emit("Foul of a train on the next track")
		return
	var i := 0
	while i < o.cars.size() - 1 and o.origins[i] + o.cars[i].behind() < along:
		i += 1
	_derail(t, front, hard * 0.7)
	_derail_some(o, i, i, hard * 0.5, 1.0)
	_burst(at, hard)


func _end_of_line(t, front: bool) -> void:
	var hard := absf(t.speed)
	var at := _spot(t, 0.0 if front else t.length)
	_shut_off(t)
	if derailing and hard > STOPS_HOLD:
		var e: Array = t.end_at(front)
		var stop: Array = game.works.stops.get(Vector2i(e[0], 1 if e[2] > 0 else 0), [])
		if not stop.is_empty():
			stop[0].freeze = false
			var d: Vector2 = t.heading(0.0 if front else t.length) * (1.0 if front else -1.0)
			stop[0].linear_velocity = Vector3(d.x, 0.35, d.y) * hard
			stop[0].angular_velocity = Vector3(0, randf_range(-1, 1), -hard * 0.2)
		_derail(t, front, hard)
		_burst(at, hard)
		said.emit("Off the end of the track!")
		return
	clash.emit(at, hard)
	t.jolt(front, (-1.0 if front else 1.0) * hard)
	t.speed *= -0.18
	if hard > 1.0:
		var e: Array = t.end_at(front)
		said.emit("Buffer stops" if game.works.stops.has(Vector2i(e[0], 1 if e[2] > 0 else 0)) else "The turntable is not set for this track")


func _shut_off(t) -> void:
	for e in t.engines():
		e.regulator = 0.0


func _too_fast(t, front: bool) -> bool:
	var lead: float = minf(6.0, t.length * 0.5) if front else maxf(t.length - 6.0, t.length * 0.5)
	var limit: float = Train.DERAIL_K * sqrt(t.radius(lead))
	if absf(t.speed) < limit:
		return false
	said.emit("Too fast for the curve!")
	var at := _spot(t, lead)
	_derail(t, front, absf(t.speed) * 0.75, 0.25)
	_burst(at, absf(t.speed) * 0.6)
	return true


# --- off the rails ---------------------------------------------------------

func _derail(t, from_front: bool, force: float, kick := 1.0) -> void:
	var n := clampi(roundi((force - 4.0) / 4.0) + 1, 1, t.cars.size())
	if from_front:
		_derail_some(t, 0, n - 1, force, kick)
	else:
		_derail_some(t, t.cars.size() - n, t.cars.size() - 1, force, kick)


## Vehicles a..b leave the rails. Whatever is left at either end stays on them, its brake
## pipe parted and its brakes hard on.
func _derail_some(t, a: int, b: int, force: float, kick: float) -> void:
	_remember(t)
	_shut_off(t)
	trains.erase(t)
	var moving := []
	for i in range(a, b + 1):
		var d: Vector2 = t.heading(t.origins[i])
		moving.append([t.cars[i], Vector3(d.x, 0, d.y) * t.speed])
	if b < t.cars.size() - 1:
		var rear = t.cut(b)
		rear.vacuum = 0.0
		trains.append(rear)
	if a > 0:
		t.cut(a - 1)
		t.vacuum = 0.0
		trains.append(t)
	var side := 1.0 if randf() < 0.5 else -1.0
	var last = null
	for k in moving.size():
		var v = moving[k][0]
		var along: Vector3 = moving[k][1]
		v.train = null
		v.lift = 1.0
		v.shift = 0.0
		v.jolts.clear()
		var body: RigidBody3D = v.body
		body.freeze = false
		body.sleeping = false
		var hurt := force * kick * pow(0.75, minf(k, moving.size() - 1 - k))
		var across := body.global_basis.z * side
		body.linear_velocity = along + across * hurt * 0.26 + Vector3.UP * hurt * 0.15
		body.angular_velocity = Vector3.UP * side * hurt * 0.075 + body.global_basis.x * side * hurt * 0.10
		side = -side
		if last and not (force > 15.0 and k == 1):
			_link(last, v)
		last = v


func _link(a, b) -> void:
	var ga: Vector3 = a.body.global_position
	var gb: Vector3 = b.body.global_position
	var at := (ga + gb) / 2.0 + Vector3.UP * 1.2
	var j := PinJoint3D.new()
	add_child(j)
	j.global_position = at
	j.node_a = j.get_path_to(a.body)
	j.node_b = j.get_path_to(b.body)
	links.append([j, a.body, a.body.to_local(at), b.body, b.body.to_local(at)])


func _check_links() -> void:
	for l in links.duplicate():
		var gap: float = l[1].to_global(l[2]).distance_to(l[3].to_global(l[4]))
		var bend: float = absf(l[1].global_basis.x.dot(l[3].global_basis.x))
		if gap > 0.45 or bend < 0.35:
			l[0].queue_free()
			links.erase(l)
			knock.emit(l[1].to_global(l[2]), 9.0)


## Note how a train was made up, so that it can be put back together.
func _remember(t) -> void:
	for w in wrecks:
		if w.any(func(row): return row[0] in t.cars):
			for c in t.cars:
				if not w.any(func(row): return row[0] == c):
					w.append([c, c.face])
			return
	wrecks.append(t.cars.map(func(c): return [c, c.face]))


## It has been put away: it is nobody's wreck any more.
func forget(v) -> void:
	for l in links.duplicate():
		if v.body in [l[1], l[3]]:
			l[0].queue_free()
			links.erase(l)
	wrecks = wrecks.map(func(w): return w.filter(func(row): return row[0] != v)).filter(func(w): return w.any(func(row): return row[0].wrecked))
	recent.erase(v)


func _burst(at: Vector3, force: float) -> void:
	crash.emit(at, force)


## Does the leading end of t run into something lying on the track?
func _hit_wreckage(t, front: bool) -> bool:
	if wrecks.is_empty():
		return false
	var lead: float = 0.0 if front else t.length
	var way := 1.0 if front else -1.0
	var h: Vector2 = t.heading(lead) * way
	var dir := Vector3(h.x, 0, h.y)
	var nose := _spot(t, lead) + dir * 0.15
	for v in vehicles:
		if not v.wrecked:
			continue
		for w in [-1.2, 0.0, 1.2]:
			var p: Vector3 = v.body.to_local(nose + dir.cross(Vector3.UP) * w)
			if absf(p.x) > v.spec.half + 0.2 or absf(p.z) > 1.55 or p.y < -0.3 or p.y > 4.6:
				continue
			var drift: float = v.body.linear_velocity.dot(dir)
			var closing := absf(t.speed) - drift
			if closing <= 0.0:
				return false
			if derailing and closing > CRASH_ABOVE * 0.75:
				v.body.apply_central_impulse(dir * closing * 0.5 * minf(v.weight(), t.mass()))
				_derail(t, front, closing * 0.7)
				_burst(nose, closing)
			else:
				if closing > 1.5:
					clash.emit(nose, closing)
					t.jolt(front, -way * closing)
				t.speed = way * clampf(drift, 0.0, absf(t.speed))
				if t.speed == 0.0 and not t.engines().is_empty():
					_shut_off(t)
					said.emit("Wreckage on the line")
			return true
	return false


## Called by every vehicle's body when it touches something.
func touched(v, other: Node) -> void:
	if not v.wrecked:
		return
	var o = other.get_meta("vehicle") if other.has_meta("vehicle") else null
	var them: Vector3 = Vector3.ZERO
	if o and o.train:
		var h: Vector2 = o.train.heading(o.train.origins[o.train.cars.find(o)]) * o.train.speed
		them = Vector3(h.x, 0, h.y)
	elif other is RigidBody3D:
		them = other.linear_velocity
	var hard: float = (v.body.linear_velocity - them).length()
	var now := Time.get_ticks_msec()
	if hard > 1.2 and now - recent.get(v, 0) > 90:
		recent[v] = now
		knock.emit(v.body.global_position, hard)
	# Wreckage thrown against a passing train brings that down too.
	if derailing and o and o.train and not o.train.held and hard > CRASH_ABOVE * 0.8:
		_struck.call_deferred(o, hard)


func _struck(v, hard: float) -> void:
	if v.train and v.train in trains:
		var i: int = v.train.cars.find(v)
		_derail_some(v.train, i, i, hard * 0.6, 1.0)


# --- putting it back -------------------------------------------------------

## Lift every wrecked vehicle and set its train down again on the nearest clear track.
## Given a `pace`, the crane does it: one at a time, each taking that many seconds. Returns what is lifted.
func rerail(pace := 0.0) -> Array:
	var moved := []
	for l in links:
		l[0].queue_free()
	links.clear()
	for s in game.works.stops.values():
		s[0].freeze = true
		s[0].global_transform = s[1]
	var done := {}                       # a train can be in two wrecks at once, but is only to be put back for one of them
	for w in wrecks:
		var rows: Array = w.filter(func(row): return not done.has(row[0]))
		var mine: Array = rows.map(func(row): return row[0])
		for t in trains.duplicate():   # pieces of it that stayed on the rails
			if t.cars.all(func(c): return c in mine):
				trains.erase(t)
				for c in t.cars:
					c.train = null
		var back: Array = rows.filter(func(row): return row[0].wrecked or row[0].train == null)
		if back.is_empty():
			continue
		for row in back:
			row[0].face = row[1]
		for c in _set_down(back.map(func(row): return row[0]), moved, pace):
			done[c] = true
	if pace > 0.0:                       # a big pile goes quicker: one is going up while the last is still coming down
		for i in moved.size():
			moved[i].lift_wait = i * minf(pace + 0.8, 24.0 / moved.size())
			if moved[i].is_engine:           # a crew sees it home, whoever had been driving
				moved[i].crew = true
		if game.crew_button:
			game._name_plates()
	# what is back on the rails is nobody's wreck any more, or it would be picked up again every time the crane looks round
	wrecks = wrecks.map(func(w): return w.filter(func(row): return row[0].wrecked)).filter(func(w): return not w.is_empty())
	return moved


## Put these back on the track as one train, or in shorter ones if there is no clear length for them all. Gives what there was room for.
func _set_down(cars: Array, moved: Array, pace: float) -> Array:
	var centre := Vector3.ZERO
	for c in cars:
		centre += c.body.global_position / cars.size()
	var t = find_room(cars, Vector2(centre.x, centre.z))
	if t == null:
		if cars.size() == 1:
			said.emit("There is no room on the track for that train")
			return []
		var half := ceili(cars.size() / 2.0)
		return _set_down(cars.slice(0, half), moved, pace) + _set_down(cars.slice(half), moved, pace)
	t.held = true
	t.vacuum = 21.0
	trains.append(t)
	for i in cars.size():
		var c = cars[i]
		c.lift_from = c.body.global_transform
		c.body.freeze = true
		c.lift = 0.0
		c.lift_time = pace if pace > 0.0 else 1.5
		c.lift_wait = 0.14 * i
		moved.append(c)
		c.regulator = 0.0
		c.brake = 0.0
		c.reverser = 1.0
		c.pressure = maxf(c.pressure, 175.0)
	return cars



## A quiet road to make a train up on: a siding with nobody in it or on the way to it, as little used as can be, and long enough for
## more to be added behind. The front stands by the way out. Null if there is none.
func find_siding(cars: Array, near: Vector2, more := 30.0):
	var g = game.crew.signals
	g.measure()                  # the track may have changed since it last looked
	var probe = Train.new(plan, cars, plan.alive()[0], 1, 0.0, false)
	var best = null
	var least := INF
	for c in g.chains.size():
		var ch: Dictionary = g.chains[c]
		var shut: Array = ch.ends.filter(func(e): return plan.onward(e).x < 0)
		if ch.zone >= 0 or shut.size() != 1 or ch.len < probe.length + more + 8.0 or ch.edges.any(func(e): return plan.edges[e].has("bridge")):
			continue
		if trains.any(func(t): return t.segs.any(func(s): return s[0] in ch.edges)) or not g._users(c, null).is_empty():
			continue
		var out: Vector2i = ch.ends[0] if ch.ends[1] == shut[0] else ch.ends[1]
		var cost := 0.3 * plan.end_pos(out).distance_to(near) - minf(ch.len, 160.0)
		var busy := {}
		for e in ch.edges:
			for d in range(0, int(plan.edges[e].len), 6):
				var p: Vector2 = plan.at(e, d)
				if game.hidden(p):
					busy["dark"] = 200.0
				for role in ["station", "goods"]:
					for i in game.jobs.places(role):
						var q: Vector2 = game.scenery.local(i, p)
						if absf(q.x) < game.scenery.KINDS[i.kind].reach + 3.0 and q.y > 0.0 and q.y < game.scenery.KINDS[i.kind].get("snap", 2.2) + 2.5:
							busy[i.id] = 260.0 if role == "station" else 90.0
		cost += busy.values().reduce(func(a, b): return a + b, 0.0)
		if cost < least:
			least = cost
			best = out
	if best == null:
		return null
	return Train.new(plan, cars, best.x, 1 if best.y == 1 else -1, plan.edges[best.x].len - 6.0)


## Couple more on to a train that is standing still, behind it or in front. False if there is no clear track for them there.
func add(t, more: Array, front := false) -> bool:
	var was: Array = t.cars
	var segs: Array = t.segs.map(func(s): return s.duplicate())
	var off: float = t.offset
	var old: float = t.length
	t.cars = more + was if front else was + more
	t._measure()
	if not front:
		t.offset -= t.length - old
	var ok: bool = t.settle() and not t.segs.any(func(s): return plan.edges[s[0]].has("bridge"))
	if ok:
		var mine: PackedVector3Array = t.spots()
		var others := PackedVector3Array()
		for o in trains:
			if o != t:
				others.append_array(o.spots())
		ok = not _fouls(mine, others)
	if not ok:
		t.cars = was
		t.segs = segs
		t.offset = off
		t._measure()
		for v in more:
			v.train = null
	return ok


## Whether a train standing at these points would be in the way of others: 7 cm are wanted end to end, but one standing on the
## next road along is not in the way.
func _fouls(mine: PackedVector3Array, others: PackedVector3Array) -> bool:
	for k in mine.size():
		var p := mine[k]
		var along := mine[mini(k + 1, mine.size() - 1)] - mine[maxi(k - 1, 0)]
		var h := Vector2(along.x, along.z).normalized()
		for q in others:
			if p.distance_squared_to(q) < 49.0 and absf(h.cross(Vector2(q.x - p.x, q.z - p.z))) < 4.2:
				return true
	return false


## Take one out of a train that is standing still; what was behind it closes up.
func take_out(v) -> void:
	var t = v.train
	var old: float = t.length
	t.cars = t.cars.filter(func(c): return c != v)
	t._measure()
	t.offset += old - t.length
	t.settle()
	v.train = null


## Somewhere clear for these vehicles to stand, near a place; null if there is none.
func find_room(cars: Array, near: Vector2, more := 0.0):
	var best = null
	var best_cost := INF
	var taken := PackedVector3Array()
	for t in trains:
		taken.append_array(t.spots())
	for edge in plan.alive():
		if plan.edges[edge].has("bridge"):
			continue
		var l: float = plan.edges[edge].len
		var probe = Train.new(plan, cars, edge, 1, l, false)
		var need: float = probe.length
		var at := need + 2.0 + more
		while at < l - 2.0:
			probe.segs = [[edge, 1]]
			probe.offset = at - need
			var cost := INF
			var pts: PackedVector3Array = probe.spots()
			for x in range(5, int(more), 5):        # and clear behind it, for what is to come
				pts.append(probe.place(need + x))
			if not _fouls(pts, taken):
				var mid: Vector3 = probe.place(need / 2.0)
				cost = Vector2(mid.x, mid.z).distance_to(near) + 300.0 * absf(probe.slope())
				if [pts[0], pts[-1], mid].any(func(q): return game.hidden(Vector2(q.x, q.z))):
					cost += 400.0      # not where nobody can see it
			if cost < best_cost:
				best_cost = cost
				best = [edge, at]
			at += 7.0
	if best == null:
		return null
	return Train.new(plan, cars, best[0], 1, best[1])

