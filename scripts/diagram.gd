extends Control
## The signal-box diagram: the plan in miniature, live trains, and points to click.

var game
const PAD := 14.0


func to_panel(p: Vector2) -> Vector2:
	var k := minf((size.x - PAD * 2.0) / 232.0, (size.y - PAD * 2.0) / 108.0)
	return size / 2.0 + Vector2(p.x, p.y - 5.0) * k


func _draw() -> void:
	var plan = game.plan
	for e in plan.edges:
		var line := PackedVector2Array()
		for i in range(0, e.pts.size(), 12):
			line.append(to_panel(e.pts[i]))
		line.append(to_panel(e.pts[-1]))
		draw_polyline(line, Color("8d8a80"), 2.0, true)
	for end in plan.points:
		var to: Vector2i = plan.links[end][plan.points[end]]
		var line := PackedVector2Array()
		for i in 12:
			var d := 34.0 * i / 11.0
			line.append(to_panel(plan.at(to.x, d if to.y == 0 else plan.edges[to.x].len - d)))
		draw_polyline(line, Color("f0b849"), 3.5, true)
		var c := to_panel(plan.end_pos(end))
		draw_circle(c, 7.0, Color("1d1c1a"))
		draw_circle(c, 5.0, Color("f0b849"))
	for i in game.trains.size():
		var t = game.trains[i]
		var line := PackedVector2Array()
		for p in t.samples():
			line.append(to_panel(p))
		var col := Color("ff6a4d") if i == game.current else Color("7fb3c8")
		draw_polyline(line, col, 6.0, true)
		draw_circle(line[0], 4.5, col.lightened(0.4))


func _gui_input(e: InputEvent) -> void:
	if e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT:
		for end in game.plan.points:
			if to_panel(game.plan.end_pos(end)).distance_to(e.position) < 16.0:
				game.throw_points(end)
				accept_event()
				return
		for i in game.trains.size():
			for p in game.trains[i].samples():
				if to_panel(p).distance_to(e.position) < 9.0:
					game.choose(i)
					accept_event()
					return
