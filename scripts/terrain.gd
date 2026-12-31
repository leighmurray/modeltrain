extends Node3D
## The land: a grid of heights and a mask of what covers it, both kept in textures so that the
## ground and the grass follow every change at once. Track presses it flat without spoiling
## what is underneath, so lifting the track brings the land back.

const STEP := 0.75
const W := 326
const D := 170
const X0 := -122.0
const Z0 := -61.0
const WATER := -0.75

var base := PackedFloat32Array()      # the land as shaped
var height := PackedFloat32Array()    # as it is, with track laid across it
var mask := PackedByteArray()         # grass, painted rock, gravel, distance to track / 8 cm
var gone := PackedByteArray()         # squares cut away for the tunnel mouths
var sunk := PackedByteArray()         # cells inside a turntable pit, which track does not fill in
var near := PackedFloat32Array()      # distance to track laid in the game
var height_tex: ImageTexture
var mask_tex: ImageTexture
var body: StaticBody3D
var shape := HeightMapShape3D.new()
var mesh: MeshInstance3D
var material: ShaderMaterial
var stale := false
var locked := PackedByteArray()       # cells over the tunnel, which have to stay as they are


func setup(m: ShaderMaterial) -> void:
	material = m
	mesh = MeshInstance3D.new()
	mesh.material_override = m
	mesh.custom_aabb = AABB(Vector3(X0, -6, Z0), Vector3(W * STEP, 60, D * STEP))
	add_child(mesh)
	body = StaticBody3D.new()
	var c := CollisionShape3D.new()
	c.shape = shape
	c.scale = Vector3.ONE * STEP
	body.position = Vector3(X0 + (W - 1) * STEP / 2.0, 0, Z0 + (D - 1) * STEP / 2.0)
	body.add_child(c)
	add_child(body)


func load_default() -> void:
	var f := FileAccess.open("res://assets/scatter/land.bin", FileAccess.READ)
	base = f.get_buffer(W * D * 4).to_float32_array()
	mask = f.get_buffer(W * D * 4)
	gone = f.get_buffer((W - 1) * (D - 1))
	_begin()


## An almost flat board with nothing on it.
func load_bare() -> void:
	var n := FastNoiseLite.new()
	n.seed = 7
	n.frequency = 0.018
	base.resize(W * D)
	mask.resize(W * D * 4)
	gone.resize((W - 1) * (D - 1))
	gone.fill(0)
	for j in D:
		for i in W:
			var k := j * W + i
			base[k] = 0.7 * (n.get_noise_2d(i, j) + 0.25)
			mask[k * 4] = 255
			mask[k * 4 + 1] = 0
			mask[k * 4 + 2] = 0
	_begin()


func to_dict() -> Dictionary:
	return {"base": base, "mask": mask, "gone": gone}


func from_dict(d: Dictionary) -> void:
	base = d.base.duplicate()
	mask = d.mask.duplicate()
	gone = d.gone.duplicate()
	_begin()


func _begin() -> void:
	near.resize(W * D)
	near.fill(99.0)
	height = base.duplicate()
	locked.resize(W * D)
	locked.fill(0)
	sunk.resize(W * D)
	sunk.fill(0)
	for k in W * D:
		mask[k * 4 + 3] = 255
	_make_mesh()
	push()        # the same textures throughout: the ground and grass materials hold on to them
	solidify()


func _make_mesh() -> void:
	var v := PackedVector3Array()
	v.resize(W * D)
	for j in D:
		for i in W:
			v[j * W + i] = Vector3(X0 + i * STEP, 0, Z0 + j * STEP)
	var idx := PackedInt32Array()
	idx.resize((W - 1) * (D - 1) * 6)
	var n := 0
	for j in D - 1:
		for i in W - 1:
			if gone[j * (W - 1) + i]:
				continue
			var a := j * W + i
			idx[n] = a
			idx[n + 1] = a + 1
			idx[n + 2] = a + W
			idx[n + 3] = a + 1
			idx[n + 4] = a + W + 1
			idx[n + 5] = a + W
			n += 6
	idx.resize(n)
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = v
	arr[Mesh.ARRAY_INDEX] = idx
	var am := ArrayMesh.new()
	am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	mesh.mesh = am


## Send the heights and mask to the graphics card.
func push() -> void:
	var h := Image.create_from_data(W, D, false, Image.FORMAT_RF, height.to_byte_array())
	var m := Image.create_from_data(W, D, false, Image.FORMAT_RGBA8, mask)
	if height_tex:
		height_tex.update(h)
		mask_tex.update(m)
	else:
		height_tex = ImageTexture.create_from_image(h)
		mask_tex = ImageTexture.create_from_image(m)
	stale = true


## Bring the solid ground for wreckage up to date. Slower, so done when a stroke ends.
func solidify() -> void:
	var data := height.duplicate()
	for k in data.size():
		data[k] /= STEP
	for j in D - 1:
		for i in W - 1:
			if gone[j * (W - 1) + i]:
				var a := j * W + i
				data[a] = NAN
				data[a + 1] = NAN
				data[a + W] = NAN
				data[a + W + 1] = NAN
	shape.map_width = W
	shape.map_depth = D
	shape.map_data = data
	stale = false


func at(x: float, z: float) -> float:
	var fx := clampf((x - X0) / STEP, 0.0, W - 1.001)
	var fz := clampf((z - Z0) / STEP, 0.0, D - 1.001)
	var i := int(fx)
	var j := int(fz)
	var k := j * W + i
	var u := fx - i
	var v := fz - j
	return lerpf(lerpf(height[k], height[k + 1], u), lerpf(height[k + W], height[k + W + 1], u), v)


func _cells(centre: Vector2, r: float) -> Rect2i:
	var a := Vector2i(floori((centre.x - r - X0) / STEP), floori((centre.y - r - Z0) / STEP)).clamp(Vector2i.ZERO, Vector2i(W - 1, D - 1))
	var b := Vector2i(ceili((centre.x + r - X0) / STEP), ceili((centre.y + r - Z0) / STEP)).clamp(Vector2i.ZERO, Vector2i(W - 1, D - 1))
	return Rect2i(a, b - a + Vector2i.ONE)


func _settle(k: int) -> void:
	height[k] = base[k] if sunk[k] else base[k] * smoothstep(1.9, 5.0, near[k])
	mask[k * 4 + 3] = int(clampf(near[k] / 8.0, 0.0, 1.0) * 255.0)


## Press the land flat along some new track.
func lay(pts: PackedVector2Array) -> void:
	for n in range(0, pts.size(), 3):
		var p := pts[n]
		var r := _cells(p, 5.2)
		for j in range(r.position.y, r.end.y):
			for i in range(r.position.x, r.end.x):
				var k := j * W + i
				var d := p.distance_to(Vector2(X0 + i * STEP, Z0 + j * STEP))
				if d < near[k]:
					near[k] = d
					_settle(k)


## Start again from no track at all; every piece laid in the game is then pressed in once more.
func relay(all: Array) -> void:
	near.fill(99.0)
	for k in W * D:
		if mask[k * 4 + 3] != 255:
			_settle(k)
	for pts in all:
		lay(pts)


## Note where a turntable pit is, or is no longer.
func mark(centre: Vector2, on: bool) -> void:
	var c := _cells(centre, 10.2)
	for j in range(c.position.y, c.end.y):
		for i in range(c.position.x, c.end.x):
			if centre.distance_to(Vector2(X0 + i * STEP, Z0 + j * STEP)) < 10.2:
				sunk[j * W + i] = 1 if on else 0
				_settle(j * W + i)


## Dig a pit for a turntable, or fill it in again.
func sink(centre: Vector2, on: bool) -> void:
	var c := _cells(centre, 17.0)
	for j in range(maxi(c.position.y, 1), mini(c.end.y, D - 1)):
		for i in range(maxi(c.position.x, 1), mini(c.end.x, W - 1)):
			var k := j * W + i
			var d := centre.distance_to(Vector2(X0 + i * STEP, Z0 + j * STEP))
			if d >= 17.0 or locked[k]:
				continue
			base[k] = lerpf(0.0, base[k], smoothstep(12.5, 17.0, d)) if d >= 10.2 else (-1.5 if on else 0.0)
			if d < 12.0:
				mask[k * 4] = 0 if on else 255
				mask[k * 4 + 1] = 0
				mask[k * 4 + 2] = 0
	mark(centre, on)
	for j in range(c.position.y, c.end.y):
		for i in range(c.position.x, c.end.x):
			_settle(j * W + i)


## Shape the land with a round brush. The outermost rows stay put, where they meet the frame.
func sculpt(centre: Vector2, r: float, what: String, amount: float, level: float) -> void:
	var c := _cells(centre, r)
	for j in range(maxi(c.position.y, 1), mini(c.end.y, D - 1)):
		for i in range(maxi(c.position.x, 1), mini(c.end.x, W - 1)):
			var k := j * W + i
			var d := centre.distance_to(Vector2(X0 + i * STEP, Z0 + j * STEP)) / r
			if d >= 1.0:
				continue
			if locked[k] or sunk[k]:
				continue
			var edge := minf(1.0, minf(minf(i, W - 1 - i), minf(j, D - 1 - j)) / 4.0)
			var w := (1.0 - d * d) * (1.0 - d * d) * edge
			match what:
				"raise": base[k] += amount * w
				"lower": base[k] -= amount * w
				"level": base[k] = lerpf(base[k], level, minf(1.0, w * amount))
				"smooth":
					var mean := (base[k - 1] + base[k + 1] + base[k - W] + base[k + W]) / 4.0
					base[k] = lerpf(base[k], mean, minf(1.0, w * amount * 2.0))
			base[k] = clampf(base[k], -3.2, 34.0)
			_settle(k)


func paint(centre: Vector2, r: float, what: String) -> void:
	var c := _cells(centre, r)
	for j in range(c.position.y, c.end.y):
		for i in range(c.position.x, c.end.x):
			var k := (j * W + i) * 4
			var d := centre.distance_to(Vector2(X0 + i * STEP, Z0 + j * STEP)) / r
			if d >= 1.0:
				continue
			var w := smoothstep(1.0, 0.6, d)
			var want: Array = {"grass": [255, 0, 0], "earth": [0, 0, 0], "gravel": [0, 0, 255], "rock": [0, 255, 0]}[what]
			for n in 3:
				mask[k + n] = int(lerpf(mask[k + n], want[n], w))


## Make a level place for a building.
func level(centre: Vector2, turn: float, box: Array, y: float) -> void:
	var reach := Vector2(box[0], maxf(absf(box[1]), absf(box[2]))).length() + 5.0
	var c := _cells(centre, reach)
	for j in range(maxi(c.position.y, 1), mini(c.end.y, D - 1)):
		for i in range(maxi(c.position.x, 1), mini(c.end.x, W - 1)):
			var q := (Vector2(X0 + i * STEP, Z0 + j * STEP) - centre).rotated(turn)
			var out := Vector2(maxf(absf(q.x) - box[0] - 0.4, 0.0), maxf(maxf(box[1] - 0.4 - q.y, q.y - box[2] - 0.4), 0.0)).length()
			var k := j * W + i
			if out < 4.5 and not locked[k]:
				base[k] = lerpf(y, base[k], smoothstep(0.0, 4.5, out))
				_settle(k)
