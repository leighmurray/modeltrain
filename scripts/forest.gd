extends RefCounted
## The timber forest, north of Elderwick: a line goes round through the trees and back to where it came from, past a loggers' camp
## and a sawmill on a pond. Behind them the loggers have a railway of their own, which climbs over a gully on trestles to where the
## trees are being felled. `loggers.gd` works it all.

const TrackPlan = preload("res://scripts/track.gd")
const Harbour = preload("res://scripts/harbour.gd")
const City = preload("res://scripts/city.gd")
const PLACE := Vector2i(0, -1)
const NAME := "PINEHOLT"
const JOIN := -46.0                      # the straight at Elderwick, and the line through the woods
const LINE := -110.0
const BEND := 32.0
const WEST := -55.0                      # where the bends are
const EAST := -5.0
const ROAD := -116.2                     # past the mill
const ROAD_ENDS := 104.0
const MILL := Vector2(60, -124.3)
const POND := Vector2(20, -129.5)
const WIDE := Vector2(29, 10)
const RAILS := Rect2(-94, -170, 198, 27)     # the loggers' railway goes round this, and how round its corners are
const ROUND := 13.0
const LOW := 2.3                         # its height by the pond, and at the top
const HIGH := 7.5
const GULLY := [Vector2(-37, -190), Vector2(-31, -170), Vector2(-27, -143), Vector2(-12, -131)]
const LANDING := Vector2(-72, -149)      # where the logs are brought to
const SPAR := Vector2(-72, -156.5)
const TAIL := Vector2(-88, -183)         # and brought from
const FOES := ["bush", "weeds", "tree0", "tree1", "tree2", "tree3", "tree4", "tree6", "sheep", "cow", "fence"]


static func why_not(game) -> String:
	if PLACE in game.land.boards:
		return "There is already a table where the forest would go"
	if not PLACE in game.land.free_places():
		return "There are too many tables to add the forest as well"
	if _start(game).is_empty() or _end(game).is_empty():
		return "The line at Elderwick is not where the forest line would leave it"
	var pts := line()
	for i in range(0, pts.size(), 4):
		if pts[i].y > -61.0 and pts[i].y < JOIN - 5.0:
			if not game.plan.nearest(pts[i], 4.3).is_empty():
				return "There is track where the forest line would run"
			var id: int = game.scenery.under(pts[i], 1.8)
			if id >= 0 and not game.scenery.items[id].kind in FOES:
				return "%s is where the forest line would run" % game.scenery.label(game.scenery.items[id].kind)
	return ""


static func _at(game, x: float) -> Dictionary:
	var hit: Array = game.plan.nearest(Vector2(x, JOIN), 0.6)
	if hit.is_empty() or hit[2] < 4.0 or hit[2] > game.plan.edges[hit[1]].len - 4.0 or absf(game.plan.heading(hit[1], hit[2]).y) > 0.02 or absf(game.plan.up(hit[1], hit[2])) > 0.05:
		return {}
	return {"at": hit[3], "edge": hit[1], "along": hit[2], "up": 0.0}


static func _start(game) -> Dictionary:
	return _at(game, WEST)


static func _end(game) -> Dictionary:
	return _at(game, EAST)


static func line() -> PackedVector2Array:
	var pts := PackedVector2Array([Vector2(WEST, JOIN)])
	pts.append_array(Harbour._bend(Vector2(WEST, JOIN - BEND), BEND, PI / 2.0, PI * 1.5))
	pts.append(Vector2(EAST, LINE))
	pts.append_array(Harbour._bend(Vector2(EAST, JOIN - BEND), BEND, -PI / 2.0, PI / 2.0))
	return TrackPlan.even(pts)


# --- the loggers' railway --------------------------------------------------------

## Round the way it goes: down past the pond to the east, and back up through the trees.
static func rails() -> PackedVector2Array:
	var a := RAILS.position
	var b := RAILS.end
	var pts := PackedVector2Array([Vector2(a.x + ROUND, b.y), Vector2(b.x - ROUND, b.y)])
	pts.append_array(Harbour._bend(Vector2(b.x - ROUND, b.y - ROUND), ROUND, PI / 2.0, 0.0))
	pts.append_array(Harbour._bend(Vector2(b.x - ROUND, a.y + ROUND), ROUND, 0.0, -PI / 2.0))
	pts.append(Vector2(a.x + ROUND, a.y))
	pts.append_array(Harbour._bend(Vector2(a.x + ROUND, a.y + ROUND), ROUND, -PI / 2.0, -PI))
	pts.append_array(Harbour._bend(Vector2(a.x + ROUND, b.y - ROUND), ROUND, PI, PI / 2.0))
	var l := TrackPlan.measure(pts)
	var out := PackedVector2Array()
	var i := 0
	var gone := 0.0
	var n := roundi(l / 1.2)
	for k in n:
		var want := l * k / n
		while i < pts.size() - 2 and gone + pts[i].distance_to(pts[i + 1]) < want:
			gone += pts[i].distance_to(pts[i + 1])
			i += 1
		out.append(pts[i].lerp(pts[i + 1], (want - gone) / maxf(pts[i].distance_to(pts[i + 1]), 0.0001)))
	out.append(out[0])
	return out


static func up(p: Vector2) -> float:
	var south := lerpf(HIGH, LOW, clampf((p.x + 62.0) / 62.0, 0.0, 1.0))
	var north := lerpf(HIGH, LOW, smoothstep(-70.0, 86.0, p.x))
	return lerpf(south, north, smoothstep(-144.0, -169.0, p.y))


static func off_rails(p: Vector2) -> float:
	var q := (p - RAILS.get_center()).abs() - RAILS.size / 2.0 + Vector2.ONE * ROUND
	return absf(q.max(Vector2.ZERO).length() + minf(maxf(q.x, q.y), 0.0) - ROUND)


static func off_gully(p: Vector2) -> float:
	var best := INF
	for i in GULLY.size() - 1:
		best = minf(best, p.distance_to(Geometry2D.get_closest_point_to_segment(p, GULLY[i], GULLY[i + 1])))
	return best


static func near_rails(game, p: Vector2, far: float) -> bool:
	return PLACE in game.land.boards and (off_rails(p) < far or p.distance_to(SPAR) < far + 1.0 or p.distance_to(LANDING) < far + 3.0)


# --- the land --------------------------------------------------------------------

static func height(p: Vector2, n: FastNoiseLite) -> float:
	var rough := n.get_noise_2d(p.x, p.y)
	var fine := n.get_noise_2d(p.x * 3.7 + 50.0, p.y * 3.7)
	var h := 0.2 + 0.9 * maxf(0.0, rough) + 0.15 * fine
	h = lerpf(h, up(p) + 1.6 * rough, smoothstep(-121.0, -140.0, p.y + 3.0 * rough))
	h += (15.0 + 9.0 * rough) * smoothstep(-172.0, -189.0, p.y + 4.0 * fine)
	h += (8.0 + 7.0 * rough) * smoothstep(-98.0, -124.0, p.x + 4.0 * rough)
	h += 5.0 * smoothstep(40.0, 75.0, p.x) * smoothstep(-106.0, -88.0, p.y) * smoothstep(-64.0, -80.0, p.y) * maxf(0.0, 0.5 + rough)
	h = lerpf(up(p) - 0.14, h, smoothstep(2.0, 7.0, off_rails(p)))
	h = lerpf(up(p) - 0.14, h, smoothstep(7.0, 11.0, ((p - LANDING) * Vector2(0.8, 1.0)).length()))
	h = lerpf(0.0, h, smoothstep(10.0, 15.0, maxf(absf(p.x - MILL.x - 6.0) - 16.0, absf(p.y - MILL.y) + 2.0)))      # level ground for the mill
	var wet := ((p - POND) / WIDE).length() + 0.10 * rough + 0.03 * fine
	h = lerpf(-2.7, h, smoothstep(0.86, 1.12, wet))
	h = minf(h, -2.6 + maxf(0.0, off_gully(p) + 1.4 * fine - 1.6) * 1.15)
	return h


static func shape(land, b: Vector2i) -> void:
	var n := FastNoiseLite.new()
	n.seed = 53
	n.frequency = 0.02
	var o: Vector2i = (b - land.low) * Vector2i(land.ACROSS, land.DEEP)
	var corner: Vector2 = land.rect(b).position
	var W: int = land.W
	var A: int = land.ACROSS
	var D: int = land.DEEP
	var south: bool = b + Vector2i.DOWN in land.boards
	var east: bool = b + Vector2i.RIGHT in land.boards
	for j in D + 1:
		for i in A + 1:
			if south and j == D or east and i == A:
				continue                       # the seams belong to the tables that were there first
			var k := (o.y + j) * W + o.x + i
			var h := height(corner + Vector2(i, j) * land.STEP, n)
			if east:
				h = lerpf(land.base[(o.y + j) * W + o.x + A], h, smoothstep(0.0, 20.0, A - i))
			if south:
				h = lerpf(land.base[(o.y + D) * W + o.x + i], h, smoothstep(0.0, 14.0, D - j))
			land.base[k] = maxf(h, land.FLOOR + 0.1)
	for j in D + 1:
		for i in A + 1:
			var k := (o.y + j) * W + o.x + i
			var p: Vector2 = corner + Vector2(i, j) * land.STEP
			var across: float = land.base[k + 1] - land.base[k] if i < A else 0.0
			var down: float = land.base[k + W] - land.base[k] if j < D else 0.0
			var steep: float = Vector2(across, down).length() / land.STEP
			var rough := n.get_noise_2d(p.x * 2.6, p.y * 2.6)
			var bare := smoothstep(1.25, 1.9, steep)
			var floor_ := smoothstep(0.12, -0.14, rough) * 0.8           # needles and earth under the trees
			floor_ = maxf(floor_, smoothstep(13.0, 8.0, p.distance_to(LANDING)))
			floor_ = maxf(floor_, smoothstep(3.0, 1.6, off_rails(p)))
			land.mask[k * 4] = int(255.0 * (1.0 - maxf(bare, floor_)))
			land.mask[k * 4 + 1] = int(255.0 * bare)
			land.mask[k * 4 + 2] = 0


static func build(game) -> void:
	var land = game.land
	land.deep[PLACE] = [land.FLOOR, -0.75, "forest"]
	land.change(land.boards + [PLACE], PLACE, "forest")
	game._press_in()
	game._tables_changed()
	game.scenery.loading = true
	var pts := line()
	for i in range(0, pts.size(), 3):
		if pts[i].y > -62.0:
			for k in 8:
				var id: int = game.scenery.under(pts[i], 3.0)
				if id < 0 or not game.scenery.items[id].kind in FOES:
					break
				game.scenery.remove(id)
	var ups := PackedFloat32Array()
	ups.resize(pts.size())
	game.builder.lay(pts, _start(game), _end(game), ups)
	City._road_off(game, Vector2(-48, LINE), Vector2(-13, ROAD), ROAD_ENDS)
	_furnish(game)
	game.scenery.loading = false
	game.scenery.sorted.clear()
	game.scenery.settle()
	game.scenery.replant()
	game.builder.undos.clear()


static func _furnish(game) -> void:
	var land = game.land
	var r := RandomNumberGenerator.new()
	r.seed = 29
	game.scenery.add("sawmill", MILL.x, MILL.y, 0.0, {"y": 0.0})
	Harbour._put(game, "burner", 89.5, -126.5)
	Harbour._beside(game, "halt", Vector2(-30, LINE + 4.0), NAME)
	# the camp, inside the bend of the line
	land.pave(Vector2(-68, -88), Vector2(4, -88), 2.2)
	land.pave(Vector2(-30, -100), Vector2(-30, -88), 1.6)
	for q in [["bunkhouse", -62, -93.5, 0.0], ["bunkhouse", -49, -94, 0.0], ["bunkhouse", -56, -79.5, PI], ["cookhouse", -34.5, -79, PI], ["cottage", -12, -95, 0.0], ["water_tower", 13, -98, 0.0]]:
		Harbour._put(game, q[0], q[1], q[2], q[3])
	for q in [["log_pile", -44, -69, 0.1], ["log_pile", -84, -149.5, 0.0], ["log_pile", 101, -125, 1.57], ["plank_stack", 46, -108, 0.0], ["plank_stack", 52.5, -108, 0.0], ["plank_stack", 59, -108, 0.0], ["plank_stack", 65.5, -108, 0.0], ["plank_stack", 46, -103.6, 0.0], ["plank_stack", 52.5, -103.6, 0.0], ["plank_stack", 59, -103.6, 0.0],
			["plank_stack", 82, -108, 0.0], ["plank_stack", 88.5, -108, 0.0], ["lorry", 74, -106, 1.3], ["lorry", -20, -88, 0.0], ["crates", -24, -79, 0.3], ["barrels", -27, -93, 1.2], ["bicycle", -43.5, -90, 0.2], ["bench", -38, -103, 0.0],
			["faller", 58, -84, 0.0], ["bear", 99, -83, 2.3], ["rowing_boat", 2, -126.6, 0.6],
			["figure0", -57, -87, 0.5], ["figure0", -46, -86.4, 3.0], ["figure0", -39, -85, 1.2], ["figure0", -41, -84.4, 4.2], ["figure0", 55, -106, 1.0], ["figure0", 68, -106, 2.0], ["figure0", 85, -110.6, 3.0], ["figure0", -76, -144.9 - 1.6, 0.6], ["figure0", -63, -146, 2.6], ["figure0", -58.5, -152, 2.0], ["figure1", -26, -106.4, 0.3], ["figure2", -34, -106.6, 0.8]]:
		game.scenery.add(q[0], q[1], q[2], q[3])
	for x in [-44, -16, 40, 84]:
		game.scenery.add("platform_lamp", x, -106.2 if x < 0 else -112.6, 0.0)
	for k in 46:                             # stumps, where they have been at work
		var p := [Vector2(r.randf_range(-62, -38), r.randf_range(-164, -147)), Vector2(r.randf_range(-118, -50), r.randf_range(-186, -174)), Vector2(r.randf_range(45, 72), r.randf_range(-95, -73))][k % 3] as Vector2
		if game.scenery.under(p, 1.4) < 0 and not near_rails(game, p, 3.0) and off_gully(p) > 9.0 and p.distance_to(Vector2(58, -84)) > 5.0:
			game.scenery.add("stump", p.x, p.y, r.randf() * TAU)
	# and the forest: close together, tall ones and young ones, with birches here and there
	for i in 56:
		for j in 30:
			var p := Vector2(-120.0 + i * 4.35 + r.randf_range(-1.7, 1.7), -186.0 + j * 4.25 + r.randf_range(-1.7, 1.7))
			if _clear(p):
				continue
			var kind := "tree3" if r.randf() < 0.07 else "tree6"
			_plant(game, r, kind, p, r.randf_range(0.6, 1.25))
	for k in 170:
		_plant(game, r, "bush" if k % 3 == 0 else "weeds", Vector2(r.randf_range(-118, 118), r.randf_range(-184, -64)), 0.7)
	land.push()
	land.solidify()


## Places with no trees: the works, the camp, what has been felled, and round the two little scenes.
static func _clear(p: Vector2) -> bool:
	if p.distance_to(Vector2(58, -84)) < 15.5 or absf(p.x - 56.0) < 9.0 and p.y > -84.0 or p.distance_to(Vector2(99, -81)) < 9.0:
		return true
	if absf(p.x + 30.0) < 42.0 and p.y > -106.0 and p.y < -73.0:
		return true
	if p.x > -16.0 and p.y < -101.0 and p.y > -141.5:
		return true
	if p.x > -88.0 and p.x < -44.0 and p.y < -119.0 and p.y > -166.0:
		return true
	return Geometry2D.get_closest_point_to_segment(p, TAIL, LANDING).distance_to(p) < 6.0


static func _plant(game, r: RandomNumberGenerator, kind: String, p: Vector2, scale: float) -> void:
	var land = game.land
	var small := kind in ["bush", "weeds"]
	if not land.on_board(p, 2.0) or near_rails(game, p, 2.2 if small else 3.3) or off_gully(p) < (3.5 if small else 5.5) or ((p - POND) / WIDE).length() < 1.2:
		return
	if game.scenery.under(p, 0.6 if small else 1.9) >= 0 or not game.plan.nearest(p, 3.2 if small else 5.0).is_empty() or land.at(p.x, p.y) < 0.0:
		return
	var steep := Vector2(land.at(p.x + 1.0, p.y) - land.at(p.x - 1.0, p.y), land.at(p.x, p.y + 1.0) - land.at(p.x, p.y - 1.0)).length() / 2.0
	if steep > 2.0:
		return
	game.scenery.add(kind, p.x, p.y, r.randf() * TAU, {"scale": scale, "tint": Color(r.randf_range(1.0, 1.5), r.randf_range(1.05, 1.4), r.randf_range(0.9, 1.25))})
