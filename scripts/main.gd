extends Node3D
## Model Train: an HO-scale layout. One unit is one centimetre on the baseboard.

const TrackPlan = preload("res://scripts/track.gd")
const Train = preload("res://scripts/train.gd")
const Surfaces = preload("res://scripts/surfaces.gd")
const Sounds = preload("res://scripts/sounds.gd")
const Diagram = preload("res://scripts/diagram.gd")

const MODELS := "res://assets/models/"
const CRANK := 0.34
const DRIVER_R := 0.88
const ROD := 2.6
const VIEWS := ["Orbit", "Follow", "Lineside", "Footplate"]
# Places a photographer would crouch: camera position.
const SPOTS: Array[Vector3] = [
	Vector3(-47, 3.6, 57), Vector3(8, 3.0, 61), Vector3(84, 6.5, 53), Vector3(97, 7, 14), Vector3(42, 7.5, -30),
	Vector3(-8, 4.5, -36), Vector3(-62, 7, -33), Vector3(-94, 5.0, -16), Vector3(-88, 5, 36),
]

var plan: TrackPlan
var surf := Surfaces.new()
var layout: Dictionary
var trains: Array = []
var stock: Array = []        # per train: list of { node, bogies, wheels, motion }
var current := 0
var web := false

var cam: Camera3D
var attrs: CameraAttributesPractical
var env: Environment
var sky: PanoramaSkyMaterial
var sun: DirectionalLight3D
var sounds: Sounds
var steam: Array = []
var night_lights: Array = []  # [light, energy]
var view := 0
var yaw := 0.45
var pitch := 0.30
var distance := 92.0
var focus := Vector3(4, 2, 34)
var spot := 0
var evening := 0.001
var evening_on := false
var chuff_at := 0.0
var clack_at := 0.0
var drag := ""
var note_time := 0.0

var ui: Control
var speed_label: Label
var note: Label
var regulator_slider: VSlider
var brake_slider: VSlider
var direction_button: Button
var view_button: Button
var light_button: Button
var diagram: Diagram
var name_label: Label


func _ready() -> void:
	web = RenderingServer.get_current_rendering_method() == "gl_compatibility"
	layout = JSON.parse_string(FileAccess.get_file_as_string("res://assets/layout.json"))
	plan = TrackPlan.new(layout)
	_build_light()
	_build_scenery()
	_build_people()
	_add_train(["loco", "coach", "coach"], 4, 1, 470.0, {})
	_add_train(["loco", "open_wagon", "van", "open_wagon"], 3, 1, 70.0, {"Paint": "26272b", "WheelPaint": "1c1c1f"})
	sounds = Sounds.new()
	add_child(sounds)
	_build_ui()
	trains[0].regulator = 0.38
	choose(0)
	_pose_all()
	_place_camera(1.0)


# --- light ----------------------------------------------------------------

func _build_light() -> void:
	env = Environment.new()
	sky = PanoramaSkyMaterial.new()
	sky.panorama = load("res://assets/hdri/workshop.hdr")
	var s := Sky.new()
	s.sky_material = sky
	s.radiance_size = Sky.RADIANCE_SIZE_256
	env.sky = s
	env.background_mode = Environment.BG_SKY
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_AGX
	env.glow_enabled = true
	env.glow_intensity = 0.35
	env.glow_bloom = 0.02
	env.glow_hdr_threshold = 1.4
	if web:
		# The browser renderer has no bounced light, so open the lens up instead.
		env.tonemap_exposure = 1.55
		env.ambient_light_sky_contribution = 0.75
		env.ambient_light_color = Color("c9d0d6")
	else:
		env.ssao_enabled = true
		env.ssao_radius = 1.6
		env.ssao_intensity = 2.6
		env.ssao_power = 1.4
		env.ssil_enabled = true
		env.ssil_radius = 6.0
		env.ssil_intensity = 0.8
		env.ssr_enabled = true
		env.sdfgi_enabled = true
		env.sdfgi_min_cell_size = 0.45
		env.sdfgi_cascades = 4
		env.sdfgi_use_occlusion = true
		env.sdfgi_energy = 1.0
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)
	attrs = CameraAttributesPractical.new()
	attrs.dof_blur_far_enabled = true
	attrs.dof_blur_near_enabled = true
	cam = Camera3D.new()
	cam.near = 0.4
	cam.far = 1400.0
	cam.fov = 32.0
	if not web:  # browsers get no depth of field
		cam.attributes = attrs
	add_child(cam)
	cam.make_current()
	sun = DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-41, 38, 0)
	sun.shadow_enabled = true
	sun.light_angular_distance = 1.6
	sun.directional_shadow_max_distance = 420.0
	sun.directional_shadow_split_1 = 0.07
	sun.directional_shadow_split_2 = 0.2
	sun.directional_shadow_split_3 = 0.48
	sun.directional_shadow_blend_splits = true
	sun.shadow_normal_bias = 1.2
	sun.shadow_bias = 0.04
	add_child(sun)


func _lamp(parent: Node3D, at: Vector3, reach: float, energy: float, colour := Color("ffbd75")) -> void:
	var l := OmniLight3D.new()
	l.position = at
	l.omni_range = reach
	l.omni_attenuation = 1.4
	l.light_color = colour
	l.visible = false
	parent.add_child(l)
	night_lights.append([l, energy])


func _apply_evening() -> void:
	var k := smoothstep(0.0, 1.0, evening)
	env.background_energy_multiplier = lerpf(1.0, 0.13, k)
	sun.light_energy = lerpf(2.3, 0.32, k)
	sun.light_color = Color("fff0d9").lerp(Color("8ea9ff"), k)
	surf.set_night(k)
	if web:
		env.ambient_light_energy = lerpf(1.35, 0.35, k)
		for leaf in ["Leaves", "Conifer", "Grass"]:
			surf.get_material(leaf).set_shader_parameter("lift", lerpf(0.45, 0.03, k))
	for l in night_lights:
		l[0].visible = k > 0.02
		l[0].light_energy = l[1] * k * 2.4


# --- scenery --------------------------------------------------------------

func _put(model: String, at: Vector3, turn := 0.0, parent: Node3D = self, liveries := {}) -> Node3D:
	var n: Node3D = load(MODELS + model + ".glb").instantiate()
	surf.dress(n, liveries)
	n.position = at
	n.rotation.y = turn
	parent.add_child(n)
	return n


func _scatter(file: String, mesh: Mesh, shadow := true, keep := 1.0) -> MultiMeshInstance3D:
	var data := FileAccess.get_file_as_bytes("res://assets/scatter/%s.bin" % file).to_float32_array()
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = mesh
	mm.instance_count = data.size() / 16
	mm.buffer = data
	mm.visible_instance_count = int(mm.instance_count * keep)
	var n := MultiMeshInstance3D.new()
	n.multimesh = mm
	n.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadow else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(n)
	return n


func _mesh_of(model: String) -> Mesh:
	var n: Node = load(MODELS + model + ".glb").instantiate()
	var mesh: Mesh = surf.dress_mesh(n.find_children("*", "MeshInstance3D", true, false)[0].mesh)
	n.free()
	return mesh


func _build_scenery() -> void:
	var land: Node3D = load(MODELS + "terrain.glb").instantiate()
	var earth := ShaderMaterial.new()
	earth.shader = preload("res://shaders/terrain.gdshader")
	for k in [["ground_a", "ground_albedo"], ["ground_n", "ground_normal"], ["rock_a", "rock_albedo"], ["rock_n", "rock_normal"]]:
		earth.set_shader_parameter(k[0], surf.tex(k[1]))
	earth.set_shader_parameter("noise_map", surf.noise)
	for m in land.find_children("*", "MeshInstance3D", true, false):
		var terrain: bool = m.mesh.surface_get_material(0).resource_name == "Terrain"
		m.set_surface_override_material(0, earth if terrain else surf.get_material("Fascia"))
	add_child(land)
	for m in ["rails", "bed", "baseboard"]:
		_put(m, Vector3.ZERO)

	_scatter("sleepers", _mesh_of("sleeper"))
	_scatter("chairs", _mesh_of("chair"), false)
	_scatter("ballast", _mesh_of("stone"), not web)
	var tuft := _mesh_of("tuft")
	for x in 8:
		for z in 4:
			_scatter("grass_%d_%d" % [x, z], tuft, false, 0.4 if web else 1.0)
	for i in 3:
		_scatter("tree%d" % i, _mesh_of("tree%d" % i))
	_scatter("bush", _mesh_of("bush"))

	var pond := MeshInstance3D.new()
	var disc := CylinderMesh.new()
	disc.top_radius = 1.0
	disc.bottom_radius = 1.0
	disc.height = 0.01
	disc.radial_segments = 64
	pond.mesh = disc
	var water := ShaderMaterial.new()
	water.shader = preload("res://shaders/water.gdshader")
	water.set_shader_parameter("noise_map", surf.noise)
	pond.material_override = water
	pond.position = Vector3(layout.pond[0], layout.pond[1], layout.pond[2])
	pond.scale = Vector3(layout.pond[3], 1, layout.pond[4])
	pond.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(pond)

	for p in layout.portals:
		_put("portal", Vector3(p[0], 0.0, p[1]), p[2])
	var station := _put("station", Vector3(0, 0, 44.1))
	_sign(station, "ELDERWICK", Vector3(0, 4.56, -6.17), 0.0062, Color("f3ecd8"))
	for x in [-19.0, 19.0]:
		var board := Node3D.new()
		board.position = Vector3(x, 1.75, -5.9)
		station.add_child(board)
		for q in [-1.9, 1.9]:
			_box(board, Vector3(q, 1.0, 0), Vector3(0.13, 2.0, 0.13), "White")
		_box(board, Vector3(0, 1.45, 0.08), Vector3(4.0, 0.9, 0.06), "DoorPaint")
		_sign(board, "ELDERWICK", Vector3(0, 1.45, 0.115), 0.0125, Color("f3ecd8"))
	for x in [-28.0, -14.0, 14.0, 28.0]:
		_put("platform_lamp", Vector3(x, 1.75, -4.6), 0.0, station)
		_lamp(station, Vector3(x, 5.2, -4.4), 15.0, 9.0)
	for x in [-4.5, 4.5]:
		_lamp(station, Vector3(x, 4.7, -3.6), 9.0, 5.0)
	_put("signal_box", Vector3(50, 0.1, 40.0))
	_lamp(self, Vector3(50, 4.5, 40.0), 7.0, 4.0)
	_put("signal", Vector3(-63.5, 0, 42.9), PI)
	_put("signal", Vector3(66, 0, 49.4))
	_put("buffer_stop", Vector3(60.6, plan.rail_top, 56.4))
	_put("crossing", Vector3(-106.4, plan.rail_top, 22.0), atan2(-cos(asin(22.0 / 46.0)), 22.0 / 46.0))
	var turns := [0.25, 0.1, -0.5, -0.15]
	for i in layout.houses.size():
		var h: Array = layout.houses[i]
		_put("house_brick" if i % 2 == 0 else "house_stone", Vector3(h[0], h[1], h[2]), turns[i])
		_lamp(self, Vector3(h[0], h[1] + 3.0, h[2] + 4.5), 8.0, 1.6)

	var tops := []
	for p in layout.poles:
		_put("telegraph", Vector3(p[0], p[1], p[2]), p[3])
		tops.append(Transform3D(Basis(Vector3.UP, p[3]), Vector3(p[0], p[1], p[2])))
	_string_wires(tops)
	for f in layout.fence:
		var a := Vector3(f[0], f[1], f[2])
		var b := Vector3(f[3], f[4], f[5])
		var bay := _put("fence", a)
		var x := (b - a).normalized()
		var z := x.cross(Vector3.UP).normalized()
		bay.basis = Basis(x, z.cross(x), z)
	_build_floor()


func _build_floor() -> void:
	var f := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(1500, 1500)
	f.mesh = plane
	f.position.y = -92
	var m := StandardMaterial3D.new()
	m.albedo_texture = surf.tex("wood_albedo")
	m.normal_enabled = true
	m.normal_texture = surf.tex("wood_normal")
	m.albedo_color = Color(0.36, 0.29, 0.24)
	m.uv1_scale = Vector3(16, 16, 1)
	m.roughness = 0.55
	f.material_override = m
	add_child(f)


func _box(parent: Node3D, at: Vector3, size: Vector3, surface: String) -> void:
	var b := MeshInstance3D.new()
	b.mesh = BoxMesh.new()
	b.mesh.size = size
	b.material_override = surf.get_material(surface)
	b.position = at
	parent.add_child(b)


func _sign(parent: Node3D, text: String, at: Vector3, px: float, colour: Color) -> void:
	var l := Label3D.new()
	l.text = text
	l.font_size = 48
	l.pixel_size = px
	l.outline_size = 0
	l.modulate = colour
	l.shaded = true
	l.double_sided = false
	l.position = at
	parent.add_child(l)


func _string_wires(tops: Array) -> void:
	var mesh := ArrayMesh.new()
	for i in tops.size() - 1:
		for y in [7.81, 8.41]:
			for z in [-0.85, 0.85]:
				var a: Vector3 = tops[i] * Vector3(0, y, z)
				var b: Vector3 = tops[i + 1] * Vector3(0, y, z)
				var pts := PackedVector3Array()
				for k in 17:
					var t := k / 16.0
					pts.append(a.lerp(b, t) + Vector3.DOWN * 4.0 * t * (1.0 - t) * 0.75)
				var arr := []
				arr.resize(Mesh.ARRAY_MAX)
				arr[Mesh.ARRAY_VERTEX] = pts
				mesh.add_surface_from_arrays(Mesh.PRIMITIVE_LINE_STRIP, arr)
	if mesh.get_surface_count() == 0:
		return
	var n := MeshInstance3D.new()
	n.mesh = mesh
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.05, 0.04, 0.035, 0.6)
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.distance_fade_mode = BaseMaterial3D.DISTANCE_FADE_PIXEL_ALPHA
	m.distance_fade_min_distance = 130.0
	m.distance_fade_max_distance = 45.0
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	n.material_override = m
	n.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(n)


func _build_people() -> void:
	var r := RandomNumberGenerator.new()
	r.seed = 12
	for i in 17:
		var x := r.randf_range(-27, 27)
		var z := 44.1 - r.randf_range(1.0, 3.6)
		_put("figure%d" % (0 if i in [3, 11] else r.randi_range(1, 3)), Vector3(x, 1.75, z), r.randf_range(-2.6, -0.4))
	_put("figure0", Vector3(63, 0.3, 53.0), 1.2)


# --- trains ---------------------------------------------------------------

func _add_train(kinds: Array, edge: int, dir: int, front_at: float, liveries: Dictionary) -> void:
	var t := Train.new(plan, kinds, edge, dir, front_at)
	trains.append(t)
	var cars := []
	for k in kinds:
		var paint := liveries.duplicate()
		if k == "coach":
			paint["Paint"] = "5e1519"
		var n := _put(k, Vector3.ZERO, 0.0, self, paint)
		var car := {"node": n, "bogies": [], "wheels": [], "rods": {}}
		for m in n.find_children("*", "MeshInstance3D", true, false):
			var id := String(m.name)
			m.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
			if id.begins_with("Bogie"):
				car.bogies.append(m)
			elif id.begins_with("Drv"):
				car.wheels.append([m, DRIVER_R])
			elif id.begins_with("Pony"):
				car.wheels.append([m, 0.5])
			elif id.begins_with("Axle"):
				car.wheels.append([m, 0.53])
			elif id.begins_with("Coupling") or id.begins_with("Connecting") or id.begins_with("Crosshead"):
				car.rods[id.get_slice("_", 0).get_slice(".", 0)] = [m, m.position]
		car.bogies.sort_custom(func(a, b): return a.position.x > b.position.x)
		if k == "coach":
			for x in [-5.0, 0.0, 5.0]:
				_lamp(n, Vector3(x, 3.5, 0), 6.0, 2.6)
		if k == "loco":
			_lamp(n, Vector3(6.4, 2.3, 0), 10.0, 1.6)
			_lamp(n, Vector3(-2.6, 2.6, 0), 3.2, 3.0, Color("ff7a33"))
			steam.append(_make_steam(n))
		cars.append(car)
	stock.append(cars)


func _make_steam(loco: Node3D) -> GPUParticles3D:
	var p := GPUParticles3D.new()
	p.position = Vector3(4.05, 4.8, 0)
	p.amount = 70
	p.lifetime = 2.6
	p.local_coords = false
	p.visibility_aabb = AABB(Vector3(-60, -5, -60), Vector3(120, 60, 120))
	var m := ParticleProcessMaterial.new()
	m.direction = Vector3.UP
	m.spread = 7.0
	m.initial_velocity_min = 7.0
	m.initial_velocity_max = 10.0
	m.gravity = Vector3(0.6, 1.0, 0)
	m.damping_min = 2.6
	m.damping_max = 3.6
	m.angle_max = 360.0
	m.angular_velocity_min = -25.0
	m.angular_velocity_max = 25.0
	m.scale_min = 0.8
	m.scale_max = 1.3
	m.turbulence_enabled = true
	m.turbulence_noise_strength = 0.9
	m.turbulence_noise_scale = 5.0
	var grow := Curve.new()
	grow.max_value = 6.0
	grow.add_point(Vector2(0, 0.5))
	grow.add_point(Vector2(1, 6.0))
	var gt := CurveTexture.new()
	gt.curve = grow
	m.scale_curve = gt
	var fade := Gradient.new()
	fade.offsets = PackedFloat32Array([0.0, 0.08, 0.35, 1.0])
	fade.colors = PackedColorArray([Color(1, 1, 1, 0.0), Color(1, 1, 1, 0.42), Color(1, 1, 1, 0.16), Color(1, 1, 1, 0.0)])
	var ft := GradientTexture1D.new()
	ft.gradient = fade
	m.color_ramp = ft
	p.process_material = m
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE
	var mat := StandardMaterial3D.new()
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	mat.vertex_color_use_as_albedo = true
	mat.albedo_color = Color(0.86, 0.86, 0.88)
	mat.albedo_texture = _puff_texture()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_PER_VERTEX
	mat.proximity_fade_enabled = not web
	mat.proximity_fade_distance = 1.0
	quad.material = mat
	p.draw_pass_1 = quad
	loco.add_child(p)
	return p


func _puff_texture() -> ImageTexture:
	var n := FastNoiseLite.new()
	n.frequency = 0.035
	n.fractal_octaves = 4
	var img := Image.create(96, 96, false, Image.FORMAT_RGBA8)
	for y in 96:
		for x in 96:
			var d := Vector2(x - 47.5, y - 47.5).length() / 47.5
			var a := clampf(1.0 - d, 0.0, 1.0)
			a = a * a * (3.0 - 2.0 * a) * clampf(0.55 + n.get_noise_2d(x, y) * 1.3, 0.0, 1.0)
			img.set_pixel(x, y, Color(1, 1, 1, a))
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)


func _pose_all() -> void:
	for i in trains.size():
		var t: Train = trains[i]
		for j in t.cars.size():
			_pose(t, j, stock[i][j])


func _pose(t: Train, j: int, car: Dictionary) -> void:
	var p := t.pivots(j)
	var f: Vector2 = p[0]
	var r: Vector2 = p[1]
	var mid := (f + r) / 2.0
	var body := (f - r).angle()
	car.node.position = Vector3(mid.x, plan.rail_top, mid.y)
	car.node.rotation.y = -body
	for b in car.bogies.size():
		var at: float = t.origins[j] - Train.STOCK[t.cars[j]].pivots[b]
		var dir := (t.behind(at - 1.2) - t.behind(at + 1.2)).angle()
		car.bogies[b].rotation.y = -wrapf(dir - body, -PI, PI)
	for w in car.wheels:
		w[0].rotation.z = -t.rolled / w[1]
	if car.rods.is_empty():
		return
	var a := t.rolled / DRIVER_R
	for side in ["L", "R"]:
		# Pins start at the bottom on the left and a quarter turn round on the right.
		var start := Vector2(0, -CRANK) if side == "L" else Vector2(-CRANK, 0)
		var pin := start.rotated(-a)
		var rod: Array = car.rods["Coupling" + side]
		rod[0].position = rod[1] + Vector3(pin.x, pin.y, 0)
		var big := Vector2(pin.x, DRIVER_R + pin.y)
		var rise := 1.12 - big.y
		var cross_x := big.x + sqrt(ROD * ROD - rise * rise)
		var con: Array = car.rods["Connecting" + side]
		con[0].position = Vector3(big.x, big.y, con[1].z)
		con[0].rotation.z = asin(rise / ROD)
		var head: Array = car.rods["Crosshead" + side]
		head[0].position = Vector3(cross_x, 1.12, head[1].z)


func choose(i: int) -> void:
	current = i
	if regulator_slider:
		_sync_controls()


func throw_points(end: Vector2i) -> void:
	var at := plan.end_pos(end)
	for t in trains:
		for p in t.samples():
			if p.distance_to(at) < 3.0:
				say("A train is standing on those points")
				return
	plan.points[end] = 1 - plan.points[end]
	sounds.clack.play()


# --- every frame ----------------------------------------------------------

func _process(delta: float) -> void:
	delta = minf(delta, 0.05)
	_keys(delta)
	var t: Train = trains[current]
	for x in trains:
		x.step(delta, trains)
	if t.blocked != "":
		say(t.blocked)
		t.blocked = ""
		_sync_controls()
	_pose_all()
	for i in trains.size():
		var x: Train = trains[i]
		steam[i].amount_ratio = clampf(0.12 + x.regulator * 0.9 * clampf(0.3 + absf(x.speed) / 6.0, 0.0, 1.0), 0.05, 1.0)
	# Four exhaust beats to each turn of the driving wheels.
	var beat := absf(t.rolled) / (TAU * DRIVER_R) * 4.0
	if absf(beat - chuff_at) >= 1.0:
		chuff_at = beat
		if t.regulator > 0.02:
			sounds.chuff(t.regulator, absf(t.speed))
	if absf(t.rolled - clack_at) > 22.0:
		clack_at = t.rolled
		sounds.clack.play()
	var goal := 1.0 if evening_on else 0.0
	if evening != goal or delta == 0.0:
		evening = move_toward(evening, goal, delta * 0.45)
		_apply_evening()
	elif sun.light_color == Color.WHITE:
		_apply_evening()
	_place_camera(delta)
	note_time -= delta
	note.visible = note_time > 0.0
	speed_label.text = "%d" % roundi(t.km_h())
	direction_button.disabled = t.speed != 0.0
	diagram.queue_redraw()


func _place_camera(delta: float) -> void:
	var t: Train = trains[current]
	var nose := t.behind(4.0)
	var middle := t.behind(minf(t.length * 0.32, 20.0))
	var target := focus
	var eye: Vector3
	var fov := 32.0
	match VIEWS[view]:
		"Follow":
			focus = focus.lerp(Vector3(middle.x, 2.6, middle.y), 1.0 - exp(-delta * 5.0))
			target = focus
			eye = target + _orbit()
		"Lineside":
			var best := spot
			for i in SPOTS.size():
				if _spot_cost(i, nose) < _spot_cost(best, nose) - (14.0 if i != spot else 0.0):
					best = i
			spot = best
			eye = SPOTS[spot]
			var look := t.behind(6.0)
			target = Vector3(look.x, 2.8, look.y)
			fov = clampf(rad_to_deg(2.0 * atan(9.5 / eye.distance_to(target))), 14.0, 48.0)
		"Footplate":
			# Leaning out of the cab, looking along the boiler.
			var node: Node3D = stock[current][0].node
			var side := 1.0 if t.reverser > 0.0 else -1.0
			eye = node.to_global(Vector3(-2.2, 3.7, 2.0))
			target = node.to_global(Vector3(-2.2 + 14.0 * side, 2.7, 2.0))
			fov = 58.0
		_:
			eye = target + _orbit()
	cam.look_at_from_position(eye, target)
	cam.fov = lerpf(cam.fov, fov, 1.0 - exp(-delta * 6.0)) if VIEWS[view] != "Lineside" else fov
	# Close work with a real lens throws the rest of the layout out of focus.
	var d := eye.distance_to(target)
	attrs.dof_blur_far_distance = d * 1.12 + 5.0
	attrs.dof_blur_far_transition = d * 1.4 + 10.0
	attrs.dof_blur_near_distance = d * 0.72
	attrs.dof_blur_near_transition = d * 0.55
	attrs.dof_blur_amount = clampf(7.0 / d, 0.035, 0.11)
	attrs.dof_blur_near_enabled = VIEWS[view] != "Footplate"


func _spot_cost(i: int, p: Vector2) -> float:
	return Vector2(SPOTS[i].x, SPOTS[i].z).distance_to(p)


func _orbit() -> Vector3:
	return Vector3(sin(yaw) * cos(pitch), sin(pitch), cos(yaw) * cos(pitch)) * distance


# --- input ----------------------------------------------------------------

func _keys(delta: float) -> void:
	var t: Train = trains[current]
	var turn := 0.0
	if Input.is_key_pressed(KEY_UP): turn += 1.0
	if Input.is_key_pressed(KEY_DOWN): turn -= 1.0
	if turn != 0.0:
		t.regulator = clampf(t.regulator + turn * delta * 0.5, 0.0, 1.0)
		_sync_controls()
	var braking := Input.is_key_pressed(KEY_SPACE)
	if braking:
		t.regulator = 0.0
		t.brake = move_toward(t.brake, 1.0, delta * 2.0)
		_sync_controls()
	elif drag != "brake" and t.brake > 0.0 and brake_slider.get_meta("key", false):
		t.brake = 0.0
		_sync_controls()
	brake_slider.set_meta("key", braking)
	var move := Vector2.ZERO
	if Input.is_physical_key_pressed(KEY_A): move.x -= 1.0
	if Input.is_physical_key_pressed(KEY_D): move.x += 1.0
	if Input.is_physical_key_pressed(KEY_W): move.y -= 1.0
	if Input.is_physical_key_pressed(KEY_S): move.y += 1.0
	if move != Vector2.ZERO:
		if view != 0:
			set_view(0)
		_pan(move.normalized() * distance * 0.7 * delta)


func _pan(by: Vector2) -> void:
	var v := by.rotated(-yaw)
	focus.x = clampf(focus.x + v.x, -118.0, 118.0)
	focus.z = clampf(focus.z + v.y, -57.0, 62.0)


func _unhandled_input(e: InputEvent) -> void:
	if e is InputEventMouseButton:
		match e.button_index:
			MOUSE_BUTTON_LEFT, MOUSE_BUTTON_RIGHT:
				drag = "orbit" if e.pressed else ""
			MOUSE_BUTTON_MIDDLE:
				drag = "pan" if e.pressed else ""
			MOUSE_BUTTON_WHEEL_UP:
				distance = maxf(distance * 0.9, 11.0)
			MOUSE_BUTTON_WHEEL_DOWN:
				distance = minf(distance * 1.1, 260.0)
	elif e is InputEventMouseMotion:
		if drag == "orbit":
			yaw -= e.relative.x * 0.005
			pitch = clampf(pitch + e.relative.y * 0.004, 0.03, 1.45)
		elif drag == "pan":
			if view != 0:
				set_view(0)
			_pan(-e.relative * distance * 0.0007)
	elif e is InputEventMagnifyGesture:
		distance = clampf(distance / e.factor, 11.0, 260.0)
	elif e is InputEventKey and e.pressed and not e.echo:
		match e.keycode:
			KEY_R: reverse()
			KEY_C: set_view((view + 1) % VIEWS.size())
			KEY_L: toggle_evening()
			KEY_H: sounds.whistle.play()
			KEY_TAB: choose((current + 1) % trains.size())
			KEY_U: ui.visible = not ui.visible


func reverse() -> void:
	var t: Train = trains[current]
	if t.speed != 0.0:
		say("Stop before changing direction")
		return
	t.reverser = -t.reverser
	_sync_controls()


func set_view(i: int) -> void:
	view = i
	if VIEWS[view] == "Follow":
		distance = minf(distance, 48.0)
	view_button.text = "Camera: " + VIEWS[view]


func toggle_evening() -> void:
	evening_on = not evening_on
	light_button.text = "Light: " + ("Evening" if evening_on else "Day")


func say(text: String) -> void:
	note.text = text
	note_time = 3.0


# --- control panel --------------------------------------------------------

func _build_ui() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)
	ui = Control.new()
	ui.set_anchors_preset(Control.PRESET_FULL_RECT)
	ui.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ui.theme = _theme()
	layer.add_child(ui)

	var left := _panel(Control.PRESET_BOTTOM_LEFT, Vector2(20, -20))
	var lv := VBoxContainer.new()
	left.add_child(lv)
	diagram = Diagram.new()
	diagram.game = self
	diagram.custom_minimum_size = Vector2(380, 180)
	lv.add_child(diagram)
	var hint := Label.new()
	hint.text = "Click a yellow dot to change the points"
	hint.add_theme_font_size_override("font_size", 13)
	hint.modulate.a = 0.65
	lv.add_child(hint)

	var right := _panel(Control.PRESET_BOTTOM_RIGHT, Vector2(-20, -20))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 18)
	right.add_child(row)
	regulator_slider = _lever(row, "Regulator", func(v): trains[current].regulator = v)
	brake_slider = _lever(row, "Brake", func(v): trains[current].brake = v)
	var col := VBoxContainer.new()
	col.custom_minimum_size.x = 170
	row.add_child(col)
	name_label = Label.new()
	col.add_child(name_label)
	var sp := HBoxContainer.new()
	col.add_child(sp)
	speed_label = Label.new()
	speed_label.add_theme_font_size_override("font_size", 46)
	sp.add_child(speed_label)
	var unit := Label.new()
	unit.text = "km/h to scale"
	unit.size_flags_vertical = Control.SIZE_SHRINK_END
	unit.modulate.a = 0.65
	sp.add_child(unit)
	direction_button = _button(col, "Forward", reverse)
	_button(col, "Whistle", func(): sounds.whistle.play())
	_button(col, "Other train", func(): choose((current + 1) % trains.size()))

	var top := _panel(Control.PRESET_TOP_RIGHT, Vector2(-20, 20))
	var tr := HBoxContainer.new()
	top.add_child(tr)
	view_button = _button(tr, "Camera: Orbit", func(): set_view((view + 1) % VIEWS.size()))
	light_button = _button(tr, "Light: Day", toggle_evening)

	note = Label.new()
	note.add_theme_stylebox_override("normal", _style(Color(0.08, 0.08, 0.075, 0.85), 12))
	note.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	note.grow_horizontal = Control.GROW_DIRECTION_BOTH
	note.position.y = 24
	ui.add_child(note)


func _panel(corner: int, shift: Vector2) -> PanelContainer:
	var p := PanelContainer.new()
	ui.add_child(p)
	p.set_anchors_and_offsets_preset(corner)
	p.grow_horizontal = Control.GROW_DIRECTION_BEGIN if shift.x < 0 else Control.GROW_DIRECTION_END
	p.grow_vertical = Control.GROW_DIRECTION_BEGIN if shift.y < 0 else Control.GROW_DIRECTION_END
	p.offset_left += shift.x
	p.offset_right += shift.x
	p.offset_top += shift.y
	p.offset_bottom += shift.y
	return p


func _lever(parent: Node, text: String, changed: Callable) -> VSlider:
	var col := VBoxContainer.new()
	parent.add_child(col)
	var s := VSlider.new()
	s.max_value = 1.0
	s.step = 0.01
	s.custom_minimum_size = Vector2(64, 150)
	s.size_flags_vertical = Control.SIZE_EXPAND_FILL
	s.focus_mode = Control.FOCUS_NONE
	s.value_changed.connect(changed)
	col.add_child(s)
	var l := Label.new()
	l.text = text
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	col.add_child(l)
	return s


func _button(parent: Node, text: String, action: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_NONE
	b.pressed.connect(action)
	parent.add_child(b)
	return b


func _style(c: Color, pad: float) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = c
	s.set_corner_radius_all(4)
	s.set_content_margin_all(pad)
	return s


func _theme() -> Theme:
	var th := Theme.new()
	th.default_font_size = 16
	th.set_stylebox("panel", "PanelContainer", _style(Color(0.08, 0.08, 0.075, 0.82), 14))
	th.set_stylebox("normal", "Button", _style(Color(0.2, 0.2, 0.19), 8))
	th.set_stylebox("hover", "Button", _style(Color(0.28, 0.28, 0.26), 8))
	th.set_stylebox("pressed", "Button", _style(Color(0.94, 0.72, 0.29), 8))
	th.set_stylebox("disabled", "Button", _style(Color(0.14, 0.14, 0.135), 8))
	th.set_color("font_color", "Button", Color("ece7da"))
	th.set_color("font_disabled_color", "Button", Color("7d7a70"))
	th.set_color("font_color", "Label", Color("ece7da"))
	return th


func _sync_controls() -> void:
	var t: Train = trains[current]
	regulator_slider.set_value_no_signal(t.regulator)
	brake_slider.set_value_no_signal(t.brake)
	direction_button.text = "Forward" if t.reverser > 0.0 else "Reverse"
	name_label.text = ["Passenger train", "Goods train"][current]
