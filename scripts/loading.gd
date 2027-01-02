extends Node3D
## Wagons being filled and emptied. Coal and stone run down the chutes into whatever stands under them; anywhere else they are
## wheeled out in barrows and shovelled over the side. Cases, sacks and casks go to the vans on sack trucks, planks are carried out
## on two men's shoulders, and milk goes through a hose. `jobs.gd` says when, and asks here how long it will take.

const PACE := 3.4
const SEEN := 320.0           # further from the camera than this, nobody is drawn
const HIGH := {"open_wagon": 1.42, "stone_wagon": 1.42}      # the floor that a heap lies on
const SPOUTS := {"colliery": [0.2, 3.8], "crusher": [-5.5, -2.8, -0.1, 2.6]}
const DOCKS := {"goods_shed": Rect2(-6.5, -6.6, 13.0, 6.3), "creamery": Rect2(-7.0, -2.2, 14.0, 1.9), "mill": Rect2(-5.2, -1.7, 10.4, 1.7),
	"fish_market": Rect2(-6.4, -6.0, 12.8, 6.0), "sawmill": Rect2(1.8, 4.25, 14.8, 2.25)}
# where the men come from, out of sight, and the way out to the front. Where there are two, the nearer does
const WAYS := {
	"colliery": [[Vector2(2.05, -6.2), Vector2(2.05, -0.9)]], "merchant": [[Vector2(3.15, -5.6), Vector2(3.15, -0.9)]],
	"creamery": [[Vector2(-0.2, -4.6), Vector2(-0.2, -0.9)]], "goods_shed": [[Vector2(-2.6, -5.8), Vector2(-2.6, -0.8)], [Vector2(2.6, -5.8), Vector2(2.6, -0.8)]],
	"mill": [[Vector2(0, -5.0), Vector2(0, -0.7)]], "fish_market": [[Vector2(0.7, -5.7), Vector2(0.7, -0.7)]],
	"crusher": [[Vector2(-2.85, -4.8), Vector2(-2.85, -0.5)]], "sawmill": [[Vector2(4.2, 0.4), Vector2(4.2, 4.7), Vector2(6.6, 4.7), Vector2(6.6, 6.2)]],
}
# the door that slides aside for them: where, how wide and high, and its paint
const DOORS := {"creamery": [-2.1, 0.86, 2.15, "DoorPaint"], "goods_shed": [-2.28, 2.0, 2.5, "DoorPaint"], "mill": [-1.5, 1.7, 2.14, "BarnRed"]}

var game
var acts := {}                # wagon -> what is going on at it


func setup(g) -> void:
	game = g


func reset() -> void:
	for v in acts.keys():
		_drop(v)


func _drop(v) -> void:
	var a: Dictionary = acts[v]
	if a.root:
		a.root.queue_free()
	acts.erase(v)
	if is_instance_valid(v.body):
		_doors(v, 0.0)
		_lid(v, 0.0)
		game.show_load(v)


## Begin on a wagon. Gives the number of seconds until it is done.
func begin(v, i: Dictionary, unloading: bool) -> float:
	if acts.has(v):
		_drop(v)
	var w: Transform3D = Transform3D(Basis(Vector3.UP, i.turn), Vector3(i.x, i.y, i.z)).affine_inverse() * v.body.global_transform
	var a := {"item": i, "w": w, "out": unloading, "cargo": v.spec.carries, "t": 0.0, "idle": 0.0, "root": null, "men": [], "trips": [], "heard": {},
		"side": 1.0 if (w.affine_inverse() * Vector3(w.origin.x, w.origin.y, w.origin.z - 5.0)).z > 0.0 else -1.0}
	var at := Vector2(w.origin.x, w.origin.z)
	a.spout = INF
	if not unloading:
		for x in SPOUTS.get(i.kind, []):
			if absf(x - at.x) < absf(a.spout - at.x) and absf(x - at.x) < v.spec.half - 0.7 and absf(at.y - 2.2) < 0.8:
				a.spout = x
	a.how = "spout" if a.spout != INF else {"milk": "hose", "parcels": "truck", "timber": "pair"}.get(a.cargo, "barrow")
	_plan(a, at)
	acts[v] = a
	if game.cam.global_position.distance_to(Vector3(i.x, i.y, i.z)) < SEEN:
		_people(a, v)
	return a.T


## The way there, how many go, and when each sets out.
func _plan(a: Dictionary, at: Vector2) -> void:
	var kind: String = a.item.kind
	var ways: Array = WAYS.get(kind, [[Vector2(0, -3.0), Vector2(0, -0.6)]])
	var way: Array = ways[0]
	for w in ways:
		if absf(w[0].x - at.x) < absf(way[0].x - at.x):
			way = w
	a.door = way[0].x
	a.docked = DOCKS.has(kind) and at.x > DOCKS[kind].position.x + 0.5 and at.x < DOCKS[kind].end.x - 0.5 and at.y - 1.33 - DOCKS[kind].end.y < 1.6
	var face := at.y - 1.33                 # the side of the wagon
	var go := PackedVector2Array(way)
	var line: float = DOCKS[kind].end.y - 0.35 if a.docked else face - 0.62
	a.wall = face
	if a.how == "pair":
		var dir := 1.0 if at.x >= way[-1].x else -1.0
		if absf(at.x - way[-1].x) < 3.0:    # room to turn
			go.append(Vector2(at.x - 3.0 * dir, line))
		else:
			go.append(Vector2(way[-1].x + 0.8 * dir, line))
		go.append(Vector2(at.x, line))
		a.beyond = Vector2(at.x + 3.0 * dir, line)
	elif a.how == "hose":
		go.append(Vector2(at.x + 0.5, line))
	else:
		go.append(Vector2(at.x, minf(line, face - 1.5) if not a.docked else line))
		go.append(Vector2(at.x, face - (0.35 if a.how == "truck" and a.docked else 1.15 if a.how == "barrow" else 0.45) if not a.docked or a.how == "truck" else line + 0.05))
	a.path = go
	a.long = 0.0
	for k in range(1, go.size()):
		a.long += go[k].distance_to(go[k - 1])
	a.walk = clampf(a.long / PACE, 0.6, 5.5)
	a.n = {"truck": 4, "pair": 6, "barrow": 4 if a.walk < 3.0 else 3}.get(a.how, 0)
	var stay: float = 1.3 if a.how == "barrow" else 0.8
	a.stay = stay
	if a.how == "spout":
		a.T = 7.2
		a.over = 7.6
	elif a.how == "hose":
		a.T = a.walk + 7.2
		a.over = a.T + a.walk + 1.2
	else:
		var gap: float = {"truck": 1.7, "pair": 1.9, "barrow": 2.0}[a.how]
		var round: float = a.walk * 2.0 + stay + 0.5
		a.gangs = clampi(ceili(round / gap), 1, 3 if a.how != "pair" else 3)
		var free := []
		for k in a.gangs:
			free.append(0.5 + k * gap)
		for k in a.n:
			var g: int = k % a.gangs
			a.trips.append([free[g], g])
			free[g] += round
		a.T = a.trips.map(func(r): return r[0]).max() + a.walk + stay * 0.5 + (2.4 if a.how == "barrow" and not a.out else 0.6)
		a.over = maxf(a.T, free.max()) + 0.8 + (a.walk if a.how == "barrow" else 0.0)


## Where the men, and what they bring, are made.
func _people(a: Dictionary, v) -> void:
	var i: Dictionary = a.item
	var root := Node3D.new()
	root.transform = Transform3D(Basis(Vector3.UP, i.turn), Vector3(i.x, i.y, i.z))
	add_child(root)
	a.root = root
	if a.how != "spout" and DOORS.has(i.kind):
		var d: Array = DOORS[i.kind]
		game._box(root, Vector3(a.door, _top(i.kind) + d[2] / 2.0, d[0] + 0.02), Vector3(d[1], d[2], 0.03), "Interior")
		game._box(root, Vector3(a.door, _top(i.kind) + d[2] / 2.0, d[0] + 0.07), Vector3(d[1] + 0.06, d[2] + 0.04, 0.05), d[3])
		a.leaf = root.get_child(-1)
	if a.how in ["spout", "barrow"]:
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = game._mesh_of("boulder")
		mm.instance_count = 90 if a.how == "spout" else 16
		for k in mm.instance_count:
			mm.set_instance_transform(k, Transform3D(Basis().scaled(Vector3.ZERO), Vector3.ZERO))
		a.lumps = MultiMeshInstance3D.new()
		a.lumps.multimesh = mm
		if a.cargo == "coal":
			a.lumps.material_override = game.surf.get_material("Coal")
		root.add_child(a.lumps)
	if a.how == "spout":
		return
	if a.how == "hose":
		a.men.append(_man(root))
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = CylinderMesh.new()
		mm.mesh.top_radius = 0.085
		mm.mesh.bottom_radius = 0.085
		mm.mesh.height = 1.0
		mm.mesh.radial_segments = 8
		mm.mesh.rings = 0
		mm.instance_count = 110
		a.hose = MultiMeshInstance3D.new()
		a.hose.multimesh = mm
		a.hose.material_override = game.surf.get_material("Rubber")
		root.add_child(a.hose)
		return
	for g in a.gangs:
		var m := _man(root)
		if a.how == "pair":
			m.mate = _man(root)
		else:
			m.tool = game._put("sack_truck" if a.how == "truck" else "wheelbarrow", Vector3.ZERO, 0.0, root)
			if a.how == "barrow":
				for name in ["Coal", "Stone"]:
					var h: Node3D = m.tool.find_child(name + "*", true, false)
					h.visible = false
					if name.to_lower() == a.cargo:
						m.heap = h
		m.arm.rotation.z = {"truck": 1.0, "barrow": 0.42, "pair": 2.9}[a.how]
		a.men.append(m)
	if a.how == "barrow":
		for k in 1 if a.out else 2:
			var m := _man(root)
			game._put("shovel", Vector3(0, -0.56, 0), 0.0, m.arm)
			m.digs = k
			a.men.append(m)
		if not a.out:
			var h: Node3D = game._put("wheelbarrow", Vector3.ZERO, 0.0, root)
			for c in h.find_children("*", "MeshInstance3D", true, false):
				c.visible = String(c.name).to_lower().begins_with(a.cargo)
			a.pile = h
	else:
		a.goods = []
		for k in a.n:                       # the very things that will be seen in the wagon
			var of: MeshInstance3D = v.body.find_child("Load%d*" % k, true, false)
			var b := MeshInstance3D.new()
			b.mesh = of.mesh
			for s in of.mesh.get_surface_count():
				b.set_surface_override_material(s, of.get_surface_override_material(s))
			b.material_override = of.material_override
			b.visible = false
			root.add_child(b)
			a.goods.append({"node": b, "mid": of.mesh.get_aabb().get_center(), "low": of.mesh.get_aabb().position.y, "high": of.mesh.get_aabb().size.y})
	if a.how == "truck" and a.docked:
		var from: float = DOCKS[i.kind].end.y - 0.15
		game._box(root, Vector3(a.w.origin.x, _top(i.kind) + 0.03, (from + a.wall + 0.12) / 2.0), Vector3(1.0, 0.04, a.wall + 0.12 - from), "Steel")
		a.plate = root.get_child(-1)


func _man(root: Node3D) -> Dictionary:
	var n := Node3D.new()
	root.add_child(n)
	n.visible = false
	game._put("railwayman", Vector3.ZERO, 0.0, n)
	return {"node": n, "arm": game._put("arm", Vector3(0, 1.42, 0.2), 0.0, n), "tool": null, "mate": null, "heap": null, "digs": -1}


func _top(kind: String) -> float:
	return 1.3 if kind == "sawmill" else 1.36


## How high the floor is: the dock, steps down at the end of it, and then the ground.
func _floor(a: Dictionary, q: Vector2) -> float:
	var i: Dictionary = a.item
	var world: Vector2 = Vector2(i.x, i.z) + q.rotated(-i.turn)
	var ground: float = maxf(game.land.at(world.x, world.y) - i.y, -2.0)
	if not DOCKS.has(i.kind):
		return ground
	var r: Rect2 = DOCKS[i.kind]
	var top := _top(i.kind)
	if absf(q.x - a.door) < 1.2 and q.y < r.position.y + 1.0:      # indoors
		return lerpf(top, 2.3, smoothstep(5.1, 4.3, q.y)) if i.kind == "sawmill" else top
	if a.docked and q.y > r.end.y:          # on the plate
		return top + 0.05
	var far := maxf(maxf(r.position.x - q.x, q.x - r.end.x), maxf(r.position.y - q.y, q.y - r.end.y))
	return lerpf(top, ground, smoothstep(0.0, 0.8, far))


## A place so far along the way, and which way it goes there.
func _along(a: Dictionary, s: float) -> Array:
	var p: PackedVector2Array = a.path
	for k in range(1, p.size()):
		var l := p[k].distance_to(p[k - 1])
		if s <= l or k == p.size() - 1:
			if s > l and a.has("beyond"):
				return [p[k] + (a.beyond - p[k]).limit_length(s - l), (a.beyond - p[k]).normalized()]
			return [p[k - 1].lerp(p[k], clampf(s / maxf(l, 0.01), 0.0, 1.0)), (p[k] - p[k - 1]).normalized()]
		s -= l
	return [p[0], Vector2(0, 1)]


func _heading(d: Vector2) -> float:
	return atan2(-d.y, d.x)


# --- running ---------------------------------------------------------------------

func run(delta: float) -> void:
	for v in acts.keys():
		var a: Dictionary = acts[v]
		a.idle += delta
		if not v in game.railway.vehicles or v.wrecked or not a.get("done", false) and a.idle > 0.6 or not game.scenery.items.has(a.item.id):
			_drop(v)                        # it was taken away before they had finished
			continue
		if a.get("done", false) and (v.speed != 0.0 or v.train == null):        # off it goes, while they walk back
			_doors(v, 0.0)
			_lid(v, 0.0)
			a.left = true
		a.t += delta
		if a.t > a.over:
			_drop(v)
			continue
		if a.t < a.T:
			game.show_load(v, _full(a))
		if a.root:
			_act(a, v, delta)


## jobs.gd is still at it: the train has not gone.
func keep(v) -> void:
	if acts.has(v):
		acts[v].idle = 0.0


## How much is in the wagon, from 0 to 1.
func _full(a: Dictionary) -> float:
	var k := 0.0
	match a.how:
		"spout": k = smoothstep(0.0, 1.0, (a.t - 1.0) / (a.T - 1.4))
		"barrow": k = (a.t - a.walk - 1.6) / (a.T - a.walk - 1.9)
		"hose": k = (a.t - a.walk - 1.6) / 5.0
		_: k = float(a.trips.filter(func(r): return a.t > r[0] + a.walk + a.stay * (0.1 if a.out else 0.6)).size()) / a.n
	return 1.0 - clampf(k, 0.0, 1.0) if a.out else clampf(k, 0.0, 1.0)


func _hear(a: Dictionary, key: String, id: String, db: float, pitch: float, at: Vector3) -> void:
	if a.heard.has(key):
		return
	a.heard[key] = true
	var p: Vector3 = a.root.to_global(at)
	game.sounds._play(id, game.near(p) - 14.0 + db, pitch, p)


func _doors(v, open: float) -> void:
	for d in v.body.find_children("Door*", "MeshInstance3D", true, false):
		if v.kind == "van":                  # both sides, for the light
			d.rotation.y = 1.75 * open * signf(d.position.x) * signf(d.position.z)


func _lid(v, open: float) -> void:
	if v.kind == "tank_wagon":
		v.body.find_child("Lid*", true, false).rotation.z = 1.9 * open


func _act(a: Dictionary, v, delta: float) -> void:
	var busy: float = smoothstep(0.0, 0.5, a.t) * smoothstep(0.0, 0.5, a.over - a.t)
	if a.has("leaf"):
		var w: float = DOORS[a.item.kind][1]
		a.leaf.position.x = a.door + w * 0.94 * busy * (-signf(a.door) if a.door != 0.0 and w > 1.0 else 1.0)
		_hear(a, "door", "door", -2.0, 0.8, Vector3(a.door, 2, 0))
	if a.how == "truck" and not a.has("left"):
		_doors(v, smoothstep(0.1, 0.8, a.t) * smoothstep(0.0, 0.7, a.T + 0.5 - a.t))
		if a.has("plate"):
			a.plate.rotation.x = -1.5 * (1.0 - smoothstep(0.5, 0.9, a.t) * smoothstep(0.0, 0.3, a.T + 0.3 - a.t))
			a.plate.visible = a.plate.rotation.x > -1.3
	match a.how:
		"spout": _pour(a)
		"hose": _hose(a, v)
		_:
			for g in a.men.size():
				if a.men[g].digs >= 0:
					_dig(a, a.men[g], delta)
				else:
					_trips(a, a.men[g], g)
			if a.has("pile"):
				var sent: int = a.trips.filter(func(r): return a.t > r[0] + a.walk + 0.5).size()
				var heap := clampf(sent * 0.34 - _full(a) * a.n * 0.34, 0.0, 0.8)
				a.pile.visible = heap > 0.03
				a.pile.scale = Vector3(1.5, 1.0 + heap, 1.7)
				var q := Vector2(a.w.origin.x, a.wall - 0.5)
				a.pile.position = Vector3(q.x - 0.2, _floor(a, q) - 0.8 * a.pile.scale.y + heap * 0.7 - 0.06, q.y)


## Down the chute it comes.
func _pour(a: Dictionary) -> void:
	var mm: MultiMesh = a.lumps.multimesh
	_hear(a, "pour", "stone_pour", 1.0, 0.82 if a.cargo == "coal" else 1.0, Vector3(a.spout, 3, 1.5))
	if a.cargo == "coal":
		_hear(a, "coal", "coal", 0.0, 0.9, Vector3(a.spout, 3, 1.5))
	var full := _full(a)
	var land: float = a.w.origin.y + 1.42 + full * 1.25
	for k in mm.instance_count:
		var u := fposmod(sin(k * 12.9898) * 43758.5453, 1.0)
		var w := fposmod(sin(k * 78.233) * 12543.123, 1.0)
		var age := fposmod(a.t * 1.25 + float(k) / mm.instance_count, 1.0)
		var born: float = a.t - age / 1.25
		var big := 0.0
		var p := Vector3.ZERO
		if born > 0.5 and born < a.T - 1.0:
			big = (0.1 + 0.11 * w) * (1.0 if a.cargo == "coal" else 1.15)
			if age < 0.45:                  # sliding down the iron
				var s := age / 0.45
				p = Vector3(a.spout + (u - 0.5) * 1.0, 3.95 - 0.35 * s + 0.08, -0.5 + 1.45 * s)
			else:
				var s := (age - 0.45) / 0.55
				var top := 3.68
				p = Vector3(a.spout + (u - 0.5) * lerpf(1.0, 1.5, s), lerpf(top, land, s * s), 0.95 + (a.w.origin.z - 0.95 + (w - 0.5) * 1.1) * s)
		var r := Basis.from_euler(Vector3(k + age * 9.0, k * 2.0, age * 7.0)).scaled(Vector3.ONE * big)
		mm.set_instance_transform(k, Transform3D(r, p))


## To and fro with a truck, a barrow, or a load of planks on two shoulders.
func _trips(a: Dictionary, m: Dictionary, g: int) -> void:
	var mine := -1
	for k in a.trips.size():
		if a.trips[k][1] == g and a.t > a.trips[k][0]:
			mine = k
	var s := 0.0
	var on: bool = mine >= 0
	var back := false
	var rest := 0.0                         # how far through the stop at the wagon
	if on:
		var t: float = a.t - a.trips[mine][0]
		if t < a.walk:
			s = t / a.walk * a.long
		elif t < a.walk + a.stay:
			s = a.long
			rest = (t - a.walk) / a.stay
		elif t < a.walk * 2.0 + a.stay:
			s = (1.0 - (t - a.walk - a.stay) / a.walk) * a.long
			back = true
			rest = 1.0
		else:
			on = false
	m.node.visible = on
	if m.tool:
		m.tool.visible = on
	if m.mate:
		m.mate.node.visible = on
	var which: int = mine if not a.out else a.n - 1 - mine
	if a.has("goods") and mine >= 0 and not on:
		a.goods[which].node.visible = false
	if not on:
		return
	var has_it: bool = rest < 0.6 if not a.out else rest > 0.1
	var row := _along(a, s)
	var q: Vector2 = row[0]
	var face: Vector2 = row[1]
	var step: float = absf(sin(s * 2.6)) * 0.05
	if a.how == "pair":
		var spots := []
		for d in [1.8, -1.8]:
			var r := _along(a, maxf(s + d, 0.0))
			var c: Vector2 = r[0] + (r[1] * (s + d) if s + d < 0.0 else Vector2.ZERO)
			spots.append(Vector3(c.x, _floor(a, c) + step, c.y))
		var way := Vector2(spots[0].x - spots[1].x, spots[0].z - spots[1].z).normalized()
		for k in 2:
			var n: Node3D = [m, m.mate][k].node
			n.position = spots[k]
			n.rotation.y = _heading(way) + (PI if back else 0.0)
			[m, m.mate][k].arm.rotation.z = 2.9 if has_it else 0.15 * sin(s * 2.6)
		var b: Dictionary = a.goods[which]
		b.node.visible = has_it
		if has_it:
			var mid: Vector3 = (spots[0] + spots[1]) / 2.0 + Vector3.UP * (1.86 + b.high / 2.0)
			var held := Transform3D(Basis(Vector3.UP, _heading(way)) * Basis(Vector3(0, 0, 1), atan2(spots[0].y - spots[1].y, 3.6)), mid)
			_carry(a, b, held, (1.0 - clampf((rest - 0.1) / 0.5, 0.0, 1.0)) if a.out else clampf(rest / 0.6, 0.0, 1.0))
		if rest > 0.3:
			_hear(a, "plank%d" % mine, "plank_%d" % (mine % 2), 2.0, randf_range(0.92, 1.06), a.w.origin + Vector3.UP * 2.0)
		return
	# he goes backwards out of a doorway and turns round
	var turned: bool = back and s < a.long - 1.0
	var dir := -face if turned else face
	m.arm.rotation.z = 1.0 if a.how == "truck" else 0.42
	var gap := 0.62 if a.how == "truck" else 1.12
	m.node.position = Vector3(q.x - dir.x * gap, 0, q.y - dir.y * gap)
	m.node.position.y = _floor(a, Vector2(m.node.position.x, m.node.position.z)) + step
	m.node.rotation.y = _heading(dir)
	var y := _floor(a, q)
	var stood: bool = rest > 0.0 and rest < 1.0
	m.tool.position = Vector3(q.x, y, q.y)
	if a.how == "truck":
		var lean: float = 0.12 if stood else 0.55
		m.tool.basis = Basis(Vector3.UP, _heading(dir)) * Basis(Vector3(0, 0, 1), lean)
		var b: Dictionary = a.goods[which]
		b.node.visible = has_it
		if has_it:
			var held: Transform3D = m.tool.transform * Transform3D(Basis(), Vector3(0.42, 0.06 + b.high / 2.0, 0))
			_carry(a, b, held, (1.0 - clampf((rest - 0.1) / 0.5, 0.0, 1.0)) if a.out else clampf(rest / 0.6, 0.0, 1.0))
		if rest > 0.45:
			_hear(a, "put%d" % mine, "crate", 0.0, randf_range(0.85, 1.15), a.w.origin + Vector3.UP * 2.0)
	else:
		var tip: float = 0.0
		if not a.out:
			tip = smoothstep(0.1, 0.4, rest) * smoothstep(1.0, 0.75, rest)
			if rest > 0.2:
				_hear(a, "tip%d" % mine, "coal", -3.0, randf_range(0.95, 1.2), m.tool.position)
			m.heap.visible = rest < 0.45
		else:
			m.heap.visible = rest > 0.08
			m.heap.scale.y = clampf(rest, 0.1, 1.0)
			m.heap.position.y = 0.5 * (1.0 - m.heap.scale.y)
		m.tool.basis = Basis(Vector3.UP, _heading(dir)) * Basis(Vector3(0, 0, 1), -0.75 * tip + (0.0 if stood else -0.06))
	if rest == 0.0 or back:
		_hear(a, "roll%d%s" % [mine, back], "barrow", -5.0, 1.0 if a.how == "truck" else 0.8, m.tool.position)


## Something between the hands and its place in the wagon: k is 0 in the hands, 1 in the wagon.
func _carry(a: Dictionary, b: Dictionary, held: Transform3D, k: float) -> void:
	var there: Transform3D = a.w * Transform3D(Basis(), b.mid)
	var e := smoothstep(0.0, 1.0, k)
	var turn: Quaternion = held.basis.get_rotation_quaternion()
	var to: Quaternion = there.basis.get_rotation_quaternion()
	if absf(turn.dot(to)) < 0.7:            # planks may go on either way round
		to = to * Quaternion(Vector3.UP, PI)
	var t := Transform3D(Basis(turn.slerp(to, e)), held.origin.lerp(there.origin, e) + Vector3.UP * sin(e * PI) * 0.35)
	b.node.transform = t * Transform3D(Basis(), -b.mid)


## With a shovel: out of the wagon, standing on what is left, or up over the side from the ground.
func _dig(a: Dictionary, m: Dictionary, delta: float) -> void:
	var t: float = a.t - 0.1 - m.digs * 0.7
	var climb := 0.8 if a.out else 0.01
	var away: float = a.t - a.T - 0.1
	m.node.visible = t > 0.0 and away < climb + a.walk
	if not m.node.visible:
		return
	var side := 1.0 if m.digs == 0 else -1.0
	var full := _full(a)
	var post: Vector3
	var wagon: Vector3 = a.w.origin
	if a.out:
		post = a.w * Vector3(1.5 * side, 1.45 + full * 1.35, 0.1)
	else:
		var q := Vector2(wagon.x + 1.5 * side, a.wall - 0.45)
		post = Vector3(q.x, _floor(a, q), q.y)
	var s := clampf(minf(t / a.walk, (climb + a.walk - maxf(away, 0.0)) / a.walk if away > climb else 1.0), 0.0, 1.0)
	var row := _along(a, s * (a.long - 0.3))
	var foot := Vector3(row[0].x + 0.9 * side * s, 0, row[0].y)
	foot.y = _floor(a, row[0]) + absf(sin(s * a.long * 2.6)) * 0.05
	var up := clampf((t - a.walk) / climb, 0.0, 1.0) * (1.0 - clampf(away / climb, 0.0, 1.0))
	m.node.position = foot.lerp(post, up) + Vector3.UP * sin(up * PI) * 1.2 * (1.0 if a.out else 0.0)
	var toil := 1.0 if up >= 1.0 and a.t < a.T - 0.2 else 0.0
	var beat: float = a.t * 4.6 + m.digs * 2.2
	# he looks towards the heap, and swings round to throw
	var swing := smoothstep(-0.2, 0.9, sin(beat)) * toil
	var home := _heading(row[1]) if toil == 0.0 else (0.0 if side < 0.0 else PI)
	m.node.rotation = Vector3(0, home + (PI if away > climb else 0.0) + swing * (1.1 * side if not a.out else -1.2 * side), -0.28 * toil * (1.0 - swing))
	m.arm.rotation.z = lerpf(0.15, 0.55 + 0.95 * swing, toil)
	if toil > 0.0 and sin(beat) > 0.0 and sin(beat - 4.6 * delta) <= 0.0:
		var p: Vector3 = a.root.to_global(m.node.position)
		game.sounds._play("spade_%d" % (randi() % 3), game.near(p) - 15.0, randf_range(0.85, 1.05), p)
	# what is on its way over the side
	var mm: MultiMesh = a.lumps.multimesh
	var each := 8
	var fly := fposmod(beat - 0.5, TAU) / 2.0
	var from: Vector3 = m.node.position + Vector3(-0.5 * side, 0.9, 0)
	var to: Vector3 = Vector3(wagon.x, _floor(a, a.path[-1]) + 0.9, a.path[-1].y) if a.out else a.w * Vector3(0.7 * side, 1.6 + full, 0)
	for k in each:
		var e := clampf(fly - k * 0.035, 0.0, 1.0)
		var show: float = toil if e > 0.0 and e < 1.0 else 0.0
		var p := from.lerp(to + Vector3(sin(k * 3.0) * 0.4, 0, sin(k * 5.0) * 0.25), e) + Vector3.UP * sin(e * PI) * (1.1 if a.out else 1.5)
		mm.set_instance_transform(m.digs * each + k, Transform3D(Basis(Vector3.UP, k * 1.3).scaled(Vector3.ONE * (0.09 + 0.02 * (k % 4)) * show), p))


## Milk. He brings the hose out, goes up the ladder with it, lifts the lid and holds it while the pump runs.
func _hose(a: Dictionary, v) -> void:
	var m: Dictionary = a.men[0]
	var up := smoothstep(0.0, 1.0, (a.t - a.walk) / 0.8) * (1.0 - smoothstep(0.0, 1.0, (a.t - a.T - 0.1) / 0.7))
	var home: float = a.t - a.T - 0.8
	var s: float = clampf(a.t / a.walk, 0.0, 1.0) * a.long if home < 0.0 else clampf(1.0 - home / a.walk, 0.0, 1.0) * a.long
	var row := _along(a, s)
	m.node.visible = a.t < a.over - 0.2
	var foot := Vector3(row[0].x, _floor(a, row[0]) + absf(sin(s * 2.6)) * 0.05, row[0].y)
	var perch: Vector3 = a.w * Vector3(0, 2.05, a.side * 1.42)
	if a.has("left"):
		up = 0.0
	m.node.position = foot.lerp(perch, up)
	m.node.rotation.y = lerp_angle(_heading(row[1]) + (PI if home > 0.0 else 0.0), _heading(Vector2(0, 1)), up)
	m.arm.rotation.z = lerpf(0.7, 1.5, up)
	if not a.has("left"):
		_lid(v, smoothstep(0.75, 1.0, up) * (1.0 - smoothstep(-0.25, 0.1, a.t - a.T)))
	var flow: bool = a.t > a.walk + 1.5 and a.t < a.T - 0.5
	if flow:
		_hear(a, "milk", "milk_pump", 0.0, 1.0, a.w.origin + Vector3.UP * 3.0)
	# along the ground behind him, up the side and in at the lid
	var pts := PackedVector3Array()
	var start := 0.0
	while start < s:
		var r := _along(a, start)
		var off := Vector2(-r[1].y, r[1].x) * 0.12 * sin(start * 1.3)
		pts.append(Vector3(r[0].x + off.x, _floor(a, r[0]) + 0.1, r[0].y + off.y))
		start += 0.45
	var hand: Vector3 = m.node.transform * Vector3(0.5, lerpf(0.95, 1.45, up), 0.22)
	if up > 0.5:
		pts.append(foot + Vector3(0.1, 0.1, 0.1))
		pts.append(foot.lerp(hand, 0.5) + Vector3(0.1, 0, -0.1))
	pts.append(hand)
	if up > 0.9:
		pts.append(a.w * Vector3(0, 3.95, a.side * 0.35))
		pts.append(a.w * Vector3(0, 3.85, 0.05))
		pts.append(a.w * Vector3(0, 3.35, 0))
	var mm: MultiMesh = a.hose.multimesh
	for k in mm.instance_count:
		if k >= pts.size() - 1:
			mm.set_instance_transform(k, Transform3D(Basis().scaled(Vector3.ZERO), Vector3.ZERO))
			continue
		var d := pts[k + 1] - pts[k]
		var along := d.normalized()
		var flat := along.cross(Vector3.RIGHT if absf(along.x) < 0.8 else Vector3.FORWARD).normalized()
		var fat := 1.0
		if flow:                            # it swells as each gulp goes by
			fat = 1.0 + 0.45 * maxf(0.0, sin((k * 0.9 if a.out else -k * 0.9) + a.t * 9.0))
		mm.set_instance_transform(k, Transform3D(Basis(flat * fat, along * (d.length() + 0.05), flat.cross(along) * fat), (pts[k] + pts[k + 1]) / 2.0))
