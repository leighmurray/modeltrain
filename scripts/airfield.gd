extends RefCounted
## The aerodrome, north of the city, and the works depot beside it. A branch leaves the long curve above the harbour and runs
## along the front of a flying field like the one at Old Warden; three roads off it lead into an engine shed like Didcot's,
## where the snowplough, the ballast train and the breakdown train wait until they are called.

const TrackPlan = preload("res://scripts/track.gd")
const Bridges = preload("res://scripts/bridges.gd")
const Tunnels = preload("res://scripts/tunnels.gd")
const Harbour = preload("res://scripts/harbour.gd")
const City = preload("res://scripts/city.gd")
const Roads = preload("res://scripts/roads.gd")
const PLACE := Vector2i(2, 0)
const NAME := "LARKFIELD"
const LINE := 38.0                       # the branch, and the three roads of the depot
const ROWS := [47.5, 52.7, 57.9]
const ENDS := 565.0
const RUNWAY := 2.0


static func why_not(game) -> String:
	if PLACE in game.land.boards:
		return "There is already a table where the airfield would go"
	if not Harbour.PORT in game.land.boards:
		return "The airfield joins on to the harbour line, so that has to come first"
	if not PLACE in game.land.free_places():
		return "There are too many tables to add the airfield as well"
	if _start(game).is_empty():
		return "The harbour line is not where the airfield line would leave it"
	return ""


static func _start(game) -> Dictionary:
	var hit: Array = game.plan.nearest(Harbour.RING + Vector2.from_angle(-PI * 0.42) * 110.0, 2.0)
	if hit.is_empty() or hit[2] < 20.0 or hit[2] > game.plan.edges[hit[1]].len - 20.0:
		return {}
	return {"at": hit[3], "edge": hit[1], "along": hit[2], "up": game.plan.up(hit[1], hit[2])}


static func build(game) -> void:
	var land = game.land
	land.change(land.boards + [PLACE], PLACE, "airfield")
	game._press_in()
	game._tables_changed()
	game.scenery.loading = true
	var a := _start(game)
	var way: Vector2 = game.plan.heading(a.edge, a.along)
	var on := 1.0 if way.x > 0.0 else -1.0
	var pts := TrackPlan.even(TrackPlan.curve(a.at, way * on, Vector2(404, LINE), Vector2.RIGHT))
	var l := TrackPlan.measure(pts)
	pts.append(Vector2(ENDS, LINE))
	pts = TrackPlan.even(pts)
	# it keeps to the slope of the line it leaves until the two are apart, and is level by the time it is on the field
	var ups := TrackPlan.climb(pts, [[0.0, a.up], [42.0, game.plan.up(a.edge, a.along + 42.0 * on)], [l - 6.0, 0.0]])
	var span := Tunnels.mark(Bridges.needed(pts, ups, land), pts, ups, land)
	game.builder.lay(pts, a, {}, ups, span)
	City._road_off(game, Vector2(410, LINE), Vector2(450, ROWS[0]), ENDS)
	City._road_off(game, Vector2(453, ROWS[0]), Vector2(485, ROWS[1]), ENDS)
	City._road_off(game, Vector2(488, ROWS[1]), Vector2(520, ROWS[2]), ENDS)
	_furnish(game)
	game.scenery.loading = false
	game.scenery.sorted.clear()
	game.scenery.settle()
	game.scenery.replant()
	game.builder.undos.clear()


static func _furnish(game) -> void:
	var land = game.land
	var r := RandomNumberGenerator.new()
	r.seed = 52
	Harbour._beside(game, "halt", Vector2(470, LINE - 4.0), NAME)
	game.scenery.add("engine_shed", 553.0, ROWS[1], 0.0, {"y": 0.0})
	Harbour._put(game, "signal_box", 428, 52)
	Harbour._put(game, "water_tower", 520, 64)
	Harbour._beside(game, "water_crane", Vector2(528, LINE + 3.0))
	# along the back of the field, facing it
	for q in [["hangar", 424, -47, 0.0], ["hangar", 449, -47, 0.0], ["watch_office", 480, -46, 0.0], ["house_white", 501, -47, 0.0], ["windsock", 398, -14, 0.0], ["rapide", 452, -24, -1.9], ["tiger_moth", 480, -27, -1.3], ["tiger_moth", 424, -30, -1.75]]:
		Harbour._put(game, q[0], q[1], q[2], q[3])
	land.pave(Vector2(412, -36), Vector2(505, -36), 3.0)
	land.pave(Vector2(480, -36), Vector2(480, -40), 3.4)
	for x in [410, 434, 437, 461]:
		land.pave(Vector2(x, -36), Vector2(x, -38), 1.5)
	_mow(land)
	for x in [424, 449]:                     # bare floors in the hangars
		land.pave(Vector2(x, -53), Vector2(x, -41), 8.5)
	# a lane in along the back to the clubhouse, well clear of the flying, and a path from the halt to the edge of the table
	Roads.lay(game, Roads.even(PackedVector2Array([Vector2(608.4, -40), Vector2(516, -40)])))
	land.pave(Vector2(470, 27), Vector2(606, 27), 1.5)
	for x in [536, 544, 552, 560]:          # the yard, black with years of coal and oil
		land.pave(Vector2(x, 45), Vector2(x, 60), 5.0)
	for q in [["bench", 492, -40.5, 0.0], ["bench", 497, -40.5, 0.0], ["bench", 505, -40.5, 0.0], ["figure1", 487, -38, 0.4], ["figure2", 489, -37.4, 3.0], ["figure2", 501, -38.5, 0.0], ["figure0", 447, -29, 1.0], ["figure1", 490, -31, 2.2],
			["car", 509, -41, 0.1], ["car", 514.5, -42.5, 1.4], ["bicycle", 496, -43.2, 0.1], ["lorry", 440, -32, 0.2], ["barrels", 436, -37, 0.0], ["crates", 413, -38.5, 0.3], ["phone_box", 510, -45.5, 0.0], ["bus", 486, 25.8, 0.06],
			["crates", 530, 62.4, 0.2], ["barrels", 536, 62.6, 0.1], ["figure0", 527, 50.1, 1.2], ["bicycle", 541, 42.4, 0.0], ["bench", 545, 42.3, PI], ["hoarding", 498, 31, 0.0]]:
		Harbour._put(game, q[0], q[1], q[2], q[3])
	for x in [412, 424, 436, 448, 516, 530]:
		game.scenery.add("platform_lamp", x, 42.6 if x < 440 else 62.0 if x > 500 else 43.0, 0.0)
	for k in 33:                             # a hedge and trees round the edge, kept low under the way in from the east
		_plant(game, r, "tree1" if k % 3 else "tree0", Vector2(372 + k * 7.2 + r.randf_range(-2, 2), -58 + r.randf_range(-1, 1.5)), r.randf_range(0.5, 0.75))
	for clump in 15:
		var c := Vector2(r.randf_range(370, 392), r.randf_range(-52, 22))
		for k in 3:
			_plant(game, r, ["tree0", "tree3", "tree1"][clump % 3], c + Vector2(r.randfn(0, 4), r.randfn(0, 4)), 0.7)
	for k in 120:
		_plant(game, r, "bush" if k % 2 else "weeds", Vector2(r.randf_range(369, 606), [r.randf_range(26, 34), r.randf_range(-58, -52), r.randf_range(42, 64)][k % 3]), 0.7)
	land.push()
	land.solidify()


## The flying field is cut short, in stripes, and worn along the middle.
static func _mow(land) -> void:
	var c: Rect2i = land._cells(Vector2(492, RUNWAY - 4.0), 112.0)
	for j in range(c.position.y, c.end.y):
		for i in range(c.position.x, c.end.x):
			var p := Vector2(land.X0 + i * land.STEP, land.Z0 + j * land.STEP)
			if p.x < 388.0 or p.x > 604.0 or p.y < -34.0 or p.y > 20.0 or p.x > 526.0 and p.y < -12.0:
				continue
			var k: int = (j * land.W + i) * 4
			var on := absf(p.y - RUNWAY) < 9.0
			var stripe := posmod(floori((p.y + 40.0) / 3.0), 2) == 0
			var much := (150 if stripe else 190) if on else 215
			land.mask[k] = mini(land.mask[k], much)


static func _plant(game, r: RandomNumberGenerator, kind: String, p: Vector2, scale: float) -> void:
	var small := kind in ["bush", "weeds"]
	if not game.land.on_board(p, 3.0) or game.scenery.under(p, 0.6 if small else 2.0) >= 0 or not game.plan.nearest(p, 3.2 if small else 5.5).is_empty() or not Roads.nearest(game, p, 3.0 if small else 4.0).is_empty():
		return
	if p.x > 536.0 and p.y > 41.0 and p.y < 64.0:
		return
	game.scenery.add(kind, p.x, p.y, r.randf() * TAU, {"scale": scale, "tint": Color(r.randf_range(0.85, 1.2), r.randf_range(0.85, 1.1), r.randf_range(0.75, 1.05))})


## The three maintenance trains, each at the end of its own road with its engine in steam.
static func trains(game) -> void:
	var rows := [["breakdown", [["jib_runner", 0], ["steam_crane", 0], ["van", 901, "8c1a14"], ["loco", 91, "26272b"]]],
		["plough", [["snowplough", 1], ["loco", 92, "26272b"], ["snowplough", 2]]], ["ballast", [["ballast_hopper", 801], ["ballast_hopper", 802], ["brake_van", 803], ["saddle", 93, "26272b"]]]]
	for k in 3:
		var hit: Array = game.plan.nearest(Vector2(ENDS - 20.0, ROWS[k]), 1.0)
		var made: Array = rows[k][1].map(func(q): return game.make_vehicle(q[0], q[1], q[2] if q.size() > 2 else ""))
		if rows[k][0] == "plough":
			made[2].face = -1
		var long := 0.0
		for v in made:
			long += v.spec.front + v.spec.rear
		var l: float = game.plan.edges[hit[1]].len
		var way: int = -1 if game.plan.heading(hit[1], hit[2]).x > 0.0 else 1
		game.railway.put(made, hit[1], way, long + 3.2)
		for v in made:
			if v.is_engine:
				v.crew = true
				v.duty = rows[k][0]
				v.home = Vector2(ENDS - 2.0, ROWS[k])
