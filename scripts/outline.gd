extends RefCounted
## The outline of the land: sweeping more of it on at the edge, or cutting some away.
##
## The land is a sheet of small squares, kept in tables only because the grid has to grow by something. Any square may be
## left out (`out` in terrain.gd), and the edge, the rail and the legs in boards.gd go wherever the outline goes.

const Harbour = preload("res://scripts/harbour.gd")
const Roads = preload("res://scripts/roads.gd")
const CLEAR := 4.5            # how close to the track the land may be cut
const EASE := 34.0            # points over which new land takes on a shape of its own
const SIDES := [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]
const PLACES := [Vector2i(1, 0), Vector2i(1, 1), Vector2i(2, 1), Vector2i(2, 0)]      # valley, port, city, airfield: the rest have a style


## The squares under a sweep of the brush, counted from the corner of the first table.
static func _swept(land, way: PackedVector2Array, r: float) -> Dictionary:
	var found := {}
	var points := PackedVector2Array([way[0]])
	for n in range(1, way.size()):
		var steps := ceili(way[n - 1].distance_to(way[n]) / (r / 5.0))
		for k in steps:
			points.append(way[n - 1].lerp(way[n], (k + 1.0) / steps))
	for p in points:
		var q: Vector2 = (p - land.HOME) / land.STEP
		var wide: float = r / land.STEP
		for y in range(floori(q.y - wide), ceili(q.y + wide) + 1):
			var half: float = wide * wide - (y + 0.5 - q.y) * (y + 0.5 - q.y)
			if half <= 0.0:
				continue
			half = sqrt(half)
			for x in range(ceili(q.x - half - 0.5), floori(q.x + half - 0.5) + 1):
				found[Vector2i(x, y)] = true
	return found


static func _table(land, c: Vector2i) -> Vector2i:
	return Vector2i(floori(float(c.x) / land.ACROSS), floori(float(c.y) / land.DEEP))


## From squares counted from the first table to squares of the grid as it is now.
static func _shift(land) -> Vector2i:
	return -land.low * Vector2i(land.ACROSS, land.DEEP)


static func _is_land(land, c: Vector2i) -> bool:
	var g := c + _shift(land)
	return g.x >= 0 and g.y >= 0 and g.x < land.W - 1 and g.y < land.D - 1 and not land.out[g.y * (land.W - 1) + g.x]


## Rings that go round land, rather than round a hole in it.
static func pieces(land) -> int:
	var count := 0
	for ring in land.loops:
		var area := 0
		for n in ring.size():
			var a: int = ring[n]
			var b: int = ring[(n + 1) % ring.size()]
			area += (a % land.W) * (b / land.W) - (b % land.W) * (a / land.W)
		if area > 0:
			count += 1
	return count


## Join on more land. Says what was wrong, or "".
static func add(game, way: PackedVector2Array, r: float, op: Dictionary) -> String:
	return join(game, _swept(game.land, way, r), op, maxi(900, roundi(TAU * r * r / game.land.STEP / game.land.STEP)))


## The same for any squares. `gap` is how large a gap is filled in between them and the land; without one they are left just so.
static func join(game, squares: Dictionary, op: Dictionary, gap := 0) -> String:
	var land = game.land
	var fresh := {}
	var full := false
	var a: Vector2i = land.boards[0]
	var z := a
	for b in land.boards:
		a = a.min(b)
		z = z.max(b)
	var room := {}
	for c in squares:
		if _is_land(land, c):
			continue
		var b := _table(land, c)
		if not room.has(b):
			var na := a.min(b)
			var nz := z.max(b)
			room[b] = (nz.x - na.x + 1) * (nz.y - na.y + 1) <= land.MOST
			if room[b]:
				a = na
				z = nz
		if room[b]:
			fresh[c] = true
		else:
			full = true
	if fresh.is_empty():
		return "That is as much land as there is room for" if full else "There is land there already"
	var joined := false
	for c in fresh:
		for d in SIDES:
			if not fresh.has(c + d) and _is_land(land, c + d):
				joined = true
				break
		if joined:
			break
	if not joined:
		return "Begin at the edge of the land, and sweep outwards"
	# fill in the nicks that are left where the sweep meets what was there
	for turn in 2 if gap else 0:
		for c in fresh.keys():
			for d in SIDES:
				var o: Vector2i = c + d
				if fresh.has(o) or _is_land(land, o) or not _table(land, o) in land.boards and not room.get(_table(land, o), false):
					continue
				if SIDES.filter(func(e): return fresh.has(o + e) or _is_land(land, o + e)).size() > 2:
					fresh[o] = true
	if gap:
		_fill_gaps(land, fresh, room, gap)
	# the grid grows if it has to
	var was: Array = land.boards.duplicate()
	var more := {}
	for c in fresh:
		more[_table(land, c)] = true
	var extra: Array = more.keys().filter(func(b): return not b in was)
	if not extra.is_empty():
		for b in extra:
			_same_water(land, b, fresh)
		land.regrid(was + extra)
	var W: int = land.W
	var S := W - 1
	var shift := _shift(land)
	# new points take the height of the edge beside them, and go over to gentle ground further out
	var far := {}
	var carried := {}
	var next := []
	for c in fresh:
		for d in [Vector2i.ZERO, Vector2i(1, 0), Vector2i(0, 1), Vector2i(1, 1)]:
			var q: Vector2i = c + d
			var g := q + shift
			var k := g.y * W + g.x
			if far.has(k):
				continue
			var old := false
			for e in [Vector2i.ZERO, Vector2i(-1, 0), Vector2i(0, -1), Vector2i(-1, -1)]:
				old = old or _is_land(land, q + e)
			if old:
				far[k] = 0
				carried[k] = land.base[k]
				next.append(k)
			else:
				far[k] = -1
	var n := 0
	while n < next.size():
		var k: int = next[n]
		n += 1
		for d in [1, -1, W, -W]:
			if far.get(k + d, 0) == -1:
				far[k + d] = far[k] + 1
				carried[k + d] = carried[k]
				next.append(k + d)
	for turn in 4:
		for k in next:
			if far[k] > 0:
				carried[k] = (carried[k] * 2.0 + carried.get(k + 1, carried[k]) + carried.get(k - 1, carried[k]) + carried.get(k + W, carried[k]) + carried.get(k - W, carried[k])) / 6.0
	var noise := FastNoiseLite.new()
	noise.seed = 7
	noise.frequency = 0.018
	for c in fresh:
		var g: Vector2i = c + shift
		land.out[g.y * S + g.x] = 0
		land.gone[g.y * S + g.x] = 0
	for k in next:
		if far[k] == 0:
			continue
		var q := Vector2i(k % W, k / W) - shift
		var own := 0.7 * (noise.get_noise_2d(q.x, q.y) + 0.25)
		land.base[k] = maxf(lerpf(carried[k], own, smoothstep(0.0, EASE, far[k])), land.floor_of(_table(land, q)) + 0.2)
		land.mask[k * 4] = 255
		land.mask[k * 4 + 1] = 0
		land.mask[k * 4 + 2] = 0
		if land.painted:
			land.unpaint(k)
			land.wet_ink = true
	op.grew = not extra.is_empty()
	op.squares = fresh.keys()
	op.extra = extra
	show(game, next, more.keys())
	if gap:
		_plant(game, fresh.keys(), op)
	return ""


## A small gap shut in between the new land and the old is filled in as well.
static func _fill_gaps(land, fresh: Dictionary, room: Dictionary, most: int) -> void:
	var seen := {}
	for c in fresh.keys():
		for d in SIDES:
			if fresh.has(c + d) or seen.has(c + d) or _is_land(land, c + d):
				continue
			var gap := [c + d]
			var shut := true
			seen[c + d] = true
			var n := 0
			while n < gap.size():
				if gap.size() > most or not _table(land, gap[n]) in land.boards and not room.get(_table(land, gap[n]), false):
					shut = false
					break
				for e in SIDES:
					var o: Vector2i = gap[n] + e
					if fresh.has(o) or _is_land(land, o):
						continue
					if seen.has(o):
						shut = shut and seen[o]      # it runs on into one that was found to be open
						continue
					seen[o] = true
					gap.append(o)
				n += 1
			for o in gap:
				if shut:
					fresh[o] = true
				else:
					seen[o] = false


## Beside a table whose water stands lower, new land is cut as deep, so that the one runs into the other.
static func _same_water(land, b: Vector2i, fresh: Dictionary) -> void:
	if land.deep.size() > 15:
		return
	var lowest := -1.0
	for c in fresh:
		if _table(land, c) != b:
			continue
		for d in SIDES:
			var o := _table(land, c + d)
			if o == b or not land.deep.has(o) or not _is_land(land, c + d):
				continue
			var g: Vector2i = c + _shift(land) + Vector2i(maxi(d.x, 0), maxi(d.y, 0))      # a point they share
			var h: float = land.base[clampi(g.y, 0, land.D - 1) * land.W + clampi(g.x, 0, land.W - 1)]
			if h < lowest:
				lowest = h
				land.deep[b] = [land.deep[o][0], land.deep[o][1]]


## Cut some away. Track, roads and buildings keep the ground they stand on.
static func cut(game, way: PackedVector2Array, r: float, op: Dictionary) -> String:
	var land = game.land
	var off := {}
	var kept := {}
	for c in _swept(land, way, r):
		if not _is_land(land, c):
			continue
		var b := _table(land, c)
		if not kept.has(b):
			kept[b] = made(game, b)
		if not kept[b]:
			off[c] = true
	if off.is_empty():
		return "The places that come ready made keep their own ground" if true in kept.values() else "There is no land there"
	var was := off.size()
	_spare(game, off, way, r)
	if off.is_empty():
		return "Something stands there. Take it away first"
	for turn in 2:                            # no crumbs left standing
		for c in off.keys():
			for d in SIDES:
				var o: Vector2i = c + d
				if not off.has(o) and _is_land(land, o) and not kept.get(_table(land, o), true) \
						and SIDES.filter(func(e): return not off.has(o + e) and _is_land(land, o + e)).size() < 2:
					var one := {o: true}
					_spare(game, one, PackedVector2Array([(Vector2(o) + Vector2.ONE * 0.5) * land.STEP + land.HOME]), 1.0)
					if not one.is_empty():
						off[o] = true
	var before := pieces(land)
	var shift := _shift(land)
	var S: int = land.W - 1
	var tables := {}
	for c in off:
		var g: Vector2i = c + shift
		land.out[g.y * S + g.x] = 1
		land.gone[g.y * S + g.x] = 1
		tables[_table(land, c)] = true
	land._find_rim()
	op.squares = off.keys()
	if pieces(land) != before:
		for c in off:
			var g: Vector2i = c + shift
			land.out[g.y * S + g.x] = 0
			land.gone[g.y * S + g.x] = 0
		land._find_rim()
		return "That would leave a piece of the land by itself"
	# a table with nothing left of it goes altogether
	var rest: Array = land.boards.filter(func(b):
		if b == Vector2i.ZERO or not tables.has(b):
			return true
		var o: Vector2i = (b - land.low) * Vector2i(land.ACROSS, land.DEEP)
		return range(land.DEEP).any(func(j): return 0 in land.out.slice((o.y + j) * S + o.x, (o.y + j) * S + o.x + land.ACROSS)))
	op.grew = rest.size() < land.boards.size()
	var scenery = game.scenery
	scenery.loading = true
	for i in scenery.items.values():
		if tables.has(land.table_at(Vector2(i.x, i.z))) and not land.on_board(Vector2(i.x, i.z), 0.7):
			op.items.append(i.duplicate(true))
			scenery.remove(i.id)
	scenery.loading = false
	if op.grew:
		op.land = land.to_dict().duplicate(true)      # with the squares already off: undoing it gives them back
		land.regrid(rest)
	show(game, [], tables.keys())
	scenery.sorted.clear()
	scenery.replant()
	return "" if off.size() >= was else "Some of it stays, for what stands there"


## Is this one of the places that come ready made? Their boats, cars and little railways know only the ground they were built on.
static func made(game, b: Vector2i) -> bool:
	var land = game.land
	if land.deep.has(b) and land.deep[b].size() > 2:
		return true
	if not b in PLACES or not Harbour.PORT in land.boards:
		return false
	return game.scenery.items.values().any(func(i): return land.table_at(Vector2(i.x, i.z)) == b and not game.scenery.KINDS[i.kind].get("many", false))


## Leave out the squares that something needs.
static func _spare(game, off: Dictionary, way: PackedVector2Array, r: float, tracks := true) -> void:
	var land = game.land
	var area := Rect2(way[0], Vector2.ZERO)
	for p in way:
		area = area.expand(p)
	area = area.grow(r + 2.0)
	var shift := _shift(land)
	for c in off.keys():
		var g: Vector2i = c + shift
		var k: int = g.y * land.W + g.x
		if land.locked[k] or land.locked[k + 1] or land.sunk[k] or land.sunk[k + 1]:
			off.erase(c)
		elif not land.sites.is_empty() and land.claimed((Vector2(c) + Vector2.ONE * 0.5) * land.STEP + land.HOME):
			off.erase(c)
	var keep := func(p: Vector2, wide: float) -> void:
		if area.grow(wide).has_point(p):
			for c in _swept(land, PackedVector2Array([p]), wide):
				off.erase(c)
	for e in game.plan.alive() if tracks else []:
		var pts: PackedVector2Array = game.plan.edges[e].pts
		for n in range(0, pts.size(), 3):
			keep.call(pts[n], CLEAR)
		keep.call(pts[-1], CLEAR)
	for lane in game.scenery.lanes():
		for p in lane:
			keep.call(p, Roads.WIDE + 1.0)
	for id in game.tables.ids():
		keep.call(game.tables.centre(id), 13.5)
	for i in game.scenery.items.values():
		var spec: Dictionary = game.scenery.KINDS[i.kind]
		var b: Array = spec.box
		if spec.get("many", false) or b[0] <= 1.5 and b[2] - b[1] <= 3.0:
			continue
		var reach := Vector2(b[0], maxf(absf(b[1]), absf(b[2]))).length() + 1.5
		var at := Vector2(i.x, i.z)
		if not area.grow(reach).has_point(at):
			continue
		for c in _swept(land, PackedVector2Array([at]), reach):
			if off.has(c):
				var q: Vector2 = game.scenery.local(i, (Vector2(c) + Vector2.ONE * 0.5) * land.STEP + land.HOME)
				if absf(q.x) < b[0] + 1.3 and q.y > b[1] - 1.3 and q.y < b[2] + 1.3:
					off.erase(c)


## Show the land as it has become. Only what was touched is done again.
static func show(game, points: Array, which: Array) -> void:
	var land = game.land
	land._find_rim()
	for k in points:
		land._settle(k)
	var about := {}                        # the smoothing can reach a little way into the tables beside them
	for b in which:
		for d in [Vector2i.ZERO] + SIDES:
			if b + d in land.boards:
				about[b + d] = true
	land.remake(about.keys())
	land.push()
	land.solidify()
	game._tables_changed()


## A tree here and there, so that new land is not altogether empty.
static func _plant(game, squares: Array, op: Dictionary) -> void:
	var land = game.land
	var scenery = game.scenery
	scenery.loading = true
	for n in squares.size() / 900:
		var c: Vector2i = squares.pick_random()
		var clump: Vector2 = Vector2(c) * land.STEP + land.HOME
		for k in randi_range(1, 3):
			var p := clump + Vector2(randf_range(-7, 7), randf_range(-7, 7))
			if not land.on_board(p, 3.0) or land.at(p.x, p.y) < land.water_at(p) + 0.35 \
					or not game.plan.nearest(p, 5.0).is_empty() or scenery.under(p, 1.5) >= 0 or not Roads.nearest(game, p, 4.0).is_empty() or game.hidden(p):
				continue
			var tree := k > 0 or n % 2 == 0
			op.ids.append(scenery.add("tree%d" % randi_range(0, 2) if tree else "bush", p.x, p.y, randf() * TAU,
				{"scale": randf_range(0.72, 1.15), "tint": Color(randf_range(0.8, 1.2), randf_range(0.85, 1.1), randf_range(0.75, 1.05))} if tree else {"scale": randf_range(0.6, 1.2)}).id)
	scenery.loading = false
	scenery.sorted.clear()
	scenery.replant()


static func undo(game, op: Dictionary) -> void:
	var scenery = game.scenery
	scenery.loading = true
	for id in op.ids:
		if scenery.items.has(id):
			scenery.remove(id)
	scenery.loading = false
	var land = game.land
	if op.has("land"):
		land.from_dict(op.land)
		game._press_in()
	var gone := 1 if op.get("extra") != null else 0
	var shift := _shift(land)
	var tables := {}
	for c in op.squares:
		var g: Vector2i = c + shift
		land.out[g.y * (land.W - 1) + g.x] = gone
		land.gone[g.y * (land.W - 1) + g.x] = gone
		tables[_table(land, c)] = true
	if gone and not op.extra.is_empty():
		land.regrid(land.boards.filter(func(b): return not b in op.extra))
	show(game, [], tables.keys())
	for m in land.fitted:
		land.fit(m)
	scenery.loading = true
	for i in op.items:
		scenery.add(i.kind, i.x, i.z, i.turn, i)
	scenery.loading = false
	scenery.sorted.clear()
	scenery.replant()


## Why one of the ready-made places cannot be joined on, or "". It needs a whole table, and the whole of the edge it
## joins on to. Land that was only swept on there makes way for it.
static func ready(game, kind, places: Array) -> String:
	var land = game.land
	var partly: Array = places.filter(func(b): return land.odd.has(b) and b in land.boards)
	for b in partly:
		var why: String = game.why_keep_table(b)
		if why == "" and made(game, b):
			why = "There is something on the land where that would go"
		if why != "":
			return why
	for b in places:
		for d in SIDES:
			var o: Vector2i = b + d
			if not land.odd.has(o) or not o in land.boards or o in places:
				continue
			var at: Vector2i = (o - land.low) * Vector2i(land.ACROSS, land.DEEP)
			for along in (land.DEEP if d.x else land.ACROSS):
				var c := at + (Vector2i(0 if d.x > 0 else land.ACROSS - 1, along) if d.x else Vector2i(along, 0 if d.y > 0 else land.DEEP - 1))
				if o == Vector2i.ZERO and land.out[c.y * (land.W - 1) + c.x]:
					return "The land has been cut away where that would join on"
	if partly.is_empty():
		return kind.why_not(game)
	var op := {"land": land.to_dict().duplicate(true), "ids": [], "squares": [],
		"items": game.scenery.items.values().filter(func(i): return land.table_at(Vector2(i.x, i.z)) in partly)}
	for b in partly:
		game.take_table(b)
	var why: String = kind.why_not(game)
	if why != "":
		undo(game, op)
	return why
