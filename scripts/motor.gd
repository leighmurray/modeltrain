extends "res://scripts/console.gd"
## Where the motorman of Downtown's trains stands: the controller and the brake valve, the doors, two gauges and a cord. It takes the place of
## the cab while one of those trains is being driven (`driving` in `metro.gd`). The shapes of its parts are `motor_controls` in `tools/metro.py`.

const MOTOR := {
	"Regulator": {"a0": -0.9, "a1": 0.9, "from": 0.0, "to": 3.0, "reach": 4.7, "grip": 1.4, "help": "Controller   Up / Down"},
	"Brake": {"a0": -0.7, "a1": 0.7, "from": 0.0, "to": 2.0, "reach": 4.4, "grip": 1.4, "help": "Air brake   Space"},
}
const VALVE := ["release", "hold", "apply"]
const TRIM := {"SUBWAY": ["4d6655", "1d3a31"], "ELEVATED LINE": ["6a4a30", "3a1d14"], "STREETCAR": ["8b8468", "5c1a14"]}

var line := ""


func _dress_motor() -> void:
	_fetch("motor_controls")
	levers = MOTOR
	_glaze([["brake_motor", 4.0, 7.7, 2.45], ["speed_motor", 10.3, 7.9, 2.75]])
	var white := Color("e9e3d2")
	for row in [["CONTROLLER", -16.6, -1.9, 1.06], ["WHISTLE", -8.2, -1.9, 0.16], ["OPEN", -4.7, -1.9, 0.16], ["SHUT", -1.7, -1.9, 0.16], ["DOORS", -3.2, 2.9, 0.34], ["BRAKE", 18.4, -1.9, 0.96]]:
		words[row[0]] = _text(row[0], Vector3(row[1], row[2], row[3]), 0.66, white)
	for k in 4:
		_round(["OFF", "1", "2", "3"][k], Vector2(-16.6, 3.3), 5.95, -0.9 + 0.6 * k, 0.72 if k == 0 else 0.95)
	for k in 3:
		_round(["RELEASE", "HOLD", "APPLY"][k], Vector2(18.4, 2.6), 5.65, [-0.72, 0.0, 0.72][k], 0.56)
	labels.name = _text("", Vector3(7.9, 1.02, 0.37), 0.80, Color("f0cf86"))
	labels.sub = _text("HAND BACK TO THE CREW", Vector3(7.9, 0.0, 0.37), 0.50, Color("f0cf86"))


func _round(what: String, at: Vector2, r: float, a: float, tall: float) -> void:
	_text(what, Vector3(at.x + r * sin(a), at.y + r * cos(a), 0.80), tall, Color("e9e3d2")).rotation.z = -a


func _train():
	return game.metro.driving


func _control_at(at: Vector2) -> String:
	if _train() == null:
		return ""
	for id in ["Start", "Stop"]:
		if at.distance_to(_on_screen(parts[id].global_position)) < 1.3 * PX_PER_UNIT:
			return id
	for id in levers:
		var a := _on_screen(parts[id].to_global(Vector3(0, 0, 0.4)))
		var b := _on_screen(parts[id].to_global(Vector3(0, levers[id].reach, 0)))
		if Geometry2D.get_closest_point_to_segment(at, a.lerp(b, 0.3), b).distance_to(at) < levers[id].grip * PX_PER_UNIT:
			return id
	if Rect2(_on_screen(Vector3(-9.3, 7.4, 0.5)), Vector2.ZERO).expand(_on_screen(Vector3(-7.1, 3.8, 0.5))).has_point(at):
		return "Whistle"
	if Rect2(_on_screen(Vector3(3.7, 2.05, 0.3)), Vector2.ZERO).expand(_on_screen(Vector3(12.1, -0.75, 0.3))).has_point(at):
		return "Engine"
	return ""


func _gui_input(e: InputEvent) -> void:
	if e is InputEventMouseButton and e.pressed:
		var id := _control_at(e.position)
		if id == "Engine" and e.button_index == MOUSE_BUTTON_LEFT:
			game.sounds.touch("press")
			game.metro.hand_back()
			accept_event()
			return
		if id in levers and e.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
			_set_value(id, _value(id) + (1.0 if e.button_index == MOUSE_BUTTON_WHEEL_UP else -1.0))
			accept_event()
			return
	super(e)


func press(id: String) -> void:
	game.metro.doors(id == "Start")


func _value(id: String) -> float:
	var t = _train()
	return 0.0 if t == null else float(t.notch) if id == "Regulator" else float(t.valve)


func _set_value(id: String, v: float) -> void:
	if _train() != null:
		game.metro.handle(id, roundi(clampf(v, levers[id].from, levers[id].to)))


func _describe(id: String) -> String:
	var t = _train()
	if t == null:
		return ""
	match id:
		"Regulator": return MOTOR[id].help + "     " + ("off" if t.notch == 0 else "notch %d" % t.notch)
		"Brake": return MOTOR[id].help + "     " + VALVE[t.valve]
		"Whistle": return ("Gong" if line == "STREETCAR" else "Whistle") + "   H"
		"Start": return "Open the doors   " + game.settings.key_name(game.settings.keys[KEY_E])
		"Stop": return "Shut the doors   " + game.settings.key_name(game.settings.keys[KEY_E])
		"Engine": return "Hand it back to the crew   Tab"
	return ""


func _move_frame(delta: float, _k: float) -> void:
	var t = _train()
	if t == null:
		return
	if line != t.title:
		line = t.title
		words.WHISTLE.text = "GONG" if line == "STREETCAR" else "WHISTLE"
		labels.name.text = line
		for id in parts:
			_wear(parts[id], {"CabBlack": ["CabBlack", TRIM[line][0]], "PlateRed": ["PlateRed", TRIM[line][1]]})
	for id in levers:
		parts[id].rotation.z = -_ease(id, _angle_of(id), delta, 26.0)
	parts.Whistle.position = rest.Whistle + Vector3(0, -0.6 * _ease("Whistle", 1.0 if game.whistling else 0.0, delta, 22.0), 0)
	# the button that was pressed last stays in
	parts.Start.position = rest.Start + Vector3(0, 0, -0.45 * _ease("Start", 1.0 if t.wide else 0.0, delta, 20.0))
	parts.Stop.position = rest.Stop + Vector3(0, 0, -0.25 * _ease("Stop", 0.0 if t.wide else 1.0, delta, 20.0))
	_needle("NeedleSteam", t.air * 0.62 + 0.004 * sin(t.run_far * 2.0), delta, 7.0)
	_needle("NeedleSpeed", t.speed * 1.947 / 50.0, delta, 7.0)          # as it would be at full size
