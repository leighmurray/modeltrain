extends Node3D
## The room the tables stand in: an attic, a garden shed or a spare room, built to go round however many tables there are.
## Each wall, with what stands against it, is one thing to draw, and is taken away while the camera is behind it. They cast
## no shadow on the tables: the light in there comes from the windows, and shaders/room.gdshader reckons where it falls.

const FLOOR := -92.0                     # the tables are as high as a kitchen worktop
const ROUND := 270.0                     # floor all round the tables: furniture along the walls, and a wide way past it
const NAMES := ["None", "Attic", "Garden shed", "Spare room"]
const ROOM := preload("res://shaders/room.gdshader")
const WINDOW := preload("res://shaders/window.gdshader")
const MOST_WINDOWS := 20                 # as many as the shader knows of
const PLAIN := 0.0
const WOOD := 1.0
const BRICK := 2.0
const GLOWS := 3.0
const METAL := 4.0
const CLOTH := 5.0

# what things are made of: colour, how rough, which map, and how wide the boards are
const STUFF := {
	"PineDark": ["7a4f2e", 0.5, WOOD], "PineWorn": ["b08a5c", 0.72, WOOD], "Deal": ["c69a63", 0.66, WOOD], "Ash": ["c9ab7c", 0.55, WOOD], "Elm": ["8a5a34", 0.42, WOOD],
	"Mahogany": ["5a2a18", 0.3, WOOD], "FrameWood": ["4b3020", 0.45, WOOD], "Gloss": ["ded8c8", 0.35, PLAIN], "Dial": ["efe8d2", 0.5, PLAIN],
	"BookRed": ["7c2a22", 0.7, PLAIN], "BookGreen": ["2c4a36", 0.7, PLAIN], "BookBlue": ["2b3f60", 0.7, PLAIN], "BookTan": ["9b7748", 0.75, PLAIN], "BookCream": ["cdbf9e", 0.8, PLAIN],
	"BookBlack": ["26241f", 0.65, PLAIN], "BookWine": ["4d1f2a", 0.7, PLAIN], "BookTeal": ["2e5558", 0.7, PLAIN], "Gilt": ["c39a4a", 0.35, METAL],
	"BoxRed": ["8c2b22", 0.6, PLAIN], "BoxBlue": ["2d4c7a", 0.6, PLAIN], "BoxCream": ["d8ca9f", 0.65, PLAIN], "Card": ["a98a62", 0.9, PLAIN], "PaperCream": ["e6dec6", 0.9, PLAIN],
	"TinGreen": ["35543f", 0.35, PLAIN], "TinRed": ["8a2f26", 0.35, PLAIN], "Tin": ["a9a9a4", 0.35, METAL], "Brass": ["c8973f", 0.28, METAL], "Copper": ["b0653f", 0.35, METAL], "Steel": ["a2a4a6", 0.35, METAL],
	"Zinc": ["8d9496", 0.5, METAL], "EnamelBlue": ["2c4a6e", 0.35, PLAIN], "EnamelBlack": ["1c1c1e", 0.35, PLAIN], "EnamelWhite": ["ece8dc", 0.25, PLAIN], "EnamelGreen": ["23503d", 0.28, PLAIN],
	"HandleRed": ["a2321f", 0.3, PLAIN], "HandleYellow": ["d1a03a", 0.3, PLAIN], "MatGreen": ["3b5a48", 0.85, PLAIN], "JarGlass": ["aebfbd", 0.1, PLAIN], "Tea": ["6e4220", 0.15, PLAIN], "Bulb": ["ffffff", 0.2, GLOWS],
	"Cloth": ["5b6b58", 0.95, CLOTH], "RugRed": ["7d2a24", 0.97, CLOTH], "RugCream": ["cbb98f", 0.97, CLOTH], "RugNavy": ["24304a", 0.97, CLOTH], "RugWine": ["561e24", 0.97, CLOTH], "Curtain": ["6d7f8c", 0.95, CLOTH], "CoatTan": ["7e6747", 0.95, CLOTH],
	"TrunkNavy": ["27344a", 0.6, PLAIN], "Leather": ["6b4023", 0.5, PLAIN], "SuitGreen": ["465545", 0.6, PLAIN], "Terracotta": ["a8593a", 0.9, PLAIN], "Sack": ["8d7a58", 0.95, CLOTH],
	"PosterNavy": ["1d2b48", 0.8, PLAIN], "PosterSky": ["bcd3d8", 0.8, PLAIN], "PosterSun": ["f0d987", 0.8, PLAIN], "PosterBlue": ["3f6f92", 0.8, PLAIN], "PosterGreen": ["6d8a4d", 0.8, PLAIN], "PosterSand": ["d9bd85", 0.8, PLAIN], "PosterCream": ["f0e6c8", 0.8, PLAIN], "PosterRed": ["a63d2a", 0.8, PLAIN],
}

var game
var kind := -1                           # which room stands there now
var size := Rect2()                      # the tables it was built for
var sides: Array = []                    # { "node", "stuff" (materials), "planes", "gone" }
var hands: Array = []                    # of the clock
var made := {}                           # the furniture, taken to pieces
var old_floor: MeshInstance3D
var x0 := 0.0
var x1 := 0.0
var z0 := 0.0
var z1 := 0.0
var wins: Array = []                     # [middle, half width, half height, across, up, panes, skylight, side]
var lamps: Array = []
var bake: Dictionary                     # the side that is being put together


func setup(g, was: MeshInstance3D) -> void:
	game = g
	old_floor = was


## Which room, by its place in NAMES. It is only built again when something has changed.
func fit(which: int) -> void:
	var tables: Rect2 = Rect2(game.land.rect(game.land.boards[0]))
	for b in game.land.boards:
		tables = tables.merge(game.land.rect(b))
	if which == kind and tables == size:
		return
	kind = which
	size = tables
	for c in get_children():
		c.queue_free()
	sides.clear()
	hands.clear()
	wins.clear()
	lamps.clear()
	old_floor.visible = kind == 0
	game.env.background_mode = Environment.BG_SKY if kind == 0 else Environment.BG_COLOR
	if kind == 0:
		return
	var hall := tables.size + Vector2.ONE * ROUND * 2.0      # it grows with the railway
	x0 = tables.get_center().x - hall.x / 2.0
	x1 = x0 + hall.x
	z0 = tables.get_center().y - hall.y / 2.0
	z1 = z0 + hall.y
	match kind:
		1: _attic()
		2: _shed()
		3: _spare_room()
	var at := PackedVector4Array()
	var u := PackedVector4Array()
	var v := PackedVector4Array()
	for w in wins.slice(0, MOST_WINDOWS):
		at.append(Vector4(w[0].x, w[0].y, w[0].z, w[1]))
		u.append(Vector4(w[3].x, w[3].y, w[3].z, w[2]))
		v.append(Vector4(w[4].x, w[4].y, w[4].z, w[5]))
	var hang := PackedVector4Array()
	for l in lamps.slice(0, 10):
		hang.append(Vector4(l.x, l.y, l.z, 1.0))
	var top: float = sides.map(func(s): return s.top).max()
	for s in sides:
		for m in s.stuff:
			if m.shader != ROOM:
				continue
			for k in [["windows", at.size()], ["win_at", at], ["win_u", u], ["win_v", v], ["lamps", hang], ["lamp_count", hang.size()], ["low", Vector3(x0, FLOOR, z0)], ["high", Vector3(x1, top, z1)], ["to_sun", game.sun.global_basis.z]]:
				m.set_shader_parameter(k[0], k[1])
	light()
	run(10.0)


## The time of day, and the weather.
func light() -> void:
	if kind <= 0:
		return
	var k := smoothstep(0.0, 1.0, game.evening)
	var dull: float = game.weather.cloud if game.weather else 0.0
	game.env.background_color = Color("1d1a17").lerp(Color("060608"), k)
	for s in sides:
		for m in s.stuff:
			m.set_shader_parameter("night", k)
			m.set_shader_parameter("dull", dull)


func run(delta: float) -> void:
	if kind <= 0:
		return
	var eye: Vector3 = game.cam.global_position
	for s in sides:
		var behind: bool = s.planes.any(func(p): return p.distance_to(eye) < s.room)
		var was: float = s.gone
		s.gone = move_toward(s.gone, 1.0 if behind else 0.0, delta * 2.6)
		if s.gone != was or delta > 1.0:
			s.node.visible = s.gone < 1.0
			for m in s.stuff:
				m.set_shader_parameter("gone", s.gone)
	if not hands.is_empty():
		var h: float = game.life.hour
		hands[0].rotation.z = -TAU * h / 12.0
		hands[1].rotation.z = -TAU * floorf(fmod(h, 1.0) * 60.0) / 60.0


# --- putting a side together -----------------------------------------------------

## A new wall, roof or floor. Each of the planes faces into the room; when the camera is behind any of them it goes.
func _begin(planes: Array, near := 12.0) -> void:
	bake = {"v": PackedVector3Array(), "n": PackedVector3Array(), "c": PackedColorArray(), "uv": PackedVector2Array(), "uv2": PackedVector2Array(), "i": PackedInt32Array(), "panes": [], "planes": planes, "near": near}


func _end() -> void:
	var n := Node3D.new()
	add_child(n)
	var stuff := []
	var m := ShaderMaterial.new()
	m.shader = ROOM
	for k in [["wood_a", "wood_albedo"], ["wood_n", "wood_normal"], ["brick_a", "brick_albedo"], ["brick_n", "brick_normal"]]:
		m.set_shader_parameter(k[0], game.surf.tex(k[1]))
	m.set_shader_parameter("noise_map", game.surf.noise)
	stuff.append(m)
	_show(n, bake, m)
	var top := FLOOR
	for p in bake.v:
		top = maxf(top, p.y)
	for up in [0.0, 1.0]:
		var some: Array = bake.panes.filter(func(p): return p[4] == up)
		if some.is_empty():
			continue
		var g := ShaderMaterial.new()
		g.shader = WINDOW
		g.set_shader_parameter("noise_map", game.surf.noise)
		g.set_shader_parameter("skylight", up)
		stuff.append(g)
		var was := bake
		bake = {"v": PackedVector3Array(), "n": PackedVector3Array(), "c": PackedColorArray(), "uv": PackedVector2Array(), "uv2": PackedVector2Array(), "i": PackedInt32Array()}
		for p in some:
			_quad(p[0], p[1], p[2], p[3], "Gloss")
		_show(n, bake, g)
		bake = was
	sides.append({"node": n, "stuff": stuff, "planes": bake.planes, "room": bake.near, "gone": 0.0, "top": top})


func _show(n: Node3D, b: Dictionary, m: Material) -> MeshInstance3D:
	var a := []
	a.resize(Mesh.ARRAY_MAX)
	a[Mesh.ARRAY_VERTEX] = b.v
	a[Mesh.ARRAY_NORMAL] = b.n
	a[Mesh.ARRAY_COLOR] = b.c
	a[Mesh.ARRAY_TEX_UV] = b.uv
	a[Mesh.ARRAY_TEX_UV2] = b.uv2
	a[Mesh.ARRAY_INDEX] = b.i
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
	var i := MeshInstance3D.new()
	i.mesh = mesh
	i.material_override = m
	i.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	n.add_child(i)
	return i


static func _row(what) -> Array:
	return what if what is Array else STUFF[what]


## Four corners, in order round it. The grain and the boards run along from a to b.
func _quad(a: Vector3, b: Vector3, c: Vector3, d: Vector3, what, from := Vector2.ZERO) -> void:
	var row := _row(what)
	var long := (b - a).normalized()
	var n := (b - a).cross(d - a).normalized()
	var up := n.cross(long)
	var k: int = bake.v.size()
	var col := Color(row[0], row[1])
	for p in [a, b, c, d]:
		bake.v.append(p)
		bake.n.append(n)
		bake.c.append(col)
		bake.uv.append(from + Vector2((p - a).dot(long), (p - a).dot(up)))
		bake.uv2.append(Vector2(row[3] if row.size() > 3 else 0.0, row[2]))
	bake.i.append_array(PackedInt32Array([k, k + 2, k + 1, k, k + 3, k + 2]))


## A beam or a board: its middle, its half sizes, and how it is turned. The grain runs the long way.
func _box(at: Vector3, half: Vector3, what, turn := Basis.IDENTITY) -> void:
	var s := Vector2(absf(at.x * 7.3 + at.z * 3.1 + at.y), absf(at.z * 5.7 + at.x))
	for k in 3:
		for side in [-1.0, 1.0]:
			var n := Vector3.ZERO
			n[k] = side
			var i := (k + 1) % 3
			var j := (k + 2) % 3
			if half[j] > half[i]:
				var t := i
				i = j
				j = t
			var u := Vector3.ZERO
			u[i] = half[i]
			var v := Vector3.ZERO
			v[j] = half[j]
			if u.cross(v).dot(n) < 0.0:
				v = -v
			var o: Vector3 = n * half[k]
			_quad(at + turn * (o - u - v), at + turn * (o + u - v), at + turn * (o + u + v), at + turn * (o - u + v), what, s)


## A beam from one place to another.
func _beam(a: Vector3, b: Vector3, wide: float, deep: float, what, up := Vector3.UP) -> void:
	var x := (b - a).normalized()
	var z := x.cross(up).normalized()
	_box((a + b) / 2.0, Vector3(a.distance_to(b) / 2.0, deep / 2.0, wide / 2.0), what, Basis(x, z.cross(x), z))


## Something that was modelled, with its back to the wall.
func _add(model: String, at: Vector3, turn := 0.0, scale_by := Vector3.ONE, swap := {}) -> void:
	if not made.has(model):
		var got := []
		var n: Node3D = load(game.MODELS + "room_" + model + ".glb").instantiate()
		for mi in n.find_children("*", "MeshInstance3D", true, false):
			for s in mi.mesh.get_surface_count():
				var a: Array = mi.mesh.surface_get_arrays(s)
				got.append([mi.mesh.surface_get_material(s).resource_name, a[Mesh.ARRAY_VERTEX], a[Mesh.ARRAY_NORMAL], a[Mesh.ARRAY_TEX_UV], a[Mesh.ARRAY_INDEX], mi.transform])
		n.free()
		made[model] = got
	var to := Transform3D(Basis(Vector3.UP, turn).scaled_local(scale_by), at)
	for g in made[model]:
		var row: Array = swap.get(g[0], STUFF.get(g[0], ["ff00ff", 0.5, PLAIN]))
		var x: Transform3D = to * g[5]
		var k: int = bake.v.size()
		bake.v.append_array(x * (g[1] as PackedVector3Array))
		bake.n.append_array(Transform3D(x.basis.orthonormalized(), Vector3.ZERO) * (g[2] as PackedVector3Array))
		bake.uv.append_array(g[3])
		var many: int = g[1].size()
		var c := PackedColorArray()
		c.resize(many)
		c.fill(Color(row[0], row[1]))
		bake.c.append_array(c)
		var w := PackedVector2Array()
		w.resize(many)
		w.fill(Vector2(0.0, row[2]))
		bake.uv2.append_array(w)
		var ix: PackedInt32Array = g[4].duplicate()
		for q in ix.size():
			ix[q] += k
		bake.i.append_array(ix)


## A flat piece of wall with holes in it for the windows. `o` is its corner at the bottom left, as seen from inside; the holes
## are [from the left, from the bottom, width, height]. With `upright`, the boards stand on end.
func _wall(o: Vector3, right: Vector3, up: Vector3, wide: float, tall: float, holes: Array, what, upright := false) -> void:
	var xs := [0.0, wide]
	var ys := [0.0, tall]
	for h in holes:
		xs.append_array([h[0], h[0] + h[2]])
		ys.append_array([h[1], h[1] + h[3]])
	xs.sort()
	ys.sort()
	for i in xs.size() - 1:
		for j in ys.size() - 1:
			if xs[i + 1] - xs[i] < 0.01 or ys[j + 1] - ys[j] < 0.01:
				continue
			var m := Vector2((xs[i] + xs[i + 1]) / 2.0, (ys[j] + ys[j + 1]) / 2.0)
			if holes.any(func(h): return m.x > h[0] and m.x < h[0] + h[2] and m.y > h[1] and m.y < h[1] + h[3]):
				continue
			var a: Vector3 = o + right * xs[i] + up * ys[j]
			var b: Vector3 = o + right * xs[i + 1] + up * ys[j]
			var c: Vector3 = o + right * xs[i + 1] + up * ys[j + 1]
			var d: Vector3 = o + right * xs[i] + up * ys[j + 1]
			if upright:
				_quad(b, c, d, a, what, Vector2(ys[j], wide - xs[i + 1]))
			else:
				_quad(a, b, c, d, what, Vector2(xs[i], ys[j]))


## A window in a wall: its frame, its glazing bars, its sill, and the view. `h` is the hole, as above.
func _window(o: Vector3, right: Vector3, up: Vector3, h: Array, panes: int, what, skylight := false, sill := 9.0) -> void:
	var n := right.cross(up)                     # into the room
	var mid: Vector3 = o + right * (h[0] + h[2] / 2.0) + up * (h[1] + h[3] / 2.0)
	var turn := Basis(right, up, n)
	var hw: float = h[2] / 2.0
	var hh: float = h[3] / 2.0
	var deep := 9.0                               # the wall is so thick
	for s in [-1.0, 1.0]:
		_box(mid + right * s * hw - n * deep / 2.0, Vector3(0.8, hh, deep / 2.0 + 0.2), what, turn)
		_box(mid + up * s * hh - n * deep / 2.0, Vector3(hw, 0.8, deep / 2.0 + 0.2), what, turn)
		_box(mid + right * s * (hw + 3.2) + n * 0.9, Vector3(3.4, hh + 6.6, 0.9), what, turn)
		_box(mid + up * s * (hh + 3.2) + n * 1.0, Vector3(hw + 6.6, 3.4, 1.0), what, turn)
		_box(mid + right * s * (hw - 2.2) - n * 6.0, Vector3(2.2, hh, 1.6), what, turn)
		_box(mid + up * s * (hh - 2.2) - n * 6.0, Vector3(hw, 2.2, 1.6), what, turn)
	_box(mid - n * 5.6, Vector3(hw, 1.9, 1.5), what, turn)                       # where the sashes meet
	for k in range(1, panes):
		_box(mid + right * (-hw + h[2] * k / panes) - n * 6.2, Vector3(0.9, hh, 1.1), what, turn)
	if not skylight:
		_box(mid - up * (hh + 1.2) + n * sill / 2.0, Vector3(hw + 9.0, 1.3, sill / 2.0 + 1.0), what, turn)
	var g := mid - n * 6.6
	bake.panes.append([g - right * hw - up * hh, g + right * hw - up * hh, g + right * hw + up * hh, g - right * hw + up * hh, 1.0 if skylight else 0.0])
	wins.append([g, hw - 4.0, hh - 4.0, right, up, panes, skylight])


func _clock(at: Vector3, turn: float, big := 1.0) -> void:
	_add("clock", at, turn, Vector3(big, big, 1.0))
	var n := Node3D.new()
	n.position = at
	n.rotation.y = turn
	n.scale = Vector3(big, big, 1.0)
	sides_clock = n
	for h in [[8.2, 0.75, 4.5], [13.2, 0.45, 4.8]]:
		var was := bake
		bake = {"v": PackedVector3Array(), "n": PackedVector3Array(), "c": PackedColorArray(), "uv": PackedVector2Array(), "uv2": PackedVector2Array(), "i": PackedInt32Array()}
		_box(Vector3(0, h[0] / 2.0 - 1.2, h[2]), Vector3(h[1], h[0] / 2.0 + 1.2, 0.12), "EnamelBlack")
		var i := _show(n, bake, null)
		hands.append(i)
		bake = was


var sides_clock: Node3D = null            # the hands, until the wall they are on is finished


## The hands go with the wall, and are made of what it is made of.
func _hang_clock() -> void:
	if sides_clock == null:
		return
	sides[-1].node.add_child(sides_clock)
	for h in hands:
		h.material_override = sides[-1].stuff[0]
	sides_clock = null


func _floor(what) -> void:
	_begin([Plane(Vector3.UP, FLOOR)], 1.0)
	_quad(Vector3(x0, FLOOR, z1), Vector3(x1, FLOOR, z1), Vector3(x1, FLOOR, z0), Vector3(x0, FLOOR, z0), what)


# --- the rooms -------------------------------------------------------------------

## Things stood along a wall: what, over and over, between the windows or wherever `xs` says.
func _along(o: Vector3, right: Vector3, n: Vector3, xs: Array, things: Array, swap := {}) -> void:
	var face := atan2(n.x, n.z)
	for k in xs.size():
		var what: String = things[k % things.size()]
		var at: Vector3 = o + right * xs[k]
		match what:
			"": pass
			"desk":
				_add("bench", at + n * 2.0, face, Vector3.ONE, swap)
				lamps.append(at + right * 34.0 + Vector3.UP * 127.0 + n * 32.0)      # the lamp on it is lit after dark
				_add("chair", at + right * 12.0 + n * 94.0, face + PI - 0.35, Vector3.ONE, swap)
			"shelves":
				for s in [-1.0, 1.0]:
					_add("bookcase", at + right * s * 58.0 + n * 2.0, face, Vector3.ONE, swap)
			"shelf":
				_add("bookcase", at + n * 2.0, face, Vector3.ONE, swap)
			"low":                                  # shelves that go under the slope
				_add("bookcase", at + n * 2.0, face, Vector3(1.5, 0.72, 1.0), swap)
			"armchair":
				_add("armchair", at + n * 20.0, face + 0.35, Vector3.ONE, swap)
			_:
				_add(what, at + n * 4.0, face, Vector3.ONE, swap)


## Things that hang over the tables, which are not there for a camera higher than `y`.
func _overhead(y: float) -> void:
	_begin([Plane(Vector3.DOWN, -y)], 0.0)


## Lamps in two rows over the tables, each on a flex from `top`. They are off: after dark the railway has lights of its own.
func _lamps(top: float, across: int, low_at: float, scaled := Vector3.ONE * 1.3, swap := {}) -> void:
	_overhead(low_at - 75.0)
	for k in maxi(2, mini(across, roundi((x1 - x0) / 420.0))):
		for s in [-1.0, 1.0]:
			var at := Vector3(lerpf(x0, x1, (k + 0.5) / maxi(2, mini(across, roundi((x1 - x0) / 420.0)))), 0, (z0 + z1) / 2.0 + s * (z1 - z0) * 0.2)
			_beam(Vector3(at.x, top, at.z), Vector3(at.x, low_at, at.z), 0.9, 0.9, "EnamelBlack", Vector3.RIGHT)
			_add("pendant", Vector3(at.x, low_at, at.z), 0.0, scaled, swap.merged({"Bulb": ["d8d4c8", 0.2, PLAIN]}))
	_end()


## Under the tiles of something the size of a barn: low walls of painted boards, the rafters showing, a gable of brick, and skylights.
func _attic() -> void:
	var knee := 62.0
	var mid := (z0 + z1) / 2.0
	var half := (z1 - z0) / 2.0
	var pitch := 0.62
	var ridge := knee + half * pitch
	var long := x1 - x0
	var board := ["a8875f", 0.72, WOOD, 20.0]
	var beam := ["6b5138", 0.7, WOOD]
	var white := ["d5cfc0", 0.7, WOOD, 18.0]
	var gloss := ["e2dccb", 0.4, PLAIN]
	_floor(["8a6e50", 0.55, WOOD, 17.0])
	_add("rug", Vector3((x0 + x1) / 2.0 - 60.0, FLOOR, z1 - 150.0), 0.03)
	_end()
	# the two slopes, with their rafters
	for s in [-1.0, 1.0]:
		var wall: float = z0 if s < 0.0 else z1
		var right := Vector3(-s, 0, 0)
		var o := Vector3(x0 if s < 0.0 else x1, knee, wall)
		var up := Vector3(0, ridge - knee, -s * half).normalized()
		var tall := Vector2(half, ridge - knee).length()
		var n := right.cross(up)
		_begin([Plane(n, o)], 15.0)
		var holes := []
		var many := clampi(roundi(long / 300.0), 2, 8)
		for k in many:
			holes.append([long * (k + 0.5) / many - 58.0, tall * 0.3, 116.0, 158.0])
		_wall(o, right, up, long, tall, holes, board)
		for h in holes:
			_window(o, right, up, h, 2, gloss, true)
		var x := 26.0
		while x < long:
			if not holes.any(func(h): return x > h[0] - 11.0 and x < h[0] + h[2] + 11.0):
				_beam(o + right * x + n * 5.5, o + right * x + up * tall + n * 5.5, 7.0, 11.0, beam, n)
			else:                                     # trimmed above and below the skylight
				for h in holes:
					if x > h[0] - 11.0 and x < h[0] + h[2] + 11.0:
						_beam(o + right * x + n * 5.5, o + right * x + up * (h[1] - 9.0) + n * 5.5, 7.0, 11.0, beam, n)
						_beam(o + right * x + up * (h[1] + h[3] + 9.0) + n * 5.5, o + right * x + up * tall + n * 5.5, 7.0, 11.0, beam, n)
			x += 52.0
		for h in holes:
			for y in [h[1] - 10.0, h[1] + h[3] + 10.0]:
				_beam(o + right * (h[0] - 24.0) + up * y + n * 5.5, o + right * (h[0] + h[2] + 24.0) + up * y + n * 5.5, 7.0, 11.0, beam, n)
		for f in [0.72]:                          # the purlins
			_beam(o + up * tall * f + n * 27.0, o + right * long + up * tall * f + n * 27.0, 20.0, 28.0, beam, n)
		if s < 0.0:                                   # and with the back of the roof, the ridge, the ties across, and the lamps
			_beam(Vector3(x0, ridge - 8.0, mid), Vector3(x1, ridge - 8.0, mid), 6.0, 24.0, beam)
			_end()
			_overhead(lerpf(knee, ridge, 0.66) - 90.0)
			var ties := maxi(3, roundi(long / 300.0))
			var y := lerpf(knee, ridge, 0.66)
			var out := (ridge - y) / pitch
			for k in ties:
				var at := lerpf(x0, x1, (k + 0.5) / ties)
				_beam(Vector3(at, y, mid - out), Vector3(at, y, mid + out), 9.0, 18.0, beam)
				_beam(Vector3(at, y + 9.0, mid), Vector3(at, ridge - 18.0, mid), 9.0, 11.0, beam, Vector3.RIGHT)
		_end()
		if s < 0.0:
			_lamps(lerpf(knee, ridge, 0.62), 5, 215.0)
	# the low walls
	for s in [-1.0, 1.0]:
		var wall: float = z0 if s < 0.0 else z1
		var o := Vector3(x0 if s < 0.0 else x1, FLOOR, wall)
		var right := Vector3(-s, 0, 0)
		var n := Vector3(0, 0, -s)
		_begin([Plane(n, Vector3(0, 0, wall))], 14.0)
		_wall(o, right, Vector3.UP, long, knee - FLOOR, [], white)
		_box(Vector3((x0 + x1) / 2.0, FLOOR + 9.0, wall - s * 1.2), Vector3(long / 2.0, 9.0, 1.2), gloss)
		_box(Vector3((x0 + x1) / 2.0, knee - 5.0, wall - s * 5.0), Vector3(long / 2.0, 6.0, 5.0), beam)
		var xs := range(maxi(3, roundi(long / 255.0))).map(func(k): return long * (k + 0.5) / maxi(3, roundi(long / 255.0)))
		_along(o, right, n, xs, ["boxes", "low", "desk", "low", "boxes"] if s < 0.0 else ["armchair", "low", "boxes", "desk"])
		_end()
	# the gables: one of brick with a great window in it, one boarded with the door
	for s in [-1.0, 1.0]:
		var wall: float = x0 if s < 0.0 else x1
		var right := Vector3(0, 0, s)
		var n := Vector3(-s, 0, 0)
		var o := Vector3(wall, FLOOR, z1 if s < 0.0 else z0)
		var what = ["c2a796", 0.92, BRICK] if s > 0.0 else board
		_begin([Plane(n, Vector3(wall, 0, 0))], 14.0)
		var base := o + Vector3.UP * (knee - FLOOR)
		_wall(o, right, Vector3.UP, 2.0 * half, knee - FLOOR, [], what)
		var steps := 24                                # the triangle above, in strips
		var tall := ridge - knee
		for i in steps:
			var y := tall * i / steps
			var y2 := tall * (i + 1) / steps
			var a := y / pitch
			var b := y2 / pitch
			_quad(base + right * a + Vector3.UP * y, base + right * (2.0 * half - a) + Vector3.UP * y, base + right * (2.0 * half - b) + Vector3.UP * y2, base + right * b + Vector3.UP * y2, what, Vector2(a, knee - FLOOR + y))
		if s > 0.0:                                    # three together, in front of the brick, with a deep frame
			for k in 3:
				_window(o + n * 9.4, right, Vector3.UP, [half - 186.0 + k * 128.0, 128.0, 116.0, 178.0 if k == 1 else 146.0], 2, gloss)
			for z in [-262.0, 262.0]:
				_add("picture1" if z < 0.0 else "picture0", o + right * (half + z) + Vector3.UP * 176.0 + n * 2.0, atan2(n.x, n.z), Vector3(1.2, 1.2, 1.0))
			_clock(o + right * half + Vector3.UP * 348.0 + n * 2.0, atan2(n.x, n.z), 1.3)
		else:
			_add("door", o + right * half + n * 2.0, atan2(n.x, n.z), Vector3.ONE, {"Gloss": gloss})
			_add("picture0", o + right * (half + 112.0) + Vector3.UP * 156.0 + n * 2.0, atan2(n.x, n.z), Vector3.ONE)
			_add("picture1", o + right * (half - 112.0) + Vector3.UP * 156.0 + n * 2.0, atan2(n.x, n.z), Vector3.ONE)
		_along(o, right, n, [half - 690.0, half - 500.0, half - 285.0, half + 285.0, half + 500.0, half + 690.0].filter(func(x): return x > 130.0 and x < 2.0 * half - 130.0), ["shelves", "desk", "boxes", "shelves", "desk", "armchair"])
		_end()
		_hang_clock()


## Built of matchboard on a frame, with a long row of windows down each side, and garden things by the door.
func _shed() -> void:
	var eaves := 142.0
	var mid := (z0 + z1) / 2.0
	var half := (z1 - z0) / 2.0
	var ridge := eaves + half * 0.3
	var long := x1 - x0
	var board := ["c8a273", 0.6, WOOD, 15.0]
	var frame := ["b08a60", 0.66, WOOD]
	var white := ["dfe0d6", 0.45, PLAIN]
	_floor(["97866e", 0.75, WOOD, 18.0])
	_end()
	for s in [-1.0, 1.0]:                            # the roof
		var wall: float = z0 if s < 0.0 else z1
		var right := Vector3(-s, 0, 0)
		var o := Vector3(x0 if s < 0.0 else x1, eaves, wall)
		var up := Vector3(0, ridge - eaves, -s * half).normalized()
		var tall := Vector2(half, ridge - eaves).length()
		var n := right.cross(up)
		_begin([Plane(n, o)], 7.0)
		_wall(o, right, up, long, tall, [], ["bd9364", 0.66, WOOD, 18.0])
		for f in [0.3, 0.64]:
			_beam(o + up * tall * f + n * 5.0, o + right * long + up * tall * f + n * 5.0, 7.0, 10.0, frame, n)
		if s < 0.0:
			_beam(Vector3(x0, ridge - 8.0, mid), Vector3(x1, ridge - 8.0, mid), 5.0, 16.0, frame)
			_end()
			_overhead(eaves - 30.0)
			var trusses := maxi(3, roundi(long / 260.0))
			for k in trusses:
				var at := lerpf(x0, x1, (k + 0.5) / trusses)
				_beam(Vector3(at, eaves + 3.0, z0), Vector3(at, eaves + 3.0, z1), 7.0, 14.0, frame)
				_beam(Vector3(at, eaves + 8.0, mid), Vector3(at, ridge - 10.0, mid), 7.0, 9.0, frame, Vector3.RIGHT)
				for q in [-1.0, 1.0]:
					_beam(Vector3(at, eaves + 8.0, mid + q * 12.0), Vector3(at, lerpf(eaves, ridge, 0.5) - 6.0, mid + q * half * 0.5), 7.0, 9.0, frame, Vector3.RIGHT)
					_beam(Vector3(at, eaves + 8.0, mid + q * half * 0.5), Vector3(at, lerpf(eaves, ridge, 0.5) - 6.0, mid + q * half * 0.5), 7.0, 8.0, frame, Vector3.RIGHT)
		_end()
		if s < 0.0:
			_lamps(eaves + 40.0, 5, 175.0)
	for s in [-1.0, 1.0]:                            # the long sides, and their windows
		var wall: float = z0 if s < 0.0 else z1
		var right := Vector3(-s, 0, 0)
		var o := Vector3(x0 if s < 0.0 else x1, FLOOR, wall)
		var n := Vector3(0, 0, -s)
		_begin([Plane(n, Vector3(0, 0, wall))], 14.0)
		var holes := []
		var many := clampi(roundi(long / 215.0), 2, 8)
		for k in many:
			holes.append([long * (k + 0.5) / many - 76.0, 114.0, 152.0, 98.0])
		_wall(o, right, Vector3.UP, long, eaves - FLOOR, holes, board)
		for h in holes:
			_window(o, right, Vector3.UP, h, 4, white)
		for k in many * 2 + 1:                        # posts beside the windows and between
			if k % 2 == 0:
				_box(o + right * clampf(long * k / many / 2.0, 3.5, long - 3.5) + Vector3.UP * (eaves - FLOOR) / 2.0 + n * 3.5, Vector3(3.5, (eaves - FLOOR) / 2.0, 3.5), frame)
		_box(Vector3((x0 + x1) / 2.0, FLOOR + 101.0, wall + n.z * 3.5), Vector3(long / 2.0, 3.0, 3.5), frame)
		_box(Vector3((x0 + x1) / 2.0, eaves - 5.0, wall + n.z * 3.5), Vector3(long / 2.0, 5.0, 3.5), frame)
		var xs := range(many).map(func(k): return long * (k + 0.5) / many)
		_along(o + n * 8.0, right, n, xs, ["boxes", "armchair", "", "low"] if s > 0.0 else ["low", "", "boxes", "", "armchair", "boxes"], {"Cloth": ["7b6a4c", 0.95, CLOTH]})
		_end()
	for s in [-1.0, 1.0]:                            # the ends
		var wall: float = x0 if s < 0.0 else x1
		var right := Vector3(0, 0, s)
		var n := Vector3(-s, 0, 0)
		var face := atan2(n.x, n.z)
		var o := Vector3(wall, FLOOR, z1 if s < 0.0 else z0)
		_begin([Plane(n, Vector3(wall, 0, 0))], 14.0)
		var hole := [[half + 130.0, 114.0, 152.0, 98.0], [half - 282.0, 114.0, 152.0, 98.0]] if s > 0.0 else []
		_wall(o, right, Vector3.UP, 2.0 * half, eaves - FLOOR, hole, board)
		var base := o + Vector3.UP * (eaves - FLOOR)
		_quad(base, base + right * 2.0 * half, base + right * half + Vector3.UP * (ridge - eaves), base + right * half + Vector3.UP * (ridge - eaves), board, Vector2(0, eaves - FLOOR))
		for h in hole:
			_window(o, right, Vector3.UP, h, 4, white)
		for k in 9:
			var at := lerpf(3.5, 2.0 * half - 3.5, k / 8.0)
			if s < 0.0 and k == 4 or hole.any(func(h): return at > h[0] - 12.0 and at < h[0] + h[2] + 12.0):
				continue
			_box(o + right * at + Vector3.UP * (eaves - FLOOR) / 2.0 + n * 3.5, Vector3(3.5, (eaves - FLOOR) / 2.0, 3.5), frame)
		_box(Vector3(wall - s * 3.5, eaves + 2.0, mid), Vector3(3.5, 5.0, half), frame)
		var swap := {"PineDark": frame}
		if s < 0.0:
			_add("shed_door", o + right * half + n, face)
			_add("garden", o + right * (half - 190.0) + n * 7.0, face)
			_clock(o + right * half + Vector3.UP * 232.0 + n * 2.0, face)
			_along(o + n * 7.0, right, n, [half - 380.0, half + 170.0, half + 390.0].filter(func(x): return x > 60.0 and x < 2.0 * half - 110.0), ["desk", "desk", "shelves"], swap)
		else:
			_add("picture0", o + right * (half - 64.0) + Vector3.UP * 168.0 + n * 2.0, face, Vector3.ONE)
			_add("picture1", o + right * (half + 64.0) + Vector3.UP * 168.0 + n * 2.0, face, Vector3.ONE)
			_along(o + n * 7.0, right, n, [half - 400.0, half, half + 400.0].filter(func(x): return x > 110.0 and x < 2.0 * half - 110.0), ["shelves", "desk", "shelves"], swap)
		_end()
		_hang_clock()


## Painted, with tall sash windows, curtains and a radiator to each: whatever was kept in here before has been cleared out.
func _spare_room() -> void:
	var top := 206.0
	var mid := (z0 + z1) / 2.0
	var tone := ["a3b3ae", 0.88, PLAIN]
	var above := ["e4dfd0", 0.9, PLAIN]
	var gloss := ["ece7d9", 0.35, PLAIN]
	_floor(["936f4e", 0.38, WOOD, 10.0])
	_add("rug", Vector3((x0 + x1) / 2.0 + 60.0, FLOOR, z1 - 150.0), -0.03)
	_end()
	_begin([Plane(Vector3.DOWN, -top)], 24.0)
	_quad(Vector3(x0, top, z0), Vector3(x1, top, z0), Vector3(x1, top, z1), Vector3(x0, top, z1), above)
	for k in range(1, 5):                            # plaster ribs across it, and two along
		_box(Vector3(lerpf(x0, x1, k / 5.0), top - 7.0, mid), Vector3(9.0, 7.0, (z1 - z0) / 2.0), above)
	for k in range(1, 3):
		_box(Vector3((x0 + x1) / 2.0, top - 6.0, lerpf(z0, z1, k / 3.0)), Vector3((x1 - x0) / 2.0, 6.0, 8.0), above)
	_end()
	_lamps(top, 5, 190.0, Vector3(1.6, 1.0, 1.6), {"EnamelGreen": ["d9c9a0", 0.9, CLOTH]})
	for side in 4:
		var n: Vector3 = [Vector3.BACK, Vector3.FORWARD, Vector3.RIGHT, Vector3.LEFT][side]
		var right := Vector3.UP.cross(n)
		var o := Vector3(x0 if n.x > 0.0 or n.z > 0.0 else x1, FLOOR, z0 if n.z > 0.0 or n.x < 0.0 else z1)
		if n.x > 0.0:
			o.z = z1
		var wide: float = x1 - x0 if side < 2 else z1 - z0
		_begin([Plane(n, o)], 14.0)
		var holes := []
		var glazed: int = [clampi(roundi(wide / 330.0), 2, 7), clampi(roundi(wide / 330.0), 2, 7), 0, 2][side]
		for k in glazed:
			holes.append([wide * (k + 0.5) / glazed - 62.0, 82.0, 124.0, 168.0])
		var rail := 264.0                            # the picture rail; above it the wall is as pale as the ceiling
		_wall(o, right, Vector3.UP, wide, rail, holes, tone)
		_wall(o + Vector3.UP * rail, right, Vector3.UP, wide, top - FLOOR - rail, [], above)
		var turn := Basis(right, Vector3.UP, n)
		var middle := o + right * wide / 2.0
		_box(middle + Vector3.UP * 9.0 + n * 1.4, Vector3(wide / 2.0, 9.0, 1.4), gloss, turn)
		_box(middle + Vector3.UP * 19.0 + n * 1.0, Vector3(wide / 2.0, 1.6, 1.0), gloss, turn)
		_box(middle + Vector3.UP * rail + n * 1.8, Vector3(wide / 2.0, 2.6, 1.8), gloss, turn)
		_box(middle + Vector3.UP * (top - FLOOR - 5.0) + n * 5.0, Vector3(wide / 2.0, 7.0, 2.6), above, turn * Basis(Vector3.RIGHT, 0.785))        # the cornice
		var face := atan2(n.x, n.z)
		for h in holes:
			_window(o, right, Vector3.UP, h, 2, gloss)
			var under: Vector3 = o + right * (h[0] + h[2] / 2.0) + n * 2.0
			_add("curtains", under + Vector3.UP * 14.0, face, Vector3(1.2, 1.19, 1.1))
			_add("radiator", under, face, Vector3.ONE)
		var between := range(1, glazed).map(func(k): return wide * k / glazed)
		match side:
			0:
				_along(o, right, n, between, ["shelf", "shelf", "shelf"])
			1:
				_along(o, right, n, between, ["armchair", "shelf"])
			2:
				_add("door", middle + n * 2.0, face, Vector3.ONE, {"Gloss": gloss})
				for k in [-1.0, 1.0]:
					_add("picture1" if k < 0.0 else "picture0", middle + right * k * 116.0 + Vector3.UP * 156.0 + n * 2.0, face, Vector3.ONE)
				_clock(middle + Vector3.UP * 236.0 + n * 2.0, face)
				_along(o, right, n, [-400.0, -215.0, 260.0, 420.0].map(func(x): return wide / 2.0 + x).filter(func(x): return x > 50.0 and x < wide - 50.0), ["armchair", "shelves", "desk", "armchair"], {"PineWorn": ["a9794c", 0.6, WOOD]})
			3:
				_along(o, right, n, between, ["shelves"])
		_end()
		_hang_clock()
