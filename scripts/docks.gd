extends RefCounted
## The container dock, south of the harbour: the line comes down from the long curve round the harbour, along past the yard, and back over
## the channel to the quay, so that no train has to turn round. It is a dock of today. `dockers.gd` works the cranes.

const TrackPlan = preload("res://scripts/track.gd")
const Bridges = preload("res://scripts/bridges.gd")
const Harbour = preload("res://scripts/harbour.gd")
const PLACE := Vector2i(1, 2)
const NAME := "SALTERNS"
const QUAY := Harbour.QUAY
const TOP := QUAY + 0.08                 # of the concrete
const LINE := 236.0
const ROAD := 245.0                      # where trains are loaded
const APRON := Rect2(165.0, 248.6, 200.4, 47.9)
const EDGE := 296.5                      # of the quay
const WALL := 188.0                      # west of this the shore is as it always was
const SHIP := Vector2(247, 307)
const YARD := Vector2(247, 255.5)
const CHANNEL := [Vector2(169, 184), Vector2(160, 195), Vector2(147, 200), Vector2(112, 205)]
const DEPOT := Vector2(472, 76)          # the reach stacker, on the city's goods line
const FOES := ["bush", "weeds", "tree0", "tree1", "tree2", "tree3"]


static func why_not(game) -> String:
	if PLACE in game.land.boards:
		return "There is already a table where the container dock would go"
	if not Harbour.PORT in game.land.boards:
		return "The container dock joins on to the harbour, so that has to come first"
	if not PLACE in game.land.free_places():
		return "There are too many tables to add the container dock as well"
	var a := _join(game, Vector2(356, 132), Vector2.DOWN)
	var b := _back(game)
	if a.is_empty() or b.is_empty():
		return "The harbour line is not where the dock line would join it"
	var pts := line(b.at.x)
	for i in range(0, pts.size(), 4):
		var on := i * TrackPlan.GRAIN
		if pts[i].y < 192.0 and on > 45.0 and on < TrackPlan.measure(pts) - 40.0 and not game.plan.nearest(pts[i], 4.3).is_empty():
			return "There is track where the dock line would run"
		var id: int = game.scenery.under(pts[i], 1.8)
		if id >= 0 and not game.scenery.items[id].kind in FOES:
			return "%s is where the dock line would run" % game.scenery.label(game.scenery.items[id].kind)
	return ""


## Where a line may leave another that runs this way.
static func _join(game, p: Vector2, way: Vector2) -> Dictionary:
	var hit: Array = game.plan.nearest(p, 1.0)
	if hit.is_empty() or hit[2] < 1.0 or hit[2] > game.plan.edges[hit[1]].len - 1.0 or absf(game.plan.heading(hit[1], hit[2]).dot(way)) < 0.99:
		return {}
	return {"at": hit[3], "edge": hit[1], "along": hit[2], "up": game.plan.up(hit[1], hit[2])}


## Where it comes back: on to the coast line, or as far as the quay if that has not been built.
static func _back(game) -> Dictionary:
	var b := _join(game, Vector2(190, 172), Vector2.RIGHT)
	return b if not b.is_empty() else _join(game, Vector2(201.5, 172), Vector2.RIGHT)


static func line(to: float) -> PackedVector2Array:
	var pts := PackedVector2Array([Vector2(356, 132), Vector2(356, 204)])
	pts.append_array(Harbour._bend(Vector2(324, 204), 32.0, 0.0, PI / 2.0))
	pts.append(Vector2(190, LINE))
	pts.append_array(Harbour._bend(Vector2(190, 204), 32.0, PI / 2.0, PI * 1.5))         # over the channel, past the lighthouse
	if to > 191.0:
		pts.append(Vector2(to, 172))
	return TrackPlan.even(pts)


# --- the land ------------------------------------------------------------------

static func height(p: Vector2, n: FastNoiseLite) -> float:
	var rough := n.get_noise_2d(p.x, p.y)
	var h := QUAY + 0.12 + 0.35 * maxf(rough, -0.2) * smoothstep(8.0, 30.0, absf(p.y - LINE) + (30.0 if p.x < 150.0 else 0.0))
	h += 2.2 * smoothstep(-0.1, 0.6, rough) * smoothstep(152.0, 130.0, p.x) * smoothstep(244.0, 262.0, p.y)
	if APRON.grow(0.6).has_point(p):
		h = QUAY - 0.22
	if p.x > WALL - 1.0:
		h = lerpf(h, -10.6, smoothstep(EDGE - 1.8, EDGE - 0.3, p.y))
	else:                                     # a muddy shore
		var out := p.y - (288.0 + 7.0 * smoothstep(150.0, WALL, p.x) + 5.0 * rough)
		h = lerpf(h, -10.6 + 0.4 * rough, smoothstep(-5.0, 9.0, out))
	var far := INF
	for k in CHANNEL.size() - 1:
		far = minf(far, p.distance_to(Geometry2D.get_closest_point_to_segment(p, CHANNEL[k], CHANNEL[k + 1])))
	return lerpf(minf(h, -10.2 + 0.3 * rough), h, smoothstep(6.5, 11.5, far + 1.5 * rough))


static func shape(land, b: Vector2i) -> void:
	var n := FastNoiseLite.new()
	n.seed = 83
	n.frequency = 0.022
	var o: Vector2i = (b - land.low) * Vector2i(land.ACROSS, land.DEEP)
	var corner: Vector2 = land.rect(b).position
	var W: int = land.W
	for j in land.DEEP + 1:
		for i in land.ACROSS + 1:
			var left: bool = i == 0 and b + Vector2i.LEFT in land.boards
			var right: bool = i == land.ACROSS and b + Vector2i.RIGHT in land.boards
			if j == 0 or left or right or j == land.DEEP and b + Vector2i.DOWN in land.boards:
				continue                       # the seams belong to the tables that were there first
			var k: int = (o.y + j) * W + o.x + i
			var p: Vector2 = corner + Vector2(i, j) * land.STEP
			land.base[k] = maxf(lerpf(land.base[o.y * W + o.x + i], height(p, n), smoothstep(0.0, 20.0, j * land.STEP)), Harbour.FLOOR + 0.2)
			var bare: bool = APRON.grow(1.2).has_point(p)
			land.mask[k * 4] = 0 if bare else 255
			land.mask[k * 4 + 1] = 0
			land.mask[k * 4 + 2] = 235 if bare else 0


static func build(game) -> void:
	var land = game.land
	var a := _join(game, Vector2(356, 132), Vector2.DOWN)
	var b := _back(game)
	land.deep[PLACE] = [Harbour.FLOOR, Harbour.WATER, "dock"]
	land.change(land.boards + [PLACE], PLACE, "dock")
	game._press_in()
	game._tables_changed()
	game.scenery.loading = true
	var pts := line(b.at.x)
	for i in range(0, pts.size(), 3):
		for k in 6:
			var id: int = game.scenery.under(pts[i], 3.0)
			if id < 0 or not game.scenery.items[id].kind in FOES:
				break
			game.scenery.remove(id)
	# down with the curve that it leaves, and level before the bend
	var ups := TrackPlan.climb(pts, [[0.0, a.up], [(a.up - QUAY) / 0.0386, QUAY], [TrackPlan.measure(pts), QUAY]])
	game.builder.lay(pts, a, b, ups, Bridges.needed(pts, ups, land))
	# the road under the yard crane
	var off := Vector2(322, LINE)
	pts = TrackPlan.curve(off, Vector2.LEFT, Vector2(286, ROAD), Vector2.LEFT)
	pts.append_array(Harbour._bend(Vector2(199, 204), 41.0, PI / 2.0, PI))          # a wider curve outside the other, which it meets at the end
	pts = TrackPlan.even(pts)
	game.builder.lay(pts, _join(game, off, Vector2.LEFT), _join(game, Vector2(158, 204), Vector2.UP), Harbour._flat(pts))
	_furnish(game)
	_depot(game)
	game.scenery.loading = false
	game.scenery.sorted.clear()
	game.scenery.settle()
	game.scenery.replant()
	game.builder.undos.clear()


static func _furnish(game) -> void:
	var land = game.land
	var r := RandomNumberGenerator.new()
	r.seed = 19
	Harbour._beside(game, "halt", Vector2(240, LINE - 4.0), NAME)
	for q in [["container_ship", SHIP.x, SHIP.y, 0.0], ["tug", 338, 306, 0.12], ["yard_crane", YARD.x, YARD.y, PI, {"y": QUAY}], ["quay_crane", 224, 286, 0.0], ["quay_crane", 270, 286, 0.0],
			["dock_office", 327, 262, 0.0], ["customs", 332, 279, 0.0], ["light_mast", 180, 275, 0.0], ["light_mast", 312, 273, 0.0], ["light_mast", 356, 268, 0.0],
			["box_lorry", 343, 252.5, PI], ["box_stack", 177, 256, 0.0], ["box_stack", 177, 264, PI], ["box_stack", 176, 284, 0.0], ["forklift", 184, 291, 2.0], ["crates", 316, 282, 0.3], ["crates", 317, 285, 1.6],
			["figure0", 320, 268.5, 1.0], ["figure0", 322, 268.9, 4.0], ["figure0", 301, 290.5, 2.0], ["figure0", 212, 291, 5.0], ["figure0", 213.2, 291.4, 2.4], ["figure2", 333, 268, 1.2],
			["car", 343, 262, 0.0], ["car", 343, 265.5, 0.0], ["buoy", 150, 312, 0.0]]:
		if game.scenery.KINDS.has(q[0]):
			game.scenery.add(q[0], q[1], q[2], q[3], q[4] if q.size() > 4 else {})
	for q in [["allotment", 214, 218, 0.0], ["allotment", 233, 218, 0.0], ["allotment", 214, 209, 0.0], ["allotment", 233, 209, 0.0], ["garden_pond", 262, 214, 0.4], ["bench", 262, 219.5, PI], ["gardener", 227.6, 214, 1.0], ["horse", 306, 214, 0.5], ["horse", 311, 217, 2.4]]:
		Harbour._put(game, q[0], q[1], q[2], q[3])
	for clump in 27:                         # what grows round the edges
		var c := [Vector2(r.randf_range(182, 330), r.randf_range(197, 224)), Vector2(r.randf_range(126, 152), r.randf_range(212, 274)), Vector2(r.randf_range(182, 330), r.randf_range(197, 224))][clump % 3] as Vector2
		for k in r.randi_range(2, 4):
			_plant(game, r, ["tree0", "tree1", "tree3"][clump % 3], c + Vector2(r.randfn(0, 5), r.randfn(0, 3)), r.randf_range(0.5, 0.85))
	for k in 90:
		_plant(game, r, "bush" if k % 3 == 0 else "weeds", Vector2(r.randf_range(125, 362), r.randf_range(195, 241)) if k % 4 else Vector2(r.randf_range(125, 162), r.randf_range(240, 290)), 0.6)
	for q in [[204, 212, 0.4], [212, 218, 2.0], [290, 210, 1.1], [298, 214, 4.0]]:
		game.scenery.add("sheep", q[0], q[1], q[2])
	land.push()
	land.solidify()


## The boxes go to the city, where a reach stacker takes them off.
static func _depot(game) -> void:
	var land = game.land
	if not Vector2i(2, 0) in land.boards and not Vector2i(2, 1) in land.boards:
		return
	var hit: Array = game.plan.nearest(DEPOT + Vector2(0, 13.6), 1.0)
	if hit.is_empty():
		return
	for i in game.scenery.items.values():
		if Rect2(446, 62, 52, 24).has_point(Vector2(i.x, i.z)):
			if not i.kind in FOES + ["sheep", "cow", "fence", "crates", "barrels", "lorry", "car", "figure0", "figure1", "figure2"]:
				return
	for i in game.scenery.items.values():
		if Rect2(446, 62, 52, 24).has_point(Vector2(i.x, i.z)):
			game.scenery.remove(i.id)
	land.level(Vector2(472, 74.5), 0.0, [23.0, -10.5, 10.0], game.plan.up(hit[1], hit[2]) + 0.1)
	for z in [74, 79, 83]:
		land.pave(Vector2(454, z), Vector2(490, z), 4.6)
	game.scenery.add("reach_stacker", DEPOT.x, DEPOT.y, 0.0, {"y": game.plan.up(hit[1], hit[2])})
	land.push()
	land.solidify()


static func _plant(game, r: RandomNumberGenerator, kind: String, p: Vector2, scale: float) -> void:
	var small := kind in ["bush", "weeds"]
	if not game.land.on_board(p, 3.0) or APRON.grow(2.0).has_point(p) or game.scenery.under(p, 0.6 if small else 2.0) >= 0 or not game.plan.nearest(p, 3.6 if small else 5.5).is_empty():
		return
	if game.land.at(p.x, p.y) < Harbour.WATER + 0.7 or absf(p.y - 241.5) < 1.5 and p.x > 185.0:
		return
	game.scenery.add(kind, p.x, p.y, r.randf() * TAU, {"scale": scale, "tint": Color(r.randf_range(0.85, 1.15), r.randf_range(0.85, 1.1), r.randf_range(0.8, 1.05))})


## The box train lives on the road under the crane, and goes home there when there is nothing for it to fetch.
static func trains(game) -> void:
	var hit: Array = game.plan.nearest(Vector2(243, ROAD), 1.0)
	if hit.is_empty():
		return
	var made: Array = [game.make_vehicle("port_diesel", 12)]
	for k in 3:
		made.append(game.make_vehicle("box_wagon", 31 + k))
	var long := 0.0
	for v in made:
		long += v.spec.front + v.spec.rear
	var way: int = 1 if game.plan.heading(hit[1], hit[2]).x < 0.0 else -1
	var l: float = game.plan.edges[hit[1]].len
	game.railway.put(made, hit[1], way, (hit[2] if way > 0 else l - hit[2]) + long / 2.0)
	made[0].crew = true
	made[0].duty = "boxes"
	made[0].home = Vector2(243 - long / 2.0 + 4.0, ROAD)
