extends Node3D
## Building mode: the tools for laying track, placing things and shaping the land.

const TrackPlan = preload("res://scripts/track.gd")
const Bridges = preload("res://scripts/bridges.gd")
const Trackwork = preload("res://scripts/trackwork.gd")
const Catalogue = preload("res://scripts/catalogue.gd")
const Scenery = preload("res://scripts/scenery.gd")
const Roads = preload("res://scripts/roads.gd")
const Signals = preload("res://scripts/signals.gd")
const Tunnels = preload("res://scripts/tunnels.gd")
const Outline = preload("res://scripts/outline.gd")
const Brushes = preload("res://scripts/brushes.gd")
const Fair = preload("res://scripts/fair.gd")
const MIN_RADIUS := 30.0
const BESIDE := 5.2             # spacing of parallel tracks
const HELP := {
	"track": "Click to start, then click to lay. It joins on to track it touches. Higher and Lower make it climb. Right-click to finish.",
	"road": "Click to start, then click to lay. It makes its own level crossings, and can go under a high bridge. Right-click to finish.",
	"place": "",
	"land": "Drag to shape the land, or move its edge. Dig low enough and it fills with water.",
	"remove": "Click anything to take it away, wagons and engines too. Track must be empty.",
	"table": "Choose the kind of land, then click where the next table should go.",
}
const LAND := {
	"Edge": [["add", "Add land"], ["cut", "Cut away"]],
	"Shape": [["raise", "Raise"], ["lower", "Dig"], ["level", "Level"], ["smooth", "Smooth"]],
	"Water": [["river", "River"], ["lake", "Lake"], ["sea", "Sea"], ["dry", "Fill in"]],
	"Ground": [["grass", "Grass"], ["earth", "Earth"], ["gravel", "Gravel"], ["sand", "Sand"], ["rock", "Rock"], ["mountain", "Mountain"], ["granite", "Granite"]],
	"Trees": [["woods", "Woods"], ["pines", "Pines"], ["clear", "Clear"]],
}
const BRUSHES := {
	"add": "Begin at the edge of the land and sweep outwards. More land is joined on when you let go.",
	"cut": "Sweep along the edge. That land comes off when you let go, but track, roads and buildings keep theirs.",
	"river": "Sweep the way it should run. It finds its own level, joins any water it meets, and the track gets a bridge.",
	"lake": "Sweep out its shape. Joined to other water, it takes the same level.",
	"sea": "Sweep out a bay with a sandy beach. Beside the sea it joins on, tide and all.",
	"dry": "Sweep over water to turn it back into land.",
	"woods": "Sweep where oak, ash and birch should grow. They keep clear of track, roads and buildings.",
	"pines": "Sweep where spruce and fir should grow. They keep clear of track, roads and buildings.",
	"clear": "Sweep over trees and bushes to take them away.",
}

var game
var open := false
var tool := "track"
var kind := "tree0"
var brush := "raise"
var brush_size := 8.0
var group := "Shape"             # the kind of brush being chosen from
var brush_plates := {}           # brush or group -> its button
var turn := 0.0
var start := {}                 # where the next piece of track begins
var ghost: Node3D
var ghost_kind := ""
var ribbon: MeshInstance3D
var ring: MeshInstance3D
var style := "fields"           # the land on the next table, or "away" to take one off, or "deep" to cut one lower
var tunnelling := true          # go under a high hill, rather than cutting through it
var sweep := PackedVector2Array()      # where the edge of the land is being moved
var swath: MeshInstance3D       # and the shape that shows it
var plates := {}                # places for a table -> the shape that shows it
var pale: StandardMaterial3D
var table_under := Vector2i(99, 99)
var good: StandardMaterial3D
var bad: StandardMaterial3D
var undos: Array = []
var held := false
var level_at := 0.0
var place_turn := 0.0           # which way round the gardens are being held
var place_at := Transform2D.IDENTITY     # where they would stand
var place_why := ""             # what is wrong with that
var place_still := 0.0          # how long the pointer has been still
var place_old := false          # are they over the spot beside Elderwick that was made for them?
var place_first := false        # and could they go there?
var place_ghost: MeshInstance3D
var promised := Callable()      # ground that will be there by the time the track is laid
var last := Vector2.INF
var under := Vector2.INF        # the pointer, on the land
var climb := 0.0                # how high the next piece is to finish, above the usual level
var plan_now := {}              # the piece of track being shown

var tray: PanelContainer
var tabs: HBoxContainer
var shelf: HBoxContainer
var hint: Label
var catalogue: Catalogue
var row_from := Vector2.INF      # where the next piece of a wall or fence begins, while it is being drawn
var row_done: Array = []         # and the pieces of it put down so far
var level_sign: Label
var hill_button: Button


func setup(g) -> void:
	game = g
	# blue for yes, blinking orange for no: told apart by movement as well as by colour
	good = _glass(Color(0.25, 0.55, 1.0, 0.5))
	bad = _glass(Color(1.0, 0.55, 0.05, 0.6))
	pale = _glass(Color(0.55, 0.75, 1.0, 0.22))
	ribbon = MeshInstance3D.new()
	add_child(ribbon)
	ring = MeshInstance3D.new()
	var t := TorusMesh.new()
	t.inner_radius = 0.96
	t.outer_radius = 1.0
	t.rings = 48
	t.ring_segments = 6
	ring.mesh = t
	ring.material_override = _glass(Color(1, 0.95, 0.7, 0.9))
	ring.visible = false
	add_child(ring)


func _glass(c: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.no_depth_test = false
	m.albedo_color = c
	return m


# --- the tool tray --------------------------------------------------------

func build_ui(ui: Control) -> void:
	tray = PanelContainer.new()
	tray.add_theme_stylebox_override("panel", game.timber(14))
	ui.add_child(tray)
	tray.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM, Control.PRESET_MODE_MINSIZE, 14)
	tray.grow_horizontal = Control.GROW_DIRECTION_BOTH
	tray.grow_vertical = Control.GROW_DIRECTION_BEGIN
	tray.visible = false
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 8)
	tray.add_child(col)
	hint = Label.new()
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	col.add_child(hint)
	shelf = HBoxContainer.new()
	shelf.alignment = BoxContainer.ALIGNMENT_CENTER
	shelf.add_theme_constant_override("separation", 8)
	col.add_child(shelf)
	catalogue = Catalogue.new()
	catalogue.setup(game, self)
	col.add_child(catalogue)
	tabs = HBoxContainer.new()
	tabs.alignment = BoxContainer.ALIGNMENT_CENTER
	tabs.add_theme_constant_override("separation", 5)
	col.add_child(tabs)
	for row in [["Track", "track"], ["Things", "place"], ["Roads", "road"], ["Land", "land"], ["Tables", "table"], ["Remove", "remove"]]:
		game._plate(tabs, row[0], func():
			if row[1] == "place" and tool == "place":       # again: the cards out of the way, to see the table
				catalogue.body.visible = not catalogue.body.visible
			else:
				pick(row[1]), 124)
	game._plate(tabs, "Undo", undo, 104)
	game._plate(tabs, "New", _ask_new, 104)


func pick(what: String, drawer := "") -> void:
	tool = what
	_stop_track()
	for c in shelf.get_children():
		c.queue_free()
	if what == "place":
		_drop_ghost()
		catalogue.open(drawer if drawer != "" else catalogue.drawer)
	elif what == "track":
		climb = 0.0
		game._plate(shelf, "Lower", func(): _climb(-1.0), 120)
		level_sign = Label.new()
		level_sign.custom_minimum_size = Vector2(250, 40)
		level_sign.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		level_sign.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		shelf.add_child(level_sign)
		game._plate(shelf, "Higher", func(): _climb(1.0), 120)
		hill_button = game._plate(shelf, "", func():
			tunnelling = not tunnelling
			_name_hill(), 250)
		_name_hill()
		_climb(0.0)
	elif what == "land":
		var both := VBoxContainer.new()
		both.add_theme_constant_override("separation", 6)
		shelf.add_child(both)
		var kinds := HBoxContainer.new()
		var brushes := HBoxContainer.new()
		for box in [kinds, brushes]:
			box.alignment = BoxContainer.ALIGNMENT_CENTER
			box.add_theme_constant_override("separation", 6)
			both.add_child(box)
		brush_plates.clear()
		for name in LAND:
			brush_plates[name] = game._plate(kinds, name, func():
				group = name
				brush = LAND[name][0][0]
				pick("land"), 124)
		for row in LAND[group]:
			brush_plates[row[0]] = game._plate(brushes, row[1], func(): _choose_brush(row[0]), 124)
		var s := HSlider.new()
		s.min_value = 2.5
		s.max_value = 24.0
		s.value = brush_size
		s.custom_minimum_size = Vector2(170, 40)
		s.focus_mode = Control.FOCUS_NONE
		s.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		s.value_changed.connect(func(v): brush_size = v)
		shelf.add_child(s)
	elif what == "table":
		for row in [["fields", "Fields"], ["hills", "Hills"], ["lake", "Lake"], ["valley", "Valley"], ["harbour", "Harbour"], ["city", "City"], ["downtown", "Downtown"], ["mountain", "Mountain"], ["airfield", "Airfield"], ["quarry", "Quarry"], ["dock", "Dock"], ["forest", "Forest"], ["fair", "Gardens"], ["coast", "Coast"], ["deep", "Cut one deeper"], ["away", "Take one away"]]:
			game._plate(shelf, row[1], func(): _choose_land(row[0]), 190 if row[0] in ["away", "deep"] else 120)
		style = "fields"
		game.set_view(0)
		game.distance = maxf(game.distance, 330.0 + 90.0 * game.land.boards.size())
		game.pitch = maxf(game.pitch, 0.8)
	hint.text = HELP[what]
	if what == "land":
		_choose_brush(brush)
	_show_shelf(what != "place")
	_show_places()
	_drop_ghost()


func _show_shelf(on: bool) -> void:
	hint.visible = on
	shelf.visible = on
	catalogue.visible = not on
	catalogue.search.release_focus()
	tray.reset_size.call_deferred()


func _choose_brush(what: String) -> void:
	brush = what
	hint.text = BRUSHES.get(what, HELP.land)
	for name in brush_plates:                # marked, as well as lit
		var on: bool = name == group or name == what
		var label: String = name
		for row in LAND[group]:
			if row[0] == name:
				label = row[1]
		brush_plates[name].text = "› " + label if on else label
		brush_plates[name].self_modulate = Color(1.18, 1.18, 1.1) if on else Color(0.82, 0.82, 0.82)



func _edging() -> bool:
	return tool == "land" and brush in ["add", "cut"]


## Or is the whole sweep done at once, when the button is let go?
func _sweeping() -> bool:
	return _edging() or tool == "land" and brush in Brushes.SWEEPS


## Show what the sweep will join on or take off.
func _show_sweep() -> void:
	if swath == null:
		swath = MeshInstance3D.new()
		swath.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(swath)
	var mesh := ImmediateMesh.new()
	swath.mesh = mesh
	if sweep.is_empty():
		return
	var line := sweep if sweep.size() > 1 else PackedVector2Array([sweep[0], sweep[0] + Vector2(0.05, 0)])
	mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
	for shape in Geometry2D.offset_polyline(line, brush_size, Geometry2D.JOIN_ROUND, Geometry2D.END_ROUND):
		if Geometry2D.is_polygon_clockwise(shape):       # what it goes round is left as it is
			continue
		for k in Geometry2D.triangulate_polygon(shape):
			var p: Vector2 = shape[k]
			mesh.surface_add_vertex(Vector3(p.x, maxf(game.land.at(p.x, p.y), 0.0) + 0.5 if game.land.on_board(p) else 0.5, p.y))
	mesh.surface_end()
	var paint: StandardMaterial3D = (bad if brush in ["cut", "dry", "clear"] else good).duplicate()
	paint.no_depth_test = true
	paint.cull_mode = BaseMaterial3D.CULL_DISABLED
	paint.albedo_color.a = 0.45
	swath.material_override = paint


func _finish_sweep() -> void:
	if brush in Brushes.SWEEPS:
		_finish_brush()
		return
	var op := {"what": "outline", "items": [], "ids": [], "grew": false}
	var way := sweep.duplicate()
	sweep.clear()
	_show_sweep()
	if way.is_empty():
		return
	var said: String = Outline.add(game, way, brush_size, op) if brush == "add" else Outline.cut(game, way, brush_size, op)
	if said != "":
		game.say(said)
	if said != "" and not said.begins_with("Some of it"):
		game.sounds.touch("refuse")
		return
	if op.grew:
		undos.clear()                     # what went before was measured on another grid
	undos.append(op)
	_trim()
	game.sounds.touch("hammer" if brush == "add" else "pry")
	game.changed()


func _finish_brush() -> void:
	var op := {"what": "brush"}
	var way := sweep.duplicate()
	sweep.clear()
	_show_sweep()
	if way.is_empty():
		return
	var said: String = Brushes.stroke(game, brush, way, brush_size, op)
	if said != "":
		game.say(said)
	if said != "" and not said.begins_with("Some of it"):
		game.sounds.touch("refuse")
		return
	undos.append(op)
	_trim()
	if brush in ["river", "lake", "sea"]:
		game.sounds.touch("splash")
	else:
		game.sounds.touch("pry" if brush == "clear" else "coal")
	game.changed()


## Where the pointer is at the level of the table, whether or not there is land.
func _level_point(at: Vector2) -> Vector2:
	var from: Vector3 = game.cam.project_ray_origin(at)
	var dir: Vector3 = game.cam.project_ray_normal(at)
	if dir.y > -0.02:
		return Vector2.INF
	var p := from - dir * from.y / dir.y
	return Vector2(p.x, p.z) if p.distance_to(from) < 3000.0 else Vector2.INF


func _choose_land(what: String) -> void:
	if what == "harbour":            # two tables, which have a place of their own
		game.add_harbour()
		_show_places()
		return
	if what == "coast":
		game.add_coast()
		_show_places()
		return
	if what == "airfield":
		game.add_airfield()
		_show_places()
		return
	if what == "fair":
		style = what
		place_first = Fair.why_not(game) == ""
		hint.text = "Click where the gardens should go, beside the land or on it. Their line joins any track close by. Q and E turn them."
		_show_places()
		return
	if what == "forest":
		game.add_forest()
		_show_places()
		return
	if what == "downtown":
		game.add_downtown()
		_show_places()
		return
	if what == "dock":
		game.add_docks()
		_show_places()
		return
	if what == "quarry":
		game.add_quarry()
		_show_places()
		return
	if what == "mountain":
		game.add_mountain()
		_show_places()
		return
	if what == "city":
		game.add_city()
		_show_places()
		return
	style = what
	hint.text = {"away": "Click a table to take it away. It must have no track on it.",
		"deep": "Click a table to cut it lower. Then you can dig deep valleys in it, and the water in them lies far down."}.get(what, HELP.table)
	_show_places()


## Lay out see-through shapes where a table can be joined on, or over those that can be taken away.
func _show_places() -> void:
	for p in plates.values():
		p.queue_free()
	plates.clear()
	if place_ghost:
		place_ghost.queue_free()
		place_ghost = null
	ribbon.mesh = null
	if tool != "table" or not open or style == "fair":
		return
	var places: Array = game.land.free_places()
	if style == "away":
		places = game.land.boards.filter(func(b): return game.why_keep_table(b) == "")
	elif style == "deep":
		places = game.land.boards.filter(func(b): return not game.land.deep.has(b))
	elif places.is_empty():
		hint.text = "That is as many tables as there is room for."
	for b in places:
		var n := MeshInstance3D.new()
		n.mesh = BoxMesh.new()
		var r: Rect2 = game.land.rect(b)
		n.mesh.size = Vector3(r.size.x - 3.0, 0.8, r.size.y - 3.0)
		n.position = Vector3(r.get_center().x, 9.0 if style == "away" else -1.0, r.get_center().y)
		n.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(n)
		plates[b] = n


## The table, or the place for one, under the pointer.
func _table_at(at: Vector2) -> Vector2i:
	var from: Vector3 = game.cam.project_ray_origin(at)
	var dir: Vector3 = game.cam.project_ray_normal(at)
	if dir.y > -0.01:
		return Vector2i(99, 99)
	var p := from - dir * from.y / dir.y
	return game.land.table_at(Vector2(p.x, p.z))


func _click_table(b: Vector2i) -> void:
	if style == "away":
		var why: String = game.why_keep_table(b) if b in game.land.boards else "There is no table there"
		if why != "":
			game.say(why)
			game.sounds.touch("refuse")
			return
		undos.clear()
		game.take_table(b)
		game.sounds.touch("pry")
	elif style == "deep" and plates.has(b):
		undos.append({"what": "deep", "board": b, "base": game.land.base.duplicate(), "mask": game.land.mask.duplicate()})
		game.deepen(b)
		game.sounds.touch("hammer")
		game.say("Cut lower. Now dig, under Land")
	elif plates.has(b):
		undos.clear()                     # what went before was measured on fewer tables
		game.add_table(b, style)
		undos.append({"what": "table", "board": b})
		game.sounds.touch("hammer")
	else:
		return
	_show_places()


func choose(k: String) -> void:
	kind = k
	row_from = Vector2.INF
	_drop_ghost()


func set_open(on: bool) -> void:
	open = on
	tray.visible = on
	tool = "track"
	_show_places()
	ring.visible = false
	ribbon.visible = false
	_drop_ghost()
	_stop_track()
	if on:
		pick("track")


func _ask_new() -> void:
	for c in shelf.get_children():
		c.queue_free()
	tool = "ask"
	_show_shelf(true)
	_drop_ghost()
	hint.text = "Start again? This clears the layout you have now."
	game._plate(shelf, "The whole railway", func(): game.start_again("harbour"), 310)
	game._plate(shelf, "Elderwick, as first built", func(): game.start_again("elderwick"), 300)
	game._plate(shelf, "A bare board", func(): game.start_again("bare"), 200)
	game._plate(shelf, "Keep this one", func(): pick("track"), 200)


# --- pointer --------------------------------------------------------------

func _drop_ghost() -> void:
	if ghost:
		ghost.queue_free()
		ghost = null
	ghost_kind = ""


## Where the pointer meets the land.
func on_land(at: Vector2) -> Vector2:
	if _edging():
		return _level_point(at)
	var from: Vector3 = game.cam.project_ray_origin(at)
	var dir: Vector3 = game.cam.project_ray_normal(at)
	var t := 0.0
	for i in 400:
		var p := from + dir * t
		var over: float = p.y - game.land.at(p.x, p.z)
		if over < 0.03 and game.land.on_board(Vector2(p.x, p.z)):
			return Vector2(p.x, p.z)
		t += clampf(over * 0.45, 0.05, 25.0)
		if t > 900.0:
			break
	return _level_point(at) if held and _sweeping() else Vector2.INF       # a river can run off the edge


func input(e: InputEvent) -> bool:
	if e is InputEventMouseButton and e.pressed:       # back to the table from typing
		catalogue.search.release_focus()
	if tool == "table" and style == "fair" and e is InputEventMouse:
		var p := _level_point(e.position)
		if p != Vector2.INF and p != under:
			under = p
			place_still = 0.0
		if e is InputEventMouseButton and e.button_index == MOUSE_BUTTON_LEFT:
			if e.pressed and p != Vector2.INF:
				_set_place()
			return true
		return false
	if tool == "table" and e is InputEventMouse:
		table_under = _table_at(e.position)
		if e is InputEventMouseButton and e.button_index == MOUSE_BUTTON_LEFT:
			if e.pressed:
				_click_table(table_under)
			return true
		return false
	if e is InputEventMouseMotion:
		under = on_land(e.position)
		if held and under != Vector2.INF:
			_drag()
		return held
	if e is InputEventMouseButton and e.button_index == MOUSE_BUTTON_LEFT:
		under = on_land(e.position)
		if e.pressed and tool == "remove" and game.tidy.vehicle_at(e.position) != null:
			game.tidy.quick(e.position)
		elif e.pressed and under != Vector2.INF:
			_press()
		elif not e.pressed:
			_release()
		return true
	if e is InputEventMouseButton and e.button_index == MOUSE_BUTTON_RIGHT and e.pressed:
		_stop_track()
		return false
	if e is InputEventKey and e.pressed:
		match e.keycode:
			KEY_Q:
				turn += PI / 12.0
				place_turn = wrapf(place_turn - PI / 12.0, -PI, PI)
				place_still = 0.0
			KEY_E:
				turn -= PI / 12.0
				place_turn = wrapf(place_turn + PI / 12.0, -PI, PI)
				place_still = 0.0
			KEY_ESCAPE: _stop_track()
			KEY_Z:
				if e.ctrl_pressed or e.meta_pressed:
					undo()
				else:
					return false
			_: return false
		return true
	return false


func _process(delta: float) -> void:
	if not open:
		return
	for b in plates:
		plates[b].material_override = (bad if style == "away" else good) if b == table_under else pale
	bad.albedo_color.a = 0.75 if fmod(Time.get_ticks_msec() * 0.001, 0.5) < 0.3 else 0.12
	ring.visible = tool == "land" and under != Vector2.INF
	if ring.visible:
		ring.position = Vector3(under.x, game.land.at(under.x, under.y) + 0.3 if game.land.on_board(under) else 0.3, under.y)
		ring.scale = Vector3(brush_size, 1.0, brush_size)
	if held and tool == "land" and under != Vector2.INF and not _sweeping():
		_shape(delta)
	ribbon.visible = tool == "track" and under != Vector2.INF
	if ribbon.visible:
		_show_track()
	if tool == "road" and under != Vector2.INF:
		ribbon.visible = true
		_show_road()
	if tool == "table" and style == "fair" and under != Vector2.INF:
		ribbon.visible = true
		_show_place(delta)
	if tool == "place" and under != Vector2.INF:
		_show_ghost()
	elif ghost:
		ghost.visible = false


func _press() -> void:
	held = true
	last = Vector2.INF
	match tool:
		"track": _click_track()
		"road": _click_road()
		"place":
			if Scenery.KINDS[kind].has("run"):
				_begin_row()
			else:
				_place()
		"remove": _remove()
		"land":
			if _sweeping():
				sweep = PackedVector2Array([under])
				_show_sweep()
				return
			level_at = game.land.at(under.x, under.y)
			undos.append({"what": "land", "land": game.land.keep()})
			_trim()


func _drag() -> void:
	if _sweeping():
		if not sweep.is_empty() and under.distance_to(sweep[-1]) > maxf(brush_size / 6.0, 1.0):
			sweep.append(under)
			_show_sweep()
		return
	if tool == "place" and row_from != Vector2.INF:
		_draw_row()
		return
	if tool == "place" and Scenery.KINDS[kind].get("many", false) and under.distance_to(last) > 4.5:
		_place()


func _release() -> void:
	if held and _sweeping():
		held = false
		_finish_sweep()
		return
	if held and tool == "land":
		game.sounds.dig(false)
		game.land.solidify()
		game.scenery.settle()
		game.changed()
	if row_from != Vector2.INF:
		row_from = Vector2.INF
		if row_done.is_empty():            # only a click: one piece, turned as it was shown
			last = Vector2.INF
			_place()
		else:
			undos.append({"what": "row", "ids": row_done})
			_trim()
	held = false


# --- places ---------------------------------------------------------------

## Hold the gardens over the railway: their ground, line, lake and buildings in outline.
func _show_place(delta: float) -> void:
	if place_ghost == null:
		place_ghost = MeshInstance3D.new()
		place_ghost.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		place_ghost.mesh = _place_shape()
		add_child(place_ghost)
	place_old = place_first and absf(place_turn) < 0.01 and under.distance_to(Fair.MIDDLE) < 30.0
	if place_old:
		place_at = Transform2D.IDENTITY
	elif place_still == 0.0:
		place_at = Fair.standing(under, place_turn)
		var near := Fair.gap(game.land, place_at)
		if near.length() < 60.0:                # close by: up against the land
			place_at = Fair.standing(under + near * (1.0 + 1.0 / maxf(near.length(), 1.0)), place_turn)
	var mid := place_at.get_origin()
	place_ghost.transform = Transform3D(Basis(Vector3.UP, -place_at.get_rotation()), Vector3(mid.x, 0.0, mid.y))
	var was := place_still
	place_still += delta
	if was == 0.0:
		place_why = "" if place_old else Fair.why_not_at(game, place_at)
		ribbon.mesh = null
	elif was < 0.25 and place_still >= 0.25 and place_why == "" and not place_old:     # at rest: see what the line would join
		var parts := []
		for j in Fair.best_join(game, place_at, 4)[1]:
			parts.append(Trackwork.sweep(j[0].pts, 0.0, [Vector2(-1.5, 1.0), Vector2(1.5, 1.0)], j[0].ups))
		if not parts.is_empty():
			var m := ArrayMesh.new()
			Trackwork.surface(m, parts, good)
			ribbon.mesh = m
	place_ghost.material_override = good if place_why == "" else bad


func _place_shape() -> ArrayMesh:
	var parts := []
	var r: Rect2 = Fair.SITE
	var rim := PackedVector2Array()
	for q in [[r.end, 0.0], [Vector2(r.position.x, r.end.y), PI / 2.0], [r.position, PI], [Vector2(r.end.x, r.position.y), -PI / 2.0]]:
		var c: Vector2 = q[0] - Vector2(1, 1).rotated(q[1]).round() * Fair.CORNER
		for k in 9:
			rim.append(c + Vector2.from_angle(q[1] + PI / 2.0 * k / 8.0) * Fair.CORNER)
	rim.append(rim[0])
	parts.append(Trackwork.sweep(rim, 0.0, [Vector2(-0.8, 1.2), Vector2(0.8, 1.2)]))
	parts.append(Trackwork.sweep(Fair.ring(), 0.0, [Vector2(-1.5, 1.0), Vector2(1.5, 1.0)]))
	parts.append(Trackwork.sweep(PackedVector2Array([Fair.TIP, Fair.TIP.lerp(Fair.TAILS[0], 0.5), Fair.TAILS[0]]), 0.0, [Vector2(-1.5, 1.0), Vector2(1.5, 1.0)]))
	parts.append(Trackwork.sweep(PackedVector2Array(Fair._round(Fair.LAKE, Fair.WIDE)), 0.0, [Vector2(-0.5, 1.0), Vector2(0.5, 1.0)]))
	for q in Fair.paths():
		parts.append(Trackwork.sweep(PackedVector2Array(q[1]), 0.0, [Vector2(-0.5, 0.9), Vector2(0.5, 0.9)]))
	var m := ArrayMesh.new()
	Trackwork.surface(m, parts, null)
	for q in Fair.RIDES:
		var b: Array = Scenery.KINDS[q[0]].box
		var tool_ := SurfaceTool.new()
		var box := BoxMesh.new()
		var high: float = clampf(game.scenery.height(q[0]), 1.0, 20.0)
		box.size = Vector3(b[0] * 2.0, high, b[2] - b[1])
		tool_.append_from(box, 0, Transform3D(Basis(Vector3.UP, q[3]), Vector3(q[1], high / 2.0, q[2])) * Transform3D(Basis(), Vector3(0, 0, (b[1] + b[2]) / 2.0)))
		tool_.commit(m)
	return m


func _set_place() -> void:
	var why := ""
	if place_old:
		var was: Dictionary = game.snapshot()
		game.add_fair()
		undos.assign([{"what": "place", "game": was}])
	else:
		_show_place(0.0)
		why = game.set_gardens(place_at)
	if why != "":
		game.say(why)
		game.sounds.touch("refuse")
		return
	if not place_old:
		game.say("The gardens have been set down" + (", and joined to the line" if game.land.sites[-1].joined else ". Lay track to the end of their line to bring trains"))
		game.sounds.touch("hammer")
	pick("track")


# --- rows -----------------------------------------------------------------

## A wall or fence begins where another ends, if that is close by.
func _begin_row() -> void:
	row_from = under
	row_done = []
	var best := 1.6
	for i in game.scenery.of(kind):
		for p in ends(i):
			if p.distance_to(under) < best:
				best = p.distance_to(under)
				row_from = p


static func ends(i: Dictionary) -> Array:
	var long: float = Scenery.KINDS[i.kind].run
	var along := Vector2(1, 0).rotated(-i.turn) * long
	var a := Vector2(i.x, i.z)
	return [a, a + along] if i.kind == "fence" else [a - along / 2.0, a + along / 2.0]


## Lay pieces end to end towards the pointer, as many as there is length for.
func _draw_row() -> void:
	var long: float = Scenery.KINDS[kind].run
	for k in 40:
		if under.distance_to(row_from) < long:
			break
		var s := _spot()
		row_from += (under - row_from).normalized() * long
		if game.scenery.fits(kind, s[0], s[1]) != "":
			continue
		row_done.append(game.scenery.add(kind, s[0].x, s[0].y, s[1]).id)
		game.sounds.touch("spade")
		catalogue.used(kind)
		game.changed()


# --- land -----------------------------------------------------------------

func _shape(delta: float) -> void:
	game.sounds.dig(true)
	if brush in ["raise", "lower", "level", "smooth"]:
		var pace: float = {"raise": 9.0, "lower": 7.0, "level": 7.0, "smooth": 9.0}[brush]
		game.land.sculpt(under, brush_size, brush, pace * delta, level_at)
	else:
		game.land.paint(under, brush_size * 0.7, brush)
	game.land.push()


# --- things ---------------------------------------------------------------

func _spot() -> Array:
	if row_from != Vector2.INF and under.distance_to(row_from) > 0.5:
		var along: Vector2 = (under - row_from).normalized()
		return [row_from if kind == "fence" else row_from + along * Scenery.KINDS[kind].run / 2.0, -along.angle()]
	if Scenery.KINDS[kind].has("snap"):
		return game.scenery.beside_track(kind, under)
	if kind == "signal":             # beside the track, for trains that have it on their left
		var hit: Array = game.plan.nearest(under, 7.0)
		if not hit.is_empty() and hit[0] > 0.1:
			var out: Vector2 = (under - hit[3]).normalized()
			var h: Vector2 = game.plan.heading(hit[1], hit[2])
			return Signals.beside(hit[3], h if Vector2(h.y, -h.x).dot(out) > 0.0 else -h)
	return [under, turn]


func _show_ghost() -> void:
	if ghost_kind != kind:
		_drop_ghost()
		ghost = game._put(Scenery.KINDS[kind].get("model", kind), Vector3.ZERO, 0.0, self)
		ghost_kind = kind
	var s := _spot()
	ghost.visible = not s.is_empty()
	if s.is_empty():
		return
	var y: float = s[2] if Scenery.KINDS[kind].has("snap") else game.land.water_at(s[0]) + Scenery.KINDS[kind].above if Scenery.KINDS[kind].has("above") else 0.0 if Scenery.KINDS[kind].has("level") else game.land.at(s[0].x, s[0].y)
	ghost.transform = Transform3D(Basis(Vector3.UP, s[1]), Vector3(s[0].x, y, s[0].y))
	var why: String = game.scenery.fits(kind, s[0], s[1])
	if why == "" and s.size() > 2:
		why = game.scenery.track_unfit(kind, s[3])
	for m in ghost.find_children("*", "MeshInstance3D", true, false):
		m.material_overlay = good if why == "" else bad


func _place() -> void:
	var s := _spot()
	if s.is_empty():
		game.say("%s goes beside a track" % Scenery.label(kind))
		return
	var why: String = game.scenery.fits(kind, s[0], s[1])
	if why == "" and s.size() > 2:
		why = game.scenery.track_unfit(kind, s[3])
	if why != "":
		if last == Vector2.INF:
			game.say(why)
			game.sounds.touch("refuse")
		return
	var spec: Dictionary = Scenery.KINDS[kind]
	last = under
	var op := {"what": "add", "gone": []}
	if spec.has("bare"):                     # nothing grows in a yard, and little where there is coming and going
		op.mask = game.land.mask.duplicate()
		game.land.wear(s[0], s[1], spec.box, spec.bare)
		game.land.push()
	if spec.get("flat", false) or spec.has("snap") or spec.has("level"):
		op.base = game.land.base.duplicate()
		var y: float = s[2] if spec.has("snap") else game.land.at(s[0].x, s[0].y)
		if spec.has("level"):
			game.land.sink(s[0], true)
		else:
			game.land.level(s[0], s[1], spec.box, y)
		game.land.push()
		# clear any trees and bushes from the site
		for i in game.scenery.items.values():
			if Scenery.KINDS[i.kind].get("many", false) or i.kind == "fence":
				var q: Vector2 = (Vector2(i.x, i.z) - s[0]).rotated(s[1])
				var into: bool = Scenery.SPREAD.has(i.kind) and game.scenery.solid(kind) and game.scenery.wall(kind, s[0].x, s[0].y, s[1], Vector2(i.x, i.z)) < Scenery.SPREAD[i.kind][0] * i.scale * 0.8
				if into or absf(q.x) < spec.box[0] + 1.5 and q.y > spec.box[1] - 1.5 and q.y < spec.box[2] + 1.5:
					op.gone.append(i)
		for i in op.gone:
			game.scenery.remove(i.id)
	var extra := {"y": s[2]} if spec.has("snap") else {}
	if spec.get("many", false):
		extra = {"scale": randf_range(0.72, 1.15), "tint": Color(randf_range(0.8, 1.2), randf_range(0.85, 1.1), randf_range(0.75, 1.05))}
	op.id = game.scenery.add(kind, s[0].x, s[0].y, randf() * TAU if spec.get("many", false) else s[1], extra).id
	if kind == "turntable":
		game.tables.add(op.id, -s[1])
		game.works.touch([])
	undos.append(op)
	_trim()
	catalogue.used(kind)
	if op.has("base"):
		game.land.solidify()
		game.scenery.settle()
	game.sounds.touch("spade" if spec.box[0] < 1.6 or kind == "fence" else "hammer")
	game.changed()


func _remove() -> void:
	var id: int = game.scenery.under(under)
	var hit: Array = game.plan.nearest(under, 2.2)
	if id < 0 and hit.is_empty():
		var lane := Roads.nearest(game, under, 2.4)
		if not lane.is_empty():
			_note_roads()
			var all: Array = game.scenery.lanes().duplicate()
			var pts: PackedVector2Array = all[lane[1]]
			all.remove_at(lane[1])
			game.scenery.set_lanes(all)
			Roads.forget(game, pts)
			for r in all:                       # where it met another, that one stays
				for i in range(0, r.size() - 1, 3):
					if not Array(pts).all(func(p): return p.distance_to(r[i]) > 9.0):
						game.land.pave(r[i], r[mini(i + 3, r.size() - 1)], Roads.WIDE)
			_roads_changed(pts)
			game.sounds.touch("pry")
		return
	if id >= 0 and (hit.is_empty() or not game.hidden(under)):
		take(id)
		return
	else:
		var e: int = hit[1]
		var why := why_keep(e)
		if why != "":
			game.say(why)
			return
		undos.append({"what": "lift", "edge": e, "data": game.plan.edges[e].duplicate(true)})
		_lift(e)
	_trim()
	game.sounds.touch("pry")
	game.changed()


## Put away one thing. It can be undone.
func take(id: int) -> bool:
	var i: Dictionary = game.scenery.items[id]
	if i.kind == "turntable":
		if not game.tables.is_free(id):
			game.say("There is a train on it")
			return false
		_clear_table(id)
	else:
		game.scenery.remove(id)
	undos.append({"what": "take", "item": i})
	_trim()
	game.sounds.touch("pry")
	game.changed()
	return true


## Take a turntable away and fill in its pit.
func _clear_table(id: int) -> void:
	var c: Vector2 = game.tables.centre(id)
	game.tables.remove(id)
	game.scenery.remove(id)
	game.land.sink(c, false)
	game.land.push()
	game.land.solidify()
	game.tables.refresh()
	game.works.touch([])
	game.scenery.settle()


func why_keep(e: int) -> String:
	for t in game.railway.trains:
		if t.segs.any(func(s): return s[0] == e):
			return "There is a train on that track"
	if game.railway.is_wrecked():
		return "Clear the wreck first"
	for p in game.plan.edges[e].pts:
		if game.first_tunnel(p):
			return "The tunnel line has to stay"
	return ""


func _lift(e: int) -> void:
	var beside: Array = []
	for end in [Vector2i(e, 0), Vector2i(e, 1)]:
		for a in game.plan.links[end]:
			beside.append(a.x)
	var laid: bool = game.plan.edges[e].laid
	game.plan.remove(e)
	if laid:
		_press_land()
	game.works.touch([e] + beside)
	game.scenery.find_crossings()


func _press_land() -> void:
	game.land.relay(game.plan.alive().filter(func(i): return game.plan.edges[i].laid).map(func(i): return game.plan.edges[i]))
	game.land.push()
	game.land.solidify()
	game.scenery.settle()


# --- undo -----------------------------------------------------------------

func _trim() -> void:
	if undos.size() > 40:
		undos.pop_front()


func undo() -> void:
	_stop_track()
	if undos.is_empty():
		game.say("Nothing to undo")
		return
	var op: Dictionary = undos.back()
	match op.what:
		"table":
			var why: String = game.why_keep_table(op.board)
			if why != "":
				game.say(why)
				return
			undos.clear()
			game.take_table(op.board)
			_show_places()
			return
		"outline":
			Outline.undo(game, op)
			if op.grew:
				undos.clear()
				game.changed()
				return
		"road":
			game.scenery.road = op.road
			game.scenery.roads = op.roads
			for i in op.gone:
				game.scenery.add(i.kind, i.x, i.z, i.turn, i)
			game.land.base = op.base
			game.land.mask = op.mask
			_press_land_all()
			game.life.reset()
			game.works.rebuild()
		"place":
			undos.clear()
			game.from_dict(op.game)
			_show_places()
			game.changed()
			return
		"deep":
			game.land.base = op.base
			game.land.mask = op.mask
			game.land.deep.erase(op.board)
			_press_land_all()
			game.table_cut()
			_show_places()
		"land":
			game.land.put_back(op.land)
			_press_land_all()
			game.boards.reflow(game.land.boards)
		"brush":
			Brushes.undo(game, op)
		"add":
			if game.scenery.items.has(op.id):
				if game.scenery.items[op.id].kind == "turntable":
					if not game.tables.is_free(op.id):
						game.say("There is a train on it")
						return
					_clear_table(op.id)
				else:
					game.scenery.remove(op.id)
			for i in op.gone:
				game.scenery.add(i.kind, i.x, i.z, i.turn, i)
			if op.has("mask"):
				game.land.mask = op.mask
				game.land.push()
			if op.has("base"):
				game.land.base = op.base
				_press_land_all()
		"row":
			for id in op.ids:
				if game.scenery.items.has(id):
					game.scenery.remove(id)
		"take":
			var i: Dictionary = op.item
			game.scenery.add(i.kind, i.x, i.z, i.turn, i)
			if i.kind == "turntable":
				game.land.sink(Vector2(i.x, i.z), true)
				game.land.push()
				game.land.solidify()
				game.tables.add(i.id, -i.turn)
				game.works.touch([])
				game.scenery.settle()
		"lift":
			game.plan.edges[op.edge] = op.data
			for k in 2:
				game.plan.links[Vector2i(op.edge, k)] = []
			game.plan.refresh()
			heal(op.edge)
			_press_land()
			game.works.touch([op.edge])
			game.scenery.find_crossings()
		"lay":
			var why := why_keep(op.edge)
			if why != "":
				game.say(why)
				return
			_lift(op.edge)
	undos.pop_back()
	game.changed()


func _press_land_all() -> void:
	game.land.height = game.land.base.duplicate()
	for k in game.land.W * game.land.D:
		game.land.mask[k * 4 + 3] = 255
	_press_land()


## Track that was laid up to a slope without being brought to its height, and so never joined: bring it to
## the right height over its first stretch, and join it.
func mend_gaps() -> void:
	var plan: TrackPlan = game.plan
	for end in plan.open_ends():
		if not plan.edges[end.x].laid:
			continue
		for o in plan.links.keys():
			if o.x == end.x or not plan.edges[o.x] or plan.end_pos(o).distance_to(plan.end_pos(end)) > 0.3 or plan.end_heading(o).dot(plan.end_heading(end)) > -0.95:
				continue
			var gap: float = plan.end_up(o) - plan.end_up(end)
			var e: Dictionary = plan.edges[end.x]
			if absf(gap) > 2.5 or plan.links[o].size() > 1 or e.len < 50.0:
				continue
			if e.up.is_empty():
				e.up = PackedFloat32Array()
				e.up.resize(e.pts.size())
			var n: int = e.pts.size()
			for i in n:
				var d: float = e.len * (i if end.y == 0 else n - 1 - i) / (n - 1)
				e.up[i] += gap * (1.0 - smoothstep(0.0, clampf(absf(gap) * 45.0, 30.0, e.len - 5.0), d))
			if end.y == 0:
				e.pts[0] = plan.end_pos(o)
			else:
				e.pts[n - 1] = plan.end_pos(o)
			heal(end.x)
			break


## Join an edge to whatever other ends it touches and lines up with.
func heal(e: int) -> void:
	var plan: TrackPlan = game.plan
	for k in 2:
		var mine := Vector2i(e, k)
		for o in plan.links.keys():
			if o.x != e and plan.edges[o.x] and plan.end_pos(o).distance_to(plan.end_pos(mine)) < 0.06 and absf(plan.end_up(o) - plan.end_up(mine)) < 0.3 and plan.end_heading(o).dot(plan.end_heading(mine)) < -0.97:
				plan.connect_ends(mine, o)
	plan.refresh()


# --- track ----------------------------------------------------------------

func _name_hill() -> void:
	hill_button.text = "High hills: %s" % ("tunnel" if tunnelling else "cutting")


## Choose how high the next piece of track is to end.
func _climb(by: float) -> void:
	climb = clampf(climb + by, -9.0, 18.0)
	if is_instance_valid(level_sign):
		level_sign.text = "On the level" if climb == 0.0 else "%d cm %s" % [absf(climb), "up" if climb > 0.0 else "down"]


func _stop_track() -> void:
	start = {}
	plan_now = {}


## What the pointer would join: a loose end, the middle of a track, a line beside one, or nothing.
func _snap(p: Vector2) -> Dictionary:
	var plan: TrackPlan = game.plan
	for id in game.tables.ids():      # the edge of a turntable, pointing straight at its middle
		var c: Vector2 = game.tables.centre(id)
		var d := p.distance_to(c)
		if d > 6.0 and d < 14.5:
			var way := (p - c).normalized()
			var a: float = game.tables.angle(id)
			for half in 2:
				if absf(angle_difference(way.angle(), a + PI * half)) < 0.16:
					way = Vector2.from_angle(a + PI * half)
			return {"at": c + way * game.tables.R, "way": way, "table": id, "up": 0.0}
	for end in plan.open_ends():
		if plan.end_pos(end).distance_to(p) < 3.2:
			return {"at": plan.end_pos(end), "end": end, "way": plan.end_heading(end), "up": plan.end_up(end)}
	var hit: Array = plan.nearest(p, 7.0)
	if not hit.is_empty() and not game.hidden(hit[3]):
		if hit[0] < 2.0:
			return {"at": hit[3], "edge": hit[1], "along": hit[2], "line": plan.heading(hit[1], hit[2]), "up": plan.up(hit[1], hit[2])}
		if absf(hit[0] - BESIDE) < 1.3:
			var side: Vector2 = (p - hit[3]).normalized()
			return {"at": hit[3] + side * BESIDE, "line": plan.heading(hit[1], hit[2]), "beside": true, "up": plan.up(hit[1], hit[2])}
	return {"at": p}


func _facing(line: Vector2, want: Vector2) -> Vector2:
	return line if line.dot(want) >= 0.0 else -line


## The piece from the chosen start to the pointer, and what is wrong with it if anything.
func _propose() -> Dictionary:
	return propose(start, _snap(under))


func propose(a: Dictionary, b: Dictionary) -> Dictionary:
	var go: Vector2 = b.at - a.at
	if go.length() < 6.0:
		return {"pts": PackedVector2Array(), "why": "Too short"}
	var ha := Vector2.ZERO
	if a.has("way"):
		ha = a.way
	elif a.has("line"):
		ha = _facing(a.line, go)
	var tries := [Vector2.ZERO]
	if b.has("way"):
		tries = [-b.way]
	elif b.has("line"):
		tries = [b.line, -b.line]
	var best := {}
	for hb in tries:
		var pts := TrackPlan.curve(a.at, ha, b.at, hb)
		if pts.size() < 3:
			continue
		pts = TrackPlan.even(pts)
		var l := TrackPlan.measure(pts)
		var score := l + (1000.0 if TrackPlan.tightest(pts) < MIN_RADIUS else 0.0)
		if best.is_empty() or score < best.score:
			best = {"pts": pts, "score": score, "b": b, "hb": hb}
	if best.is_empty():
		return {"pts": PackedVector2Array(), "why": "It cannot bend that way"}
	var from: float = a.get("up", 0.0)
	var to: float = b.up if _joined(b) or b.has("beside") else climb
	best.ups = PackedFloat32Array()
	best.span = PackedByteArray()
	if from != 0.0 or to != 0.0:
		var l := TrackPlan.measure(best.pts)
		var clear := minf(14.0, l / 5.0)       # level through the points, where it leaves another track
		var marks := [[clear if a.has("edge") else 3.0, from], [l - (clear if b.has("edge") else 3.0), to]]
		if a.has("edge") and not ha.is_zero_approx():       # off a slope: keep to it until the two are apart
			var fall: float = game.plan.grade(a.edge, a.along) * (1.0 if game.plan.heading(a.edge, a.along).dot(ha) > 0.0 else -1.0)
			if absf(fall) > 0.004 and l > 90.0:
				marks = [[0.0, from], [40.0, from + fall * 40.0], marks[1]]
		best.ups = TrackPlan.climb(best.pts, marks)
		best.span = Bridges.needed(best.pts, best.ups, game.land)
	elif game.land.painted:                  # level track needs one only over a river
		var flat := PackedFloat32Array()
		flat.resize(best.pts.size())
		best.span = Bridges.needed(best.pts, flat, game.land)
		if not best.span.is_empty():
			best.ups = flat
	if tunnelling:
		best.span = Tunnels.mark(best.span, best.pts, best.ups, game.land)
	best.why = _fault(best.pts, a, b, best.ups, best.span)
	return best


func _joined(s: Dictionary) -> bool:
	return s.has("end") or s.has("edge") or s.has("table")


func _fault(pts: PackedVector2Array, a: Dictionary, b: Dictionary, ups := PackedFloat32Array(), span := PackedByteArray()) -> String:
	if TrackPlan.tightest(pts) < MIN_RADIUS:
		return "Too sharp a curve"
	var l := TrackPlan.measure(pts)
	if TrackPlan.steepest(ups, l) > TrackPlan.STEEPEST + 0.002:
		return "Too steep. Make it longer, or climb less"
	var dark := _tunnel_fault(pts, ups, span)
	if dark != "":
		return dark
	for i in range(0, pts.size(), 3):
		var p := pts[i]
		var high: float = 0.0 if ups.is_empty() else ups[i]
		if not game.land.on_board(p, 4.0) and not (promised.is_valid() and [Vector2(-4, -4), Vector2(4, -4), Vector2(-4, 4), Vector2(4, 4)].all(func(d): return game.land.on_board(p + d) or promised.call(p + d))):
			return "Too near the edge of the table. You can join another on, under Tables"
		if game.has_hill() and game.near_tunnel(p):
			return "The tunnel is in the way"
		var from_a := l * i / (pts.size() - 1)
		for t in game.tables.ids():
			var out: float = game.tables.centre(t).distance_to(p)
			var mine: bool = a.get("table", -1) == t and from_a < 3.5 or b.get("table", -1) == t and l - from_a < 3.5
			if out < game.tables.R - 0.1 or out < 13.0 and not mine:
				return "The turntable is in the way"
		var under_hill: bool = not span.is_empty() and span[i] == 2
		if under_hill:
			continue
		var below: Array = game.plan.nearest(p, 4.3, 1 << 30, -1, high - 4.0, 4.1)
		if not below.is_empty() and game.plan.way(below[1], below[2]) == 2:
			return "There is a tunnel just underneath. Go higher, or round"
		for m in game.tunnels.mouths():
			var q := p - Vector2(m[0].x, m[0].z)
			if absf(m[0].y - high) < 9.0 and q.dot(m[1]) < 0.5 and q.dot(m[1]) > -4.5 and absf(q.cross(m[1])) < 9.0:
				return "The tunnel mouth is in the way"
		var away := minf(from_a if _joined(a) else INF, l - from_a if _joined(b) else INF)
		var hit: Array = game.plan.nearest(p, 4.3, 1 << 30, -1, high, TrackPlan.CLEARANCE)
		if not hit.is_empty() and away > 27.0:
			return "Too close to another track" if absf(game.plan.up(hit[1], hit[2]) - high) < 2.0 else "It needs to be %d cm above or below the other track" % ceili(TrackPlan.CLEARANCE)
		var id: int = game.scenery.under(p, 1.7)
		if id >= 0 and game.scenery.items[id].kind != "turntable" and Scenery.KINDS[game.scenery.items[id].kind].box[0] > 1.5 and game.scenery.items[id].kind != "fence":
			return "%s is in the way" % Scenery.label(game.scenery.items[id].kind)
	for s in [a, b]:
		if s.has("table"):
			var c: Vector2 = game.tables.centre(s.table)
			for end in game.tables.approaches(s.table):
				if absf(angle_difference((game.plan.end_pos(end) - c).angle(), (s.at - c).angle())) < 0.44:
					return "Too close to the next track round"
		if s.has("edge"):
			var e: Dictionary = game.plan.edges[s.edge]
			if s.along < 4.0 or s.along > e.len - 4.0:
				return "Too near the end of that track to join"
		if s.has("end") or s.has("edge"):
			if not _room(s, pts):
				return "There are already points here"
	return ""


## A tunnel has to have both its ends in the open, with room for the mouths, and nothing close beside it.
func _tunnel_fault(pts: PackedVector2Array, ups: PackedFloat32Array, span: PackedByteArray) -> String:
	for r in Tunnels._blocks(span):
		if r.x < 14 or r.y > span.size() - 15:
			return "Start and finish outside the hill, in one piece, and it will tunnel through"
		for i in range(r.x, r.y + 1, 3):
			var p := pts[i]
			var high: float = 0.0 if ups.is_empty() else ups[i]
			var in_by := mini(i - r.x, r.y - i) * TrackPlan.GRAIN
			var way: Vector2 = (pts[i + 1] - pts[i - 1]).normalized() * (1.0 if i - r.x < r.y - i else -1.0)
			var hit: Array = game.plan.nearest(p, 9.0 if in_by < 5.0 else 5.5, 1 << 30, -1, high, 8.0)
			if not hit.is_empty() and (in_by > 9.0 or (hit[3] - p).dot(way) > -2.0):
				return "Other track is too close to the tunnel"
			if game.land.at(p.x, p.y) < game.land.water_at(p):
				return "There is water over the tunnel"
			if in_by < 3.0:
				if not game.land.on_board(p, 8.5):
					return "There is no room for the tunnel mouth so near the edge"
				var id: int = game.scenery.under(p, 7.0)
				if id >= 0 and Scenery.KINDS[game.scenery.items[id].kind].box[0] > 1.5 and game.scenery.items[id].kind != "fence":
					return "%s is where the tunnel mouth would be" % Scenery.label(game.scenery.items[id].kind)
	return ""


## An end can lead two ways at most.
func _room(s: Dictionary, _pts: PackedVector2Array) -> bool:
	return not s.has("end") or game.plan.links[s.end].size() < 2


func _show_track() -> void:
	var m := ArrayMesh.new()
	if start.is_empty():
		var s := _snap(under)
		var h: Vector2 = s.get("way", s.get("line", Vector2.RIGHT))
		Trackwork.surface(m, [Trackwork.sweep(PackedVector2Array([s.at - h * 0.8, s.at + h * 0.8]), 0.0, [Vector2(-1.6, 1.0 + s.get("up", 0.0)), Vector2(1.6, 1.0 + s.get("up", 0.0))])], good)
		plan_now = {}
	else:
		plan_now = _propose()
		if plan_now.pts.size() > 2:
			var ups: PackedFloat32Array = plan_now.get("ups", PackedFloat32Array())
			var parts := [Trackwork.sweep(plan_now.pts, 0.0, [Vector2(-1.5, 1.0), Vector2(1.5, 1.0)], ups)]
			for r in Tunnels._blocks(plan_now.get("span", PackedByteArray())):       # dashes over the hill, where it goes under
				for i in range(r.x, r.y - 8, 20):
					var dash: PackedVector2Array = plan_now.pts.slice(i, i + 11)
					var over := PackedFloat32Array()
					for q in dash:
						over.append(game.land.at(q.x, q.y) + 0.3)
					if dash.size() > 2:
						parts.append(Trackwork.sweep(dash, 0.0, [Vector2(-1.5, 0.4), Vector2(1.5, 0.4)], over))
			Trackwork.surface(m, parts, good if plan_now.why == "" else bad)
	ribbon.mesh = m


# --- roads ----------------------------------------------------------------

func _show_road() -> void:
	var m := ArrayMesh.new()
	var pts := PackedVector2Array()
	if start.is_empty():
		var s := Roads.snap(game, under)
		var h: Vector2 = s.get("way", Vector2.RIGHT)
		pts = PackedVector2Array([s.at - h * 1.2, s.at, s.at + h * 1.2])
		plan_now = {"why": ""}
	else:
		plan_now = Roads.propose(game, start, under)
		pts = plan_now.pts
	if pts.size() > 2:
		var over := PackedFloat32Array()
		for p in pts:
			over.append(game.land.at(p.x, p.y) + 0.5)
		Trackwork.surface(m, [Trackwork.sweep(pts, 0.0, [Vector2(-1.9, 0.0), Vector2(1.9, 0.0)], over)], good if plan_now.why == "" else bad)
	ribbon.mesh = m


func _click_road() -> void:
	if start.is_empty():
		start = Roads.snap(game, under)
		game.sounds.touch("spade")
		return
	plan_now = Roads.propose(game, start, under)
	if plan_now.why != "":
		game.say(plan_now.why)
		game.sounds.touch("refuse")
		return
	lay_road(plan_now.pts, start, plan_now.b)
	game.sounds.touch("spade")
	var met: bool = plan_now.b.has("lane") or not Roads.nearest(game, plan_now.b.at, 0.5).is_empty() and plan_now.b.at != under
	var to: Vector2 = plan_now.pts[-1]
	_stop_track()
	if not met:
		start = Roads.snap(game, to)


func lay_road(pts: PackedVector2Array, a := {}, b := {}) -> void:
	_note_roads()
	var was: Dictionary = game.scenery.items.duplicate()
	Roads.lay(game, pts, a, b)
	undos.back().gone = was.values().filter(func(i): return not game.scenery.items.has(i.id))
	_roads_changed(pts)


func _note_roads() -> void:
	undos.append({"what": "road", "base": game.land.base.duplicate(), "mask": game.land.mask.duplicate(), "road": game.scenery.road.duplicate(), "roads": game.scenery.roads.duplicate(true), "gone": []})
	_trim()


func _roads_changed(pts: PackedVector2Array) -> void:
	game.land.push()
	game.land.solidify()
	game.scenery.settle()
	game.life.reset()
	# a viaduct moves its piers out of the road
	var over := {}
	for p in pts:
		var hit: Array = game.plan.nearest(p, 4.0)
		if not hit.is_empty() and game.plan.way(hit[1], hit[2]) == 1:
			over[hit[1]] = true
	if not over.is_empty():
		game.works.touch(over.keys())
	game.changed()


func _click_track() -> void:
	if start.is_empty():
		start = _snap(under)
		if start.has("line") and start.has("beside"):
			start.erase("beside")
		game.sounds.touch("spade")
		return
	plan_now = _propose()
	if plan_now.why != "":
		game.say(plan_now.why)
		game.sounds.touch("refuse")
		return
	var end := lay(plan_now.pts, start, plan_now.b, plan_now.ups, plan_now.span)
	game.sounds.touch("hammer")
	# carry on from where this piece stopped, unless it has joined something
	if _joined(plan_now.b):
		_stop_track()
	else:
		start = {"at": game.plan.end_pos(end), "end": end, "way": game.plan.end_heading(end), "up": game.plan.end_up(end)}


## Lay a piece of track, cutting into existing track where it joins. Returns its far end.
func lay(pts: PackedVector2Array, a := {}, b := {}, ups := PackedFloat32Array(), span := PackedByteArray()) -> Vector2i:
	var plan: TrackPlan = game.plan
	var touched: Array = []
	for s in [a, b]:
		if s.has("edge"):
			# an earlier cut may have moved this spot on to another edge
			var hit: Array = plan.nearest(s.at, 1.0, 1 << 30, -1, s.get("up", 0.0))
			touched.append(hit[1])
			touched.append(game.railway.split_edge(hit[1], hit[2]))
			var spot: Vector2 = plan.end_pos(Vector2i(hit[1], 1))
			if s == a:
				pts[0] = spot
			else:
				pts[-1] = spot
	var e := plan.add_edge(pts, true, ups, span)
	plan.refresh()
	heal(e)
	# trees and hedges in the way are cleared
	var mouths := []
	for r in Tunnels.stretches(plan.edges[e]):
		mouths.append_array([plan.at(e, r[0]), plan.at(e, r[1])])
	for i in game.scenery.items.values():
		if Scenery.KINDS[i.kind].box[0] <= 1.5 or i.kind == "fence":
			var hit: Array = plan.nearest(Vector2(i.x, i.z), 3.0)
			if not hit.is_empty() and hit[1] == e and plan.way(e, hit[2]) != 2:
				game.scenery.remove(i.id)
				continue
			for m in mouths:
				if m.distance_to(Vector2(i.x, i.z)) < 8.0:
					game.scenery.remove(i.id)
					break
	game.land.lay(plan.edges[e])
	game.land.push()
	game.land.solidify()
	game.works.touch([e] + touched)
	game.scenery.settle()
	undos.append({"what": "lay", "edge": e})
	_trim()
	game.changed()
	return Vector2i(e, 1)
