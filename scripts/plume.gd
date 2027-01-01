extends MultiMeshInstance3D
## All the steam and smoke on the layout. Every puff is moved by hand: blown out hard, slowed by
## the air, lifted by its own heat, swollen and torn apart by eddies.

const MOST := 460
const WIND := Vector3(1.1, 0.0, 0.5)

var game
var puffs: Array = []        # [place, velocity, age, life, size, growth, spin, turning, tile, soot, thickness, heat]
var beats := {}              # engine -> exhaust beats counted so far
var stoking := {}            # engine -> [seconds until the next firing, how black the smoke is now]
var idle := {}               # engine -> seconds until the next wisp
var dribble := {}            # engine -> steam owed at cylinders, valves and whistle
var eddies := FastNoiseLite.new()
var clock := 0.0
var room := MOST


func setup(g) -> void:
	game = g
	room = 330 if g.web else MOST
	eddies.frequency = 0.09
	eddies.fractal_octaves = 2
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE
	var m := ShaderMaterial.new()
	m.shader = preload("res://shaders/plume.gdshader")
	m.set_shader_parameter("puffs", preload("res://assets/textures/puffs.png"))
	quad.material = m
	material_override = m
	multimesh = MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.use_colors = true
	multimesh.use_custom_data = true
	multimesh.mesh = quad
	multimesh.instance_count = room
	multimesh.visible_instance_count = 0
	custom_aabb = AABB(Vector3(-1400, -20, -800), Vector3(2800, 140, 1600))      # wherever there may be tables
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


func forget() -> void:
	puffs.clear()
	beats.clear()
	stoking.clear()
	idle.clear()
	dribble.clear()


func puff(at: Vector3, v: Vector3, life: float, size: float, growth: float, soot: float, thick: float, heat: float) -> void:
	if puffs.size() >= room:
		puffs.pop_front()
	puffs.append([at, v, 0.0, life * randf_range(0.8, 1.2), size * randf_range(0.85, 1.15), growth, randf(), randf_range(-0.09, 0.09), randi() % 4, clampf(soot + randf_range(-0.05, 0.05), 0.0, 1.0), thick, heat])


## One stroke's worth of exhaust: a hard-edged slug that rolls outwards as it climbs.
func _beat(e, steam: float, rate: float) -> void:
	var top: Vector3 = e.body.to_global(e.spec.chimney)
	var up: Vector3 = e.body.global_basis.y
	var with: Vector3 = _going(e)
	var soot: float = 0.10 + 0.10 * steam + 0.62 * stoking[e][1]
	var hard: float = lerpf(9.0, 23.0, pow(steam, 0.6)) * lerpf(1.0, 0.8, smoothstep(4.0, 14.0, rate))
	var n := 5 if rate < 3.0 else (3 if rate < 7.0 else 2)
	for i in n:
		var k := float(i) / n
		var jitter := Vector3(randf_range(-1, 1), randf_range(-0.4, 0.4), randf_range(-1, 1))
		puff(top + up * (0.1 + k * 0.9) + jitter * 0.10, up * hard * (1.0 - 0.42 * k) + with * 0.55 + jitter * hard * 0.075,
			lerpf(3.0, 5.4, steam), 0.62 + 0.35 * steam, 1.65 + 1.35 * steam, soot, lerpf(0.55, 0.95, steam), 1.0)


func _going(e) -> Vector3:
	if e.wrecked:
		return e.body.linear_velocity
	return e.body.global_basis.x * e.speed


func _owe(e, what: String, amount: float) -> int:
	if not dribble.has(e):
		dribble[e] = {}
	var due: float = dribble[e].get(what, 0.0) + amount
	dribble[e][what] = due - floorf(due)
	return int(due)


## What comes out of an oil engine: a thin grey haze, and darker smoke for a moment when it is asked for more.
func _motor(e, delta: float) -> void:
	if not stoking.has(e):
		stoking[e] = [e.revs, 0.0]
	var s: Array = stoking[e]
	s[1] = clampf(s[1] + maxf(0.0, e.revs - s[0]) * (0.3 + e.effort()) * 3.0 - delta * 0.7, 0.0, 1.0)
	s[0] = e.revs
	if e.stoked <= 0.02 or e.wrecked and e.stoked < 0.3 or game.depth(e.body.to_global(Vector3(e.spec.chimney.x, 0, 0))) > 1.0:
		return
	var low: bool = e.spec.has("low")            # under the floor at the side, or up through the bonnet
	var out: Vector3 = (e.body.global_basis.z * 2.4 + Vector3.UP * 0.5) if low else e.body.global_basis.y * (3.0 + 7.0 * e.revs)
	var cold := 1.0 - smoothstep(0.6, 1.0, e.stoked)          # it starts with a cough
	for i in _owe(e, "haze", delta * (1.6 + 6.0 * e.revs * e.effort() + 12.0 * s[1] + 12.0 * cold)):
		var k: float = (0.5 if low else 1.0) * (0.10 + 0.10 * e.effort() + 0.38 * s[1] + 0.35 * cold)
		puff(e.body.to_global(e.spec.chimney), out * randf_range(0.8, 1.2) + Vector3(randf_range(-0.4, 0.4), 0, randf_range(-0.4, 0.4)) + _going(e) * 0.6,
			1.5 + 1.2 * s[1] + cold, 0.24, 0.85 + 0.5 * s[1], 0.42 + 0.42 * s[1], k, 0.5)


func _engine(e, delta: float) -> void:
	if e.is_diesel:
		_motor(e, delta)
		return
	if not stoking.has(e):
		stoking[e] = [randf_range(4.0, 22.0), 0.0]
	if not beats.has(e):
		beats[e] = floori(e.turned / (TAU * e.spec.driver) * 4.0)
	# The fireman puts a round on now and then, and the chimney blackens for a while.
	var fire: Array = stoking[e]
	fire[0] -= delta
	if fire[0] < 0.0:
		fire[0] = randf_range(22.0, 48.0)
	fire[1] = move_toward(fire[1], 1.0 if fire[0] < 7.0 else 0.0, delta * (0.8 if fire[0] < 7.0 else 0.28))

	var under: float = game.depth(e.body.to_global(Vector3(e.spec.chimney.x, 0, 0)))
	var v := absf(e.rim)
	var steam: float = e.effort()
	var rate: float = v / (TAU * e.spec.driver) * 4.0
	var beat := floori(e.turned / (TAU * e.spec.driver) * 4.0)
	var top: Vector3 = e.body.to_global(e.spec.chimney)
	var with := _going(e)
	if e.wrecked:
		if e.pressure > 4.0:
			for i in _owe(e, "burst", delta * 26.0):
				var out := Vector3(randf_range(-1, 1), randf_range(0.1, 1.0), randf_range(-1, 1)).normalized()
				puff(e.body.to_global(Vector3(randf_range(-2, 3), 2.0, randf_range(-1, 1))), out * randf_range(5, 13), 3.4, 0.8, 2.6, 0.05, 0.75, 0.8)
		return
	if under > 1.0:      # inside the tunnel it only thickens the air at the mouths
		beats[e] = beat
		return
	if beat != beats[e]:
		beats[e] = beat
		if steam > 0.02:
			_beat(e, steam, rate)
	# Between beats, and at rest, the fire breathes. Banked down it makes no smoke, and being built up again a good deal.
	if e.stoked < 0.05:
		return
	if e.stoked < 1.0:
		fire[1] = maxf(fire[1], 1.0 if e.called else 0.0)
	for i in _owe(e, "breath", delta * (2.6 + 5.0 * fire[1]) * (e.stoked if not e.called else 1.0)):
		puff(top, Vector3(randf_range(-0.4, 0.4), randf_range(2.2, 3.6), randf_range(-0.4, 0.4)) + with * 0.7, 3.6, 0.45, 1.1, 0.28 + 0.6 * fire[1], 0.30 + 0.35 * fire[1], 0.8)
	# Drain cocks: white clouds rolling out low down by the cylinders as the engine sets off.
	var cocks: float = game.sounds.voices[e].cocks if game.sounds.voices.has(e) else 0.0
	if cocks > 0.0:
		var x: float = e.spec.chimney.x + 0.5
		for i in _owe(e, "cocks", delta * 26.0 * minf(cocks, 1.0)):
			var s := 1.0 if randf() < 0.5 else -1.0
			var out: Vector3 = e.body.global_basis * Vector3(randf_range(0.2, 0.9) * signf(e.reverser), randf_range(-0.05, 0.22), s)
			puff(e.body.to_global(Vector3(x, 0.55, s * 1.2)), out * randf_range(6.0, 12.0) + with * 0.6, 1.9, 0.42, 2.5, 0.0, 0.42, 0.22)
	if e.blowing:
		for i in _owe(e, "valves", delta * 30.0):
			puff(e.body.to_global(e.spec.get("valves", e.spec.whistle + Vector3(0.5, 0.1, 0))), Vector3(randf_range(-0.7, 0.7), randf_range(13, 18), randf_range(-0.7, 0.7)) + with * 0.7, 2.2, 0.26, 1.5, 0.0, 0.55, 0.6)
	if game.whistling and e == game.engine():
		for i in _owe(e, "whistle", delta * 46.0):
			puff(e.body.to_global(e.spec.whistle + Vector3(0, 0, randf_range(-0.42, 0.42))), Vector3(randf_range(-1.2, 1.2), randf_range(8, 12), randf_range(-1.2, 1.2)) + with * 0.7, 1.15, 0.20, 1.15, 0.0, 0.7, 0.5)


## Smoke that has gathered under the hill, rolling out below the crown of each mouth.
func _mouths(delta: float) -> void:
	if game.fug < 0.03:
		return
	var all := []
	if game.fug_at < 0 and game.has_hill():
		for p in game.layout.portals:
			all.append([Vector3(p[0], 0, p[1]), Vector2(cos(p[2]), -sin(p[2]))])
	elif game.fug_at >= 0:
		all = game.tunnels.mouths().slice(game.fug_at * 2, game.fug_at * 2 + 2)
	for i in all.size():
		var p: Vector3 = all[i][0]
		var out := Vector3(all[i][1].x, 0, all[i][1].y)
		for k in _owe("mouths", str(i), delta * 11.0 * game.fug):
			puff(p + Vector3.UP * randf_range(4.4, 5.9) + out.cross(Vector3.UP) * randf_range(-1.5, 1.5) - out * 0.8, out * randf_range(2.4, 4.6) + Vector3.UP * 0.4, 5.0, 1.0, 1.5, 0.36, 0.34 + 0.3 * game.fug, 0.45)


func run(delta: float) -> void:
	clock += delta
	for e in game.engines:
		_engine(e, delta)
	_mouths(delta)
	var keep := []
	for p in puffs:
		p[2] += delta
		if p[2] >= p[3]:
			continue
		var at: Vector3 = p[0]
		var v: Vector3 = p[1]
		var q := at * 0.8 + Vector3(0, -clock * 1.6, 0)
		var push := Vector3(eddies.get_noise_3dv(q), eddies.get_noise_3dv(q + Vector3(31, 7, 0)) * 0.5, eddies.get_noise_3dv(q + Vector3(0, 19, 43)))
		var loft: Vector3 = WIND + Vector3.UP * (3.1 * p[11] * exp(-p[2] * 0.42)) + push * 3.4
		v = v.lerp(loft, 1.0 - exp(-delta * 2.5))
		at += v * delta
		p[0] = at
		p[1] = v
		p[6] += p[7] * delta
		keep.append(p)
	puffs = keep
	_draw_puffs()


func _draw_puffs() -> void:
	var eye: Vector3 = game.cam.global_position
	var order := []
	for p in puffs:
		order.append([eye.distance_squared_to(p[0]), p])
	order.sort_custom(func(a, b): return a[0] > b[0])   # farthest first
	var rows := PackedFloat32Array()
	rows.resize(order.size() * 20)
	var dark: float = smoothstep(0.0, 1.0, game.evening)
	var i := 0
	for o in order:
		var p: Array = o[1]
		var k: float = p[2] / p[3]
		var size: float = (p[4] + p[5] * sqrt(p[2]) * 1.35) * 1.5
		var at: Vector3 = p[0]
		rows[i] = size
		rows[i + 3] = at.x
		rows[i + 5] = size
		rows[i + 7] = at.y
		rows[i + 10] = size
		rows[i + 11] = at.z
		rows[i + 12] = fposmod(p[6], 1.0)
		rows[i + 13] = 1.0
		rows[i + 15] = p[10] * smoothstep(0.0, 0.03, k) * (1.0 - smoothstep(0.55, 1.0, k)) * lerpf(1.0, 0.62, smoothstep(0.1, 0.7, k))
		rows[i + 16] = p[8] / 4.0
		rows[i + 17] = smoothstep(0.02, 1.0, k)
		rows[i + 18] = p[9] * lerpf(1.0, 0.6, k)
		rows[i + 19] = dark * p[11] * 0.55 * exp(-p[2] * 5.0)
		i += 20
	if order.size():
		rows.resize(room * 20)
		multimesh.buffer = rows
	multimesh.visible_instance_count = order.size()


func light(sun: DirectionalLight3D, sky: Color) -> void:
	var c := sun.light_color * sun.light_energy
	material_override.set_shader_parameter("sun_dir", sun.global_basis.z)
	material_override.set_shader_parameter("sun_light", Vector3(c.r, c.g, c.b) * 0.40)
	material_override.set_shader_parameter("sky_light", Vector3(sky.r, sky.g, sky.b))
