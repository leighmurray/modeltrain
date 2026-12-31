extends Node3D
## Work for the railway: people wanting to travel and goods wanting to move, and what they pay.

const Scenery = preload("res://scripts/scenery.gd")
const CARGO := {"coal": "coal", "milk": "milk", "parcels": "parcels"}
const CROWD := 10

var game
var calls: Array = []          # { id, cargo, from, to, n, loaded, done, pay }
var waiting := {}              # station -> { destination -> how many }
var crowds := {}               # station -> the figures standing there
var tags := {}                 # place -> Label3D
var next_id := 1
var next_call := 1.0
var next_person := 2.0
var working := {}              # vehicle -> seconds into loading or boarding
var carried := 0
var delivered := 0

var board: PanelContainer
var purse: Label
var list: VBoxContainer
var drawn := ""
var look := 0.0                # seconds until what is shown is next brought up to date


func setup(g) -> void:
	game = g


func to_dict() -> Dictionary:
	return {"calls": calls.duplicate(true), "waiting": waiting.duplicate(true), "next": next_id, "carried": carried, "delivered": delivered}


func from_dict(d: Dictionary) -> void:
	reset()
	calls = d.get("calls", [])
	waiting = d.get("waiting", {})
	next_id = d.get("next", 1)
	carried = d.get("carried", 0)
	delivered = d.get("delivered", 0)


func reset() -> void:
	calls = []
	waiting = {}
	working = {}
	next_call = 0.5
	next_person = 0.5
	carried = 0
	delivered = 0
	for c in crowds.values():
		for n in c:
			if is_instance_valid(n):
				n.queue_free()
	crowds = {}
	for t in tags.values():
		t.queue_free()
	tags = {}


# --- places ---------------------------------------------------------------

func places(role: String) -> Array:
	var out := []
	for k in Scenery.KINDS:
		if Scenery.KINDS[k].get("role", "") == role:
			out.append_array(game.scenery.of(k))
	return out


func title(id: int) -> String:
	if not game.scenery.items.has(id):
		return "?"
	var i: Dictionary = game.scenery.items[id]
	return i.name.capitalize() if i.name != "" else Scenery.label(i.kind)


## Is a vehicle standing at a platform or loading dock?
func at(v, i: Dictionary) -> bool:
	var p: Vector3 = v.body.global_position
	var q: Vector2 = game.scenery.local(i, Vector2(p.x, p.z))
	return absf(q.x) < Scenery.KINDS[i.kind].reach + 0.5 and q.y > 0.0 and q.y < 4.0


func _gap(a: Dictionary, b: Dictionary) -> float:
	return Vector2(a.x, a.z).distance_to(Vector2(b.x, b.z))


# --- running --------------------------------------------------------------

func run(delta: float) -> void:
	look -= delta
	if look < 0.0:
		_tidy()
	next_call -= delta
	if next_call < 0.0:
		next_call = randf_range(9.0, 16.0) if calls.size() else 1.0
		_new_call()
	next_person -= delta
	if next_person < 0.0:
		next_person = randf_range(3.0, 7.0)
		_new_person()
	for t in game.railway.trains:
		if t.speed != 0.0 or t.held:
			continue
		for v in t.cars:
			if v.spec.has("seats"):
				_board(v, delta)
			elif v.spec.has("carries"):
				_load(v, delta)
	if look < 0.0:
		look = 0.2
		_show_crowds()
		_show_tags()
		_show_board()


## Forget places that have been taken away.
func _tidy() -> void:
	var items: Dictionary = game.scenery.items
	calls = calls.filter(func(c): return items.has(c.from) and items.has(c.to))
	for s in waiting.keys():
		if not items.has(s):
			waiting.erase(s)
			continue
		for d in waiting[s].keys():
			if not items.has(d):
				waiting[s].erase(d)


func _new_call() -> void:
	if calls.size() >= 3:
		return
	var goods := places("goods")
	var options := []
	for a in goods:
		for cargo in Scenery.KINDS[a.kind].makes:
			var own: int = game.railway.vehicles.filter(func(v): return v.spec.get("carries", "") == cargo).size()
			if own == 0:
				continue
			for b in goods:
				if b.id == a.id or not cargo in Scenery.KINDS[b.kind].wants:
					continue
				if calls.any(func(c): return c.from == a.id and c.to == b.id):
					continue
				options.append([a, b, cargo, own])
	if options.is_empty():
		return
	var o: Array = options.pick_random()
	var n := randi_range(1, mini(3, o[3]))
	calls.append({"id": next_id, "cargo": o[2], "from": o[0].id, "to": o[1].id, "n": n, "loaded": 0, "done": 0, "pay": n * int(15 + _gap(o[0], o[1]) * 0.1)})
	next_id += 1
	game.sounds.touch("offer")


func _new_person() -> void:
	var s := places("station")
	if s.size() < 2:
		return
	var a: Dictionary = s.pick_random()
	var others := s.filter(func(i): return i.id != a.id)
	if not waiting.has(a.id):
		waiting[a.id] = {}
	if _count(waiting[a.id]) >= CROWD:
		return
	var b: Dictionary = others.pick_random()
	waiting[a.id][b.id] = waiting[a.id].get(b.id, 0) + 1


static func _count(d: Dictionary) -> int:
	return d.values().reduce(func(a, b): return a + b, 0)


## Anyone left to get on or off? The crew waits for them.
func busy(t) -> bool:
	for v in t.cars:
		if v.spec.has("seats"):
			for s in places("station"):
				if at(v, s) and _next_move(v, s) != "":
					return true
	return false


func _next_move(v, s: Dictionary) -> String:
	for d in v.riders:
		if d == s.id or not game.scenery.items.has(d):
			return "off"
	if _count(waiting.get(s.id, {})) > 0 and _count(v.riders) < v.spec.seats:
		return "on"
	return ""


func _board(v, delta: float) -> void:
	for s in places("station"):
		if not at(v, s):
			continue
		var what := _next_move(v, s)
		if what == "":
			return
		working[v] = working.get(v, 0.0) + delta
		if working[v] < 0.42:
			return
		working[v] = 0.0
		var door: Vector3 = v.body.to_global(Vector3(randf_range(-6.5, 6.5), 0.95, 0))
		if what == "off":
			for d in v.riders.keys():
				if d == s.id or not game.scenery.items.has(d):
					v.riders[d] -= 1
					if v.riders[d] <= 0:
						v.riders.erase(d)
					var fare := 2 + int(randf_range(1.0, 3.0))
					game.earn(fare)
					carried += 1
					game.life.alight(s, door)
					break
		else:
			var d: int = waiting[s.id].keys().filter(func(k): return waiting[s.id][k] > 0).pick_random()
			waiting[s.id][d] -= 1
			if waiting[s.id][d] <= 0:
				waiting[s.id].erase(d)
			v.riders[d] = v.riders.get(d, 0) + 1
			game.life.board(_slot(s, _count(waiting[s.id])), door)
		return


func _load(v, delta: float) -> void:
	for i in places("goods"):
		if not at(v, i):
			continue
		var job := {}
		var unloading := false
		if v.load.is_empty():
			for c in calls:
				if c.from == i.id and c.cargo == v.spec.carries and c.loaded < c.n:
					job = c
					break
		elif v.load.cargo in Scenery.KINDS[i.kind].wants:
			unloading = true
			for c in calls:
				if c.id == v.load.get("job", -1):
					job = c
			if not job.is_empty() and job.to != i.id:
				return
		if job.is_empty() and not unloading:
			return
		working[v] = working.get(v, 0.0) + delta
		if working[v] < 1.8:
			return
		working[v] = 0.0
		var at_place: Vector3 = v.body.global_position
		game.sounds.handle(v.spec.carries, at_place, game.near(at_place))
		if unloading:
			v.load = {}
			delivered += 1
			if job.is_empty():
				game.earn(5)
			else:
				job.done += 1
				if job.done >= job.n:
					calls.erase(job)
					game.earn(job.pay)
					game.say("%s delivered to the %s: £%d" % [CARGO[job.cargo].capitalize(), title(job.to), job.pay])
					game.sounds.chime()
		else:
			v.load = {"cargo": job.cargo, "job": job.id}
			job.loaded += 1
		game.show_load(v)
		game.changed()
		return


# --- showing it -----------------------------------------------------------

## Where the nth person waits, spread along the platform.
func _slot(s: Dictionary, n: int) -> Vector3:
	var r := RandomNumberGenerator.new()
	r.seed = s.id * 31 + n
	var w: float = Scenery.KINDS[s.kind].reach * 0.62
	var p := Vector2(r.randf_range(-w, w), -r.randf_range(0.8, 2.6))
	var q := Vector2(s.x, s.z) + p.rotated(-s.turn)
	return Vector3(q.x, 1.75, q.y)


func _show_crowds() -> void:
	for id in crowds.keys():
		if not game.scenery.items.has(id):
			for n in crowds[id]:
				n.queue_free()
			crowds.erase(id)
	for s in places("station"):
		var n := _count(waiting.get(s.id, {}))
		if not crowds.has(s.id):
			var made := []
			for k in CROWD:
				var f: Node3D = game._put("figure%d" % (1 + (s.id + k * 7) % 3), _slot(s, k), PI / 2.0 - PI + s.turn + sin(k * 9.0) * 0.8, self)
				made.append(f)
			crowds[s.id] = made
		for k in CROWD:
			crowds[s.id][k].visible = k < n


func _show_tags() -> void:
	var want := {}
	if not game.builder.open:
		for c in calls:
			if c.loaded < c.n:
				want[c.from] = "LOAD %d %s" % [c.n - c.loaded, CARGO[c.cargo].to_upper()]
			if c.loaded > c.done:
				want[c.to] = "BRING %s" % CARGO[c.cargo].to_upper()
	for id in tags.keys():
		if not want.has(id):
			tags[id].queue_free()
			tags.erase(id)
	for id in want:
		if not tags.has(id):
			var l := Label3D.new()
			l.font = preload("res://assets/fonts/Cabin.ttf")
			l.font_size = 56
			l.outline_size = 18
			l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
			l.fixed_size = true
			l.pixel_size = 0.00032
			l.no_depth_test = true
			l.outline_modulate = Color("1c140c")
			l.modulate = Color("ffd977")
			add_child(l)
			tags[id] = l
		var i: Dictionary = game.scenery.items[id]
		var back := Vector2(0, -3.0).rotated(-i.turn)
		tags[id].position = Vector3(i.x + back.x, 9.5 + (4.0 if i.kind == "colliery" else 0.0), i.z + back.y)
		tags[id].text = want[id]


func build_ui(ui: Control) -> void:
	board = PanelContainer.new()
	board.add_theme_stylebox_override("panel", game.timber(6))
	board.position = Vector2(18, 86)
	board.custom_minimum_size.x = 330
	ui.add_child(board)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 6)
	board.add_child(col)
	purse = Label.new()
	purse.add_theme_font_size_override("font_size", 24)
	col.add_child(purse)
	list = VBoxContainer.new()
	list.add_theme_constant_override("separation", 6)
	col.add_child(list)


func _show_board() -> void:
	if not board:
		return
	purse.text = "£%d      %s" % [game.money, game.life.clock_text()]
	var rows := []
	for c in calls:
		var state := "%d of %d delivered" % [c.done, c.n] if c.loaded >= c.n else "%d of %d loaded" % [c.loaded, c.n]
		rows.append(["%s  for the %s\nfrom the %s     £%d\n%s" % [CARGO[c.cargo].capitalize(), title(c.to), title(c.from), c.pay, state], c.to if c.loaded >= c.n else c.from])
	for s in places("station"):
		var n := _count(waiting.get(s.id, {}))
		if n > 0 and places("station").size() > 1:
			rows.append(["%s     %d waiting" % [title(s.id), n], s.id])
	var now := str(rows)
	if now == drawn:
		return
	drawn = now
	for c in list.get_children():
		list.remove_child(c)
		c.queue_free()
	for r in rows:
		var b := Button.new()
		b.text = r[0]
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.focus_mode = Control.FOCUS_NONE
		b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		b.add_theme_font_size_override("font_size", 17)
		game.paper(b)
		b.pressed.connect(func(): game.look_at_place(r[1]))
		list.add_child(b)
	board.reset_size.call_deferred()
