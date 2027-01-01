extends Node3D
## Clouds of cotton wool, drifting over the tables on a light wind with their shadows below them. One patch of sky is
## laid out again and again, so the shadows need only one small picture, which the other shaders read for themselves
## (shaders/clouds.gdshaderinc). A cloud that comes between the camera and what it is looking at is pulled thin.

const PATCH := Vector2(560, 420)
const ACROSS := Vector2i(3, 3)         # so many clouds to the patch
const HIGH := 88.0
const SHELLS := 13                     # layers of fibre
const SIZE := Vector2i(160, 120)       # of the picture of their shadows
const SHAPES := ["cloud0", "cloud1", "cloud2"]
const WIND := Vector2(2.3, 0.8)
const BEYOND := 34.0                   # how far past the tables they go before they are gone

var game
var clouds: Array = []                 # { "at", "y", "turn", "scale", "shape", "reach" }
var shapes: Array = []                 # a mesh of each, with its layers
var shown := {}                        # [cloud, which patch] -> { "node", "stuff", "fade", "shape" }
var spare: Array = []
var drift := Vector2.ZERO
var told := {}


func setup(g) -> void:
	game = g
	for s in SHAPES:
		var n: Node = load(g.MODELS + s + ".glb").instantiate()
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_colors = true
		mm.use_custom_data = true
		mm.mesh = n.find_children("*", "MeshInstance3D", true, false)[0].mesh
		mm.instance_count = SHELLS
		for i in SHELLS:
			mm.set_instance_transform(i, Transform3D())
			mm.set_instance_color(i, Color.WHITE)
			mm.set_instance_custom_data(i, Color(float(i) / (SHELLS - 1), 0, 0))
		mm.custom_aabb = mm.mesh.get_aabb().grow(4.0)
		shapes.append(mm)
		n.free()
	var r := RandomNumberGenerator.new()
	r.seed = 31
	for j in ACROSS.y:
		for i in ACROSS.x:
			var big := r.randf_range(1.15, 1.95)
			clouds.append({"at": (Vector2(i, j) + Vector2(0.5 + 0.5 * (j % 2), 0.5) + Vector2(r.randf_range(-0.24, 0.24), r.randf_range(-0.22, 0.22))) * PATCH / Vector2(ACROSS),
				"y": HIGH + r.randf_range(-3.0, 9.0), "turn": r.randf() * TAU, "scale": big, "shape": (i + 2 * j + r.randi() % 2) % 3})
	for c in clouds:
		var box: AABB = shapes[c.shape].mesh.get_aabb()
		c.reach = maxf(box.size.x, box.size.z) / 2.0 * c.scale
	RenderingServer.global_shader_parameter_set("cloud_map", ImageTexture.create_from_image(_shadows()))


## The patch of sky as it would be seen from above: every corner of every cloud leaves a mark, and then it is all softened.
func _shadows() -> Image:
	var much := PackedFloat32Array()
	much.resize(SIZE.x * SIZE.y)
	var cell := PATCH / Vector2(SIZE)
	for c in clouds:
		var turn := Transform2D(0.0, Vector2.ZERO)
		turn = turn.rotated(-c.turn).scaled(Vector2.ONE * c.scale)
		for v: Vector3 in shapes[c.shape].mesh.get_faces():
			var p: Vector2 = (c.at + turn * Vector2(v.x, v.z)) / cell
			much[posmod(floori(p.y), SIZE.y) * SIZE.x + posmod(floori(p.x), SIZE.x)] = 1.0
	for go in 2:
		for way in [Vector2i(1, 0), Vector2i(0, 1)]:
			var was := much.duplicate()
			for y in SIZE.y:
				for x in SIZE.x:
					var sum := 0.0
					for k in range(-1, 2):
						sum += was[posmod(y + k * way.y, SIZE.y) * SIZE.x + posmod(x + k * way.x, SIZE.x)]
					much[y * SIZE.x + x] = sum / 3.0
	var img := Image.create(SIZE.x, SIZE.y, false, Image.FORMAT_R8)
	for y in SIZE.y:
		for x in SIZE.x:
			img.set_pixel(x, y, Color(much[y * SIZE.x + x], 0, 0))
	return img


## 2 for clouds and shadows, 1 for the shadows alone, 0 for a clear sky.
func wanted() -> int:
	return game.settings.p.clouds


func run(delta: float) -> void:
	var w = game.weather
	drift += WIND * (1.0 + 2.2 * w.gale) * delta
	var sun: Vector3 = game.sun.global_basis.z
	var slant := Vector2(sun.x, sun.z) / maxf(sun.y, 0.05)
	slant = slant.limit_length(2.2)
	var night := smoothstep(0.0, 1.0, game.evening)
	# under a dull sky nothing has much of a shadow
	var dark: float = (1.0 - 0.9 * w.cloud) * (1.0 - w.mist) * lerpf(0.9, 0.5, night) if wanted() > 0 else 0.0
	_tell("cloud_at", Vector4(fposmod(drift.x, PATCH.x), fposmod(drift.y, PATCH.y), dark, HIGH + 4.0))
	_tell("cloud_sun", Vector4(slant.x, slant.y, 1.0 / PATCH.x, 1.0 / PATCH.y))
	hang(delta)


func _tell(what: String, v) -> void:
	if told.get(what) != v:
		told[what] = v
		RenderingServer.global_shader_parameter_set(what, v)


## How far inside the edge of the tables this is, counting from a little way beyond them.
func _inside(p: Vector2) -> float:
	var best := 0.0
	for b in game.land.boards:
		var r: Rect2 = game.land.rect(b).grow(BEYOND)
		best = maxf(best, minf(minf(p.x - r.position.x, r.end.x - p.x), minf(p.y - r.position.y, r.end.y - p.y)))
	return best


## Put up the clouds that are over the tables just now, and take down the rest.
func hang(delta: float) -> void:
	var w = game.weather
	var night := smoothstep(0.0, 1.0, game.evening)
	var over := {}
	if wanted() == 2 and w.mist < 0.9:
		var r: Rect2 = game.land.bounds().grow(BEYOND)
		for k in clouds.size():
			var c: Dictionary = clouds[k]
			var from: Vector2 = ((r.position - c.at - drift) / PATCH).ceil()
			var to: Vector2 = ((r.end - c.at - drift) / PATCH).floor()
			for i in range(int(from.x), int(to.x) + 1):
				for j in range(int(from.y), int(to.y) + 1):
					var p: Vector2 = c.at + drift + Vector2(i, j) * PATCH
					var much := smoothstep(0.0, BEYOND, _inside(p))
					if much > 0.0:
						over[Vector3i(k, i, j)] = [p, much]
	for key in shown.keys():
		if not over.has(key):
			shown[key].node.visible = false
			spare.append(shown[key])
			shown.erase(key)
	var sun: Vector3 = Vector3(game.sun.light_color.r, game.sun.light_color.g, game.sun.light_color.b) * game.sun.light_energy
	for key in over:
		var c: Dictionary = clouds[key.x]
		if not shown.has(key):
			shown[key] = _another()
			shown[key].node.multimesh = shapes[c.shape]
			shown[key].fade = -1.0
		var s: Dictionary = shown[key]
		var at := Vector3(over[key][0].x, c.y, over[key][0].y)
		var fade: float = over[key][1] * (1.0 - w.mist) * _clear(at, c.reach)
		s.fade = fade if s.fade < 0.0 else lerpf(s.fade, fade, 1.0 - exp(-delta * 3.5))
		var n: MultiMeshInstance3D = s.node
		n.visible = s.fade > 0.02
		if not n.visible:
			continue
		n.transform = Transform3D(Basis(Vector3.UP, c.turn).scaled(Vector3.ONE * c.scale * (1.0 + 0.3 * w.cloud)), at)
		s.stuff.set_shader_parameter("fade", s.fade)
		s.stuff.set_shader_parameter("grey", w.cloud)
		s.stuff.set_shader_parameter("sun_dir", game.sun.global_basis.z)
		s.stuff.set_shader_parameter("sun_light", sun * 0.40 + Vector3.ONE * 0.5 * w.flash)
		s.stuff.set_shader_parameter("sky_light", Vector3(0.34, 0.37, 0.42).lerp(Vector3(0.045, 0.052, 0.075), night))


func _another() -> Dictionary:
	if not spare.is_empty():
		return spare.pop_back()
	var n := MultiMeshInstance3D.new()
	var m := ShaderMaterial.new()
	m.shader = preload("res://shaders/cloud.gdshader")
	m.set_shader_parameter("noise_map", game.surf.noise)
	m.render_priority = 2                  # after the smoke, which is always below
	n.material_override = m
	n.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(n)
	return {"node": n, "stuff": m, "fade": -1.0}


## Is it out of the way? 1 if so, 0 if it hides what the camera is looking at, or there is building to be done.
func _clear(at: Vector3, reach: float) -> float:
	if game.builder.open:
		return 0.0
	var eye: Vector3 = game.cam.position
	var ahead: Vector3 = -game.cam.global_basis.z
	var to := at - eye
	var along := to.dot(ahead)
	var room := smoothstep(reach * 0.9, reach * 2.0, to.length())       # never right in front of the lens
	var far := eye.y / maxf(-ahead.y, 0.02)                              # where it is looking at the table
	if along < 0.0 or along > far:
		return room
	var half := along * tan(deg_to_rad(game.cam.fov / 2.0))
	return room * smoothstep(half * 0.45, half * 0.45 + reach * 0.7, (to - ahead * along).length() - reach * 0.5)
