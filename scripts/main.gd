extends Node3D
## Model Train: an HO-scale layout. One unit is one centimetre on the baseboard.

const TrackPlan = preload("res://scripts/track.gd")
const Railway = preload("res://scripts/railway.gd")
const Surfaces = preload("res://scripts/surfaces.gd")
const Sounds = preload("res://scripts/sounds.gd")
const Console = preload("res://scripts/console.gd")
const Vehicle = preload("res://scripts/vehicle.gd")
const Terrain = preload("res://scripts/terrain.gd")
const Trackwork = preload("res://scripts/trackwork.gd")
const Scenery = preload("res://scripts/scenery.gd")
const Builder = preload("res://scripts/builder.gd")
const Studio = preload("res://scripts/studio.gd")

const MODELS := "res://assets/models/"
const SAVE := "user://railway.save"
const VIEWS := ["Orbit", "Follow", "Lineside", "Footplate"]
# Places a photographer would crouch: camera position.
const SPOTS: Array[Vector3] = [
	Vector3(-47, 3.6, 57), Vector3(8, 3.0, 61), Vector3(84, 6.5, 53), Vector3(97, 7, 14), Vector3(42, 7.5, -30),
	Vector3(-8, 4.5, -36), Vector3(-62, 7, -33), Vector3(-94, 5.0, -16), Vector3(-88, 5, 36),
]

var plan: TrackPlan
var surf := Surfaces.new()
var layout: Dictionary
var railway: Railway
var land: Terrain
var works: Trackwork
var scenery: Scenery
var builder: Builder
var studio: Studio
var hill_parts: Array = []   # portals and tunnel lining, there only with the hill
var money := 150
var next_vehicle := 1
var saving := true
var save_in := -1.0
var engines: Array = []      # the vehicles that can be driven
var current := 0
var web := false

var cam: Camera3D
var attrs: CameraAttributesPractical
var env: Environment
var sky: PanoramaSkyMaterial
var sun: DirectionalLight3D
var sounds: Sounds
var shake := 0.0
var bore := Vector4.ZERO     # the tunnel's curve: centre x, radius, starting angle, length
var gloom := 0.0             # how dark it is around the engine being driven
var fug := 0.0               # smoke hanging in the tunnel, 0..1
var mouths: Array = []       # smoke drifting out of each portal
var dust: GPUParticles3D
var night_lights: Array = []  # [light, energy]
var view := 0
var yaw := 0.45
var pitch := 0.30
var distance := 92.0
var focus := Vector3(4, 2, 34)
var spot := 0
var evening := 0.001
var evening_on := false
var drag := ""
var note_time := 0.0

var ui: Control
var note: Label
var view_button: Button
var light_button: Button
var crash_button: Button
var rerail_button: Button
var build_button: Button
var consoles: Array = []
var hook_tag: Label
var hook := []               # [train, index] of the coupling under the pointer
var press_at := Vector2.ZERO
var whistling := false
var space_brake := false


func _ready() -> void:
	web = RenderingServer.get_current_rendering_method() == "gl_compatibility"
	layout = JSON.parse_string(FileAccess.get_file_as_string("res://assets/layout.json"))
	plan = TrackPlan.new()
	var mouth: Array = layout.portals[0]
	bore = Vector4(66.0, 46.0, atan2(-mouth[1], mouth[0] - 66.0), layout.tunnel[1] - layout.tunnel[0])
	surf.tunnel = bore
	_build_light()
	_build_board()
	railway = Railway.new()
	railway.plan = plan
	railway.game = self
	add_child(railway)
	dust = _make_dust()
	_make_mouths()
	sounds = Sounds.new()
	add_child(sounds)
	railway.said.connect(say)
	railway.clash.connect(func(at, force): sounds.clash(at, near(at), force))
	railway.crash.connect(_on_crash)
	railway.knock.connect(func(at, force): sounds.knock(near(at), force, at))
	studio = Studio.new()
	add_child(studio)
	studio.setup(self)
	builder = Builder.new()
	add_child(builder)
	builder.setup(self)
	saving = not OS.has_environment("MODELTRAIN_TEST")
	var kept := _read_save()
	if kept.is_empty():
		_lay_out("elderwick")
	else:
		from_dict(kept)
	_build_ui()
	_pose_all()
	_place_camera(1.0)


# --- the layout -----------------------------------------------------------

func has_hill() -> bool:
	return bore.w > 0.0


func hidden(p: Vector2) -> bool:
	return depth(Vector3(p.x, 1, p.y)) > 0.0


func near_tunnel(p: Vector2) -> bool:
	return depth(Vector3(p.x, 1, p.y), 8.5, 9.0) > 0.0


## A point on the tunnel's centre line, 0 at one mouth and 1 at the other.
func in_tunnel(k: float) -> Vector2:
	var d: float = bore.w * k
	var bend: float = bore.y * (PI / 2.0 - bore.z)
	if d < bend:
		var a: float = bore.z + d / bore.y
		return Vector2(bore.x + bore.y * cos(a), -bore.y * sin(a))
	return Vector2(bore.x - (d - bend), -bore.y)


func _set_hill(on: bool) -> void:
	bore.w = layout.tunnel[1] - layout.tunnel[0] if on else 0.0
	surf.set_tunnel(bore)
	for n in hill_parts:
		n.visible = on
		for b in n.find_children("*", "CollisionShape3D", true, false):
			b.disabled = not on


func _lock_hill() -> void:
	if has_hill():
		for j in land.D:
			for i in land.W:
				if near_tunnel(Vector2(land.X0 + i * land.STEP, land.Z0 + j * land.STEP)):
					land.locked[j * land.W + i] = 1


## Build one of the layouts that come with the game.
func _lay_out(which: String) -> void:
	_clear_trains()
	money = 150
	var own := which == "elderwick"
	_set_hill(own)
	if own:
		plan.from_dict(TrackPlan.new(layout).to_dict())
		land.load_default()
		scenery.road = PackedVector2Array()
		for i in range(0, layout.road.size(), 2):
			scenery.road.append(Vector2(layout.road[i], layout.road[i + 1]))
		# the works siding, off the back straight
		var hit := plan.nearest(Vector2(14, -46), 2.0)
		var after := plan.split(hit[1], hit[2])
		var from := plan.end_pos(Vector2i(hit[1], 1))
		var pts := TrackPlan.curve(from, Vector2.LEFT, Vector2(from.x - 35.0, -40.8), Vector2.LEFT)
		pts.append(Vector2(-64.0, -40.8))
		var siding := plan.add_edge(TrackPlan.even(pts), false)
		plan.connect_ends(Vector2i(hit[1], 1), Vector2i(siding, 0))
		plan.refresh()
		assert(after == siding - 1)
	else:
		var a := PackedVector2Array([Vector2(-60, 40), Vector2(60, 40)])
		var b := TrackPlan.arc(Vector2(60, 40), Vector2.RIGHT, Vector2(60, -40))
		b.append(Vector2(-60, -40))
		b.append_array(TrackPlan.arc(Vector2(-60, -40), Vector2.LEFT, Vector2(-60, 40)).slice(1))
		plan.from_dict({"edges": [], "links": {}, "points": {}})
		plan.add_edge(TrackPlan.even(a), true)
		plan.add_edge(TrackPlan.even(b), true)
		plan.connect_ends(Vector2i(0, 1), Vector2i(1, 0))
		plan.connect_ends(Vector2i(1, 1), Vector2i(0, 0))
		plan.refresh()
		land.load_bare()
		for e in plan.alive():
			land.lay(plan.edges[e].pts)
		land.push()
		land.solidify()
		scenery.road = PackedVector2Array()
	_lock_hill()
	works.rebuild()
	scenery.load_rows(layout.items if own else [["halt", 0, 38.1, 0]])
	if own:
		_add_train([["loco", 41], ["coach", 1], ["coach", 2]], 0, 1, 41.0)
		_add_train([["loco", 56, "26272b"], ["open_wagon", 11], ["open_wagon", 12], ["van", 21]], 3, 1, 70.0)
	else:
		_add_train([["loco", 41], ["coach", 1], ["coach", 2]], 0, 1, 70.0)
		_add_train([["saddle", 7], ["open_wagon", 11], ["open_wagon", 12], ["van", 21]], 1, 1, 210.0)
	for e in engines:
		if not e.crew:
			e.regulator = 0.0
	engines[0].regulator = 0.2 if own else 0.0
	choose(0)
	_begin_play()


## Hooks for whatever has to start afresh with a new layout.
func _begin_play() -> void:
	pass


func start_again(which: String) -> void:
	builder.undos.clear()
	_lay_out(which)
	builder.pick("track")
	changed()


func to_dict() -> Dictionary:
	return {"version": 1, "hill": has_hill(), "land": land.to_dict(), "plan": plan.to_dict(), "scenery": scenery.to_dict(),
		"railway": railway.to_dict(), "money": money, "current": current, "evening": evening_on}


func from_dict(d: Dictionary) -> void:
	_clear_trains()
	_set_hill(d.hill)
	plan.from_dict(d.plan)
	land.from_dict(d.land)
	for e in plan.alive():
		if plan.edges[e].laid:
			land.lay(plan.edges[e].pts)
	land.push()
	land.solidify()
	_lock_hill()
	works.rebuild()
	scenery.from_dict(d.scenery)
	money = d.money
	var made := []
	for row in d.railway.vehicles:
		var v = make_vehicle(row.kind, row.number, row.colour)
		v.id = row.id
		next_vehicle = maxi(next_vehicle, v.id + 1)
		v.load = row.load
		v.riders = row.riders
		v.crew = row.crew
		v.reverser = row.reverser
		v.pressure = row.pressure
		v.face = row.face
		made.append(v)
	for row in d.railway.trains:
		var cars: Array = row.cars.map(func(i): return made[i])
		var t = railway.put(cars, row.segs[0][0], row.segs[0][1], 100.0)
		t.segs = row.segs
		t.offset = row.offset
		t.settle()
	# anything saved in mid-wreck is set back on the track
	for v in made:
		if v.wrecked:
			var t = railway.find_room([v], Vector2.ZERO)
			if t:
				railway.trains.append(t)
	for v in made:
		show_load(v)
	evening_on = d.evening
	evening = 1.0 if evening_on else 0.001
	choose(clampi(d.current, 0, engines.size() - 1))


func _clear_trains() -> void:
	for l in railway.links:
		l[0].queue_free()
	railway.links.clear()
	railway.wrecks.clear()
	railway.trains.clear()
	for v in railway.vehicles:
		v.train = null
		night_lights = night_lights.filter(func(l): return is_instance_valid(l[0]) and not v.body.is_ancestor_of(l[0]))
		v.body.queue_free()
	railway.vehicles.clear()
	engines.clear()
	sounds.forget()
	hook = []
	current = 0


## Note that something worth keeping has changed; it is written a moment later.
func changed() -> void:
	save_in = 2.0


func save_now() -> void:
	save_in = 25.0
	if not saving:
		return
	var f := FileAccess.open_compressed(SAVE, FileAccess.WRITE, FileAccess.COMPRESSION_ZSTD)
	if f:
		f.store_var(to_dict())
		f.close()


func _read_save() -> Dictionary:
	if not saving or not FileAccess.file_exists(SAVE):
		return {}
	var f := FileAccess.open_compressed(SAVE, FileAccess.READ, FileAccess.COMPRESSION_ZSTD)
	if f == null:
		return {}
	var d = f.get_var()
	return d if d is Dictionary and d.get("version", 0) == 1 else {}


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST and railway:
		save_now()


func earn(n: int) -> void:
	money += n


func spend(n: int) -> bool:
	if n > money:
		say("That costs £%d and you have £%d" % [n, money])
		return false
	money -= n
	return true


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
	night_lights = night_lights.filter(func(l): return is_instance_valid(l[0]))
	for l in night_lights:
		l[0].visible = k > 0.02
		l[0].light_energy = l[1] * k * 2.4


# --- scenery --------------------------------------------------------------

func _put(model: String, at: Vector3, turn := 0.0, parent: Node = self, liveries := {}) -> Node3D:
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


## Give scenery a solid surface for wreckage to land on.
func _solid(n: Node) -> void:
	for m in n.find_children("*", "MeshInstance3D", true, false):
		var shape: ConcavePolygonShape3D = m.mesh.create_trimesh_shape()
		shape.backface_collision = true
		var b := StaticBody3D.new()
		var c := CollisionShape3D.new()
		c.shape = shape
		b.add_child(c)
		m.add_child(b)


func _build_board() -> void:
	var earth := ShaderMaterial.new()
	earth.shader = preload("res://shaders/terrain.gdshader")
	for k in [["ground_a", "ground_albedo"], ["ground_n", "ground_normal"], ["rock_a", "rock_albedo"], ["rock_n", "rock_normal"]]:
		earth.set_shader_parameter(k[0], surf.tex(k[1]))
	earth.set_shader_parameter("noise_map", surf.noise)
	if web:
		earth.set_shader_parameter("gravel_gain", 0.95)
	land = Terrain.new()
	add_child(land)
	land.setup(earth)
	land.load_default()
	var grass := ShaderMaterial.new()
	grass.shader = preload("res://shaders/grass.gdshader")
	grass.set_shader_parameter("noise_map", surf.noise)
	surf.cache["Grass"] = grass
	for m in [earth, grass]:
		m.set_shader_parameter("land_h", land.height_tex)
		m.set_shader_parameter("land_m", land.mask_tex)
	for m in ["skirt", "baseboard"]:
		_solid(_put(m, Vector3.ZERO))
	hill_parts.append(_put("bore", Vector3.ZERO))
	for p in layout.portals:
		hill_parts.append(_put("portal", Vector3(p[0], 0.0, p[1]), p[2]))
	for n in hill_parts:
		_solid(n)
	var tuft := _mesh_of("tuft")
	for x in 8:
		for z in 4:
			var g := _scatter("grass_%d_%d" % [x, z], tuft, false, 0.4 if web else 1.0)
			g.custom_aabb = AABB(Vector3(-122 + x * 30.5, -4, -61 + z * 31.75), Vector3(31, 42, 32))
	# One sheet of water lies under the whole board and shows wherever the land dips below it.
	var pond := MeshInstance3D.new()
	var sheet := PlaneMesh.new()
	sheet.size = Vector2(243.4, 126.4)
	pond.mesh = sheet
	var water := ShaderMaterial.new()
	water.shader = preload("res://shaders/water.gdshader")
	water.set_shader_parameter("noise_map", surf.noise)
	pond.material_override = water
	pond.position = Vector3(-0.1, land.WATER, 2.4)
	pond.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(pond)
	works = Trackwork.new()
	add_child(works)
	works.setup(self)
	scenery = Scenery.new()
	add_child(scenery)
	scenery.setup(self)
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
	var ground := StaticBody3D.new()
	var c := CollisionShape3D.new()
	c.shape = WorldBoundaryShape3D.new()
	ground.add_child(c)
	f.add_child(ground)


func _box(parent: Node3D, at: Vector3, size: Vector3, surface: String) -> void:
	var b := MeshInstance3D.new()
	b.mesh = BoxMesh.new()
	b.mesh.size = size
	b.material_override = surf.get_material(surface)
	b.position = at
	parent.add_child(b)


func _sign(parent: Node3D, text: String, at: Vector3, px: float, colour: Color) -> Label3D:
	var l := Label3D.new()
	l.text = text
	l.font_size = 48
	l.font = preload("res://assets/fonts/Cabin.ttf")
	l.pixel_size = px
	l.outline_size = 0
	l.modulate = colour
	l.shaded = true
	l.double_sided = false
	l.position = at
	parent.add_child(l)
	return l


# --- trains ---------------------------------------------------------------

## Rows of [kind, number, colour], front first.
func _add_train(rows: Array, edge: int, dir: int, front_at: float) -> void:
	railway.put(rows.map(func(row): return make_vehicle(row[0], row[1], row[2] if row.size() > 2 else "")), edge, dir, front_at)


## Build a vehicle, ready to be put on the track.
func make_vehicle(kind: String, number := 0, colour := ""):
	var v := Vehicle.new(kind)
	v.id = next_vehicle
	next_vehicle += 1
	v.number = number
	if colour != "":
		v.colour = colour
	railway.vehicles.append(v)
	var b: RigidBody3D = v.make_body()
	railway.add_child(b)
	b.body_entered.connect(func(other): railway.touched(v, other))
	var n := _put(v.kind, Vector3.ZERO, 0.0, b, paints(v))
	n.name = "Model"
	for m in n.find_children("*", "MeshInstance3D", true, false):
		var id := String(m.name)
		m.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
		if id.begins_with("Bogie"):
			v.bogies.append(m)
		elif id.begins_with("Drv"):
			v.wheels.append([m, v.spec.driver])
		elif id.begins_with("Pony"):
			v.wheels.append([m, 0.5])
		elif id.begins_with("Axle"):
			v.wheels.append([m, 0.53])
		elif id.begins_with("Coupling") or id.begins_with("Connecting") or id.begins_with("Crosshead"):
			v.rods[id.get_slice("_", 0).get_slice(".", 0)] = [m, m.position]
	v.bogies.sort_custom(func(a, c): return a.position.x > c.position.x)
	if v.kind == "coach":
		for x in [-5.0, 0.0, 5.0]:
			_lamp(n, Vector3(x, 3.5, 0), 6.0, 2.6)
	if v.is_engine:
		engines.append(v)
		for s in [-1.0, 1.0]:
			var l := _sign(n, "", Vector3(v.spec.plate.x, v.spec.plate.y, s * v.spec.plate.z), 0.0052, Color("f0cf86"))
			l.rotation.y = 0.0 if s > 0 else PI
			l.name = "Number%d" % int(s + 1)
		_lamp(n, v.spec.lamps[0] + Vector3(1.6, -1.6, 0), 10.0, 1.6)
		_lamp(n, v.spec.cab, 3.2, 3.0, Color("ff7a33"))
		v.steam = _make_steam(n)
		v.steam.position = v.spec.chimney
		v.whistle = _make_whistle_jet(n)
		v.whistle.position = v.spec.whistle
		_fit_headlamps(v, n)
		v.fire = OmniLight3D.new()
		v.fire.position = v.spec.cab + Vector3(1.2, 2.3, 0)
		v.fire.omni_range = 20.0
		v.fire.omni_attenuation = 0.9
		v.fire.light_color = Color("ff9a52")
		v.fire.visible = false
		n.add_child(v.fire)
		sounds.add_engine(v)
	renumber(v)
	show_load(v)
	_apply_evening()
	return v


func paints(v) -> Dictionary:
	var p := {v.spec.skin: v.colour}
	if v.spec.skin == "Paint":
		p["WheelPaint"] = Color(v.colour).darkened(0.12).to_html(false)
	return p


func repaint(v, colour: String) -> void:
	v.colour = colour
	surf.dress(v.body.get_node("Model"), paints(v))


func renumber(v) -> void:
	for l in v.body.find_children("Number*", "Label3D", true, false):
		l.text = str(v.number)


## Coal shows in an open wagon only when there is some.
func show_load(v) -> void:
	for m in v.body.find_children("Load*", "MeshInstance3D", true, false):
		m.visible = not v.load.is_empty()


func _fit_headlamps(v, n: Node3D) -> void:
	for at in v.spec.lamps:
		var lens := MeshInstance3D.new()
		var ball := SphereMesh.new()
		ball.radius = 0.1
		ball.height = 0.08
		ball.radial_segments = 20
		ball.rings = 8
		lens.mesh = ball
		lens.rotation.z = PI / 2.0
		lens.position = at
		var m := StandardMaterial3D.new()
		m.albedo_color = Color("d9dcd4")
		m.roughness = 0.08
		m.emission_enabled = true
		m.emission = Color("ffe0a8")
		m.emission_energy_multiplier = 0.0
		lens.material_override = m
		lens.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		lens.visible = absf(at.x) < v.spec.half + 1.0
		n.add_child(lens)
		v.lenses.append(lens)
	v.headlamp = SpotLight3D.new()
	v.headlamp.spot_range = 75.0
	v.headlamp.spot_angle = 42.0
	v.headlamp.spot_angle_attenuation = 2.4
	v.headlamp.spot_attenuation = 0.8
	v.headlamp.light_color = Color("ffe3b0")
	v.headlamp.visible = false
	n.add_child(v.headlamp)


## Lamps are lit at dusk and under the hill; `dim` is how deep the engine is in the tunnel.
func _light_engine(e, dim: float) -> void:
	var lit := 0.0 if e.wrecked else maxf(smoothstep(0.25, 0.8, evening), dim)
	var back: bool = e.reverser < 0.0
	e.headlamp.visible = lit > 0.01
	e.headlamp.position = e.spec.lamps[1 if back else 0] + Vector3(-0.13 if back else 0.13, 0, 0)
	e.headlamp.rotation = Vector3(-0.07, PI / 2.0 if back else -PI / 2.0, 0)
	e.headlamp.light_energy = lit * lerpf(28.0, 210.0, dim)   # sooty brick gives little back
	for i in 2:
		e.lenses[i].material_override.emission_energy_multiplier = lit * (9.0 if (i == 1) == back else 0.6)


## The white plume that stands over the whistles while they sound.
func _make_whistle_jet(loco: Node3D) -> GPUParticles3D:
	var g := _make_steam(loco)
	g.position = Vector3(-1.62, 4.62, 0)
	g.amount = 60
	g.lifetime = 0.75
	g.emitting = false
	var m: ParticleProcessMaterial = g.process_material
	m.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	m.emission_box_extents = Vector3(0.08, 0.03, 0.46)
	m.spread = 16.0
	m.initial_velocity_min = 5.0
	m.initial_velocity_max = 8.5
	m.damping_min = 5.0
	m.damping_max = 8.0
	m.scale_min = 0.28
	m.scale_max = 0.48
	return g


## Centimetres inside the tunnel from the nearer mouth; negative in the open. Matches the shader.
func depth(p: Vector3, aside := 2.9, beyond := 0.0) -> float:
	if p.z > 0.0 or bore.w <= 0.0:
		return -1.0
	var q := Vector2(p.x - bore.x, p.z)
	var bend := q.x > 0.0
	var along := bore.y * (atan2(-q.y, q.x) - bore.z) if bend else bore.y * (PI / 2.0 - bore.z) - q.x
	if absf((q.length() if bend else -q.y) - bore.y) > aside:
		return -1.0
	return minf(along, bore.w - along) + beyond


## Smoke rolling out under the crown of a tunnel mouth.
func _make_mouths() -> void:
	for p in layout.portals:
		var g := _make_steam(self)
		g.position = Vector3(p[0], 5.0, p[1])
		g.rotation.y = p[2]
		g.amount = 46
		g.lifetime = 5.5
		g.amount_ratio = 0.0
		g.emitting = false
		var m: ParticleProcessMaterial = g.process_material
		m.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
		m.emission_box_extents = Vector3(0.6, 0.6, 1.5)
		m.direction = Vector3(1.0, 0.25, 0.0)
		m.spread = 14.0
		m.initial_velocity_min = 2.2
		m.initial_velocity_max = 4.2
		m.gravity = Vector3(0, 0.9, 0)
		m.damping_min = 0.3
		m.damping_max = 0.7
		m.scale_min = 1.0
		m.scale_max = 2.3
		var shade: StandardMaterial3D = g.draw_pass_1.material
		shade.albedo_color = Color(0.62, 0.61, 0.60)
		mouths.append(g)


func _tunnel_smoke(delta: float) -> void:
	var feed := 0.0
	for e in engines:
		if depth(e.body.global_position) > 2.0:
			feed += 0.05 + 0.42 * e.effort()
	fug = clampf(fug + (feed - 0.10 * fug - 0.012) * delta, 0.0, 1.0)
	for g in mouths:
		g.emitting = fug > 0.03
		g.amount_ratio = clampf(fug * 1.3, 0.05, 1.0)


## A burst of ballast dust, moved to wherever something lands.
func _make_dust() -> GPUParticles3D:
	var p := GPUParticles3D.new()
	p.amount = 60
	p.lifetime = 2.2
	p.one_shot = true
	p.explosiveness = 0.92
	p.emitting = false
	p.local_coords = false
	p.visibility_aabb = AABB(Vector3.ONE * -30.0, Vector3.ONE * 60.0)
	var m := ParticleProcessMaterial.new()
	m.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	m.emission_sphere_radius = 2.0
	m.direction = Vector3.UP
	m.spread = 80.0
	m.initial_velocity_min = 2.0
	m.initial_velocity_max = 9.0
	m.gravity = Vector3(0, -2.0, 0)
	m.damping_min = 3.0
	m.damping_max = 6.0
	m.angle_max = 360.0
	m.scale_min = 1.5
	m.scale_max = 4.5
	var fade := Gradient.new()
	fade.offsets = PackedFloat32Array([0.0, 0.1, 1.0])
	fade.colors = PackedColorArray([Color(1, 1, 1, 0), Color(1, 1, 1, 0.5), Color(1, 1, 1, 0)])
	var ft := GradientTexture1D.new()
	ft.gradient = fade
	m.color_ramp = ft
	p.process_material = m
	var quad := QuadMesh.new()
	var mat := StandardMaterial3D.new()
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	mat.vertex_color_use_as_albedo = true
	mat.albedo_color = Color(0.46, 0.39, 0.30)
	mat.albedo_texture = _puff_texture()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_PER_VERTEX
	quad.material = mat
	p.draw_pass_1 = quad
	add_child(p)
	return p


func _on_crash(at: Vector3, force: float) -> void:
	dust.global_position = at - Vector3.UP * 0.8
	dust.restart()
	shake = maxf(shake, clampf(force / 22.0, 0.2, 1.0))
	sounds.crash(near(at), force, at)


## How loud something is from where the camera stands, in decibels.
func near(at: Vector3) -> float:
	return clampf(-7.0 * log(maxf(cam.position.distance_to(at), 1.0) / 34.0) / log(2.0), -26.0, 3.0) + 6.5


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
	for t in railway.trains:
		for j in t.cars.size():
			_pose(t, j)


func _pose(t, j: int) -> void:
	var car = t.cars[j]
	var p: Array = t.pivots(j)
	var f: Vector2 = p[0]
	var r: Vector2 = p[1]
	var mid := (f + r) / 2.0
	var body := (f - r).angle()
	var place := Transform3D(Basis(Vector3.UP, -body), Vector3(mid.x, plan.rail_top, mid.y))
	# Vehicles lean out of a curve and dip on their springs when they are jolted.
	place.basis = place.basis * Basis(Vector3.RIGHT, _lean(t, j) * car.face) * Basis(Vector3.BACK, -car.shift * car.face * 0.03)
	if car.lift < 1.0:
		var k := smoothstep(0.0, 1.0, car.lift)
		var q: Transform3D = car.lift_from.interpolate_with(place, k)
		q.origin.y = lerpf(car.lift_from.origin.y, place.origin.y, k) + 13.0 * sin(PI * k)
		place = q
	car.body.global_transform = place
	for b in car.bogies.size():
		var at: float = t.origins[j] - car.shift - car.face * car.spec.pivots[b]
		var dir: float = (t.behind(at - 1.2 * car.face) - t.behind(at + 1.2 * car.face)).angle()
		car.bogies[b].rotation.y = -wrapf(dir - body, -PI, PI)
	for w in car.wheels:
		w[0].rotation.z = -car.rolled / w[1]
	if car.rods.is_empty():
		return
	var radius: float = car.spec.driver
	var crank: float = car.spec.crank
	var reach: float = car.spec.rod
	var a: float = car.rolled / radius
	for side in ["L", "R"]:
		# Pins start at the bottom on the left and a quarter turn round on the right.
		var start := Vector2(0, -crank) if side == "L" else Vector2(-crank, 0)
		var pin := start.rotated(-a)
		var rod: Array = car.rods["Coupling" + side]
		rod[0].position = rod[1] + Vector3(pin.x, pin.y, 0)
		var big := Vector2(car.spec.main + pin.x, radius + pin.y)
		var rise: float = car.spec.slide - big.y
		var cross_x := big.x + sqrt(reach * reach - rise * rise)
		var con: Array = car.rods["Connecting" + side]
		con[0].position = Vector3(big.x, big.y, con[1].z)
		con[0].rotation.z = asin(rise / reach)
		var head: Array = car.rods["Crosshead" + side]
		head[0].position = Vector3(cross_x, car.spec.slide, head[1].z)


func _lean(t, j: int) -> float:
	if absf(t.speed) < 2.0:
		return 0.0
	var d: float = t.origins[j]
	var turn: float = t.heading(d + 1.5).angle_to(t.heading(d - 1.5)) / 3.0
	return -clampf(turn * t.speed * t.speed * 0.0062, -0.06, 0.06)


func engine():
	return engines[current]


func choose(i: int) -> void:
	current = i


func throw_points(end: Vector2i) -> void:
	var at := plan.end_pos(end)
	for t in railway.trains:
		for p in t.samples():
			if p.distance_to(at) < 3.0:
				say("A train is standing on those points")
				return
	plan.points[end] = 1 - plan.points[end]
	sounds.clunk()


# --- every frame ----------------------------------------------------------

func _process(delta: float) -> void:
	delta = minf(delta, 0.05)
	_keys(delta)
	railway.step(delta)
	_pose_all()
	for e in engines:
		e.steam.amount_ratio = 0.9 if e.wrecked and e.pressure > 5.0 else clampf(0.12 + e.effort() * 0.9 * clampf(0.3 + absf(e.speed) / 6.0, 0.0, 1.0), 0.05, 1.0)
		# Under the hill the exhaust stays in the tunnel and feeds the smoke at its mouths.
		e.steam.emitting = depth(e.body.to_global(Vector3(e.spec.chimney.x, 0, 0))) < 1.0
	for e in engines:
		var dim := smoothstep(-0.5, 10.0, depth(e.body.global_position))
		var now := Time.get_ticks_msec() * 0.001
		_light_engine(e, dim)
		e.fire.visible = dim > 0.01 and not e.wrecked
		e.fire.light_energy = dim * (30.0 + 5.0 * sin(now * 11.0) * sin(now * 4.3))
		e.whistle.emitting = whistling and e == engine() and not e.wrecked
	_tunnel_smoke(delta)
	gloom = lerpf(gloom, smoothstep(2.0, 16.0, depth(engine().body.global_position)), 1.0 - exp(-delta * 5.0))
	var inside := depth(cam.position) > 0.0 and cam.position.y < 7.0
	for e in engines:
		sounds.run(e, near(e.body.global_position), delta, smoothstep(0.0, 9.0, depth(e.body.global_position)), inside)
	sounds.run_wheels(railway, near, delta)
	rerail_button.visible = railway.is_wrecked()
	hook_tag.visible = not hook.is_empty() and drag == "" and hook[0] in railway.trains and hook[1] < hook[0].cars.size() - 1
	if hook_tag.visible:
		hook_tag.position = cam.unproject_position(_hook_place(hook[0], hook[1])) + Vector2(-hook_tag.size.x / 2.0, -52)
	var goal := 1.0 if evening_on else 0.0
	if evening != goal or delta == 0.0:
		evening = move_toward(evening, goal, delta * 0.45)
		_apply_evening()
	elif sun.light_color == Color.WHITE:
		_apply_evening()
	_place_camera(delta)
	if save_in > 0.0:
		save_in -= delta
		if save_in <= 0.0:
			save_now()
	else:
		save_in = 25.0
	note_time -= delta
	note.visible = note_time > 0.0


func _place_camera(delta: float) -> void:
	var e = engine()
	var loco: Node3D = e.body
	var nose := Vector2(loco.global_position.x, loco.global_position.z)
	var middle := loco.global_position + Vector3.UP * 1.8
	if e.train and e.lift >= 1.0:   # look a little way back along the train
		var o: float = e.train.origins[e.train.cars.find(e)]
		var m: Vector2 = e.train.behind(clampf(e.train.length * 0.5, o - 12.0, o + 12.0))
		middle = Vector3(m.x, 2.6, m.y)
	var target := focus
	var eye: Vector3
	var fov := 32.0
	match VIEWS[view]:
		"Follow":
			focus = focus.lerp(middle, 1.0 - exp(-delta * 5.0))
			target = focus
			eye = target + _orbit()
		"Lineside":
			var best := spot
			for i in SPOTS.size():
				if _spot_cost(i, nose) < _spot_cost(best, nose) - (14.0 if i != spot else 0.0):
					best = i
			spot = best
			eye = SPOTS[spot]
			target = loco.global_position + Vector3.UP * 2.0
			fov = clampf(rad_to_deg(2.0 * atan(9.5 / eye.distance_to(target))), 14.0, 48.0)
		"Footplate":
			# Leaning out of the cab, looking along the boiler.
			var node := loco
			var side := 1.0 if e.reverser >= 0.0 else -1.0
			eye = node.to_global(e.spec.eye)
			target = node.to_global(e.spec.eye + Vector3(14.0 * side, -1.0, 0))
			fov = 58.0
		_:
			eye = target + _orbit()
	if shake > 0.0:
		shake = maxf(0.0, shake - delta * 1.1)
		var j := shake * shake * eye.distance_to(target) * 0.012
		eye += Vector3(randf_range(-j, j), randf_range(-j, j), randf_range(-j, j))
	cam.near = 0.1 if VIEWS[view] == "Footplate" else 0.4   # the tunnel wall passes very close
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
	var t = engine()
	var turn := 0.0
	if Input.is_key_pressed(KEY_UP): turn += 1.0
	if Input.is_key_pressed(KEY_DOWN): turn -= 1.0
	if turn != 0.0:
		t.regulator = clampf(t.regulator + turn * delta * 0.5, 0.0, 1.0)
	if Input.is_key_pressed(KEY_SPACE):
		t.regulator = move_toward(t.regulator, 0.0, delta * 3.0)
		t.brake = move_toward(t.brake, 1.0, delta * 2.0)
		space_brake = true
	elif space_brake:
		t.brake = 0.0
		space_brake = false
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
	if builder.open and builder.input(e):
		return
	if e is InputEventMouseButton:
		if e.button_index == MOUSE_BUTTON_LEFT:
			if e.pressed:
				press_at = e.position
				_find_hook(e.position)
			elif e.position.distance_to(press_at) < 6.0 and not hook.is_empty():
				uncouple(hook[0], hook[1])
		match e.button_index:
			MOUSE_BUTTON_LEFT, MOUSE_BUTTON_RIGHT when e.button_index == MOUSE_BUTTON_RIGHT or not builder.open:
				drag = "orbit" if e.pressed else ""
			MOUSE_BUTTON_MIDDLE:
				drag = "pan" if e.pressed else ""
			MOUSE_BUTTON_WHEEL_UP:
				distance = maxf(distance * 0.9, 11.0)
			MOUSE_BUTTON_WHEEL_DOWN:
				distance = minf(distance * 1.1, 260.0)
	elif e is InputEventMouseMotion:
		if not builder.open:
			_find_hook(e.position)
		if drag == "orbit":
			yaw -= e.relative.x * 0.005
			pitch = clampf(pitch + e.relative.y * 0.004, 0.03, 1.45)
		elif drag == "pan":
			if view != 0:
				set_view(0)
			_pan(-e.relative * distance * 0.0007)
	elif e is InputEventMagnifyGesture:
		distance = clampf(distance / e.factor, 11.0, 260.0)
	elif e is InputEventKey and e.keycode == KEY_H and not e.echo:
		blow(e.pressed)
	elif e is InputEventKey and e.pressed and not e.echo:
		match e.keycode:
			KEY_R: reverse()
			KEY_C: set_view((view + 1) % VIEWS.size())
			KEY_L: toggle_evening()
			KEY_X: _uncouple_engine()
			KEY_T: railway.rerail()
			KEY_K: toggle_crashes()
			KEY_B: toggle_build()
			KEY_LEFT: _notch(-0.2)
			KEY_RIGHT: _notch(0.2)
			KEY_TAB: choose((current + 1) % engines.size())
			KEY_U: ui.visible = not ui.visible


func reverse() -> void:
	var t = engine()
	if t.speed != 0.0:
		say("Stop before changing direction")
		return
	t.reverser = -signf(t.reverser) if t.reverser != 0.0 else 1.0
	sounds.notch()


func _notch(by: float) -> void:
	var t = engine()
	var to := clampf(snappedf(t.reverser + by, 0.2), -1.0, 1.0)
	if to != t.reverser:
		t.reverser = to
		sounds.notch()


# --- couplings ------------------------------------------------------------

func _hook_place(t, i: int) -> Vector3:
	var p: Vector2 = t.behind(t.origins[i] + t.cars[i].behind())
	return Vector3(p.x, plan.rail_top + 1.3, p.y)


## Is the pointer over a coupling?
func _find_hook(at: Vector2) -> void:
	hook = []
	var best := 20.0
	for t in railway.trains:
		if t.held:
			continue
		for i in t.cars.size() - 1:
			if _fixed(t, i):
				continue
			var p := _hook_place(t, i)
			if cam.is_position_behind(p):
				continue
			var d := cam.unproject_position(p).distance_to(at)
			if d < best:
				best = d
				hook = [t, i]


## An engine and its tender stay together.
func _fixed(t, i: int) -> bool:
	var a = t.cars[i]
	var b = t.cars[i + 1]
	return a.spec.get("with", "") == b.kind and a.face > 0 or b.spec.get("with", "") == a.kind and b.face < 0


func uncouple(t, i: int) -> void:
	if not t in railway.trains or i >= t.cars.size() - 1:
		return
	if absf(t.speed) > 3.0:
		say("Slow down before uncoupling")
		return
	sounds.clash(_hook_place(t, i), near(_hook_place(t, i)), 1.5)
	railway.trains.append(t.cut(i))
	hook = []
	say("Uncoupled")


## Cut the engine off from whatever it is hauling.
func _uncouple_engine() -> void:
	var e = engine()
	if e.wrecked or e.train.cars.size() < 2:
		say("Nothing is coupled to this engine")
		return
	var i: int = e.train.cars.find(e)
	for k in [i, i - 1, i + 1, i - 2]:
		if k >= 0 and k < e.train.cars.size() - 1 and not _fixed(e.train, k):
			uncouple(e.train, k)
			return
	say("Nothing is coupled to this engine")


func toggle_crashes() -> void:
	railway.derailing = not railway.derailing
	crash_button.text = "Crashes on" if railway.derailing else "Crashes off"


func blow(on: bool) -> void:
	whistling = on
	sounds.whistle(on, engine())


func set_view(i: int) -> void:
	view = i
	if VIEWS[view] == "Follow":
		distance = minf(distance, 48.0)
	view_button.text = VIEWS[view] + (" camera" if view < 2 else "")


func toggle_evening() -> void:
	evening_on = not evening_on
	light_button.text = "Evening" if evening_on else "Daylight"


func say(text: String) -> void:
	note.text = text
	note_time = 3.0


# --- controls on screen ---------------------------------------------------

func _build_ui() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)
	ui = Control.new()
	ui.set_anchors_preset(Control.PRESET_FULL_RECT)
	ui.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var th := Theme.new()
	th.default_font = preload("res://assets/fonts/Cabin.ttf")
	th.default_font_size = 20
	th.set_color("font_color", "Label", Color("f2ead6"))
	ui.theme = th
	layer.add_child(ui)

	for what in ["frame", "cab"]:
		var c := Console.new()
		c.setup(self, what)
		ui.add_child(c)
		consoles.append(c)
		c.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT if what == "frame" else Control.PRESET_BOTTOM_RIGHT, Control.PRESET_MODE_KEEP_SIZE)
		c.position.x += 14.0 if what == "frame" else -14.0

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	ui.add_child(row)
	view_button = _plate(row, "Orbit camera", func(): set_view((view + 1) % VIEWS.size()))
	light_button = _plate(row, "Daylight", toggle_evening)
	crash_button = _plate(row, "Crashes on", toggle_crashes)
	rerail_button = _plate(ui, "Re-rail", railway.rerail)
	rerail_button.position = Vector2(18, 86)
	rerail_button.visible = false
	hook_tag = Label.new()
	hook_tag.text = "Uncouple"
	hook_tag.add_theme_stylebox_override("normal", enamel(10))
	hook_tag.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ui.add_child(hook_tag)
	var left := HBoxContainer.new()
	left.add_theme_constant_override("separation", 10)
	left.position = Vector2(18, 18)
	ui.add_child(left)
	build_button = _plate(left, "Build", toggle_build)
	builder.build_ui(ui)
	row.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT, Control.PRESET_MODE_MINSIZE, 18)
	row.grow_horizontal = Control.GROW_DIRECTION_BEGIN

	note = Label.new()
	note.add_theme_stylebox_override("normal", enamel(16))
	note.add_theme_font_size_override("font_size", 24)
	ui.add_child(note)
	note.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	note.grow_horizontal = Control.GROW_DIRECTION_BOTH
	note.position.y = 26
	note.visible = false


## An engraved brass plate that works as a button.
func _plate(parent: Node, text: String, action: Callable, width := 196) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(width, 56)
	b.focus_mode = Control.FOCUS_NONE
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	for state in [["normal", 1.0], ["hover", 1.14], ["pressed", 0.82]]:
		var s := StyleBoxTexture.new()
		s.texture = preload("res://assets/ui/plate.png")
		s.set_texture_margin_all(20)
		s.modulate_color = Color(state[1], state[1], state[1])
		s.set_content_margin_all(12)
		s.content_margin_left = 22
		s.content_margin_right = 22
		b.add_theme_stylebox_override(state[0], s)
	for c in ["font_color", "font_hover_color", "font_pressed_color"]:
		b.add_theme_color_override(c, Color("2a1b0a"))
	b.pressed.connect(action)
	parent.add_child(b)
	return b


func toggle_build() -> void:
	builder.set_open(not builder.open)
	build_button.text = "Drive" if builder.open else "Build"
	for c in consoles:
		c.visible = not builder.open
	if builder.open:
		set_view(0)
		pitch = maxf(pitch, 0.75)
		distance = maxf(distance, 75.0)


## Varnished board, for trays and cabinets.
func timber(pad: float) -> StyleBoxTexture:
	var s := StyleBoxTexture.new()
	s.texture = preload("res://assets/ui/timber.png")
	s.set_texture_margin_all(22)
	s.set_content_margin_all(pad + 8)
	return s


## A printed catalogue card.
func paper(b: Button) -> void:
	for state in [["normal", Color("e9dfc6")], ["hover", Color("f6eed9")], ["pressed", Color("d8c9a4")]]:
		var s := StyleBoxFlat.new()
		s.bg_color = state[1]
		s.border_color = Color("8a744c")
		s.set_border_width_all(1)
		s.set_corner_radius_all(3)
		s.set_content_margin_all(6)
		s.shadow_color = Color(0, 0, 0, 0.4)
		s.shadow_size = 3
		b.add_theme_stylebox_override(state[0], s)
	for c in ["font_color", "font_hover_color", "font_pressed_color"]:
		b.add_theme_color_override(c, Color("2b2115"))


## Vitreous enamel, as on a station sign.
func enamel(pad: float) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = Color("173a2c")
	s.border_color = Color("e9e1c8")
	s.set_border_width_all(2)
	s.set_corner_radius_all(5)
	s.set_expand_margin_all(2)
	s.set_content_margin_all(pad)
	s.content_margin_top = pad * 0.6
	s.content_margin_bottom = pad * 0.6
	s.shadow_color = Color(0, 0, 0, 0.45)
	s.shadow_size = 6
	return s
