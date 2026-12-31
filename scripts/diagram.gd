extends Control
## The signal-box diagram: the plan painted on cream enamel, with live trains.

const FONT := preload("res://assets/fonts/Cabin.ttf")
const INK := Color("26221d")

var game


func to_panel(p: Vector2) -> Vector2:
	var k := minf((size.x - 90.0) / 232.0, (size.y - 70.0) / 122.0)
	return Vector2(size.x / 2.0, size.y / 2.0 + 4.0) + Vector2(p.x, p.y - 5.0) * k


func _words(text: String, at: Vector2, px: int, colour := INK) -> void:
	var w := FONT.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x
	draw_string(FONT, at - Vector2(w / 2.0, 0), text, HORIZONTAL_ALIGNMENT_LEFT, -1, px, colour)


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color("e4dac0"))
	draw_rect(Rect2(Vector2.ONE * 12.0, size - Vector2.ONE * 24.0), INK, false, 3.0)
	_words("ELDERWICK  SIGNAL  BOX", Vector2(size.x / 2.0, 205), 38)
	for i in game.scenery.items.values():
		if i.kind in ["station", "halt"]:
			var c := Vector2(i.x, i.z)
			var w := 33.0 if i.kind == "station" else 12.0
			var quad := PackedVector2Array()
			for q in [Vector2(-w, -4.5), Vector2(w, -4.5), Vector2(w, 0), Vector2(-w, 0)]:
				quad.append(to_panel(c + q.rotated(-i.turn)))
			draw_colored_polygon(quad, Color("a9a08a"))
			_words(i.name, to_panel(c + Vector2(0, -9.0).rotated(-i.turn)) + Vector2(0, 8), 22)
	var want: Dictionary = game.jobs.wanted()
	for i in game.jobs.places("goods"):
		var mid := to_panel(Vector2(i.x, i.z) + Vector2(0, -3.0).rotated(-i.turn))
		draw_rect(Rect2(mid - Vector2(19, 12), Vector2(38, 24)), Color("8f6f52"))
		draw_rect(Rect2(mid - Vector2(19, 12), Vector2(38, 24)), INK, false, 3.0)
		_words({"colliery": "PIT", "merchant": "COAL", "creamery": "DAIRY", "goods_shed": "GOODS"}[i.kind], mid + (Vector2(0, 33) if i.z < 5.0 else Vector2(52, 7)), 20)
		# An arrow up out of the building, blinking, where goods wait to be loaded; an arrow down
		# into it, steady, where they are to be taken. Shape and movement, not just colour.
		if want.has(i.id):
			var load: bool = want[i.id][0] == "load"
			if not load or fmod(Time.get_ticks_msec() * 0.001, 0.9) < 0.6:
				var d := -1.0 if load else 1.0
				var tri := PackedVector2Array([mid + Vector2(0, 17 * d), mid + Vector2(-15, -11 * d), mid + Vector2(15, -11 * d)])
				var rim := PackedVector2Array([mid + Vector2(0, 23 * d), mid + Vector2(-20, -14 * d), mid + Vector2(20, -14 * d)])
				draw_colored_polygon(rim, INK)
				draw_colored_polygon(tri, Color("ffe08a") if load else Color("3d86ff"))
	var plan = game.plan
	for id in plan.alive():
		var e: Dictionary = plan.edges[id]
		var line := PackedVector2Array()
		for i in range(0, e.pts.size(), 8):
			line.append(to_panel(e.pts[i]))
		line.append(to_panel(e.pts[-1]))
		draw_polyline(line, INK, 9.0, true)
	if game.has_hill():
		var tunnel := PackedVector2Array()
		for i in 40:
			tunnel.append(to_panel(game.in_tunnel(i / 39.0)))
		draw_polyline(tunnel, Color("a9a08a"), 26.0, true)
		draw_polyline(tunnel, INK, 4.0, true)
		_words("TUNNEL", tunnel[20] + Vector2(-74, 30), 26)
	for id in game.tables.ids():
		var c := to_panel(game.tables.centre(id))
		draw_circle(c, 31.0, INK, true, -1.0, true)
		draw_circle(c, 26.0, Color("e4dac0"), true, -1.0, true)
		var d := Vector2.from_angle(game.tables.angle(id)) * 28.0
		draw_line(c - d, c + d, INK, 9.0, true)
	var n := 0
	for end in plan.points:
		n += 1
		var to: Vector2i = plan.links[end][plan.points[end]]
		var line := PackedVector2Array()
		if not plan.edges[to.x]:
			continue
		for i in 14:
			var d := minf(30.0, plan.edges[to.x].len) * i / 13.0
			line.append(to_panel(plan.at(to.x, d if to.y == 0 else plan.edges[to.x].len - d)))
		draw_polyline(line, Color("d79a1e"), 11.0, true)
		var c := to_panel(plan.end_pos(end))
		draw_circle(c, 21.0, INK, true, -1.0, true)
		draw_circle(c, 17.0, Color("f3c64a"), true, -1.0, true)
		_words(str(n), c + Vector2(0, 9), 27)
	for t in game.railway.trains:
		var line := PackedVector2Array()
		for p in t.samples():
			line.append(to_panel(p))
		var col := Color("c2261a") if game.engine() in t.cars else (Color("2c6486") if not t.engines().is_empty() else Color("6d6250"))
		draw_polyline(line, INK, 21.0, true)
		draw_polyline(line, col, 15.0, true)
		if game.engine() in t.cars:      # the train being driven has a white line through it
			draw_polyline(line, Color("fffaf0"), 5.0, true)
		for e in t.engines():
			var c := to_panel(t.behind(t.origins[t.cars.find(e)]))
			draw_circle(c, 11.0, INK, true, -1.0, true)
			draw_circle(c, 7.0, col.lightened(0.55), true, -1.0, true)
	for v in game.railway.vehicles:
		if v.wrecked:
			var c := to_panel(Vector2(v.body.global_position.x, v.body.global_position.z))
			for d in [Vector2(9, 9), Vector2(9, -9)]:
				draw_line(c - d, c + d, Color("c2261a"), 7.0, true)


func click(at: Vector2) -> void:
	for id in game.tables.ids():
		if to_panel(game.tables.centre(id)).distance_to(at) < 32.0:
			game.tables.turn(id)
			return
	for end in game.plan.points:
		if to_panel(game.plan.end_pos(end)).distance_to(at) < 34.0:
			game.throw_points(end)
			return
	for t in game.railway.trains:
		for e in t.engines():
			for p in t.samples():
				if to_panel(p).distance_to(at) < 26.0:
					game.choose(game.engines.find(e))
					return
