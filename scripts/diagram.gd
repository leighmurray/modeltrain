extends Control
## The signal-box diagram: the plan painted on cream enamel, with live trains.

const FONT := preload("res://assets/fonts/Cabin.ttf")
const INK := Color("26221d")

var game
var u := 1.0                  # how large to draw things: smaller when there are more tables


func to_panel(p: Vector2) -> Vector2:
	var all: Rect2 = game.land.bounds()
	var k := minf((size.x - 90.0) / (all.size.x - 12.0), (size.y - 70.0) / (all.size.y - 4.8))
	return Vector2(size.x / 2.0, size.y / 2.0 + 4.0) + (p - all.get_center() - Vector2(0, 2.6)) * k


func _words(text: String, at: Vector2, px: int, colour := INK) -> void:
	var w := FONT.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x
	draw_string(FONT, at - Vector2(w / 2.0, 0), text, HORIZONTAL_ALIGNMENT_LEFT, -1, px, colour)


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color("e4dac0"))
	draw_rect(Rect2(Vector2.ONE * 12.0, size - Vector2.ONE * 24.0), INK, false, 3.0)
	var many: bool = game.land.boards.size() > 1
	u = clampf(to_panel(Vector2(100, 0)).distance_to(to_panel(Vector2.ZERO)) / 316.0, 0.42, 1.0)
	if many:
		for t in game.land.boards:            # the tables, faintly
			var r: Rect2 = game.land.rect(t)
			draw_rect(Rect2(to_panel(r.position), to_panel(r.end) - to_panel(r.position)), Color("cfc4a6"), false, 2.0)
		_words("ELDERWICK  SIGNAL  BOX", Vector2(size.x / 2.0, size.y - 22), 22)
	else:
		_words("ELDERWICK  SIGNAL  BOX", Vector2(size.x / 2.0, 205), 38)
	for i in game.scenery.items.values():
		if i.kind in ["station", "halt", "platform"]:
			var c := Vector2(i.x, i.z)
			var w: float = {"station": 33.0, "platform": 39.0, "halt": 12.0}[i.kind]
			var quad := PackedVector2Array()
			for q in [Vector2(-w, -4.5), Vector2(w, -4.5), Vector2(w, 0), Vector2(-w, 0)]:
				quad.append(to_panel(c + q.rotated(-i.turn)))
			draw_colored_polygon(quad, Color("a9a08a"))
			if game.jobs.head(i) == i.id:
				_words(i.name, to_panel(c + Vector2(0, -9.0).rotated(-i.turn)) + Vector2(0, 8) * u, int(22 * maxf(u, 0.75)))
	var want: Dictionary = game.jobs.wanted()
	for i in game.jobs.places("goods"):
		var mid := to_panel(Vector2(i.x, i.z) + Vector2(0, -3.0).rotated(-i.turn))
		draw_rect(Rect2(mid - Vector2(19, 12) * u, Vector2(38, 24) * u), Color("8f6f52"))
		draw_rect(Rect2(mid - Vector2(19, 12) * u, Vector2(38, 24) * u), INK, false, 3.0)
		_words({"colliery": "PIT", "merchant": "COAL", "creamery": "DAIRY", "goods_shed": "GOODS", "mill": "MILL", "fish_market": "FISH", "crusher": "STONE", "sawmill": "TIMBER", "yard_crane": "DOCK", "reach_stacker": "DEPOT"}[i.kind], mid + (Vector2(0, 33) if i.z < 5.0 else Vector2(52, 7)) * u, int(20 * maxf(u, 0.75)))
		# An arrow up out of the building, blinking, where goods wait to be loaded; an arrow down
		# into it, steady, where they are to be taken. Shape and movement, not just colour.
		if want.has(i.id):
			var load: bool = want[i.id][0] == "load"
			if not load or fmod(Time.get_ticks_msec() * 0.001, 0.9) < 0.6:
				var d := -1.0 if load else 1.0
				var tri := PackedVector2Array([mid + Vector2(0, 17 * d) * u, mid + Vector2(-15, -11 * d) * u, mid + Vector2(15, -11 * d) * u])
				var rim := PackedVector2Array([mid + Vector2(0, 23 * d) * u, mid + Vector2(-20, -14 * d) * u, mid + Vector2(20, -14 * d) * u])
				draw_colored_polygon(rim, INK)
				draw_colored_polygon(tri, Color("ffe08a") if load else Color("3d86ff"))
	var plan = game.plan
	for id in plan.alive():
		var e: Dictionary = plan.edges[id]
		var line := PackedVector2Array()
		for i in range(0, e.pts.size(), 8):
			line.append(to_panel(e.pts[i]))
		line.append(to_panel(e.pts[-1]))
		draw_polyline(line, INK, 9.0 * u, true)
	if game.has_hill():
		var tunnel := PackedVector2Array()
		for i in 40:
			tunnel.append(to_panel(game.in_tunnel(i / 39.0)))
		draw_polyline(tunnel, Color("a9a08a"), 26.0 * u, true)
		draw_polyline(tunnel, INK, 4.0 * u, true)
		_words("TUNNEL", tunnel[20] + Vector2(-74, 30) * u, int(26 * maxf(u, 0.7)))
	for id in game.tables.ids():
		var c := to_panel(game.tables.centre(id))
		draw_circle(c, 31.0 * u, INK, true, -1.0, true)
		draw_circle(c, 26.0 * u, Color("e4dac0"), true, -1.0, true)
		var d := Vector2.from_angle(game.tables.angle(id)) * 28.0 * u
		draw_line(c - d, c + d, INK, 9.0 * u, true)
	for end in plan.points:
		var to: Vector2i = plan.links[end][plan.points[end]]
		var line := PackedVector2Array()
		if not plan.edges[to.x]:
			continue
		for i in 14:
			var d := minf(30.0, plan.edges[to.x].len) * i / 13.0
			line.append(to_panel(plan.at(to.x, d if to.y == 0 else plan.edges[to.x].len - d)))
		draw_polyline(line, Color("d79a1e"), 11.0 * u, true)
		var c := to_panel(plan.end_pos(end))
		draw_circle(c, 17.0 * u, INK, true, -1.0, true)
		draw_circle(c, 12.0 * u, Color("f3c64a"), true, -1.0, true)
	# signals: a bar across the line for stop, an arrow along it for go
	var signals = game.crew.signals
	for id in signals.posts:
		var end: Vector2i = signals.posts[id]
		if not game.scenery.items.has(id) or end.x >= plan.edges.size() or not plan.edges[end.x] or not signals.stops.has(end):
			continue
		var l: float = plan.edges[end.x].len
		var at: float = clampf(l - signals.stops[end] if end.y == 1 else signals.stops[end], 0.0, l)
		var way: Vector2 = plan.heading(end.x, at) * (1.0 if end.y == 1 else -1.0)
		var left := Vector2(way.y, -way.x)
		var c := to_panel(plan.at(end.x, at)) + left * 19.0 * u
		if signals.clear(end):
			draw_colored_polygon(PackedVector2Array([c + way * 15.0 * u, c - way * 10.0 * u + left * 10.0 * u, c - way * 10.0 * u - left * 10.0 * u]), INK)
			draw_colored_polygon(PackedVector2Array([c + way * 9.0 * u, c - way * 7.0 * u + left * 6.0 * u, c - way * 7.0 * u - left * 6.0 * u]), Color("ffe08a"))
		else:
			draw_line(c - left * 12.0 * u, c + left * 12.0 * u, INK, 8.0 * u, true)
	for t in game.railway.trains:
		var line := PackedVector2Array()
		for p in t.samples():
			line.append(to_panel(p))
		var col := Color("c2261a") if game.engine() in t.cars else (Color("2c6486") if not t.engines().is_empty() else Color("6d6250"))
		draw_polyline(line, INK, 21.0 * u, true)
		draw_polyline(line, col, 15.0 * u, true)
		if game.engine() in t.cars:      # the train being driven has a white line through it
			draw_polyline(line, Color("fffaf0"), 5.0 * u, true)
		for e in t.engines():
			var c := to_panel(t.behind(t.origins[t.cars.find(e)]))
			draw_circle(c, 11.0 * u, INK, true, -1.0, true)
			draw_circle(c, 7.0 * u, col.lightened(0.55), true, -1.0, true)
	for v in game.railway.vehicles:
		if v.wrecked:
			var c := to_panel(Vector2(v.body.global_position.x, v.body.global_position.z))
			for d in [Vector2(9, 9), Vector2(9, -9)]:
				draw_line(c - d, c + d, Color("c2261a"), 7.0 * u, true)


func click(at: Vector2) -> void:
	for id in game.tables.ids():
		if to_panel(game.tables.centre(id)).distance_to(at) < maxf(32.0 * u, 15.0):
			game.tables.turn(id)
			return
	for end in game.plan.points:
		if to_panel(game.plan.end_pos(end)).distance_to(at) < maxf(34.0 * u, 15.0):
			game.throw_points(end)
			return
	for t in game.railway.trains:
		for e in t.engines():
			for p in t.samples():
				if to_panel(p).distance_to(at) < maxf(26.0 * u, 12.0):
					game.choose(game.engines.find(e))
					return
