extends RefCounted
## Downtown, east of the city: blocks of tall buildings, streets with cars and streetcars, an elevated line on iron legs over them, and along
## the front of the table the ground cut away to show the subway under the avenue. `metro.gd` lays the streets and runs everything on them.
## The main line comes in from the city's goods branch on two tracks, round past the city's square and over a street, to a terminus that
## fronts the avenue. The elevated line and the towers are behind it, where they hide nothing.

const Harbour = preload("res://scripts/harbour.gd")
const City = preload("res://scripts/city.gd")
const Roads = preload("res://scripts/roads.gd")
const TrackPlan = preload("res://scripts/track.gd")
const PLACE := Vector2i(3, 1)
const OLD := Vector2i(2, 2)              # where it was at first, in front of the city's terminus
const MOVED := Vector2(244.0, -127.0)
const NAME := "MERCER ST"
const ROADS := [68.5, 73.7]              # its two tracks, as they leave the city
const LEAVES := Vector2(398.4, 105.2)    # where they leave it, to pass behind the depot
const TURN := Vector2(588.0, 104.1)      # the middles of the two bends they come in by
const BACK := Vector2(654.0, 104.1)
const TIGHT := 30.4                      # the inner track of each bend, and the outer
const WIDE := 35.6
const RAILS := [134.5, 139.7]            # and where they run through the station
const STATION := Vector2(725.0, 731.0)   # the middle of the platforms, and of the building
const BUFFERS := 781.0
const YARD := Rect2(600.0, 129.2, 183.6, 15.8)         # the strip they lie in
const FLOOR := -13.0
const WATER := -12.95                    # none to be seen
const KERB := 0.16
const AREA := Rect2(627.6, 66.0, 220.4, 111.0)         # what is paved lies in this, or along the avenue
const WEST := 626.0                      # as far as the avenue goes, to a turning circle before the city's own street
const CIRCLE := Vector2(626.0, 166.8)
const PIT := Rect2(642.0, 170.4, 179.0, 21.0)          # where the ground is cut away
const BED := -11.5                       # of the subway's track
const EL := 8.6                          # how high the elevated track is
const ENDS := [658.5, 810.5]             # the middles of the half circles at each end of the elevated line, and its halves' z
const SIDES := [77.0, 116.0]
const BEND := 19.5
const CROSS := [674.0, 789.0]            # the streets from there to the avenue
const TREES := [[638, 158.9], [656, 158.9], [662.5, 158.9], [690, 158.9], [706, 158.9], [757, 158.9], [769, 158.9], [779, 158.9], [801, 158.9], [814, 158.9], [825, 158.9], [846, 158.9], [694, 127.2], [712, 127.2], [730, 127.2], [748, 127.2], [766, 127.2]]        # in the pavements
const AVENUE := Vector2(160.0, 173.6)
const WALK := 11.2                       # out to the far side of the pavement round it
const NORTH := 69.0                     # the parks at the ends lie between these
const SOUTH := 123.0
const WELLS := [685.4, 772.6]            # where the steps go down from it, and from where to where across
const WELL := Vector2(174.25, 176.35)
const EDGE := 177.0                      # of the pavement beyond it, over the subway


static func why_not(game) -> String:
	if PLACE in game.land.boards:
		return "There is already a table where downtown would go"
	if not City.PLACE in game.land.boards:
		return "Downtown joins on to the city, so that has to come first"
	if not PLACE in game.land.free_places():
		return "There are too many tables to add downtown as well"
	if _start(game).is_empty():
		return "The city's goods branch is not where the line to downtown would leave it"
	return ""


## Where the main line leaves the city's goods branch.
static func _start(game) -> Dictionary:
	var hit: Array = game.plan.nearest(LEAVES, 1.5)
	if hit.is_empty() or hit[2] < 12.0 or hit[2] > game.plan.edges[hit[1]].len - 12.0:
		return {}
	return {"at": hit[3], "edge": hit[1], "along": hit[2], "up": game.plan.up(hit[1], hit[2])}


static func _lines(game) -> void:
	var a := _start(game)
	var way: Vector2 = game.plan.heading(a.edge, a.along)
	# the further track is the outer one of the first bend, and the inner one of the second
	var near := TrackPlan.curve(a.at, way if way.x > 0.0 else -way, Vector2(463.0, 68.4), Vector2.RIGHT)
	near.append_array(TrackPlan.curve(Vector2(496.0, 68.4), Vector2.RIGHT, Vector2(530.0, ROADS[1]), Vector2.RIGHT))
	_bends(near, TIGHT, WIDE)
	near = TrackPlan.even(near)
	City._lay(game, near, a, TrackPlan.climb(near, [[0.0, a.up], [50.0, 0.0]]))      # the branch is a hair lower there than the town
	var hit: Array = game.plan.nearest(Vector2(536.0, ROADS[1]), 1.0)
	var far := TrackPlan.curve(hit[3], Vector2.RIGHT, Vector2(578.0, ROADS[0]), Vector2.RIGHT)
	_bends(far, WIDE, TIGHT)
	City._lay(game, far, {"at": hit[3], "edge": hit[1], "along": hit[2], "up": 0.0})


static func _bends(pts: PackedVector2Array, first: float, then: float) -> void:
	for k in 401:
		pts.append(TURN + Vector2.from_angle(-PI / 2.0 + PI / 2.0 * k / 400.0) * first)
	for k in range(1, 401):
		pts.append(BACK + Vector2.from_angle(PI - PI / 2.0 * k / 400.0) * then)
	pts.append(Vector2(BUFFERS, BACK.y + then))


## The little parks at each end, outside the curve of the line.
static func green(p: Vector2) -> bool:
	if p.y < NORTH or p.y > SOUTH or not AREA.has_point(p):
		return false
	return p.distance_to(Vector2(clampf(p.x, ENDS[0], ENDS[1]), (SIDES[0] + SIDES[1]) / 2.0)) > BEND + WALK and (p.x < ENDS[0] or p.x > ENDS[1])


## Is it paved here? All round the elevated line, along the avenue, and not where the railway is.
static func paved(p: Vector2) -> bool:
	if p.distance_to(CIRCLE) < 6.7:
		return true
	if p.x > AREA.end.x or p.y < AREA.position.y or p.y > AREA.end.y:
		return false
	if p.y > AVENUE.x - 3.0:
		return p.x > WEST
	if p.y > YARD.position.y and p.y < YARD.end.y:
		return p.x > YARD.end.x
	return p.x > (644.0 if p.y > YARD.position.y else AREA.position.x) and not green(p)


## How high the paving is here, which is not the land but something laid over it; INF where there is none.
static func level(p: Vector2) -> float:
	if not paved(p):
		return INF
	if p.distance_to(CIRCLE) < 2.5:
		return KERB
	if p.y > AVENUE.x:
		return 0.0 if p.y < AVENUE.y else KERB
	var mid: float = (SIDES[0] + SIDES[1]) / 2.0
	var out := absf(p.distance_to(Vector2(clampf(p.x, ENDS[0], ENDS[1]), mid)) - BEND)
	return 0.0 if out < 7.0 or p.y > mid and CROSS.any(func(c): return absf(p.x - c) < 4.6) else KERB


## The way round under the elevated line, so far out from the middle of it, clockwise on the map.
static func ring(out: float) -> PackedVector2Array:
	var pts := PackedVector2Array()
	var mid: float = (SIDES[0] + SIDES[1]) / 2.0
	var r := BEND + out
	for k in 33:
		pts.append(Vector2(ENDS[1], mid) + Vector2.from_angle(-PI / 2.0 + PI * k / 32.0) * r)
	for k in 33:
		pts.append(Vector2(ENDS[0], mid) + Vector2.from_angle(PI / 2.0 + PI * k / 32.0) * r)
	pts.append(pts[0])
	return pts


# --- the land ------------------------------------------------------------------

static func shape(land, b: Vector2i) -> void:
	var n := FastNoiseLite.new()
	n.seed = 91
	n.frequency = 0.03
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
			var h := 0.35 * n.get_noise_2d(p.x, p.y) + 0.1
			h = lerpf(h, land.base[o.y * W + o.x + i], smoothstep(2.5, 0.0, j * land.STEP))
			if b + Vector2i.LEFT in land.boards:                # up from the dock, in a bank
				h = lerpf(land.base[(o.y + j) * W + o.x], h, smoothstep(0.0, 5.4, i * land.STEP))
			if YARD.has_point(p) or p.x < AREA.position.x and p.y < AVENUE.x:
				h = lerpf(h, 0.0, 0.8)
			if paved(p):
				h = -0.5
			if PIT.grow_individual(0.3, 0.0, 0.3, 2.0).has_point(p):
				h = BED - 0.3
			land.base[k] = h
			var bare: bool = paved(p) or PIT.grow(2.0).has_point(p)
			land.mask[k * 4] = 0 if bare else 255
			land.mask[k * 4 + 1] = 0
			land.mask[k * 4 + 2] = 235 if bare else 0


static func build(game) -> void:
	var land = game.land
	land.deep[PLACE] = [FLOOR, WATER, "downtown"]
	land.change(land.boards + [PLACE], PLACE, "downtown")
	game._press_in()
	game._tables_changed()
	game.scenery.loading = true
	_lines(game)
	_join_streets(game)
	_furnish(game)
	game.scenery.loading = false
	game.scenery.sorted.clear()
	game.scenery.settle()
	game.scenery.replant()
	game.builder.undos.clear()


## A layout from when it stood in front of the city: take it up, and put it down where it is now, with whatever the player had added to it.
static func move(game) -> void:
	var land = game.land
	if not OLD in land.boards or land.deep.get(OLD, []).size() < 3 or land.deep[OLD][2] != "downtown" or PLACE in land.boards or _start(game).is_empty():
		return
	for e in game.plan.alive():
		for p in game.plan.edges[e].pts:
			if land.table_at(p) == OLD:
				return                             # somebody has laid track there
	var own := []
	for i in game.scenery.items.values():
		if land.table_at(Vector2(i.x, i.z)) == OLD and not game.scenery.KINDS[i.kind].get("many", false) and not game.scenery.KINDS[i.kind].get("group", "") == "Downtown":
			own.append(i.duplicate())
	game.land.hush = true
	game.take_table(OLD)
	build(game)
	game.Water.bring_cranes(game)
	game.scenery.clear_trees()
	game.crew.signals.plant([City.PLACE, PLACE])
	for i in own:
		var p := Vector2(i.x, i.z) + MOVED
		if i.kind in ["platform", "signal"] or game.scenery.of(i.kind).any(func(o): return Vector2(o.x, o.z).distance_to(p) < 1.0):
			continue
		var wide: float = game.scenery.KINDS[i.kind].box[0]
		for k in 400:                              # the nearest place where it is not in the way of anything
			var q := p + Vector2.from_angle(k * 2.4) * sqrt(k) * 3.0
			if land.table_at(q) == PLACE and land.on_board(q, wide) and land.at(q.x, q.y) > -2.0 and level(q) != 0.0 and game.scenery.under(q, wide) < 0 and game.plan.nearest(q, wide + 2.5).is_empty():
				game.scenery.add(i.kind, q.x, q.y, i.turn, {"y": level(q) if level(q) < INF else land.at(q.x, q.y), "name": i.get("name", "")})
				break
	game._show_all()


## The two streets of the city, which ran off the edge of the table, are brought round to meet each other beside the turning circle.
static func _join_streets(game) -> void:
	var lanes: Array = game.scenery.lanes().duplicate()
	for l in lanes.size():
		var road: PackedVector2Array = lanes[l]
		if road.size() < 40 or road[0].distance_to(Vector2(608.4, 147.0)) > 1.0 or road[-1].distance_to(Vector2(608.4, 173.0)) > 1.0:
			continue
		var bend := PackedVector2Array()
		for k in 65:
			bend.append(Vector2(601.0, 160.0) + Vector2.from_angle(PI / 2.0 - PI * k / 64.0) * 13.0)
		bend = Roads.even(bend)
		Roads.press(game, bend)
		var kept := PackedVector2Array()
		for p in road:
			if p.x < 600.6:
				kept.append(p)
		kept.append_array(bend)
		kept.append(kept[0])
		lanes[l] = kept
		game.scenery.set_lanes(lanes)
		for i in game.scenery.items.values():
			for p in bend:
				if p.distance_to(Vector2(i.x, i.z)) < 3.0:
					game.scenery.remove(i.id)
					break
		game.land.pave(Vector2(614.5, 165.0), Vector2(620.0, 166.8), 4.6)
		return


static func _add(game, kind: String, x: float, z: float, turn := 0.0, y := KERB) -> void:
	if game.scenery.KINDS.has(kind):
		game.scenery.add(kind, x, z, turn, {"y": y})


## A row of buildings from left to right, their fronts on a line, with a gap of so much between them.
static func _row(game, kinds: Array, x: float, front: float, face: float, gap := 0.15) -> void:
	for kind in kinds:
		if kind is float:
			x += kind
			continue
		if not game.scenery.KINDS.has(kind):
			continue
		var box: Array = game.scenery.KINDS[kind].box
		_add(game, kind, x + box[0], front - face * box[2], 0.0 if face > 0.0 else PI)
		x += box[0] * 2.0 + gap


static func _furnish(game) -> void:
	var land = game.land
	var r := RandomNumberGenerator.new()
	r.seed = 72
	# the station: a platform for each track, with a canopy over it, and the building between them and the avenue
	for k in 2:
		var side: float = [-1.0, 1.0][k]
		game.scenery.add("platform", STATION.x, RAILS[k] + side * 1.9, 0.0 if side < 0.0 else PI, {"y": 0.0, "name": NAME})
		_add(game, "umbrella_canopy", STATION.x + 6.0, RAILS[k] + side * 3.5, 0.0, 0.0)
	_add(game, "mercer_station", STATION.y, 151.2)
	# the block inside the loop
	_row(game, ["walkup_tan", "corner_hotel", 1.0, "tower_deco", 1.0, "walkup_brown", "walkup_red", "office_block", "tower_black", 1.0, "walkup_tan", "walkup_brown"], 665.0, 105.4, 1.0)
	# and along the avenue, with room on either side of the station to see the trains
	_row(game, ["townhouse_stone", "townhouse_red", "walkup_brown", "walkup_tan"], 631.0, 157.4, 1.0)
	_row(game, ["picture_palace"], 765.0, 157.4, 1.0)
	_row(game, ["corner_hotel", "walkup_red", "office_block", "walkup_brown"], 796.0, 157.4, 1.0)
	_add(game, "diner", 696.0, 151.4)
	for q in [["newsstand", 707.0, 155.6, 0.0], ["bench", 682.6, 153.0, PI / 2.0], ["bench", 757.0, 148.0, 0.0], ["flower_bed", 758.5, 153.0, 0.0]]:
		_add(game, q[0], q[1], q[2], q[3])
	for q in [["yellow_cab", 748, 161.2, 0.0], ["yellow_cab", 755, 161.2, 0.0]]:
		_add(game, q[0], q[1], q[2], q[3], 0.0)
	_add(game, "subway_entrance", WELLS[0], 175.3, PI)
	_add(game, "subway_entrance", WELLS[1], 175.3, 0.0)
	for q in [["newsstand", 725, 175.6, PI], ["hotdog_cart", 836, 158.6, 0.0], ["newsstand", 684, 68.4, 0.0], ["fire_hydrant", 668.6, 159.3, 0.0], ["fire_hydrant", 783.4, 159.3, 0.0], ["fire_hydrant", 702, 84.6, 0.0], ["fire_hydrant", 760, 68.8, 0.0],
			["bench", 631.0, 86, PI / 2.0], ["bench", 631.4, 106, PI / 2.0], ["bench", 838.6, 82, -PI / 2.0], ["bench", 838.6, 110, -PI / 2.0]]:
		_add(game, q[0], q[1], q[2], q[3])
	for x in [632, 648, 699, 714, 759, 804, 841]:            # lamps along the avenue, on both sides of it
		_add(game, "street_light", x, 159.4, 0.0)
		_add(game, "street_light", x + 9.0 if x < 834 else x, 174.6, PI)
	# cars left at the kerb
	for q in [["car", 642, 161.4, 0.0], ["car", 696, 172.3, PI], ["yellow_cab", 712, 172.3, PI], ["car", 754, 172.3, PI], ["car", 827, 172.3, PI], ["yellow_cab", 838, 172.3, PI], ["car", 670.9, 150, PI / 2.0], ["lorry", 792.6, 150, PI / 2.0], ["car", 671, 156, PI / 2.0]]:
		_add(game, q[0], q[1], q[2], q[3], 0.0)
	_add(game, "market_cross", CIRCLE.x, CIRCLE.y)
	# trees along the avenue, each in a square of earth, and some before the station and along the railway
	for q in TREES:
		if game.scenery.under(Vector2(q[0], q[1]), 0.5) < 0:
			game.scenery.add("tree3", q[0], q[1], r.randf() * TAU, {"y": KERB, "scale": r.randf_range(0.5, 0.66), "tint": Color(r.randf_range(0.9, 1.2), r.randf_range(0.85, 1.1), r.randf_range(0.8, 1.0))})
	for k in 90:                                 # and weeds that have got in by the railway and on the waste ground
		var q := Vector2(r.randf_range(646, 704), [r.randf_range(129.6, 132.0), r.randf_range(141.9, 144.6)][k % 2])
		if absf(q.x - CROSS[0]) > 5.4 and not paved(q):
			game.scenery.add("bush" if k % 5 == 0 else "weeds", q.x, q.y, r.randf() * TAU, {"scale": r.randf_range(0.4, 0.8)})
	# trees in the corners that the curve of the line leaves over
	for q in [[652, 96.5], [658, 90], [658, 102.5], [818, 96.5]]:
		var p := Vector2(q[0], q[1])
		if game.scenery.under(p, 2.2) < 0:
			game.scenery.add("tree1", p.x, p.y, r.randf() * TAU, {"y": KERB, "scale": r.randf_range(0.5, 0.64), "tint": Color(r.randf_range(0.9, 1.15), r.randf_range(0.9, 1.1), 0.9)})
	for k in 46:                                 # a little park at each end
		var p := Vector2(r.randf_range(629, 643) if k % 2 else r.randf_range(826, 847), r.randf_range(71, 122))
		if green(p) and [Vector2.ZERO, Vector2(1.5, 0), Vector2(-1.5, 0)].all(func(q): return green(p + q)) and game.scenery.under(p, 2.6) < 0:
			game.scenery.add("tree%d" % (k % 2), p.x, p.y, r.randf() * TAU, {"scale": r.randf_range(0.5, 0.75), "tint": Color(r.randf_range(0.85, 1.15), r.randf_range(0.9, 1.1), 0.9)})
	for q in [["flower_bed", 845.0, 73.0, 0.0], ["dog_walker", 631, 72.5, 0.0], ["children", 844, 118, 0.0]]:
		_add(game, q[0], q[1], q[2], q[3])
	for k in 60:                                 # and what grows outside the pavement
		var p := Vector2(r.randf_range(611.5, 640.0) if k % 2 else r.randf_range(849.2, 852.0), r.randf_range(80 if k % 2 else 67, 156))
		if land.at(p.x, p.y) > -2.5 and not paved(p):
			game.scenery.add("bush" if k % 3 == 0 else "weeds", p.x, p.y, r.randf() * TAU, {"scale": r.randf_range(0.5, 0.8)})
	land.push()
	land.solidify()
