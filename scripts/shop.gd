extends Node
## The collection: a catalogue of engines and wagons to put on the track, and what is out
## already, to paint, number or put away. Everything in it is free to use.

const Vehicle = preload("res://scripts/vehicle.gd")
const PAINTS := {"1c3d2a": "Dark green", "1d3318": "Chrome green", "4a1414": "Deep red", "2f6b3f": "Leaf green", "6b1f1a": "Maroon", "a3301f": "Bright red", "1d3557": "Navy blue", "3f6f9f": "Sky blue",
	"650e19": "Crimson", "3f0d12": "Crimson lake", "26272b": "Black", "8a6a2a": "Mustard", "5a2f52": "Plum", "d8cdb0": "Cream", "8a4a36": "Brown", "6f7376": "Grey", "434f5a": "Lead grey", "56656f": "Slate grey", "16294a": "Midnight blue", "24140d": "Chocolate"}

var game
var panel: PanelContainer
var grid: GridContainer
var bench: HBoxContainer
var hint: Label
var chosen = null
var page := "catalogue"
var making = null             # something in the train that is being made up
var fresh := false            # the next thing chosen begins another


func setup(g) -> void:
	game = g


func build_ui(ui: Control) -> void:
	panel = PanelContainer.new()
	panel.add_theme_stylebox_override("panel", game.timber(16))
	ui.add_child(panel)
	panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	panel.grow_vertical = Control.GROW_DIRECTION_BOTH
	panel.visible = false
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 12)
	panel.add_child(col)
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 10)
	col.add_child(top)
	game._plate(top, "Catalogue", func(): show_page("catalogue"), 170)
	game._plate(top, "My trains", func(): show_page("mine"), 170)
	hint = Label.new()
	hint.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	top.add_child(hint)
	game._plate(top, "Close", game.toggle_shop, 120)
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(1010, 420)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	col.add_child(scroll)
	grid = GridContainer.new()
	grid.columns = 4
	grid.add_theme_constant_override("h_separation", 12)
	grid.add_theme_constant_override("v_separation", 12)
	scroll.add_child(grid)
	bench = HBoxContainer.new()
	bench.add_theme_constant_override("separation", 7)
	bench.alignment = BoxContainer.ALIGNMENT_CENTER
	bench.custom_minimum_size.y = 60
	col.add_child(bench)


func open(on: bool) -> void:
	panel.visible = on
	if on:
		show_page(page)


func show_page(which: String) -> void:
	page = which
	chosen = null
	for c in grid.get_children() + bench.get_children():
		c.queue_free()
	if which == "catalogue":
		for k in Vehicle.KINDS:
			if not Vehicle.is_tender(k):        # it comes with its engine
				var spec: Dictionary = Vehicle.KINDS[k]
				_card(k, spec.colour, _what(spec), func(): bring(k))
		for k in Vehicle.SETS:
			var s: Dictionary = Vehicle.SETS[k]
			_card(s.picture, Vehicle.KINDS[s.picture].colour, "%s\n%s" % [s.label, s.about], func(): bring_set(k))
		_show_making()
	else:
		for v in game.railway.vehicles:
			if not Vehicle.is_tender(v.kind):
				_card(v.kind, v.colour, "%s\nNo. %d" % [v.spec.label, v.number], func(): choose(v), v)
		hint.text = "Choose one to paint or number it. Right-click anything on the table to put it away."


## The train that what is chosen next will be added to: the one being made up, or the one you are driving, if it is standing still.
func target():
	for v in [making, null if fresh or game.engines.is_empty() else game.engine()]:
		if v != null and v in game.railway.vehicles and v.train != null and not v.wrecked and v.train.speed == 0.0 \
				and not v.train.engines().any(func(e): return e.crew or e.duty != ""):
			return v.train
	return null


## Along the bottom, the train being made up, as it stands. Choose anything in it to take it off again.
func _show_making() -> void:
	for c in bench.get_children():
		c.queue_free()
	var t = target()
	if t == null:
		hint.text = "Choose an engine, then the wagons to go behind it"
		return
	var e: Array = t.engines()
	hint.text = "%s: choose what to add, or click below to take off" % ("Making up No. %d" % e[0].number if e else "No engine yet")
	var shown: Array = t.cars.filter(func(v): return not Vehicle.is_tender(v.kind))
	var wide := clampf(700.0 / shown.size(), 44.0, 104.0)
	for v in shown:
		var b := Button.new()
		b.custom_minimum_size = Vector2(wide, 58)
		b.focus_mode = Control.FOCUS_NONE
		b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		b.expand_icon = true
		b.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
		b.tooltip_text = "Take off %s No. %d" % [v.spec.label.to_lower(), v.number]
		game.paper(b)
		b.pressed.connect(func(): take_off(v))
		bench.add_child(b)
		_photograph(b, v.kind, v.colour)
	game._plate(bench, "Start another", func():
		fresh = true
		making = null
		_show_making(), 170)
	game._plate(bench, "Done", func():
		var mid: Vector2 = t.behind(t.length / 2.0)
		game.toggle_shop()
		game.show_spot(mid), 110)


func take_off(v) -> void:
	var t = v.train
	if t == null or t.held or t.speed != 0.0:
		hint.text = "Wait until it is standing on the track"
		return
	var going: Array = t.cars.filter(func(c): return c == v or v.spec.has("with") and c.kind == v.spec.with and absi(t.cars.find(c) - t.cars.find(v)) == 1)
	if going.size() == t.cars.size() or game.engines.all(func(e): return e in going):
		game.tidy.put_away(v, true)
		return
	for c in going:
		if c == making:
			making = t.cars.filter(func(o): return not o in going)[0]
		game.railway.take_out(c)
		game.discard(c)
	game.sounds.touch("pry")
	game.changed()
	_show_making()


## A wagon's name, and what it is for.
static func _what(spec: Dictionary) -> String:
	if spec.has("carries"):
		return "%s\nfor %s" % [spec.label, spec.carries]
	if spec.has("seats"):
		return "%s\nfor passengers" % spec.label
	return spec.label


func _card(kind: String, colour: String, text: String, action: Callable, v = null) -> void:
	var b := Button.new()
	b.custom_minimum_size = Vector2(240, 190)
	b.focus_mode = Control.FOCUS_NONE
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	b.text = text
	b.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	b.vertical_icon_alignment = VERTICAL_ALIGNMENT_TOP
	b.expand_icon = true
	b.add_theme_font_size_override("font_size", 19)
	game.paper(b)
	b.pressed.connect(action)
	if v:
		b.set_meta("vehicle", v)
	grid.add_child(b)
	_photograph(b, kind, colour)


func _photograph(b: Button, kind: String, colour: String) -> void:
	var p := {Vehicle.KINDS[kind].skin: colour}
	if Vehicle.KINDS[kind].skin == "Paint":
		p["WheelPaint"] = Vehicle.KINDS[kind].get("wheels", Color(colour).darkened(0.12).to_html(false))
	game.studio.shoot(kind, p, func(t): if is_instance_valid(b): b.icon = t)


## A whole train, already in the hands of its crew.
func bring_set(which: String) -> bool:
	var s: Dictionary = Vehicle.SETS[which]
	var made: Array = s.cars.map(func(row): return game.make_vehicle(row[0], _free_number(row[0]), row[1]))
	for i in made.size():                   # some are coupled back to front
		if s.cars[i].size() > 2:
			made[i].face = s.cars[i][2]
	return lower(made, s.label, true)


func bring(kind: String) -> bool:
	var spec: Dictionary = Vehicle.KINDS[kind]
	var made := [game.make_vehicle(kind, _free_number(kind))]
	if spec.has("with"):
		made.append(game.make_vehicle(spec.with, 0, spec.colour))
	for k in spec.get("train", []):
		made.append(game.make_vehicle(k, _free_number(k), "641519"))
	var t = target()
	var is_engine: bool = made[0].is_engine
	if t != null and (not is_engine or t.engines().is_empty()):
		if game.railway.add(t, made, is_engine):
			_down(t, made, spec.label, false)
			return true
		for v in made:
			game.discard(v)
		game.sounds.touch("refuse")
		hint.text = "There is no room behind that train. Draw it forward a little, or start another"
		game.say("There is no room behind that train")
		return false
	if spec.has("train") and game.railway.find_siding(made, _here()) == null and game.railway.find_room(made, _here()) == null:      # the engine alone, then
		while made.size() > 2:
			game.discard(made.pop_back())
	return lower(made, spec.label, false)


func _here() -> Vector2:
	return Vector2(game.focus.x, game.focus.z)


## On to a quiet siding, or, when something is being brought back, near to where it was.
func lower(made: Array, label: String, crewed: bool, near := Vector2.INF) -> bool:
	var t = game.railway.find_siding(made, _here()) if near == Vector2.INF else game.railway.find_room(made, near)
	if t == null:
		t = game.railway.find_room(made, _here(), 30.0) if near == Vector2.INF else null
	if t == null:
		t = game.railway.find_siding(made, _here(), 0.0)
	if t == null:
		t = game.railway.find_room(made, _here())
	if t == null:
		for v in made:
			game.discard(v)
		game.say("There is no clear track to put it on")
		return false
	game.railway.trains.append(t)
	_down(t, made, label, crewed)
	return true


## Let them down on to the track from above, one after another.
func _down(t, made: Array, label: String, crewed: bool) -> void:
	t.held = true
	for k in made.size():
		var v = made[k]
		var i: int = t.cars.find(v)
		v.lift = 0.0
		v.lift_wait = 0.3 * k
		var p: Vector2 = t.behind(t.origins[i])
		v.lift_from = Transform3D(Basis(Vector3.UP, -t.heading(t.origins[i]).angle()), Vector3(p.x, 30.0, p.y))
	for v in made:
		if v in game.engines:            # a new engine is the one you drive, unless its crew came with it
			v.crew = crewed
			if not crewed:
				game.choose(game.engines.find(v))
	game.say("%s on its way down to the track" % label)
	game.show_spot(t.behind(t.length / 2.0))
	game.changed()
	fresh = false
	if crewed:
		if panel.visible:
			game.toggle_shop()
		return
	making = made[0]
	if panel.visible and page == "catalogue":
		_show_making()


func _free_number(kind: String) -> int:
	var n := randi_range(2, 99) if Vehicle.KINDS[kind].has("driver") else randi_range(100, 999)
	while game.railway.vehicles.any(func(v): return v.number == n):
		n += 1
	return n


func choose(v) -> void:
	chosen = v
	for c in bench.get_children():
		c.queue_free()
	hint.text = _about(v)
	for p in PAINTS:
		var b := Button.new()
		b.custom_minimum_size = Vector2(40, 44)
		b.focus_mode = Control.FOCUS_NONE
		for state in ["normal", "hover", "pressed"]:
			var s := StyleBoxFlat.new()
			s.bg_color = Color(p) if state != "hover" else Color(p).lightened(0.15)
			s.border_color = Color("d9b36a")
			s.set_border_width_all(2)
			s.set_corner_radius_all(4)
			b.add_theme_stylebox_override(state, s)
		b.pressed.connect(func(): game.sounds.touch("card"); paint(p))
		b.mouse_entered.connect(func(): hint.text = PAINTS[p])      # every colour has a name
		b.mouse_exited.connect(func(): if chosen: hint.text = _about(chosen))
		bench.add_child(b)
	game._plate(bench, "-", func(): number(-1), 56)
	game._plate(bench, "+", func(): number(1), 56)
	game._plate(bench, "Find", func(): _find(), 96)
	game._plate(bench, "Put away", func(): put_away(), 130)


func _about(v) -> String:
	return "%s No. %d%s" % [v.spec.label, v.number, ", " + PAINTS[v.colour].to_lower() if PAINTS.has(v.colour) else ""]


func _refresh() -> void:
	for b in grid.get_children():
		if b.has_meta("vehicle") and b.get_meta("vehicle") == chosen:
			b.text = "%s\nNo. %d" % [chosen.spec.label, chosen.number]
			_photograph(b, chosen.kind, chosen.colour)
	hint.text = _about(chosen)


func paint(p: String) -> void:
	game.repaint(chosen, p)
	if chosen.spec.has("with") and chosen.train:     # the tender matches its engine
		var i: int = chosen.train.cars.find(chosen)
		for k in [i - 1, i + 1]:
			if k >= 0 and k < chosen.train.cars.size() and chosen.train.cars[k].kind == chosen.spec.with:
				game.repaint(chosen.train.cars[k], p)
	_refresh()
	game.changed()


func number(by: int) -> void:
	chosen.number = clampi(chosen.number + by, 1, 9999)
	game.renumber(chosen)
	_refresh()
	game.changed()


func _find() -> void:
	var p: Vector3 = chosen.body.global_position
	game.toggle_shop()
	if chosen and chosen.is_engine:
		game.choose(game.engines.find(chosen))
	game.show_spot(Vector2(p.x, p.z))


func put_away() -> void:
	game.tidy.at = game.get_viewport().get_visible_rect().size * Vector2(0.44, 0.5)
	if game.tidy.put_away(chosen, false):
		show_page("mine")
