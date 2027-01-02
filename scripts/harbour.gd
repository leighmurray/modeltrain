extends RefCounted
## Two tables joined on to the east of Elderwick: a river valley with a tall viaduct across it, and
## the harbour it runs down to. They are cut lower than the other tables, so that the line can stand
## high above the water. It climbs out of Elderwick, crosses the valley on a curve, comes down round
## the harbour to the quay, and goes back up the river bank to the mill, under its own viaduct.

const TrackPlan = preload("res://scripts/track.gd")
const Bridges = preload("res://scripts/bridges.gd")
const VALLEY := Vector2i(1, 0)
const PORT := Vector2i(1, 1)
const FLOOR := -11.0
const WATER := -7.2
const QUAY := -5.8            # the level of the track beside the water
const DECK := 2.4             # and of the track on the viaduct
const RING := Vector2(246, 132)          # the middle of the long curve round the harbour
const RIVER := [Vector2(206, -75), Vector2(199, -55), Vector2(177, -26), Vector2(200, 4), Vector2(232, 30), Vector2(243, 60), Vector2(250, 92)]


## Is there room for it, and the main line to join it to?
static func why_not(game) -> String:
	for b in [VALLEY, PORT]:
		if b in game.land.boards:
			return "There is already a table where the harbour would go"
	if not Vector2i.ZERO in game.land.boards:
		return "There is no first table to join it to"
	for b in game.land.boards:
		if absi(b.x - 1) > 2 or b.x < 0 or b.y < 0 or b.y > 1 or b.x > 2:
			return "There are too many tables to add the harbour as well"
	var start := _start(game)
	var pts := _main(start[0], start[1])
	for i in range(0, pts.size(), 4):
		if pts[i].x > 122.0:
			break
		if i * TrackPlan.GRAIN > 30.0 and not game.plan.nearest(pts[i], 4.3).is_empty():
			return "There is track where the harbour line would run"
		var id: int = game.scenery.under(pts[i], 1.8)
		if id >= 0 and game.scenery.KINDS[game.scenery.items[id].kind].box[0] > 1.5 and game.scenery.items[id].kind != "fence":
			return "%s is where the harbour line would run" % game.scenery.label(game.scenery.items[id].kind)
	return ""


## Where the line begins: [place, heading, how it joins], off the main line if that is where it was.
static func _start(game) -> Array:
	var hit: Array = game.plan.nearest(Vector2(67.5, 46.4), 2.0)
	if hit.is_empty() or game.plan.up(hit[1], hit[2]) != 0.0 or hit[2] < 4.0 or hit[2] > game.plan.edges[hit[1]].len - 4.0:
		return [Vector2(67.5, 50.0), Vector2.RIGHT, {}]
	var way: Vector2 = game.plan.heading(hit[1], hit[2])
	return [hit[3], way if way.x > 0.0 else -way, {"at": hit[3], "edge": hit[1], "along": hit[2], "up": 0.0}]


static func _river(p: Vector2) -> float:
	var best := INF
	for i in RIVER.size() - 1:
		for k in 6:
			var a: Vector2 = RIVER[i].cubic_interpolate(RIVER[i + 1], RIVER[maxi(i - 1, 0)], RIVER[mini(i + 2, RIVER.size() - 1)], k / 6.0)
			var b: Vector2 = RIVER[i].cubic_interpolate(RIVER[i + 1], RIVER[maxi(i - 1, 0)], RIVER[mini(i + 2, RIVER.size() - 1)], (k + 1) / 6.0)
			best = minf(best, p.distance_to(Geometry2D.get_closest_point_to_segment(p, a, b)))
	return best


## How far from the water, negative in it.
static func shore(p: Vector2) -> float:
	var q := (p - Vector2(262, 122)) / Vector2(54, 38)
	var square := 3.0 if q.y < 0.0 else 12.0              # a natural shore to the north, a built quay to the south
	var basin := (pow(pow(absf(q.x), square) + pow(absf(q.y), square), 1.0 / square) - 1.0) * 40.0
	if q.y > 0.0:
		basin = maxf(basin, p.y - 158.0)
	var mouth := minf(p.distance_to(Geometry2D.get_closest_point_to_segment(p, Vector2(222, 142), Vector2(180, 166))), p.distance_to(Geometry2D.get_closest_point_to_segment(p, Vector2(180, 166), Vector2(160, 204)))) - 9.0
	var race := minf(p.distance_to(Geometry2D.get_closest_point_to_segment(p, Vector2(169.4, -33), Vector2(169.4, -17))), p.distance_to(Geometry2D.get_closest_point_to_segment(p, Vector2(169.4, -17), Vector2(182, -8)))) - 1.1      # to the millwheel
	mouth = minf(mouth, race)
	return minf(minf(_river(p) - 6.5 if p.y < 96.0 else INF, basin), mouth)


static func height(p: Vector2, n: FastNoiseLite) -> float:
	var rough := n.get_noise_2d(p.x, p.y)
	var out := shore(p) + (2.2 * rough if p.y < 150.0 else 0.0)
	if out < 0.0:
		return WATER - 0.35 - 2.6 * smoothstep(0.0, 6.0, -out) + 0.3 * rough
	var low: float = QUAY + 0.15 + 0.5 * rough
	if p.y > 157.9 and p.x > 212.0 and p.x < 316.0:
		return QUAY + 0.15
	low = lerpf(WATER - 0.3, low, smoothstep(0.0, 1.6 if p.y > 100.0 and p.x > 214.0 else 4.5, out))
	var hills := 2.2 + 11.0 * smoothstep(-0.25, 0.6, n.get_noise_2d(p.x * 0.5 + 90.0, p.y * 0.5))
	# the valley side to the west, and to the east the slope that the long curve comes down
	var west := smoothstep(151.0, 133.0, p.x + 3.0 * rough)
	var r := p.distance_to(RING)
	var across := smoothstep(252.0 + 0.25 * maxf(0.0, -p.y), 312.0, p.x + 6.0 * rough)
	var round := smoothstep(80.0, 112.0, r) * smoothstep(262.0, 306.0, p.x) * (1.0 - smoothstep(150.0, 172.0, p.y) * smoothstep(352.0, 330.0, p.x))
	var east := lerpf(across, round, smoothstep(10.0, 52.0, p.y))
	var top := lerpf(hills, 2.2, smoothstep(26.0, 9.0, absf(r - 110.0)) * smoothstep(-10.0, 20.0, p.y))      # lower along the line
	top = lerpf(top, 1.6, west * smoothstep(30.0, 42.0, p.y) * smoothstep(74.0, 62.0, p.y))
	if p.y > 152.0:
		top = minf(top, 3.0)
	return lerpf(low, top, maxf(west, east))


## The line from just beyond Elderwick station round to the quay.
static func _main(from: Vector2, heading: Vector2) -> PackedVector2Array:
	var pts := TrackPlan.curve(from, heading, Vector2(119.6, 50.0), Vector2.RIGHT)
	# one curve to the left and then the long one to the right, sized so that they just touch
	var d := RING - Vector2(119.6, 50.0)
	var r := (d.length_squared() - 110.0 * 110.0) / (2.0 * (110.0 - d.y))
	var turn := atan2(d.x, d.y + r)
	pts.append_array(_bend(Vector2(119.6, 50.0 - r), r, PI / 2.0, PI / 2.0 - turn))
	pts.append_array(_bend(RING, 110.0, -PI / 2.0 - turn, 0.0))
	pts.append_array(_bend(Vector2(316, 132), 40.0, 0.0, PI / 2.0))
	return TrackPlan.even(pts)


static func _bend(c: Vector2, r: float, a: float, b: float) -> PackedVector2Array:
	var out := PackedVector2Array()
	var n := int(absf(b - a) * r / 0.6)
	for i in range(1, n + 1):
		out.append(c + Vector2.from_angle(lerpf(a, b, float(i) / n)) * r)
	return out


static func _lay(game, pts: PackedVector2Array, a: Dictionary, ups: PackedFloat32Array) -> Vector2i:
	return game.builder.lay(pts, a, {}, ups, Bridges.needed(pts, ups, game.land))


static func _flat(pts: PackedVector2Array) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	out.resize(pts.size())
	out.fill(QUAY)
	return out


## Join it all on, track, buildings and trains.
static func build(game, fresh := true) -> void:
	var land = game.land
	var plan = game.plan
	land.deep[VALLEY] = [FLOOR, WATER]
	land.change(land.boards + [VALLEY], VALLEY, "harbour")
	land.deep[PORT] = [FLOOR, WATER]
	land.change(land.boards + [PORT], PORT, "harbour")
	game._press_in()
	game._tables_changed()
	game.scenery.loading = true
	# out of Elderwick, over the viaduct, and down to the water
	var start := _start(game)
	var pts := _main(start[0], start[1])
	var l := TrackPlan.measure(pts)
	var turned := 0.0                        # where the line starts down: a little past the top of the curve
	for i in pts.size():
		if pts[i].x < 268.0:
			turned = l * i / (pts.size() - 1)
	var ups := TrackPlan.climb(pts, [[26.0, 0.0], [26.0 + DECK / 0.036, DECK], [turned, DECK], [l - 2.0, QUAY]])
	var quay := _lay(game, pts, start[2], ups)
	# two roads along the quay
	var a := Vector2(316, 172)
	var b := Vector2(204, 172)
	pts = TrackPlan.even(PackedVector2Array([a, b]))
	_lay(game, pts, {}, _flat(pts))
	pts = TrackPlan.curve(a, Vector2.LEFT, a + Vector2(-38, 5.2), Vector2.LEFT)
	pts.append_array(TrackPlan.curve(b + Vector2(38, 5.2), Vector2.LEFT, b, Vector2.LEFT))
	pts = TrackPlan.even(pts)
	_lay(game, pts, {}, _flat(pts))
	# over the harbour mouth on timber, and up the river bank
	pts = PackedVector2Array([b, Vector2(200, 172)])
	pts.append_array(_bend(Vector2(200, 132), 40.0, PI / 2.0, PI))
	pts.append(Vector2(160, -46))
	pts = TrackPlan.even(pts)
	_lay(game, pts, {}, _flat(pts))
	assert(quay.x >= 0)
	_furnish(game)
	if fresh:                # somebody's own layout is left as they made it
		_brighten(game)
	game.scenery.loading = false
	game.scenery.sorted.clear()
	game.scenery.settle()
	game.scenery.replant()
	game.builder.undos.clear()


static func _put(game, kind: String, x: float, z: float, turn := 0.0, extra := {}) -> void:
	var spec: Dictionary = game.scenery.KINDS[kind]
	if spec.get("flat", false):
		game.land.level(Vector2(x, z), turn, spec.box, maxf(game.land.at(x, z), QUAY + 0.1))
	game.scenery.add(kind, x, z, turn, extra)


static func _beside(game, kind: String, p: Vector2, title := "") -> void:
	var s: Array = game.scenery.beside_track(kind, p)
	game.land.level(s[0], s[1], game.scenery.KINDS[kind].box, s[2])
	game.scenery.add(kind, s[0].x, s[0].y, s[1], {"y": s[2], "name": title})


static func _furnish(game) -> void:
	var land = game.land
	var r := RandomNumberGenerator.new()
	r.seed = 12
	# streets and yards
	for row in [[Vector2(214, 163), Vector2(314, 163), 5.5], [Vector2(212, 188), Vector2(330, 188), 3.0], [Vector2(168, 99), Vector2(206, 99), 5.0],
			[Vector2(170, 83), Vector2(204, 83), 1.8], [Vector2(169, 83), Vector2(169, 101), 1.8], [Vector2(262, 77), Vector2(300, 79), 1.8], [Vector2(287, 78), Vector2(287, 82), 3.4], [Vector2(203, 101), Vector2(207, 124), 2.2]]:
		land.pave(row[0], row[1], row[2])
	# along the railway
	_beside(game, "halt", Vector2(288, 167), "GULL HAVEN")
	_beside(game, "fish_market", Vector2(262, 183))
	_beside(game, "mill", Vector2(165, -25))
	_put(game, "signal_box", 332, 160)
	_put(game, "water_tower", 322, 163)
	_beside(game, "water_crane", Vector2(222, 168))
	# the quay
	for k in 12:
		_put(game, "quay_wall", 218.0 + k * 8.0, 158.0, PI)
	_put(game, "harbour_crane", 262, 161.6, PI)
	_put(game, "puffer", 259, 154.4)
	_put(game, "fishing_boat", 300, 155.6, PI)
	_put(game, "fishing_boat", 233, 112, 0.5)
	_put(game, "rowing_boat", 214, 113, 1.3)
	_put(game, "rowing_boat", 274, 91, 0.3)
	_put(game, "rowing_boat", 281, 92.5, 2.8)
	_put(game, "buoy", 268, 122)
	_put(game, "angler", 241, 158.9, PI)
	for row in [["crates", 247.5, 161.5, 0.1], ["barrels", 252.5, 164.2, 0.4], ["lobster_pots", 232, 160.6, 0.1], ["lobster_pots", 226.5, 161.0, -0.3], ["crates", 303, 160.6, 1.4], ["barrels", 308, 161, 0.0], ["bicycle", 274.5, 164.4, 0.2], ["hoarding", 236, 167.2, 0.0]]:
		_put(game, row[0], row[1], row[2], row[3])
	for x in [222, 238, 254, 272, 296, 311]:
		_put(game, "platform_lamp", x, 160.4)
	_put(game, "lighthouse", 187, 184)
	# the town, looking over the water to the quay
	for row in [["terrace", 177, 92, 0.0], ["inn", 191, 92, 0.0], ["shop", 201.6, 92.5, 0.0], ["house_white", 177, 76, 0.0], ["cottage", 187, 75.5, 0.1], ["house_stone", 197, 75, -0.1], ["cottage", 172, 112, 0.0], ["house_brick", 183, 113, 0.0],
			["net_loft", 202, 117, 0.0], ["net_loft", 197, 118.5, 0.0], ["net_loft", 205, 126, 0.3]]:
		_put(game, row[0], row[1], row[2], row[3])
	for row in [["phone_box", 184, 98, 0.0], ["post_box", 198.2, 98, 0.0], ["bench", 174, 98.3, 0.0], ["bench", 206.5, 106, 1.3], ["bicycle", 195, 97.7, 0.1], ["bicycle", 181.2, 98.0, 3.0], ["bus", 176.5, 101.4, 0.0], ["car", 193, 102.6, PI], ["lobster_pots", 200.5, 122, 0.3], ["crates", 197, 123.5, 0.6],
			["barrels", 184.6, 97.0, 0.3], ["figure1", 187, 99, 1.0], ["figure2", 188.1, 99.3, 2.6], ["figure1", 200, 99, -1.2], ["figure2", 204, 104, 0.4], ["weeds", 203.5, 114.5, 0.5]]:
		_put(game, row[0], row[1], row[2], row[3])
	# the church on the far shore
	_put(game, "church", 288, 67)
	_put(game, "wedding", 287, 78)
	_put(game, "cottage", 268, 70, 0.1)
	_put(game, "house_white", 276, 62, 0.0)
	# the farm to the east
	_put(game, "barn", 331, 96, -0.3)
	_put(game, "hay_cart", 324, 104, 0.4)
	_put(game, "churns", 334, 102.5)
	_put(game, "scarecrow", 334, 120, -PI / 2.0)
	for row in [["cow", 326, 126, 0.4], ["cow", 331, 132, 2.0], ["sheep", 340, 110, 0.3], ["sheep", 342, 113, 1.9], ["sheep", 338, 114, 4.0]]:
		_put(game, row[0], row[1], row[2], row[3])
	# the road along the front
	for row in [["broken_lorry", 297, 188, 0.0], ["bus", 236, 187.4, PI], ["car", 318, 188.8, 0.1], ["hoarding", 279, 184.6, 0.0], ["bicycle", 252.5, 186.3, 0.1], ["crates", 271.6, 186.6, 0.2], ["barrels", 250, 187, 0.5], ["bench", 224, 184.5, 0.0], ["phone_box", 229, 184.6, 0.0], ["weeds", 285, 184.5, 0.0]]:
		_put(game, row[0], row[1], row[2], row[3])
	for x in [216, 244, 272, 306, 326]:
		_put(game, "platform_lamp", x, 185.2)
	_put(game, "cottage", 171, -48, 0.0)
	for j in range(roundi((-38.0 - land.Z0) / land.STEP), roundi((-4.0 - land.Z0) / land.STEP)):      # the millrace, past the back of the mill
		for i in range(roundi((168.0 - land.X0) / land.STEP), roundi((186.0 - land.X0) / land.STEP)):
			var p := Vector2(land.X0 + i * land.STEP, land.Z0 + j * land.STEP)
			if shore(p) < 0.3:
				land.base[j * land.W + i] = minf(land.base[j * land.W + i], WATER - 0.9)
				land._settle(j * land.W + i)
	# willows by the river, poplars by the farm, birches up the valley, and woods on the hills
	for z in range(-54, 84, 11):
		for s in [-1.0, 1.0]:
			for x in range(0, 60):
				var at := Vector2(206 + s * (60 - x), z + r.randf_range(-3, 3))
				if shore(at) < r.randf_range(5.0, 8.0):
					_plant(game, r, "tree5" if r.randf() < 0.6 else "tree3", at)
					break
	for k in 7:
		_plant(game, r, "tree4", Vector2(319 + k * 4.2, 88.0 - k * 0.5))
	for clump in 46:
		var at := Vector2(r.randf_range(128, 360), r.randf_range(-58, 186))
		var high: float = land.at(at.x, at.y)
		var kind: String = "tree2" if high > 6.0 and r.randf() < 0.7 else ["tree0", "tree1", "tree3", "tree3"][r.randi() % 4]
		for k in r.randi_range(3, 8):
			_plant(game, r, kind if r.randf() < 0.8 else "tree1", at + Vector2(r.randfn(0, 6.5), r.randfn(0, 6.5)))
	for k in 260:
		_plant(game, r, "bush" if k % 2 else "weeds", Vector2(r.randf_range(126, 362), r.randf_range(-58, 189)))
	land.push()
	land.solidify()


static func _plant(game, r: RandomNumberGenerator, kind: String, p: Vector2) -> void:
	var small := kind in ["bush", "weeds"]
	if not game.land.on_board(p, 3.0) or shore(p) < (1.5 if small else 3.5) and p.x > 130.0 or game.scenery.under(p, 0.6 if small else 2.6) >= 0:
		return
	if not game.plan.nearest(p, 3.2 if small else 6.0).is_empty():
		return
	var k: int = (clampi(roundi((p.y - game.land.Z0) / game.land.STEP), 0, game.land.D - 1) * game.land.W + clampi(roundi((p.x - game.land.X0) / game.land.STEP), 0, game.land.W - 1)) * 4
	if game.land.mask[k] < 120 and not small:        # not in the street
		return
	game.scenery.add(kind, p.x, p.y, r.randf() * TAU, {"scale": r.randf_range(0.7, 1.15), "tint": Color(r.randf_range(0.8, 1.25), r.randf_range(0.85, 1.1), r.randf_range(0.7, 1.05))})


## Elderwick itself, a little more lived in than when it was first built.
static func _brighten(game) -> void:
	var n := 0
	for i in game.scenery.items.values():
		if i.x > 120.0:
			continue
		if i.kind in ["tree1", "tree0"]:
			n += 1
			if n % 4 == 0:
				i.kind = "tree3"
			elif n % 19 == 0:
				i.kind = "tree4"
		elif i.kind == "bush":
			n += 1
			if n % 3 == 0:
				i.kind = "weeds"
	game.scenery.sorted.clear()
	for row in [["phone_box", 30, 30], ["post_box", 24, 31], ["bicycle", -30, 31], ["bench", 42, 32], ["hoarding", 56, 32], ["hay_cart", -60, 10], ["scarecrow", -40, 4], ["crates", 52, 52], ["barrels", 38, 62], ["churns", -84, 30], ["bicycle", 20, 18], ["bus", 6, 26]]:
		for k in 60:
			var p := Vector2(row[1], row[2]) + Vector2.from_angle(k * 2.4) * sqrt(k) * 1.3
			if game.scenery.under(p, 1.8) < 0 and game.scenery.fits(row[0], p, 0.0) == "" and absf(game.land.at(p.x + 1.5, p.y) - game.land.at(p.x - 1.5, p.y)) < 0.5 and not game.hidden(p) and not _in_lane(game, p):
				game.scenery.add(row[0], p.x, p.y, 0.0 if row[0] != "scarecrow" else -PI / 2.0)
				break


static func _in_lane(game, p: Vector2) -> bool:
	for lane in game.scenery.lanes():
		for q in lane:
			if q.distance_to(p) < 5.0:
				return true
	return false


## Two more trains, both diesels, which live at the harbour and are in the hands of their crews.
static func trains(game) -> void:
	var behind := [["van", 22], ["van", 23], ["open_wagon", 13]]
	if game.Forest.PLACE in game.land.boards:     # there is timber to fetch
		behind = [["van", 22], ["timber_wagon", 61], ["timber_wagon", 62]]
	for row in [[[["railcar", 12]], Vector2(284, 172)], [[["shunter", 4]] + behind, Vector2(276, 177.2)]]:
		var hit: Array = game.plan.nearest(row[1], 1.5, 1 << 30, -1, QUAY)
		var way: int = 1 if game.plan.heading(hit[1], hit[2]).x > 0.0 else -1
		game._add_train(row[0], hit[1], way, hit[2] if way > 0 else game.plan.edges[hit[1]].len - hit[2])
		game.railway.trains[-1].cars[0].crew = true
