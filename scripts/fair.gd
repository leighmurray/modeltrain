extends RefCounted
## Merrymead Gardens, west of Elderwick: a pleasure garden like the one in Copenhagen, with a lake, a palace, a theatre and rides among the
## trees. The village road runs on to its gate, and a line leaves the bend beyond the church, goes round the gardens and comes back to
## the same bend. They are a blueprint too, which can be set down anywhere else, and more than once: everything here is
## measured where they first stood, and a frame (`frames`) turns that into where a copy is. There the line comes round to meet itself,
## and joins whatever track is near. `fairground.gd` works everything, and `fairfolk.gd` the people, who keep to the paths.

const TrackPlan = preload("res://scripts/track.gd")
const Harbour = preload("res://scripts/harbour.gd")
const Outline = preload("res://scripts/outline.gd")
const Roads = preload("res://scripts/roads.gd")
const PLACE := Vector2i(-1, 0)
const NAMES := ["MERRYMEAD", "ROSEBANK", "FAIRLAWN", "LILY LAKE", "SUMMERFIELD", "PEACOCK PARK", "HOLLYHOCK", "MAYBOWER"]
const LEAVES := Vector2(-91.687, 38.160)  # where the line leaves the bend at Elderwick, and how far that has turned there. North is the same, mirrored
const OFF := deg_to_rad(33.96)
const EASY := 32.0
const SOUTH := 50.0
const WEST := -318.0
const LAKE := Vector2(-285, 6)
const WIDE := Vector2(20, 12)
const WATER := -0.75
const FOUNTAIN := Vector2(-250, -12)
const SITE := Rect2(-366, -61, 278, 126)      # the ground they take with them
const CORNER := 16.0
const MIDDLE := Vector2(-227, 2)
const TIP := Vector2(-106.4, 0)       # where the two ends of the line meet there, and where it goes on from
const TAILS := [Vector2(-92, 0), Vector2(-97, 0), Vector2(-101.5, 0)]      # a short one leaves more room to curve away
const GATE := Vector2(-178, 15)
const FOES := ["bush", "weeds", "tree0", "tree1", "tree2", "tree3", "tree4", "tree6", "sheep", "cow", "fence", "telegraph"]


## All the gardens there are, each as what turns places in this file into places on the railway.
static func frames(land) -> Array:
	var all: Array = land.sites.map(func(s): return s.at)
	if PLACE in land.boards and land.deep.get(PLACE, []).size() > 2 and land.deep[PLACE][2] == "fair":
		all.push_front(Transform2D.IDENTITY)
	return all


static func within(land, p: Vector2) -> bool:
	return land.claimed(p) or land.table_at(p) == PLACE and land.deep.get(PLACE, []).size() > 2 and land.deep[PLACE][2] == "fair"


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


static func _furnish(game, at := Transform2D.IDENTITY) -> void:
	var land = game.land
	var r := RandomNumberGenerator.new()
	r.seed = 37
	var away := not at.is_equal_approx(Transform2D.IDENTITY)
	var by := at.get_rotation()
	var put := func(kind: String, p: Vector2, turn: float, extra := {}) -> void:
		var to := at * p
		game.scenery.add(kind, to.x, to.y, turn - by, extra)
	Harbour._beside(game, "halt", at * Vector2(-250, SOUTH - 4.0), _name(game))
	for q in RIDES + [["garden_gate", -189, 14, PI / 2.0]]:
		_level(game, q[0], at * Vector2(q[1], q[2]), q[3] - by)
		put.call(q[0], Vector2(q[1], q[2]), q[3])
	_pave(land, at)
	for q in [["signpost", -183.5, 22.5, 0.3], ["bus", -162, 6, 0.0], ["bus", -149, 6, 0.0], ["car", -168, -5, 1.57], ["car", -163, -5, 1.57], ["car", -158, -5.4, 1.57], ["car", -148, -5, 1.57], ["car", -143, -4.8, 1.57], ["car", -165, -15, 1.57], ["car", -155, -15.2, 1.57], ["car", -150, -15, 1.57],
			["horse_and_cart", -137, 12, PI], ["bicycle", -184, 4, 0.2], ["bicycle", -184, 5, 0.3], ["bicycle", -184, 6, 0.1],
			["dragon_boat", -292, 3, 0.3], ["dragon_boat", -279, 8, 2.0], ["dragon_boat", -286, 12, 4.0], ["dragon_boat", -276, 1, 5.0],
			["parterre", -243.5, 9, 0.0], ["parterre", -256.5, 1.5, 0.0], ["parterre", -240, -15, 0.0], ["parterre", -260, -15, 0.0], ["parterre", -231, 9.5, 0.0], ["parterre", -205, 8.5, 0.0], ["parterre", -256, 27, 0.0], ["parterre", -244, 27, 0.0],
			["tea_table", -218.5, 30, 0.0], ["tea_table", -214, 29, 0.5], ["tea_table", -216.5, 34, 0.2], ["children", -327, 14, 0.4], ["gardener", -259, 21.6, 0.5]]:
		if not away or _clear_of_line(game, at * Vector2(q[1], q[2]), q[0]):
			put.call(q[0], Vector2(q[1], q[2]), q[3])
	for x in [-207.0, -217.0, -227.0, -237.0]:           # lanterns over the way in, and up from the station
		put.call("lantern_string", Vector2(x, 18.9), 0.0)
	for z in [37.0, 27.0]:
		for x in [-253.6, -246.4]:
			put.call("lantern_string", Vector2(x, z), PI / 2.0)
	for p in [[-196, 10.5], [-216, 11.3], [-238, 11.3], [-254.5, -3], [-245.5, -3], [-259, -22], [-241, -22], [-262, 15], [-262, -2], [-276, 23.5], [-294, 23.5], [-309.5, 14], [-309.5, -2], [-276, -13], [-295, -13], [-318, 10.5], [-334, 12.5], [-318, 16.5], [-222, 1], [-205, -1]]:
		put.call("garden_lamp", Vector2(p[0], p[1]), 0.0)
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
					if off_paths(p) > 0.9 and off_lake(p) > 1.17 and _free(game, at * p, 2.3) and absf(p.y) < 41.0 and p.x < -193.0:
						put.call("bench" if bench else "flower_bed", p, PI / 2.0 - (-out).angle())
				gone += 5.0
			gone -= a.distance_to(b)
	for q in TREES:
		var p := Vector2(q[1], q[2])
		if _free(game, at * p, 2.0) and off_paths(p) > 0.6:
			put.call(q[0], p, r.randf() * TAU, {"scale": r.randf_range(0.75, 0.95)})
	for k in 46:                                     # hedges at the edges of the table
		if k % 15 != 9:
			put.call("hedge", Vector2(-350.0 + 4.0 * k, -58.6), 0.0)
		if k % 13 != 7:
			put.call("hedge", Vector2(-350.0 + 4.0 * k, 62.6), 0.0)
	for k in 420:                                    # shrubs in the gardens; trees beyond the line and in the corners
		var p := Vector2(r.randf_range(-362, -94 if away else -126), r.randf_range(-58, 62))
		var wild: bool = p.x < -336.0 and (p - Vector2(WEST, 0)).length() > 47.0 or absf(p.y) > 54.0 or p.x > -180.0 and p.y < -20.0 and p.y > -28.0 or away and p.x > -140.0 and absf(p.y - 8.0) > 20.0
		var inside: bool = absf(p.y) < 43.0 and p.x < -192.0 and p.x > -348.0
		if not (wild or inside) or not game.plan.nearest(at * p, 5.0).is_empty() or not _free(game, at * p, 2.4) or not land.on_board(at * p, 3.0):
			continue
		if inside and (off_paths(p) < 1.5 or off_lake(p) < 1.2 or absf(p.x + 250.0) < 9.0 and p.y < 8.0):
			continue
		var kind: String = ["tree0", "tree1", "tree3", "bush", "weeds", "bush"][k % 6]
		if inside and k % 6 != 2 or absf(p.y) > 54.0 and kind.begins_with("tree") and k % 2:
			kind = "bush"
		put.call(kind, p, r.randf() * TAU, {"scale": r.randf_range(0.7, 1.05), "tint": Color(r.randf_range(0.85, 1.2), r.randf_range(0.9, 1.1), r.randf_range(0.8, 1.05))})
	land.push()
	land.solidify()


static func _free(game, p: Vector2, far: float) -> bool:
	return game.scenery.under(p, far) < 0


## Platforms that share a name are one station, so each of the gardens needs its own.
static func _name(game) -> String:
	for n in NAMES:
		if not game.scenery.of("halt").any(func(i): return i.name == n):
			return n
	return ""


static func _pave(land, at: Transform2D) -> void:
	for q in paths():
		for i in q[1].size() - 1:
			land.pave(at * q[1][i], at * q[1][i + 1], q[0])


static func _clear_of_line(game, p: Vector2, kind: String) -> bool:
	var wide: float = minf(game.scenery.KINDS[kind].box[0], 4.0)
	return game.plan.nearest(p, wide + 1.8).is_empty() and Roads.nearest(game, p, 3.6).is_empty()


static func _level(game, kind: String, at: Vector2, turn: float) -> void:
	var spec: Dictionary = game.scenery.KINDS[kind]
	if spec.get("flat", false):
		game.land.level(at, turn, spec.box, game.land.at(at.x, at.y))
	if spec.has("bare"):
		game.land.wear(at, turn, spec.box, spec.bare)


# --- set down by hand -------------------------------------------------------------

## The frame that puts the middle of the gardens here, turned this way.
static func standing(p: Vector2, turn: float) -> Transform2D:
	return Transform2D(turn, p - MIDDLE.rotated(turn))


static func _site(at: Transform2D) -> Dictionary:
	return {"kind": "fair", "at": at, "rect": SITE, "round": CORNER}


## How far to move them for them to come up against the land, if they are only near it.
static func gap(land, at: Transform2D) -> Vector2:
	var site := _site(at)
	var best := -INF
	var on := Vector2.ZERO
	for ring_ in land.loops:
		for n in range(0, ring_.size(), 3):
			var p: Vector2 = land.spot(ring_[n])
			var d: float = land.inside(site, p)
			if d > best:
				best = d
				on = p
	if best >= 0.0:
		return Vector2.ZERO
	var q := at.affine_inverse() * on - SITE.get_center()
	var out := (q.abs() - SITE.size / 2.0 + Vector2.ONE * CORNER).max(Vector2.ZERO) * q.sign()
	return at.basis_xform(out.normalized()) * -best


## Their line when it stands by itself: out from the tip, round, and back to it.
static func ring() -> PackedVector2Array:
	var pts := TrackPlan.curve(TIP, Vector2.LEFT, Vector2(-172, SOUTH), Vector2.LEFT)
	pts.append(Vector2(WEST, SOUTH))
	pts.append_array(_arc(Vector2(WEST, SOUTH - 40.0), 40.0, PI / 2.0, PI))
	pts.append_array(_arc(Vector2(WEST, 40.0 - SOUTH), 40.0, PI, PI * 1.5))
	pts.append_array(TrackPlan.curve(Vector2(-172, -SOUTH), Vector2.RIGHT, TIP, Vector2.RIGHT))
	return TrackPlan.even(pts)


## What is wrong with setting them down here, or "".
static func why_not_at(game, at: Transform2D) -> String:
	var land = game.land
	var site := _site(at)
	if frames(land).size() > 7:
		return "That is as many gardens as there is room for"
	var made := {}
	var low: Vector2i = land.boards[0]
	var high := low
	for b in land.boards:
		low = low.min(b)
		high = high.max(b)
	var touches := false
	for y in range(0, int(SITE.size.y) + 1, 3):
		for x in range(0, int(SITE.size.x) + 1, 3):
			var p := at * (SITE.position + Vector2(x, y))
			if land.inside(site, p) < 0.0:
				continue
			var b: Vector2i = land.table_at(p)
			low = low.min(b)
			high = high.max(b)
			if not land.on_board(p):
				continue
			if not made.has(b):
				made[b] = Outline.made(game, b)
			if made[b] or land.claimed(p):
				return "That ground belongs to another place"
			var k: int = land.point(p)
			if land.locked[k] or land.sunk[k] or land.roof[k] > -90.0:
				return "There is a tunnel or a turntable there"
			touches = true
	if (high.x - low.x + 1) * (high.y - low.y + 1) > land.MOST:
		return "That is further than there is room for"
	for e in game.plan.alive():
		var pts: PackedVector2Array = game.plan.edges[e].pts
		for n in range(0, pts.size(), 10):
			if land.inside(site, pts[n]) > -3.0:
				return "There is track there"
	for lane in game.scenery.lanes():
		for n in range(0, lane.size(), 2):
			if land.inside(site, lane[n]) > 0.5:
				return "There is a road there"
	for i in game.scenery.items.values():
		var p := Vector2(i.x, i.z)
		if i.kind in FOES or land.inside(site, p) < -25.0:
			continue
		var wide: float = game.scenery.KINDS[i.kind].box[0]
		if land.inside(site, p) > (-wide if wide > 1.5 else 0.0) and not game.scenery.KINDS[i.kind].get("many", false):
			return "%s is in the way" % game.scenery.label(i.kind)
	if not touches:
		touches = gap(land, at).length() < 1.5     # or only just beside the land
	return "" if touches else "Set them down against the land, so that they join on to it"


## Shape the ground of the place, easing into whatever land lies round it.
static func _ground(land, site: Dictionary) -> void:
	var n := FastNoiseLite.new()
	n.seed = 71
	n.frequency = 0.02
	var at: Transform2D = site.at
	var back := at.affine_inverse()
	var all: Rect2 = (at * SITE).grow(1.0)
	land.ink()
	var was: PackedFloat32Array = land.base.duplicate()
	var middle := SITE.get_center()
	for j in range(maxi(0, floori((all.position.y - land.Z0) / land.STEP)), mini(land.D, ceili((all.end.y - land.Z0) / land.STEP) + 1)):
		for i in range(maxi(0, floori((all.position.x - land.X0) / land.STEP)), mini(land.W, ceili((all.end.x - land.X0) / land.STEP) + 1)):
			var p := Vector2(land.X0 + i * land.STEP, land.Z0 + j * land.STEP)
			var d: float = land.inside(site, p)
			if d < -0.6:
				continue
			var q := back * p
			var k: int = j * land.W + i
			var h: float = height(q, n)
			if d < 11.0:
				var away := (q - middle).abs() - SITE.size / 2.0 + Vector2.ONE * CORNER
				var out := away.max(Vector2.ZERO) if away.x > 0.0 and away.y > 0.0 else (Vector2(1, 0) if away.x > away.y else Vector2(0, 1))
				var o: Vector2 = at * (q + out.normalized() * (q - middle).sign() * (d + 1.6))
				if land._has(o):
					h = lerpf(maxf(was[land.point(o)], land.water_at(o) + 0.3), h, smoothstep(0.0, 11.0, d))
			land.base[k] = h
			land.mask[k * 4] = 255
			land.mask[k * 4 + 1] = 0
			land.mask[k * 4 + 2] = 30 if _mown(q) else 0
			land.unpaint(k)
			if off_lake(q) < 1.3:
				land.pool[k] = WATER
			land._settle(k)
	land.wet_ink = true


static func _mown(p: Vector2) -> bool:
	return absf(p.y) < 45.0 and p.x < -186.0 and (p.x > WEST or p.distance_to(Vector2(WEST, clampf(p.y, -10.0, 10.0))) < 36.0)


## How long the end of their line should be, and what it can join from there: [tail, pieces].
static func best_join(game, at: Transform2D, tries := 14) -> Array:
	var site := _site(at)
	var best := [TAILS[0], []]
	game.builder.promised = func(p: Vector2) -> bool: return game.land.inside(site, p) > 0.0
	for tail in TAILS:
		var found := joins(game, {"at": at * tail, "way": at.basis_xform(Vector2.RIGHT).normalized(), "up": 0.0}, [], tries)
		if found.size() > best[1].size():
			best = [tail, found]
		if found.size() > 1:
			break
	game.builder.promised = Callable()
	return best


## Where their line can join other track: [what is laid, where to], for one way along it and for the other.
static func joins(game, a: Dictionary, not_these := [], tries := 14) -> Array:
	var plan = game.plan
	var could := []
	for e in plan.alive():
		if e in not_these or plan.edges[e].has("bridge"):
			continue
		var x := 6.0
		while x < plan.edges[e].len - 6.0:
			var q: Vector2 = plan.at(e, x)
			var v: Vector2 = q - a.at
			var l := v.length()
			if l < 200.0 and l > 30.0 and v.dot(a.way) > 0.3 * l and absf(plan.up(e, x)) < 7.0 and plan.way(e, x) == 0 and not game.hidden(q):
				for s in [1.0, -1.0]:
					var h: Vector2 = plan.heading(e, x) * s
					if h.dot(a.way) < -0.6:
						continue
					# two arcs: the sharper the turns for the distance, the longer it is
					var off: float = absf(a.way.angle_to(v)) + absf(v.angle_to(h))
					if l / maxf(off, 0.01) > 25.0:
						could.append([l * (1.0 + 0.3 * off) + 6.0 * absf(plan.up(e, x)), e, x, h, q])
			x += 7.0
	could.sort_custom(func(m, n): return m[0] < n[0])
	var found := []
	for c in could:
		if tries <= 0 or found.size() > 1:
			break
		if not found.is_empty() and found[0][1].dot(c[3]) > -0.2:
			continue
		var pts := TrackPlan.curve(a.at, a.way, c[4], c[3])
		if pts.size() < 3 or TrackPlan.tightest(TrackPlan.even(pts)) < game.builder.MIN_RADIUS:
			continue
		tries -= 1
		var b := {"at": c[4], "edge": c[1], "along": c[2], "way": -c[3], "up": plan.up(c[1], c[2])}
		var piece: Dictionary = game.builder.propose(a, b)
		if piece.why == "" and (found.is_empty() or _apart(found[0][0].pts, piece.pts)):
			found.append([piece, c[3]])
			if a.has("end"):                 # laid at once, so that the next one sees it
				game.builder.lay(piece.pts, a, b, piece.ups, piece.span)
				return found + _other_way(game, a, could, c[3], tries)
	return found


## Do two pieces from the same points keep clear of each other, once they have parted?
static func _apart(one: PackedVector2Array, two: PackedVector2Array) -> bool:
	for n in range(ceili(27.0 / TrackPlan.GRAIN), two.size(), 6):
		for m in range(0, one.size(), 4):
			if one[m].distance_to(two[n]) < 4.5:
				return false
	return true


static func _other_way(game, a: Dictionary, could: Array, first: Vector2, tries: int) -> Array:
	for c in could:
		if tries <= 0:
			break
		if first.dot(c[3]) > -0.2:
			continue
		var hit: Array = game.plan.nearest(c[4], 0.6)     # the other may have cut this piece in two
		if hit.is_empty() or hit[2] < 6.0 or hit[2] > game.plan.edges[hit[1]].len - 6.0:
			continue
		var b := {"at": c[4], "edge": hit[1], "along": hit[2], "way": -c[3], "up": game.plan.up(hit[1], hit[2])}
		var piece: Dictionary = game.builder.propose(a, b)
		if piece.pts.size() < 3:
			continue
		tries -= 1
		if piece.why == "":
			game.builder.lay(piece.pts, a, b, piece.ups, piece.span)
			return [[piece, c[3]]]
	return []


## Set them down here, where nothing is in the way (`why_not_at`).
static func set_down(game, at: Transform2D) -> void:
	var land = game.land
	var scenery = game.scenery
	var site := _site(at)
	# the ground, and whatever land is wanting under it
	var all: Rect2 = (at * SITE).grow(1.0)
	var squares := {}
	var a := Vector2i(((all.position - land.HOME) / land.STEP).floor())
	var z := Vector2i(((all.end - land.HOME) / land.STEP).ceil())
	var filled := []                         # corners that would leave a notch against the land are filled out square
	for turn in 4:
		var way_out := Vector2(1, 1).rotated(PI / 2.0 * turn).round()
		var corner := SITE.get_center() + SITE.size / 2.0 * way_out
		if land.on_board(at * (corner + way_out * Vector2(3, -8))) or land.on_board(at * (corner + way_out * Vector2(-8, 3))):
			filled.append(Rect2(corner, Vector2.ZERO).expand(corner - way_out * CORNER))
	var back := at.affine_inverse()
	var step: Vector2 = back.basis_xform(Vector2(land.STEP, 0))
	var core := SITE.size / 2.0 - Vector2.ONE * CORNER
	var middle := SITE.get_center()
	for y in range(a.y, z.y):
		var q: Vector2 = back * ((Vector2(a.x, y) + Vector2.ONE * 0.5) * land.STEP + land.HOME)
		for x in range(a.x, z.x):
			if SITE.has_point(q):
				var d := (q - middle).abs() - core
				if d.x < 0.0 or d.y < 0.0 or d.length_squared() < CORNER * CORNER or filled.any(func(r): return r.has_point(q)):
					var c := Vector2i(x, y)
					if not Outline._is_land(land, c):
						squares[c] = true
			q += step
	land.hush = true
	scenery.loading = true
	if not squares.is_empty():
		Outline.join(game, squares, {"ids": [], "items": []})
	for i in scenery.items.values():
		if land.inside(site, Vector2(i.x, i.z)) > -1.0:
			scenery.remove(i.id)
	_ground(land, site)
	land.sites.append(site)
	# the line
	var b = game.builder
	var stub: Vector2 = best_join(game, at)[0]
	var edges: int = game.plan.edges.size()
	var loop: PackedVector2Array = at * ring()
	var first: int = b.lay(loop, {}, {}, _flat(loop)).x
	var tail: PackedVector2Array = at * TrackPlan.even(PackedVector2Array([TIP, TIP.lerp(stub, 0.5), stub]))
	var end: Vector2i = b.lay(tail, {}, {}, _flat(tail))
	site.joined = joins(game, {"at": game.plan.end_pos(end), "end": end, "way": game.plan.end_heading(end), "up": 0.0}, [first, end.x]).size()
	# the road from the gate, and on to another if one is near
	var way := at.basis_xform(Vector2.RIGHT).normalized()
	var road := Roads.even(PackedVector2Array([at * GATE, at * Vector2(-130, GATE.y), at * Vector2(-90, GATE.y)]))
	Roads.lay(game, road)
	var reach := []
	for lane in scenery.lanes():
		for k in range(0, lane.size(), 4):
			var v: Vector2 = lane[k] - road[-1]
			if v.length() > 8.0 and v.length() < 150.0 and v.dot(way) > 0.2 * v.length() and land.inside(site, lane[k]) < -2.0:
				reach.append([v.length(), lane[k]])
	reach.sort_custom(func(m, o): return m[0] < o[0])
	for k in range(0, mini(reach.size(), 60), 5):
		var from: Dictionary = Roads.snap(game, road[-1])
		var on: Dictionary = Roads.propose(game, from, reach[k][1])
		if on.why == "":
			Roads.lay(game, on.pts, from, on.b)
			break
	_furnish(game, at)
	scenery.loading = false
	scenery.sorted.clear()
	scenery.clear_trees()
	game.crew.signals.plant(land.boards, (at * SITE).grow(200.0 if site.joined else 20.0))
	game.crew.forget()
	game.fairfolk.reset()
	var tables := {}
	for b_ in land.boards:
		if land.rect(b_).grow(2.0).intersects(all):
			tables[b_] = true
	game.show_some(tables.keys(), range(edges, game.plan.edges.size()))
	game.life.reset()
