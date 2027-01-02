extends Node
## The options: a panel with a page for each kind of thing. What belongs to this computer (picture, sound,
## keys) is kept in a file of its own, so that it stays put whatever layout is being played.

const FILE := "user://settings.cfg"
const BUSES := ["Trains", "World", "Hands"]
const QUALITY := {
	"Low": {"detail": 0, "edges": 0, "shadows": 1, "sharp": 75.0, "grass": 0},
	"Medium": {"detail": 1, "edges": 1, "shadows": 1, "sharp": 100.0, "grass": 1},
	"High": {"detail": 2, "edges": 2, "shadows": 2, "sharp": 100.0, "grass": 2},
}
const KEYS := [["More steam", KEY_UP], ["Less steam", KEY_DOWN], ["Reverser back", KEY_LEFT], ["Reverser forward", KEY_RIGHT], ["Brake", KEY_SPACE], ["Reverse, when stopped", KEY_R],
	["Whistle", KEY_H], ["Crew drives", KEY_P], ["Next engine", KEY_TAB], ["Uncouple", KEY_X], ["Re-rail", KEY_T], ["Turntable", KEY_G],
	["Camera", KEY_C], ["Look up the table", KEY_W], ["Look down", KEY_S], ["Look left", KEY_A], ["Look right", KEY_D], ["Light", KEY_L],
	["Build", KEY_B], ["Trains", KEY_M], ["Jobs board", KEY_J], ["Hide everything", KEY_U], ["Crashes", KEY_K], ["Options", KEY_O], ["Put away", KEY_DELETE], ["Doors, on a subway train", KEY_E]]

var game
# what this computer is set to
var p := {"detail": 2, "edges": 2, "shadows": 2, "sharp": 100.0, "grass": 2, "clouds": 2, "room": 1, "bright": 100.0, "all": 100.0, "Trains": 100.0, "World": 100.0, "Hands": 100.0,
	"hush": true, "size": 100.0, "look": 100.0, "zoom": 100.0, "flip": false, "jobs": true}
var keys := {}                # the key as first set -> the one the player has chosen
var panel: PanelContainer
var pages := {}
var grids := {}
var tabs := {}
var page := "World"
var shows: Array = []         # [control, what brings it up to date]
var asking := 0               # the key being changed, or 0
var ask_button: Button
var exposure := 1.0
var save_in := -1.0
var fetching := false         # waiting for the player to choose a file


func setup(g) -> void:
	game = g
	for b in BUSES:
		if AudioServer.get_bus_index(b) < 0:
			AudioServer.add_bus()
			AudioServer.set_bus_name(AudioServer.bus_count - 1, b)
			AudioServer.set_bus_send(AudioServer.bus_count - 1, "Master")
	for k in KEYS:
		keys[k[1]] = k[1]
	exposure = game.env.tonemap_exposure
	if OS.has_environment("MODELTRAIN_TEST"):
		return
	var f := ConfigFile.new()
	if f.load(FILE) == OK:
		for k in p:
			var v = f.get_value("settings", k, p[k])
			if typeof(v) == typeof(p[k]):
				p[k] = v
		for k in keys:
			keys[k] = int(f.get_value("keys", str(k), k))


func _keep() -> void:
	save_in = 0.6


func _write() -> void:
	if OS.has_environment("MODELTRAIN_TEST"):
		return
	var f := ConfigFile.new()
	for k in p:
		f.set_value("settings", k, p[k])
	for k in keys:
		if keys[k] != k:
			f.set_value("keys", str(k), keys[k])
	f.save(FILE)


func set_to(what: String, v) -> void:
	p[what] = v
	apply()
	if what == "room":
		game.opening_view()
	show_all()
	_keep()


# --- putting it into effect -----------------------------------------------

func apply() -> void:
	var root: Window = get_tree().root
	root.msaa_3d = [Viewport.MSAA_DISABLED, Viewport.MSAA_2X, Viewport.MSAA_4X][p.edges]
	root.scaling_3d_scale = p.sharp / 100.0
	root.mesh_lod_threshold = [4.0, 2.0, 1.0][p.detail]
	for n in get_tree().get_nodes_in_group("fine"):
		fine(n)
	root.content_scale_factor = p.size / 100.0
	game.env.tonemap_exposure = exposure * p.bright / 100.0
	game.room.fit(p.room)
	var sun: DirectionalLight3D = game.sun
	sun.shadow_enabled = p.shadows > 0
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS if p.shadows == 2 else DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	sun.directional_shadow_max_distance = 420.0 if p.shadows == 2 else 300.0
	var full: int = 4096 if game.web else 8192
	RenderingServer.directional_shadow_atlas_set_size(full if p.shadows == 2 else full / 2, true)
	for row in game.boards.tufts:
		var mm: MultiMesh = row[0]
		mm.visible_instance_count = -1 if p.grass == 2 else int(mm.instance_count * [0.3, 0.62][p.grass])
	AudioServer.set_bus_volume_db(0, _loud(p.all))
	for b in BUSES:
		AudioServer.set_bus_volume_db(AudioServer.get_bus_index(b), _loud(p[b]))


## How far away fine detail goes on being drawn: each thing has its own distance, and this stretches or
## shrinks them all.
func fine(n: GeometryInstance3D) -> void:
	var much: float = [0.45, 0.7, 1.0][p.detail]
	n.visibility_range_begin = n.get_meta("from", 0.0) * much
	n.visibility_range_end = n.get_meta("until", 0.0) * (much if n.get_meta("until", 0.0) < 200.0 else lerpf(much, 1.0, 0.5))


static func _loud(v: float) -> float:
	return -80.0 if v < 1.0 else linear_to_db(pow(v / 100.0, 1.6))


func quality() -> String:
	for q in QUALITY:
		if QUALITY[q].keys().all(func(k): return QUALITY[q][k] == p[k]):
			return q
	return "A mixture"


func _next_quality() -> void:
	var all: Array = QUALITY.keys()
	var q: Dictionary = QUALITY[all[(all.find(quality()) + 1) % all.size()]]
	for k in q:
		p[k] = q[k]
	apply()
	show_all()
	_keep()


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT and p.hush:
		AudioServer.set_bus_mute(0, true)
	elif what == NOTIFICATION_APPLICATION_FOCUS_IN:
		AudioServer.set_bus_mute(0, false)


func _process(delta: float) -> void:
	if save_in > 0.0:
		save_in -= delta
		if save_in <= 0.0:
			_write()
	if fetching:
		_look_for_file()


# --- keys -----------------------------------------------------------------

## The key as the game first knew it, for the one that has been pressed; 0 if it does nothing now.
func meant(code: int) -> int:
	for k in keys:
		if keys[k] == code:
			return k
	return 0 if keys.has(code) else code


func held(k: int) -> bool:
	if game.get_viewport().gui_get_focus_owner() is LineEdit:      # somebody is typing
		return false
	if keys[k] == k and k in [KEY_W, KEY_A, KEY_S, KEY_D]:      # by where they are, whatever the keyboard calls them
		return Input.is_physical_key_pressed(k)
	return Input.is_key_pressed(keys[k])


func _input(e: InputEvent) -> void:
	if asking == 0 or not e is InputEventKey or not e.pressed or e.echo:
		return
	get_viewport().set_input_as_handled()
	if e.keycode != KEY_ESCAPE:
		give(asking, e.keycode)
	asking = 0
	show_all()


## Give a job to a key. If the key had another, the two change places.
func give(k: int, code: int) -> void:
	for o in keys:
		if keys[o] == code and o != k:
			keys[o] = keys[k]
	keys[k] = code
	_keep()


static func key_name(code: int) -> String:
	return OS.get_keycode_string(code).replace("Escape", "Esc")


# --- the panel ------------------------------------------------------------

func build(ui: Control) -> void:
	panel = PanelContainer.new()
	panel.add_theme_stylebox_override("panel", game.timber(16))
	panel.visible = false
	ui.add_child(panel)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 14)
	panel.add_child(col)
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 8)
	col.add_child(top)
	for name in ["World", "Picture", "Sound", "Controls", "Screen", "Game"]:
		tabs[name] = game._plate(top, name, func(): turn_to(name), 128)
	game._plate(top, "Close", game.toggle_options, 116)
	var book := PanelContainer.new()
	book.add_theme_stylebox_override("panel", StyleBoxEmpty.new())
	book.custom_minimum_size = Vector2(900, 470)
	col.add_child(book)
	for name in tabs:
		var g := GridContainer.new()
		g.columns = 4
		g.add_theme_constant_override("h_separation", 28)
		g.add_theme_constant_override("v_separation", 18)
		g.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		var leaf := VBoxContainer.new()
		leaf.alignment = BoxContainer.ALIGNMENT_CENTER
		leaf.add_theme_constant_override("separation", 30)
		leaf.add_child(g)
		grids[name] = g
		pages[name] = leaf
		book.add_child(leaf)
	_world(grids.World)
	_picture(grids.Picture)
	_sound(grids.Sound)
	_controls(grids.Controls)
	_screen(grids.Screen)
	_game(grids.Game)
	for name in tabs:
		tabs[name].size_flags_horizontal = Control.SIZE_EXPAND_FILL
	panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	panel.grow_vertical = Control.GROW_DIRECTION_BOTH
	turn_to(page)


func turn_to(name: String) -> void:
	page = name
	asking = 0
	for k in pages:
		pages[k].visible = k == name
		tabs[k].text = "›  %s" % k if k == name else k      # marked, as well as lit
		tabs[k].modulate = Color(1.16, 1.12, 1.0) if k == name else Color(0.78, 0.78, 0.78)
	show_all()


func show_all() -> void:
	for row in shows:
		row[1].call(row[0])


func _name(into: Control, text: String) -> void:
	var l := Label.new()
	l.text = text
	l.custom_minimum_size.x = 178
	into.add_child(l)


## A plate that says how something stands, and changes it when pressed.
func _switch(into: Control, text: String, now: Callable, act: Callable) -> Button:
	_name(into, text)
	var b: Button = game._plate(into, "", func():
		act.call()
		show_all(), 232)
	shows.append([b, func(c): c.text = now.call()])
	return b


func _slide(into: Control, text: String, what: String, low := 0.0, high := 100.0) -> void:
	_name(into, text)
	var row := HBoxContainer.new()
	row.custom_minimum_size = Vector2(232, 56)
	row.add_theme_constant_override("separation", 10)
	into.add_child(row)
	var s := HSlider.new()
	s.min_value = low
	s.max_value = high
	s.step = 5.0
	s.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	s.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	s.custom_minimum_size.y = 30
	s.focus_mode = Control.FOCUS_NONE
	row.add_child(s)
	var l := Label.new()
	l.custom_minimum_size.x = 62
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	row.add_child(l)
	s.value_changed.connect(func(v):
		if v != p[what] and what != "size":
			set_to(what, v))
	if what == "size":            # not while it is being dragged, or it would slide away from under the pointer
		s.drag_ended.connect(func(_c): set_to(what, s.value))
	shows.append([s, func(c): c.set_value_no_signal(p[what])])
	shows.append([l, func(c): c.text = "%d%%" % p[what]])


func _world(g: Control) -> void:
	game.light_button = _switch(g, "Light", func(): return "Day and night" if game.life.ticking else ("Evening" if game.evening_on else "Daylight"), game.toggle_evening)
	game.season_button = _switch(g, "Season", func(): return game.weather.season_text(), func():
		game.weather.next_season()
		game.changed())
	game.sky_button = _switch(g, "Weather", func(): return game.weather.sky_text(), func():
		game.weather.next_sky()
		game.changed())
	_switch(g, "Room", func(): return game.room.NAMES[p.room], func(): set_to("room", (p.room + 1) % 4))
	_switch(g, "Clouds", func(): return ["Off", "Shadows only", "Shown"][p.clouds], func(): set_to("clouds", (p.clouds + 2) % 3))
	game.crash_button = _switch(g, "Crashes", func(): return "On" if game.railway.derailing else "Off", game.toggle_crashes)
	game.motion_button = _switch(g, "Movement", func(): return ["Smooth", "Props stop-motion", "All stop-motion"][game.motion], func():
		game.motion = (game.motion + 1) % 3
		game.changed())
	_switch(g, "Time", func(): return "Stopped" if game.resting else "Running", func(): game.resting = not game.resting)


func _picture(g: Control) -> void:
	_switch(g, "Set all to", quality, _next_quality)
	_switch(g, "Quality", func(): return ["Low", "Medium", "High"][p.detail], func(): set_to("detail", (p.detail + 1) % 3))
	game.lens_button = _switch(g, "Lens", func(): return "Tilt-shift" if game.tilt_shift else "Plain", func():
		game.tilt_shift = not game.tilt_shift
		game.changed())
	_switch(g, "Smooth edges", func(): return ["Off", "Some", "Full"][p.edges], func(): set_to("edges", (p.edges + 1) % 3))
	_switch(g, "Shadows", func(): return ["Off", "Simple", "Full"][p.shadows], func(): set_to("shadows", (p.shadows + 1) % 3))
	_switch(g, "Grass", func(): return ["Thin", "Middling", "Thick"][p.grass], func(): set_to("grass", (p.grass + 1) % 3))
	_switch(g, "Full screen", func(): return "On" if _full() else "Off", func(): DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED if _full() else DisplayServer.WINDOW_MODE_FULLSCREEN))
	_slide(g, "Sharpness", "sharp", 50.0, 100.0)
	_slide(g, "Brightness", "bright", 60.0, 150.0)


func _full() -> bool:
	return DisplayServer.window_get_mode() in [DisplayServer.WINDOW_MODE_FULLSCREEN, DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN]


func _sound(g: Control) -> void:
	_slide(g, "Everything", "all")
	_slide(g, "Trains", "Trains")
	_slide(g, "Weather and places", "World")
	_slide(g, "Tools and controls", "Hands")
	_switch(g, "When you look away", func(): return "Go quiet" if p.hush else "Keep playing", func(): set_to("hush", not p.hush))


func _controls(g: Control) -> void:
	g.columns = 6
	g.add_theme_constant_override("v_separation", 3)
	g.add_theme_constant_override("h_separation", 12)
	for row in KEYS:
		var l := Label.new()
		l.text = row[0]
		l.custom_minimum_size.x = 168
		l.add_theme_font_size_override("font_size", 17)
		g.add_child(l)
		var b: Button = game._plate(g, "", func():
			asking = row[1]
			show_all(), 124)
		b.custom_minimum_size.y = 44
		b.add_theme_font_size_override("font_size", 16)
		shows.append([b, func(c): c.text = "Press a key" if asking == row[1] else key_name(keys[row[1]])])
	for row in [["Turning speed", "look"], ["Zooming speed", "zoom"]]:
		_slide(g, row[0], row[1], 30.0, 250.0)
	_switch(g, "Up and down", func(): return "Swapped" if p.flip else "As usual", func(): set_to("flip", not p.flip))
	_name(g, "All the keys")
	game._plate(g, "As first set", func():
		for k in keys:
			keys[k] = k
		_keep()
		show_all(), 200)


func _screen(g: Control) -> void:
	game.jobs_button = _switch(g, "Jobs board", func(): return "Shown" if game.jobs.shown else "Hidden", game.toggle_jobs)
	game.rate_button = _switch(g, "Frame rate", func(): return "Shown" if game.show_rate else "Hidden", func():
		game.show_rate = not game.show_rate
		game.rate_in = 0.0
		game.rate.visible = game.show_rate
		game.changed())
	for i in 2:
		game.console_buttons.append(_switch(g, ["Track diagram", "Cab controls"][i], func(): return "Shown" if game.wanted[i] else "Hidden", func(): game.toggle_console(i)))
	_switch(g, "Everything", func(): return "Hide", func(): game.hide_ui(true))
	_slide(g, "Size of the panels", "size", 70.0, 140.0)


func _game(g: Control) -> void:
	_switch(g, "This layout", func(): return "Save now", func():
		game.save_now()
		game.say("Saved. It also saves itself as you go"))
	_switch(g, "Another layout", func(): return "Start again…", func():
		game.toggle_options()
		if not game.builder.open:
			game.toggle_build()
		game.builder._ask_new())
	if OS.has_feature("web"):
		_switch(g, "Keep a copy", func(): return "Download", download)
		_switch(g, "Bring back a copy", func(): return "Choose a file", choose_file)
	var l := Label.new()
	l.text = "Model Train. Made in Godot and Blender.\nRecordings from Work With Sounds and others, listed with the game's source.\nLettering: Cabin."
	l.add_theme_font_size_override("font_size", 16)
	l.modulate = Color(1, 1, 1, 0.75)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	pages.Game.add_child(l)


# --- copies of a layout ---------------------------------------------------

func pack() -> PackedByteArray:
	var raw := var_to_bytes(game.to_dict())
	var out := "MTRAIN1 ".to_utf8_buffer()
	out.resize(12)
	out.encode_u32(8, raw.size())
	out.append_array(raw.compress(FileAccess.COMPRESSION_ZSTD))
	return out


## The layout in a file, or {} if it is not one of ours.
func unpack(data: PackedByteArray) -> Dictionary:
	if data.size() < 20 or data.slice(0, 7).get_string_from_utf8() != "MTRAIN1" or data.decode_u32(8) > 1 << 28:
		return {}
	var raw := data.slice(12).decompress(data.decode_u32(8), FileAccess.COMPRESSION_ZSTD)
	var d = bytes_to_var(raw) if raw.size() > 0 else null
	if not d is Dictionary or d.get("version", 0) != 1 or not ["land", "plan", "scenery", "railway"].all(func(k): return d.get(k) is Dictionary):
		return {}
	return d


func download() -> void:
	JavaScriptBridge.download_buffer(pack(), "my-railway.train", "application/octet-stream")


func choose_file() -> void:
	JavaScriptBridge.eval("""(()=>{window.trainFile='';const i=document.createElement('input');i.type='file';i.accept='.train';
		i.onchange=()=>{const r=new FileReader();r.onload=()=>{window.trainFile=r.result.split(',')[1]||'none'};r.readAsDataURL(i.files[0])};i.click()})()""", true)
	fetching = true


func _look_for_file() -> void:
	var s = JavaScriptBridge.eval("(()=>{const f=window.trainFile||'';window.trainFile='';return f})()", true)
	if not s is String or s == "":
		return
	fetching = false
	bring_back(Marshalls.base64_to_raw(s))


func bring_back(data: PackedByteArray) -> bool:
	var d := unpack(data)
	if d.is_empty():
		game.say("That is not a layout from this game")
		game.sounds.touch("refuse")
		return false
	game.builder.undos.clear()
	game.from_dict(d)
	game.save_now()
	if panel.visible:
		game.toggle_options()
	game.say("Your layout is back")
	return true
