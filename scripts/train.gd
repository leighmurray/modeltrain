extends RefCounted
## A train standing on a run of edges. Distances are centimetres; forward is towards the locomotive.

const TrackPlan = preload("res://scripts/track.gd")

# front and rear overhang from the vehicle's origin, and where its two pivots sit
const STOCK := {
	"loco": {"front": 6.12, "rear": 6.32, "pivots": [2.6, -2.6]},
	"coach": {"front": 8.90, "rear": 8.90, "pivots": [5.6, -5.6]},
	"open_wagon": {"front": 3.92, "rear": 3.92, "pivots": [1.85, -1.85]},
	"van": {"front": 3.92, "rear": 3.92, "pivots": [1.85, -1.85]},
}
const MAX_SPEED := 30.0
const CLEARANCE := 3.1

var plan: TrackPlan
var cars: Array = []
var origins: Array = []   # distance of each car's origin behind the front of the train
var length := 0.0
var segs: Array = []      # [edge, dir], rear first
var offset := 0.0         # from the start of segs[0] to the rear of the train
var speed := 0.0          # signed, cm/s
var regulator := 0.0      # 0..1
var reverser := 1.0       # 1 full forward gear, 0 mid-gear, -1 full backward gear
var brake := 0.0          # 0..1, how far the brake handle is over
var vacuum := 21.0        # inches of mercury in the train pipe; the brakes are off at 21
var blowing := false      # safety valves lifting
var pressure := 192.0     # boiler, pounds per square inch
var rolled := 0.0
var blocked := ""


func _init(p: TrackPlan, kinds: Array, edge: int, dir: int, front_at: float) -> void:
	plan = p
	cars = kinds
	for k in kinds:
		origins.append(length + STOCK[k].front)
		length += STOCK[k].front + STOCK[k].rear
	segs = [[edge, dir]]
	offset = front_at - length
	_settle()


func _seg_len(s: Array) -> float:
	return plan.edges[s[0]].len


func _total() -> float:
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


func _settle() -> bool:
	var ok := true
	while offset + length > _total():
		if not _grow(true):
			offset = _total() - length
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
	while segs.size() > 1 and _total() - _seg_len(segs[-1]) > offset + length:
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


## [pivot points front and rear] of car i.
func pivots(i: int) -> Array:
	var p: Array = STOCK[cars[i]].pivots
	return [behind(origins[i] - p[0]), behind(origins[i] - p[1])]


func samples() -> PackedVector2Array:
	var out := PackedVector2Array()
	var n := int(length / 1.5) + 1
	for i in n + 1:
		out.append(behind(length * i / n))
	return out


func km_h() -> float:
	return absf(speed) * 0.036 * 87.0


## How hard the engine is working, 0..1. Notching up towards mid-gear uses less steam.
func effort() -> float:
	return regulator * pow(absf(reverser), 0.6)


func step(delta: float, others: Array) -> void:
	# Heavy trains gather way slowly and coast a long way.
	var weight := 1.0 + 0.10 * (cars.size() - 1)
	# The brake handle lets air into the train pipe; the ejector takes longer to draw it out.
	var wanted := 21.0 * (1.0 - brake)
	vacuum = move_toward(vacuum, wanted, (17.0 if wanted < vacuum else 8.0) * delta)
	var grip := 1.0 - vacuum / 21.0
	var steam := effort()
	# The fireman keeps up with moderate working; hard running draws the boiler down.
	pressure += (0.55 * (200.0 - pressure) / 8.0 - 2.4 * steam * absf(speed) / MAX_SPEED) * delta
	if pressure > 198.0:
		blowing = true
	if blowing:
		pressure -= 1.5 * delta
		blowing = pressure > 191.0
	var pull: float = signf(reverser) * steam * 7.0 * (1.0 - absf(speed) / MAX_SPEED) * pressure / 192.0
	speed += pull / weight * delta
	var drag: float = (0.15 + 0.004 * speed * speed + 14.0 * grip) * delta
	speed = move_toward(speed, 0.0, drag)
	if absf(speed) < 0.02 and steam < 0.02:
		speed = 0.0
	if speed == 0.0:
		return
	var lead := 0.0 if speed > 0.0 else length
	var before := behind(lead)
	var old := [segs.duplicate(), offset]
	offset += speed * delta
	if not _settle():
		_halt("End of the line")
		return
	var after := behind(lead)
	for o in others:
		if o == self:
			continue
		for p in o.samples():
			var d := after.distance_to(p)
			if d < CLEARANCE and d < before.distance_to(p):
				segs = old[0]
				offset = old[1]
				_halt("Line blocked by another train")
				return
	blocked = ""
	rolled += speed * delta


func _halt(why: String) -> void:
	speed = 0.0
	regulator = 0.0
	blocked = why
