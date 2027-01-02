extends RefCounted
## What is swept over the land with a broad brush: rivers, lakes, the sea, dry land again, and woods.
##
## Each is done when the button is let go, for the whole sweep at once. A river has to know where it is going: it runs
## downhill all the way, takes the level of any water it meets, and wanders, with gravel on the inside of its bends and
## a steep bank on the outside. Where it goes under the track, the track gets a bridge.

const Outline = preload("res://scripts/outline.gd")
const Bridges = preload("res://scripts/bridges.gd")
const TrackPlan = preload("res://scripts/track.gd")
const SWEEPS := ["river", "lake", "sea", "dry", "woods", "pines", "clear"]
const LIE := 0.6              # how far the water lies below its banks
const UNDER := 1.9            # and below the rails that cross it, where it can
const LEAST := 0.5            # no bridge can be lower over the water than this


static func stroke(game, what: String, way: PackedVector2Array, r: float, op: Dictionary) -> String:
	var land = game.land
	var pts := _smooth(way, r)
	var near := _reach(land, pts, r)
	if near.is_empty():
		return "There is no land there"
	op.merge({"land": land.keep(), "spans": {}, "items": [], "ids": []})
	match what:
		"river": return _river(game, pts, r, near, op)
		"lake", "sea": return _basin(game, what == "sea", pts, r, near, op)
		"dry": return _dry(game, pts, r, near, op)
		"clear": return _clear(game, r, near, op)
	return _wood(game, what == "pines", r, near, op)


# --- where the sweep goes -------------------------------------------------

## The way the hand went, without its shakes.
static func _smooth(way: PackedVector2Array, r: float) -> PackedVector2Array:
	if way.size() < 2 or TrackPlan.measure(way) < 1.0:
		return PackedVector2Array([way[0]])
	var fine := TrackPlan.even(way)
	var pts := PackedVector2Array()
	var step := maxi(3, roundi(r / 6.0 / TrackPlan.GRAIN))
	for n in range(0, fine.size(), step):
		pts.append(fine[n])
	if pts[-1].distance_to(fine[-1]) < 1.0:
		pts[-1] = fine[-1]
	else:
		pts.append(fine[-1])
	for turn in 40:                           # a broad sweep turns in broad curves
		var was := pts.duplicate()
		for n in range(1, pts.size() - 1):
			pts[n] = (was[n - 1] + was[n] * 2.0 + was[n + 1]) / 4.0
	fine = TrackPlan.even(pts)
	pts = PackedVector2Array()
	for n in range(0, fine.size(), 3):
		pts.append(fine[n])
	return pts


## Every point of the land within reach of the way: point -> [how far off, and by which part of it].
static func _reach(land, pts: PackedVector2Array, r: float) -> Dictionary:
	var found := {}
	var edge := {}
	for ring in land.loops:
		for k in ring:
			edge[k] = true
	var wide: float = r / land.STEP
	for n in pts.size():
		var q := Vector2((pts[n].x - land.X0) / land.STEP, (pts[n].y - land.Z0) / land.STEP)
		for j in range(maxi(ceili(q.y - wide), 0), mini(floori(q.y + wide), land.D - 1) + 1):
			var half := sqrt(maxf(wide * wide - (j - q.y) * (j - q.y), 0.0))
			for i in range(maxi(ceili(q.x - half), 0), mini(floori(q.x + half), land.W - 1) + 1):
				var k: int = j * land.W + i
				var d := Vector2(i, j).distance_squared_to(q)
				if found.has(k):
					if d < found[k][0]:
						found[k] = [d, n]
				elif land.rim[k] > 0 or edge.has(k):
					found[k] = [d, n]
	for k in found:
		found[k][0] = sqrt(found[k][0]) * land.STEP
	return found


static func _place(land, k: int) -> Vector2:
	return Vector2(land.X0 + (k % land.W) * land.STEP, land.Z0 + (k / land.W) * land.STEP)


## How free each point is to change, from 0 to 1. The places that come ready made keep their ground, and so does whatever
## a road, a building or the track stands on. `bridged` is the track that will be carried over.
static func _free(game, pts: PackedVector2Array, r: float, near: Dictionary, bridged: Dictionary) -> Dictionary:
	var land = game.land
	var kept := {}
	var squares := {}
	var shift := Outline._shift(land)
	for k in near:
		squares[Vector2i(k % land.W, k / land.W) - shift] = k
	var all := squares.duplicate()
	Outline._spare(game, squares, pts, r, false)
	for c in all:
		if not squares.has(c):
			kept[all[c]] = true
	var theirs := {}
	for b in land.boards:
		theirs[b] = Outline.made(game, b)
	for k in near:
		if land.locked[k] or land.sunk[k] or land.roof[k] > -90.0:
			kept[k] = true
			continue
		var p := _place(land, k)
		for d in [Vector2(0.1, 0.1), Vector2(-0.1, 0.1), Vector2(0.1, -0.1), Vector2(-0.1, -0.1)]:
			if theirs.get(land.table_at(p + d), false):
				kept[k] = true
				break
	for e in game.plan.alive():
		var line: PackedVector2Array = game.plan.edges[e].pts
		var over: PackedByteArray = bridged.get(e, game.plan.edges[e].span)
		for n in range(0, line.size(), 3):
			if not over.is_empty() and over[n] == 1:
				continue
			var at: int = land.point(line[n])
			if not near.has(at) and near.size() and not _close(land, near, line[n]):
				continue
			var c: Rect2i = land._cells(line[n], 3.6)
			for j in range(c.position.y, c.end.y):
				for i in range(c.position.x, c.end.x):
					var k: int = j * land.W + i
					if near.has(k) and _place(land, k).distance_to(line[n]) < 3.6:
						kept[k] = true
	var free := {}
	var next := []
	for k in kept:
		if near.has(k):
			free[k] = 0.0
			next.append(k)
	var n := 0
	while n < next.size():
		var k: int = next[n]
		n += 1
		if free[k] > 5.0:
			continue
		for d in [1, -1, land.W, -land.W]:
			if near.has(k + d) and not free.has(k + d):
				free[k + d] = free[k] + 1.0
				next.append(k + d)
	for k in near:
		free[k] = smoothstep(0.0, 5.0, free.get(k, 9.0))
	return free


static func _close(land, near: Dictionary, p: Vector2) -> bool:
	for d in [Vector2(3, 0), Vector2(-3, 0), Vector2(0, 3), Vector2(0, -3)]:
		if near.has(land.point(p + d)):
			return true
	return false


# --- water ----------------------------------------------------------------

static func _noise(seed: int, f: float) -> FastNoiseLite:
	var n := FastNoiseLite.new()
	n.seed = seed
	n.frequency = f
	return n


static func _river(game, pts: PackedVector2Array, r: float, near: Dictionary, op: Dictionary) -> String:
	var land = game.land
	pts = _meet(land, pts, r)
	near.clear()
	near.merge(_reach(land, pts, r))
	if pts.size() < 8 or TrackPlan.measure(pts) < r * 1.5:
		return "Sweep further: a river has to go somewhere"
	var size := pts.size()
	var rocky := {}
	# what it goes through: water that is there, and the ground
	var wet := PackedFloat32Array()
	var ground := PackedFloat32Array()
	for p in pts:
		var here: bool = land.on_board(p)
		wet.append(land.water_at(p) if here and land.is_wet(p) else land.DRY)
		ground.append(land.shaped(p) if here else INF)
	for turn in 2:                            # off the edge, it goes by the land it came from
		for n in range(1, size):
			if ground[n] == INF:
				ground[n] = ground[n - 1]
		ground.reverse()
		wet.reverse()
	if ground[0] == INF:
		return "There is no land there"
	var head := 0.0
	var tail := 0.0
	var some := maxi(size / 8, 1)
	for n in some:
		head += (wet[n] if wet[n] > land.DRY else ground[n] - LIE) / some
		tail += (wet[-1 - n] if wet[-1 - n] > land.DRY else ground[-1 - n] - LIE) / some
	if head < tail - 0.02:                       # it was drawn up the stream
		pts.reverse()
		ground.reverse()
		wet.reverse()
		for k in near:
			near[k][1] = size - 1 - near[k][1]
	var half := _half(land, pts, wet, r)
	# the track that is to be carried over it
	var spans := {}
	var limit := PackedFloat32Array()
	limit.resize(size)
	limit.fill(INF)
	for e in game.plan.alive():
		var edge: Dictionary = game.plan.edges[e]
		if edge.has("bridge"):
			continue
		for run in _crossings(land, edge, near, half):
			if (run[1] - run[0]) * TrackPlan.GRAIN > r * 3.4 + 14.0:
				continue                         # it runs alongside: the bank holds it up
			if not spans.has(e):
				spans[e] = edge.span.duplicate()
				if spans[e].is_empty():
					spans[e].resize(edge.pts.size())
			for i in range(run[0], run[1] + 1):
				if spans[e][i] == 0:
					spans[e][i] = 1
			var up: float = 0.0 if edge.up.is_empty() else edge.up[(run[0] + run[1]) / 2]
			var about: int = roundi(30.0 / 0.75)
			for n in range(maxi(run[2] - about, 0), mini(run[2] + about, size - 1) + 1):
				limit[n] = minf(limit[n], up - UNDER)
	# its level: never uphill, and that of whatever it meets
	var level := PackedFloat32Array()
	for n in size:
		level.append(wet[n] if wet[n] > land.DRY else minf(ground[n] - LIE, limit[n]))
	for turn in 20:
		var was := level.duplicate()
		for n in range(1, size - 1):
			if wet[n] <= land.DRY:
				level[n] = minf(was[n], (was[n - 1] + was[n] + was[n + 1]) / 3.0 + 0.02)
	for n in range(size - 2, -1, -1):        # no falls: it cuts its way down to what it runs into
		if wet[n] <= land.DRY:
			level[n] = minf(level[n], level[n + 1] + 0.2 * 0.75)
	for n in range(1, size):
		level[n] = minf(level[n], level[n - 1])
	var lift := -INF
	for n in range(size - 1, -1, -1):
		if wet[n] > land.DRY:
			lift = maxf(lift, wet[n])
		level[n] = maxf(level[n], lift)
	for n in size:
		if wet[n] > land.DRY and level[n] - wet[n] > 0.3:
			return "Water cannot run uphill. Start from the higher end, or dig the way first"
	if wet[0] <= land.DRY:                     # the least fall, so that it can be seen to flow
		for n in size:
			if wet[n] > land.DRY:
				break
			level[n] += minf(0.3, 0.0009 * (size - 1 - n))
	for e in spans:
		var edge: Dictionary = game.plan.edges[e]
		for i in range(0, edge.pts.size(), 2):
			if spans[e][i] == 1 and (edge.span.is_empty() or edge.span[i] != 1):
				var hit: Array = near.get(land.point(edge.pts[i]), [])
				if not hit.is_empty() and (0.0 if edge.up.is_empty() else edge.up[i]) - level[hit[1]] < LEAST:
					return "The track is too low there for the water to go under"
	var free := _free(game, pts, r, near, spans)
	var bend := PackedFloat32Array()
	for n in size:
		var a := pts[maxi(n - 9, 0)]
		var b := pts[n]
		var c := pts[mini(n + 9, size - 1)]
		bend.append(clampf((b - a).angle_to(c - b) * 2.2, -1.0, 1.0))
	var rough := _noise(31, 0.045)
	var fine := _noise(32, 0.16)
	land.ink()
	var depth := clampf(0.17 * r, 0.75, 2.0)
	var points := []
	for k in near:
		var w: float = free[k]
		if w <= 0.0:
			continue
		var n: int = near[k][1]
		var p := _place(land, k)
		var along := (pts[mini(n + 1, size - 1)] - pts[maxi(n - 1, 0)]).normalized()
		var side := signf(along.cross(p - pts[n])) * bend[n]      # 1 on the inside of a bend, -1 on the outside
		var h := half[n] * (1.0 + 0.16 * rough.get_noise_2d(p.x, p.y) + 0.07 * fine.get_noise_2d(p.x, p.y)) / r
		var q: float = near[k][0] / r
		var t := along.dot(p - pts[n]) / 0.75      # between one step of the way and the next
		var y := lerpf(level[n], level[clampi(n + (1 if t > 0.0 else -1), 0, size - 1)], minf(absf(t), 1.0))
		var was: float = land.base[k]
		var own: float = land.water_at(p)
		var joins: bool = was < own - 0.02 and absf(own - y) < 0.35
		var to := was
		if q < h:
			var s := 1.0 - (q / h) * (q / h)
			to = y - depth * sqrt(half[n] / (r * 0.52)) * pow(s, 1.0 + 1.1 * maxf(side, 0.0) - 0.45 * maxf(-side, 0.0))
			to += 0.12 * fine.get_noise_2d(p.x * 2.0, p.y * 2.0) * s
		else:
			var s := (q - h) / maxf(1.0 - h, 0.05)
			var rise := smoothstep(0.0, 1.0, pow(s, 1.0 + 0.8 * maxf(side, 0.0) - 0.5 * maxf(-side, 0.0)))
			to = maxf(lerpf(y, was, rise), y + 0.5 * sin(PI * clampf(s * 1.6, 0.0, 1.0)))
		if joins or q < h:
			to = minf(was, to)
		to = minf(_bed(land, p, to, y), maxf(to, was))
		land.base[k] = lerpf(was, to, w)
		if q < h + 0.42 * (1.0 - h) or land.base[k] < land.water(land.table_at(p)) + 0.1:      # or the table's own water would show
			land.pool[k] = y
		# mud at the waterside, shingle in the bed and on the inside of the bends
		if not joins or q < h:
			var bare := (1.0 - smoothstep(h + 0.04, h + 0.30 * (1.0 - h) + 0.10 * maxf(side, 0.0), q + 0.05 * fine.get_noise_2d(p.x, p.y))) * w
			var stones := clampf(0.35 + 0.9 * maxf(side, 0.0) + 0.9 * rough.get_noise_2d(p.x * 2.0, p.y * 2.0), 0.0, 0.9) * bare
			land.mask[k * 4] = int(land.mask[k * 4] * (1.0 - bare))
			land.mask[k * 4 + 1] = int(land.mask[k * 4 + 1] * (1.0 - bare))
			land.mask[k * 4 + 2] = maxi(int(land.mask[k * 4 + 2] * (1.0 - bare)), int(235.0 * stones))
			var crag := smoothstep(1.6, 3.2, was - y) * smoothstep(h, h + 0.08, q) * smoothstep(1.0, 0.85, q) * w
			if crag > 0.0:                       # a gorge has walls of rock
				land.cover(k, land.GROUNDS.rock, crag)
				rocky[k] = true
			if bare > 0.5:
				land.kind[k * 4 + 3] = 0
		points.append(k)
	if points.is_empty():
		return "The places that come ready made keep their own ground"
	_ease(land, points, free, rocky)
	_finish(game, points, spans, op)
	_waterside(game, points, near, r, op)
	return "" if free.values().count(0.0) * 4 < near.size() else "Some of it stays, for what stands there"


## Let it run on, at either end, into water that lies just ahead.
static func _meet(land, pts: PackedVector2Array, r: float) -> PackedVector2Array:
	for turn in 2:
		pts.reverse()
		if pts.size() < 8 or land.on_board(pts[-1]) and land.is_wet(pts[-1]):
			continue
		var way := (pts[-1] - pts[-7]).normalized()
		var best := INF
		var at := Vector2.ZERO
		for a in range(-5, 6):
			for d in range(2, ceili(r * 1.8)):
				var p := pts[-1] + way.rotated(a * 0.24) * d
				if d < best and land.on_board(p) and land.is_wet(p):
					best = d
					at = p + (p - pts[-1]).normalized() * 3.0
		if best < INF:
			var from := pts[-1]
			var steps := ceili(from.distance_to(at) / 0.75)
			for n in steps:
				pts.append(from.lerp(at, (n + 1.0) / steps))
	return pts


## Half the width of the water at every step. Where it rises out of dry ground it begins as a trickle.
static func _half(land, pts: PackedVector2Array, wet: PackedFloat32Array, r: float) -> PackedFloat32Array:
	var size := pts.size()
	var half := PackedFloat32Array()
	var open := [wet[0] > land.DRY or not land.on_board(pts[0], r * 0.8), wet[-1] > land.DRY or not land.on_board(pts[-1], r * 0.8)]
	for n in size:
		var t := 1.0
		if not open[0]:
			t = minf(t, lerpf(0.3, 1.0, smoothstep(0.0, 4.0 * r, n * 0.75)))
		if not open[1]:
			t = minf(t, lerpf(0.55, 1.0, smoothstep(0.0, 1.5 * r, (size - 1 - n) * 0.75)))
		half.append(0.52 * r * t)
	return half


## Where a piece of track goes over the water to be: [from, to, by which part of the river], in points of the track.
static func _crossings(land, edge: Dictionary, near: Dictionary, half: PackedFloat32Array) -> Array:
	var out := []
	var size: int = edge.pts.size()
	var from := -1
	var least := INF
	var part := 0
	for i in size + 1:
		var hit: Array = near.get(land.point(edge.pts[i]), []) if i < size else []
		if not hit.is_empty() and hit[0] < half[hit[1]] + 0.4 and (edge.span.is_empty() or edge.span[i] != 2):
			if from < 0:
				from = i
				least = INF
			if hit[0] < least:
				least = hit[0]
				part = hit[1]
		elif from >= 0:
			var more := 15                       # room for the banks, and never shorter than a wagon
			more = maxi(more, (36 - (i - from)) / 2)
			out.append([maxi(from - more, 0), mini(i - 1 + more, size - 1), part])
			from = -1
	return out


## Take the sharp steps out of it, but for the walls of a gorge.
static func _ease(land, points: Array, free: Dictionary, rocky: Dictionary) -> void:
	var W: int = land.W
	for turn in 5:
		for k in points:
			if free[k] < 0.5 or land.rim[k] == 0 or rocky.has(k):
				continue
			var mean: float = (land.base[k - 1] + land.base[k + 1] + land.base[k - W] + land.base[k + W]) / 4.0
			if absf(mean - land.base[k]) > 0.10:
				land.base[k] = lerpf(land.base[k], mean, 0.6)


## How low the bed may go here, under water at this level. It keeps above the floor of the table, and cuts that deeper
## only if the water itself lies so low. The water that was in it stays where it was.
static func _bed(land, p: Vector2, to: float, y: float) -> float:
	var b: Vector2i = land.table_at(p)
	to = maxf(to, minf(land.floor_of(b) + 0.2, y - 0.7))
	if to < land.floor_of(b) + 0.15 and b in land.boards:
		land.deep[b] = [floorf(to - 1.0), land.water(b)] + land.deep.get(b, []).slice(2)
	return to


static func _basin(game, sea: bool, pts: PackedVector2Array, r: float, near: Dictionary, op: Dictionary) -> String:
	var land = game.land
	var free := _free(game, pts, r, near, {})
	# the level of the water it meets, or a little below the lowest of the ground round it
	var level := INF
	var met := {}
	for k in near:
		var p := _place(land, k)
		if land.is_wet(p):
			var y: float = land.water_at(p)
			met[y] = met.get(y, 0) + 1
		elif near[k][0] > r * 0.8:
			level = minf(level, land.base[k] - LIE * 0.7)
	if not met.is_empty():                   # the lowest of it, and the rest runs down to that
		level = met.keys().min()
		for y in met:
			if sea and land.tide_mark.x > land.DRY and absf(y - land.tide_mark.x) < 0.01:
				level = y
	if level == INF:
		return "There is no land there"
	if met.is_empty() and level > land.WATER - 1.2 and level < land.WATER + 0.45:
		level = land.WATER
	# where a river comes to its edge, the bank is left open for it
	var open := {}
	var next := []
	for k in near:
		var p := _place(land, k)
		if near[k][0] > r * 0.72 and land.is_wet(p) and land.water_at(p) - level < 1.5:
			open[k] = 0
			next.append(k)
	var n := 0
	while n < next.size():
		var k: int = next[n]
		n += 1
		if open[k] < 18:
			for d in [1, -1, land.W, -land.W]:
				if near.has(k + d) and not open.has(k + d) and near[k + d][0] < near[k][0] + 0.15:
					open[k + d] = open[k] + 1
					next.append(k + d)
	var tidal: bool = absf(level - land.tide_mark.x) < 0.01
	var depth := clampf(0.2 * r, 0.8, 2.3) if not sea else clampf(0.24 * r, 1.0, 3.0) if not tidal else 4.6      # still wet when the tide is out
	var rough := _noise(33, clampf(0.55 / r, 0.025, 0.09))
	var fine := _noise(34, 0.17)
	land.ink()
	var points := []
	for k in near:
		var w: float = free[k]
		if w <= 0.0:
			continue
		var p := _place(land, k)
		var q: float = near[k][0] / r + (0.10 if sea else 0.24) * rough.get_noise_2d(p.x, p.y) + 0.04 * fine.get_noise_2d(p.x, p.y)
		var was: float = land.base[k]
		var joins: bool = was < land.water_at(p) - 0.02 and absf(land.water_at(p) - level) < 0.35
		var to := was
		if sea:                                  # a beach shelves slowly
			to = level + lerpf(-depth, 0.8, smoothstep(0.25, 0.95, q) if q < 0.95 else 1.0)
			to = lerpf(to, maxf(was, level + 0.3), smoothstep(0.82, 1.0, q))
		elif q < 0.80:
			to = level - depth * smoothstep(0.80, 0.35, q) * (0.9 + 0.3 * fine.get_noise_2d(p.x, p.y))
		else:
			var s := (q - 0.80) / 0.20
			to = maxf(lerpf(level, was, smoothstep(0.0, 1.0, s)), level + 0.45 * sin(PI * clampf(s * 1.3, 0.0, 1.0)))
		if open.has(k):
			to = lerpf(minf(to, level - 0.5), to, smoothstep(13.0, 18.0, open[k]))
		if joins:
			to = minf(was, to)
		to = minf(_bed(land, p, to, level if not tidal else level - 3.9), maxf(to, was))
		land.base[k] = lerpf(was, to, w)
		if q < 0.93 or joins or open.get(k, 19) < 17 or land.base[k] < land.water(land.table_at(p)) + 0.1:
			land.pool[k] = level
		if sea:
			land.cover(k, land.GROUNDS.sand, smoothstep(1.02, 0.86, q))
		elif not joins:
			var bare := smoothstep(0.90, 0.78, q) * w
			land.mask[k * 4] = int(land.mask[k * 4] * (1.0 - bare))
			land.mask[k * 4 + 2] = int(land.mask[k * 4 + 2] * (1.0 - bare))
		points.append(k)
	if points.is_empty():
		return "The places that come ready made keep their own ground"
	_ease(land, points, free, {})
	_finish(game, points, {}, op)
	if not sea:
		_waterside(game, points, near, r, op)
	return ""


## Fill it in again.
static func _dry(game, pts: PackedVector2Array, r: float, near: Dictionary, op: Dictionary) -> String:
	var land = game.land
	var free := _free(game, pts, r, near, {})
	var sum := 0.0
	var count := 0
	var under := 0
	for k in near:
		var y: float = land.water_at(_place(land, k))
		if land.base[k] < y - 0.02:
			under += 1
		elif near[k][0] > r * 0.7:
			sum += land.base[k]
			count += 1
	if under == 0:
		return "It is dry already"
	var rough := _noise(35, 0.05)
	var points := []
	for k in near:
		var w: float = free[k]
		if w <= 0.0:
			continue
		var p := _place(land, k)
		var y: float = land.water_at(p)
		if land.base[k] < y + 0.7:
			var s: float = smoothstep(1.0, 0.72, near[k][0] / r) * w
			var to := maxf(sum / count if count > 0 else y + 0.7, y + 0.6) + 0.35 * rough.get_noise_2d(p.x, p.y)
			land.base[k] = lerpf(land.base[k], maxf(to, land.base[k]), s)
			land.cover(k, land.GROUNDS.grass, s)
			if s > 0.999 and land.painted and land.base[k] > land.water(land.table_at(p)) + 0.3:
				land.pool[k] = land.DRY
		points.append(k)
	_finish(game, points, {}, op)
	return ""


## Show what has been done, take away what now stands in the water, and carry the track over.
static func _finish(game, points: Array, spans: Dictionary, op: Dictionary) -> void:
	var land = game.land
	var scenery = game.scenery
	if land.painted:
		land.wet_ink = true
	for k in points:
		land._settle(k)
	var laid := false
	for e in spans:
		var edge: Dictionary = game.plan.edges[e]
		op.spans[e] = [edge.up, edge.span]
		edge.span = spans[e]
		if edge.up.is_empty():
			edge.up = PackedFloat32Array()
			edge.up.resize(edge.pts.size())
		laid = laid or edge.laid
	var area := Rect2(_place(land, points[0]), Vector2.ZERO)
	for k in points:
		area = area.expand(_place(land, k))
	op.area = area.grow(18.0)
	if laid:
		land.relay_in(op.area, game.plan)
	var touched := {}
	var tables := {}
	for k in points:
		touched[k] = true
		tables[land.table_at(_place(land, k))] = true
	op.tables = tables.keys()
	var deeper: bool = land.deep != op.land.deep
	scenery.loading = true
	for i in scenery.items.values():
		var p := Vector2(i.x, i.z)
		if touched.has(land.point(p)) and land.base[land.point(p)] < land.water_at(p) + 0.15:
			var spec: Dictionary = scenery.KINDS[i.kind]
			if not (spec.has("float") or spec.has("above") or spec.has("snap")) and (spec.get("many", false) or spec.box[0] <= 1.5 and spec.box[2] - spec.box[1] <= 3.0):
				op.items.append(i.duplicate(true))
				scenery.remove(i.id)
	scenery.loading = false
	_show(game, tables.keys(), deeper)
	if not spans.is_empty():
		game.works.touch(spans.keys())
	if not op.items.is_empty():
		scenery.sorted.clear()
		scenery.replant()
	scenery.settle()


static func _show(game, tables: Array, deeper: bool) -> void:
	var land = game.land
	land.push()
	land.solidify()
	if deeper:
		for m in land.fitted:
			land.fit(m)
		game._tables_changed()
	else:
		game.boards.reflow(tables)


static func undo(game, op: Dictionary) -> void:
	var land = game.land
	var scenery = game.scenery
	scenery.loading = true
	for id in op.ids:
		if scenery.items.has(id):
			scenery.remove(id)
	scenery.loading = false
	for e in op.get("spans", {}):
		game.plan.edges[e].up = op.spans[e][0]
		game.plan.edges[e].span = op.spans[e][1]
	var deeper: bool = land.deep != op.land.deep
	land.put_back(op.land)
	if op.has("area"):
		land.relay_in(op.area, game.plan)
		_show(game, op.tables, deeper)
	else:
		land.push()
	if not op.get("spans", {}).is_empty():
		game.works.touch(op.spans.keys())
	scenery.loading = true
	for i in op.items:
		scenery.add(i.kind, i.x, i.z, i.turn, i)
	scenery.loading = false
	scenery.sorted.clear()
	scenery.replant()
	scenery.settle()


# --- what grows -----------------------------------------------------------

## Is there room for something to grow here? `others` are the things near by.
static func _room(game, others: Array, p: Vector2, clear: float) -> bool:
	var land = game.land
	if not land.on_board(p, 1.6) or land.at(p.x, p.y) < land.water_at(p) + 0.2 or game.hidden(p) or not game.plan.nearest(p, 2.8 + clear).is_empty():
		return false
	if Vector2(land.at(p.x + 1.0, p.y) - land.at(p.x - 1.0, p.y), land.at(p.x, p.y + 1.0) - land.at(p.x, p.y - 1.0)).length() > 3.4:
		return false
	for i in others:
		var box: Array = game.scenery.KINDS[i.kind].box
		if game.scenery.KINDS[i.kind].has("over"):
			continue
		var q: Vector2 = game.scenery.local(i, p)
		if absf(q.x) < box[0] + clear and q.y > box[1] - clear and q.y < box[2] + clear:
			return false
	for lane in game.scenery.lanes():
		for q in lane:
			if absf(q.x - p.x) < 4.0 and absf(q.y - p.y) < 4.0:
				return false
	return true


static func _about(game, near: Dictionary) -> Array:
	var land = game.land
	var area := Rect2(_place(land, near.keys()[0]), Vector2.ZERO)
	for k in near:
		area = area.expand(_place(land, k))
	area = area.grow(4.0)
	return game.scenery.items.values().filter(func(i): return area.grow(maxf(game.scenery.KINDS[i.kind].box[0], game.scenery.KINDS[i.kind].box[2])).has_point(Vector2(i.x, i.z)))


static func _theirs(game, near: Dictionary) -> Dictionary:
	var out := {}
	for k in near:
		var b: Vector2i = game.land.table_at(_place(game.land, k))
		if not out.has(b):
			out[b] = Outline.made(game, b)
	return out


static func _grow(game, kind: String, p: Vector2, scale: float, op: Dictionary, others: Array) -> void:
	var tint := Color(randf_range(0.85, 1.2), randf_range(0.88, 1.15), randf_range(0.8, 1.08))
	var i: Dictionary = game.scenery.add(kind, p.x, p.y, randf() * TAU, {"scale": scale, "tint": tint} if kind.begins_with("tree") else {"scale": scale} if kind in ["bush", "weeds"] else {})
	op.ids.append(i.id)
	others.append(i)


## Bulrushes in the shallows, and a willow or a bush on the bank, here and there.
static func _waterside(game, points: Array, near: Dictionary, r: float, op: Dictionary) -> void:
	var land = game.land
	var others := _about(game, near)
	var before: int = op.ids.size()
	game.scenery.loading = true
	var reeds := clampi(points.size() / 900, 1, 9)
	var banks := clampi(points.size() / 420, 2, 24)
	for turn in 900:
		if reeds <= 0 and banks <= 0:
			break
		var k: int = points.pick_random()
		var p := _place(land, k)
		var over: float = land.at(p.x, p.y) - land.water_at(p)
		if reeds > 0 and absf(over + 0.15) < 0.14 and land.on_board(p, 2.0) and game.plan.nearest(p, 5.0).is_empty() and others.all(func(i): return Vector2(i.x, i.z).distance_to(p) > 2.2):
			_grow(game, "reeds", p, 1.0, op, others)
			reeds -= 1
		elif banks > 0 and over > 0.3 and near[k][0] > r * 0.75 and _room(game, others, p, 1.6):
			_grow(game, ["bush", "weeds", "tree5", "weeds", "tree1"].pick_random(), p, randf_range(0.65, 1.0), op, others)
			banks -= 1
	game.scenery.loading = false
	if op.ids.size() > before:
		game.scenery.sorted.clear()
		game.scenery.replant()


## Trees close together, thinning to young ones, bushes and weeds at the edge, over a floor of leaves or needles.
static func _wood(game, pines: bool, r: float, near: Dictionary, op: Dictionary) -> String:
	var land = game.land
	var others := _about(game, near)
	var theirs := _theirs(game, near)
	var rough := _noise(36, 0.07)
	var cells := {}
	var gap := 4.3 if pines else 4.9
	game.scenery.loading = true
	for k in near:
		var p := _place(land, k)
		var c := Vector2i((p / gap).floor())
		if cells.has(c):
			continue
		cells[c] = true
		p = (Vector2(c) + Vector2(randf_range(0.15, 0.85), randf_range(0.15, 0.85))) * gap
		var at: int = land.point(p)
		if not near.has(at) or theirs.get(land.table_at(p), false):
			continue
		var q: float = near[at][0] / r
		if q > 0.97:
			continue
		var kind: String
		var luck := randf()
		if q > 0.84 or q > 0.7 and luck < 0.3:
			kind = "bush" if randf() < 0.55 else "weeds"
		elif pines:
			kind = "tree6" if luck < 0.82 else "tree2" if luck < 0.93 else "tree3"
		else:
			kind = "tree0" if luck < 0.44 else "tree1" if luck < 0.68 else "tree3" if luck < 0.90 else "tree2"
		if _room(game, others, p, 1.0 if kind in ["bush", "weeds"] else 2.0):
			_grow(game, kind, p, randf_range(0.6, 1.1) if kind in ["bush", "weeds"] else randf_range(0.68, 1.15) * lerpf(1.0, 0.8, smoothstep(0.5, 0.85, q)), op, others)
	game.scenery.loading = false
	if op.ids.is_empty():
		return "There is no room for trees there"
	land.ink()
	for k in near:
		var p := _place(land, k)
		if theirs.get(land.table_at(p), false) or land.is_wet(p):
			continue
		var much := smoothstep(0.95, 0.6, near[k][0] / r) * clampf(0.75 + 0.8 * rough.get_noise_2d(p.x, p.y), 0.0, 1.0)
		var was: int = land.mask[k * 4 + 2]       # paths and yards stay as they are
		if was < 60:
			land.cover(k, land.GROUNDS.moss, much)
	land.push()
	game.scenery.sorted.clear()
	game.scenery.replant()
	return ""


static func _clear(game, r: float, near: Dictionary, op: Dictionary) -> String:
	var land = game.land
	var theirs := _theirs(game, near)
	game.scenery.loading = true
	for i in game.scenery.items.values():
		var p := Vector2(i.x, i.z)
		if game.scenery.KINDS[i.kind].get("many", false) and near.has(land.point(p)) and land.on_board(p) and not theirs.get(land.table_at(p), false):
			op.items.append(i.duplicate(true))
			game.scenery.remove(i.id)
	game.scenery.loading = false
	if op.items.is_empty():
		return "There is nothing growing there"
	if land.painted:
		for k in near:
			if land.kind[k * 4 + 2] > 0:
				var much := smoothstep(1.0, 0.7, near[k][0] / r)
				land.mask[k * 4] = int(lerpf(land.mask[k * 4], 255.0, much * land.kind[k * 4 + 2] / 255.0))
				land.kind[k * 4 + 2] = int(land.kind[k * 4 + 2] * (1.0 - much))
		land.wet_ink = true
	land.push()
	game.scenery.sorted.clear()
	game.scenery.replant()
	return ""
