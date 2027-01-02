extends Node3D
## Downtown's streets, and all that moves in them: the subway under the avenue, two trains on the elevated line, the streetcars, cars that keep
## clear of each other, and the people on the pavements and the platforms. None of it needs the crews: each line is a ring of its own.

const Downtown = preload("res://scripts/downtown.gd")
const Narrow = preload("res://scripts/narrow.gd")
const Trackwork = preload("res://scripts/trackwork.gd")
const Gait = preload("res://scripts/gait.gd")
const Bridges = preload("res://scripts/bridges.gd")
const HALF := 0.82
const RAIL := [Vector2(-0.05, 0.1), Vector2(-0.04, 0.22), Vector2(0.04, 0.22), Vector2(0.05, 0.1)]
const FRONT := 310.9                      # the subway's two tracks
const REAR := 299.7
const PLATFORM := Rect2(414.0, 301.4, 147.0, 7.8)
const SILL := Downtown.BED + 1.4          # the top of the platform
const STAIRS := [448.6, 521.4]            # where the stairs come down to it
const DECK_LOOKS := ["figure1", "figure2", "figure0", "pupil0", "pupil1"]
const WALKERS := [20, 22, 10, 6, 6]
const WAITING := [8, 9, 4, 0, 0]


## A train on a ring of track, one of several, that stops where it is told and will not come too near the one before it.
class Line extends Narrow:
	var long_train := 0.0
	var ahead = null                     # the one in front
	var rest := 0.0
	var doors: Array = []                 # [part, which side, which way it slides, where it was]
	var open := 0.0
	var side := 0                         # which side's doors: 1 is the left
	var here := -1                        # the stop it is standing at
	var held := 0.0

	func fit(g, path: PackedVector2Array, y: float, model: String, n: int, gap: float, axle: float, r: float) -> void:
		game = g
		pts = path
		level = y
		apart = [axle, axle]
		wheel = [r, r]
		ups.resize(pts.size())
		ups.fill(y)
		for i in pts.size():
			if i:
				long += pts[i].distance_to(pts[i - 1])
			from.append(long)
		for k in n:
			var c: Node3D = g._put(model, Vector3.ZERO, 0.0, self)
			if k == 0:
				engine = c
				axles = c.find_children("Axle*", "MeshInstance3D", true, false)
			else:
				wagons.append({"node": c, "back": k * gap, "axles": c.find_children("Axle*", "MeshInstance3D", true, false)})
			_find_trucks(c, k * gap)
			for d in c.find_children("Doors*", "MeshInstance3D", true, false):
				doors.append([d, 1 if "DoorsL" in d.name else -1, 1.0 if d.name.ends_with("B") else -1.0, d.position.x])
		long_train = (n - 1) * gap + axle * 2.0 + 5.0

	func cars() -> Array:
		return [engine] + wagons.map(func(w): return w.node)

	func run(delta: float) -> void:
		if here >= 0:                         # at a stop
			held += delta
			var wide := clampf(minf(held - 0.6, rest - 1.6 - held) / 0.8, 0.0, 1.0)
			if wide != open:
				open = wide
				for d in doors:
					if d[1] == side:
						d[0].position.x = d[3] + d[2] * 0.52 * open
			if held > rest and _clear():
				here = -1
				go_on()
			return
		if marks.is_empty():
			return
		var gap := fposmod(marks[next][0] - at, long)
		var room := gap
		if ahead and ahead != self:
			room = minf(room, maxf(fposmod(ahead.at - ahead.long_train - at, long) - 6.0, 0.0))
		speed = minf(minf(speed + PICK * delta, top_speed), sqrt(2.0 * PICK * room) + (0.06 if room > 0.03 else 0.0))
		var d := minf(speed * delta, room)
		at = fposmod(at + d, long)
		run_far += d
		_place()
		for x in axles:
			x.rotation.z = -run_far / wheel[0]
		for w in wagons:
			for x in w.axles:
				x.rotation.z = -run_far / wheel[0]
		if gap - d < 0.03:
			speed = 0.0
			here = next
			held = 0.0
			reached.call(self, marks[next])

	func _clear() -> bool:
		if ahead == null or ahead == self:
			return true
		return fposmod(ahead.at - ahead.long_train - at, long) > 14.0


var game
var root: Node3D = null
var look := 0.0
var subway: Array = []
var el: Array = []
var trams: Array = []
var cars: Array = []                      # { node, pts, from, long, at, speed, top, size, loop }
var lanes: Array = []                     # [points, how far along each is, whether it is a ring]
var folk: Array = []
var draw: Array = []
var walks: Array = []                     # the ways people go on the pavements
var joint := 0.0
var lamps: Array = []                     # over the platform
var boarded := 0                          # for the checks


func setup(g) -> void:
	game = g


func reset() -> void:
	if root:
		root.queue_free()
	root = null
	look = 0.0
	subway = []
	el = []
	trams = []
	cars = []
	lanes = []
	folk = []
	draw = []
	walks = []
	lamps = []


func open() -> bool:
	return Downtown.PLACE in game.land.boards


func run(delta: float) -> void:
	look -= delta
	if look < 0.0:
		look = 1.0
		if open() and root == null and not game.land.hush:
			_build()
		elif not open() and root:
			reset()
	if root == null:
		return
	for q in subway + el + trams:
		q.run(delta)
	for l in lamps:
		l.light_energy = lerpf(3.0, 16.0, game.evening)
	_rattle(delta)
	_drive(delta)
	_people(delta)


# --- streets ----------------------------------------------------------------------

func _build() -> void:
	root = Node3D.new()
	add_child(root)
	_pave()
	_cut()
	_elevate()
	_rails()
	_traffic()
	_gather()


func _mesh(mesh: Mesh, paint: String, shadow := true) -> MeshInstance3D:
	var m := MeshInstance3D.new()
	m.mesh = mesh
	m.material_override = game.surf.get_material(paint)
	if not shadow:
		m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(m)
	return m


func _box(a: Vector3, b: Vector3, paint: String) -> void:
	var t := SurfaceTool.new()                 # measured in centimetres, so that no texture is stretched
	t.begin(Mesh.PRIMITIVE_TRIANGLES)
	var low := a.min(b)
	var size := (b - a).abs()
	for f in [[Vector3.RIGHT, Vector3.BACK, Vector3.UP], [Vector3.LEFT, Vector3.BACK, Vector3.UP], [Vector3.UP, Vector3.RIGHT, Vector3.BACK], [Vector3.DOWN, Vector3.RIGHT, Vector3.BACK], [Vector3.BACK, Vector3.RIGHT, Vector3.UP], [Vector3.FORWARD, Vector3.RIGHT, Vector3.UP]]:
		var n: Vector3 = f[0]
		var from: Vector3 = low + size * n.max(Vector3.ZERO)
		var u: Vector3 = f[1] * size
		var v: Vector3 = f[2] * size
		var q := [from, from + u, from + u + v, from + v]
		if f[1].cross(f[2]).dot(n) > 0.0:
			q.reverse()
		for k in [0, 1, 2, 0, 2, 3]:
			t.set_normal(n)
			t.set_uv(Vector2(q[k].dot(f[1]), q[k].dot(f[2])))
			t.add_vertex(q[k])
	_mesh(t.commit(), paint)


## A layer of the street, with the wells left open where the steps go down.
func _holed(x0: float, x1: float, z0: float, z1: float, y0: float, y1: float, paint: String) -> void:
	_box(Vector3(x0, y0, z0), Vector3(x1, y1, Downtown.WELL.x), paint)
	_box(Vector3(x0, y0, Downtown.WELL.y), Vector3(x1, y1, z1), paint)
	var x := x0
	for w in Downtown.WELLS + [x1 + 2.5]:
		_box(Vector3(x, y0, Downtown.WELL.x), Vector3(w - 2.5, y1, Downtown.WELL.y), paint)
		x = w + 2.5


## A flat piece of any outline, with edges so deep.
func _plate(outline: PackedVector2Array, y: float, deep: float, paint: String) -> void:
	var t := SurfaceTool.new()
	t.begin(Mesh.PRIMITIVE_TRIANGLES)
	var tri := Geometry2D.triangulate_polygon(outline)
	for k in range(0, tri.size(), 3):
		var q := [outline[tri[k]], outline[tri[k + 1]], outline[tri[k + 2]]]
		if (q[1] - q[0]).cross(q[2] - q[0]) < 0.0:
			q.reverse()
		for p in q:
			t.set_normal(Vector3.UP)
			t.set_uv(p)
			t.add_vertex(Vector3(p.x, y, p.y))
	var turn := Geometry2D.is_polygon_clockwise(outline)
	for i in outline.size():
		var a := outline[i]
		var b := outline[(i + 1) % outline.size()]
		if turn:
			var c := a
			a = b
			b = c
		var out := (b - a).normalized().orthogonal()
		for p in [[a, y], [b, y], [b, y - deep], [a, y], [b, y - deep], [a, y - deep]]:
			t.set_normal(Vector3(out.x, 0, out.y))
			t.set_uv(Vector2(p[0].x + p[0].y, p[1]))
			t.add_vertex(Vector3(p[0].x, p[1], p[0].y))
	_mesh(t.commit(), paint)


func _line(t: SurfaceTool, pts: PackedVector2Array, wide: float, y: float, dash := 0.0, gap := 0.0) -> void:
	var gone := 0.0
	for i in pts.size() - 1:
		var a := pts[i]
		var l := a.distance_to(pts[i + 1])
		if l < 0.001:
			continue
		var on := (pts[i + 1] - a) / l
		var s := on.orthogonal() * wide / 2.0
		var at := 0.0
		while at < l - 0.001:
			var end := l
			var show := true
			if dash > 0.0:
				var f := fposmod(gone + at, dash + gap)
				show = f < dash
				end = minf(l, at + maxf((dash if show else dash + gap) - f, 0.01))
			if show:
				var q := [a + on * at + s, a + on * end + s, a + on * end - s, a + on * at - s]
				for k in [0, 1, 2, 0, 2, 3]:
					t.set_normal(Vector3.UP)
					t.add_vertex(Vector3(q[k].x, y, q[k].y))
			at = end
		gone += l


func _pave() -> void:
	var a := Downtown.AREA
	_plate(PackedVector2Array([Vector2(a.position.x, 284.0), Vector2(a.end.x, 284.0), Vector2(a.end.x, Downtown.PIT.position.y), Vector2(a.position.x, Downtown.PIT.position.y)]), 0.0, 0.5, "Asphalt")
	var block := Downtown.ring(7.4)
	_plate(block.slice(0, block.size() - 1), 0.0, 0.5, "Asphalt")
	for x in Downtown.CROSS:
		_plate(PackedVector2Array([Vector2(x - 5.0, 266.0), Vector2(x + 5.0, 266.0), Vector2(x + 5.0, 285.0), Vector2(x - 5.0, 285.0)]), -0.004, 0.5, "Asphalt")
	for x in [[a.position.x, Downtown.PIT.position.x], [Downtown.PIT.end.x, a.end.x]]:
		_plate(PackedVector2Array([Vector2(x[0], Downtown.PIT.position.y), Vector2(x[1], Downtown.PIT.position.y), Vector2(x[1], a.end.y), Vector2(x[0], a.end.y)]), 0.0, 0.5, "Asphalt")
	# pavements, on both sides of the ring and along the avenue
	var mid: float = (Downtown.SIDES[0] + Downtown.SIDES[1]) / 2.0
	var k := Downtown.KERB
	var inner := Downtown.ring(-7.0)
	_plate(inner.slice(0, inner.size() - 1), k, k, "Concrete")
	var out := Downtown.BEND + 7.0
	var far := Downtown.BEND + Downtown.WALK
	var arc := func(e: int, from: float, to: float, r: float) -> PackedVector2Array:
		var q := PackedVector2Array()
		for i in 21:
			q.append(Vector2(Downtown.ENDS[e], mid) + Vector2.from_angle(lerpf(from, to, i / 20.0)) * r)
		return q
	var up := asin((mid - Downtown.NORTH) / far)           # where the pavement round the curve meets the others
	var down := asin((Downtown.SOUTH - mid) / far)
	var north := PackedVector2Array([a.position, Vector2(a.end.x, a.position.y), Vector2(a.end.x, Downtown.NORTH)])
	north.append_array(arc.call(1, -up, 0.0, far))
	north.append_array(arc.call(1, 0.0, -PI / 2.0, out))
	north.append_array(arc.call(0, -PI / 2.0, -PI, out))
	north.append_array(arc.call(0, -PI, -PI + up, far))
	north.append(Vector2(a.position.x, Downtown.NORTH))
	_plate(north, k, k, "Concrete")
	var top: float = Downtown.AVENUE.x
	var west: PackedVector2Array = arc.call(0, PI, PI / 2.0, out)
	west.append_array([Vector2(Downtown.CROSS[0] - 4.6, mid + out), Vector2(Downtown.CROSS[0] - 4.6, top), Vector2(a.position.x, top), Vector2(a.position.x, Downtown.SOUTH)])
	west.append_array(arc.call(0, PI - down, PI, far))
	_plate(west, k, k, "Concrete")
	var east: PackedVector2Array = arc.call(1, 0.0, PI / 2.0, out)
	east.append_array([Vector2(Downtown.CROSS[1] + 4.6, mid + out), Vector2(Downtown.CROSS[1] + 4.6, top), Vector2(a.end.x, top), Vector2(a.end.x, Downtown.SOUTH)])
	east.append_array(arc.call(1, down, 0.0, far))
	_plate(east, k, k, "Concrete")
	_plate(PackedVector2Array([Vector2(Downtown.CROSS[0] + 4.6, mid + out), Vector2(Downtown.CROSS[1] - 4.6, mid + out), Vector2(Downtown.CROSS[1] - 4.6, top), Vector2(Downtown.CROSS[0] + 4.6, top)]), k, k, "Concrete")
	_holed(a.position.x, a.end.x, Downtown.AVENUE.y, a.end.y, -0.35, k, "Concrete")
	# paint
	var white := SurfaceTool.new()
	white.begin(Mesh.PRIMITIVE_TRIANGLES)
	var z := 296.3
	_line(white, PackedVector2Array([Vector2(a.position.x, z), Vector2(a.end.x, z)]), 0.14, 0.02, 2.4, 2.4)
	_line(white, Downtown.ring(0.0), 0.14, 0.02, 2.4, 2.4)
	for x in Downtown.CROSS:                 # where people cross
		for i in 9:
			_line(white, PackedVector2Array([Vector2(x - 4.0 + i, 284.2), Vector2(x - 4.0 + i, 286.6)]), 0.45, 0.02)
			_line(white, PackedVector2Array([Vector2(x - 4.0 + i, 268.6), Vector2(x - 4.0 + i, 271.0)]), 0.45, 0.02)
		for s in [-6.6, 6.6]:
			for i in 13:
				_line(white, PackedVector2Array([Vector2(x + s - 1.2, 287.8 + i), Vector2(x + s + 1.2, 287.8 + i)]), 0.45, 0.02)
	_mesh(white.commit(), "White", false)
	var joints := SurfaceTool.new()
	joints.begin(Mesh.PRIMITIVE_TRIANGLES)
	for x in range(int(a.position.x) + 2, int(a.end.x), 3):
		for q in [[284.6, 287.0], [300.7, 304.0], [211.0, 214.9]]:
			if q[0] < 280.0 and (x < 412 or x > 563) or q[1] == 287.0 and Downtown.CROSS.any(func(c): return absf(x - c) < 4.7):
				continue
			_line(joints, PackedVector2Array([Vector2(x, q[0]), Vector2(x, q[1])]), 0.05, k + 0.012)
	_mesh(joints.commit(), "Groove", false)


## The front of the table: the street in section, and what is under it.
func _cut() -> void:
	var p := Downtown.PIT
	var x0 := p.position.x
	var x1 := p.end.x
	# the street over the back of it, in layers
	_box(Vector3(x0, -0.35, p.position.y), Vector3(x1, 0.0, Downtown.AVENUE.y), "Asphalt")
	_holed(x0, x1, p.position.y, Downtown.EDGE - 0.06, -2.5, -0.35, "Earth")
	_holed(x0, x1, p.position.y, Downtown.EDGE, -3.7, -2.5, "Concrete")
	for x in range(int(x0) + 6, int(x1), 16):        # pipes in the ground
		_box(Vector3(x, -1.9, Downtown.EDGE - 0.1), Vector3(x + 0.9, -1.0, Downtown.EDGE + 0.05), "Terracotta" if x % 32 < 16 else "Iron")
	# the floor, the walls at the ends with a hole for each track, and the dark beyond
	_box(Vector3(x0 - 26.0, Downtown.BED - 0.6, 293.0), Vector3(x1 + 26.0, Downtown.BED, 316.6), "Concrete")
	for s in [-1.0, 1.0]:
		var a: float = x0 if s < 0.0 else x1
		for q in [[p.position.y - 0.4, 297.7, Downtown.BED, 0.05], [301.5, 309.0, Downtown.BED, 0.05], [312.8, 316.7, Downtown.BED, 0.05], [297.7, 301.5, -6.3, -3.7], [309.0, 312.8, -6.3, 0.05]]:
			_box(Vector3(a - 0.3, q[2], q[0]), Vector3(a + 0.5, q[3], q[1]), "Concrete")
		var b: float = a + s * 30.0
		for q in [[Vector3(a, -6.2, 293.0), Vector3(b, -6.0, 316.5)], [Vector3(a, Downtown.BED, 293.0), Vector3(b, -6.0, 293.2)], [Vector3(a, Downtown.BED, 316.4), Vector3(b, -6.0, 316.6)], [Vector3(b, Downtown.BED, 293.0), Vector3(b + 0.2, -6.0, 316.6)], [Vector3(a + s * 0.5, Downtown.BED, 303.6), Vector3(a + s * 18.0, -6.0, 307.0)]]:
			_box(q[0], q[1], "Groove")
	_box(Vector3(PLATFORM.position.x, Downtown.BED, PLATFORM.position.y), Vector3(PLATFORM.end.x, SILL, PLATFORM.end.y), "Concrete")
	for z in [PLATFORM.position.y, PLATFORM.end.y - 0.3]:          # along both edges
		_box(Vector3(PLATFORM.position.x, SILL, z), Vector3(PLATFORM.end.x, SILL + 0.012, z + 0.3), "CastYellow")
	_many("tile_wall", range(int(x0) + 4, int(x1) - 2, 8).map(func(x): return Transform3D(Basis.IDENTITY, Vector3(x + 0.0, SILL, p.position.y + 0.3))))
	_box(Vector3(x0, Downtown.BED, p.position.y), Vector3(x1, SILL, p.position.y + 0.3), "Concrete")
	for x in [430, 487, 544]:
		game._put("tile_name", Vector3(x, SILL + 2.5, p.position.y + 0.32), 0.0, root)
	_many("metro_column", range(422, 560, 9).filter(func(x): return STAIRS.all(func(s): return absf(s - x) > 5.6)).map(func(x): return Transform3D(Basis.IDENTITY, Vector3(x, SILL, 303.4))))
	game._put("metro_stair", Vector3(STAIRS[0], SILL, 303.0), 0.0, root)
	game._put("metro_stair", Vector3(STAIRS[1], SILL, 303.0), PI, root)
	for x in [465, 487, 509]:
		game._put("bench", Vector3(x, SILL, 305.0), 0.0, root)
	# lamps under the roof: a shade each, and one light for every third
	var n := 0
	for x in range(int(x0) + 8, int(x1), 9):
		_box(Vector3(x - 1.2, -3.85, 300.9), Vector3(x + 1.2, -3.7, 301.3), "Lamp")
		if n % 4 == 1:
			var l := OmniLight3D.new()
			l.position = Vector3(x, -4.6, 303.5)
			l.omni_range = 24.0
			lamps.append(l)
			l.light_color = Color(1.0, 0.9, 0.72)
			l.shadow_enabled = false
			root.add_child(l)
		n += 1
	# a railing along the edge of the pavement
	var bars: Array = []
	for x in range(int(x0), int(x1) + 1, 3):
		bars.append(Transform3D(Basis.from_scale(Vector3(0.07, 1.0, 0.07)), Vector3(x, 0.66, Downtown.EDGE - 0.15)))
	for y in [0.65, 1.15]:
		bars.append(Transform3D(Basis.from_scale(Vector3(x1 - x0, 0.06, 0.06)), Vector3((x0 + x1) / 2.0, y, Downtown.EDGE - 0.15)))
	var bar := BoxMesh.new()
	bar.material = game.surf.get_material("IronPaint")
	_scatter(bar, bars)


func _many(model: String, spots: Array) -> void:
	_scatter(game._mesh_of(model), spots)


func _scatter(mesh: Mesh, spots: Array) -> void:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = mesh
	mm.instance_count = spots.size()
	for i in spots.size():
		mm.set_instance_transform(i, spots[i])
		mm.set_instance_color(i, Color.WHITE)
	var m := MultiMeshInstance3D.new()
	m.multimesh = mm
	root.add_child(m)


# --- the lines ----------------------------------------------------------------------

func _reverse(p: PackedVector2Array) -> PackedVector2Array:
	var q := p.duplicate()
	q.reverse()
	return q


func _elevate() -> void:
	var deck: Array = []
	var mid: float = (Downtown.SIDES[0] + Downtown.SIDES[1]) / 2.0
	for z in Downtown.SIDES:
		var n := roundi((Downtown.ENDS[1] - Downtown.ENDS[0]) / 8.0)
		for k in n:
			deck.append(Transform3D(Basis.IDENTITY, Vector3(Downtown.ENDS[0] + 8.0 * (k + 0.5), Downtown.EL, z)))
	var turn := 16
	for e in 2:
		for k in turn:
			var a: float = PI * (k + 0.5) / turn + (PI / 2.0 if e == 0 else -PI / 2.0)
			var at := Vector2(Downtown.ENDS[e], mid) + Vector2.from_angle(a) * Downtown.BEND
			deck.append(Transform3D(Basis(Vector3.UP, -(a + PI / 2.0)) * Basis.from_scale(Vector3(PI * (Downtown.BEND + 2.5) / turn / 8.0, 1, 1)), Vector3(at.x, Downtown.EL - 0.004 * (k % 2), at.y)))
	_many("el_deck", deck)
	var legs: Array = []
	for z in Downtown.SIDES:
		for x in [413.0, 441.0, 458.0, 475.0, 499.0, 516.0, 532.0, 562.0]:
			legs.append(Transform3D(Basis.IDENTITY, Vector3(x, Downtown.EL, z)))
	for e in 2:
		for k in 3:
			var a: float = PI * (k + 1) / 4.0 + (PI / 2.0 if e == 0 else -PI / 2.0)
			var at := Vector2(Downtown.ENDS[e], mid) + Vector2.from_angle(a) * Downtown.BEND
			legs.append(Transform3D(Basis(Vector3.UP, -(a + PI / 2.0)), Vector3(at.x, Downtown.EL, at.y)))
	_many("el_bent", legs)
	for z in Downtown.SIDES:
		game._put("el_station", Vector3(487, Downtown.EL, z), 0.0, root)


func _lay(pts: PackedVector2Array, y: float, profile: Array, paint := "Tyre") -> void:
	var ups := PackedFloat32Array()
	ups.resize(pts.size())
	ups.fill(y)
	var mesh := ArrayMesh.new()
	Trackwork.surface(mesh, [Trackwork.sweep(pts, -HALF, profile, ups), Trackwork.sweep(pts, HALF, profile, ups)], game.surf.get_material(paint))
	var m := MeshInstance3D.new()
	m.mesh = mesh
	root.add_child(m)


func _start(path: PackedVector2Array, y: float, model: String, trains: int, n: int, gap: float, axle: float, r: float, fast: float, stops: Array, told: Callable) -> Array:
	var out := []
	for k in trains:
		var q := Line.new()
		root.add_child(q)
		q.fit(game, path, y, model, n, gap, axle, r)
		q.top_speed = fast
		q.reached = told
		var from: Array = stops.map(func(s): return [fposmod(q.along(s[0]) + s[1], q.long), s[2], s[3]])
		from.sort_custom(func(a, b): return a[0] < b[0])
		q.marks = from
		q.at = fposmod(q.long * k / trains + 20.0, q.long)
		var least := INF
		for i in from.size():
			var d := fposmod(from[i][0] - q.at, q.long)
			if d < least:
				least = d
				q.next = i
		q._place()
		out.append(q)
	for k in trains:
		out[k].ahead = out[(k + 1) % trains]
	return out


func _rails() -> void:
	# the subway: seen along the front and the back of the platform, and round out of sight at each end
	var ring := PackedVector2Array()
	var mid := (FRONT + REAR) / 2.0
	var r := (FRONT - REAR) / 2.0
	for k in 17:
		ring.append(Vector2(593.0, mid) + Vector2.from_angle(PI / 2.0 - PI * k / 16.0) * r)
	for k in 17:
		ring.append(Vector2(382.0, mid) + Vector2.from_angle(-PI / 2.0 - PI * k / 16.0) * r)
	ring.append(ring[0])
	var ups := PackedFloat32Array()
	ups.resize(ring.size())
	ups.fill(Downtown.BED)
	Narrow.lay(game, ring, ups, root, HALF, 0.72)
	subway = _start(ring, Downtown.BED, "subway_car", 2, 3, 17.9, 6.2, 0.48, 17.0, [[Vector2(487, FRONT), 27.0, 13.0, -1], [Vector2(487, REAR), 27.0, 13.0, -1]], _arrived)
	for s in [-1.0, 1.0]:                    # one train each way on the elevated line
		var way := Downtown.ring(2.6 * s)
		if s > 0.0:
			way = _reverse(way)
		_lay(way, Downtown.EL, RAIL)
		el += _start(way, Downtown.EL, "el_car", 1, 2, 17.9, 6.2, 0.48, 13.0, [[Vector2(487, Downtown.SIDES[0]), 18.0, 11.0, 1 if s > 0.0 else -1], [Vector2(487, Downtown.SIDES[1]), 18.0, 11.0, 1 if s > 0.0 else -1]], _arrived)
	# and the streetcars, whose rails lie flush with the street
	var z: float = Downtown.AVENUE.x + 3.4
	var far: float = Downtown.SIDES[1] + 2.2
	var street := Narrow.rounded([Vector2(Downtown.CROSS[0], z), Vector2(Downtown.CROSS[1], z), Vector2(Downtown.CROSS[1], far), Vector2(Downtown.CROSS[0], far)], 13.0)
	for q in [[0.15, 0.011, "Groove"], [0.055, 0.02, "Tyre"]]:
		_lay(street, 0.0, [Vector2(-q[0], q[1]), Vector2(q[0], q[1])], q[2])
	trams = _start(street, -Narrow.TOP, "streetcar", 2, 1, 0.0, 4.2, 0.38, 9.0, [[Vector2(474, z), 6.0, 7.0, 1], [Vector2(500, far), 6.0, 7.0, 1]], _arrived)
	var wire := PackedVector2Array(street)
	var high := PackedFloat32Array()
	high.resize(wire.size())
	high.fill(6.18)
	var mesh := ArrayMesh.new()
	Trackwork.surface(mesh, [Trackwork.sweep(wire, 0.0, [Vector2(-0.03, 0), Vector2(0, 0.03), Vector2(0.03, 0), Vector2(0, -0.03), Vector2(-0.03, 0)], high)], game.surf.get_material("Copper"))
	_mesh(mesh, "Copper", false)
	var poles: Array = []
	for x in range(446, 536, 18):
		poles.append(Transform3D(Basis(Vector3.UP, PI), Vector3(x, 0.0, z - 4.5 + 0.0)))
	for x in Downtown.CROSS:
		poles.append(Transform3D(Basis(Vector3.UP, PI / 2.0 if x > 500.0 else -PI / 2.0), Vector3(x + (4.9 if x > 500.0 else -4.9), 0.0, 276.0)))
	_many("wire_pole", poles)


func _near(p: Vector3) -> float:
	return game.near(p)


func _hear(id: String, p: Vector3, more := 0.0, pitch := 1.0) -> void:
	if game.sounds.bank.has(id) and _near(p) > -16.0:
		game.sounds._play(id, _near(p) - 15.0 + more, pitch * randf_range(0.97, 1.03), p)


func _arrived(q, mark: Array) -> void:
	q.rest = mark[1] * randf_range(0.9, 1.3)
	q.side = mark[2]
	if q in trams:
		q.rest = mark[1]
		_hear("tram_gong", q.engine.global_position)
	else:
		_hear("air_doors", q.engine.global_position)
	if q in subway:
		_call(q)


func _rattle(delta: float) -> void:
	joint -= delta
	if joint > 0.0:
		return
	joint = 0.62
	for q in el:
		if q.speed > 4.0:
			_hear("el_joint", q.engine.global_position, -6.0, 0.8 + q.speed / 50.0)
	for q in subway:
		var gap: float = fposmod(q.marks[q.next][0] - q.at, q.long)
		if q.here < 0 and gap < 70.0 and not q.has_meta("coming"):
			q.set_meta("coming", true)
			_hear("metro_in", Vector3(487, -7, 306))
		elif q.here >= 0:
			q.remove_meta("coming")


# --- traffic ------------------------------------------------------------------------

func _traffic() -> void:
	lanes = []
	for q in [[Downtown.ring(-2.2), true], [PackedVector2Array([Vector2(367.0, 294.5), Vector2(608.0, 294.5)]), false], [PackedVector2Array([Vector2(608.0, 298.0), Vector2(367.0, 298.0)]), false]]:
		var from := PackedFloat32Array([0.0])
		for i in range(1, q[0].size()):
			from.append(from[-1] + q[0][i].distance_to(q[0][i - 1]))
		lanes.append([q[0], from, q[1]])
	cars = []
	for row in [[0, ["yellow_cab", "car", "yellow_cab", "lorry", "car", "yellow_cab"]], [1, ["car", "yellow_cab", "car"]], [2, ["yellow_cab", "bus", "car"]]]:
		var all: float = lanes[row[0]][1][-1]
		for k in row[1].size():
			var n: Node3D = game._put(row[1][k], Vector3.ZERO, 0.0, root)
			cars.append({"node": n, "lane": row[0], "at": all * (k + 0.3) / row[1].size(), "speed": 5.0, "top": randf_range(7.5, 9.5), "size": {"bus": 6.0, "lorry": 4.4}.get(row[1][k], 2.9), "halt": 0.0})


func _on(lane: int, d: float) -> Array:
	var pts: PackedVector2Array = lanes[lane][0]
	var from: PackedFloat32Array = lanes[lane][1]
	d = fposmod(d, from[-1]) if lanes[lane][2] else clampf(d, 0.0, from[-1])
	var i := clampi(from.bsearch(d) - 1, 0, pts.size() - 2)
	return [pts[i].lerp(pts[i + 1], (d - from[i]) / maxf(from[i + 1] - from[i], 0.001)), (pts[i + 1] - pts[i]).normalized()]


func _drive(delta: float) -> void:
	for c in cars:
		var all: float = lanes[c.lane][1][-1]
		var room := INF
		for o in cars:
			if o != c and o.lane == c.lane:
				var gap: float = o.at - c.at
				if lanes[c.lane][2]:
					gap = fposmod(gap, all)
				if gap > 0.0:
					room = minf(room, gap - o.size - c.size - 1.0)
		c.halt -= delta
		if c.halt < -40.0 and randf() < delta * 0.02:        # somebody gets in or out
			c.halt = randf_range(2.0, 4.0)
		var want: float = 0.0 if c.halt > 0.0 else minf(c.top, sqrt(maxf(room, 0.0) * 6.0))
		c.speed = move_toward(c.speed, want, delta * (4.0 if want > c.speed else 9.0))
		c.at += minf(c.speed * delta, maxf(room, 0.0))
		if c.at > all:
			c.at -= all
			if not lanes[c.lane][2] and cars.any(func(o): return o != c and o.lane == c.lane and o.at < o.size + c.size + 2.0):
				c.at = all                        # wait outside until there is room
		var a := _on(c.lane, c.at + c.size * 0.55)
		var b := _on(c.lane, c.at - c.size * 0.55)
		var way: Vector2 = a[1] if a[0].distance_to(b[0]) < 0.5 else a[0] - b[0]
		var p: Vector2 = (a[0] + b[0]) / 2.0
		c.node.position = Vector3(p.x, 0.0, p.y)
		c.node.rotation.y = -way.angle()
		c.node.visible = lanes[c.lane][2] or c.at > c.size and c.at < all - c.size


# --- people -------------------------------------------------------------------------

func _gather() -> void:
	var k := Downtown.KERB
	walks = [
		[Downtown.ring(-9.0), k], [Downtown.ring(-8.3), k],
		[PackedVector2Array([Vector2(375, 213.0), Vector2(408, 213.0), Vector2(600, 213.0)]), k],
		[PackedVector2Array([Vector2(375, 285.9), Vector2(424, 285.9)]), k],
		[PackedVector2Array([Vector2(437, 285.9), Vector2(539, 285.9)]), k],
		[PackedVector2Array([Vector2(551, 285.9), Vector2(601, 285.9)]), k],
		[PackedVector2Array([Vector2(375, 303.1), Vector2(436, 303.4), Vector2(445, 303.4), Vector2(600, 303.1)]), k],
		[PackedVector2Array([Vector2(444, 302.0), Vector2(526, 302.0)]), k],
		[PackedVector2Array([Vector2(437, 270.4), Vector2(470, 270.9), Vector2(539, 270.9)]), k],
	]
	for l in DECK_LOOKS.size():
		var m := MultiMeshInstance3D.new()
		m.multimesh = MultiMesh.new()
		m.multimesh.transform_format = MultiMesh.TRANSFORM_3D
		m.multimesh.use_custom_data = true
		m.multimesh.use_colors = true
		m.multimesh.mesh = game._mesh_of(DECK_LOOKS[l])
		m.multimesh.instance_count = WALKERS[l] + WAITING[l]
		m.custom_aabb = AABB(Vector3(366, -14, 190), Vector3(244, 30, 128))
		root.add_child(m)
		draw.append(m)
		for j in m.multimesh.instance_count:
			m.multimesh.set_instance_color(j, Color.WHITE)
			var small := l > 2
			var p := {"step": randf() * 6.0, "wide": 0.0, "leg": 0.58 if small else 0.86, "pace": randf_range(1.1, 1.6) * (1.25 if small else 1.0), "going": false, "wait": randf_range(0.0, 12.0), "face": randf() * TAU, "to": [], "hid": false}
			if j < WALKERS[l]:
				p.walk = (folk.size() * 7) % walks.size()
				var w: PackedVector2Array = walks[p.walk][0]
				p.leg_of = randi() % (w.size() - 1)
				p.way = 1 if randf() < 0.5 else -1
				p.off = Vector2(randf_range(-0.5, 0.5), randf_range(-0.4, 0.4))
				p.at = w[p.leg_of].lerp(w[p.leg_of + 1], randf()) + p.off
				p.y = walks[p.walk][1]
				p.under = false
			else:
				p.under = true
				p.at = _stand()
				p.y = SILL
				p.face = PI / 2.0 * (1 if randf() < 0.5 else -1)
			folk.append(p)


## Somewhere to wait on the platform, out of the way of the stairs.
func _stand() -> Vector2:
	return Vector2(randf_range(461.0, 510.0), randf_range(304.4, 308.0) if randf() < 0.75 else randf_range(302.2, 302.8))


## A train has come in: some of those waiting get on it, and others get off.
func _call(q) -> void:
	var doors: Array = []
	var z: float = PLATFORM.end.y if q.engine.position.z > 305.0 else PLATFORM.position.y
	for c in q.cars():
		for x in [-5.3, 0.0, 5.3]:
			if Rect2(PLATFORM).grow(-1.0).has_point(Vector2(c.position.x + x, 305.0)):
				doors.append(Vector2(c.position.x + x, z))
	if doors.is_empty():
		return
	for p in folk:
		if not p.under:
			continue
		if p.hid and randf() < 0.6:                  # gets off, and goes up to the street
			p.hid = false
			p.at = doors.pick_random() + Vector2(0, -0.6 if z > 305.0 else 0.6)
			p.face = -PI / 2.0 if z > 305.0 else PI / 2.0
			p.wait = randf_range(1.6, 4.0)
			var s: int = 0 if p.at.x < 487.0 else 1
			var foot := Vector2(STAIRS[s] + (4.9 if s == 0 else -4.9), 303.0)
			p.to = [Vector2(p.at.x, 305.9), Vector2(foot.x + (2.0 if s == 0 else -2.0), 305.4), foot, foot + Vector2(-9.0 if s == 0 else 9.0, 0)]
			p.then = "up"
		elif not p.hid and p.to.is_empty() and randf() < 0.5:
			var best: Vector2 = doors[0]
			for d in doors:
				if d.distance_to(p.at) < best.distance_to(p.at):
					best = d
			if best.distance_to(p.at) < 9.0:
				p.wait = randf_range(1.8, 3.4)
				p.to = [Vector2(best.x, clampf(best.y, 302.3, 308.3)), best]
				p.then = "on"


func _people(delta: float) -> void:
	var k := 0
	for m in draw:
		for j in m.multimesh.instance_count:
			var p: Dictionary = folk[k]
			k += 1
			if p.under:
				_wait(p, delta)
			else:
				_walk(p, delta)
			p.wide = move_toward(p.wide, Gait.width(p.pace, p.leg) if p.going else 0.0, delta * 3.5)
			m.multimesh.set_instance_transform(j, Transform3D(Basis(Vector3.UP, -p.face) if not p.hid else Basis.from_scale(Vector3.ONE * 0.001), Vector3(p.at.x, p.y, p.at.y)))
			m.multimesh.set_instance_custom_data(j, Color(p.step, p.wide, 0, 0))


func _step(p: Dictionary, to: Vector2, delta: float) -> bool:
	var go: Vector2 = to - p.at
	if go.length() < 0.15:
		return true
	p.going = true
	p.face = lerp_angle(p.face, go.angle(), minf(1.0, delta * 6.0))
	p.at += go.normalized() * minf(go.length(), p.pace * delta)
	p.step = fposmod(p.step + Gait.stride(delta * p.pace, p.wide, p.leg), TAU)
	return false


func _walk(p: Dictionary, delta: float) -> void:
	p.going = false
	p.wait -= delta
	if p.wait > 0.0 and p.wait < 5.0:             # stops now and then to look at something
		p.face = lerp_angle(p.face, -PI / 2.0 if p.at.y > 280.0 else PI / 2.0, minf(1.0, delta * 2.0))
		return
	if p.wait < -60.0 and randf() < delta * 0.05:
		p.wait = randf_range(2.0, 5.0)
	var w: PackedVector2Array = walks[p.walk][0]
	var to: int = p.leg_of + (1 if p.way > 0 else 0)
	if _step(p, w[to] + p.off, delta):
		var ring: bool = w[0].distance_to(w[-1]) < 0.1
		p.leg_of += p.way
		if p.leg_of < 0 or p.leg_of > w.size() - 2:
			if ring:
				p.leg_of = posmod(p.leg_of, w.size() - 1)
			else:
				p.way = -p.way
				p.leg_of = clampi(p.leg_of, 0, w.size() - 2)


func _wait(p: Dictionary, delta: float) -> void:
	p.going = false
	p.wait -= delta
	if p.hid:
		if p.wait < -25.0 and randf() < delta * 0.12:     # comes down from the street
			var s := randi() % 2
			var foot := Vector2(STAIRS[s] + (4.9 if s == 0 else -4.9), 303.0)
			p.at = foot + Vector2(-9.0 if s == 0 else 9.0, 0)
			p.hid = false
			p.to = [foot, Vector2(foot.x + (2.0 if s == 0 else -2.0), 305.4), _stand()]
			p.then = "stay"
			p.wait = 0.0
		return
	if p.wait > 0.0 or p.to.is_empty():
		p.face += 0.1 * delta * sin(p.wait * 0.6)
	elif _step(p, p.to[0], delta):
		p.to.pop_front()
		if p.to.is_empty():
			match p.then:
				"stay":
					p.face = PI / 2.0 if p.at.y > 304.0 else -PI / 2.0
				"on":
					boarded += 1
					p.hid = true
					p.wait = 0.0
				"up":
					p.hid = true
					p.wait = -8.0
	# as high as the stair is under them
	p.y = SILL
	for s in 2:
		var up: float = (STAIRS[s] + 4.2 - p.at.x) if s == 0 else (p.at.x - STAIRS[s] + 4.2)
		if absf(p.at.y - 303.0) < 0.9 and up > 0.0 and up < 9.6:
			p.y = SILL + minf(up / 8.8, 1.0) * 6.4
