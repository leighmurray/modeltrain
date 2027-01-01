extends Node3D
## The seasons and the weather. Everything here is a handful of numbers that drift slowly towards
## what the time of year and the sky call for; the shaders read them and do the rest.

const Vehicle = preload("res://scripts/vehicle.gd")
const SEASONS := ["Spring", "Summer", "Autumn", "Winter"]
const SKIES := ["Fine", "Mist", "Wet", "Storm"]
const SEASON := 360.0         # seconds that one lasts, when they are left to turn
# What the sky is likely to do in each, when it is left to itself.
# (Mist only comes when it is asked for.)
const LIKELY := [[0, 0, 2, 0, 2], [0, 0, 0, 0, 2, 3], [0, 0, 2, 0, 3, 0], [0, 2, 2, 0, 0]]

var game
var season := 1
var turning := true           # do the seasons follow one another?
var age := 0.0                # seconds into this one
var sky := 0
var changing := true          # does the weather please itself?
var next := 90.0
# where things stand now, each from 0 to 1
var snow := 0.0
var wet := 0.0
var autumn := 0.0
var bare := 0.0
var bloom := 0.0
var cloud := 0.0
var mist := 0.0
var fall := 0.0               # how hard it is raining or snowing
var gale := 0.0
var flash := 0.0
var thunder := 12.0
var drops: MultiMeshInstance3D
var stuff: ShaderMaterial
var told := {}


func setup(g) -> void:
	game = g
	stuff = ShaderMaterial.new()
	stuff.shader = preload("res://shaders/falling.gdshader")
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = QuadMesh.new()
	mm.instance_count = 6000 if g.web else 9000
	for i in mm.instance_count:
		mm.set_instance_transform(i, Transform3D())
	drops = MultiMeshInstance3D.new()
	drops.multimesh = mm
	drops.material_override = stuff
	drops.custom_aabb = AABB(Vector3(-2000, -50, -2000), Vector3(4000, 800, 4000))
	drops.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	drops.visible = false
	add_child(drops)
	if OS.has_environment("MODELTRAIN_TEST"):
		turning = false
		changing = false


func to_dict() -> Dictionary:
	return {"season": season, "turning": turning, "age": age, "sky": sky, "changing": changing}


func from_dict(d: Dictionary) -> void:
	for k in d:
		set(k, d[k])
	if changing and sky == 1:
		sky = 0
	settle()


## Straight to how it should be, without the slow change.
func settle() -> void:
	_drift(1000.0)
	_tell()


func season_text() -> String:
	return "Turning" if turning else SEASONS[season]


func sky_text() -> String:
	if changing:
		return "Changing"
	return ["Fine", "Mist", "Snow", "Blizzard"][sky] if season == 3 else ["Fine", "Mist", "Rain", "Storm"][sky]


## Spring, summer, autumn, winter, and then let them turn by themselves.
func next_season() -> void:
	if turning:
		turning = false
		season = 0
	elif season == 3:
		turning = true
	else:
		season += 1
	age = 0.0


func next_sky() -> void:
	if changing:
		changing = false
		sky = 0
	elif sky == 3:
		changing = true
		next = 5.0
	else:
		sky += 1


func run(delta: float) -> void:
	if turning:
		age += delta
		if age > SEASON:
			age = 0.0
			season = (season + 1) % 4
			game.changed()
	if changing:
		next -= delta
		if next < 0.0:
			next = randf_range(70.0, 190.0)
			sky = LIKELY[season].pick_random()
	_drift(delta)
	_tell()
	_drop()
	_lightning(delta)
	var under: bool = game.eye_inside()
	game.sounds.weather(fall * (0.0 if season == 3 else 1.0), maxf(gale, 0.25 * fall + 0.12 * snow), under, delta)
	Vehicle.rail_grip = 1.0 - 0.08 * wet - 0.12 * snow


func _drift(delta: float) -> void:
	var winter := season == 3
	var falling: float = [0.0, 0.0, 0.62, 1.0][sky]
	fall = move_toward(fall, falling, delta / 5.0)
	cloud = move_toward(cloud, [0.0, 0.55, 0.75, 1.0][sky], delta / 7.0)
	mist = move_toward(mist, [0.0, 1.0, 0.03, 0.05][sky] + (0.03 if winter and falling > 0.0 else 0.0), delta / 9.0)
	gale = move_toward(gale, [0.05, 0.0, 0.25, 1.0][sky], delta / 5.0)
	# left to turn by themselves, the seasons come on little by little; one that is picked comes at once
	var slow := delta / 6.0 if turning else delta
	# snow lies all winter and deepens as it falls; it goes with the spring
	snow = move_toward(snow, (1.0 if falling > 0.0 else maxf(0.72, minf(snow, 0.95))) if winter else 0.0, slow / (22.0 if winter else 16.0))
	wet = move_toward(wet, 1.0 if falling > 0.0 and not winter else 0.0, delta / (7.0 if falling > 0.0 else 26.0))
	autumn = move_toward(autumn, 1.0 if season == 2 or winter and bare < 1.0 else 0.0, slow / 14.0)
	bare = move_toward(bare, 1.0 if winter else (0.35 if season == 2 and autumn >= 1.0 else 0.0), slow / 14.0)
	bloom = move_toward(bloom, 1.0 if season == 0 and snow < 0.3 else 0.0, slow / 14.0)


## Let the shaders and the light know, if anything has moved.
func _tell() -> void:
	var now := {"season_snow": snow, "season_wet": wet, "season_autumn": autumn, "season_bare": bare, "season_bloom": bloom}
	for k in now:
		if told.get(k, -1.0) != now[k]:
			RenderingServer.global_shader_parameter_set(k, now[k])
	now["cloud"] = cloud
	now["mist"] = mist
	now["flash"] = flash
	if told != now:
		told = now
		game._apply_evening()


func _drop() -> void:
	var leaves := season == 2 and fall < 0.05 or season == 3 and bare < 1.0 and fall < 0.05
	var much := fall if fall > 0.05 else (0.035 + 0.05 * gale if leaves else 0.0)
	drops.visible = much > 0.0 and not (game.eye_inside())
	if not drops.visible:
		return
	var eye: Vector3 = game.cam.position
	var ahead: Vector3 = -game.cam.global_basis.z
	# what the camera is looking at, on the table or as far off as will matter
	var far := clampf(eye.y / maxf(-ahead.y, 0.08), 20.0, 420.0)
	var at := eye + ahead * minf(far, 420.0) * 0.8
	var r: Rect2 = game.land.bounds()
	stuff.set_shader_parameter("kind", 2 if leaves else (1 if season == 3 else 0))
	stuff.set_shader_parameter("amount", much)
	stuff.set_shader_parameter("centre", Vector3(at.x, 0, at.z))
	stuff.set_shader_parameter("reach", clampf(far * 0.5, 22.0, 240.0))
	stuff.set_shader_parameter("wind", Vector2(6.0, 2.5) + Vector2(30.0, 9.0) * gale if season != 3 else Vector2(1.5, 0.6) + Vector2(9.0, 3.0) * gale)
	stuff.set_shader_parameter("bounds", Vector4(r.position.x, r.position.y, r.end.x, r.end.y))
	stuff.set_shader_parameter("light", Vector3.ONE * lerpf(0.95, 0.16, smoothstep(0.0, 1.0, game.evening)))


## Now and then in a storm, a single soft flash and, a little later, the thunder.
func _lightning(delta: float) -> void:
	flash = maxf(0.0, flash - delta * 2.2)
	if sky != 3 or season == 3 or fall < 0.8:
		return
	thunder -= delta
	if thunder < 0.0:
		thunder = randf_range(11.0, 26.0)
		flash = 1.0
		get_tree().create_timer(randf_range(0.6, 2.4)).timeout.connect(func(): game.sounds.thunder())
