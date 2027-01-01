extends RefCounted
## The city: one more table, east of the harbour, with a great terminus on it. A branch leaves the long
## curve above the harbour and fans out to four platforms under a glass roof, and the town has grown
## up in front of it.

const TrackPlan = preload("res://scripts/track.gd")
const Bridges = preload("res://scripts/bridges.gd")
const Harbour = preload("res://scripts/harbour.gd")
const Roads = preload("res://scripts/roads.gd")
const PLACE := Vector2i(2, 1)
const NAME := "WESTERMERE"
const MID := 112.0                       # the middle of the station, and the tracks either side of it
const ROWS := [101.7, 106.9, 117.1, 122.3]
const ENDS := 569.0


static func why_not(game) -> String:
	if PLACE in game.land.boards:
		return "There is already a table where the city would go"
	if not Harbour.PORT in game.land.boards:
		return "The city joins on to the harbour line, so that has to come first"
	if not PLACE in game.land.free_places():
		return "There are too many tables to add the city as well"
	if _start(game).is_empty():
		return "The harbour line is not where the city line would leave it"
	return ""


## Where the branch leaves the long curve: as the end of a piece of track being laid, or {}.
static func _start(game) -> Dictionary:
	var hit: Array = game.plan.nearest(Harbour.RING + Vector2.from_angle(-PI / 4.0) * 110.0, 2.0)
	if hit.is_empty() or hit[2] < 30.0 or hit[2] > game.plan.edges[hit[1]].len - 30.0:
		return {}
	return {"at": hit[3], "edge": hit[1], "along": hit[2], "up": game.plan.up(hit[1], hit[2])}


static func _lay(game, pts: PackedVector2Array, a := {}, ups := PackedFloat32Array(), b := {}) -> Vector2i:
	pts = TrackPlan.even(pts)
	return game.builder.lay(pts, a, b, ups, PackedByteArray() if ups.is_empty() else Bridges.needed(pts, ups, game.land))


## Off the middle of a track that runs due east, across to another line, and along it.
static func _road_off(game, from: Vector2, to: Vector2, end: float) -> void:
	var hit: Array = game.plan.nearest(from, 4.0)
	var way: Vector2 = game.plan.heading(hit[1], hit[2])
	var pts := TrackPlan.curve(hit[3], way if way.x > 0.0 else -way, to, Vector2.RIGHT)
	pts.append(Vector2(end, to.y))
	pts = TrackPlan.even(pts)
	var high: float = game.plan.up(hit[1], hit[2])
	var ups := PackedFloat32Array()
	if absf(high) > 0.02:
		var fall: float = game.plan.grade(hit[1], hit[2]) * (1.0 if way.x > 0.0 else -1.0)
		ups = TrackPlan.climb(pts, [[0.0, high], [minf(20.0, absf(high / fall)) if absf(fall) > 0.001 else 0.0, high + fall * minf(20.0, absf(high / fall)) if absf(fall) > 0.001 else high], [70.0, 0.0]])
	_lay(game, pts, {"at": hit[3], "edge": hit[1], "along": hit[2], "up": high}, ups)


static func build(game) -> void:
	var land = game.land
	land.change(land.boards + [PLACE], PLACE, "city")
	game._press_in()
	game._tables_changed()
	game.scenery.loading = true
	var a := _start(game)
	var way: Vector2 = game.plan.heading(a.edge, a.along)
	if way.x < 0.0:
		way = -way
	var pts := TrackPlan.even(TrackPlan.curve(a.at, way, Vector2(408, ROWS[1]), Vector2.RIGHT))
	var l := TrackPlan.measure(pts)
	# It keeps to the slope of the line it leaves until the two are well apart, then climbs to the level of the
	# town, and runs straight in to the second platform.
	var way_on := 1.0 if game.plan.heading(a.edge, a.along).x > 0.0 else -1.0
	var ups := TrackPlan.climb(pts, [[0.0, a.up], [44.0, game.plan.up(a.edge, a.along + 44.0 * way_on)], [l - 1.0, 0.0]])
	pts.append(Vector2(ENDS, ROWS[1]))
	var whole := TrackPlan.even(pts)
	var all := PackedFloat32Array()
	for i in whole.size():
		var d := TrackPlan.measure(whole) * i / (whole.size() - 1)
		all.append(ups[clampi(roundi(d / l * (ups.size() - 1)), 0, ups.size() - 1)] if d < l else 0.0)
	_lay(game, whole, a, all)
	_road_off(game, Vector2(412, ROWS[1]), Vector2(458, ROWS[2]), ENDS)
	_road_off(game, Vector2(436, ROWS[1]), Vector2(470, ROWS[0]), ENDS)
	_road_off(game, Vector2(461, ROWS[2]), Vector2(495, ROWS[3]), ENDS)
	_road_off(game, Vector2(384, ROWS[1] - 2.0), Vector2(455, 89.6), 540.0)
	_furnish(game)
	game.scenery.loading = false
	game.scenery.sorted.clear()
	game.scenery.settle()
	game.scenery.replant()
	game.builder.undos.clear()


static func _put(game, kind: String, x: float, z: float, turn := 0.0, extra := {}) -> void:
	Harbour._put(game, kind, x, z, turn, extra)


static func _furnish(game) -> void:
	var land = game.land
	var r := RandomNumberGenerator.new()
	r.seed = 44
	for k in 4:          # each platform faces its own track
		var side: float = [-1.0, 1.0, -1.0, 1.0][k]
		game.scenery.add("platform", 531.0, ROWS[k] + side * 1.9, 0.0 if side < 0.0 else PI, {"y": 0.0, "name": NAME})
	game.scenery.add("train_shed", 540.5, MID, 0.0, {"y": 0.0})
	land.pave(Vector2(592, 92), Vector2(592, 134), 6.0)
	land.pave(Vector2(602, 84), Vector2(602, 150), 6.0)
	land.level(Vector2(584, MID), PI / 2.0, [22.5, -12.0, 9.5], 0.0)
	game.scenery.add("terminus", 584.0, MID, PI / 2.0, {"name": NAME})
	_put(game, "signal_box", 432, 117)
	_put(game, "water_tower", 446, 97.4)
	Harbour._beside(game, "water_crane", Vector2(487, ROWS[1] + 3.0))
	Harbour._beside(game, "goods_shed", Vector2(500, 85))
	Harbour._beside(game, "merchant", Vector2(526, 85))
	# a street in front, and another beyond it, whose traffic comes and goes over the edge of the table
	var line := PackedVector2Array([Vector2(608.4, 147)])
	line.append(Vector2(404, 147))
	line.append_array(TrackPlan.arc(Vector2(404, 147), Vector2.LEFT, Vector2(404, 173)).slice(1))
	line.append(Vector2(608.4, 173))
	var street := Roads.even(line)
	Roads.lay(game, street)
	for z in [142.6, 151.0, 169.0, 177.0]:      # pavements
		land.pave(Vector2(408, z), Vector2(604 if z < 145.0 or z > 170.0 else 543, z), 2.6)
	var x := 424.0
	var row := ["townhouse_red", "townhouse_white", "townhouse_stone", "townhouse_red", "inn", "townhouse_white", "townhouse_red", "townhouse_stone", "townhouse_white", "shop", "townhouse_stone", "townhouse_red", "townhouse_white", "townhouse_stone", "townhouse_red", "terrace", "townhouse_white"]
	for kind in row:                                 # facing the nearer street, their backs to the line
		var w: float = game.scenery.KINDS[kind].box[0]
		if x + w * 2.0 > 578.0:
			break
		_put(game, kind, x + w, 138.4)
		x += w * 2.0 + 0.1
	x = 412.0
	row.reverse()
	for kind in ["terrace", "townhouse_white", "townhouse_stone", "townhouse_red", "shop", "house_brick", "townhouse_stone", "townhouse_white", "townhouse_red"] + row:
		var w: float = game.scenery.KINDS[kind].box[0]
		if x + w * 2.0 > 540.0:
			break
		_put(game, kind, x + w, 163.6)
		x += w * 2.0 + 0.1
	# a park at the end of the row, with a band to play in it
	land.pave(Vector2(548, 160), Vector2(600, 160), 1.4)
	land.pave(Vector2(574, 151), Vector2(574, 169), 1.4)
	_put(game, "bandstand", 574, 160)
	for q in [[562, 158, 0.0], [562, 162.3, PI], [586, 158, 0.0], [586, 162.3, PI], [569, 166, PI / 2.0]]:
		_put(game, "bench", q[0], q[1], q[2])
	for q in range(412, 606, 14):
		_put(game, "platform_lamp", q, 143.2 if q < 580 else 151.0)
		_put(game, "platform_lamp", q, 176.6)
	for q in [["phone_box", 590, 139], ["post_box", 586, 138.6], ["phone_box", 470, 178], ["post_box", 546, 168.4], ["hoarding", 440, 181], ["hoarding", 498, 181], ["hoarding", 560, 181], ["bicycle", 455, 143.4], ["bicycle", 510, 143.4], ["bicycle", 538, 168.6], ["bench", 520, 179], ["bench", 452, 179]]:
		_put(game, q[0], q[1], q[2])
	for q in [["bus", 600, 126, PI / 2.0], ["car", 596.8, 99, PI / 2.0], ["car", 596.8, 104, PI / 2.0], ["car", 596.8, 120, PI / 2.0], ["bus", 603.5, 104, -PI / 2.0], ["figure1", 594.6, 110, 0.3], ["figure2", 595, 113.4, 2.0], ["figure2", 578, 157.6, 1.0], ["figure1", 571, 157, 2.2], ["figure2", 490, 143.6, 0.2], ["figure1", 476, 143.4, 3.0]]:
		_put(game, q[0], q[1], q[2], q[3])
	for q in range(372, 606, 11):                    # plane trees along the streets, and woods behind the line
		_plant(game, r, "tree1", Vector2(q + r.randf_range(-1, 1), 182.5 + r.randf_range(-1, 1)), 0.62)
	for q in 11:
		_plant(game, r, ["tree0", "tree1", "tree3"][q % 3], Vector2(r.randf_range(548, 600), r.randf_range(151, 170)), 0.7)
	for clump in 22:
		var c := Vector2(r.randf_range(369, 604), r.randf_range(69, 84))
		for k in r.randi_range(2, 6):
			_plant(game, r, ["tree0", "tree1", "tree2", "tree3"][clump % 4], c + Vector2(r.randfn(0, 6), r.randfn(0, 3)), 1.0)
	for clump in 12:
		var c := Vector2(r.randf_range(369, 398), r.randf_range(112, 188))
		for k in 4:
			_plant(game, r, "tree3" if clump % 2 else "tree0", c + Vector2(r.randfn(0, 5), r.randfn(0, 5)), 0.9)
	for k in 150:
		_plant(game, r, "bush" if k % 2 else "weeds", Vector2(r.randf_range(369, 606), [r.randf_range(68, 86), r.randf_range(112, 128), r.randf_range(178, 189)][k % 3]), 0.8)
	land.push()
	land.solidify()


static func _plant(game, r: RandomNumberGenerator, kind: String, p: Vector2, scale: float) -> void:
	var small := kind in ["bush", "weeds"]
	if not game.land.on_board(p, 3.0) or game.scenery.under(p, 0.6 if small else 2.2) >= 0 or not game.plan.nearest(p, 3.2 if small else 5.5).is_empty() or not Roads.nearest(game, p, 3.0 if small else 3.6).is_empty():
		return
	for i in game.scenery.of("train_shed"):
		if absf(p.x - i.x) < 36.0 and absf(p.y - i.z) < 21.0:
			return
	game.scenery.add(kind, p.x, p.y, r.randf() * TAU, {"scale": scale * r.randf_range(0.8, 1.15), "tint": Color(r.randf_range(0.85, 1.2), r.randf_range(0.85, 1.1), r.randf_range(0.75, 1.05))})


## The milk, the parcels and some coal for the city. Half of the working trains carry goods, and half people.
static func trains(game) -> void:
	var hit: Array = game.plan.nearest(Vector2(510, ROWS[2]), 1.0)
	var way: int = -1 if game.plan.heading(hit[1], hit[2]).x > 0.0 else 1        # ready to leave
	var at: float = hit[2] if way > 0 else game.plan.edges[hit[1]].len - hit[2]
	game._add_train([["saddle", 7], ["tank_wagon", 31], ["van", 24], ["stone_wagon", 51], ["stone_wagon", 52]], hit[1], way, at)
	game.railway.trains[-1].cars[0].crew = true
