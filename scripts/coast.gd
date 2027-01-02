extends RefCounted
## The tidal coast, south of Elderwick. A branch leaves the quay, runs through a headland and out over the sands on a low
## bank of stones to an island with a castle on it. The bank is like the one that goes out to Nordstrandischmoor, the island
## like St Michael's Mount, and the refuge on legs like the one on the way to Lindisfarne. `tide.gd` moves the sea.

const TrackPlan = preload("res://scripts/track.gd")
const Bridges = preload("res://scripts/bridges.gd")
const Tunnels = preload("res://scripts/tunnels.gd")
const Harbour = preload("res://scripts/harbour.gd")
const PIER := Vector3(6.3, 121.9, 0.67)          # where, and which way it is turned
const BERTH := Vector3(5.6, 116.6, 0.72)         # the fishing boat that lies at it
const PLACE := Vector2i(0, 1)
const NAME := "SEALHOLM"
const LOW := -8.7             # the sea at its lowest and highest
const HIGH := -5.95
const LEVEL := -7.15          # of the line on the bank: its rails are covered when the tide is in
const HALT := -5.2
const ISLE := Vector2(-52, 133)
const WIDE := Vector2(47, 33)
const SHORE := Vector2(97, 172)          # where the bank begins and ends
const LANDING := Vector2(-26, 160)
const CASTLE := Vector2(-58, 124)


static func why_not(game) -> String:
	if PLACE in game.land.boards:
		return "There is already a table where the coast would go"
	if not Harbour.PORT in game.land.boards:
		return "The coast joins on to the harbour line, so that has to come first"
	if not PLACE in game.land.free_places():
		return "There are too many tables to add the coast as well"
	if _start(game).is_empty():
		return "The line along the quay is not where the coast line would leave it"
	return ""


static func _start(game) -> Dictionary:
	var hit: Array = game.plan.nearest(Vector2(194, 172), 1.0, 1 << 30, -1, Harbour.QUAY)       # off the line to the container dock, if that is there
	if hit.is_empty() or absf(game.plan.heading(hit[1], hit[2]).x) < 0.99:
		hit = game.plan.nearest(Vector2(201.5, 172), 1.0, 1 << 30, -1, Harbour.QUAY)
	if hit.is_empty() or hit[2] < 1.0 or hit[2] > game.plan.edges[hit[1]].len - 1.0:
		return {}
	return {"at": hit[3], "edge": hit[1], "along": hit[2], "up": Harbour.QUAY}


## The line out to the island: [points, heights].
static func line(from: Vector2) -> Array:
	var pts := PackedVector2Array([from, SHORE])
	pts.append_array(TrackPlan.curve(SHORE, Vector2.LEFT, LANDING, Vector2.LEFT).slice(1))
	pts.append(Vector2(-97, LANDING.y))
	pts = TrackPlan.even(pts)
	var l := TrackPlan.measure(pts)
	var out := from.x - SHORE.x
	var isle := l - 71.0
	return [pts, TrackPlan.climb(pts, [[out + 2.0, Harbour.QUAY], [out + 44.0, LEVEL], [isle - 42.0, LEVEL], [isle + 12.0, HALT]])]


## How far out to sea from the mainland, negative on it: cliffs along the north, and a headland to the east.
static func _off(p: Vector2, rough: float) -> float:
	var north := p.y - 77.0 - 3.0 * sin(p.x * 0.06) - 5.0 * rough - 5.0 * smoothstep(20.0, -110.0, p.x)
	var east := 103.0 + 5.0 * rough + 2.5 * sin(p.y * 0.11) - p.x
	return minf(north, east)


static func height(p: Vector2, n: FastNoiseLite) -> float:
	var rough := n.get_noise_2d(p.x, p.y)
	var off := _off(p, rough)
	var sand := -7.5 - 0.82 * smoothstep(0.0, 45.0, off) + 0.45 * n.get_noise_2d(p.x * 0.6 + 40.0, p.y * 1.5)
	var gut := absf(p.x - 30.0 - 16.0 * sin(p.y * 0.045) - 7.0 * rough)              # a channel that never dries
	sand -= 1.9 * smoothstep(14.0, 3.0, gut)
	sand -= 1.7 * smoothstep(-66.0, -118.0, p.x) + 1.1 * smoothstep(183.0, 193.0, p.y)
	var q := (p - ISLE) / WIDE
	var u := q.length() + 0.16 * rough
	if u < 1.25:
		var isle := lerpf(-7.4, -4.9, smoothstep(1.16, 0.94, u))
		isle += 12.6 * smoothstep(0.86, 0.2, u) * (1.0 + 0.10 * rough)
		if p.y > 149.0:                     # a shelf for the line and the village
			isle = minf(isle, lerpf(isle, -4.9, smoothstep(147.0, 153.0, p.y)))
		sand = lerpf(sand, isle, smoothstep(1.25, 1.05, u))
	var top := 2.6 + 1.6 * rough + 1.4 * smoothstep(104.0, 120.0, p.x)
	return lerpf(top, sand, smoothstep(-1.2, 2.4, off))


static func shape(land, b: Vector2i) -> void:
	var n := FastNoiseLite.new()
	n.seed = 23
	n.frequency = 0.022
	var o: Vector2i = (b - land.low) * Vector2i(land.ACROSS, land.DEEP)
	var W: int = land.W
	var A: int = land.ACROSS
	var D: int = land.DEEP
	var corner: Vector2 = land.rect(b).position
	# the headland goes on over the edge of the harbour's table, high enough for a tunnel
	for j in D + 1:
		for i in 52:
			var k: int = (o.y + j) * W + o.x + A + i
			if o.x + A + i < W:
				var p: Vector2 = corner + Vector2(A + i, j) * land.STEP
				var w := smoothstep(16.0, 8.0, absf(p.y - SHORE.y)) * smoothstep(154.0, 147.0, p.x)
				land.base[k] = maxf(land.base[k], lerpf(land.base[k], 4.4, w))
	for j in D + 1:
		for i in A + 1:
			if j == 0 or i == A:
				continue                       # those seams belong to Elderwick and the harbour
			var k: int = (o.y + j) * W + o.x + i
			var p: Vector2 = corner + Vector2(i, j) * land.STEP
			var h := height(p, n)
			h = lerpf(land.base[o.y * W + o.x + i], h, smoothstep(0.0, 11.0, j))
			h = lerpf(land.base[(o.y + j) * W + o.x + A], h, smoothstep(0.0, 24.0, A - i))
			var w := smoothstep(13.0, 7.0, absf(p.y - SHORE.y)) * smoothstep(105.5, 108.5, p.x)
			h = maxf(h, lerpf(h, 4.4, w))
			land.base[k] = maxf(h, Harbour.FLOOR + 0.2)
			var wet := smoothstep(-5.0, -5.5, h)
			land.mask[k * 4] = int(255.0 * (1.0 - wet))
			land.mask[k * 4 + 1] = 0
			land.mask[k * 4 + 2] = 0


static func build(game) -> void:
	var land = game.land
	land.deep[PLACE] = [Harbour.FLOOR, HIGH, "tidal"]
	land.change(land.boards + [PLACE], PLACE, "coast")
	game._press_in()
	game._tables_changed()
	game.scenery.loading = true
	var a := _start(game)
	var way := line(a.at)
	var span := Bridges.needed(way[0], way[1], land)
	for i in way[0].size():                  # the bank is a bank all the way, whatever the sands do beneath it
		if way[0][i].x < 104.0 and not span.is_empty():
			span[i] = 0
	span = Tunnels.mark(span, way[0], way[1], land)
	game.builder.lay(way[0], a, {}, way[1], span)
	_furnish(game, way)
	game.scenery.loading = false
	game.scenery.sorted.clear()
	game.scenery.settle()
	game.scenery.replant()
	game.builder.undos.clear()


static func _furnish(game, way: Array) -> void:
	var land = game.land
	var r := RandomNumberGenerator.new()
	r.seed = 61
	for p: Vector2 in way[0]:                # the stones that the bank is made of
		if p.x < 101.0 and p.x > -24.0 and r.randf() < 0.12:
			land.paint(p, 5.2, "rock")
	Harbour._beside(game, "halt", Vector2(-58, LANDING.y - 4.0), NAME)
	for q in [["castle", CASTLE.x, CASTLE.y, 0.0], ["house_white", -24, 146, -0.25], ["house_white", -33.5, 150, -0.12], ["inn", -82, 150, 0.2], ["net_loft", -18, 137, -0.9], ["refuge_box", 38, 160.4, 0.0]]:
		Harbour._put(game, q[0], q[1], q[2], q[3])
	# a pier, curving out to shelter the boats
	game.scenery.add("pier", PIER.x, PIER.y, PIER.z)
	for q in [["fishing_boat", BERTH.x, BERTH.y, BERTH.z], ["rowing_boat", -2, 124, 0.7], ["rowing_boat", -6.5, 120.5, 1.1], ["fishing_boat", 66, 108, 0.5], ["rowing_boat", 83, 122, 2.1], ["buoy", 50, 135, 0.0], ["buoy", -108, 176, 0.0]]:
		game.scenery.add(q[0], q[1], q[2], q[3])
	for q in [[-2, 180, 0.4], [4, 183, 2.6], [10, 178.5, 1.2], [-5, 185, 3.6]]:
		game.scenery.add("seal", q[0], q[1], q[2])
	for x in range(-8, 92, 10):              # withies to show the way when it is covered
		var hit: Array = game.plan.nearest(Vector2(x, 166), 9.0, 1 << 30, -1, LEVEL)
		if not hit.is_empty():
			var side: Vector2 = game.plan.heading(hit[1], hit[2]).orthogonal()
			var p: Vector2 = hit[3] + side * (3.6 if side.y > 0.0 else -3.6)
			game.scenery.add("withy", p.x, p.y, r.randf() * TAU)
	land.pave(Vector2(-80, 154.6), Vector2(-20, 153.6), 1.5)
	land.pave(Vector2(-20, 153.6), Vector2(-12, 137), 1.5)
	for row in [[Vector2(-66, 153), Vector2(-76, 143)], [Vector2(-76, 143), Vector2(-60, 137)], [Vector2(-60, 137), Vector2(-46, 133)], [Vector2(-46, 133), Vector2(-50, 128)]]:
		land.pave(row[0], row[1], 1.1)        # the path that winds up to the castle
	for q in [["lobster_pots", -14, 141, 0.4], ["barrels", -15.5, 143.2, 1.0], ["crates", -12.5, 139, 0.0], ["bench", -45, 152.6, 0.0], ["phone_box", -39, 152.3, 0.0], ["figure1", -42, 154.6, 0.3], ["figure2", -70, 154.3, 2.0], ["figure0", -16, 145.4, 1.0],
			["bench", 20, 71.4, 0.0], ["bench", -40, 71.6, 0.0], ["figure2", 23, 71.8, -1.4], ["figure1", -60, 71, -1.6], ["sheep", 70, 70, 0.4], ["sheep", 74, 71, 2.0], ["sheep", 66, 69.4, 4.0], ["sheep", 112, 128, 1.0], ["sheep", 115, 132, 3.0], ["sheep", 112, 137, 5.0], ["cow", 113, 95, 2.0], ["cow", 117, 101, 0.3]]:
		Harbour._put(game, q[0], q[1], q[2], q[3])
	for k in 210:
		var p := Vector2(r.randf_range(-118, 119), r.randf_range(67, 189))
		var y: float = land.at(p.x, p.y)
		if k < 46:                            # wind-bent trees are few, and only on the mainland and the lee of the castle
			if y > 0.5 and r.randf() < 0.55:
				_plant(game, r, "tree2" if k % 3 == 0 else "tree1", p, r.randf_range(0.4, 0.6))
		else:
			_plant(game, r, "bush" if k % 3 else "weeds", p, 0.7)
	land.push()
	land.solidify()


## The pier was five lengths of quay wall with gaps between them, and ran through a boat. Put that right in an older layout.
static func mend(items: Array) -> void:
	var old: Array = items.filter(func(i): return i.kind == "quay_wall" and i.x > -9.0 and i.x < 30.0 and i.z > 104.0 and i.z < 134.0)
	if old.size() != 5:
		return
	for i in items:
		if i.kind == "fishing_boat" and Vector2(i.x, i.z).distance_to(Vector2(9, 123)) < 0.1:
			i.x = BERTH.x
			i.z = BERTH.y
			i.turn = BERTH.z
	for i in old.slice(1):
		items.erase(i)
	old[0].kind = "pier"
	old[0].x = PIER.x
	old[0].z = PIER.y
	old[0].turn = PIER.z


static func _plant(game, r: RandomNumberGenerator, kind: String, p: Vector2, scale: float) -> void:
	var land = game.land
	var y: float = land.at(p.x, p.y)
	var steep := Vector2(land.at(p.x + 0.8, p.y) - land.at(p.x - 0.8, p.y), land.at(p.x, p.y + 0.8) - land.at(p.x, p.y - 0.8)).length() / 1.6
	if not land.on_board(p, 2.0) or y < -4.7 or steep > 0.9 or game.scenery.under(p, 1.4) >= 0 or not game.plan.nearest(p, 4.0).is_empty() or game.hidden(p):
		return
	game.scenery.add(kind, p.x, p.y, r.randf() * TAU, {"scale": scale, "tint": Color(r.randf_range(0.85, 1.2), r.randf_range(0.85, 1.1), r.randf_range(0.75, 1.05))})
