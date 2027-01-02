extends Control
## Real, modelled controls on screen. The levers are gripped and swung with the mouse or a
## finger, and the needles read the train. `kind` is "cab" (driver) or "frame" (signal box).

const PX_PER_UNIT := 21.0
const DIAL_SWEEP := deg_to_rad(270.0)
const FONT := preload("res://assets/fonts/Cabin.ttf")
const Diagram = preload("res://scripts/diagram.gd")

# Lever travel in radians from upright, clockwise. "from"/"to" are its lowest and highest values.
const LEVERS := {
	"Regulator": {"a0": -0.80, "a1": 0.80, "from": 0.0, "to": 1.0, "reach": 6.4, "grip": 1.3, "help": "Regulator   Up / Down"},
	"Reverser": {"a0": -0.41, "a1": 0.41, "from": -1.0, "to": 1.0, "reach": 12.4, "grip": 1.3, "help": "Reverser   Left / Right"},
	"Brake": {"a0": -1.05, "a1": 1.05, "from": 0.0, "to": 1.0, "reach": 3.5, "grip": 1.4, "help": "Vacuum brake   Space"},
}

# A diesel has a desk instead, with shorter levers on it.
const DESK_LEVERS := {
	"Regulator": {"a0": -0.85, "a1": 0.85, "from": 0.0, "to": 1.0, "reach": 7.4, "grip": 1.3, "help": "Throttle   Up / Down"},
	"Reverser": {"a0": -0.6, "a1": 0.6, "from": -1.0, "to": 1.0, "reach": 6.8, "grip": 1.3, "help": "Direction   Left / Right"},
	"Brake": {"a0": -1.05, "a1": 1.05, "from": 0.0, "to": 1.0, "reach": 3.5, "grip": 1.4, "help": "Vacuum brake   Space"},
}
const DESK_HELP := {"Whistle": "Horn   hold to sound, or H", "Start": "Start the engine", "Stop": "Stop the engine"}

# Every kind of engine has a cab of its own. "wear" swaps one surface for another or gives it a new
# colour; "steam", "speed" and "brake" turn the engine's own figures into what its dials show.
const CABS := {
	"loco": {},
	"saddle": {"wear": {"CabBlack": ["CabBlack", "4b4a3d"], "CabBrass": ["CabSteel", "8d8a84"], "CabCopper": ["CabSteel", "77736d"], "CabWood": ["CabWood", "5e4632"]},
		"steam": [0.75, 200.0], "speed": [1.0, 100.0], "brake": [1.0, 30.0]},
	"express": {"wear": {"CabBlack": ["CabWood", "6a3420"], "CabWood": ["CabWood", "2a1a14"]},
		"steam": [1.0, 250.0], "speed": [1.0, 100.0], "brake": [1.0, 30.0]},
	"hall": {"wear": {"CabBlack": ["CabBlack", "1d2a22"], "CabWood": ["CabWood", "7a2f20"]}, "dials": "express",
		"steam": [1.0, 250.0], "speed": [1.0, 100.0], "brake": [1.0, 30.0]},
	"allegheny": {"wear": {"CabBlack": ["CabBlack", "59615a"], "CabBrass": ["CabSteel", "a4a7a8"], "CabWood": ["CabBlack", "8e1f16"], "Groove": ["White", ""]},
		"steam": [1.3, 350.0], "speed": [0.6214, 80.0], "brake": [90.0 / 21.0, 120.0],
		"words": {"REGULATOR": "THROTTLE", "REVERSER": "REVERSE"}, "help": {"Regulator": "Throttle   Up / Down", "Reverser": "Reverse   Left / Right", "Brake": "Air brake   Space"}},
	"shunter": {"wear": {"CabBlack": ["CabBlack", "6d746c"], "CabBrass": ["CabSteel", "a4a7a8"], "CabCopper": ["CabSteel", "77736d"], "CabWood": ["CabBlack", "1b1c1d"]}, "dials": "diesel", "help": DESK_HELP},
	"port_diesel": {"wear": {"CabBlack": ["CabBlack", "5b6268"], "CabBrass": ["CabSteel", "a4a7a8"], "CabCopper": ["CabSteel", "77736d"], "CabWood": ["CabBlack", "1b1c1d"]}, "dials": "diesel", "help": DESK_HELP},
	"railcar": {"wear": {"CabBlack": ["CabWood", "8a5a34"], "CabBrass": ["CabSteel", "c3c6c8"], "CabCopper": ["CabSteel", "a4a7a8"], "CabWood": ["CabBlack", "1d1e20"]}, "dials": "diesel", "help": DESK_HELP},
}

var game
var kind := "cab"
var centre := Vector2(0.1, 5.2)   # what the camera looks at, in model units
var span := Vector2(47.6, 16.6)
var port: SubViewport
var picture: TextureRect
var cam: Camera3D
var key_light: SpotLight3D
var glow_light: OmniLight3D
var tube: MeshInstance3D      # the water in the gauge glass
var env: Environment
var model: Node3D
var sets := {}               # the backhead of a steam engine and the desk of a diesel, each with its own parts
var levers := LEVERS
var parts := {}
var rest := {}
var held := ""
var hover := ""
var grab_offset := 0.0
var shown := {}
var labels := {}
var words := {}              # lettering on the panel, by what it says on the tank engine
var faces := {}              # the three dials
var extras := {}             # small dials that only some engines have
var hands: Array = []        # of the clock
var cab := ""                # whose cab is shown, and in what paint
var look := {}
var tip: Label
var plan_port: SubViewport
var diagram: Diagram
var plan_quad: MeshInstance3D


func setup(g, what: String) -> void:
	game = g
	kind = what
	if kind == "frame":
		centre = Vector2(0, 8.25)
		span = Vector2(20.4, 10.6)
	custom_minimum_size = span * PX_PER_UNIT
	size = custom_minimum_size
	mouse_filter = Control.MOUSE_FILTER_PASS


func _ready() -> void:
	port = SubViewport.new()
	port.own_world_3d = true
	port.transparent_bg = true
	port.msaa_3d = Viewport.MSAA_4X
	port.positional_shadow_atlas_size = 2048
	port.render_target_update_mode = SubViewport.UPDATE_ONCE
	add_child(port)
	picture = TextureRect.new()
	picture.set_anchors_preset(Control.PRESET_FULL_RECT)
	picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	picture.texture = port.get_texture()
	picture.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(picture)

	env = Environment.new()
	env.background_mode = Environment.BG_CLEAR_COLOR
	# its own, not the room's: two views that light one sky differently redraw it over each other, and it flickers
	env.sky = game.env.sky.duplicate()
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_AGX
	env.sky_rotation = Vector3(0, 2.2, 0)
	var we := WorldEnvironment.new()
	we.environment = env
	port.add_child(we)
	cam = Camera3D.new()
	cam.fov = 15.0
	cam.near = 5.0
	cam.far = 200.0
	port.add_child(cam)
	var d := span.y / 2.0 / tan(deg_to_rad(cam.fov / 2.0))
	var look := Vector3(centre.x, centre.y, 0.6)
	cam.look_at_from_position(look + Vector3(0, sin(0.10), cos(0.10)) * d, look)
	key_light = SpotLight3D.new()
	key_light.position = Vector3(centre.x - 16.0, 34.0, 34.0)
	key_light.spot_range = 90.0
	key_light.spot_angle = 42.0
	key_light.spot_attenuation = 0.4
	key_light.light_size = 1.5
	key_light.shadow_enabled = true
	key_light.shadow_bias = 0.6
	key_light.shadow_normal_bias = 4.0
	key_light.shadow_blur = 1.5
	port.add_child(key_light)
	key_light.look_at_from_position(key_light.position, look)
	glow_light = OmniLight3D.new()   # firelight in the cab, or the signalman's lamp
	glow_light.position = Vector3(centre.x, 12.0 if kind == "frame" else 1.0, 9.0)
	glow_light.omni_range = 34.0
	glow_light.light_color = Color("ff9a4d") if kind == "cab" else Color("ffd08a")
	port.add_child(glow_light)

	if kind == "cab":
		_fetch("desk_controls")
		_dress_desk()
		_keep("desk")
		model.visible = false
		_fetch("cab_controls")
		_dress_cab()
		_keep("steam")
	elif kind == "motor":
		_dress_motor()
	else:
		_fetch("lever_frame")
		_dress_frame()
	tip = Label.new()
	tip.add_theme_stylebox_override("normal", game.enamel(8))
	tip.add_theme_font_size_override("font_size", 16)
	tip.visible = false
	tip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(tip)
	resized.connect(_fit)
	get_tree().root.size_changed.connect(_fit)
	mouse_exited.connect(func(): hover = "")
	_fit()


## For the motorman's: see `motor.gd`.
func _dress_motor() -> void:
	pass


func _fetch(name: String) -> void:
	model = load("res://assets/models/%s.glb" % name).instantiate()
	game.surf.dress(model)
	port.add_child(model)
	for v in ["parts", "rest", "labels", "words", "faces"]:
		set(v, {})
	for m in model.find_children("*", "MeshInstance3D", true, false):
		var id := String(m.name)
		if id.right(3).is_valid_int() and id.length() > 4:      # Blender numbers the second of a name: Regulator_001
			id = id.left(-4)
		parts[id] = m
		rest[id] = m.position


func _keep(name: String) -> void:
	sets[name] = {"model": model, "parts": parts, "rest": rest, "labels": labels, "words": words, "faces": faces}


## Sit down at the backhead or at the desk.
func _sit(name: String) -> void:
	model.visible = false
	for v in sets[name]:
		set(v, sets[name][v])
	model.visible = true
	levers = DESK_LEVERS if name == "desk" else LEVERS
	shown.clear()
	held = ""
	hover = ""


## Render at the true pixel size of the window, however the interface is scaled.
func _fit() -> void:
	var k := clampf(get_tree().root.get_final_transform().get_scale().x, 0.25, 2.5)
	port.size = Vector2i(size * k)


func _text(words: String, at: Vector3, height: float, colour: Color, parent: Node3D = null) -> Label3D:
	var l := Label3D.new()
	l.text = words
	l.font = FONT
	l.font_size = 96
	l.pixel_size = height / 96.0
	l.outline_size = 0
	l.modulate = colour
	l.position = at
	(parent if parent else model).add_child(l)
	return l


const DIALS := [["steam", 2.2, 7.5, 2.45], ["speed", 8.3, 7.9, 3.05], ["vacuum", 14.4, 7.5, 2.45]]


func _dress_desk() -> void:
	_glaze(DIALS + [["air", 5.1, 11.75, 0.95], ["gear", 1.7, 1.1, 1.75], ["fuel", 15.0, 1.1, 1.75]])
	var white := Color("e9e3d2")
	for row in [["DIRECTION", -18.0, -1.9], ["THROTTLE", -6.6, -1.9], ["BRAKE", 20.2, -1.9], ["HORN", -12.4, 2.05], ["START", -13.5, -1.9], ["STOP", -11.3, -1.9], ["OFF", 18.05, 2.5], ["ON", 22.45, 1.6]]:
		words[row[0]] = _text(row[0], Vector3(row[1], row[2], 0.16), 0.66, white)
	for row in [["BACK", -18.0, 1.3, 3.85, -0.87], ["N", -18.0, 1.3, 3.85, -0.17], ["FORE", -18.0, 1.3, 3.85, 0.87], ["IDLE", -6.6, 2.2, 4.3, -1.1], ["FULL", -6.6, 2.2, 4.3, 1.1]]:
		var l := _text(row[0], Vector3(row[1] + row[3] * sin(row[4]), row[2] + row[3] * cos(row[4]), 0.38), 0.62, white)
		l.rotation.z = -row[4]
		words[row[0]] = l
	labels.name = _text("", Vector3(8.3, 1.02, 0.37), 0.80, Color("f0cf86"))
	labels.sub = _text("CHANGE ENGINE", Vector3(8.3, 0.0, 0.37), 0.50, Color("f0cf86"))


func _glaze(rows: Array) -> void:
	for row in rows:
		var face := MeshInstance3D.new()
		var quad := QuadMesh.new()
		quad.size = Vector2.ONE * row[3] * 1.86
		face.mesh = quad
		var m := StandardMaterial3D.new()
		m.albedo_texture = load("res://assets/ui/dial_%s.png" % row[0])
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
		m.roughness = 0.35
		m.albedo_color = Color(0.80, 0.78, 0.74)
		face.material_override = m
		face.position = Vector3(row[1], row[2], 0.52)
		model.add_child(face)
		faces[row[0]] = m
		var glass := MeshInstance3D.new()
		glass.mesh = quad.duplicate()
		var g := StandardMaterial3D.new()
		g.albedo_texture = m.albedo_texture
		g.albedo_color = Color(0, 0, 0, 0.05)
		g.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		g.roughness = 0.03
		g.metallic_specular = 1.0
		glass.material_override = g
		glass.position = Vector3(row[1], row[2], 0.82)
		glass.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		model.add_child(glass)


func _dress_cab() -> void:
	_glaze(DIALS)
	# the gauge glass: how much water there is, as high as it stands in the tube
	var back_ := MeshInstance3D.new()
	back_.mesh = BoxMesh.new()
	back_.mesh.size = Vector3(1.15, 4.3, 0.1)
	back_.position = Vector3(13.35, 0.95, 0.1)
	back_.material_override = game.surf.get_material("CabBrass")
	model.add_child(back_)
	for row in [["White", 0.62, 3.4, 0.17], ["BoatBlue", 0.42, 3.4, 0.30]]:
		var bar := MeshInstance3D.new()
		bar.mesh = BoxMesh.new()
		bar.mesh.size = Vector3(row[1], row[2], 0.12)
		bar.position = Vector3(13.35, 0.95, row[3])
		bar.material_override = game.surf.get_material(row[0])
		model.add_child(bar)
		if row[0] == "BoatBlue":
			tube = bar
	for y in [-0.95, 2.85]:
		var nut := MeshInstance3D.new()
		nut.mesh = CylinderMesh.new()
		nut.mesh.top_radius = 0.42
		nut.mesh.bottom_radius = 0.42
		nut.mesh.height = 0.5
		nut.mesh.radial_segments = 6
		nut.position = Vector3(13.35, y, 0.32)
		nut.material_override = game.surf.get_material("CabBrass")
		model.add_child(nut)
	var white := Color("e9e3d2")
	for row in [["REVERSER", -20.9, -1.9], ["WHISTLE", -12.4, -1.9], ["REGULATOR", -6.6, -1.9], ["BRAKE", 16.2, -1.9],
			["OFF", 16.4, 2.3], ["ON", 22.4, 1.2], ["B", -21.9, 3.3], ["F", -14.1, 3.3], ["WATER", 13.0, -1.9]]:
		words[row[0]] = _text(row[0], Vector3(row[1], row[2], 0.16), 0.66, white)
	for row in [["SHUT", -10.0], ["OPEN", -3.2]]:
		_text(row[0], Vector3(row[1], 5.3, 0.5), 0.70, white).outline_size = 20
	labels.name = _text("", Vector3(8.3, 1.02, 0.37), 0.80, Color("f0cf86"))
	labels.sub = _text("CHANGE ENGINE", Vector3(8.3, 0.0, 0.37), 0.50, Color("f0cf86"))
	for row in [["OnlyExpress", "clock", 11.4], ["OnlyAllegheny", "small_a", 5.2], ["OnlyAllegheny", "small_b", 11.4]]:
		var face := MeshInstance3D.new()
		face.mesh = QuadMesh.new()
		face.mesh.size = Vector2.ONE * 1.15 * 1.86
		var m := StandardMaterial3D.new()
		m.albedo_texture = load("res://assets/ui/dial_%s.png" % row[1])
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
		m.roughness = 0.35
		m.albedo_color = Color(0.80, 0.78, 0.74)
		face.material_override = m
		parts[row[0]].add_child(face)
		face.position = Vector3(row[2], 11.35, 0.52)
		for long in ([0.8, 0.52] if row[1] == "clock" else [0.78]):
			var hand := Node3D.new()
			hand.position = Vector3(row[2], 11.35, 0.58)
			parts[row[0]].add_child(hand)
			var bar := MeshInstance3D.new()
			bar.mesh = BoxMesh.new()
			bar.mesh.size = Vector3(0.09, long, 0.03)
			bar.position.y = long * 0.36
			bar.material_override = game.surf.get_material("Groove" if row[1] == "clock" else "White")
			hand.add_child(bar)
			if row[1] == "clock":
				hands.append(hand)
			else:
				extras[row[1]] = hand


## Fit the panel out as the cab of the engine being driven.
func _refit(t) -> void:
	cab = t.kind + t.colour
	if sets[("desk" if t.is_diesel else "steam")].model != model:
		_sit("desk" if t.is_diesel else "steam")
	if t.is_diesel:                       # the railcar has a wheel where the shunter has a lever
		var wheel: bool = t.kind == "railcar"
		var both: Array = [rest.get("lever", parts.Regulator), parts.ThrottleWheel]
		rest.lever = both[0]
		parts.Regulator = both[1 if wheel else 0]
		both[0].visible = not wheel
		both[1].visible = wheel
	look = CABS.get(t.kind, {})
	var wear: Dictionary = look.get("wear", {}).duplicate()
	wear["PlateRed"] = ["PlateRed", t.colour]               # its name on its own paint
	for id in parts:
		var m: MeshInstance3D = parts[id]
		if rest.has("lever") and id == "ThrottleWheel":      # both of them
			_wear(rest.lever, wear)
		if id.begins_with("Only"):
			m.visible = id.to_lower() == "only" + t.kind
		_wear(m, wear)
	for id in faces:
		var file := "res://assets/ui/dial_%s_%s.png" % [id, look.get("dials", t.kind)]
		faces[id].albedo_texture = load(file if ResourceLoader.exists(file) else "res://assets/ui/dial_%s.png" % id)
	for w in words:
		words[w].text = look.get("words", {}).get(w, w)
	# dark lettering on pale paint, gold on dark
	var pale: bool = Color(t.colour).get_luminance() > 0.35
	for l in [labels.name, labels.sub]:
		l.modulate = Color("2a1b0a") if pale else Color("f0cf86")


func _wear(m: MeshInstance3D, wear: Dictionary) -> void:
	for i in m.mesh.get_surface_count():
		var name: String = m.mesh.surface_get_material(i).resource_name
		if m.name.begins_with("Only") and name == "PlateRed":
			m.set_surface_override_material(i, game.surf.get_material("PlateRed"))      # valve wheels stay red
		elif wear.has(name):
			m.set_surface_override_material(i, game.surf.get_material(wear[name][0], wear[name][1]))
		else:
			m.set_surface_override_material(i, game.surf.get_material(name))


func _dress_frame() -> void:
	plan_port = SubViewport.new()
	plan_port.size = Vector2i(1032, 456)
	plan_port.render_target_update_mode = SubViewport.UPDATE_ONCE
	add_child(plan_port)
	diagram = Diagram.new()
	diagram.game = game
	diagram.size = Vector2(1032, 456)
	plan_port.add_child(diagram)
	plan_quad = MeshInstance3D.new()
	var quad := QuadMesh.new()
	quad.size = Vector2(17.4, 7.7)
	plan_quad.mesh = quad
	var m := StandardMaterial3D.new()
	m.albedo_texture = plan_port.get_texture()
	m.roughness = 0.3
	m.albedo_color = Color(0.80, 0.78, 0.74)
	m.emission_enabled = true
	m.emission_texture = m.albedo_texture
	plan_quad.material_override = m
	plan_quad.position = Vector3(0, 8.15, 0.0)
	model.add_child(plan_quad)


# --- picking ---------------------------------------------------------------

func _on_screen(p: Vector3) -> Vector2:
	return cam.unproject_position(p) * size / Vector2(port.size)


func _control_at(at: Vector2) -> String:
	if kind == "cab":
		for id in levers:
			var n: Node3D = parts[id]
			var a := _on_screen(n.to_global(Vector3(0, 0.0, 0.4)))
			var b := _on_screen(n.to_global(Vector3(0, levers[id].reach, 0)))
			var c := Geometry2D.get_closest_point_to_segment(at, a.lerp(b, 0.35), b)
			if c.distance_to(at) < levers[id].grip * PX_PER_UNIT:
				return id
		if parts.has("Start"):
			for id in ["Start", "Stop"]:
				if at.distance_to(_on_screen(parts[id].global_position)) < 1.0 * PX_PER_UNIT:
					return id
		if Rect2(_on_screen(Vector3(-13.6, 6.2 if parts.has("Start") else 5.6, 0.5)), Vector2.ZERO).expand(_on_screen(Vector3(-11.2, 2.5 if parts.has("Start") else 0.6, 0.5))).has_point(at):
			return "Whistle"
		if Rect2(_on_screen(Vector3(4.6, 2.05, 0.3)), Vector2.ZERO).expand(_on_screen(Vector3(12.0, -0.75, 0.3))).has_point(at):
			return "Engine"
		return ""
	return "Plan" if _plan_rect().has_point(at) else ""


func _plan_rect() -> Rect2:
	return Rect2(_on_screen(Vector3(-8.7, 12.0, 0)), Vector2.ZERO).expand(_on_screen(Vector3(8.7, 4.3, 0)))


func _has_point(at: Vector2) -> bool:
	# Let the view behind be dragged through the gaps between the instruments.
	return held != "" or (is_inside_tree() and model != null and _control_at(at) != "")


func _gui_input(e: InputEvent) -> void:
	if e is InputEventMouseMotion:
		if held in LEVERS:
			_swing(held, e.position)
		else:
			hover = _control_at(e.position)
		accept_event()
	elif e is InputEventMouseButton:
		var id := _control_at(e.position)
		if e.button_index == MOUSE_BUTTON_LEFT and e.pressed:
			held = id
			if id in levers or id == "Whistle":
				game.sounds.touch("grip")
			elif id in ["Engine", "Start", "Stop"]:
				game.sounds.touch("press")
			if id in LEVERS:
				grab_offset = _angle_to(id, e.position) - _angle_of(id)
			elif id == "Whistle":
				game.blow(true)
			elif id in ["Start", "Stop"]:
				press(id)
			elif id == "Engine":
				game.choose((game.current + 1) % game.engines.size())
			elif id == "Plan":
				var r := _plan_rect()
				diagram.click((e.position - r.position) / r.size * diagram.size)
			accept_event()
		elif e.button_index == MOUSE_BUTTON_LEFT:
			if held == "Whistle":
				game.blow(false)
			elif held in LEVERS:
				game.sounds.touch("grip")
			held = ""
			accept_event()
		elif e.pressed and id in levers and e.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
			var by := 0.05 if e.button_index == MOUSE_BUTTON_WHEEL_UP else -0.05
			_set_value(id, _value(id) + by * (levers[id].to - levers[id].from))
			accept_event()


func press(id: String) -> void:
	var e = game.engine()
	if e.wrecked or id == "Start" and not e.stopped and e.water > 0.0:
		return
	game.take_over()
	e.stopped = id == "Stop"
	if id == "Stop":
		e.regulator = 0.0
	elif e.water <= 0.0:
		game.say("It turns over, but there is no fuel in the tank")


func _angle_to(id: String, at: Vector2) -> float:
	var v := at - _on_screen(parts[id].global_position)
	return atan2(v.x, -v.y)


func _angle_of(id: String) -> float:
	var l: Dictionary = levers[id]
	return remap(_value(id), l.from, l.to, l.a0, l.a1)


func _swing(id: String, at: Vector2) -> void:
	var l: Dictionary = levers[id]
	var a := wrapf(_angle_to(id, at) - grab_offset, -PI, PI)
	_set_value(id, remap(a, l.a0, l.a1, l.from, l.to))


func _value(id: String) -> float:
	var t = game.engine()
	return {"Regulator": t.regulator, "Reverser": t.reverser, "Brake": t.brake}[id]


func _set_value(id: String, v: float) -> void:
	var t = game.engine()
	if t.wrecked:
		return
	game.take_over()
	v = clampf(v, levers[id].from, levers[id].to)
	match id:
		"Regulator": t.regulator = v if v > 0.02 else 0.0
		"Brake": t.brake = v if v > 0.03 else 0.0
		"Reverser":
			var notch := snappedf(v, 1.0 if t.is_diesel else 0.2)   # the latch drops into the nearest notch
			if notch != t.reverser:
				t.reverser = notch
				game.sounds.notch()


# --- every frame ------------------------------------------------------------

func _ease(id: String, to: float, delta: float, rate: float) -> float:
	shown[id] = lerpf(shown.get(id, to), to, 1.0 - exp(-delta * rate))
	return shown[id]


func _process(delta: float) -> void:
	if not is_visible_in_tree():
		return
	# the two panels are drawn turn and turn about, which nobody can see and saves a good deal
	if Engine.get_process_frames() % 2 == (0 if kind == "cab" else 1):
		port.render_target_update_mode = SubViewport.UPDATE_ONCE
	# The cab goes dark in the tunnel, and the glow from the fire takes over.
	var k: float = smoothstep(0.0, 1.0, game.evening)
	if kind == "cab":
		k = maxf(k, game.gloom * 0.9)
	env.ambient_light_energy = lerpf(1.7, 0.55, k)
	env.background_energy_multiplier = lerpf(1.7, 0.5, k)
	key_light.light_energy = lerpf(6.0, 1.6, k)
	key_light.light_color = Color("fff0d9").lerp(Color("a9bcff"), k)
	glow_light.light_energy = lerpf(0.0, 7.0 + 0.5 * sin(Time.get_ticks_msec() * 0.013) * sin(Time.get_ticks_msec() * 0.0047), k)
	if kind == "cab":
		_move_cab(delta)
	else:
		_move_frame(delta, k)
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND if hover != "" else Control.CURSOR_ARROW
	var about := held if held != "" else hover
	tip.visible = about != "" and about != "Plan"
	if tip.visible:
		tip.text = _describe(about)
		tip.reset_size()
		var at := _on_screen(parts[about].global_position if about in parts else Vector3(8.3, 0, 0))
		tip.position = Vector2(clampf(at.x - tip.size.x / 2.0, 0, size.x - tip.size.x), -tip.size.y - 6.0)


func _describe(id: String) -> String:
	if id in LEVERS:
		var v := _value(id)
		var state := "%d%%" % roundi(absf(v) * 100.0)
		if id == "Reverser":
			state = "mid-gear" if absf(v) < 0.05 else ("forward " if v > 0 else "backward ") + state
		if id == "Reverser" and game.engine().is_diesel:
			state = "neutral" if absf(v) <= 0.05 else "forward" if v > 0.0 else "backward"
		return look.get("help", {}).get(id, levers[id].help) + "     " + state
	if id == "Whistle":
		return look.get("help", {}).get(id, "Whistle   hold to blow, or H")
	if id in DESK_HELP:
		return DESK_HELP[id]
	if id == "Engine":
		return "Drive the other train   Tab"
	return ""


func _move_cab(delta: float) -> void:
	var t = game.engine()
	if cab != t.kind + t.colour:
		_refit(t)
	for id in levers:
		var a := _ease(id, _angle_of(id), delta, 30.0 if held == id else 11.0)
		parts[id].rotation.z = -a
	var pull := _ease("Whistle", 1.0 if game.whistling else 0.0, delta, 22.0)
	parts.Whistle.position = rest.Whistle + Vector3(0, -0.55 * pull, 0)
	if t.is_diesel:
		for id in ["Start", "Stop"]:
			parts[id].position = rest[id] + Vector3(0, 0, -0.22 * _ease(id, 1.0 if held == id else 0.0, delta, 30.0))
		_needle("NeedleAir", smoothstep(0.3, 1.0, t.stoked) * (96.0 - 14.0 * t.brake - 3.0 * t.slip) / 120.0, delta, 1.2)
		_needle("NeedleGear", (t.gear + 1.0 if absf(t.speed) > 0.1 and t.reverser != 0.0 else 0.0) / 5.0, delta, 12.0)
		_needle("NeedleFuel", t.water, delta, 3.0)
	# Needles tremble a little with the beat of the engine.
	var shake: float = sin(t.rolled * 4.5) * clampf(absf(t.speed) / 12.0, 0.0, 1.0)
	var steam: Array = look.get("steam", [1.0, 250.0])
	var pace: Array = look.get("speed", [1.0, 100.0])
	var brake: Array = look.get("brake", [1.0, 30.0])
	if t.is_diesel:
		_needle("NeedleSteam", (t.rpm + 6.0 * sin(Time.get_ticks_msec() * 0.05)) / 2000.0, delta, 7.0)
	else:
		_needle("NeedleSteam", (t.pressure + shake * 1.2) * steam[0] / steam[1], delta, 5.0)
	_needle("NeedleSpeed", (t.km_h() + shake * 0.4) * pace[0] / pace[1], delta, 6.0)
	_needle("NeedleVacuum", (t.vacuum + shake * 0.12) * brake[0] / brake[1], delta, 9.0)
	if t.kind == "express":
		var hour: float = game.life.hour if game.life.ticking else (20.0 if game.evening_on else 10.25)
		hands[0].rotation.z = -fmod(hour, 1.0) * TAU
		hands[1].rotation.z = -fmod(hour, 12.0) / 12.0 * TAU
	elif t.kind == "allegheny":
		extras.small_a.rotation.z = -(clampf(0.3 + 0.5 * t.effort(), 0.0, 1.0) - 0.5) * DIAL_SWEEP
		extras.small_b.rotation.z = -(clampf(t.pressure * 1.1 / 300.0, 0.0, 1.0) - 0.5) * DIAL_SWEEP
	var full: float = _ease("water", clampf(t.water, 0.0, 1.0), delta, 3.0)
	tube.scale.y = maxf(full, 0.004)
	tube.position.y = 0.95 - 1.7 * (1.0 - full) + (0.03 * sin(t.rolled * 3.0) if absf(t.speed) > 1.0 else 0.0)
	labels.name.text = t.title
	var wide := FONT.get_string_size(t.title, HORIZONTAL_ALIGNMENT_LEFT, -1, 96).x
	labels.name.pixel_size = minf(0.80 / 96.0, 6.3 / maxf(wide, 1.0))        # long names are cut smaller, to fit the plate


func _needle(id: String, f: float, delta: float, rate: float) -> void:
	parts[id].rotation.z = -(_ease(id, clampf(f, 0.0, 1.03), delta, rate) - 0.5) * DIAL_SWEEP


func _move_frame(_delta: float, k: float) -> void:
	plan_quad.material_override.emission_energy_multiplier = lerpf(0.05, 0.30, k)
	if Engine.get_process_frames() % 6 == 1:          # the plan itself changes slowly
		diagram.queue_redraw()
		plan_port.render_target_update_mode = SubViewport.UPDATE_ONCE
