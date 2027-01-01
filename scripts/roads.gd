extends RefCounted
## Roads: lanes of gravel that follow the lie of the land, with points about a centimetre apart.
## A gated crossing is made wherever one meets the railway on the level, and traffic finds its own way.

const TrackPlan = preload("res://scripts/track.gd")
const Scenery = preload("res://scripts/scenery.gd")
const TIGHT := 6.0            # the sharpest bend, as a radius
const HEADROOM := 5.6         # from a road up to a bridge over it
const WIDE := 2.3


## Points a centimetre apart along a line.
static func even(pts: PackedVector2Array) -> PackedVector2Array:
	var fine := TrackPlan.even(pts)
	var n := maxi(3, roundi(TrackPlan.measure(fine)))
	var out := PackedVector2Array()
	for i in n + 1:
		out.append(fine[roundi(float(i) / n * (fine.size() - 1))])
	return out


static func is_loop(pts: PackedVector2Array) -> bool:
	return pts.size() > 40 and pts[0].distance_to(pts[-1]) < 1.2


## The nearest place on any road: [distance, lane, point], or [].
static func nearest(game, p: Vector2, reach: float) -> Array:
	var best := []
	var least := reach
	var lanes: Array = game.scenery.lanes()
	for l in lanes.size():
		for k in lanes[l].size():
			var d: float = p.distance_to(lanes[l][k])
			if d < least:
				least = d
				best = [d, l, k]
	return best


## What the pointer would join: the end of a road, somewhere along one, or nothing.
static func snap(game, p: Vector2) -> Dictionary:
	var lanes: Array = game.scenery.lanes()
	for l in lanes.size():
		var r: PackedVector2Array = lanes[l]
		if is_loop(r):
			continue
		if r[0].distance_to(p) < 3.2:
			return {"at": r[0], "lane": l, "end": 0, "way": (r[0] - r[2]).normalized()}
		if r[-1].distance_to(p) < 3.2:
			return {"at": r[-1], "lane": l, "end": 1, "way": (r[-1] - r[-3]).normalized()}
	var hit := nearest(game, p, 2.6)
	if not hit.is_empty():
		return {"at": lanes[hit[1]][hit[2]]}
	return {"at": p}


## A piece of road from one place to another: { "pts", "b", "why" }.
static func propose(game, a: Dictionary, p: Vector2) -> Dictionary:
	var b := snap(game, p)
	if a.at.distance_to(b.at) < 5.0:
		return {"pts": PackedVector2Array(), "b": b, "why": "Too short"}
	var line := TrackPlan.curve(a.at, a.get("way", Vector2.ZERO), b.at, -b.way if b.has("way") else Vector2.ZERO)
	if line.size() < 2:
		return {"pts": PackedVector2Array(), "b": b, "why": "It cannot bend that way"}
	var fine := TrackPlan.even(line)
	var pts := even(line)
	return {"pts": pts, "b": b, "why": "Too sharp a bend" if TrackPlan.tightest(fine) < TIGHT else fault(game, pts)}


static func fault(game, pts: PackedVector2Array) -> String:
	for i in pts.size():
		var p := pts[i]
		if not game.land.on_board(p, 0.4):
			return "That is off the table"
		var y: float = game.land.at(p.x, p.y)
		if y < game.land.water(game.land.table_at(p)) + 0.2:
			return "There is water in the way. Raise the land first"
		for t in game.tables.ids():
			if game.tables.centre(t).distance_to(p) < 13.5:
				return "The turntable is in the way"
		var id: int = game.scenery.under(p, 1.9)
		if id >= 0 and Scenery.KINDS[game.scenery.items[id].kind].box[0] > 1.5 and game.scenery.items[id].kind != "fence":
			return "%s is in the way" % Scenery.label(game.scenery.items[id].kind)
		var hit: Array = game.plan.nearest(p, 3.0)
		if hit.is_empty() or game.plan.way(hit[1], hit[2]) == 2 or game.first_tunnel(hit[3]):
			continue
		var over: float = game.plan.up(hit[1], hit[2]) - y
		if over > 1.6 and over < HEADROOM:
			return "There is not enough room under the bridge"
		if absf(over) <= 1.6:
			var way := (pts[mini(i + 1, pts.size() - 1)] - pts[maxi(i - 1, 0)]).normalized()
			if absf(way.dot(game.plan.heading(hit[1], hit[2]))) > 0.82:
				return "A road can cross the track, but not run along it"
			if i < 5 or i > pts.size() - 6:
				return "It has to go right across the track"
	return ""


## Lay it, joining it to the roads it starts from and ends at, and press it into the land.
static func lay(game, pts: PackedVector2Array, a := {}, b := {}) -> void:
	press(game, pts)
	var lanes: Array = game.scenery.lanes()
	var all := pts.duplicate()
	var used := []
	if a.has("lane"):
		var r: PackedVector2Array = lanes[a.lane].duplicate()
		if a.end == 0:
			r.reverse()
		r.append_array(all.slice(1))
		all = r
		used.append(a.lane)
	if b.has("lane") and not b.lane in used:
		var r: PackedVector2Array = lanes[b.lane].duplicate()
		if b.end == 1:
			r.reverse()
		all.append_array(r.slice(1))
		used.append(b.lane)
	var out := []
	for l in lanes.size():
		if not l in used:
			out.append(lanes[l])
	out.append(all)
	game.scenery.set_lanes(out)
	# whatever grows there is cleared
	for i in game.scenery.items.values():
		if Scenery.KINDS[i.kind].get("many", false) or i.kind == "fence":
			for p in pts:
				if p.distance_to(Vector2(i.x, i.z)) < (2.2 if i.kind in ["bush", "weeds", "fence"] else 2.8):
					game.scenery.remove(i.id)
					break


## The road follows the land, smoothed out, and comes up level with any track it crosses.
static func press(game, pts: PackedVector2Array) -> void:
	var land = game.land
	var n := pts.size()
	var y := PackedFloat32Array()
	for p in pts:
		y.append(land.at(p.x, p.y))
	var held := y.duplicate()
	for pass_ in 2:
		var was := y.duplicate()
		for i in n:
			var sum := 0.0
			var count := 0
			for k in range(maxi(0, i - 7), mini(n, i + 8)):
				sum += was[k]
				count += 1
			# the two ends stay where they are, so that one piece follows on from another
			y[i] = lerpf(was[i], sum / count, smoothstep(0.0, 7.0, minf(i, n - 1 - i)))
	for i in n:
		var hit: Array = game.plan.nearest(pts[i], 12.0)
		if hit.is_empty() or game.plan.way(hit[1], hit[2]) > 0 or game.first_tunnel(hit[3]):
			continue
		var up: float = game.plan.up(hit[1], hit[2])
		if absf(up - held[i]) < 4.0:
			y[i] = lerpf(up, y[i], smoothstep(3.0, 12.0, hit[0]))
	var near := {}
	for i in n:
		var c: Rect2i = land._cells(pts[i], 6.6)
		for gz in range(c.position.y, c.end.y):
			for gx in range(c.position.x, c.end.x):
				var k: int = gz * land.W + gx
				var d := pts[i].distance_to(Vector2(land.X0 + gx * land.STEP, land.Z0 + gz * land.STEP))
				if d < 6.6 and (not near.has(k) or d < near[k][0]):
					near[k] = [d, y[i]]
	for k in near:
		if land.locked[k] or land.sunk[k] or land.rim[k] == 0:
			continue
		land.base[k] = lerpf(near[k][1], land.base[k], smoothstep(2.7, 6.4, near[k][0]))
		land._settle(k)
	for i in range(0, n - 1, 3):
		land.pave(pts[i], pts[mini(i + 3, n - 1)], WIDE)


## Let the grass grow over a road again.
static func forget(game, pts: PackedVector2Array) -> void:
	for p in pts:
		game.land.paint(p, WIDE + 1.6, "grass")
