extends Node3D
## Work for the railway: people wanting to travel and goods wanting to move.

const Scenery = preload("res://scripts/scenery.gd")
const Vehicle = preload("res://scripts/vehicle.gd")
const ALONG := 27.0           # how far past the dock a wagon of a standing train may be
const CARGO := {"coal": "coal", "boxes": "containers", "milk": "milk", "parcels": "parcels", "stone": "stone", "timber": "timber"}
const CROWD := 10

var game
var calls: Array = []          # { id, cargo, from, to, n, loaded, done }
var waiting := {}              # station -> { destination -> how many }
var crowds := {}               # station -> the figures standing there
var porters := {}              # place -> the man with the lamp
var working_at := {}           # place -> seconds for which it has just been busy
var next_id := 1
var next_call := 1.0
var next_person := 2.0
var working := {}              # vehicle -> seconds into loading or boarding
var takes := {}                # and how long the loading will take
var carried := 0
var delivered := 0
var shown: bool:             # is the board of jobs up? It is for the player to say once, whatever layout is out
	get:
		return game.settings.p.jobs
	set(v):
		game.settings.p.jobs = v

var board: PanelContainer
var shut: Button
var heading: Label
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
	if not d.get("shown", true):  # from when it was kept with the layout
		shown = false
	game._show_jobs()


func reset() -> void:
	calls = []
	waiting = {}
	working = {}
	game.loading.reset()
	next_call = 0.5
	next_person = 0.5
	carried = 0
	delivered = 0
	for c in crowds.values():
		for n in c:
			if is_instance_valid(n):
				n.queue_free()
	crowds = {}
	for p in porters.values():
		p.node.queue_free()
	porters = {}
	working_at = {}


# --- places ---------------------------------------------------------------

func places(role: String) -> Array:
	var out := []
	for k in Scenery.KINDS:
		if Scenery.KINDS[k].get("role", "") == role:
			out.append_array(game.scenery.of(k))
	return out


## The platforms of one station share its name; the first of them stands for all.
func head(s: Dictionary) -> int:
	if s.kind != "platform" or s.name == "":
		return s.id
	for o in game.scenery.of("station") + game.scenery.of("platform"):
		if o.name == s.name:
			return o.id
	return s.id


func title(id: int) -> String:
	if not game.scenery.items.has(id):
		return "?"
	var i: Dictionary = game.scenery.items[id]
	return i.name.capitalize() if i.name != "" else Scenery.label(i.kind)


## Is a vehicle standing at a platform or loading dock?
func at(v, i: Dictionary) -> bool:
	var p: Vector3 = v.body.global_position
	var q: Vector2 = game.scenery.local(i, Vector2(p.x, p.z))
	return absf(q.x) < Scenery.KINDS[i.kind].reach + 0.5 and q.y > 0.0 and q.y < maxf(4.0, Scenery.KINDS[i.kind].get("snap", 0.0) + 1.8) and absf(p.y - game.plan.rail_top - i.y) < 2.0


## Can this wagon be loaded or emptied here? It need not be right at the door: if it is on the
## track beside the dock and not too far along, the men will walk to it.
func dock(v, i: Dictionary) -> bool:
	if at(v, i):
		return true
	var p: Vector3 = v.body.global_position
	var q: Vector2 = game.scenery.local(i, Vector2(p.x, p.z))
	return v.train != null and absf(q.x) < Scenery.KINDS[i.kind].reach + ALONG and q.y > 0.0 and q.y < maxf(4.0, Scenery.KINDS[i.kind].get("snap", 0.0) + 1.8) and absf(p.y - game.plan.rail_top - i.y) < 2.0


## The kind of wagon a cargo travels in.
static func wagon_for(cargo: String) -> String:
	for k in Vehicle.KINDS:
		if Vehicle.KINDS[k].get("carries", "") == cargo:
			return k
	return ""


# --- running --------------------------------------------------------------

func run(delta: float) -> void:
	for p in porters.values():
		# he swings the lamp to call the train up, and holds it steady when it is right
		p.lift = lerp(p.lift, p.right, 1.0 - exp(-delta * 6.0))
		var swing: float = sin(Time.get_ticks_msec() * 0.0045) * (1.0 - p.lift)
		p.arm.rotation = Vector3(swing * 0.45, 0, lerpf(0.55, 2.45, p.lift))
		p.hand.position = p.arm.transform * Vector3(0, -0.56, 0)
		p.hand.rotation.x = swing * 0.95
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
	game.loading.run(delta)
	if look < 0.0:
		look = 0.2
		_show_crowds()
		_show_porters()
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
			var own: int = game.railway.vehicles.filter(func(v): return v.spec.get("carries", "") == cargo and not (v.train != null and v.train.engines().any(func(e): return not e.duty in ["", "boxes"]))).size()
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
	# something of each kind, so that every sort of wagon has its turn
	var fresh := options.filter(func(x): return not calls.any(func(c): return c.cargo == x[2]))
	if not fresh.is_empty():
		options = fresh
	var o: Array = options.pick_random()
	var n := randi_range(1, mini(3, o[3]))
	calls.append({"id": next_id, "cargo": o[2], "from": o[0].id, "to": o[1].id, "n": n, "loaded": 0, "done": 0})
	next_id += 1
	if shown and game.ui.visible:
		game.sounds.touch("offer")


func _new_person() -> void:
	var s := places("station")
	if s.size() < 2:
		return
	var a: Dictionary = s.pick_random()
	var others := s.filter(func(i): return head(i) == i.id and i.id != head(a))
	if others.is_empty():
		return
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


func _next_move(v, s: Dictionary, reopen := false) -> String:
	for d in v.riders:
		if d == head(s) or not game.scenery.items.has(d):
			return "off"
	if (reopen or not game.guards.shut(v)) and _count(waiting.get(s.id, {})) > 0 and _count(v.riders) < v.spec.seats:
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
		if what == "off":
			for d in v.riders.keys():
				if d == head(s) or not game.scenery.items.has(d):
					v.riders[d] -= 1
					if v.riders[d] <= 0:
						v.riders.erase(d)
					carried += 1
					var back := Vector2(s.x, s.z) + Vector2(randf_range(-8, 8), maxf(-4.1, Scenery.KINDS[s.kind].box[1] + 1.1)).rotated(-s.turn)
					game.people.alight(v, d, Vector3(back.x, 1.75 + s.y, back.y))
					break
		else:
			var d: int = waiting[s.id].keys().filter(func(k): return waiting[s.id][k] > 0).pick_random()
			waiting[s.id][d] -= 1
			if waiting[s.id][d] <= 0:
				waiting[s.id].erase(d)
			v.riders[d] = v.riders.get(d, 0) + 1
			var k := _count(waiting[s.id])
			game.people.board(v, d, _slot(s, k), _look(s, k))
		return


func _load(v, delta: float) -> void:
	for i in places("goods"):
		if not dock(v, i):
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
				continue
		if job.is_empty() and not unloading:
			continue
		working_at[i.id] = 1.6
		var box := {}
		if v.spec.carries == "boxes":              # it takes as long as the crane does
			if not game.dockers.serve(v, i, unloading):
				return
			box = v.load
		else:
			if not game.loading.acts.has(v) or game.loading.acts[v].get("done", false):
				working[v] = 0.0
				takes[v] = game.loading.begin(v, i, unloading)
			game.loading.keep(v)
			working[v] += delta
			if working[v] < takes[v]:
				return
			game.loading.acts[v].done = true
		if unloading:
			v.load = {}
			delivered += 1
			if not job.is_empty():
				job.done += 1
				if job.done >= job.n:
					calls.erase(job)
					game.say("%s delivered to the %s" % [CARGO[job.cargo].capitalize(), title(job.to)])
					game.sounds.chime()
		else:
			v.load = {"cargo": job.cargo, "job": job.id}
			if box.has("look"):
				v.load.look = box.look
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
	return Vector3(q.x, 1.75 + s.y, q.y)


## Which of the figures the nth person is.
static func _look(s: Dictionary, n: int) -> int:
	return 1 + (s.id + n * 7) % 3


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
				var f: Node3D = game._put("figure%d" % _look(s, k), _slot(s, k), PI / 2.0 - PI + s.turn + sin(k * 9.0) * 0.8, self)
				made.append(f)
			crowds[s.id] = made
		for k in CROWD:
			crowds[s.id][k].visible = k < n


## What each place is wanted for just now: "load" or "bring", with the cargo.
func wanted() -> Dictionary:
	var want := {}
	for c in calls:
		if c.loaded > c.done:
			want[c.to] = ["bring", c.cargo, c.id]
	for c in calls:
		if c.loaded < c.n:
			want[c.from] = ["load", c.cargo, c.id]
	return want


## Is the right wagon standing where the porter wants it?
func _ready_at(i: Dictionary, want: Array) -> bool:
	for v in game.railway.vehicles:
		if v.wrecked or v.speed != 0.0 or v.spec.get("carries", "") != want[1] or not dock(v, i):
			continue
		if want[0] == "load" and v.load.is_empty() or want[0] == "bring" and v.load.get("job", -1) == want[2]:
			return true
	return false


## A railwayman with a lantern waits at every dock with work to do. He swings it until the wagon
## is in the right place, then holds it up and still. The movement says it all; the change from
## pale yellow to deep blue only adds to it, and is one that colour-blind eyes can tell.
func _show_porters() -> void:
	var want := wanted()
	for id in porters.keys():
		if not want.has(id):
			porters[id].node.queue_free()
			porters.erase(id)
	for id in want:
		var i: Dictionary = game.scenery.items[id]
		if not porters.has(id):
			porters[id] = _porter(i)
		var p: Dictionary = porters[id]
		p.right = move_toward(p.right, 1.0 if _ready_at(i, want[id]) or working_at.get(id, 0.0) > 0.0 else 0.0, 0.34)
		var c := Color("ffd98a").lerp(Color("2f7bff"), p.right)
		p.glass.emission = c
		p.light.light_color = c
		p.light.light_energy = lerpf(0.9, 4.5, game.evening)
		working_at[id] = maxf(0.0, working_at.get(id, 0.0) - 0.2)


func _porter(i: Dictionary) -> Dictionary:
	var y: float = 1.3 if i.kind == "sawmill" else 1.36 if i.kind in ["goods_shed", "creamery", "mill"] else maxf(game.land.at(i.x, i.z) - i.y, 0.0)
	var q: Vector2 = Vector2(i.x, i.z) + Vector2(Scenery.KINDS[i.kind].box[0] - 0.75, Scenery.KINDS[i.kind].box[2] + (-0.6 if y > 1.0 else 0.15)).rotated(-i.turn)
	var n := Node3D.new()
	n.position = Vector3(q.x, y + i.y, q.y)
	n.rotation.y = i.turn - PI / 2.0       # facing the track
	add_child(n)
	game._put("railwayman", Vector3.ZERO, 0.0, n)
	var arm: Node3D = game._put("arm", Vector3(0, 1.42, 0.2), 0.0, n)
	var out := lantern(n)
	out.merge({"node": n, "arm": arm, "right": 0.0, "lift": 0.0})
	return out


## A hand lamp, hung from where it is held.
func lantern(n: Node3D) -> Dictionary:
	var hand := Node3D.new()               # the lantern swings from here
	n.add_child(hand)
	game._box(hand, Vector3(0, -0.14, 0), Vector3(0.02, 0.22, 0.02), "Black")
	for h in [-0.24, -0.52]:
		game._box(hand, Vector3(0, h, 0), Vector3(0.21, 0.05, 0.21), "Black")
	var lens := MeshInstance3D.new()
	lens.mesh = CylinderMesh.new()
	lens.mesh.top_radius = 0.085
	lens.mesh.bottom_radius = 0.085
	lens.mesh.height = 0.24
	lens.mesh.radial_segments = 14
	lens.position.y = -0.38
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.2, 0.2, 0.2)
	m.emission_enabled = true
	m.emission_energy_multiplier = 5.0
	lens.material_override = m
	hand.add_child(lens)
	var l := OmniLight3D.new()
	l.omni_range = 5.5
	l.position = Vector3(0.25, -0.38, 0)
	hand.add_child(l)
	return {"hand": hand, "glass": m, "light": l}


func build_ui(ui: Control) -> void:
	board = PanelContainer.new()
	board.add_theme_stylebox_override("panel", game.timber(6))
	board.position = Vector2(18, 86)
	board.custom_minimum_size.x = 370
	ui.add_child(board)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 6)
	board.add_child(col)
	var top := HBoxContainer.new()
	col.add_child(top)
	heading = Label.new()
	heading.add_theme_font_size_override("font_size", 24)
	heading.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(heading)
	shut = Button.new()
	shut.text = "X"
	shut.tooltip_text = "Put the jobs board away. Options brings it back."
	shut.focus_mode = Control.FOCUS_NONE
	shut.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	shut.custom_minimum_size = Vector2(38, 34)
	shut.add_theme_font_size_override("font_size", 19)
	game.paper(shut)
	shut.pressed.connect(func():
		game.toggle_jobs()
		game.say("The jobs board is put away. Options brings it back"))
	top.add_child(shut)
	list = VBoxContainer.new()
	list.add_theme_constant_override("separation", 6)
	col.add_child(list)


func _show_board() -> void:
	if not board:
		return
	heading.text = game.life.clock_text()
	var rows := []
	for c in calls:
		var state := "%d of %d delivered" % [c.done, c.n] if c.loaded >= c.n else "%d of %d loaded" % [c.loaded, c.n]
		var kind := wagon_for(c.cargo)
		var wagons: String = Vehicle.KINDS[kind].label.to_lower() + ("s" if c.n > 1 else "")
		rows.append(["%s  for the %s\nfrom the %s\nin %d %s\n%s" % [CARGO[c.cargo].capitalize(), title(c.to), title(c.from), c.n, wagons, state], c.to if c.loaded >= c.n else c.from, kind])
	for s in places("station"):
		if head(s) != s.id:
			continue
		var n := 0
		for o in places("station"):
			if head(o) == s.id:
				n += _count(waiting.get(o.id, {}))
		if n > 0 and places("station").size() > 1:
			rows.append(["%s     %d waiting" % [title(s.id), n], s.id, ""])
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
		if r[2] != "":      # a picture of the wagon the job needs
			b.icon_alignment = HORIZONTAL_ALIGNMENT_RIGHT
			b.add_theme_constant_override("icon_max_width", 104)
			game.studio.shoot(r[2], {}, func(t): if is_instance_valid(b): b.icon = t)
		list.add_child(b)
	board.reset_size.call_deferred()
