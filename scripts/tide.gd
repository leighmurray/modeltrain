extends Node3D
## The sea on the tidal coast. It comes in and goes out every six minutes, and for about a quarter of that the bank to the
## island is under water. Crews do not start out over it unless there is time to get across.

const Coast = preload("res://scripts/coast.gd")
const PERIOD := 360.0
const ENOUGH := 42.0          # seconds that the crossing takes, and some to spare

var game
var phase := 0.0              # 0 at low water, 0.5 at high
var level := Coast.LOW
var hurrying := false
var gates: Array = []         # where to wait at either end, as [edge, along, place]
var covered := false
var shut := false             # covered, or soon will be
var known := 0
var look := 0.0
var shown := -99.0


func setup(g) -> void:
	game = g


func reset() -> void:
	phase = 0.0
	hurrying = false
	known = 0
	shown = -99.0
	covered = false
	shut = false
	gates = []


func here() -> bool:
	return Coast.PLACE in game.land.boards and (game.land.deep.get(Coast.PLACE, []) as Array).has("tidal")


static func height(at: float) -> float:
	return lerpf(Coast.LOW, Coast.HIGH, pow(0.5 - 0.5 * cos(at * TAU), 1.5))


func run(delta: float) -> void:
	if not here():
		shut = false
		covered = false
		gates = []
		return
	var was := phase
	phase = fposmod(phase + delta / PERIOD * (16.0 if hurrying else 1.0), 1.0)
	if hurrying and (was < 0.5 and phase >= 0.5 or phase < was):
		hurrying = false
	level = height(phase)
	covered = level > Coast.LEVEL + 0.8 - 0.25
	shut = covered or height(fposmod(phase + ENOUGH / PERIOD, 1.0)) > Coast.LEVEL + 0.55
	if absf(level - shown) > 0.004:
		shown = level
		game.land.sea_level(Coast.PLACE, level)
		game.boards.sea_level(Coast.PLACE, level)
	look -= delta
	if look < 0.0:
		look = 1.0
		_find_gates()
	_surf(delta)


func _find_gates() -> void:
	gates = []
	for p in [Coast.SHORE, Coast.LANDING]:
		var hit: Array = game.plan.nearest(p, 2.0, 1 << 30, -1, -6.0, 3.0)
		if not hit.is_empty():
			gates.append([hit[1], hit[2], hit[3]])


## Is this train on the bank already? Then it goes on.
func astride(t) -> bool:
	for p in t.spots():
		if p.x < Coast.SHORE.x - 1.0 and p.x > Coast.LANDING.x + 1.0 and p.z > 145.0:
			return true
	return false


## The sea breaks white over the stones as it comes up to them, and trains that go through it throw it about.
func _surf(delta: float) -> void:
	if game.cam == null or game.cam.position.distance_to(Vector3(35, level, 165)) > 300.0:
		return
	var near := 1.0 - smoothstep(0.1, 0.75, absf(level - (Coast.LEVEL + 0.35)))
	if near > 0.05 and gates.size() == 2 and randf() < delta * 30.0 * near:
		var hit: Array = game.plan.nearest(Vector2(randf_range(0.0, 78.0), 166.0), 10.0, 1 << 30, -1, Coast.LEVEL)
		if not hit.is_empty():
			var out: Vector2 = game.plan.heading(hit[1], hit[2]).orthogonal() * (1.0 if randf() < 0.5 else -1.0)
			var p: Vector2 = hit[3] + out * randf_range(1.8, 3.0)
			game.plume.puff(Vector3(p.x, level + 0.1, p.y), Vector3(-out.x * 0.8, randf_range(1.0, 2.4), -out.y * 0.8), 0.8, 0.16, 0.65, 0.03, 0.4, 0.05)
	if level < Coast.LEVEL + 0.6:
		return
	for t in game.railway.trains:
		if absf(t.speed) > 1.0 and not t.held and astride(t):
			t.speed *= 1.0 - 0.5 * delta
			for v in t.cars:
				var b: Vector3 = v.body.global_position
				if b.x < 92.0 and b.x > -20.0 and randf() < delta * 9.0:
					game.plume.puff(Vector3(b.x + randf_range(-3, 3), level + 0.1, b.z + randf_range(-1.4, 1.4)), Vector3(randf_range(-1, 1), 1.9, randf_range(-1.5, 1.5)), 0.7, 0.18, 0.7, 0.03, 0.4, 0.05)


## Somebody rings the bell at the refuge, and the sea does not wait for the clock. Not with a train out there.
func hurry() -> bool:
	if hurrying or not here() or phase < 0.5 and game.railway.trains.any(astride):
		return false
	hurrying = true
	return true


func to_dict() -> Dictionary:
	return {"phase": phase}


func from_dict(d: Dictionary) -> void:
	phase = d.get("phase", 0.0)
	shown = -99.0
