extends Node3D
## The rail grinding train at work. Traffic leaves the rails rough, in some places sooner than others, and trains roar over them.
## The grinding coach lets its stones down where it is needed, and leaves them smooth; after dark it goes along in a shower of sparks.

const CELL := 6.0             # rail is looked after in lengths like those in upkeep.gd
const KIND := "grinding_coach"
const COARSE := 0.35          # worth letting the stones down for
const ROUGH := 0.7            # worth going out for, of a night
const ROUGHEST := 1.1         # and by day too
const SLOW := 5.0             # its pace while at it
const QUICK := 11.0           # any faster, and the stones stay up
const SHIFT := 120            # lengths make a good night's work, and then it goes home
const REST := 700.0
const LIFT := 0.24            # how far they are lifted, out of use
const Sounds = preload("res://scripts/sounds.gd")

var game
var rough := {}               # place -> how rough the rails are there, once a train has changed it
var sets := {}                # coach -> { "stones", "sparks", "light", "voice", "down", "hot" }
var clock := 0.0
var done := 0                 # lengths ground since it came out
var rest := 0.0               # and how long until it may be called again


func setup(g) -> void:
	game = g


func reset() -> void:
	for v in sets:
		_strike(sets[v])
	sets.clear()
	rough.clear()
	done = 0
	rest = 0.0


func to_dict() -> Dictionary:
	return {"rough": rough.duplicate()}


func from_dict(d: Dictionary) -> void:
	reset()
	rough = d.get("rough", {}).duplicate()


# --- the rails ------------------------------------------------------------

static func _key(p: Vector3) -> Vector3i:
	return Vector3i(floori(p.x / CELL), roundi(p.y / 5.0), floori(p.z / CELL))


## Some lengths always were worse than others: from 0 to 1, and mostly little.
static func _prone(k: Vector3i) -> float:
	var h := fposmod(sin(k.x * 39.346 + k.z * 11.135 + k.y * 83.155) * 24634.6345, 1.0)
	return h * h * h * h


## Trains were running long before anybody looked, so nowhere begins perfectly smooth.
func roughness(k: Vector3i) -> float:
	return rough.get(k, 0.1 + 0.8 * _prone(k))


func at(p: Vector3) -> float:
	return roughness(_key(p))


func _traffic(delta: float) -> void:
	for t in game.railway.trains:
		if t.held or absf(t.speed) < 0.5:
			continue
		for i in t.cars.size():
			if t.cars[i].kind != KIND:
				var k := _key(t.place(t.origins[i]))
				rough[k] = minf(1.2, roughness(k) + absf(t.speed) * delta * t.cars[i].spec.mass * 0.000008 * (0.15 + 2.5 * _prone(k)))


func smooth(p: Vector3) -> void:
	var k := _key(p)
	if roughness(k) > 0.0:
		done += 1
		if done >= SHIFT:
			done = 0
			rest = REST
	rough[k] = 0.0


## The nearest rails to a place that are rougher than `least`, as [edge, distance along it], or [].
func worst(least: float, near: Vector3) -> Array:
	var bad: Array = rough.keys().filter(func(k): return rough[k] > least)
	var far := func(k): return Vector2((k.x + 0.5) * CELL, (k.z + 0.5) * CELL).distance_squared_to(Vector2(near.x, near.z))
	bad.sort_custom(func(a, b): return far.call(a) < far.call(b))
	for k in bad:
		var hit: Array = game.plan.nearest(Vector2((k.x + 0.5) * CELL, (k.z + 0.5) * CELL), CELL, 1 << 30, -1, k.y * 5.0, 3.5)
		if not hit.is_empty():
			return [hit[1], hit[2]]
	return []


## Is there enough to go out for? By night, when the line is quieter; by day only if it is very bad.
func due(out: bool) -> bool:
	if rest > 0.0:
		return false
	var least := ROUGHEST
	if game.evening > 0.5:
		least = ROUGH if out else ROUGH + 0.05
	return rough.values().any(func(r): return r > least)


func goal(t) -> Array:
	return worst(ROUGH if game.evening > 0.5 else ROUGHEST, t.place(t.length / 2.0))


## How fast a train with the grinding coach in it should take the next bit of line.
func pace(t, front: bool) -> float:
	for i in t.cars.size():
		if t.cars[i].kind == KIND:
			for ahead in [0.0, 6.0]:
				if at(t.place(t.origins[i] + (-ahead if front else ahead))) > COARSE:
					return SLOW
	return INF


# --- the coach ------------------------------------------------------------

func run(delta: float) -> void:
	clock += delta
	rest = maxf(0.0, rest - delta)
	_traffic(delta)
	for v in sets.keys():
		if not v in game.railway.vehicles:
			_strike(sets[v])
			sets.erase(v)
	for v in game.railway.vehicles:
		if v.kind == KIND:
			if not sets.has(v):
				sets[v] = _fit(v)
			_work(v, sets[v], delta)


func _strike(s: Dictionary) -> void:
	for n in [s.sparks, s.water, s.light, s.voice]:
		if is_instance_valid(n):
			n.queue_free()


func _fit(v) -> Dictionary:
	var s := {"stones": v.body.find_children("Grinder*", "", true, false), "down": 0.0, "hot": 0.0, "on": false}
	s.sparks = sparks()
	v.body.add_child(s.sparks)
	s.water = water()
	s.wet = 0.0
	v.body.add_child(s.water)
	s.light = OmniLight3D.new()
	s.light.position = Vector3(0, 0.45, 0)
	s.light.omni_range = 15.0
	s.light.light_color = Color("ffa04a")
	s.light.visible = false
	v.body.add_child(s.light)
	s.voice = Sounds.source(game.sounds.bank.grind)
	s.voice.volume_db = -60.0
	v.body.add_child(s.voice)
	return s


func _work(v, s: Dictionary, delta: float) -> void:
	var t = v.train
	var fit: bool = t != null and not v.wrecked and v.lift >= 1.0 and not t.held
	var speed: float = absf(t.speed) if fit else 0.0
	var able := fit and speed > 0.4 and speed < QUICK
	s.hot = maxf(0.0, s.hot - delta)
	if able:
		var i: int = t.cars.find(v)
		for off in [0.0, 5.0, -5.0]:                  # down in good time, and not up again between one rough place and the next
			if at(t.place(t.origins[i] + off)) > COARSE:
				s.hot = 1.6
		if s.down > 0.9:
			smooth(t.place(t.origins[i]))
	var working: bool = able and s.hot > 0.0
	s.down = move_toward(s.down, 1.0 if working else 0.0, delta * 1.8)
	for n in s.stones:
		n.position.y = LIFT * (1.0 - s.down)
	var on: bool = working and s.down > 0.9
	for jet in s.sparks.get_children():
		if jet is CPUParticles3D:
			jet.emitting = on
		else:
			jet.visible = on
	if on:
		for k in 16:                            # each stone flares and dies down
			var big := randf_range(0.5, 1.25)
			s.sparks.get_child(0).multimesh.set_instance_transform(k, Transform3D(Basis.from_scale(Vector3(big * 1.5, big, big)), _bite(k)))
	s.on = on
	s.wet = 3.5 if on else maxf(0.0, s.wet - delta)      # the water runs on a little after the stones are up, in case anything smoulders
	for fan in s.water.get_children():
		fan.emitting = s.wet > 0.0 and fit
	s.light.visible = on and game.evening > 0.3
	s.light.light_energy = 3.2 * game.evening * (0.75 + 0.25 * sin(clock * 31.0) * sin(clock * 17.3))
	s.voice.volume_db = lerpf(s.voice.volume_db, game.near(v.body.global_position) - 14.0 if on else -60.0, 1.0 - exp(-delta * 7.0))
	if s.voice.volume_db > -50.0 and not s.voice.playing:
		s.voice.play(randf() * 4.0)
	elif s.voice.volume_db < -55.0 and s.voice.playing:
		s.voice.stop()
	s.voice.pitch_scale = 0.96 + 0.006 * speed


## Where stone `k` of the sixteen meets the rail, from the middle of the coach.
static func _bite(k: int) -> Vector3:
	return Vector3((-1.5 if k < 8 else 1.5) - 1.02 + (k / 2 % 4) * 0.68, 0.05, 0.92 if k % 2 else -0.92)


## A white-hot point under every stone, and four jets of sparks: fore and aft, left and right. They are thin and fast, and
## dull as they die.
static func sparks() -> Node3D:
	var all := Node3D.new()
	var spots := MultiMeshInstance3D.new()
	spots.multimesh = MultiMesh.new()
	spots.multimesh.transform_format = MultiMesh.TRANSFORM_3D
	var ball := SphereMesh.new()
	ball.radius = 0.06
	ball.height = 0.1
	ball.radial_segments = 10
	ball.rings = 5
	ball.material = _hot(Color(4.0, 2.4, 0.9))
	spots.multimesh.mesh = ball
	spots.multimesh.instance_count = 16
	for k in 16:
		spots.multimesh.set_instance_transform(k, Transform3D(Basis.IDENTITY, _bite(k)))
	spots.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	spots.visible = false
	all.add_child(spots)
	var streak := BoxMesh.new()
	streak.size = Vector3(0.011, 0.55, 0.011)
	streak.material = _hot(Color.WHITE)
	for way in [-1.0, 1.0]:
		for side in [-1.0, 1.0]:
			all.add_child(_jet(way, side, streak))
	return all


## Water, to lay the dust and put the sparks out: thrown up in two fans from nozzles low down at each end of the coach, so that from
## along the line it makes a V, and falls on the ballast and the grass beside it.
static func water() -> Node3D:
	var all := Node3D.new()
	var drop := BoxMesh.new()
	drop.size = Vector3(0.007, 0.1, 0.007)
	var m := StandardMaterial3D.new()
	m.vertex_color_use_as_albedo = true
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.roughness = 0.2
	drop.material = m
	var puff := QuadMesh.new()
	var soft := m.duplicate()
	var round_ := GradientTexture2D.new()
	round_.fill = GradientTexture2D.FILL_RADIAL
	round_.fill_from = Vector2(0.5, 0.5)
	round_.fill_to = Vector2(1.0, 0.5)
	round_.width = 64
	round_.height = 64
	round_.gradient = Gradient.new()
	round_.gradient.colors = PackedColorArray([Color(1, 1, 1, 1), Color(1, 1, 1, 0)])
	soft.albedo_texture = round_
	soft.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	soft.billboard_keep_scale = true
	puff.material = soft
	for way in [-1.0, 1.0]:
		for side in [-1.0, 1.0]:
			all.add_child(_fan(way, side, drop, 420, Vector2(0.5, 1.3), 0.8))
			all.add_child(_fan(way, side, puff, 70, Vector2(0.35, 1.0), 0.17))
	return all


static func _fan(way: float, side: float, what: Mesh, many: int, big: Vector2, strong: float) -> CPUParticles3D:
	var c := CPUParticles3D.new()
	c.mesh = what
	c.amount = many
	c.lifetime = 0.85
	c.lifetime_randomness = 0.25
	c.emitting = false
	c.local_coords = false
	c.position = Vector3(7.15 * way, 0.45, 0.75 * side)
	c.visibility_aabb = AABB(Vector3(-6, -2, -6), Vector3(12, 8, 12))
	c.direction = Vector3(0.18 * way, 1.0, side * 0.85)
	c.spread = 9.0
	c.initial_velocity_min = 5.5
	c.initial_velocity_max = 8.5
	c.gravity = Vector3(0, -15.0, 0)
	c.damping_min = 0.5
	c.damping_max = 2.0
	c.scale_amount_min = big.x
	c.scale_amount_max = big.y
	if what is BoxMesh:
		c.particle_flag_align_y = true
	else:                                            # the spray opens out as it goes
		var open := Curve.new()
		open.add_point(Vector2(0, 0.2))
		open.add_point(Vector2(1, 1))
		c.scale_amount_curve = open
	var g := Gradient.new()
	g.offsets = PackedFloat32Array([0.0, 0.6, 1.0])
	g.colors = PackedColorArray([Color(0.95, 0.98, 1.0, strong), Color(0.9, 0.95, 1.0, strong * 0.6), Color(0.87, 0.93, 1.0, 0.0)])
	c.color_ramp = g
	c.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return c


static func _hot(c: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.vertex_color_use_as_albedo = true
	m.albedo_color = c
	return m


static func _jet(way: float, side: float, streak: Mesh) -> CPUParticles3D:
	var c := CPUParticles3D.new()
	c.mesh = streak
	c.amount = 130
	c.lifetime = 0.5
	c.lifetime_randomness = 0.6
	c.emitting = false
	c.local_coords = false
	c.visibility_aabb = AABB(Vector3(-12, -3, -9), Vector3(24, 9, 18))
	var from := PackedVector3Array()
	for k in 16:
		if (k % 2 == 1) == (side > 0.0):
			from.append(_bite(k) + Vector3(0.06 * way, 0, 0.03 * side))
	c.emission_shape = CPUParticles3D.EMISSION_SHAPE_POINTS
	c.emission_points = from
	c.direction = Vector3(way, 0.2, side * 0.6)
	c.spread = 17.0
	c.initial_velocity_min = 5.0
	c.initial_velocity_max = 21.0
	c.gravity = Vector3(0, -11.0, 0)
	c.damping_min = 2.0
	c.damping_max = 7.0
	c.particle_flag_align_y = true
	c.scale_amount_min = 0.4
	c.scale_amount_max = 1.2
	var thin := Curve.new()
	thin.add_point(Vector2(0, 1))
	thin.add_point(Vector2(1, 0.15))
	c.scale_amount_curve = thin
	var g := Gradient.new()
	g.offsets = PackedFloat32Array([0.0, 0.25, 0.7, 1.0])
	g.colors = PackedColorArray([Color(1.3, 0.85, 0.32), Color(1.15, 0.5, 0.1), Color(0.8, 0.22, 0.03), Color(0.22, 0.04, 0.0)])
	c.color_ramp = g
	c.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return c
