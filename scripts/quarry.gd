extends RefCounted
## The granite quarry, north of the airfield: a branch off the airfield line runs in under the crushing mill. The cliffs are cut
## in galleries like Dinorwic's, with a flooded pit, a ramp for the wagons that balance each other on a rope, and a little railway
## of its own on the quarry floor. `quarrymen.gd` works it and `narrow.gd` is the little railway.

const TrackPlan = preload("res://scripts/track.gd")
const Bridges = preload("res://scripts/bridges.gd")
const Tunnels = preload("res://scripts/tunnels.gd")
const Harbour = preload("res://scripts/harbour.gd")
const City = preload("res://scripts/city.gd")
const Airfield = preload("res://scripts/airfield.gd")
const Roads = preload("res://scripts/roads.gd")
const PLACE := Vector2i(2, -1)
const NAME := "CRAGWELL"
const LINE := -72.0                      # the branch, and the road under the mill
const ROAD := -78.0
const ENDS := 590.0
const ROAD_ENDS := 562.0
const MILL := Vector2(480, -80.2)
const FLOOR := 6.0                       # of the quarry; the yard is at 0
const RISE := 8.0                        # from one gallery to the next
const WIDE := 9.0
const FACE := -148.0                     # where the first of them is cut
const POOL := Vector2(419, -119)
const RAMP := 546.0                      # the balanced wagons: where across, and where they begin and end
const HEAD := -177.0
const FOOT := -105.0
const SLOPE := 32.0 / 72.0
const FOES := ["bush", "weeds", "tree0", "tree1", "tree2", "tree3", "sheep", "hay_barn"]      # what may be cleared for the line


static func why_not(game) -> String:
	if PLACE in game.land.boards:
		return "There is already a table where the quarry would go"
	if not Airfield.PLACE in game.land.boards:
		return "The quarry joins on to the airfield line, so that has to come first"
	if not PLACE in game.land.free_places():
		return "There are too many tables to add the quarry as well"
	var a := _start(game)
	if a.is_empty():
		return "The airfield line is not where the quarry line would leave it"
	var pts: PackedVector2Array = line(a.at, a.way)
	for i in range(0, pts.size(), 4):
		if i * TrackPlan.GRAIN > 32.0 and pts[i].y > -61.0:
			if not game.plan.nearest(pts[i], 4.3).is_empty():
				return "There is track where the quarry line would run"
			var id: int = game.scenery.under(pts[i], 1.8)
			if id >= 0 and not game.scenery.items[id].kind in FOES:
				return "%s is where the quarry line would run" % game.scenery.label(game.scenery.items[id].kind)
	return ""


static func _start(game) -> Dictionary:
	var hit: Array = game.plan.nearest(Vector2(331, 29), 9.0)
	if hit.is_empty() or hit[2] < 12.0 or hit[2] > game.plan.edges[hit[1]].len - 50.0:
		return {}
	var way: Vector2 = game.plan.heading(hit[1], hit[2])
	return {"at": hit[3], "edge": hit[1], "along": hit[2], "up": game.plan.up(hit[1], hit[2]), "way": way if way.x > 0.0 else -way}


static func line(from: Vector2, way: Vector2) -> PackedVector2Array:
	var pts := TrackPlan.curve(from, way, Vector2(371, -4), Vector2.UP)
	pts.append(Vector2(371, LINE + 34.0))
	pts.append_array(Harbour._bend(Vector2(405, LINE + 34.0), 34.0, PI, PI * 1.5))
	pts.append(Vector2(ENDS, LINE))
	return TrackPlan.even(pts)


# --- the land ------------------------------------------------------------------

static func _ramp(z: float) -> float:
	return clampf(FLOOR + (FOOT - z) * SLOPE, FLOOR, FLOOR + 4.0 * RISE)


## How far into the hill, past the edge of the first gallery.
static func _into(p: Vector2, n: FastNoiseLite) -> float:
	return maxf(FACE - p.y, p.x - 581.0 - 1.4 * maxf(0.0, p.y + 112.0)) + 3.0 * n.get_noise_2d(p.x * 1.6, p.y * 1.6 + 90.0)


static func height(p: Vector2, n: FastNoiseLite) -> float:
	var rough := n.get_noise_2d(p.x, p.y)
	var fine := n.get_noise_2d(p.x * 3.7 + 50.0, p.y * 3.7)
	var by_mill := smoothstep(20.0, 13.0, absf(p.x - MILL.x))
	var cut := smoothstep(-91.4, -92.9, p.y - 3.4 * absf(fine) * (1.0 - by_mill))
	var h := lerpf(0.1 + 0.25 * rough, FLOOR + 0.1 * rough, cut)
	var u := _into(p, n)
	for k in 4:
		h += RISE * smoothstep(0.0, 1.7, u - k * WIDE - 6.0 * n.get_noise_2d(p.x * 0.9, k * 170.0) - 1.5 * n.get_noise_2d(p.x * 5.0, k * 50.0)) * cut
	h += (0.12 * (u - 30.0) + 5.0 * rough) * smoothstep(30.0, 40.0, u)
	var q := ((p - POOL) / Vector2(21, 15)).length() + 0.22 * rough + 0.06 * fine
	h = lerpf(h, -9.8, smoothstep(1.05, 0.93, q))
	# waste tipped over the edge, year after year
	var d := p.distance_to(Geometry2D.get_closest_point_to_segment(p, Vector2(372, -118), Vector2(380, -178)))
	h = maxf(h, 19.0 + 2.5 * rough - 0.8 * maxf(0.0, d - 1.5) + 0.3 * fine)
	# the ramp, built up from one gallery to the next
	var off := absf(p.x - RAMP)
	if p.y < FOOT + 2.0 and off < 9.0:
		h = lerpf(h, _ramp(p.y) - 0.12, smoothstep(4.9, 3.6, off))
	return h


static func shape(land, b: Vector2i) -> void:
	var n := FastNoiseLite.new()
	n.seed = 37
	n.frequency = 0.021
	var o: Vector2i = (b - land.low) * Vector2i(land.ACROSS, land.DEEP)
	var corner: Vector2 = land.rect(b).position
	var W: int = land.W
	var A: int = land.ACROSS
	var D: int = land.DEEP
	var south: bool = b + Vector2i.DOWN in land.boards
	var west: bool = b + Vector2i.LEFT in land.boards
	var way := line(Vector2(371, -4), Vector2.UP)
	for j in D + 1:
		for i in A + 1:
			if south and j == D or west and i == 0:
				continue                       # the seams belong to the tables that were there first
			var k := (o.y + j) * W + o.x + i
			var p: Vector2 = corner + Vector2(i, j) * land.STEP
			var h := height(p, n)
			if west:
				h = lerpf(land.base[(o.y + j) * W + o.x], h, smoothstep(0.0, 18.0, i))
			if p.y > LINE - 20.0 and p.x < 440.0:             # the bank that the line comes in on
				var near := INF
				for m in range(0, way.size() - 1, 24):
					near = minf(near, p.distance_to(Geometry2D.get_closest_point_to_segment(p, way[m], way[mini(m + 24, way.size() - 1)])))
				h = lerpf(h, 0.0, smoothstep(9.0, 4.0, near))
			if south:
				h = lerpf(land.base[(o.y + D) * W + o.x + i], h, smoothstep(0.0, 10.0, D - j))
			land.base[k] = maxf(h, Harbour.FLOOR + 0.2)
	for j in D + 1:
		for i in A + 1:
			var k := (o.y + j) * W + o.x + i
			var p: Vector2 = corner + Vector2(i, j) * land.STEP
			var east: float = land.base[k + 1] - land.base[k] if i < A else 0.0
			var down: float = land.base[k + W] - land.base[k] if j < D else 0.0
			var steep: float = Vector2(east, down).length() / land.STEP
			var rough := n.get_noise_2d(p.x * 2.0, p.y * 2.0)
			var work := smoothstep(-90.0, -93.0, p.y) * smoothstep(41.0, 36.0, _into(p, n) + 8.0 * rough)       # no grass where they are quarrying
			var bare := smoothstep(0.7, 1.15, steep)
			land.mask[k * 4] = int(255.0 * (1.0 - maxf(bare, work * (1.0 if rough > -0.33 else 0.5))))
			land.mask[k * 4 + 1] = int(255.0 * bare)
			land.mask[k * 4 + 2] = int(235.0 * work * (1.0 - bare))


static func build(game) -> void:
	var land = game.land
	var a := _start(game)
	land.deep[PLACE] = [Harbour.FLOOR, Harbour.WATER, "quarry"]
	land.change(land.boards + [PLACE], PLACE, "quarry")
	game._press_in()
	game._tables_changed()
	game.scenery.loading = true
	var pts := line(a.at, a.way)
	for i in range(0, pts.size(), 3):        # the farmer moves his barn, and the hedge is cut through
		if pts[i].y > -64.0:
			for k in 8:
				var id: int = game.scenery.under(pts[i], 3.0)
				if id < 0 or not game.scenery.items[id].kind in FOES:
					break
				var was: Dictionary = game.scenery.items[id]
				game.scenery.remove(id)
				if was.kind == "hay_barn":
					game.scenery.add("hay_barn", 392.0, 24.0, was.turn)
	var l := TrackPlan.measure(pts)
	# it keeps to the slope of the line it leaves until the two are apart, and is level before it comes to the quarry
	var on := 1.0 if game.plan.heading(a.edge, a.along).x > 0.0 else -1.0
	var ups := TrackPlan.climb(pts, [[0.0, a.up], [34.0, game.plan.up(a.edge, a.along + 34.0 * on)], [l - 232.0, 0.0]])
	var span := Tunnels.mark(Bridges.needed(pts, ups, land), pts, ups, land)
	game.builder.lay(pts, a, {}, ups, span)
	City._road_off(game, Vector2(412, LINE), Vector2(448, ROAD), ROAD_ENDS)
	_furnish(game)
	game.scenery.loading = false
	game.scenery.sorted.clear()
	game.scenery.settle()
	game.scenery.replant()
	game.builder.undos.clear()


static func _furnish(game) -> void:
	var land = game.land
	var r := RandomNumberGenerator.new()
	r.seed = 71
	game.scenery.add("crusher", MILL.x, MILL.y, 0.0, {"y": 0.0})
	Harbour._beside(game, "halt", Vector2(474, LINE + 4.0), NAME)
	# the yard, grey with dust, and the lane where the quarrymen live
	for x in [424, 438]:
		land.pave(Vector2(x, -86), Vector2(x + 14, -86), 3.6)
	land.pave(Vector2(496, -86), Vector2(600, -86), 4.0)
	land.pave(Vector2(496, -64), Vector2(606, -64), 1.8)
	Harbour._put(game, "stone_shed", 434, -85.5)
	Harbour._put(game, "signal_box", 446, -65.5, PI)
	for q in [["terrace", 512, -84.6], ["terrace", 528, -84.6], ["cottage", 542, -84.4], ["inn", 575, -85]]:
		Harbour._put(game, q[0], q[1], q[2])
	game.scenery.add("drum_house", RAMP, HEAD - 5.0, 0.0)
	game.scenery.add("caban", 566, -104, 0.1)
	for q in [["stone_stack", 421, -80.6, 0.0], ["stone_stack", 447, -84, 0.3], ["stone_stack", 451.5, -84.5, -0.2], ["stone_stack", 536, -101, 0.1], ["stone_stack", 556, -100, 1.5], ["stone_stack", 540, -97.4, 0.0], ["lorry", 504, -79.6 - 9.0, 0.1],
			["crates", 560, -101, 0.2], ["barrels", 571, -101.4, 0.0], ["barrels", 498.5, -84.5, 0.4], ["bicycle", 562.4, -101.4, 0.0], ["bench", 481, -65.4, 0.0], ["phone_box", 489, -65, 0.0], ["hoarding", 560, -82, 0.0],
			["figure1", 470, -69.4, 0.4], ["figure2", 520, -80.6, 2.0], ["figure2", 522, -80.9, 5.0], ["figure0", 455, -84, 1.0], ["figure0", 557, -98, 2.2], ["figure0", 541, -100, 0.4], ["figure0", 491, -96.4, 3.0], ["figure0", 463, -96.6, 1.5],
			["figure0", 505, -127, 2.2], ["figure0", 480, -150, 1.0], ["figure0", 486, -151, 3.0], ["figure0", 515, -159.5, 0.5], ["figure0", 550.5, -179, 2.0], ["figure0", 569, -99.6, 1.1], ["figure0", 571, -100.2, 4.0]]:
		game.scenery.add(q[0], q[1], q[2], q[3])
	# broken rock along the foot of every face, and what keeps the little railway going
	for k in 54:
		var g := k % 4
		var x := r.randf_range(434, 590)
		if absf(x - RAMP) < 11.0 or g == 0 and absf(x - 499.0) < 12.0:
			continue
		for d in range(30):                   # from out on the gallery in towards the rock
			var z := FACE + 9.0 - g * WIDE - d * 0.5
			if land.at(x, z - 1.6) > land.at(x, z) + 1.6:
				game.scenery.add("rocks", x, z + 0.6, r.randf() * TAU, {"scale": r.randf_range(0.3, 0.75)})
				break
	Harbour._put(game, "water_tower", 538.5, -121)
	for q in [["crates", 490, -113, 0.5], ["crates", 479, -112, 0.3], ["barrels", 482, -110.4, 1.0], ["rocks", 466, -110, 0.4], ["rocks", 517, -113, 1.2], ["rocks", 506, -117, 2.0], ["stone_stack", 471, -104, 0.2], ["stone_stack", 476.5, -105, 0.5], ["lorry", 463, -118, 0.7], ["figure0", 468, -105, 0.4], ["figure0", 487, -106, 2.0], ["figure0", 498, -107, 4.0]]:
		game.scenery.add(q[0], q[1], q[2], q[3])
	for q in [[505, -68, 0.3], [512, -67, 2.0], [548, -66.5, 4.0], [395, -166, 1.0], [452, -184, 0.4], [456, -183, 2.4], [500, -184.5, 3.0], [520, -162, 1.0], [430, -153, 2.0]]:
		game.scenery.add("sheep", q[0], q[1], q[2])
	for x in [420, 452, 500, 534, 566]:
		game.scenery.add("platform_lamp", x, -75.0, 0.0)
	for clump in 46:                          # rowans and firs on the heights and round the yard
		var c := Vector2(r.randf_range(372, 604), r.randf_range(-186, -180)) if clump % 3 else Vector2(r.randf_range(386, 604), r.randf_range(-68, -62))
		for k in r.randi_range(2, 5):
			_plant(game, r, ["tree2", "tree3", "tree1"][clump % 3], c + Vector2(r.randfn(0, 5), r.randfn(0, 2)), r.randf_range(0.5, 0.8))
	for k in 130:
		_plant(game, r, "bush" if k % 3 == 0 else "weeds", Vector2(r.randf_range(369, 606), [r.randf_range(-186, -176), r.randf_range(-90, -63), r.randf_range(-170, -96)][k % 3]), 0.6)
	land.push()
	land.solidify()


static func _plant(game, r: RandomNumberGenerator, kind: String, p: Vector2, scale: float) -> void:
	var land = game.land
	var small := kind in ["bush", "weeds"]
	if not land.on_board(p, 3.0) or game.scenery.under(p, 0.6 if small else 2.0) >= 0 or not game.plan.nearest(p, 3.2 if small else 5.0).is_empty() or absf(p.x - RAMP) < 8.0 and p.y < -94.0:
		return
	if game.quarrymen.near_rails(p, 1.9):
		return
	var y: float = land.at(p.x, p.y)
	var steep := Vector2(land.at(p.x + 1.0, p.y) - land.at(p.x - 1.0, p.y), land.at(p.x, p.y + 1.0) - land.at(p.x, p.y - 1.0)).length() / 2.0
	if y < land.water(PLACE) + 0.6 or steep > 0.8 or absf(y - FLOOR) < 0.4 and p.y < -92.0 and p.x > 440.0 or not small and p.y < -92.0 and y < 30.0:
		return
	game.scenery.add(kind, p.x, p.y, r.randf() * TAU, {"scale": scale, "tint": Color(r.randf_range(0.85, 1.15), r.randf_range(0.85, 1.1), r.randf_range(0.8, 1.05))})
