extends RefCounted
## How the track is made up: blocks, where trains may stand, and junctions between them. Who goes where is for the dispatcher; the signal
## posts show what it has decided. The arm lies level for stop, and is raised when the road is set for whoever is coming.

const SHORT := 46.0           # anything shorter between two sets of points is part of the junction
const CLEAR := 3.9            # from the middle of one track to another that is out of the way

var game
var known := 0
var chain_of := {}            # edge -> block or connecting piece it is part of
var chains: Array = []        # { "edges", "len", "ends", "zone" }; zone >= 0 for a connecting piece
var zone_of := {}             # end of a block that leads into a junction -> which junction
var exits := {}               # the same ends -> the ends by which a train comes into the next block
var stops := {}               # the same ends -> how far short of the points a train has to wait
var posts := {}               # signal item -> the end it stands for
var warned := Vector2i(-1, -1)


func _init(g) -> void:
	game = g


func forget() -> void:
	warned = Vector2i(-1, -1)


# --- how the track is made up ---------------------------------------------

func _far(end: Vector2i) -> Vector2i:
	return Vector2i(end.x, 1 - end.y)


func _points_at(end: Vector2i) -> bool:
	var to: Array = game.plan.links[end]
	return to.size() > 1 or to.size() == 1 and game.plan.links[to[0]].size() > 1


## Look the track over, if it has been changed.
func measure() -> bool:
	var now := [game.plan.links]
	for e in game.plan.alive():
		now.append([e, game.plan.edges[e].len, game.plan.edges[e].pts[0], game.plan.edges[e].pts[-1], game.plan.edges[e].has("bridge")])
	if now.hash() == known:
		return false
	known = now.hash()
	chain_of.clear()
	chains.clear()
	zone_of.clear()
	exits.clear()
	stops.clear()
	posts.clear()
	var plan = game.plan
	for e in plan.alive():
		if chain_of.has(e):
			continue
		# back to one end of the run of plain track, then along to the other
		var from := Vector2i(e, 0)
		var seen := {e: true}
		while plan.links[from].size() == 1 and not _points_at(from) and not seen.has(plan.links[from][0].x):
			from = _far(plan.links[from][0])
			seen[from.x] = true
		var c := {"edges": [], "len": 0.0, "ends": [from, from], "zone": -1}
		var at := from
		while true:
			c.edges.append(at.x)
			c.len += plan.edges[at.x].len
			chain_of[at.x] = chains.size()
			c.ends[1] = _far(at)
			var out := _far(at)
			if plan.links[out].size() != 1 or _points_at(out) or chain_of.has(plan.links[out][0].x):
				break
			at = plan.links[out][0]
		chains.append(c)
	# junctions: points, and the short pieces between them
	var zone := {}
	var n := 0
	for end in plan.links:
		if not plan.edges[end.x] or zone.has(end) or not _points_at(end):
			continue
		var todo := [end]
		while not todo.is_empty():
			var at: Vector2i = todo.pop_back()
			if zone.has(at):
				continue
			zone[at] = n
			for to in plan.links[at]:
				todo.append(to)
			var c: Dictionary = chains[chain_of[at.x]]
			if c.len < SHORT and c.ends.all(func(q): return _points_at(q)):
				c.zone = n
				todo.append_array(c.ends)
		n += 1
	for end in zone:
		if chains[chain_of[end.x]].zone < 0:
			zone_of[end] = zone[end]
	for end in zone_of:
		exits[end] = _through(end, [])
		stops[end] = _wait_at(end)
	game.crew.dispatch.measure()
	return true


func _through(end: Vector2i, been: Array) -> Array:
	var out := []
	for to in game.plan.links[end]:
		if to in been:
			continue
		var c: Dictionary = chains[chain_of[to.x]]
		if c.zone < 0:
			out.append(to)
		else:
			out.append_array(_through(c.ends[1] if c.ends[0] == to else c.ends[0], been + [to]))
	return out


## How far back from the points a train has to stop to be clear of the other roads.
func _wait_at(end: Vector2i) -> float:
	var plan = game.plan
	var z: int = zone_of[end]
	var others := PackedVector2Array()
	var up: float = plan.end_up(end)
	for e in plan.alive():
		if chain_of[e] == chain_of[end.x]:
			continue
		var c: Dictionary = chains[chain_of[e]]
		if c.zone != z and not c.ends.any(func(q): return zone_of.get(q, -1) == z):
			continue
		var d := 0.0
		while d <= plan.edges[e].len:
			if absf(plan.up(e, d) - up) < 4.0:
				others.append(plan.at(e, d))
			d += 2.0
	var l: float = plan.edges[end.x].len
	var back := 4.0
	while back < minf(l - 2.0, 60.0):
		var p: Vector2 = plan.at(end.x, l - back if end.y == 1 else back)
		var near := false
		for q in others:
			if absf(q.x - p.x) < CLEAR and q.distance_to(p) < CLEAR:
				near = true
				break
		if not near:
			break
		back += 1.5
	return back + 2.0


# --- what the dispatcher has decided ---------------------------------------

## Every moment.
func run(delta: float) -> void:
	_player()
	_show(delta)


## May these points be moved? Not under a train that has been given the road over them.
func locked(end: Vector2i, by) -> bool:
	if not _points_at(end) or not chain_of.has(end.x):
		return false
	return game.crew.dispatch.locked(zone_of.get(end, chains[chain_of[end.x]].zone), by)


## Tell the player when a signal is against them.
func _player() -> void:
	var z: int = game.crew.dispatch.passed
	if z >= 0 and warned != Vector2i(-9, z):
		warned = Vector2i(-9, z)
		game.say("You have passed a signal at danger")
		game.sounds.touch("refuse")
	if z >= 0:
		return
	var at: Vector2i = game.crew.dispatch.refused
	if at.x < 0:
		if warned.x >= 0:
			warned = Vector2i(-1, -1)
		return
	var t = game.engine().train
	if t == null or absf(t.speed) < 1.0 or warned == at:
		return
	warned = at
	game.say("The signal is against you")



# --- the posts ------------------------------------------------------------

## Where a post stands beside the track for drivers coming along `way`: on their left. [place, turn]
static func beside(at: Vector2, way: Vector2) -> Array:
	return [at + Vector2(way.y, -way.x) * 2.6, atan2(way.y, -way.x)]


## Put posts where the junctions of these tables want them and have none, or only those within `area`.
func plant(tables: Array, area := Rect2()) -> void:
	measure()
	_fit_posts()
	for end in zone_of:
		if end in posts.values():
			continue
		var l: float = game.plan.edges[end.x].len
		var stood := false
		for side in [1.0, -1.0]:                # on the driver's left if there is room, or else on the right
			for back in [0.0, 5.0, 10.0, 16.0, 24.0]:
				var off: float = stops[end] + back
				if stood or off > l - 4.0:
					continue
				var d: float = l - off if end.y == 1 else off
				var at: Vector2 = game.plan.at(end.x, d)
				var way: Vector2 = game.plan.heading(end.x, d) * (1.0 if end.y == 1 else -1.0)
				var p: Array = beside(at, way)
				p[0] = at + (p[0] - at) * side
				if area.has_area() and not area.has_point(p[0]) or not game.land.table_at(p[0]) in tables or not game.land.on_board(p[0], 1.5) or game.plan.way(end.x, d) != 0:
					continue
				var hit: Array = game.plan.nearest(p[0], 2.2)
				if not hit.is_empty() or game.scenery.under(p[0], 0.5) >= 0 or absf(game.land.at(p[0].x, p[0].y) - game.plan.up(end.x, d)) > 1.2:
					continue
				game.scenery.add("signal", p[0].x, p[0].y, p[1])
				stood = true


func _fit_posts() -> void:
	posts.clear()
	for i in game.scenery.of("signal"):
		var face := Vector2(cos(i.turn), -sin(i.turn))      # the arm is read from this side
		var best := 42.0
		for end in zone_of:
			var l: float = game.plan.edges[end.x].len
			var p: Vector2 = game.plan.at(end.x, clampf(l - stops[end] if end.y == 1 else stops[end], 0.0, l))
			var d := minf(p.distance_to(Vector2(i.x, i.z)), game.plan.end_pos(end).distance_to(Vector2(i.x, i.z)))
			if d < best and game.plan.end_heading(end).dot(-face) > 0.5:
				best = d
				posts[i.id] = end


## Is the arm off for whoever comes up to this end?
func clear(end: Vector2i) -> bool:
	return game.crew.dispatch.cleared.has(end)


var post_due := 0.0


func _show(delta: float) -> void:
	post_due -= delta
	if post_due < 0.0:
		post_due = 2.0
		_fit_posts()
	for i in game.scenery.of("signal"):
		if not game.scenery.nodes.has(i.id):
			continue
		if not arms.has(i.id) or not is_instance_valid(arms[i.id]):
			arms[i.id] = game.scenery.nodes[i.id].find_child("Arm*", true, false)
		var up: bool = posts.has(i.id) and clear(posts[i.id])
		arms[i.id].rotation.x = lerpf(arms[i.id].rotation.x, 0.75 if up else 0.0, 1.0 - exp(-delta * 7.0))


var arms := {}
