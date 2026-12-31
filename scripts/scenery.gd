extends Node3D
## Everything that stands on the land. Each thing is a small dictionary, so it can be placed,
## moved, taken away and saved.

# box: half width, then back and front (front faces the track). snap: distance from the front to
# the centre of the track it belongs beside. flat: levels the ground under it.
const KINDS := {
	"station": {"label": "Station", "group": "Railway", "box": [33.0, -12.6, 0.0], "snap": 1.9, "long": 42.0, "role": "station", "reach": 33.0},
	"halt": {"label": "Halt", "group": "Railway", "box": [12.2, -5.0, 0.0], "snap": 1.9, "role": "station", "reach": 12.0},
	"turntable": {"label": "Turntable", "group": "Railway", "box": [11.6, -11.6, 11.6], "round": true, "level": true},
	"signal_box": {"label": "Signal box", "group": "Railway", "box": [3.6, -2.2, 2.2], "flat": true, "lamps": [[0, 4.4, 0, 7.0, 4.0]]},
	"signal": {"label": "Signal", "group": "Railway", "box": [0.3, -0.3, 0.3]},
	"platform_lamp": {"label": "Lamp", "group": "Railway", "box": [0.3, -0.3, 0.3], "lamps": [[0, 3.4, 0, 13.0, 7.0]]},
	"water_tower": {"label": "Water tower", "group": "Railway", "box": [1.7, -1.7, 1.7], "flat": true},
	"colliery": {"label": "Colliery", "group": "Industry", "box": [9.0, -7.0, 0.0], "snap": 2.2, "role": "goods", "reach": 9.0, "makes": ["coal"], "wants": ["parcels"], "lamps": [[2, 3.4, 1.0, 10.0, 5.0]]},
	"merchant": {"label": "Coal merchant", "group": "Industry", "box": [6.9, -5.0, 0.0], "snap": 2.2, "role": "goods", "reach": 7.0, "makes": [], "wants": ["coal"], "lamps": [[4, 2.6, 0.6, 8.0, 3.0]]},
	"creamery": {"label": "Creamery", "group": "Industry", "box": [7.2, -6.8, 0.0], "snap": 2.2, "role": "goods", "reach": 7.2, "makes": ["milk"], "wants": ["coal"], "lamps": [[0, 3.6, 0.8, 9.0, 4.0]]},
	"goods_shed": {"label": "Goods shed", "group": "Industry", "box": [6.7, -6.8, 0.0], "snap": 2.2, "role": "goods", "reach": 6.7, "makes": ["parcels"], "wants": ["milk", "parcels"], "lamps": [[0, 3.8, 0.8, 9.0, 4.0]]},
	"house_brick": {"label": "Brick house", "group": "Village", "box": [4.7, -3.0, 3.2], "flat": true, "lamps": [[0, 3.0, 4.5, 8.0, 1.6]]},
	"house_stone": {"label": "Stone house", "group": "Village", "box": [3.9, -2.8, 3.0], "flat": true, "lamps": [[0, 3.0, 4.5, 8.0, 1.6]]},
	"church": {"label": "Church", "group": "Village", "box": [6.8, -5.8, 5.8], "flat": true, "lamps": [[4.8, 2.4, 3.4, 8.0, 1.6]]},
	"barn": {"label": "Barn", "group": "Village", "box": [5.4, -3.0, 4.2], "flat": true},
	"car": {"label": "Motor car", "group": "Village", "box": [2.1, -0.9, 0.9]},
	"lorry": {"label": "Lorry", "group": "Village", "box": [3.3, -1.0, 1.0]},
	"tree0": {"label": "Oak", "group": "Country", "box": [1.2, -1.2, 1.2], "many": true},
	"tree1": {"label": "Ash", "group": "Country", "box": [1.2, -1.2, 1.2], "many": true},
	"tree2": {"label": "Fir", "group": "Country", "box": [1.0, -1.0, 1.0], "many": true},
	"bush": {"label": "Bush", "group": "Country", "box": [1.0, -0.8, 0.8], "many": true},
	"cow": {"label": "Cow", "group": "Country", "box": [0.7, -0.4, 0.4]},
	"sheep": {"label": "Sheep", "group": "Country", "box": [0.5, -0.3, 0.3]},
	"figure0": {"label": "Railwayman", "group": "Country", "box": [0.3, -0.3, 0.3]},
	"figure1": {"label": "Traveller", "group": "Country", "box": [0.3, -0.3, 0.3]},
	"figure2": {"label": "Lady", "group": "Country", "box": [0.3, -0.3, 0.3]},
	"fence": {"label": "Fence", "group": "Country", "box": [2.0, -0.2, 0.2]},
	"telegraph": {"label": "Telegraph pole", "group": "Country", "box": [0.3, -1.0, 1.0]},
}
const NAMES := ["ELDERWICK", "FERNHOLLOW", "MARLOW END", "STOKE BARTON", "HAZELMERE", "ASHBOURNE", "THORNLEY", "WREN'S CROSS", "LITTLE DEEPING", "OXBRIDGE"]

var game
var items := {}               # id -> { "id", "kind", "x", "z", "turn", "scale", "tint", "name" }
var nodes := {}               # id -> Node3D, for all but trees and bushes
var next_id := 1
var sorted := {}              # kind -> its items, worked out when first asked for
var groves := {}              # kind -> MultiMeshInstance3D
var trunks: StaticBody3D
var wires: MeshInstance3D
var crossings: Array = []     # { "at", "turn", "edge", "along", "gates": [...] }
var crossing_root: Node3D
var road := PackedVector2Array()
var loading := false


func setup(g) -> void:
	game = g
	for k in ["tree0", "tree1", "tree2", "bush"]:
		var n := MultiMeshInstance3D.new()
		n.multimesh = MultiMesh.new()
		n.multimesh.transform_format = MultiMesh.TRANSFORM_3D
		n.multimesh.use_colors = true
		n.multimesh.mesh = g._mesh_of(k)
		add_child(n)
		groves[k] = n
	trunks = StaticBody3D.new()
	add_child(trunks)
	crossing_root = Node3D.new()
	add_child(crossing_root)


## Everything of one kind.
func of(kind: String) -> Array:
	if not sorted.has(kind):
		sorted[kind] = items.values().filter(func(i): return i.kind == kind)
	return sorted[kind]


static func label(kind: String) -> String:
	return KINDS[kind].label


func clear() -> void:
	for n in nodes.values():
		n.queue_free()
	nodes.clear()
	items.clear()
	sorted.clear()
	next_id = 1


func to_dict() -> Dictionary:
	return {"items": items.values().map(func(i): return i.duplicate(true)), "road": road}


func from_dict(d: Dictionary) -> void:
	clear()
	loading = true
	road = d.road
	for i in d.items:
		add(i.kind, i.x, i.z, i.turn, i)
	loading = false
	refresh()


func load_rows(rows: Array) -> void:
	clear()
	loading = true
	for r in rows:
		var extra := {}
		if r.size() > 5:
			extra = {"scale": r[4], "tint": Color(r[5], r[6], r[7])}
		add(r[0], r[1], r[2], r[3], extra)
	loading = false
	refresh()


## Rebuild what depends on everything at once.
func refresh() -> void:
	_plant()
	_string_wires()
	find_crossings()


func add(kind: String, x: float, z: float, turn: float, extra := {}) -> Dictionary:
	var spec: Dictionary = KINDS[kind]
	var i := {"id": extra.get("id", next_id), "kind": kind, "x": x, "z": z, "turn": turn,
		"scale": extra.get("scale", 1.0), "tint": extra.get("tint", Color.WHITE), "name": extra.get("name", "")}
	next_id = maxi(next_id, i.id) + 1
	if spec.get("role", "") == "station" and i.name == "":
		i.name = _new_name()
	items[i.id] = i
	sorted.clear()
	if spec.get("many", false):
		if not loading:
			_plant()
	else:
		_stand(i)
	if kind == "telegraph" and not loading:
		_string_wires()
	return i


func remove(id: int) -> void:
	var kind: String = items[id].kind
	items.erase(id)
	sorted.clear()
	if nodes.has(id):
		nodes[id].queue_free()
		nodes.erase(id)
	if KINDS[kind].get("many", false) and not loading:
		_plant()
	if kind == "telegraph" and not loading:
		_string_wires()


func _new_name() -> String:
	var used := items.values().map(func(i): return i.name)
	for n in NAMES:
		if not n in used:
			return n
	return "HALT %d" % items.size()


func ground(i: Dictionary) -> float:
	return 0.0 if KINDS[i.kind].has("snap") or KINDS[i.kind].has("level") else game.land.at(i.x, i.z)


func place(i: Dictionary) -> Transform3D:
	var t := Transform3D(Basis(Vector3.UP, i.turn), Vector3(i.x, ground(i), i.z))
	if i.kind == "fence":   # a bay follows the slope between its two ends
		var far := t * Vector3(4, 0, 0)
		var x := (Vector3(far.x, game.land.at(far.x, far.z), far.z) - t.origin).normalized()
		var z := x.cross(Vector3.UP).normalized()
		t.basis = Basis(x, z.cross(x), z)
	return t


func _stand(i: Dictionary) -> void:
	var spec: Dictionary = KINDS[i.kind]
	var paint := {}
	if i.kind == "car":
		paint = {"Paint": ["27405e", "5c1f1c", "2f4a34", "22232a", "6d6146"][i.id % 5]}
	elif i.kind == "lorry":
		paint = {"Paint": ["3a4f2f", "6a3a1e", "2b3d57"][i.id % 3]}
	var n: Node3D = game._put(i.kind, Vector3.ZERO, 0.0, self, paint)
	n.transform = place(i)
	nodes[i.id] = n
	if spec.box[0] > 1.0 and i.kind != "fence":
		game._solid(n)
	for l in spec.get("lamps", []):
		game._lamp(n, Vector3(l[0], l[1], l[2]), l[3], l[4])
	if i.kind == "station":
		_dress_station(n, i.name)
	elif i.kind == "halt":
		_name_board(n, i.name, Vector3(-7.0, 1.75, -4.3))
		_name_board(n, i.name, Vector3(7.0, 1.75, -4.3))
		for x in [-9.5, 0.0, 9.5]:
			game._put("platform_lamp", Vector3(x, 1.75, -3.6), 0.0, n)
			game._lamp(n, Vector3(x, 5.0, -3.4), 12.0, 7.0)


func _dress_station(n: Node3D, title: String) -> void:
	game._sign(n, title, Vector3(0, 4.56, -6.17), 0.0062, Color("f3ecd8"))
	for x in [-19.0, 19.0]:
		_name_board(n, title, Vector3(x, 1.75, -5.9))
	for x in [-28.0, -14.0, 14.0, 28.0]:
		game._put("platform_lamp", Vector3(x, 1.75, -4.6), 0.0, n)
		game._lamp(n, Vector3(x, 5.2, -4.4), 15.0, 9.0)
	for x in [-4.5, 4.5]:
		game._lamp(n, Vector3(x, 4.7, -3.6), 9.0, 5.0)


func _name_board(n: Node3D, title: String, at: Vector3) -> void:
	var board := Node3D.new()
	board.position = at
	n.add_child(board)
	var w := maxf(4.0, title.length() * 0.42)
	for q in [-w / 2.0 + 0.1, w / 2.0 - 0.1]:
		game._box(board, Vector3(q, 1.0, 0), Vector3(0.13, 2.0, 0.13), "White")
	game._box(board, Vector3(0, 1.45, 0.08), Vector3(w, 0.9, 0.06), "DoorPaint")
	game._sign(board, title, Vector3(0, 1.45, 0.115), 0.0125, Color("f3ecd8"))


## Trees and bushes are drawn together, each kind in one go.
func _plant() -> void:
	for c in trunks.get_children():
		c.queue_free()
	for kind in groves:
		var mine: Array = items.values().filter(func(i): return i.kind == kind)
		var mm: MultiMesh = groves[kind].multimesh
		mm.instance_count = mine.size()
		for k in mine.size():
			var i: Dictionary = mine[k]
			var y: float = game.land.at(i.x, i.z) - 0.1
			mm.set_instance_transform(k, Transform3D(Basis(Vector3.UP, i.turn).scaled(Vector3.ONE * i.scale), Vector3(i.x, y, i.z)))
			mm.set_instance_color(k, i.tint)
			if kind != "bush":
				var c := CollisionShape3D.new()
				c.shape = CylinderShape3D.new()
				c.shape.radius = 0.32
				c.shape.height = 8.0
				c.position = Vector3(i.x, y + 3.9, i.z)
				trunks.add_child(c)


## Set everything back on the ground after the land has changed.
## Trees and wires again, after many were added or taken away at once.
func replant() -> void:
	_plant()
	_string_wires()


func settle() -> void:
	for id in nodes:
		nodes[id].transform = place(items[id])
	refresh()


func _string_wires() -> void:
	if wires:
		wires.queue_free()
		wires = null
	var tops: Array = items.values().filter(func(i): return i.kind == "telegraph").map(func(i): return place(i))
	var mesh := ArrayMesh.new()
	for i in tops.size() - 1:
		if tops[i].origin.distance_to(tops[i + 1].origin) > 40.0:
			continue
		for y in [7.81, 8.41]:
			for z in [-0.85, 0.85]:
				var a: Vector3 = tops[i] * Vector3(0, y, z)
				var b: Vector3 = tops[i + 1] * Vector3(0, y, z)
				var pts := PackedVector3Array()
				for k in 17:
					var t := k / 16.0
					pts.append(a.lerp(b, t) + Vector3.DOWN * 4.0 * t * (1.0 - t) * 0.75)
				var arr := []
				arr.resize(Mesh.ARRAY_MAX)
				arr[Mesh.ARRAY_VERTEX] = pts
				mesh.add_surface_from_arrays(Mesh.PRIMITIVE_LINE_STRIP, arr)
	if mesh.get_surface_count() == 0:
		return
	wires = MeshInstance3D.new()
	wires.mesh = mesh
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.05, 0.04, 0.035, 0.6)
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.distance_fade_mode = BaseMaterial3D.DISTANCE_FADE_PIXEL_ALPHA
	m.distance_fade_min_distance = 130.0
	m.distance_fade_max_distance = 45.0
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	wires.material_override = m
	wires.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(wires)


## Put a gated crossing wherever the lane meets the railway.
func find_crossings() -> void:
	for c in crossing_root.get_children():
		c.queue_free()
	crossings.clear()
	for k in road.size() - 1:
		var hit: Array = game.plan.nearest((road[k] + road[k + 1]) / 2.0, 3.0)
		if hit.is_empty() or game.hidden(hit[3]):
			continue
		var e: Dictionary = game.plan.edges[hit[1]]
		var i := clampi(int(hit[2] / e.len * (e.pts.size() - 1)), 6, maxi(6, e.pts.size() - 7))
		for j in range(maxi(i - 8, 0), mini(i + 8, e.pts.size() - 1)):
			var x = Geometry2D.segment_intersects_segment(road[k], road[k + 1], e.pts[j], e.pts[j + 1])
			if x == null or crossings.any(func(c): return c.at.distance_to(x) < 1.0):
				continue
			_make_crossing(x, (e.pts[j + 1] - e.pts[j]).normalized(), (road[k + 1] - road[k]).normalized(), hit[1], e.len * j / (e.pts.size() - 1))
			break


func _make_crossing(at: Vector2, rail: Vector2, lane: Vector2, edge: int, along: float) -> void:
	var c := {"at": at, "edge": edge, "along": along, "gates": [], "shut": 0.0, "k": 0}
	var best := INF
	for k in road.size():
		if road[k].distance_to(at) < best:
			best = road[k].distance_to(at)
			c.k = k
	game._put("crossing", Vector3(at.x, game.plan.rail_top, at.y), -rail.angle(), crossing_root)
	for s in [-1.0, 1.0]:   # one gate each side, hinged on the left of the lane
		var post: Vector2 = at + lane * s * 3.4 + lane.orthogonal() * s * 2.3
		var g: Node3D = game._put("gate", Vector3(post.x, 0.0, post.y), 0.0, crossing_root)
		var closed: float = -(lane.orthogonal() * -s).angle()
		c.gates.append([g, closed, closed - PI / 2.0])
		g.rotation.y = closed - PI / 2.0
	crossings.append(c)


# --- finding things -------------------------------------------------------

func local(i: Dictionary, p: Vector2) -> Vector2:
	return (p - Vector2(i.x, i.z)).rotated(i.turn)


func under(p: Vector2, margin := 0.4) -> int:
	var best := -1
	var least := INF
	for i in items.values():
		var b: Array = KINDS[i.kind].box
		var q := local(i, p)
		if i.kind == "fence":
			q.x -= 2.0
		if absf(q.x) < b[0] + margin and q.y > b[1] - margin and q.y < b[2] + margin:
			var area: float = b[0] * (b[2] - b[1])
			if area < least:
				least = area
				best = i.id
	return best


## Would a building with this footprint stand clear of track and other buildings?
func fits(kind: String, at: Vector2, turn: float) -> String:
	var b: Array = KINDS[kind].box
	var snap: float = KINDS[kind].get("snap", 0.0)
	if not game.land.on_board(at, 1.0):
		return "That is off the board"
	if KINDS[kind].has("round") and (game.has_hill() and game.depth(Vector3(at.x, 1, at.y), 24.0, 24.0) > 0.0 or not game.land.on_board(at, 12.9)):
		return "There is no room for it there"
	var big: bool = b[0] > 1.5
	var step := 1.0 if big else 0.5
	var x: float = -b[0]
	while x <= b[0]:
		var z: float = b[1]
		while z <= b[2]:
			if KINDS[kind].has("round") and Vector2(x, z).length() > b[0]:
				z += step
				continue
			var p := at + Vector2(x, z).rotated(-turn)
			var hit: Array = game.plan.nearest(p, 1.55 if snap > 0.0 else 2.4)
			if not hit.is_empty() and not game.hidden(hit[3]):
				return "The track is in the way"
			z += step
		x += step
	if big:
		for i in items.values():
			var o: Array = KINDS[i.kind].box
			if o[0] <= 1.5:
				continue
			var other := local(i, at + Vector2(0, (b[1] + b[2]) / 2.0).rotated(-turn))
			if KINDS[kind].has("round"):
				var q := local(i, at)
				var gap := Vector2(maxf(absf(q.x) - o[0], 0.0), maxf(maxf(o[1] - q.y, q.y - o[2]), 0.0)).length()
				if gap < b[0] + 0.3:
					return "%s is in the way" % KINDS[i.kind].label
				continue
			var need: float = minf(b[0], (b[2] - b[1]) / 2.0) + 0.2
			if absf(other.x) < o[0] + need and other.y > o[1] - need and other.y < o[2] + need:
				return "%s is in the way" % KINDS[i.kind].label
	return ""


## Turn a platform or loading dock to face the nearest track: [place, turn], or [] if none is near.
func beside_track(kind: String, p: Vector2) -> Array:
	var hit: Array = game.plan.nearest(p, 12.0)
	if hit.is_empty():
		return []
	var h: Vector2 = game.plan.heading(hit[1], hit[2])
	var out: Vector2 = (p - hit[3]).normalized()
	var side := h.orthogonal()
	if side.dot(out) < 0.0:
		side = -side
	return [hit[3] + side * KINDS[kind].snap, Vector2(-side.x, -side.y).angle_to(Vector2.DOWN)]
