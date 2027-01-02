extends Node3D
## The land: a grid of heights and a mask of what covers it, both kept in textures so that the
## ground and the grass follow every change at once. Track presses it flat without spoiling
## what is underneath, so lifting the track brings the land back.

const Harbour = preload("res://scripts/harbour.gd")
const Mountain = preload("res://scripts/mountain.gd")
const Forest = preload("res://scripts/forest.gd")
const Quarry = preload("res://scripts/quarry.gd")
const Coast = preload("res://scripts/coast.gd")
const Tunnels = preload("res://scripts/tunnels.gd")
const STEP := 0.75
const ACROSS := 325                   # squares along and across one table
const DEEP := 169
const TABLE := Vector2(ACROSS * STEP, DEEP * STEP)
const HOME := Vector2(-122.0, -61.0)  # corner of the first table
const MOST := 40                      # tables, counting any gaps in the rectangle they fill
const FAR := 430.0                    # from here the land is drawn with fewer, larger squares
const WATER := -0.75
const FLOOR := -3.2                   # as deep as an ordinary table can be dug

# The grid covers the rectangle that holds every table. Squares with no table under them are cut away.
var boards: Array = [Vector2i.ZERO]
var tides := {}                       # table -> the level of the sea there now
var deep := {}                        # table -> [its floor, its water], for those cut lower than the rest
var low := Vector2i.ZERO              # the table nearest the top left corner of the grid
var W := ACROSS + 1
var D := DEEP + 1
var X0 := HOME.x
var Z0 := HOME.y
var roof := PackedFloat32Array()      # over a tunnel, how high the land must at least be; -99 elsewhere
var crown := PackedFloat32Array()     # and how high it may be, so as not to stand above the portal at once; 999 elsewhere
var cut := PackedByteArray()          # squares cut away for the mouths of tunnels laid in the game
var recut := false
var hush := false                     # while a whole layout is being set out, what shows it can wait until the end
var rim := PackedByteArray()          # squares in from the edge of the tables, up to 4
var holes := PackedInt32Array()       # corners of the squares cut away within the outline
var firm := PackedFloat32Array()      # the heights as they were when the solid ground was last made, and that ground
var firm_data := PackedFloat32Array()
var firm_wide := 0
var tops := {}                        # table -> its meshes, for near by and for the distance
var out := PackedByteArray()          # squares that are not part of the railway: the land may have any outline
var odd := {}                         # tables that are not whole
var loops: Array = []                 # the outline: closed rings of points, with the land on the right
const DRY := -99.0
var painted := false                  # has any water or ground been painted? Until then none of this takes up room
var pool := PackedFloat32Array()      # the level of painted water at every point, or DRY
var kind := PackedByteArray()         # what the ground is there: mountain rock, granite, woodland, sand
var pool_tex: ImageTexture
var kind_tex: ImageTexture
var wet_ink := false                  # these have changed since they were sent
var told := false                     # what the shaders think
var sites: Array = []                 # places that have been set down by hand: see `fair.gd`
var tide_mark := Vector2(DRY, DRY)    # the level that stands for the tide, and where it is now
var nudge := {}                       # point of the outline -> how far it is moved to turn the squares' steps into a line
var extent := Rect2()                 # what the land fills
var out_tex: ImageTexture
var base := PackedFloat32Array()      # the land as shaped
var height := PackedFloat32Array()    # as it is, with track laid across it
var mask := PackedByteArray()         # grass, painted rock, gravel, distance to track / 8 cm
var gone := PackedByteArray()         # squares cut away for the tunnel mouths
var sunk := PackedByteArray()         # cells inside a turntable pit, which track does not fill in
var near := PackedFloat32Array()      # distance to track laid in the game
var bed := PackedFloat32Array()       # and how high that track is
var height_tex: ImageTexture
var mask_tex: ImageTexture
var body: StaticBody3D
var shape := HeightMapShape3D.new()
var material: ShaderMaterial
var fitted: Array = []                # materials that need to know the size of the grid
var stale := false
var locked := PackedByteArray()       # cells over the tunnel, which have to stay as they are


func setup(m: ShaderMaterial) -> void:
	material = m
	fit(m)
	body = StaticBody3D.new()
	var c := CollisionShape3D.new()
	c.shape = shape
	c.scale = Vector3.ONE * STEP
	body.add_child(c)
	add_child(body)


## Tell a material how big the grid is, now and whenever it changes.
func fit(m: ShaderMaterial) -> void:
	if not m in fitted:
		fitted.append(m)
	m.set_shader_parameter("origin", Vector2(X0, Z0))
	m.set_shader_parameter("size", Vector2i(W, D))
	var where := PackedVector4Array()
	var level := PackedFloat32Array()
	for b in _pools():
		var r := rect(b)
		where.append(Vector4(r.position.x, r.position.y, r.end.x, r.end.y))
		level.append(sea(b))
	m.set_shader_parameter("painted", painted)
	m.set_shader_parameter("tide_mark", tide_mark)
	if painted and pool_tex:
		m.set_shader_parameter("land_w", pool_tex)
		m.set_shader_parameter("land_k", kind_tex)
	var alp := Vector4.ZERO
	for b in deep:
		if b in boards and deep[b].size() > 2 and deep[b][2] == "alpine":
			alp = Vector4(rect(b).position.x, rect(b).position.y, rect(b).end.x, rect(b).end.y)
	m.set_shader_parameter("alps", alp)
	var bay := Vector4.ZERO
	for b in deep:
		if b in boards and deep[b].size() > 2 and deep[b][2] == "tidal":
			bay = Vector4(rect(b).position.x, rect(b).position.y, rect(b).end.x, rect(b).end.y)
	m.set_shader_parameter("sands", bay)
	var pit := Vector4.ZERO
	for b in deep:
		if b in boards and deep[b].size() > 2 and deep[b][2] == "quarry":
			pit = Vector4(rect(b).position.x, rect(b).position.y, rect(b).end.x, rect(b).end.y)
	m.set_shader_parameter("pit", pit)
	var wood := Vector4.ZERO
	for b in deep:
		if b in boards and deep[b].size() > 2 and deep[b][2] == "forest":
			wood = Vector4(rect(b).position.x, rect(b).position.y, rect(b).end.x, rect(b).end.y)
			if not b + Vector2i.LEFT in boards:
				wood.x -= 20.0             # it only fades where another table begins
			if not b + Vector2i.UP in boards:
				wood.y -= 20.0
	m.set_shader_parameter("wood", wood)
	var lawns := PackedVector4Array()
	for b in deep:
		if b in boards and deep[b].size() > 2 and deep[b][2] == "fair":
			lawns.append(Vector4(rect(b).position.x, rect(b).position.y, rect(b).end.x, rect(b).end.y))
	for s in sites:
		var all: Rect2 = s.at * (s.rect as Rect2)
		lawns.append(Vector4(all.position.x, all.position.y, all.end.x, all.end.y))
	m.set_shader_parameter("lawns", mini(lawns.size(), 8))
	lawns.resize(8)
	m.set_shader_parameter("lawn", lawns)
	m.set_shader_parameter("pools", where.size())
	where.resize(16)
	level.resize(16)
	m.set_shader_parameter("pool_at", where)
	m.set_shader_parameter("pool_y", level)


## The tables whose water is not at the usual level.
func _pools() -> Array:
	return deep.keys().filter(func(b): return b in boards and absf(water(b) - WATER) > 0.001)


## Make room for painted water and ground.
func ink() -> void:
	wet_ink = true
	if painted:
		return
	painted = true
	pool.resize(W * D)
	pool.fill(DRY)
	kind.resize(W * D * 4)
	kind.fill(0)


func _blot() -> void:
	painted = false
	pool = PackedFloat32Array()
	kind = PackedByteArray()
	wet_ink = false
	tide_mark = Vector2(DRY, DRY)


## The land as it is now, for putting back. These are copies only once something changes.
func keep() -> Dictionary:
	return {"base": base.duplicate(), "mask": mask.duplicate(), "pool": pool.duplicate(), "kind": kind.duplicate(), "painted": painted, "deep": deep.duplicate(true)}


func put_back(d: Dictionary) -> void:
	base = d.base
	mask = d.mask
	pool = d.pool
	kind = d.kind
	painted = d.painted
	wet_ink = painted
	deep = d.deep


## How far inside the ground of a place this is. They are rectangles with round corners.
static func inside(site: Dictionary, p: Vector2) -> float:
	var r: Rect2 = site.rect
	var d: Vector2 = (site.at.affine_inverse() * p - r.get_center()).abs() - r.size / 2.0 + Vector2.ONE * site.round
	return site.round - d.max(Vector2.ZERO).length() - minf(maxf(d.x, d.y), 0.0)


## Does this ground belong to a place that has been set down?
func claimed(p: Vector2) -> bool:
	for s in sites:
		if inside(s, p) > 0.0:
			return true
	return false


func point(p: Vector2) -> int:
	return clampi(roundi((p.y - Z0) / STEP), 0, D - 1) * W + clampi(roundi((p.x - X0) / STEP), 0, W - 1)


## The level of the water at a place, whether or not any shows there: what has been painted, or the table's own.
func water_at(p: Vector2) -> float:
	if painted:
		var y := pool[point(p)]
		if y > DRY + 1.0:
			return y
	return water(table_at(p))


## And where it stands just now, with the tide.
func sea_at(p: Vector2) -> float:
	if painted:
		var y := pool[point(p)]
		if y > DRY + 1.0:
			return tide_mark.y if absf(y - tide_mark.x) < 0.01 else y
	return sea(table_at(p))


func is_wet(p: Vector2) -> bool:
	return at(p.x, p.y) < water_at(p) - 0.05


## The land as it was shaped, before any track was pressed into it.
func shaped(p: Vector2) -> float:
	return base[clampi(roundi((p.y - Z0) / STEP), 0, D - 1) * W + clampi(roundi((p.x - X0) / STEP), 0, W - 1)]


## How far down the land may be dug at a place. Beside a table whose water stands at another level it
## has to stay dry, or the one would pour into the other.
func lowest(p: Vector2) -> float:
	var b := table_at(p)
	for d in [Vector2(6, 0), Vector2(-6, 0), Vector2(0, 6), Vector2(0, -6)]:
		var o := table_at(p + d)
		if o != b and o in boards and water(o) != water(b):
			return maxf(water(b), water(o)) + 0.25
	if painted:
		var own := water_at(p)
		for d in [Vector2(3, 0), Vector2(-3, 0), Vector2(0, 3), Vector2(0, -3)]:
			if _has(p + d) and absf(water_at(p + d) - own) > 0.4:
				return maxf(own, water_at(p + d)) + 0.25
	return floor_of(b)


func floor_of(b: Vector2i) -> float:
	return deep[b][0] if deep.has(b) else FLOOR


## The level of the water, whether or not there is any showing here.
func water(b: Vector2i) -> float:
	return deep[b][1] if deep.has(b) else WATER


## Where the sea stands just now. It is only different where there is a tide, and there `water` is high water.
func sea(b: Vector2i) -> float:
	if tide_mark.x > DRY and absf(water(b) - tide_mark.x) < 0.01:      # new land beside the tidal coast
		return tide_mark.y
	return tides.get(b, water(b))


func sea_level(b: Vector2i, y: float) -> void:
	tides[b] = y
	tide_mark = Vector2(water(b), y)
	var level := PackedFloat32Array()
	for o in _pools():
		level.append(sea(o))
	level.resize(16)
	for m in fitted:
		m.set_shader_parameter("pool_y", level)
		m.set_shader_parameter("tide_mark", tide_mark)


func _spread(all: Array) -> void:
	boards = all.duplicate()
	var a: Vector2i = boards[0]
	var b: Vector2i = boards[0]
	for t in boards:
		a = a.min(t)
		b = b.max(t)
	low = a
	W = (b.x - a.x + 1) * ACROSS + 1
	D = (b.y - a.y + 1) * DEEP + 1
	X0 = HOME.x + a.x * TABLE.x
	Z0 = HOME.y + a.y * TABLE.y


## The table under a place, whether or not there is one there.
static func table_at(p: Vector2) -> Vector2i:
	return Vector2i(((p - HOME) / TABLE).floor())


## Is this on a table, and at least so far in from the edge?
func on_board(p: Vector2, margin := 0.0) -> bool:
	if margin <= 0.0:
		return _has(p)
	for c in [Vector2(-1, -1), Vector2(1, -1), Vector2(-1, 1), Vector2(1, 1)]:
		if not _has(p + c * margin):
			return false
	if not odd.is_empty():                # an outline that bends can come between the corners
		for c in [Vector2(-1, 0), Vector2(1, 0), Vector2(0, 1), Vector2(0, -1)]:
			if not _has(p + c * margin):
				return false
	return true


func _has(p: Vector2) -> bool:
	var b := table_at(p)
	if not b in boards:
		return false
	return not odd.has(b) or not out[square(p)]


## The square of the grid at a place that is within it.
func square(p: Vector2) -> int:
	return clampi(floori((p.y - Z0) / STEP), 0, D - 2) * (W - 1) + clampi(floori((p.x - X0) / STEP), 0, W - 2)


func bounds() -> Rect2:
	return extent


static func rect(b: Vector2i) -> Rect2:
	return Rect2(HOME + Vector2(b) * TABLE, TABLE)


## Places where another table could be joined on.
func free_places() -> Array:
	var out := []
	for t in boards:
		for d in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
			var b: Vector2i = t + d
			if b in boards or b in out:
				continue
			var a := b
			var z := b
			for o in boards:
				a = a.min(o)
				z = z.max(o)
			if (z.x - a.x + 1) * (z.y - a.y + 1) <= MOST:
				out.append(b)
	return out


## Would the rest still be in one piece without this table?
func can_spare(b: Vector2i) -> bool:
	if b == Vector2i.ZERO or not b in boards:
		return false
	var seen := [Vector2i.ZERO]
	var i := 0
	while i < seen.size():
		for d in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
			var n: Vector2i = seen[i] + d
			if n in boards and n != b and not n in seen:
				seen.append(n)
		i += 1
	return seen.size() == boards.size() - 1


## Copy rows of a grid into one of another size. `unit` is how many numbers belong to each place.
static func _move(from, into, w: int, d: int, off: Vector2i, nw: int, nd: int, fill, unit := 1):
	var blank = into.duplicate()
	blank.resize(nw * unit)
	blank.fill(fill)
	var a := maxi(0, off.x)                 # where the old columns start and end in the new row
	var b := mini(nw, off.x + w)
	for j in nd:
		var y := j - off.y
		if y < 0 or y >= d or b <= a:
			into.append_array(blank)
			continue
		if a > 0:
			into.append_array(blank.slice(0, a * unit))
		into.append_array(from.slice((y * w + a - off.x) * unit, (y * w + b - off.x) * unit))
		if b < nw:
			into.append_array(blank.slice(0, (nw - b) * unit))
	return into


## Join on a table, or take one away. `style` is the kind of land on a new one.
func change(all: Array, fresh := Vector2i(99, 99), style := "") -> void:
	var w := W
	var d := D
	var was := low
	_spread(all)
	var off := (was - low) * Vector2i(ACROSS, DEEP)
	base = _move(base, PackedFloat32Array(), w, d, off, W, D, 0.0)
	mask = _move(mask, PackedByteArray(), w, d, off, W, D, 0, 4)
	gone = _move(gone, PackedByteArray(), w - 1, d - 1, off, W - 1, D - 1, 1)
	if painted:
		pool = _move(pool, PackedFloat32Array(), w, d, off, W, D, DRY)
		kind = _move(kind, PackedByteArray(), w, d, off, W, D, 0, 4)
		wet_ink = true
	out = _move(out, PackedByteArray(), w - 1, d - 1, off, W - 1, D - 1, 1)
	for j in range(0, D - 1, DEEP):
		for i in range(0, W - 1, ACROSS):
			var b := low + Vector2i(i / ACROSS, j / DEEP)
			if b == fresh or not b in boards:
				for y in range(j, j + DEEP):
					for x in range(i, i + ACROSS):
						gone[y * (W - 1) + x] = 0 if b == fresh else 1
						if painted:
							unpaint(y * W + x)
						out[y * (W - 1) + x] = 0 if b == fresh else 1
	for b in deep.keys():
		if not b in boards:
			deep.erase(b)
	if fresh in boards:
		_shape_table(fresh, style)
	_begin()


## Make the grid bigger or smaller, with everything on it as it was.
func regrid(all: Array) -> void:
	var w := W
	var d := D
	var was := low
	var had: Array = boards.duplicate()
	_spread(all)
	var off := (was - low) * Vector2i(ACROSS, DEEP)
	base = _move(base, PackedFloat32Array(), w, d, off, W, D, 0.0)
	height = _move(height, PackedFloat32Array(), w, d, off, W, D, 0.0)
	near = _move(near, PackedFloat32Array(), w, d, off, W, D, 99.0)
	bed = _move(bed, PackedFloat32Array(), w, d, off, W, D, 0.0)
	roof = _move(roof, PackedFloat32Array(), w, d, off, W, D, -99.0)
	crown = _move(crown, PackedFloat32Array(), w, d, off, W, D, 999.0)
	locked = _move(locked, PackedByteArray(), w, d, off, W, D, 0)
	sunk = _move(sunk, PackedByteArray(), w, d, off, W, D, 0)
	mask = _move(mask, PackedByteArray(), w, d, off, W, D, 255, 4)
	gone = _move(gone, PackedByteArray(), w - 1, d - 1, off, W - 1, D - 1, 1)
	if painted:
		pool = _move(pool, PackedFloat32Array(), w, d, off, W, D, DRY)
		kind = _move(kind, PackedByteArray(), w, d, off, W, D, 0, 4)
		wet_ink = true
	out = _move(out, PackedByteArray(), w - 1, d - 1, off, W - 1, D - 1, 1)
	cut = _move(cut, PackedByteArray(), w - 1, d - 1, off, W - 1, D - 1, 0)
	firm = _move(firm, PackedFloat32Array(), w, d, off, W, D, 0.0)
	firm_data = _move(firm_data, PackedFloat32Array(), w, d, off, W, D, 0.0)
	firm_wide = W
	body.position = Vector3(X0 + (W - 1) * STEP / 2.0, 0, Z0 + (D - 1) * STEP / 2.0)
	for b in had:
		if not b in boards:
			deep.erase(b)
			tides.erase(b)
			if tops.has(b):
				for m in tops[b]:
					m.queue_free()
				tops.erase(b)
	for m in fitted:
		fit(m)


func unpaint(k: int) -> void:
	pool[k] = DRY
	kind.encode_u32(k * 4, 0)


## New land, brought gently level with the tables it touches.
func _shape_table(b: Vector2i, style: String) -> void:
	if style == "coast":
		Coast.shape(self, b)
		return
	if style == "fair":
		preload("res://scripts/fair.gd").shape(self, b)
		return
	if style == "downtown":
		preload("res://scripts/downtown.gd").shape(self, b)
		return
	if style == "dock":
		preload("res://scripts/docks.gd").shape(self, b)
		return
	if style == "forest":
		Forest.shape(self, b)
		return
	if style == "quarry":
		Quarry.shape(self, b)
		return
	if style == "mountain":
		Mountain.shape(self, b)
		return
	var n := FastNoiseLite.new()
	n.seed = 7 if style == "harbour" else 7 + b.x * 31 + b.y * 57
	n.frequency = 0.018
	var o := (b - low) * Vector2i(ACROSS, DEEP)
	var left := b + Vector2i.LEFT in boards
	var right := b + Vector2i.RIGHT in boards
	var up := b + Vector2i.UP in boards
	var down := b + Vector2i.DOWN in boards
	const EASE := 34.0
	var corner := rect(b).position
	for j in DEEP + 1:
		for i in ACROSS + 1:
			if left and i == 0 or right and i == ACROSS or up and j == 0 or down and j == DEEP:
				continue                      # the seam belongs to the table that was there first
			var k := (o.y + j) * W + o.x + i
			if style == "harbour":                # its two tables are shaped as one
				var g: float = Harbour.height(corner + Vector2(i, j) * STEP, n)
				base[k] = maxf(lerpf(base[(o.y + j) * W + o.x], g, smoothstep(0.0, 20.0, i)) if left else g, floor_of(b) + 0.2)
				mask[k * 4] = 255
				mask[k * 4 + 1] = 0
				mask[k * 4 + 2] = 0
				continue
			var h := 0.7 * (n.get_noise_2d(i, j) + 0.25)
			var out := minf(minf(i, ACROSS - i), minf(j, DEEP - j))
			if style == "hills":
				var big := smoothstep(-0.05, 0.75, n.get_noise_2d(i * 0.55 + 400.0, j * 0.55))
				h += 21.0 * big * big * (0.35 + 0.65 * smoothstep(0.0, 40.0, out))
			elif style == "lake":
				var q := Vector2((i - ACROSS * 0.5) / (ACROSS * 0.33), (j - DEEP * 0.5) / (DEEP * 0.33)).length()
				h -= 3.6 * smoothstep(1.12, 0.62, q + n.get_noise_2d(i * 1.3, j * 1.3) * 0.55)
			elif style == "airfield":
				h = 0.14 * n.get_noise_2d(i, j) + 0.06
			elif style == "city":                 # levelled long ago
				h = 0.25 * n.get_noise_2d(i, j) + 0.1
			elif style == "valley":               # a river wandering from back to front, far below
				var q := absf(i - ACROSS * 0.5 - 30.0 * sin(j * 0.034 + b.x * 2.0) - 12.0 * sin(j * 0.09))
				var side := q + 26.0 * n.get_noise_2d(i * 1.2, j * 1.2)
				h = lerpf(h + 1.2, -6.1 + 0.5 * h, smoothstep(84.0, 20.0, side))
				h = lerpf(h, -9.6, smoothstep(13.0, 8.0, q))
			if left:
				h = lerpf(base[(o.y + j) * W + o.x], h, smoothstep(0.0, EASE, i))
			if right:
				h = lerpf(base[(o.y + j) * W + o.x + ACROSS], h, smoothstep(0.0, EASE, ACROSS - i))
			if up:
				h = lerpf(base[o.y * W + o.x + i], h, smoothstep(0.0, EASE, j))
			if down:
				h = lerpf(base[(o.y + DEEP) * W + o.x + i], h, smoothstep(0.0, EASE, DEEP - j))
			base[k] = maxf(h, floor_of(b) + 0.2)                 # no deeper than the thickness of the scenery
			mask[k * 4] = 255
			mask[k * 4 + 1] = 0
			mask[k * 4 + 2] = 0


func load_default() -> void:
	deep = {}
	sites = []
	_blot()
	_spread([Vector2i.ZERO])
	var f := FileAccess.open("res://assets/scatter/land.bin", FileAccess.READ)
	base = f.get_buffer(W * D * 4).to_float32_array()
	mask = f.get_buffer(W * D * 4)
	gone = f.get_buffer((W - 1) * (D - 1))
	_whole()
	_begin()


## An almost flat board with nothing on it.
func load_bare() -> void:
	var n := FastNoiseLite.new()
	n.seed = 7
	n.frequency = 0.018
	deep = {}
	sites = []
	_blot()
	_spread([Vector2i.ZERO])
	base.resize(W * D)
	mask.resize(W * D * 4)
	gone.resize((W - 1) * (D - 1))
	gone.fill(0)
	_whole()
	for j in D:
		for i in W:
			var k := j * W + i
			base[k] = 0.7 * (n.get_noise_2d(i, j) + 0.25)
			mask[k * 4] = 255
			mask[k * 4 + 1] = 0
			mask[k * 4 + 2] = 0
	_begin()


func to_dict() -> Dictionary:
	var d := {"base": base, "mask": mask, "gone": gone, "boards": boards.duplicate(), "deep": deep.duplicate(true)}
	if not odd.is_empty():
		d.out = out
	if not sites.is_empty():
		d.sites = sites.duplicate(true)
	if painted:
		d.pool = pool
		d.kind = kind
	return d


func from_dict(d: Dictionary) -> void:
	deep = d.get("deep", {}).duplicate(true)
	sites = d.get("sites", []).duplicate(true)
	_spread(d.get("boards", [Vector2i.ZERO]))
	base = d.base.duplicate()
	mask = d.mask.duplicate()
	gone = d.gone.duplicate()
	_blot()
	if d.has("pool"):
		pool = d.pool.duplicate()
		kind = d.kind.duplicate()
		painted = true
		wet_ink = true
	if d.has("out"):
		out = d.out.duplicate()
	else:
		_whole()
	_begin()


## Every table a full rectangle, as they all are to begin with.
func _whole() -> void:
	var land := PackedByteArray()
	land.resize(ACROSS)
	var none := land.duplicate()
	none.fill(1)
	out = PackedByteArray()
	for y in (D - 1) / DEEP:
		var row := PackedByteArray()
		for x in (W - 1) / ACROSS:
			row.append_array(land if low + Vector2i(x, y) in boards else none)
		for j in DEEP:
			out.append_array(row)


func _begin() -> void:
	near.resize(W * D)
	near.fill(99.0)
	bed.resize(W * D)
	bed.fill(0.0)
	height = base.duplicate()
	locked.resize(W * D)
	locked.fill(0)
	sunk.resize(W * D)
	sunk.fill(0)
	roof.resize(W * D)
	roof.fill(-99.0)
	crown.resize(W * D)
	crown.fill(999.0)
	cut.resize((W - 1) * (D - 1))
	cut.fill(0)
	recut = false
	for k in W * D:
		mask[k * 4 + 3] = 255
	body.position = Vector3(X0 + (W - 1) * STEP / 2.0, 0, Z0 + (D - 1) * STEP / 2.0)
	_find_rim()
	if not hush:
		_make_mesh()
	push()        # the same textures throughout: the ground and grass materials hold on to them
	solidify()


## Where the land begins and ends in one row of squares: pairs of columns.
func _runs(j: int) -> PackedInt32Array:
	var found := PackedInt32Array()
	if j < 0 or j > D - 2:
		return found
	var row := out.slice(j * (W - 1), (j + 1) * (W - 1))
	var a := row.find(0)
	while a >= 0:
		var z := row.find(1, a)
		if z < 0:
			z = W - 1
		found.append(a)
		found.append(z)
		a = row.find(0, z) if z < W - 1 else -1
	return found


## What is in the first lot of runs and not in the second.
static func _less(a: PackedInt32Array, b: PackedInt32Array) -> PackedInt32Array:
	var left := PackedInt32Array()
	var k := 0
	for n in range(0, a.size(), 2):
		var x := a[n]
		while k < b.size() and b[k + 1] <= x:
			k += 2
		var m := k
		while m < b.size() and b[m] < a[n + 1]:
			if b[m] > x:
				left.append(x)
				left.append(b[m])
			x = maxi(x, b[m + 1])
			m += 2
		if x < a[n + 1]:
			left.append(x)
			left.append(a[n + 1])
	return left


## Follow the outline round, smooth it, and find how far in from it every point is.
func _find_rim() -> void:
	odd.clear()
	if 1 in out:
		for b in boards:
			var o: Vector2i = (b - low) * Vector2i(ACROSS, DEEP)
			for j in DEEP:
				var from := (o.y + j) * (W - 1) + o.x
				if 1 in out.slice(from, from + ACROSS):
					odd[b] = true
					break
	var onward := {}                      # point -> the points the outline goes on to from there
	var add := func(a: int, b: int) -> void:
		if onward.has(a):
			onward[a].append(b)
		else:
			onward[a] = [b]
	rim = PackedByteArray()
	var none := PackedByteArray()
	none.resize(W)
	var four := none.duplicate()
	four.fill(4)
	var before := PackedInt32Array()
	var least := Vector2i(W, D)
	var most := Vector2i.ZERO
	for j in D:
		var runs := _runs(j)
		for n in range(0, runs.size(), 2):
			add.call((j + 1) * W + runs[n], j * W + runs[n])
			add.call(j * W + runs[n + 1], (j + 1) * W + runs[n + 1])
			least = Vector2i(mini(least.x, runs[n]), mini(least.y, j))
			most = Vector2i(maxi(most.x, runs[n + 1]), maxi(most.y, j + 1))
		var tops_here := _less(runs, before)
		for n in range(0, tops_here.size(), 2):
			for i in range(tops_here[n], tops_here[n + 1]):
				add.call(j * W + i, j * W + i + 1)
		var ends_here := _less(before, runs)
		for n in range(0, ends_here.size(), 2):
			for i in range(ends_here[n], ends_here[n + 1]):
				add.call(j * W + i + 1, j * W + i)
		var line := none.duplicate()
		for both in [runs, before]:
			for n in range(0, both.size(), 2):
				line = line.slice(0, both[n]) + four.slice(0, both[n + 1] - both[n] + 1) + line.slice(both[n + 1] + 1)
		rim.append_array(line)
		before = runs
	extent = Rect2(X0 + least.x * STEP, Z0 + least.y * STEP, (most.x - least.x) * STEP, (most.y - least.y) * STEP)
	loops = []
	while not onward.is_empty():
		var first: int = onward.keys()[0]
		var ring := PackedInt32Array()
		var p := first
		var way := 0
		while true:
			ring.append(p)
			var on: Array = onward[p]
			var q: int = on[0]
			if on.size() > 1:             # two squares meet at a corner here: keep to the same one
				var right: int = {1: W, W: -1, -1: -W, -W: 1}.get(way, 0)
				if on[1] == p + right:
					q = on[1]
				on.erase(q)
			else:
				onward.erase(p)
			way = q - p
			p = q
			if p == first and not onward.has(first):
				break
			if p == first and way != 0 and ring.size() > 2:
				break
		loops.append(ring)
	nudge.clear()
	for ring in loops:
		_measure_in(ring)
		if not odd.is_empty():
			_smooth(ring)
	_find_holes()
	_send_out()


func _measure_in(ring: PackedInt32Array) -> void:
	var size := ring.size()
	for n in size:
		var k := ring[n]
		var on := ring[(n + 1) % size] - k
		if k - ring[n - 1] == on:
			var inward: int = {1: W, W: -1, -1: -W, -W: 1}[on]
			for deep_in in 4:
				var at_k := k + inward * deep_in
				if at_k >= 0 and at_k < rim.size():
					rim[at_k] = mini(rim[at_k], deep_in)
			continue
		var i := k % W
		var j := k / W
		for y in range(maxi(j - 3, 0), mini(j + 4, D)):
			for x in range(maxi(i - 3, 0), mini(i + 4, W)):
				rim[y * W + x] = mini(rim[y * W + x], maxi(absi(x - i), absi(y - j)))


## Turn the steps of a slanting or curving edge into a line. Real corners, with a good straight on either side, stay sharp.
func _smooth(ring: PackedInt32Array) -> void:
	const REACH := 9
	const STRAIGHT := 12
	var size := ring.size()
	var turns := []
	for n in size:
		if ring[n] - ring[n - 1] != ring[(n + 1) % size] - ring[n]:
			turns.append(n)
	if turns.is_empty():
		return
	var pinned := {}
	var near_turn := {}
	for t in turns.size():
		var n: int = turns[t]
		if posmod(n - turns[t - 1], size) >= STRAIGHT and posmod(turns[(t + 1) % turns.size()] - n, size) >= STRAIGHT:
			pinned[n] = true
		else:
			for k in range(n - REACH, n + REACH + 1):
				near_turn[posmod(k, size)] = true
	for n in near_turn:
		if pinned.has(n):
			continue
		var reach := REACH
		for d in range(1, REACH + 1):
			if pinned.has(posmod(n - d, size)) or pinned.has((n + d) % size):
				reach = d
				break
		var here := Vector2(ring[n] % W, ring[n] / W)
		var sum := Vector2.ZERO
		var much := 0.0
		for d in range(-reach, reach + 1):
			var k := ring[posmod(n + d, size)]
			var w := 1.0 + reach - absi(d)
			sum += Vector2(k % W, k / W) * w
			much += w
		var off := (sum / much - here).clamp(Vector2(-0.45, -0.45), Vector2(0.45, 0.45))
		if off.length() > 0.001:
			nudge[ring[n]] = off * STEP


## Where a point of the grid is on the table.
func spot(k: int) -> Vector2:
	return Vector2(X0 + (k % W) * STEP, Z0 + (k / W) * STEP) + nudge.get(k, Vector2.ZERO)


## The grass has to know which squares are not there.
func _send_out() -> void:
	var g := Image.create_from_data(W - 1, D - 1, false, Image.FORMAT_R8, out)
	if out_tex == null:
		out_tex = ImageTexture.create_from_image(g)
	elif out_tex.get_size() != Vector2(W - 1, D - 1):
		out_tex.set_image(g)
	else:
		out_tex.update(g)


func _find_holes() -> void:
	holes = PackedInt32Array()
	for j in D - 1:
		var from := j * (W - 1)
		var till := from + W - 1
		if gone.slice(from, till) == out.slice(from, till) and not 1 in cut.slice(from, till):
			continue
		for i in W - 1:
			if not out[from + i] and (gone[from + i] or cut[from + i]):
				var a := j * W + i
				holes.append_array([a, a + 1, a + W, a + W + 1])


func _make_mesh() -> void:
	for t in tops.values():
		for m in t:
			m.queue_free()
	tops.clear()
	remake(boards)


func _top(b: Vector2i, far := false) -> ArrayMesh:
	var corner := rect(b).position
	var o := (b - low) * Vector2i(ACROSS, DEEP)
	const N := ACROSS + 1
	var v := PackedVector3Array()
	v.resize(N * (DEEP + 1))
	for j in DEEP + 1:
		for i in N:
			v[j * N + i] = Vector3(corner.x + i * STEP, 0, corner.y + j * STEP)
	for k in nudge:
		var i: int = k % W - o.x
		var j: int = k / W - o.y
		if i >= 0 and j >= 0 and i < N and j <= DEEP:
			v[j * N + i] += Vector3(nudge[k].x, 0, nudge[k].y)
	var idx := PackedInt32Array()
	var big := PackedByteArray()          # blocks of squares drawn as one, in the distance
	const BLOCK := 4
	const BW := ACROSS / BLOCK
	const BD := DEEP / BLOCK
	if far:
		big.resize(BW * BD)
		for y in BD:
			for x in BW:
				var whole := 1
				for j in BLOCK:
					var from := (o.y + y * BLOCK + j) * (W - 1) + o.x + x * BLOCK
					for k in range(from, from + BLOCK):
						if gone[k] or cut[k]:
							whole = 0
				big[y * BW + x] = whole
		for y in BD:
			for x in BW:
				if not big[y * BW + x]:
					continue
				# a fan about the middle, with every point along a side that meets smaller squares
				var a := y * BLOCK * N + x * BLOCK
				var round_it := PackedInt32Array()
				for s in [[a, 1, x, y - 1], [a + BLOCK, N, x + 1, y], [a + BLOCK + BLOCK * N, -1, x, y + 1], [a + BLOCK * N, -N, x - 1, y]]:
					var small: bool = s[2] < 0 or s[3] < 0 or s[2] >= BW or s[3] >= BD or not big[s[3] * BW + s[2]]
					for k in (BLOCK if small else 1):
						round_it.append(s[0] + s[1] * k)
				var mid := a + (BLOCK / 2) * N + BLOCK / 2
				for k in round_it.size():
					idx.append(mid)
					idx.append(round_it[k])
					idx.append(round_it[(k + 1) % round_it.size()])
	var n := idx.size()
	idx.resize(n + ACROSS * DEEP * 6)
	for j in DEEP:
		for i in ACROSS:
			if gone[(o.y + j) * (W - 1) + o.x + i] or cut[(o.y + j) * (W - 1) + o.x + i]:
				continue
			if far and i < BW * BLOCK and j < BD * BLOCK and big[j / BLOCK * BW + i / BLOCK]:
				continue
			var a := j * N + i
			idx[n] = a
			idx[n + 1] = a + 1
			idx[n + 2] = a + N
			idx[n + 3] = a + 1
			idx[n + 4] = a + N + 1
			idx[n + 5] = a + N
			n += 6
	idx.resize(n)
	var am := ArrayMesh.new()
	if idx.is_empty():
		return am
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = v
	arr[Mesh.ARRAY_INDEX] = idx
	am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	return am


## Make these tables' meshes, or make them afresh.
func remake(which: Array) -> void:
	for b in which:
		if not tops.has(b):
			tops[b] = []
			for far in [false, true]:
				var m := MeshInstance3D.new()
				m.material_override = material
				var place := rect(b)
				m.custom_aabb = AABB(Vector3(place.position.x, -16, place.position.y), Vector3(place.size.x, 90, place.size.y))
				if far:
					m.visibility_range_begin = FAR
				else:
					m.visibility_range_end = FAR
				add_child(m)
				tops[b].append(m)
		tops[b][0].mesh = _top(b)
		tops[b][1].mesh = _top(b, true)


## Set out a whole layout quietly, and then show it all at once.
func quiet(on: bool) -> void:
	hush = on
	if not on:
		recut = false
		_find_holes()
		_make_mesh()
		push()
		solidify()


## Send the heights and mask to the graphics card.
func push() -> void:
	if hush:
		return
	if recut:
		recut = false
		_find_holes()
		remake(tops.keys())
	var h := Image.create_from_data(W, D, false, Image.FORMAT_RF, height.to_byte_array())
	var m := Image.create_from_data(W, D, false, Image.FORMAT_RGBA8, mask)
	if height_tex and height_tex.get_size() != Vector2(W, D):
		height_tex.set_image(h)
		mask_tex.set_image(m)
		for x in fitted:
			fit(x)
	elif height_tex:
		height_tex.update(h)
		mask_tex.update(m)
	else:
		height_tex = ImageTexture.create_from_image(h)
		mask_tex = ImageTexture.create_from_image(m)
	if painted and wet_ink:
		wet_ink = false
		var w := Image.create_from_data(W, D, false, Image.FORMAT_RF, pool.to_byte_array())
		var c := Image.create_from_data(W, D, false, Image.FORMAT_RGBA8, kind)
		if pool_tex == null:
			pool_tex = ImageTexture.create_from_image(w)
			kind_tex = ImageTexture.create_from_image(c)
		elif pool_tex.get_size() != Vector2(W, D):
			pool_tex.set_image(w)
			kind_tex.set_image(c)
		else:
			pool_tex.update(w)
			kind_tex.update(c)
		for x in fitted:
			x.set_shader_parameter("land_w", pool_tex)
			x.set_shader_parameter("land_k", kind_tex)
	if told != painted:
		told = painted
		for x in fitted:
			x.set_shader_parameter("painted", painted)
	stale = true


## Bring the solid ground for wreckage up to date. Slower, so done when a stroke ends.
func solidify() -> void:
	if hush:
		return
	if firm.size() != height.size() or firm_wide != W:
		firm = PackedFloat32Array()
		firm_data = PackedFloat32Array()
	var off_land := PackedFloat32Array()
	off_land.resize(W)
	off_land.fill(NAN)
	var all := PackedFloat32Array()       # in grid units, as the shape wants it
	var data := PackedFloat32Array()      # the same with nothing where there is no land
	var before := PackedInt32Array()
	for j in D:
		var row := height.slice(j * W, (j + 1) * W)
		if not firm.is_empty() and row == firm.slice(j * W, (j + 1) * W):
			row = firm_data.slice(j * W, (j + 1) * W)
		else:
			for i in W:
				row[i] /= STEP
		all.append_array(row)
		var runs := _runs(j)
		var line := off_land
		for both in [runs, before]:
			for n in range(0, both.size(), 2):
				line = line.slice(0, both[n]) + row.slice(both[n], both[n + 1] + 1) + line.slice(both[n + 1] + 1)
		data.append_array(line)
		before = runs
	firm = height.duplicate()
	firm_data = all
	firm_wide = W
	for k in holes:
		data[k] = NAN
	# the corners shared with a real square are given back, or its edge would be missing
	for ring in loops:
		for k in ring:
			data[k] = height[k] / STEP
	# straight to the physics, in one go: the shape itself would work it all out again for each of these
	PhysicsServer3D.shape_set_data(shape.get_rid(), {"width": W, "depth": D, "heights": data, "min_height": -40.0, "max_height": 120.0})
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
	# beside a line that climbs, the bank or the cutting is as wide as it is high
	var wide := 5.0 + maxf(0.0, absf(base[k] - bed[k]) - 3.0) * 0.8 if bed[k] != 0.0 else 5.0
	if roof[k] > -90.0 and bed[k] < roof[k] - 0.5:       # the hill stands over the tunnel
		height[k] = maxf(minf(base[k], crown[k]), roof[k])
		mask[k * 4 + 3] = 255
		return
	height[k] = base[k] if sunk[k] else lerpf(bed[k], base[k], smoothstep(1.9, wide, near[k]))
	if roof[k] > -90.0:                                  # a line over the tunnel does not take the roof off beside it
		height[k] = maxf(height[k], minf(roof[k], bed[k]))
	mask[k * 4 + 3] = int(clampf(near[k] / 8.0, 0.0, 1.0) * 255.0)


## Press the land to the level of some new track, leaving out the parts that are on bridges.
func lay(e: Dictionary) -> void:
	if 2 in e.span:
		_bore(e)
	var pts: PackedVector2Array = e.pts
	for n in range(0, pts.size(), 3):
		if not e.span.is_empty() and e.span[n]:
			continue
		var p := pts[n]
		var y: float = 0.0 if e.up.is_empty() else e.up[n]
		var r := _cells(p, 5.2 if y == 0.0 else 5.2 + clampf(absf(at(p.x, p.y) - y) * 0.8, 3.0, 12.0))
		for j in range(r.position.y, r.end.y):
			for i in range(r.position.x, r.end.x):
				var k := j * W + i
				var d := p.distance_to(Vector2(X0 + i * STEP, Z0 + j * STEP))
				if d < near[k]:
					near[k] = d
					bed[k] = y
					_settle(k)


## Keep the hill over the tunnels of this edge, and open it at their mouths.
func _bore(e: Dictionary) -> void:
	var g: float = e.len / (e.pts.size() - 1)
	for run in Tunnels._blocks(e.span):
		var long: float = (run.y - run.x) * g
		var found := {}                           # point of the grid -> [how far aside, how far in, level]
		for n in range(run.x, run.y + 1, 2):
			var p: Vector2 = e.pts[n]
			var way: Vector2 = (e.pts[mini(n + 1, e.pts.size() - 1)] - e.pts[maxi(n - 1, 0)]).normalized()
			var c := _cells(p, 13.4)
			for j in range(c.position.y, c.end.y):
				for i in range(c.position.x, c.end.x):
					var k := j * W + i
					var v := Vector2(X0 + i * STEP, Z0 + j * STEP) - p
					var far := v.length()
					if far < 13.4 and (not found.has(k) or far < found[k][3]):
						found[k] = [absf(v.cross(way)), (n - run.x) * g + v.dot(way), 0.0 if e.up.is_empty() else e.up[n], far]
		var covered := {}
		for k in found:
			var f: Array = found[k]
			var deep_in := minf(f[1], long - f[1])
			if deep_in < 1.5:
				continue
			# well covered and wide behind the portals, and just enough for the lining further in
			var t := smoothstep(4.0, 11.0, deep_in)
			var wide := lerpf(8.2, 3.6, t)
			var top: float = f[2] + lerpf(9.45, 7.5, t) - maxf(0.0, f[0] - wide) * 1.3
			if f[0] < wide + 5.0:
				covered[k] = true
			if f[0] < wide + 5.0 and top > roof[k]:
				roof[k] = top
				if deep_in < 14.0:
					crown[k] = minf(crown[k], f[2] + 9.45 + maxf(0.0, deep_in - 3.0) * 1.25 + maxf(0.0, f[0] - 7.0) * 1.25)
		for k in found:
			_settle(k)
			var f: Array = found[k]
			if f[0] > 3.4 or k % W == W - 1 or k / W == D - 1 or absf(minf(f[1], long - f[1]) - 1.5) > 2.0:
				continue
			var inside := 0                          # the squares that would hang like a curtain across the mouth
			for o in [k, k + 1, k + W, k + W + 1]:
				inside += 1 if covered.has(o) else 0      # by this tunnel, not by another beneath it
			if inside > 0 and inside < 4:
				cut[k / W * (W - 1) + k % W] = 1
				recut = true


## Start again from no track at all; every piece laid in the game is then pressed in once more.
func relay(all: Array) -> void:
	var was := near.duplicate()
	near.fill(99.0)
	bed.fill(0.0)
	var held := roof.duplicate()
	roof.fill(-99.0)
	crown.fill(999.0)
	if 1 in cut:
		cut.fill(0)
		recut = true
	for k in W * D:
		if held[k] > -90.0 or was[k] < 99.0 or mask[k * 4 + 3] != 255:
			_settle(k)
	for e in all:
		lay(e)


## The same for one part of the land only, where nothing goes through a tunnel.
func relay_in(area: Rect2, plan) -> void:
	var c := _cells(area.get_center(), maxf(area.size.x, area.size.y) / 2.0)
	c = c.intersection(Rect2i(Vector2i(((area.position - Vector2(X0, Z0)) / STEP).floor()), Vector2i((area.size / STEP).ceil()) + Vector2i.ONE))
	var some: Array = plan.alive().filter(func(e): return plan.edges[e].laid and range(0, plan.edges[e].pts.size(), 12).any(func(n): return area.grow(21.0).has_point(plan.edges[e].pts[n])))
	for j in range(c.position.y, c.end.y):
		for i in range(c.position.x, c.end.x):
			if roof[j * W + i] > -90.0:
				relay(plan.alive().filter(func(e): return plan.edges[e].laid).map(func(e): return plan.edges[e]))
				return
	for j in range(c.position.y, c.end.y):
		for i in range(c.position.x, c.end.x):
			var k := j * W + i
			near[k] = 99.0
			bed[k] = 0.0
			_settle(k)
	for e in some:
		if not 2 in plan.edges[e].span:
			lay(plan.edges[e])
		else:
			relay(plan.alive().filter(func(o): return plan.edges[o].laid).map(func(o): return plan.edges[o]))
			return


## Note where a turntable pit is, or is no longer.
func mark(centre: Vector2, on: bool) -> void:
	var c := _cells(centre, 10.2)
	for j in range(c.position.y, c.end.y):
		for i in range(c.position.x, c.end.x):
			if centre.distance_to(Vector2(X0 + i * STEP, Z0 + j * STEP)) < 10.2:
				sunk[j * W + i] = 1 if on else 0
				_settle(j * W + i)


## Tread the grass away: cobbles and dust along a line, for streets and yards.
func pave(a: Vector2, b: Vector2, wide: float) -> void:
	var c := _cells((a + b) / 2.0, a.distance_to(b) / 2.0 + wide + 2.0)
	for j in range(c.position.y, c.end.y):
		for i in range(c.position.x, c.end.x):
			var p := Vector2(X0 + i * STEP, Z0 + j * STEP)
			var k := (j * W + i) * 4
			var g := 1.0 - smoothstep(wide - 1.0, wide + 0.6, p.distance_to(Geometry2D.get_closest_point_to_segment(p, a, b)))
			mask[k] = mini(mask[k], int(255.0 * (1.0 - g)))
			mask[k + 2] = maxi(mask[k + 2], int(235.0 * g))


## The grass wears away where something stands and people go about: all of it (1) or so much of it.
func wear(centre: Vector2, turn: float, box: Array, much: float) -> void:
	var c := _cells(centre, Vector2(box[0], maxf(absf(box[1]), absf(box[2]))).length() + 2.0)
	for j in range(c.position.y, c.end.y):
		for i in range(c.position.x, c.end.x):
			var q := (Vector2(X0 + i * STEP, Z0 + j * STEP) - centre).rotated(turn)
			var out := Vector2(maxf(absf(q.x) - box[0], 0.0), maxf(maxf(box[1] - q.y, q.y - box[2]), 0.0)).length()
			var k := (j * W + i) * 4
			mask[k] = mini(mask[k], int(255.0 * (1.0 - much * (1.0 - smoothstep(0.1, 1.3, out)))))


## Dig a pit for a turntable, or fill it in again.
func sink(centre: Vector2, on: bool) -> void:
	var c := _cells(centre, 17.0)
	for j in range(maxi(c.position.y, 1), mini(c.end.y, D - 1)):
		for i in range(maxi(c.position.x, 1), mini(c.end.x, W - 1)):
			var k := j * W + i
			var d := centre.distance_to(Vector2(X0 + i * STEP, Z0 + j * STEP))
			if d >= 17.0 or locked[k] or rim[k] == 0:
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
			if locked[k] or sunk[k] or rim[k] == 0:
				continue
			var edge := rim[k] / 4.0
			var was_at := base[k]
			var w := (1.0 - d * d) * (1.0 - d * d) * edge
			match what:
				"raise": base[k] += amount * w
				"lower": base[k] -= amount * w
				"level": base[k] = lerpf(base[k], level, minf(1.0, w * amount))
				"smooth":
					var mean := (base[k - 1] + base[k + 1] + base[k - W] + base[k + W]) / 4.0
					base[k] = lerpf(base[k], mean, minf(1.0, w * amount * 2.0))
			base[k] = clampf(base[k], minf(was_at, lowest(Vector2(X0 + i * STEP, Z0 + j * STEP))), 34.0)
			_settle(k)


const GROUNDS := {"grass": [255, 0, 0, -1], "earth": [0, 0, 0, -1], "gravel": [0, 0, 255, -1], "rock": [0, 255, 0, -1],
	"mountain": [0, 255, 0, 0], "granite": [0, 255, 0, 1], "moss": [110, 0, 0, 2], "sand": [0, 0, 0, 3]}


## Cover the ground with something: its place in the mask, and which kind it is, if it is more than that.
func paint(centre: Vector2, r: float, what: String) -> void:
	var c := _cells(centre, r)
	var want: Array = GROUNDS[what]
	if want[3] >= 0:
		ink()
	for j in range(c.position.y, c.end.y):
		for i in range(c.position.x, c.end.x):
			var d := centre.distance_to(Vector2(X0 + i * STEP, Z0 + j * STEP)) / r
			if d < 1.0:
				cover(j * W + i, want, smoothstep(1.0, 0.6, d))
	if painted:
		wet_ink = true


func cover(at_k: int, want: Array, w: float) -> void:
	var k := at_k * 4
	for n in 3:
		mask[k + n] = int(lerpf(mask[k + n], want[n], w))
	if painted:
		for n in 4:
			kind[k + n] = int(lerpf(kind[k + n], 255.0 if n == want[3] else 0.0, w))


## Make a level place for a building.
func level(centre: Vector2, turn: float, box: Array, y: float) -> void:
	var reach := Vector2(box[0], maxf(absf(box[1]), absf(box[2]))).length() + 5.0
	var c := _cells(centre, reach)
	for j in range(maxi(c.position.y, 1), mini(c.end.y, D - 1)):
		for i in range(maxi(c.position.x, 1), mini(c.end.x, W - 1)):
			var q := (Vector2(X0 + i * STEP, Z0 + j * STEP) - centre).rotated(turn)
			var out := Vector2(maxf(absf(q.x) - box[0] - 0.4, 0.0), maxf(maxf(box[1] - 0.4 - q.y, q.y - box[2] - 0.4), 0.0)).length()
			var k := j * W + i
			if out < 4.5 and not locked[k] and rim[k] > 0:
				base[k] = lerpf(y, base[k], smoothstep(0.0, 4.5, out))
				_settle(k)
