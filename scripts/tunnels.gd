extends Node3D
## Tunnels made by the player. Track laid level through a high hill goes underneath it: the hill is
## left standing, a stone portal is set in at each end, and the bore is lined with brick. In the plan
## these stretches are marked 2 in an edge's `span`. (The first tunnel at Elderwick is older, and is
## part of that hill; see `depth` in main.gd.)

const Trackwork = preload("res://scripts/trackwork.gd")
const TUNNEL := 2
const COVER := 8.2            # how far the land must stand above the rails
const HALF := 2.45            # the bore: half its width, where its arch begins, and how far that rises
const SPRING := 3.9
const RISE := 2.6

var game
var runs: Array = []          # { "edge", "from", "to" }
var map: ImageTexture


func setup(g) -> void:
	game = g
	RenderingServer.global_shader_parameter_set("tunnel_at", Vector4.ZERO)


## Every stretch of an edge that is underground: [from, to] in centimetres.
static func stretches(e: Dictionary) -> Array:
	var out := []
	var k: float = e.len / maxi(e.span.size() - 1, 1)
	for r in _blocks(e.span):
		out.append([r.x * k, r.y * k])
	return out


static func _blocks(span: PackedByteArray) -> Array:
	var out := []
	var from := -1
	for i in span.size():
		if span[i] == TUNNEL and from < 0:
			from = i
		if from >= 0 and (span[i] != TUNNEL or i == span.size() - 1):
			out.append(Vector2i(from, i))
			from = -1
	return out


## Mark the parts of some new track that are deep enough under the land to be tunnels.
static func mark(span: PackedByteArray, pts: PackedVector2Array, ups: PackedFloat32Array, land) -> PackedByteArray:
	var deep := PackedByteArray()
	deep.resize(pts.size())
	for i in pts.size():
		deep[i] = 1 if land.shaped(pts[i]) - (0.0 if ups.is_empty() else ups[i]) > COVER else 0
	# no daylight for less than a coach between two tunnels, and no tunnel shorter than that
	for fill in [[0, 60], [1, 72]]:
		var i := 0
		while i < deep.size():
			var j := i
			while j < deep.size() and deep[j] == deep[i]:
				j += 1
			if deep[i] == fill[0] and j - i < fill[1] and (fill[0] == 1 or i > 0 and j < deep.size()):
				for k in range(i, j):
					deep[k] = 1 - fill[0]
			i = j
	if not 1 in deep:
		return span
	if span.is_empty():
		span.resize(pts.size())
	for i in pts.size():
		if deep[i]:
			span[i] = TUNNEL
	return span


## After any change to the track.
func refresh() -> void:
	runs.clear()
	for e in game.plan.alive():
		if TUNNEL in game.plan.edges[e].span:
			for r in stretches(game.plan.edges[e]):
				runs.append({"edge": e, "from": r[0], "to": r[1]})
	_draw_map()


## The mouths: [place, the way out].
func mouths() -> Array:
	var out := []
	for r in runs:
		for end in [[r.from, -1.0], [r.to, 1.0]]:
			var p: Vector2 = game.plan.at(r.edge, end[0])
			out.append([Vector3(p.x, game.plan.up(r.edge, end[0]), p.y), game.plan.heading(r.edge, end[0]) * end[1]])
	return out


func _in(hit: Array) -> float:
	for r in runs:
		if r.edge == hit[1] and hit[2] >= r.from and hit[2] <= r.to:
			return minf(hit[2] - r.from, r.to - hit[2])
	return -1.0


## Is there a tunnel under this place?
func beneath(p: Vector2, aside := 2.9) -> bool:
	if runs.is_empty():
		return false
	var hit: Array = game.plan.nearest(p, aside)
	return not hit.is_empty() and _in(hit) >= 0.0


## Centimetres in from the nearer mouth, or -1 in the open.
func depth(p: Vector3, aside := 2.9) -> float:
	if runs.is_empty():
		return -1.0
	var hit: Array = game.plan.nearest(Vector2(p.x, p.z), aside, 1 << 30, -1, p.y - 3.0, 4.2)
	return -1.0 if hit.is_empty() else _in(hit)


## Which of the runs this is in, or -1.
func which(p: Vector3) -> int:
	if depth(p) < 0.0:
		return -1
	var hit: Array = game.plan.nearest(Vector2(p.x, p.z), 2.9, 1 << 30, -1, p.y - 3.0, 4.2)
	return runs.find_custom(func(r): return r.edge == hit[1] and hit[2] >= r.from and hit[2] <= r.to)


## The portals and lining for one edge.
func build(id: int, node: Node3D) -> void:
	var plan = game.plan
	for r in stretches(plan.edges[id]):
		for end in [[r[0], -1.0], [r[1], 1.0]]:
			var p: Vector2 = plan.at(id, end[0])
			var out: Vector2 = plan.heading(id, end[0]) * end[1]
			game._solid(game._put("portal", Vector3(p.x, plan.up(id, end[0]), p.y), -out.angle(), node))
		var path := PackedVector2Array()
		var ups := PackedFloat32Array()
		var n := maxi(4, roundi((r[1] - r[0] - 1.0) / 1.0))
		for i in n + 1:
			var d := lerpf(r[0] + 0.5, r[1] - 0.5, float(i) / n)
			path.append(plan.at(id, d))
			ups.append(plan.up(id, d))
		var ring := [Vector2(-HALF, -0.14), Vector2(HALF, -0.14), Vector2(HALF, SPRING)]
		for k in range(1, 15):
			ring.append(Vector2(cos(PI * k / 14.0) * HALF, SPRING + sin(PI * k / 14.0) * RISE))
		ring.append(Vector2(-HALF, -0.14))
		var mesh := ArrayMesh.new()
		Trackwork.surface(mesh, [Trackwork.sweep(path, 0.0, ring, ups)], game.surf.get_material("TunnelBrick"))
		var m := MeshInstance3D.new()
		m.mesh = mesh
		m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		node.add_child(m)
		var body := StaticBody3D.new()
		var c := CollisionShape3D.new()
		c.shape = mesh.create_trimesh_shape()
		c.shape.backface_collision = true
		body.add_child(c)
		node.add_child(body)


## How dark it is underground, for the shaders: how far in, and at what level.
func _draw_map() -> void:
	var land = game.land
	if runs.is_empty():
		RenderingServer.global_shader_parameter_set("tunnel_at", Vector4.ZERO)
		return
	var img := Image.create(land.W, land.D, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 1))
	var best := {}
	for r in runs:
		var d: float = r.from
		while d <= r.to:
			var p: Vector2 = game.plan.at(r.edge, d)
			var up: float = game.plan.up(r.edge, d)
			var c: Rect2i = land._cells(p, 8.0)
			for j in range(c.position.y, c.end.y):
				for i in range(c.position.x, c.end.x):
					var far := p.distance_to(Vector2(land.X0 + i * land.STEP, land.Z0 + j * land.STEP))
					if far < 8.0 and far < best.get(Vector2i(i, j), 99.0):
						best[Vector2i(i, j)] = far
						img.set_pixel(i, j, Color(clampf(minf(d - r.from, r.to - d) / 40.0, 0.0, 1.0) if far < 4.6 else 0.0, clampf((up + 12.0) / 40.0, 0.0, 1.0), 0.0))
			d += 0.7
	map = ImageTexture.create_from_image(img)
	RenderingServer.global_shader_parameter_set("tunnel_map", map)
	RenderingServer.global_shader_parameter_set("tunnel_at", Vector4(land.X0 - land.STEP / 2.0, land.Z0 - land.STEP / 2.0, land.W * land.STEP, land.D * land.STEP))
