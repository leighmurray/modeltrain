extends RefCounted
## Downtown, south of the city: blocks of tall buildings, streets with cars and streetcars, an elevated line on iron legs over them, and along
## the front of the table the ground cut away to show the subway under the avenue. `metro.gd` lays the streets and runs everything on them.

const Harbour = preload("res://scripts/harbour.gd")
const PLACE := Vector2i(2, 2)
const NAME := "MERCER ST"
const FLOOR := -13.0
const WATER := -12.95                    # none to be seen
const KERB := 0.16
const AREA := Rect2(372.0, 192.0, 232.0, 112.0)        # all of it paved
const PIT := Rect2(398.0, 297.4, 179.0, 21.0)          # where the ground is cut away
const BED := -11.5                       # of the subway's track
const EL := 8.6                          # how high the elevated track is
const ENDS := [411.5, 563.5]             # the middles of the half circles at each end of the elevated line, and its halves' z
const SIDES := [222.0, 261.0]
const BEND := 19.5
const CROSS := [430.0, 545.0]            # the streets from there to the avenue
const AVENUE := Vector2(287.0, 300.6)
const WALK := 11.2                       # out to the far side of the pavement round it
const NORTH := 214.0                     # the parks at the ends lie between these
const SOUTH := 268.0
const WELLS := [441.4, 528.6]            # where the steps go down from it, and from where to where across
const WELL := Vector2(301.25, 303.35)
const EDGE := 304.0                      # of the pavement beyond it, over the subway


static func why_not(game) -> String:
	if PLACE in game.land.boards:
		return "There is already a table where downtown would go"
	if not Vector2i(2, 1) in game.land.boards:
		return "Downtown joins on to the city, so that has to come first"
	if not PLACE in game.land.free_places():
		return "There are too many tables to add downtown as well"
	return ""


## The little parks at each end, outside the curve of the line.
static func green(p: Vector2) -> bool:
	if p.y < NORTH or p.y > SOUTH or not AREA.has_point(p):
		return false
	return p.distance_to(Vector2(clampf(p.x, ENDS[0], ENDS[1]), (SIDES[0] + SIDES[1]) / 2.0)) > BEND + WALK and (p.x < ENDS[0] or p.x > ENDS[1])


## How high the paving is here, which is not the land but something laid over it; INF where there is none.
static func level(p: Vector2) -> float:
	if not AREA.has_point(p) or green(p):
		return INF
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
			if AREA.grow(0.3).has_point(p) and not green(p):
				h = -0.5
			if PIT.grow_individual(0.3, 0.0, 0.3, 0.0).has_point(p):
				h = BED - 0.3
			land.base[k] = h
			var bare: bool = AREA.has_point(p) and not green(p) or PIT.grow(1.0).has_point(p)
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
	_furnish(game)
	game.scenery.loading = false
	game.scenery.sorted.clear()
	game.scenery.settle()
	game.scenery.replant()
	game.builder.undos.clear()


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
	# north of the elevated line, looking south to it
	_row(game, ["walkup_red", "walkup_tan", "office_block", "walkup_brown", "walkup_red", "walkup_tan", "tower_black", "walkup_brown", "picture_palace", "walkup_red", "office_block", "walkup_tan", "corner_hotel"], 389.0, 210.8, 1.0)
	# the block inside the loop
	_row(game, ["walkup_tan", "corner_hotel", 1.0, "tower_deco", 1.0, "walkup_brown", "walkup_red", "office_block", "tower_black", 1.0, "walkup_tan", "walkup_brown"], 418.0, 250.4, 1.0)
	# and those on the avenue
	_row(game, ["walkup_brown", "office_block", "walkup_tan"], 384.5, 284.4, 1.0)
	_row(game, ["picture_palace", "walkup_red", "walkup_tan", "corner_hotel", "walkup_brown", "office_block", "walkup_red"], 437.5, 284.4, 1.0)
	_row(game, ["corner_hotel", "walkup_red", "walkup_brown"], 552.0, 284.4, 1.0)
	_add(game, "diner", 376.4, 226, PI / 2.0)
	_add(game, "subway_entrance", WELLS[0], 302.3, PI)
	_add(game, "subway_entrance", WELLS[1], 302.3, 0.0)
	for q in [["newsstand", 481, 302.6, PI], ["hotdog_cart", 503, 285.7, 0.0], ["hotdog_cart", 592, 285.6, 0.0], ["newsstand", 440, 213.4, 0.0], ["fire_hydrant", 424.6, 286.3, 0.0], ["fire_hydrant", 539.4, 286.3, 0.0], ["fire_hydrant", 458, 229.9, 0.0], ["fire_hydrant", 516, 214.2, 0.0],
			["bench", 383.0, 231, PI / 2.0], ["bench", 383.4, 254, PI / 2.0], ["bench", 592.2, 231, -PI / 2.0], ["bench", 592, 252, -PI / 2.0]]:
		_add(game, q[0], q[1], q[2], q[3])
	for x in [378, 404, 455, 470, 515, 560, 597]:            # lamps along the avenue, on both sides of it
		_add(game, "street_light", x, 286.4, 0.0)
		_add(game, "street_light", x + 9.0 if x < 590 else x, 301.6, PI)
	# cars left at the kerb
	for q in [["car", 398, 288.4, 0.0], ["car", 452, 299.3, PI], ["yellow_cab", 468, 299.3, PI], ["car", 510, 299.3, PI], ["car", 583, 299.3, PI], ["yellow_cab", 594, 299.3, PI], ["car", 426.9, 277, PI / 2.0], ["lorry", 548.6, 277, PI / 2.0], ["car", 427, 283, PI / 2.0]]:
		_add(game, q[0], q[1], q[2], q[3], 0.0)
	# trees in the corners that the curve of the line leaves over
	for q in [[379, 199], [380, 208], [405, 241], [411, 234.5], [411, 247.5], [571, 241]]:
		var p := Vector2(q[0], q[1])
		if game.scenery.under(p, 2.2) < 0:
			game.scenery.add("tree1", p.x, p.y, r.randf() * TAU, {"y": KERB, "scale": r.randf_range(0.5, 0.64), "tint": Color(r.randf_range(0.9, 1.15), r.randf_range(0.9, 1.1), 0.9)})
	for k in 46:                                 # a little park at each end
		var p := Vector2(r.randf_range(374, 396) if k % 2 else r.randf_range(579, 602), r.randf_range(216, 266))
		if green(p) and [Vector2.ZERO, Vector2(1.5, 0), Vector2(-1.5, 0)].all(func(q): return green(p + q)) and game.scenery.under(p, 2.6) < 0:
			game.scenery.add("tree%d" % (k % 2), p.x, p.y, r.randf() * TAU, {"scale": r.randf_range(0.5, 0.75), "tint": Color(r.randf_range(0.85, 1.15), r.randf_range(0.9, 1.1), 0.9)})
	for q in [["flower_bed", 376.5, 262.0, 0.0], ["flower_bed", 598.0, 219.0, 0.0], ["dog_walker", 381, 217.5, 0.0], ["children", 597, 262, 0.0]]:
		_add(game, q[0], q[1], q[2], q[3])
	for k in 60:                                 # and what grows outside the pavement
		var p := Vector2(r.randf_range(367.5, 371.0) if k % 2 else r.randf_range(605.2, 608.0), r.randf_range(194, 295))
		if land.at(p.x, p.y) > -2.5:
			game.scenery.add("bush" if k % 3 == 0 else "weeds", p.x, p.y, r.randf() * TAU, {"scale": r.randf_range(0.5, 0.8)})
	land.push()
	land.solidify()
