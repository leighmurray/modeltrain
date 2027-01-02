extends Node3D
## Everybody at work in the quarry: the steam shovel filling the little train, the mill it tips into, the two wagons that balance
## each other on the incline, the masons at their benches, and every so often the siren and a blast.

const Quarry = preload("res://scripts/quarry.gd")
const Narrow = preload("res://scripts/narrow.gd")
const LOOP := [Vector2(446, -93.8), Vector2(528, -93.8), Vector2(534, -112), Vector2(523, -130), Vector2(470, -131), Vector2(447, -119)]
const ROUND := 11.0
const SKIPS := 6
const GAP := 2.3
const SHOVEL := Vector2(499, -139.4)
const LOAD := Vector2(499, -130.5)        # where a skip stands to be filled
const TIP := Vector2(476.0, -93.8)        # and where two at a time are emptied into the mill
const TRIP := 24.0                        # of the wagons on the ramp, from one end to the other
const STAND := 10.0
const BLASTS := [Vector2(468, -157), Vector2(512, -166), Vector2(488, -157), Vector2(440, -157)]

var game
var known := []
var root: Node3D                          # all that is put out while there is a quarry
var train: Narrow
var shovel: Dictionary = {}
var filled: Array = []
var tipping := -1.0
var which := 0
var ramp: Dictionary = {}
var men: Array = []
var clock := 0.0
var look := 0.0
var due := 170.0                          # until the next blast
var blast := -1.0
var fallen: Node3D


func setup(g) -> void:
	game = g


func reset() -> void:
	known = []
	due = 170.0
	blast = -1.0


## Only while there is a quarry, with its mill still in its place.
func open() -> bool:
	if not Quarry.PLACE in game.land.boards:
		return false
	return game.scenery.of("crusher").any(func(i): return Vector2(i.x, i.z).distance_to(Quarry.MILL) < 0.5)


## Is there any of the little railway, or the ramp, so near to a place?
func near_rails(p: Vector2, far: float) -> bool:
	if not Quarry.PLACE in game.land.boards:
		return false
	if absf(p.x - Quarry.RAMP) < 2.6 + far and p.y < Quarry.FOOT + 3.0 + far and p.y > Quarry.HEAD - far:
		return true
	var path := Narrow.rounded(LOOP, ROUND)
	for i in path.size() - 1:
		if p.distance_to(Geometry2D.get_closest_point_to_segment(p, path[i], path[i + 1])) < far:
			return true
	return false


func _look() -> void:
	var now := [open(), game.scenery.of("drum_house").map(func(i): return i.id), game.scenery.of("stone_shed").map(func(i): return [i.id, i.x, i.z, i.turn])]
	if now == known or game.land.hush:
		return
	known = now
	if root:
		root.queue_free()
	root = null
	train = null
	shovel = {}
	ramp = {}
	men = []
	fallen = null
	blast = -1.0
	root = Node3D.new()
	add_child(root)
	_masons()
	if open():
		_lay_train()
		_set_shovel()
		_string_ramp()


## The little train glides, as the big ones do.
func glide(delta: float) -> void:
	if train:
		train.run(delta)


func run(delta: float) -> void:
	clock += delta
	look -= delta
	if look < 0.0:
		look = 1.0
		_look()
	for m in men:
		_strike(m, delta)
	if train == null:
		return
	_dig(delta)
	_tip(delta)
	_ride()
	_blast(delta)
	if randf() < delta * 2.2:                 # the mill's own chimney
		game.plume.puff(Vector3(Quarry.MILL.x - 8.9, 13.6, Quarry.MILL.y - 3.2), Vector3(0.2, 3.2, 0.1), 4.0, 0.6, 1.0, 0.55, 0.5, 0.8)


# --- the little train -------------------------------------------------------------

func _lay_train() -> void:
	train = Narrow.new()
	root.add_child(train)
	train.setup(game, Narrow.rounded(LOOP, ROUND), Quarry.FLOOR - 0.05, "quarry_engine", "skip", SKIPS, GAP, 3.55)
	train.reached = _stopped
	filled = []
	var full := train.along(LOAD)
	var out := train.along(TIP)
	for k in SKIPS:
		filled.append(true)
		var w: Dictionary = train.wagons[k]
		w.tub = w.node.find_child("Tub*", true, false)
		w.load = w.node.find_child("Load*", true, false)
		train.marks.append([fposmod(full + w.back, train.long), "fill", k])
	for k in range(0, SKIPS, 2):
		train.marks.append([fposmod(out + train.wagons[k].back + GAP / 2.0, train.long), "tip", k])
	train.next = SKIPS                         # it comes round the corner full
	train.at = fposmod(train.marks[SKIPS][0] - 30.0, train.long)
	tipping = -1.0


func _stopped(what: String, k: int) -> void:
	which = k
	if what == "tip":
		tipping = 0.0


## Two skips rolled over towards the mill, held, and let down again.
func _tip(delta: float) -> void:
	if tipping < 0.0:
		return
	var was := tipping
	tipping += delta
	var a := smoothstep(0.5, 1.5, tipping) * (1.0 - smoothstep(2.6, 3.5, tipping)) * 1.25
	for k in [which, which + 1]:
		train.wagons[k].tub.rotation.x = a
		if was < 1.25 and tipping >= 1.25:
			filled[k] = false
			train.wagons[k].load.visible = false
			var p: Vector3 = train.wagons[k].node.global_position + Vector3(0, 0.7, 1.2)
			game.sounds._play("coal", game.near(p) - 13.0, randf_range(0.8, 0.95), p)
			for i in 5:
				game.plume.puff(p, Vector3(randf_range(-1.2, 1.2), randf_range(0.4, 2.2), randf_range(-0.4, 1.0)), 1.7, 0.35, 1.1, 0.0, 0.4, 0.0)
	if tipping > 4.0:
		tipping = -1.0
		train.go_on()


# --- the shovel -------------------------------------------------------------------

func _set_shovel() -> void:
	var n: Node3D = game._put("steam_shovel", Vector3(SHOVEL.x, Quarry.FLOOR, SHOVEL.y), 0.0, root)
	shovel = {"node": n, "house": n.find_child("House*", true, false), "stick": n.find_child("Stick*", true, false), "load": n.find_child("Load*", true, false), "doing": "dig", "t": 0.0, "turn": PI / 2.0, "lift": -0.6, "to": PI / 2.0}
	n.find_child("Tracks*", true, false).rotation.y = 0.25
	shovel.load.visible = false
	shovel.rope = game.stories._rope(root, 0.06)


## It digs into the face behind, swings round, and waits with a full bucket for a skip to come under it.
func _dig(delta: float) -> void:
	var s := shovel
	s.t += delta
	var face := PI / 2.0 + 0.35 * sin(s.to)              # a little to one side or the other each time
	var turn: float = s.turn
	var lift: float = s.lift
	match s.doing:
		"dig":                                 # up through the heap
			turn = face
			lift = lerpf(-0.95, 0.12, smoothstep(0.4, 2.4, s.t))
			if s.t > 1.3 and not s.load.visible:
				s.load.visible = true
				var p: Vector3 = s.stick.to_global(Vector3(4.6, 0, 0))
				game.sounds._play("digging", game.near(p) - 16.0, 0.75, p)
				for i in 4:
					game.plume.puff(p, Vector3(randf_range(-1, 1), randf_range(0.2, 1.4), randf_range(-1, 1)), 1.3, 0.3, 0.9, 0.0, 0.35, 0.0)
			if s.t > 2.6:
				_now("swing")
		"swing":
			turn = lerpf(face, -PI / 2.0, smoothstep(0.0, 2.6, s.t))
			lift = lerpf(0.12, -0.06, smoothstep(0.0, 2.6, s.t))
			if s.t > 2.6:
				_now("wait")
		"wait":
			turn = -PI / 2.0
			lift = -0.06
			if train.waiting and train.marks[train.next][1] == "fill":
				_now("drop")
		"drop":
			turn = -PI / 2.0
			lift = lerpf(-0.06, -0.3, smoothstep(0.0, 0.6, s.t) * (1.0 - smoothstep(1.1, 1.6, s.t)))
			if s.t > 0.6 and s.load.visible:
				s.load.visible = false
				filled[which] = true
				train.wagons[which].load.visible = true
				var p: Vector3 = train.wagons[which].node.global_position + Vector3.UP
				game.sounds._play("coal", game.near(p) - 12.0, 0.85, p)
				for i in 4:
					game.plume.puff(p, Vector3(randf_range(-1, 1), randf_range(0.3, 1.5), randf_range(-1, 1)), 1.4, 0.3, 1.0, 0.0, 0.35, 0.0)
			if s.t > 1.6:
				train.go_on()
				s.to += 2.1
				_now("back")
		"back":
			face = PI / 2.0 + 0.35 * sin(s.to)
			turn = lerpf(-PI / 2.0, face, smoothstep(0.0, 2.2, s.t))
			lift = lerpf(-0.06, -0.95, smoothstep(0.6, 2.2, s.t))
			if s.t > 2.2:
				_now("dig")
	if s.doing != "wait" and randf() < delta * 7.0:
		game.plume.puff(s.house.to_global(Vector3(-3.3, 6.9, 0)), Vector3(randf_range(-0.3, 0.3), 5.0, randf_range(-0.3, 0.3)), 2.2, 0.4, 1.0, 0.35, 0.6, 1.0)
	s.turn = turn
	s.lift = lift
	s.house.rotation.y = turn
	s.stick.rotation.z = lift
	_span(s.rope, s.house.to_global(Vector3(7.3, 8.7, 0)), s.stick.to_global(Vector3(4.4, 1.7, 0)))


func _now(what: String) -> void:
	shovel.doing = what
	shovel.t = 0.0


## Draw a rope from one place to another.
func _span(rope: Node3D, a: Vector3, b: Vector3) -> void:
	var d := b - a
	var y := d.normalized()
	var x := y.cross(Vector3(0.3, 0.1, 0.95)).normalized()
	rope.global_transform = Transform3D(Basis(x, y * d.length(), x.cross(y)), (a + b) / 2.0)


# --- the ramp ---------------------------------------------------------------------

func _string_ramp() -> void:
	var houses: Array = game.scenery.of("drum_house").filter(func(i): return absf(i.x - Quarry.RAMP) < 0.5 and absf(i.z - Quarry.HEAD) < 8.0)
	var path := PackedVector2Array()
	var y := PackedFloat32Array()
	for k in 73:
		var z := Quarry.FOOT + 3.0 - k * (Quarry.FOOT + 3.0 - Quarry.HEAD) / 72.0
		path.append(Vector2(0, z))
		y.append(Quarry._ramp(z))
	ramp = {"cars": [], "ropes": [], "drum": null, "full": [false, true]}
	for s in [-1.0, 1.0]:
		var p := path.duplicate()
		for i in p.size():
			p[i].x = Quarry.RAMP + s * 1.35
		Narrow.lay(game, p, y, root, 0.8, 0.9)
		if houses.is_empty():
			continue
		var car: Node3D = game._put("incline_wagon", Vector3.ZERO, PI / 2.0, root)
		ramp.cars.append([car, car.find_child("Load*", true, false)])
		ramp.ropes.append(game.stories._rope(root, 0.05))
	if not houses.is_empty():
		ramp.drum = game.scenery.nodes[houses[0].id].find_child("Drum*", true, false)


func _ride() -> void:
	if ramp.cars.is_empty() or not is_instance_valid(ramp.drum):
		return
	var t := fposmod(clock, 2.0 * (TRIP + STAND))
	var up := smoothstep(0.0, TRIP, t) if t < TRIP + STAND else 1.0 - smoothstep(0.0, TRIP, t - TRIP - STAND)
	var a := Quarry.FOOT - 3.4
	var b := Quarry.HEAD + 3.2
	for s in 2:
		var f := up if s == 0 else 1.0 - up
		var z := lerpf(a, b, f)
		var car: Node3D = ramp.cars[s][0]
		car.position = Vector3(Quarry.RAMP + (1.35 if s else -1.35), Quarry._ramp(z) + Narrow.TOP, z)
		if f < 0.002:                          # emptied at the bottom and filled at the top, while it stands
			ramp.full[s] = false
		elif f > 0.998:
			ramp.full[s] = true
		ramp.cars[s][1].visible = ramp.full[s]
		_span(ramp.ropes[s], car.to_global(Vector3(2.3, 1.5, 0)), ramp.drum.global_position + Vector3(car.position.x - Quarry.RAMP, 1.2 if s else -1.2, 0.3))
	ramp.drum.rotation.x = up * (b - a) / 1.3


# --- the masons --------------------------------------------------------------------

func _masons() -> void:
	for i in game.scenery.of("stone_shed"):
		var at: Transform3D = game.scenery.place(i)
		for k in 5:
			var n := Node3D.new()
			root.add_child(n)
			n.transform = at * Transform3D(Basis(Vector3.UP, PI / 2.0 + 0.3 * (k % 2)), Vector3(-8.0 + (k + 0.5) * 3.2 - 0.2, 0, 1.0))
			game._put("railwayman", Vector3.ZERO, 0.0, n)
			var arm: Node3D = game._put("arm", Vector3(0, 1.42, 0.2), 0.0, n)
			game._box(arm, Vector3(0.1, -0.6, 0), Vector3(0.34, 0.05, 0.05), "Wood")
			game._box(arm, Vector3(0.27, -0.6, 0), Vector3(0.1, 0.18, 0.1), "Iron")
			men.append({"node": n, "arm": arm, "beat": k * 1.7, "rate": randf_range(3.6, 4.6), "down": false})


func _strike(m: Dictionary, delta: float) -> void:
	m.beat += delta * m.rate
	var lift: float = pow(0.5 + 0.5 * sin(m.beat), 1.6)
	if sin(m.beat * 0.13) > 0.75:              # a rest, to look at what he has done
		lift = 0.15
	m.arm.rotation.z = 0.75 + 1.25 * lift
	if lift < 0.03 and not m.down:
		m.down = true
		var p: Vector3 = m.node.global_position + Vector3.UP
		var near: float = game.near(p)
		if near > -4.0:
			game.sounds._play("hammer_%d" % (randi() % 3), near - 21.0, randf_range(1.5, 1.9), p)
	elif lift > 0.4:
		m.down = false


# --- blasting ----------------------------------------------------------------------

## The siren goes, and then a row of charges along one of the galleries. False if one is already on its way.
func fire() -> bool:
	if blast >= 0.0 or train == null:
		return false
	blast = 0.0
	return true


func _blast(delta: float) -> void:
	due -= delta
	if due < 0.0:
		due = randf_range(260.0, 420.0)
		fire()
	if fallen:                                # the rubble is cleared away little by little
		if blast < 0.0:
			fallen.scale = fallen.scale.move_toward(Vector3(0.3, 0.02, 0.3), delta * 0.016)
			_clear_slide()
		if fallen.scale.y < 0.04:
			fallen.queue_free()
			fallen = null
			if slide:
				slide.queue_free()
				slide = null
	if blast < 0.0:
		return
	var was := blast
	blast += delta
	var spot: Vector2 = BLASTS[int(due) % BLASTS.size()] if was == 0.0 else Vector2(get_meta("spot", BLASTS[0]))
	if was == 0.0:
		set_meta("spot", spot)
		for i in game.scenery.of("caban"):
			var a := {"node": game.scenery.nodes[i.id]}
			game.stories._sound(a, "siren", 2.0)
	for k in 5:
		var when := 4.6 + k * 0.17
		if was < when and blast >= when:
			var x := spot.x - 6.0 + k * 3.0
			var p := Vector3(x, game.land.at(x, spot.y + 2.5) + 2.0, spot.y + 2.0)
			if k == 0:
				game.sounds._play("thunder", game.near(p) - 8.0, 1.5, p)
			else:
				game.sounds._play("impact_%d" % (k % 3), game.near(p) - 7.0, 0.55, p)
			for i in 9:
				game.plume.puff(p + Vector3(randf_range(-1.5, 1.5), randf_range(-1.5, 3.0), randf_range(-0.5, 0.5)), Vector3(randf_range(-4, 4), randf_range(2, 9), randf_range(3, 11)), 3.4, 0.9, 2.0, 0.12, 0.8, 0.0)
	if was < 4.7 and blast >= 4.7:
		_bring_down(spot)
	_slide(delta)
	if was < 5.3 and blast >= 5.3:
		if fallen:
			fallen.queue_free()
		var z := spot.y + 5.6
		fallen = game._put("rock_fall", Vector3(spot.x, game.land.at(spot.x, z) - 0.1, z), randf() * 0.4, root)
		game.sounds._play("stone_pour", game.near(fallen.position) - 8.0, 0.7, fallen.position)
	if fallen and blast > 5.3:                # the heap rises as the rock comes down on it
		fallen.scale = Vector3(0.6 + 0.4 * smoothstep(5.3, 7.0, blast), 0.05 + 0.95 * smoothstep(5.5, 8.0, blast), 0.6 + 0.4 * smoothstep(5.3, 7.0, blast))
	if blast > 11.0:
		blast = -1.0


const ROCKS := 90
var slide: MultiMeshInstance3D
var rocks: Array = []         # each [place, speed, size, axis it turns about, how far it has turned]

## The face lets go: rock bursts out of the gallery, falls, and bounds and rolls down to the floor below.
func _bring_down(spot: Vector2) -> void:
	if slide:
		slide.queue_free()
	slide = MultiMeshInstance3D.new()
	slide.multimesh = MultiMesh.new()
	slide.multimesh.transform_format = MultiMesh.TRANSFORM_3D
	slide.multimesh.mesh = game._mesh_of("boulder")
	slide.multimesh.instance_count = ROCKS
	slide.custom_aabb = AABB(Vector3(spot.x - 16.0, -12.0, spot.y - 6.0), Vector3(32, 40, 30))
	root.add_child(slide)
	rocks.clear()
	for k in ROCKS:
		var x := spot.x + randf_range(-7.0, 7.0)
		var z := spot.y + randf_range(1.0, 3.6)
		var size := randf_range(0.25, 0.6) if k % 9 else randf_range(0.8, 1.3)
		rocks.append([Vector3(x, game.land.at(x, z) + randf_range(0.0, 2.2), z), Vector3(randf_range(-1.6, 1.6), randf_range(0.5, 5.0), randf_range(3.0, 7.0)), size, Vector3(randf_range(0.5, 1.0), randf() * 0.3, randf_range(-0.5, 0.5)).normalized(), randf() * TAU])


func _slide(delta: float) -> void:
	if slide == null or blast < 4.7:
		return
	var spot_z: float = Vector2(get_meta("spot", BLASTS[0])).y
	for k in rocks.size():
		var r: Array = rocks[k]
		r[1].y -= 12.0 * delta
		r[0] += r[1] * delta
		var floor_at: float = game.land.at(r[0].x, r[0].z) + 0.33 * r[2]
		if r[0].y < floor_at:
			r[0].y = floor_at
			# the slope under it sends it on down; on the level it soon stops
			var lean := Vector3(game.land.at(r[0].x - 0.5, r[0].z) - game.land.at(r[0].x + 0.5, r[0].z), 0, game.land.at(r[0].x, r[0].z - 0.5) - game.land.at(r[0].x, r[0].z + 0.5))
			r[1].y = -r[1].y * 0.32 if r[1].y < -1.0 else 0.0
			if r[0].z < spot_z + 4.6:       # still up on the ledge it came from: the rest push it over
				r[1].z = maxf(r[1].z, 2.4)
				continue
			var slow := exp(-delta * 2.6)
			r[1].x = r[1].x * slow + clampf(lean.x, -1.0, 1.0) * 9.0 * delta
			r[1].z = r[1].z * slow + clampf(lean.z, -1.0, 1.0) * 9.0 * delta
		r[4] += Vector2(r[1].x, r[1].z).length() * delta / (0.5 * r[2])
	_clear_slide()


## Put each rock where it is; the heap and the rocks about it are cleared away together.
func _clear_slide() -> void:
	if slide == null:
		return
	var left: float = 1.0 if blast >= 0.0 or fallen == null else smoothstep(0.02, 0.6, fallen.scale.y)
	for k in rocks.size():
		var r: Array = rocks[k]
		slide.multimesh.set_instance_transform(k, Transform3D(Basis(r[3], r[4]).scaled(Vector3.ONE * maxf(0.0001, r[2] * left)), r[0]))
