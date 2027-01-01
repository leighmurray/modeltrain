extends RefCounted
## The mountain: a table north of the river valley, where the river rises. The branch to the mill goes on
## to a village at the foot, climbs a loop of stone arches that crosses over itself, as at Brusio, goes round
## the head of the valley and over a viaduct into the cliff, as at the Landwasser, turns one and a quarter
## times inside the mountain, showing itself once on a ledge, and comes out at a station high on its shoulder.

const TrackPlan = preload("res://scripts/track.gd")
const Bridges = preload("res://scripts/bridges.gd")
const Tunnels = preload("res://scripts/tunnels.gd")
const Harbour = preload("res://scripts/harbour.gd")
const Alpine = preload("res://scripts/alpine.gd")
const PLACE := Vector2i(1, -1)
const FOOT := "FELLFOOT"
const TOP := "STORMFELL"
const LOW := -5.8                        # the level of the mill branch
const STEEP := 0.041
const PEAK := Vector2(271, -152)
const HIGH := 57.0
const RIVER := [Vector2(206, -52), Vector2(204, -66), Vector2(203, -84), Vector2(208, -102), Vector2(222, -116), Vector2(236, -126)]


static func why_not(game) -> String:
	if PLACE in game.land.boards:
		return "There is already a table where the mountain would go"
	if not Harbour.VALLEY in game.land.boards:
		return "The mountain joins on to the line by the mill, so the harbour has to come first"
	if not PLACE in game.land.free_places():
		return "There are too many tables to add the mountain as well"
	if _start(game).is_empty():
		return "The line by the mill is not where the mountain line would join it"
	return ""


## The loose end of the mill branch, as the end of a piece of track being laid, or {}.
static func _start(game) -> Dictionary:
	for end in game.plan.open_ends():
		var p: Vector2 = game.plan.end_pos(end)
		if p.distance_to(Vector2(160, -46)) < 1.0 and absf(game.plan.end_up(end) - LOW) < 0.1:
			return {"at": p, "end": end, "up": LOW}
	return {}


## The line from the mill to the top: [points, heights, where each part begins].
static func line() -> Array:
	var pts := PackedVector2Array([Vector2(160, -46), Vector2(160, -101)])
	pts.append_array(Harbour._bend(Vector2(193, -101), 33.0, PI, PI * 2.5))           # three quarters of a circle, and over itself
	pts.append(Vector2(160, -68))
	pts.append_array(Harbour._bend(Vector2(160, -101), 33.0, PI / 2.0, PI))
	pts.append(Vector2(127, -147))
	pts.append_array(Harbour._bend(Vector2(160, -147), 33.0, PI, PI * 1.5))
	pts.append(Vector2(275, -180))
	pts.append_array(Harbour._bend(Vector2(275, -148), 32.0, -PI / 2.0, PI * 2.0))    # one and a quarter turns in the dark
	pts.append(Vector2(307, -76))
	pts = TrackPlan.even(pts)
	var l := TrackPlan.measure(pts)
	return [pts, TrackPlan.climb(pts, [[44.0, LOW], [l - 59.0, LOW + STEEP * (l - 103.0)]])]


static func _river(p: Vector2) -> float:
	var best := INF
	for i in RIVER.size() - 1:
		best = minf(best, p.distance_to(Geometry2D.get_closest_point_to_segment(p, RIVER[i], RIVER[i + 1])))
	return best


static func _between(d: float, marks: Array) -> float:
	for i in marks.size() - 1:
		if d < marks[i + 1][0]:
			return lerpf(marks[i][1], marks[i + 1][1], lerpf(inverse_lerp(marks[i][0], marks[i + 1][0], maxf(d, marks[i][0])), smoothstep(marks[i][0], marks[i + 1][0], d), 0.3))
	return marks[-1][1]


## The land before the railway came.
static func height(p: Vector2, n: FastNoiseLite) -> float:
	var rough := n.get_noise_2d(p.x, p.y)
	var fine := n.get_noise_2d(p.x * 3.7 + 50.0, p.y * 3.7)
	# the valley floor, rising to the west and round its head
	var wet := _river(p) + 2.0 * fine
	var h := LOW + 0.35 + 0.5 * rough + 0.9 * smoothstep(8.0, 30.0, wet)
	h += 8.0 * smoothstep(154.0, 126.0, p.x + 5.0 * rough) * smoothstep(-66.0, -110.0, p.y)
	h += (13.5 + 5.0 * rough) * smoothstep(-140.0, -176.0, p.y + 6.0 * rough)
	# the gorge that the second viaduct strides across
	var gorge := absf(p.x - 203.0 + 0.1 * (p.y + 150.0)) + 7.0 * fine
	h = lerpf(h, minf(h, -2.5 + 1.5 * fine + 0.05 * absf(p.y + 190.0)), smoothstep(32.0, 17.0, gorge) * smoothstep(-128.0, -142.0, p.y))
	# the mountain: a horn with flat faces that meet in sharp ridges, leaning a little, on broad shoulders
	var q := p - PEAK
	var facet := 0.0
	for d in [Vector2(0.30, 0.954), Vector2(-0.89, 0.46), Vector2(-0.62, -0.78), Vector2(0.64, -0.77), Vector2(0.97, 0.24)]:
		facet = maxf(facet, q.dot(d))
	var r := lerpf(q.length(), facet * 1.12, smoothstep(40.0, 24.0, q.length()) * 0.9) * (1.0 + 0.16 * rough) - 1.5 * absf(fine)
	var crag := absf(n.get_noise_2d(p.x * 5.0 + 9.0, p.y * 5.0)) * 3.4 + absf(n.get_noise_2d(p.x * 11.0, p.y * 11.0 + 70.0)) * 1.6       # gullies and buttresses
	var horn := _between(r, [[0.0, HIGH], [5.0, 49.0], [13.0, 42.0], [22.0, 38.0], [35.0, 35.0], [41.0, 30.0], [47.0, 13.0], [55.0, 3.0], [66.0, -9.0]])
	horn -= crag * smoothstep(0.0, 8.0, r) * smoothstep(60.0, 44.0, r)
	# the gully that the stream comes down
	var gully := INF
	for i in Alpine.FALL.size() - 1:
		gully = minf(gully, p.distance_to(Geometry2D.get_closest_point_to_segment(p, Alpine.FALL[i], Alpine.FALL[i + 1])))
	horn -= 3.2 * smoothstep(4.5, 0.8, gully)
	# the east shoulder, where the top station is
	var ridge := p.distance_to(Geometry2D.get_closest_point_to_segment(p, Vector2(313, -146), Vector2(318, -76)))
	var shoulder := _between(ridge + 6.0 * rough + 2.0 * fine, [[0.0, 27.5], [15.0, 26.0], [22.0, 17.0], [34.0, 7.0], [48.0, 0.0], [66.0, -9.0]]) - crag * 0.7 * smoothstep(13.0, 19.0, ridge)
	h = maxf(h, maxf(horn, shoulder))
	if wet < 5.0 and p.y > -130.0:
		h = lerpf(Harbour.WATER - 1.6, h, smoothstep(2.2, 5.0, wet))
	return h


## Shape the whole table, and make room in it for the line: covered where it is in the dark, clear where it is not.
static func shape(land, b: Vector2i) -> void:
	var n := FastNoiseLite.new()
	n.seed = 19
	n.frequency = 0.02
	var o: Vector2i = (b - land.low) * Vector2i(land.ACROSS, land.DEEP)
	var corner: Vector2 = land.rect(b).position
	var W: int = land.W
	var A: int = land.ACROSS
	var D: int = land.DEEP
	var G: float = land.STEP
	var south: bool = b + Vector2i.DOWN in land.boards
	var h := PackedFloat32Array()
	h.resize((A + 1) * (D + 1))
	for j in D + 1:
		for i in A + 1:
			h[j * (A + 1) + i] = height(corner + Vector2(i, j) * G, n)
	var way := line()
	var pts: PackedVector2Array = way[0]
	var ups: PackedFloat32Array = way[1]
	var l := TrackPlan.measure(pts)
	var want := {}                        # cell -> [nearest so far, what it must be at least, at most]
	for k in range(0, pts.size(), 5):
		var d := l * k / (pts.size() - 1)
		var dark := in_dark(d, l)
		var ledge := dark < 0.0 and d > l - 72.0 - 251.3 and d < l - 52.0       # open to the front, with nothing in the way of the view
		var reach := 9.0 if not ledge else 19.0
		var half := 12 if not ledge else 25
		var p := pts[k]
		var c := Vector2i(((p - corner) / G).round())
		for y in range(maxi(c.y - half, 0), mini(c.y + half + 1, D + 1)):
			for x in range(maxi(c.x - half, 0), mini(c.x + half + 1, A + 1)):
				var far: float = (corner + Vector2(x, y) * G).distance_to(p)
				if far > reach:
					continue
				var at := y * (A + 1) + x
				if ledge:
					var out: float = (corner + Vector2(x, y) * G).distance_to(Vector2(275, -148)) - 32.0
					if out > 0.0:
						h[at] = minf(h[at], ups[k] - 0.4 - maxf(0.0, out - 4.5) * 1.1)
						continue
				var w := smoothstep(9.0, 3.5, far)
				if dark > 0.0:
					h[at] = maxf(h[at], lerpf(h[at], ups[k] + 9.4 + 2.0 * minf(dark, 1.0), w))
				elif dark < 0.0 and h[at] > ups[k] - 0.4:
					h[at] = lerpf(h[at], ups[k] - 0.4, w)
	for j in D + 1:
		for i in A + 1:
			if south and j == D:
				continue                       # the seam belongs to the valley
			var k := (o.y + j) * W + o.x + i
			var v := h[j * (A + 1) + i]
			if south:
				v = lerpf(land.base[(o.y + D) * W + o.x + i], v, smoothstep(0.0, 26.0, D - j))
			land.base[k] = maxf(v, Harbour.FLOOR + 0.2)
	for j in D + 1:
		for i in A + 1:
			var k := (o.y + j) * W + o.x + i
			var east: float = land.base[mini(k + 1, land.base.size() - 1)] - land.base[k] if i < A else 0.0
			var down: float = land.base[k + W] - land.base[k] if j < D else 0.0
			var steep := Vector2(east, down).length() / G
			var bare := clampf(smoothstep(0.7, 1.2, steep) + smoothstep(25.0, 31.0, land.base[k] + 5.0 * n.get_noise_2d(i * 3.0, j * 3.0)), 0.0, 1.0)
			land.mask[k * 4] = int(255.0 * (1.0 - bare))
			land.mask[k * 4 + 1] = int(255.0 * bare)
			land.mask[k * 4 + 2] = 0


## Above 0 where the line is inside the mountain, below it where it must be in the open; by how far along.
static func in_dark(d: float, l: float) -> float:
	var turn := l - 72.0 - 251.3           # where the spiral begins
	var best := -1.0
	for run in [[turn - 34.0, turn + 91.0], [turn + 137.0, l - 51.0]]:
		if d > run[0] and d < run[1]:
			best = minf(d - run[0], run[1] - d) / 8.0
	return best


static func build(game) -> void:
	var land = game.land
	land.deep[PLACE] = [Harbour.FLOOR, Harbour.WATER, "alpine"]
	land.change(land.boards + [PLACE], PLACE, "mountain")
	game._press_in()
	game._tables_changed()
	game.scenery.loading = true
	var way := line()
	var span := Bridges.needed(way[0], way[1], land)
	span = Tunnels.mark(span, way[0], way[1], land)
	game.builder.lay(way[0], _start(game), {}, way[1], span)
	_furnish(game)
	game.scenery.loading = false
	game.scenery.sorted.clear()
	game.scenery.settle()
	game.scenery.replant()
	game.builder.undos.clear()


static func _furnish(game) -> void:
	var land = game.land
	var r := RandomNumberGenerator.new()
	r.seed = 31
	Harbour._beside(game, "halt", Vector2(156, -80), FOOT)
	Harbour._beside(game, "halt", Vector2(311, -101), TOP)
	# the village, with its church inside the loop so that every train goes round it
	for q in [["alpine_church", 187, -105, 0.35], ["chalet", 171, -93, 0.25], ["chalet", 177, -80, -0.15], ["chalet", 175, -118, 0.5], ["chalet", 192, -122, -0.2],
			["chalet", 143, -82, 0.1], ["chalet", 141, -99, 0.35], ["chalet", 145, -118, -0.1], ["chalet", 152, -147, 0.3], ["hay_barn", 166, -160, 0.5], ["hay_barn", 143, -163, -0.4], ["hay_barn", 226, -84, 0.6],
			["hay_barn", 262, -84, -0.3], ["chalet", 325, -94, -0.35], ["hay_barn", 334, -116, 0.8], ["mountain_hut", 247, -160, 0.15]]:
		Harbour._put(game, q[0], q[1], q[2], q[3])
	var a := Vector2(171, -143)
	var b := Vector2(238, -149)
	var way := -(b - a).angle()
	Harbour._put(game, "cable_station", a.x, a.y, way)
	Harbour._put(game, "cable_station", b.x, b.y, way + PI)
	Alpine.clear_ropes(game)
	game.scenery.add("summit_cross", PEAK.x, PEAK.y, 0.4)
	for row in [[Vector2(163, -82), Vector2(171, -98), 1.6], [Vector2(171, -98), Vector2(184, -113), 1.5], [Vector2(177, -86), Vector2(166, -92), 1.3], [Vector2(151, -86), Vector2(143, -92), 1.4], [Vector2(143, -92), Vector2(146, -126), 1.3], [Vector2(146, -126), Vector2(166, -142), 1.3], [Vector2(312, -96), Vector2(322, -99), 1.4]]:
		land.pave(row[0], row[1], row[2])
	for q in [["bench", 163.6, -98, 0.0], ["bench", 318, -107, 1.2], ["figure1", 185, -113.5, 0.5], ["figure2", 183.6, -114.2, 2.1], ["figure1", 240, -156, 1.0], ["figure2", 243.5, -155, 4.0], ["figure2", 320, -99.5, 0.4], ["bicycle", 167, -96, 0.6], ["churns", 147.5, -94, 0.2],
			["cow", 158, -152, 0.4], ["cow", 163, -155, 2.3], ["cow", 156, -159, 4.0], ["cow", 172, -163, 1.2], ["cow", 231, -76, 0.6], ["cow", 238, -80, 3.0], ["sheep", 331, -106, 0.3], ["sheep", 334, -103, 2.0], ["sheep", 329, -110, 4.1], ["sheep", 337, -109, 1.1]]:
		Harbour._put(game, q[0], q[1], q[2], q[3])
	# fir woods up to where the rock begins, thickest under the cliffs
	for clump in 105:
		var c := Vector2(r.randf_range(126, 361), r.randf_range(-184, -66))
		for k in r.randi_range(2, 6):
			_plant(game, r, "tree2" if r.randf() < 0.86 else "tree3", c + Vector2(r.randfn(0, 5), r.randfn(0, 5)), r.randf_range(0.5, 0.85))
	for k in 90:
		_plant(game, r, "bush" if k % 3 == 0 else "weeds", Vector2(r.randf_range(126, 361), r.randf_range(-184, -66)), 0.7)
	land.push()
	land.solidify()


static func _plant(game, r: RandomNumberGenerator, kind: String, p: Vector2, scale: float) -> void:
	var land = game.land
	var small := kind in ["bush", "weeds"]
	if not land.on_board(p, 3.0) or not game.plan.nearest(p, 3.2 if small else 5.0).is_empty() or game.scenery.under(p, 0.6 if small else 1.8) >= 0:
		return
	var y: float = land.at(p.x, p.y)
	var steep := Vector2(land.at(p.x + 1.5, p.y) - land.at(p.x - 1.5, p.y), land.at(p.x, p.y + 1.5) - land.at(p.x, p.y - 1.5)).length() / 3.0
	if y < land.water(PLACE) + 0.5 or y > 27.0 or steep > 0.85 or p.distance_to(Vector2(187, -105)) < 11.0 or game.hidden(p):
		return
	if not small and p.distance_to(Vector2(265, -113)) < 18.0:             # nor in front of the ledge
		return
	if not small and absf(p.x - 200.0) < 42.0 and absf(p.y + 145.0) < 6.0:      # the way of the cable cars
		return
	game.scenery.add(kind, p.x, p.y, r.randf() * TAU, {"scale": scale, "tint": Color(r.randf_range(0.85, 1.15), r.randf_range(0.85, 1.1), r.randf_range(0.8, 1.05))})


## A train in the red of the mountain lines, at the foot of the climb.
static func trains(game) -> void:
	var hit: Array = game.plan.nearest(Vector2(160, -74), 1.0, 1 << 30, -1, LOW)
	var way: int = 1 if game.plan.heading(hit[1], hit[2]).y < 0.0 else -1
	game._add_train([["loco", 63, "7a1410"], ["coach", 9, "7a1410"], ["coach", 10, "7a1410"]], hit[1], way, hit[2] + 18.0 if way > 0 else game.plan.edges[hit[1]].len - hit[2] + 18.0)
	game.railway.trains[-1].cars[0].crew = true
