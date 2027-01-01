extends RefCounted
## Vehicles coupled together on a run of track. cars[0] is at the front; positive speed is
## towards it. Distances are centimetres.

const TrackPlan = preload("res://scripts/track.gd")

const TOP_SPEED := 32.0
const GRAVITY := 40.0        # what a slope takes off or adds; gentler than life, as the engines are
const DERAIL_K := 2.9        # an engine leaves a curve of radius r above DERAIL_K * sqrt(r)

var plan: TrackPlan
var cars: Array = []
var origins: Array = []      # distance of each vehicle's origin behind the front of the train
var length := 0.0
var segs: Array = []         # [edge, dir], rear first
var offset := 0.0            # from the start of segs[0] to the rear of the train
var speed := 0.0
var vacuum := 21.0           # inches of mercury in the train pipe; the brakes are off at 21
var held := false            # still being lifted into place
var waited := 0.0            # and for how long


func _init(p: TrackPlan, vehicles: Array, edge: int, dir: int, front_at: float, place := true) -> void:
	plan = p
	cars = vehicles
	_measure()
	segs = [[edge, dir]]
	offset = front_at - length
	if place:
		settle()


func _measure() -> void:
	origins = []
	length = 0.0
	for c in cars:
		c.train = self
		origins.append(length + c.ahead())
		length += c.ahead() + c.behind()


func mass() -> float:
	return cars.reduce(func(a, c): return a + c.weight(), 0.0)


func engines() -> Array:
	return cars.filter(func(c): return c.is_engine)


func _seg_len(s: Array) -> float:
	return plan.edges[s[0]].len


func total() -> float:
	var t := 0.0
	for s in segs:
		t += _seg_len(s)
	return t


func _grow(front: bool) -> bool:
	var s: Array = segs[-1] if front else segs[0]
	var out := Vector2i(s[0], 1 if (s[1] > 0) == front else 0)
	var to := plan.onward(out)
	if to.x < 0:
		return false
	plan.trail(out, to)
	var dir := 1 if (to.y == 0) == front else -1
	if front:
		segs.append([to.x, dir])
	else:
		segs.insert(0, [to.x, dir])
		offset += _seg_len(segs[0])
	return true


## Extend or trim `segs` to cover the train. False if the rails ran out.
func settle() -> bool:
	var ok := true
	while offset + length > total():
		if not _grow(true):
			offset = total() - length
			ok = false
			break
	while offset < 0.0:
		if not _grow(false):
			offset = 0.0
			ok = false
			break
	while segs.size() > 1 and offset > _seg_len(segs[0]):
		offset -= _seg_len(segs[0])
		segs.pop_front()
	while segs.size() > 1 and total() - _seg_len(segs[-1]) > offset + length:
		segs.pop_back()
	return ok


## A point on the track, measured back from the front of the train.
func behind(d: float) -> Vector2:
	var x := offset + length - d
	for s in segs:
		var l := _seg_len(s)
		if x <= l or s == segs[-1]:
			return plan.at(s[0], x if s[1] > 0 else l - x)
		x -= l
	return Vector2.ZERO


## The same, with the height of the rails there.
func place(d: float) -> Vector3:
	var x := offset + length - d
	for s in segs:
		var l := _seg_len(s)
		if x <= l or s == segs[-1]:
			var at := x if s[1] > 0 else l - x
			var p := plan.at(s[0], at)
			return Vector3(p.x, plan.up(s[0], at), p.y)
		x -= l
	return Vector3.ZERO


## How steeply the train stands, positive when its front is the higher end.
func slope() -> float:
	return (place(0.0).y - place(length).y) / maxf(length, 1.0)


func heading(d: float) -> Vector2:
	return (behind(d - 0.6) - behind(d + 0.6)).normalized()


## One end of the train as [edge, distance along it, outward direction].
func end_at(front: bool) -> Array:
	var x := offset + length if front else offset
	for i in segs.size():
		var l := _seg_len(segs[i])
		if x < l - 0.0001 or i == segs.size() - 1 or (front and x <= l):
			var d: int = segs[i][1]
			return [segs[i][0], x if d > 0 else l - x, d if front else -d]
		x -= l
	return []


## [pivot points front and rear] of vehicle i, in its own terms.
func pivots(i: int) -> Array:
	var c = cars[i]
	var o: float = origins[i] - c.shift
	return [behind(o - c.face * c.spec.pivots[0]), behind(o - c.face * c.spec.pivots[1])]


func samples() -> PackedVector2Array:
	var out := PackedVector2Array()
	var n := int(length / 1.5) + 1
	for i in n + 1:
		out.append(behind(length * i / n))
	return out


## As above, with heights, for telling whether one train would touch another.
func spots() -> PackedVector3Array:
	var out := PackedVector3Array()
	var n := int(length / 1.5) + 1
	for i in n + 1:
		out.append(place(length * i / n))
	return out


## Radius of the curve at distance d behind the front; large on straight track.
func radius(d: float) -> float:
	var turn := absf(heading(d - 1.5).angle_to(heading(d + 1.5)))
	return 3.0 / maxf(turn, 0.0001)


## Work out the new speed. Moving is left to the railway, which knows what is in the way.
func pull_away(delta: float) -> void:
	var driven := engines()
	# The brake handle lets air into the train pipe; the ejector takes longer to draw it out.
	# Vehicles left without an engine have no vacuum, so their brakes hold them.
	var wanted := 0.0
	var pull := 0.0
	if not driven.is_empty():
		wanted = 21.0 * (1.0 - driven.map(func(e): return e.brake).max())
		for e in driven:
			pull += e.traction(delta) * e.face
	vacuum = move_toward(vacuum, wanted, (17.0 if wanted < vacuum else 8.0) * delta)
	var grip := 1.0 - vacuum / 21.0
	var go := pull * (1.0 - absf(speed) / TOP_SPEED) / mass()
	var weigh := -GRAVITY * slope()
	# standing on a slope it stays put, until the engine pulls harder than the slope does
	if speed != 0.0 or absf(pull) >= 8.0 and (absf(go) > absf(weigh) or go * weigh > 0.0):
		go += weigh
	elif speed == 0.0:
		go = 0.0
	speed += go * delta
	speed = move_toward(speed, 0.0, (0.15 + 0.004 * speed * speed + 14.0 * grip) * delta)
	if absf(speed) < 0.02 and absf(pull) < 8.0:
		speed = 0.0


## Move by `by`. False if the end of the line got in the way.
func advance(by: float) -> bool:
	offset += by
	var ok := settle()
	for c in cars:
		c.rolled += by * c.face
	return ok


# --- joining and parting ---------------------------------------------------

func flip() -> void:
	offset = total() - offset - length
	segs.reverse()
	segs = segs.map(func(s): return [s[0], -s[1]])
	cars.reverse()
	for c in cars:
		c.face = -c.face
		c.shift = -c.shift
	speed = -speed
	_measure()


## Couple `other` on. `front` says which end of this train meets it, `its_front` which end of the other.
func join(other, front: bool, its_front: bool) -> void:
	if front == its_front:
		other.flip()
	var rear = self if front else other
	var lead = other if front else self
	var tail := total() - offset - length   # how far our front is from the end of our run
	var run: Array = rear.segs.duplicate()
	for i in lead.segs.size():
		if i == 0 and lead.segs[0] == run[-1]:
			continue
		run.append(lead.segs[i])
	cars = lead.cars + rear.cars
	segs = run
	_measure()
	if not front:
		offset = total() - tail - length
	vacuum = minf(vacuum, other.vacuum)
	settle()


## Cut the train behind vehicle i and return the part left behind.
func cut(i: int):
	var rest = get_script().new(plan, cars.slice(i + 1), segs[0][0], segs[0][1], 0.0, false)
	rest.segs = segs.map(func(s): return s.duplicate())
	rest.offset = offset
	rest.speed = speed
	rest.vacuum = vacuum
	cars = cars.slice(0, i + 1)
	offset += rest.length
	_measure()
	settle()
	rest.settle()
	return rest


## Send a shock down the couplings from one end; each vehicle feels it a moment later.
func jolt(from_front: bool, push: float) -> void:
	for i in cars.size():
		var k: int = i if from_front else cars.size() - 1 - i
		cars[k].jolts.append([0.05 * i, push * pow(0.72, i)])
