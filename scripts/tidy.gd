extends PanelContainer
## Putting things away. Right-click a train or anything on the table and a small card comes up beside it;
## or point at it and press Delete. Either way the card then offers to bring it back.

const Vehicle = preload("res://scripts/vehicle.gd")
const Scenery = preload("res://scripts/scenery.gd")

var game
var col: VBoxContainer
var title: Label
var doing: Label              # what the train is about
var about = null
var at := Vector2.ZERO
var left := 0.0               # how long the offer to bring it back stays up
var bring := Callable()       # what brings back the last thing put away


func setup(g, ui: Control) -> void:
	game = g
	visible = false
	var s := StyleBoxFlat.new()
	s.bg_color = Color("3a2413")
	s.border_color = Color("d9b36a")
	s.set_border_width_all(2)
	s.set_corner_radius_all(6)
	s.set_content_margin_all(14)
	s.shadow_color = Color(0, 0, 0, 0.45)
	s.shadow_size = 8
	add_theme_stylebox_override("panel", s)
	col = VBoxContainer.new()
	col.add_theme_constant_override("separation", 8)
	add_child(col)
	title = Label.new()
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_color_override("font_color", Color("f0cf86"))
	col.add_child(title)
	doing = Label.new()
	doing.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	doing.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	doing.custom_minimum_size.x = 290
	doing.add_theme_font_size_override("font_size", 17)
	col.add_child(doing)
	ui.add_child(self)


func _doing() -> void:
	if about != null and about in game.railway.vehicles:
		doing.text = game.crew.orders(about.train)
		doing.visible = true


func _process(delta: float) -> void:
	if visible and about != null:
		_doing()
	if visible and left > 0.0 and not get_global_rect().has_point(get_global_mouse_position()):
		left -= delta
		if left <= 0.0:
			close()


func close() -> void:
	visible = false
	left = 0.0


func _show(words: String, rows: Array) -> void:
	title.text = words
	about = null
	doing.visible = false
	for b in col.get_children():
		if b != title and b != doing:
			col.remove_child(b)
			b.queue_free()
	for r in rows:
		game._plate(col, r[0], r[1], 290)
	visible = true
	reset_size()
	var room := get_parent_area_size()
	position = (get_parent() as Control).get_global_transform().affine_inverse() * at + Vector2(14, 10)
	position = position.clamp(Vector2(8, 8), (room - get_combined_minimum_size() - Vector2(8, 8)).max(Vector2(8, 8)))


# --- what is under the pointer -----------------------------------------------

func vehicle_at(p: Vector2):
	var from: Vector3 = game.cam.project_ray_origin(p)
	var ray := PhysicsRayQueryParameters3D.create(from, from + game.cam.project_ray_normal(p) * 1400.0)
	var hit: Dictionary = game.get_world_3d().direct_space_state.intersect_ray(ray)
	return hit.collider.get_meta("vehicle") if hit and hit.collider.has_meta("vehicle") else null


## The nearest thing the pointer touches, buildings by their walls and roofs and not only by the ground they stand on.
func thing_at(p: Vector2) -> int:
	var from: Vector3 = game.cam.project_ray_origin(p)
	var way: Vector3 = game.cam.project_ray_normal(p)
	var land: Vector2 = game.builder.on_land(p)
	var far := INF
	if land != Vector2.INF:
		far = from.distance_to(Vector3(land.x, game.land.at(land.x, land.y), land.y))
	var best := -1
	var least := far
	for id in game.scenery.nodes:
		var n: Node3D = game.scenery.nodes[id]
		if Scenery.KINDS[game.scenery.items[id].kind].has("over"):
			continue
		for m in n.find_children("*", "MeshInstance3D", true, false):
			var back: Transform3D = m.global_transform.affine_inverse()
			var hit = m.get_aabb().intersects_ray(back * from, back.basis * way)
			if hit != null:
				var d: float = from.distance_to(m.global_transform * hit)
				if d < least:
					least = d
					best = id
	for i in game.scenery.items.values():
		if Scenery.SPREAD.has(i.kind):          # the crown of a tree, as an egg
			var wide: float = Scenery.SPREAD[i.kind][0] * i.scale * 0.85
			var tall: float = Scenery.SPREAD[i.kind][1] * i.scale
			var squash := Vector3(1.0 / wide, 1.0 / (tall * 0.42), 1.0 / wide)
			var o: Vector3 = (from - Vector3(i.x, game.land.at(i.x, i.z) + tall * 0.6, i.z)) * squash
			var w := way * squash
			var b := o.dot(w)
			var inside := b * b - w.length_squared() * (o.length_squared() - 1.0)
			if inside > 0.0:
				var d := (-b - sqrt(inside)) / w.length_squared()
				if d > 0.0 and d < least:
					least = d
					best = i.id
	return best if best >= 0 else game.scenery.under(land) if land != Vector2.INF else -1


# --- the card ------------------------------------------------------------------

## Right-clicked here.
func ask(p: Vector2) -> void:
	close()
	at = p
	var v = vehicle_at(p)
	if v != null:
		var own := _with(v)
		var what := "engine" if own.any(func(c): return c.is_engine) else "coach" if v.kind == "coach" else "wagon"
		var rows := [["Put this %s away" % what, func(): put_away(v, false)]]
		if _all(v).size() > own.size():
			rows.append(["Put the whole train away", func(): put_away(v, true)])
		rows.append(["Paint and number", func(): _paint(v)])
		_show("%s No. %d" % [v.spec.label, v.number] if v.number > 0 else v.spec.label, rows)
		about = v
		_doing()
		return
	var id := thing_at(p)
	if id >= 0:
		_show(Scenery.label(game.scenery.items[id].kind), [["Put it away", func(): take(id)]])


## Delete pressed, with the pointer here: no questions, but it can be brought back.
func quick(p: Vector2) -> void:
	at = p
	var v = vehicle_at(p)
	if v != null:
		put_away(v, false)
		return
	var id := thing_at(p)
	if id >= 0:
		take(id)


func _paint(v) -> void:
	close()
	if not v in game.railway.vehicles:
		return
	if not game.shop.panel.visible:
		game.toggle_shop()
	game.shop.show_page("mine")
	if Vehicle.is_tender(v.kind):        # it is painted with its engine
		for c in _with(v):
			if c.is_engine:
				v = c
	if not Vehicle.is_tender(v.kind):
		game.shop.choose(v)


## An engine and its tender go together, whichever of them was pointed at.
func _with(v) -> Array:
	if v.train == null:                       # off the rails: its other half may be lying anywhere
		return _all(v).filter(func(c): return c == v or c.spec.get("with", "") == v.kind or v.spec.get("with", "") == c.kind).slice(0, 2)
	var i: int = v.train.cars.find(v)
	if i > 0 and game._fixed(v.train, i - 1):
		return [v.train.cars[i - 1], v]
	if i < v.train.cars.size() - 1 and game._fixed(v.train, i):
		return [v, v.train.cars[i + 1]]
	return [v]


## Everything in the same train, or that was in it before it came off the rails.
func _all(v) -> Array:
	var all := [v]
	if v.train != null:
		all = v.train.cars.duplicate()
	for w in game.railway.wrecks:
		if w.any(func(row): return row[0] == v):
			for row in w:
				if not row[0] in all:
					all.append(row[0])
	return all


## Put away a vehicle, or the whole train it is in, on the rails or off them. True if it went.
func put_away(v, whole: bool) -> bool:
	close()
	if not v in game.railway.vehicles:
		return false
	var going: Array = _all(v) if whole else _with(v)
	if not whole and v.train != null and not v.train.held and absf(v.speed) > 0.0:
		game.say("Stop the train first, or put all of it away")
		return false
	if game.engines.all(func(e): return e in going):
		game.say("You need at least one engine")
		return false
	var rows := going.map(func(c): return {"kind": c.kind, "number": c.number, "colour": c.colour, "face": c.face, "load": c.load.duplicate(), "crew": c.crew, "water": c.water, "pressure": c.pressure})
	var mid: Vector3 = going[going.size() / 2].body.global_position
	var words: String = "The train is" if going.size() > _with(v).size() else v.spec.label + " is"
	for c in going:
		game.withdraw(c)
	game.sounds.touch("pry")
	bring = func(): _lower(rows, Vector2(mid.x, mid.z))
	_offer(words + " put away")
	if game.shop.panel.visible:
		game.shop.show_page(game.shop.page)
	game.changed()
	return true


## Put away a piece of scenery.
func take(id: int) -> bool:
	close()
	if not game.scenery.items.has(id):
		return false
	var words := Scenery.label(game.scenery.items[id].kind)
	if not game.builder.take(id):
		return false
	var op: Dictionary = game.builder.undos.back()
	bring = func():
		if not game.builder.undos.is_empty() and is_same(game.builder.undos.back(), op):
			game.builder.undo()
		else:
			game.say("Something else has been built since")
	_offer(words + " put away")
	return true


func _offer(words: String) -> void:
	_show(words, [["Bring back", bring_back]])
	left = 9.0


func bring_back() -> void:
	close()
	if bring.is_valid():
		var b := bring
		bring = Callable()
		b.call()


func _lower(rows: Array, near: Vector2) -> void:
	var made := []
	for r in rows:
		var v = game.make_vehicle(r.kind, r.number, r.colour)
		v.face = r.face
		v.load = r.load
		v.water = r.water
		v.pressure = r.pressure
		game.show_load(v)
		made.append(v)
	game.shop.lower(made, "It is", rows.any(func(r): return r.crew), near)
