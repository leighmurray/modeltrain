extends RefCounted
## Merrymead Gardens, west of Elderwick: a pleasure garden like the one in Copenhagen, with a lake, a palace, a theatre and rides among the
## trees. The village road runs on to its gate, and a line leaves the bend beyond the church, goes round the gardens and comes back to
## the same bend. `fairground.gd` works everything, and `fairfolk.gd` the people, who keep to the paths.

const TrackPlan = preload("res://scripts/track.gd")
const Harbour = preload("res://scripts/harbour.gd")
const PLACE := Vector2i(-1, 0)
const NAME := "MERRYMEAD"
const LEAVES := Vector2(-91.687, 38.160)  # where the line leaves the bend at Elderwick, and how far that has turned there. North is the same, mirrored
const OFF := deg_to_rad(33.96)
const EASY := 32.0
const SOUTH := 50.0
const WEST := -318.0
const LAKE := Vector2(-285, 6)
const WIDE := Vector2(20, 12)
const WATER := -0.75
const FOUNTAIN := Vector2(-250, -12)
const FOES := ["bush", "weeds", "tree0", "tree1", "tree2", "tree3", "tree4", "tree6", "sheep", "cow", "fence", "telegraph"]


static func why_not(game) -> String:
	if PLACE in game.land.boards:
		return "There is already a table where the fair would go"
	if not PLACE in game.land.free_places():
		return "There are too many tables to add the fair as well"
	if _join(game, 1.0).is_empty() or _join(game, -1.0).is_empty():
		return "The line at Elderwick is not where the fair's line would leave it"
	var pts := line()
	for i in range(0, pts.size(), 4):
		if pts[i].x > -122.0 and pts[i].distance_to(Vector2(-65, 0)) > 52.0:
			if not game.plan.nearest(pts[i], 4.3).is_empty():
				return "There is track where the fair's line would run"
			var id: int = game.scenery.under(pts[i], 1.8)
			if id >= 0 and not game.scenery.items[id].kind in FOES:
				return "%s is where the fair's line would run" % game.scenery.label(game.scenery.items[id].kind)
	return ""


## Where the line leaves the bend: to the south of the road (1), or the north of it (-1).
static func _join(game, side: float) -> Dictionary:
	var at := Vector2(LEAVES.x, side * LEAVES.y)
	var hit: Array = game.plan.nearest(at, 0.7)
	if hit.is_empty() or hit[3].distance_to(at) > 0.1 or hit[2] < 4.0 or hit[2] > game.plan.edges[hit[1]].len - 4.0 or absf(game.plan.heading(hit[1], hit[2]).dot(Vector2(-sin(OFF), side * cos(OFF)))) > 0.04 or absf(game.plan.up(hit[1], hit[2])) > 0.05:
		return {}
	return {"at": hit[3], "edge": hit[1], "along": hit[2], "up": 0.0}


static func _arc(c: Vector2, r: float, from: float, to: float) -> PackedVector2Array:
	var pts := PackedVector2Array()
	var n := ceili(r * absf(to - from) / 0.25)
	for k in n + 1:
		pts.append(c + Vector2.from_angle(lerpf(from, to, float(k) / n)) * r)
	return pts


static func line() -> PackedVector2Array:
	var pts := PackedVector2Array([LEAVES])
	var c := Vector2(pts[0].x - EASY * sin(OFF), pts[0].y + EASY * cos(OFF))
	pts.append_array(_arc(c, EASY, OFF - PI / 2.0, -PI / 2.0))
	var near := Vector2(-128.0, pts[-1].y)
	pts.append_array(TrackPlan.curve(near, Vector2.LEFT, Vector2(-185, SOUTH), Vector2.LEFT))
	pts.append(Vector2(WEST, SOUTH))
	pts.append_array(_arc(Vector2(WEST, SOUTH - 40.0), 40.0, PI / 2.0, PI))
	pts.append_array(_arc(Vector2(WEST, 40.0 - SOUTH), 40.0, PI, PI * 1.5))
	pts.append_array(TrackPlan.curve(Vector2(-185, -SOUTH), Vector2.RIGHT, Vector2(near.x, -near.y), Vector2.RIGHT))
	pts.append_array(_arc(Vector2(c.x, -c.y), EASY, PI / 2.0, PI / 2.0 - OFF))
	return TrackPlan.even(pts)


# --- the paths -------------------------------------------------------------------

static func _round(c: Vector2, r: Vector2) -> Array:
	var pts := []
	for k in 41:
		pts.append(c + Vector2.from_angle(TAU * k / 40.0) * r)
	return pts


## [how wide, the way it goes]: these are paved, and people walk on them.
static func paths() -> Array:
	return [
		[2.7, [Vector2(-176, 14.6), Vector2(-184, 14), Vector2(-200, 14), Vector2(-225, 15), Vector2(-250, 15)]],
		[2.7, [Vector2(-250, 44), Vector2(-250, 15), Vector2(-250, -5)]],
		[2.2, _round(FOUNTAIN, Vector2(7, 7))],
		[2.4, [Vector2(-250, -19), Vector2(-250, -25)]],
		[2.0, [Vector2(-263, -25), Vector2(-250, -25), Vector2(-237, -25)]],
		[2.0, _round(LAKE, WIDE + Vector2(5.5, 5.5))],
		[2.2, [Vector2(-259.5, 7), Vector2(-250, 9)]],
		[1.9, [Vector2(-212, 15), Vector2(-212, 5), Vector2(-226, 4), Vector2(-243, -10)]],
		[2.0, [Vector2(-310.5, 6), Vector2(-325, 7), Vector2(-335, 9)]],
		[1.8, [Vector2(-305, 16), Vector2(-313, 20), Vector2(-325, 21)]],
		[1.8, [Vector2(-285, -11.5), Vector2(-285, -14)]],
		[1.8, [Vector2(-264, 18), Vector2(-250, 22), Vector2(-240, 19), Vector2(-225, 15)]]]


static func off_paths(p: Vector2) -> float:
	var best := INF
	for q in paths():
		for i in q[1].size() - 1:
			best = minf(best, p.distance_to(Geometry2D.get_closest_point_to_segment(p, q[1][i], q[1][i + 1])) - q[0])
	return best


static func off_lake(p: Vector2) -> float:
	return ((p - LAKE) / WIDE).length()


# --- the land --------------------------------------------------------------------

static func height(p: Vector2, n: FastNoiseLite) -> float:
	var rough := n.get_noise_2d(p.x, p.y)
	var h := 0.25 + 0.35 * rough + 0.08 * n.get_noise_2d(p.x * 3.7 + 50.0, p.y * 3.7)
	var c := Vector2(WEST, clampf(p.y, 40.0 - SOUTH, SOUTH - 40.0))      # banks in the corners, outside the line
	var out := (p - c).length() if p.x < WEST else absf(p.y) - 10.0
	h += (4.5 + 3.0 * rough) * smoothstep(44.0, 62.0, out) * smoothstep(-300.0, -340.0, p.x)
	return lerpf(-2.4, h, smoothstep(0.84, 1.08, off_lake(p) + 0.05 * rough))


static func shape(land, b: Vector2i) -> void:
	var n := FastNoiseLite.new()
	n.seed = 71
	n.frequency = 0.02
	var o: Vector2i = (b - land.low) * Vector2i(land.ACROSS, land.DEEP)
	var corner: Vector2 = land.rect(b).position
	var W: int = land.W
	var A: int = land.ACROSS
	var D: int = land.DEEP
	for j in D + 1:
		for i in A:                                  # the seam belongs to Elderwick
			var k := (o.y + j) * W + o.x + i
			var seam: float = land.base[(o.y + j) * W + o.x + A]
			land.base[k] = lerpf(seam, height(corner + Vector2(i, j) * land.STEP, n), smoothstep(0.0, 22.0, A - i))
			land.mask[k * 4] = 255
			land.mask[k * 4 + 1] = 0
			var p: Vector2 = corner + Vector2(i, j) * land.STEP       # inside the line it is mown: see grass.gdshader
			land.mask[k * 4 + 2] = 30 if absf(p.y) < 45.0 and p.x < -186.0 and (p.x > WEST or p.distance_to(Vector2(WEST, clampf(p.y, -10.0, 10.0))) < 36.0) else 0


static func build(game) -> void:
	var land = game.land
	land.deep[PLACE] = [land.FLOOR, WATER, "fair"]
	land.change(land.boards + [PLACE], PLACE, "fair")
	game._press_in()
	game._tables_changed()
	game.scenery.loading = true
	var pts := line()
	for i in range(0, pts.size(), 3):
		if pts[i].x > -123.0:
			for k in 8:
				var id: int = game.scenery.under(pts[i], 3.0)
				if id < 0 or not game.scenery.items[id].kind in FOES:
					break
				game.scenery.remove(id)
	game.builder.lay(pts, _join(game, 1.0), _join(game, -1.0), _flat(pts))
	_road(game)
	_furnish(game)
	game.scenery.loading = false
	game.scenery.sorted.clear()
	game.scenery.settle()
	game.scenery.replant()
	game.life.reset()
	game.builder.undos.clear()


static func _flat(pts: PackedVector2Array) -> PackedFloat32Array:
	var ups := PackedFloat32Array()
	ups.resize(pts.size())
	return ups


## The village road, if it still runs off the edge of the table, goes on to the meadow.
static func _road(game) -> void:
	var all: Array = game.scenery.lanes().duplicate()
	for l in all.size():
		var road: PackedVector2Array = all[l]
		for back in [false, true]:
			var end: Vector2 = road[-1] if back else road[0]
			if end.x > -119.0 or end.y < -20.0 or end.y > 28.0:
				continue
			var way := (end - (road[-3] if back else road[2])).normalized()
			var more := preload("res://scripts/roads.gd").even(TrackPlan.curve(end, way, Vector2(-178, 15), Vector2.LEFT))
			if not back:
				road = road.duplicate()
				road.reverse()
			road.append_array(more.slice(1))
			if not back:
				road.reverse()
			all[l] = road
			for i in range(0, more.size() - 1, 3):
				game.land.pave(more[i], more[mini(i + 3, more.size() - 1)], 2.3)
			game.scenery.roads = all if game.scenery.road.is_empty() else all.slice(1)
			if not game.scenery.road.is_empty():
				game.scenery.road = all[0]
			return


## What stands where: [kind, x, z, turn].
const RIDES := [["garden_palace", -250, -31.5, 0.0], ["garden_fountain", -250, -12, 0.0], ["peacock_theatre", -212, -14, 0.0], ["pagoda", -285, -21, 0.0], ["coaster", -329, -12, 0.0],
	["gallopers", -277, 33, PI], ["chair_o_planes", -299, 32, PI], ["big_wheel", -325, 27, PI], ["swing_boats", -341, 14, PI / 2.0], ["helter_skelter", -197, 26, PI],
	["fair_organ", -236, 25, PI], ["punch_and_judy", -222.5, 23.5, PI], ["toffee_stall", -212, 21.5, PI], ["bandstand", -229.5, -7.5, 0.0]]
const TREES := [["tree5", -262.5, -6], ["tree5", -270, 22], ["tree5", -303, 20.5], ["tree5", -308, -7.5], ["tree5", -270, -10.5], ["tree0", -263, 30], ["tree1", -288, 40], ["tree0", -232, -22], ["tree1", -227, -36], ["tree0", -268, -36], ["tree1", -299, -30], ["tree0", -307, -36],
	["tree1", -222, 9], ["tree0", -239, 7], ["tree1", -240, 36], ["tree0", -226, 35], ["tree1", -209, 34], ["tree0", -200, 3], ["tree1", -194, -10], ["tree0", -196, -26], ["tree1", -213, -30], ["tree3", -221, -22], ["tree3", -203, -2], ["tree3", -311, 40], ["tree3", -291, -34], ["tree4", -268, -42], ["tree4", -232, -42]]


static func _furnish(game) -> void:
	var land = game.land
	var r := RandomNumberGenerator.new()
	r.seed = 37
	Harbour._beside(game, "halt", Vector2(-250, SOUTH - 4.0), NAME)
	for q in RIDES + [["garden_gate", -189, 14, PI / 2.0]]:
		_level(game, q)
		game.scenery.add(q[0], q[1], q[2], q[3])
	for q in paths():
		for i in q[1].size() - 1:
			land.pave(q[1][i], q[1][i + 1], q[0])
	for q in [["signpost", -183.5, 22.5, 0.3], ["bus", -162, 6, 0.0], ["bus", -149, 6, 0.0], ["car", -168, -5, 1.57], ["car", -163, -5, 1.57], ["car", -158, -5.4, 1.57], ["car", -148, -5, 1.57], ["car", -143, -4.8, 1.57], ["car", -165, -15, 1.57], ["car", -155, -15.2, 1.57], ["car", -150, -15, 1.57],
			["horse_and_cart", -137, 12, PI], ["bicycle", -184, 4, 0.2], ["bicycle", -184, 5, 0.3], ["bicycle", -184, 6, 0.1],
			["dragon_boat", -292, 3, 0.3], ["dragon_boat", -279, 8, 2.0], ["dragon_boat", -286, 12, 4.0], ["dragon_boat", -276, 1, 5.0],
			["parterre", -243.5, 9, 0.0], ["parterre", -256.5, 1.5, 0.0], ["parterre", -240, -15, 0.0], ["parterre", -260, -15, 0.0], ["parterre", -231, 9.5, 0.0], ["parterre", -205, 8.5, 0.0], ["parterre", -256, 27, 0.0], ["parterre", -244, 27, 0.0],
			["tea_table", -218.5, 30, 0.0], ["tea_table", -214, 29, 0.5], ["tea_table", -216.5, 34, 0.2], ["children", -327, 14, 0.4], ["gardener", -259, 21.6, 0.5]]:
		game.scenery.add(q[0], q[1], q[2], q[3])
	for x in [-207.0, -217.0, -227.0, -237.0]:           # lanterns over the way in, and up from the station
		game.scenery.add("lantern_string", x, 18.9, 0.0)
	for z in [37.0, 27.0]:
		for x in [-253.6, -246.4]:
			game.scenery.add("lantern_string", x, z, PI / 2.0)
	for p in [[-196, 10.5], [-216, 11.3], [-238, 11.3], [-254.5, -3], [-245.5, -3], [-259, -22], [-241, -22], [-262, 15], [-262, -2], [-276, 23.5], [-294, 23.5], [-309.5, 14], [-309.5, -2], [-276, -13], [-295, -13], [-318, 10.5], [-334, 12.5], [-318, 16.5], [-222, 1], [-205, -1]]:
		game.scenery.add("garden_lamp", p[0], p[1], 0.0)
	# borders of flowers along the paths, and benches looking over them
	for q in paths():
		var gone := 4.0
		for i in q[1].size() - 1:
			var a: Vector2 = q[1][i]
			var b: Vector2 = q[1][i + 1]
			while gone < a.distance_to(b):
				var way := (b - a).normalized()
				for side in [-1.0, 1.0]:
					var out: Vector2 = way.orthogonal() * side
					var p: Vector2 = a + way * gone + out * (q[0] + 1.15)
					var bench := r.randf() < 0.3
					if off_paths(p) > 0.9 and off_lake(p) > 1.17 and _free(game, p, 2.3) and absf(p.y) < 41.0 and p.x < -193.0:
						game.scenery.add("bench" if bench else "flower_bed", p.x, p.y, PI / 2.0 - (-out).angle())
				gone += 5.0
			gone -= a.distance_to(b)
	for q in TREES:
		var p := Vector2(q[1], q[2])
		if _free(game, p, 2.0) and off_paths(p) > 0.6:
			game.scenery.add(q[0], p.x, p.y, r.randf() * TAU, {"scale": r.randf_range(0.75, 0.95)})
	for k in 46:                                     # hedges at the edges of the table
		if k % 15 != 9:
			game.scenery.add("hedge", -350.0 + 4.0 * k, -58.6, 0.0)
		if k % 13 != 7:
			game.scenery.add("hedge", -350.0 + 4.0 * k, 62.6, 0.0)
	for k in 420:                                    # shrubs in the gardens; trees beyond the line and in the corners
		var p := Vector2(r.randf_range(-362, -126), r.randf_range(-58, 62))
		var wild: bool = p.x < -336.0 and (p - Vector2(WEST, 0)).length() > 47.0 or absf(p.y) > 54.0 or p.x > -180.0 and p.y < -20.0 and p.y > -28.0
		var inside: bool = absf(p.y) < 43.0 and p.x < -192.0 and p.x > -348.0
		if not (wild or inside) or not game.plan.nearest(p, 5.0).is_empty() or not _free(game, p, 2.4) or not land.on_board(p, 3.0):
			continue
		if inside and (off_paths(p) < 1.5 or off_lake(p) < 1.2 or absf(p.x + 250.0) < 9.0 and p.y < 8.0):
			continue
		var kind: String = ["tree0", "tree1", "tree3", "bush", "weeds", "bush"][k % 6]
		if inside and k % 6 != 2 or absf(p.y) > 54.0 and kind.begins_with("tree") and k % 2:
			kind = "bush"
		game.scenery.add(kind, p.x, p.y, r.randf() * TAU, {"scale": r.randf_range(0.7, 1.05), "tint": Color(r.randf_range(0.85, 1.2), r.randf_range(0.9, 1.1), r.randf_range(0.8, 1.05))})
	land.push()
	land.solidify()


static func _free(game, p: Vector2, far: float) -> bool:
	return game.scenery.under(p, far) < 0


static func _level(game, q: Array) -> void:
	var spec: Dictionary = game.scenery.KINDS[q[0]]
	var at := Vector2(q[1], q[2])
	if spec.get("flat", false):
		game.land.level(at, q[3], spec.box, game.land.at(at.x, at.y))
	if spec.has("bare"):
		game.land.wear(at, q[3], spec.box, spec.bare)
