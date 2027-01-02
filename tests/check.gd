extends SceneTree
## Drives the trains about and checks that nothing derails, jumps or collides.
##   godot --headless --path . --fixed-fps 60 -s tests/check.gd

var fails := 0


const Roads = preload("res://scripts/roads.gd")
const FIRST := [558, 22, 2, 1, 1485.5, -1361.3, 15291.0]      # Elderwick added up: things, kinds, trains, tables, track, where things stand, land

func ok(good: bool, what: String) -> void:
	print(("ok    " if good else "FAIL  ") + what)
	if not good:
		fails += 1


const Train = preload("res://scripts/train.gd")
const Tunnels = preload("res://scripts/tunnels.gd")
const TABLES := 12           # on the whole railway
const TRAINS := 9             # four at work, four standing by in the depot, and the one at the dock
const TrackPlan = preload("res://scripts/track.gd")
const DT := 1.0 / 60.0
var passenger: Array = []
var goods: Array = []


## Put trains on the track: rows of [vehicles, edge, direction, distance of the front].
func lay(m, rows: Array) -> void:
	var r = m.railway
	for l in r.links:
		l[0].queue_free()
	r.links.clear()
	r.wrecks.clear()
	r.trains.clear()
	for row in rows:
		for v in row[0]:
			v.face = 1
			v.lift = 1.0
			v.shift = 0.0
			v.surge = 0.0
			v.slip = 0.0
			v.body.freeze = true
			v.regulator = 0.0
			v.reverser = 1.0
			v.brake = 0.0
			v.pressure = 192.0
			v.crew = false
			v.load = {}
			v.riders = {}
		# the back of the main line is in two parts, cut where the works siding leaves it
		var edge: int = row[1]
		var d: float = row[3]
		var first: float = m.plan.edges[4].len if m.plan.edges.size() > 5 else INF
		if edge == 4 and row[2] < 0:
			d = first + m.plan.edges[5].len - d
		if edge == 4 and d > first:
			edge = 5
			d -= first
		if row[2] < 0:
			d = m.plan.edges[edge].len - d
		r.trains.append(Train.new(m.plan, row[0].duplicate(), edge, row[2], d))
	m._pose_all()


func run(m, seconds: float) -> void:
	for i in int(seconds / DT):
		m.railway.step(DT)


## Run with the physics engine going too.
func watch(m, seconds: float) -> void:
	for i in int(seconds / DT):
		m.railway.step(DT)
		m._pose_all()
		await physics_frame


func gap(a, b) -> float:
	var best := INF
	var bs: PackedVector2Array = b.samples()
	for p in a.samples():
		for q in bs:
			best = minf(best, p.distance_to(q))
	return best


func _shunting(m) -> void:
	var r = m.railway
	var a = null
	lay(m, [[passenger, 4, 1, 120.0], [goods, 4, 1, 175.0]])
	a = r.trains[0]
	a.speed = 4.0
	run(m, 8.0)
	ok(r.trains.size() == 1 and r.trains[0].cars.size() == 7, "a gentle touch couples the trains")
	ok(r.trains[0].cars[0] == goods[0] and r.trains[0].cars[4] == passenger[0], "in the right order")
	var before: Vector2 = r.trains[0].behind(r.trains[0].origins[4])
	r.trains.append(r.trains[0].cut(3))
	ok(r.trains[1].cars == passenger and before.distance_to(r.trains[1].behind(r.trains[1].origins[0])) < 0.01, "uncoupling parts them without moving anything")
	# back on to it, buffers first, from the other end and facing the other way
	lay(m, [[passenger, 4, 1, 120.0], [goods, 4, -1, m.plan.edges[4].len + m.plan.edges[5].len - 145.0]])
	r.trains[0].speed = 4.0
	run(m, 8.0)
	ok(r.trains.size() == 1 and goods[0].face * passenger[0].face == -1, "engines couple nose to nose")
	var t = r.trains[0]
	var worst := 0.0
	for i in t.cars.size():
		var pv: Array = t.pivots(i)
		worst = maxf(worst, absf(pv[0].distance_to(pv[1]) - 2.0 * t.cars[i].spec.pivots[0]))
	ok(worst < 0.25, "and stay in line (%.3f cm)" % worst)
	lay(m, [[passenger, 4, 1, 120.0], [goods, 4, 1, 160.0]])
	a = r.trains[0]
	a.speed = 9.0
	r.trains[1].vacuum = 21.0
	var hit := false
	for i in 120:
		var p: float = r.trains[0].mass() * r.trains[0].speed + r.trains[1].mass() * r.trains[1].speed
		var still: bool = r.trains[1].speed == 0.0
		r.step(DT)
		if still and r.trains[1].speed > 0.5:
			var q: float = r.trains[0].mass() * r.trains[0].speed + r.trains[1].mass() * r.trains[1].speed
			hit = absf(q - p) < 0.05 * p and r.trains[1].speed > r.trains[0].speed
			break
	ok(hit and r.trains.size() == 2 and not r.is_wrecked(), "a rough shunt knocks the other train on, momentum kept")
	var left = r.trains[0].cut(0)
	r.trains.append(left)
	left.speed = 3.0
	r.trains[0].speed = 6.0
	run(m, 3.0)
	ok(left.speed == 0.0, "vehicles cut loose brake themselves")


## Sweep a train-sized space along every track: nothing solid may stand in it.
func _clearance(m) -> void:
	await physics_frame
	var space: PhysicsDirectSpaceState3D = m.get_world_3d().direct_space_state
	var skip: Array = m.railway.vehicles.map(func(v): return v.body.get_rid())
	for s in m.works.stops.values():
		skip.append(s[0].get_rid())
	var found := {}
	for e in m.plan.alive():
		var x := 0.0
		while x < m.plan.edges[e].len - 1.0:
			var a: Vector2 = m.plan.at(e, x)
			var b: Vector2 = m.plan.at(e, x + 1.0)
			var n := (b - a).orthogonal().normalized()
			for w in [-1.6, 0.0, 1.6]:
				for y in [1.2, 3.0, 4.6]:
					var q := PhysicsRayQueryParameters3D.create(Vector3(a.x + n.x * w, y, a.y + n.y * w), Vector3(b.x + n.x * w, y, b.y + n.y * w))
					q.exclude = skip
					if space.intersect_ray(q):
						found["track %d at %d cm" % [e, x]] = true
			x += 1.0
	ok(found.is_empty(), "every track is clear of scenery, tunnel included %s" % [found.keys().slice(0, 6)])


## The great articulated engine goes everywhere the others do.
func _giant(m) -> void:
	var a = m.make_vehicle("allegheny", 1600)
	var b = m.make_vehicle("long_tender", 0)
	var cars := [a, b]
	var skip: Array = m.railway.vehicles.map(func(v): return v.body.get_rid())
	for s in m.works.stops.values():
		skip.append(s[0].get_rid())
	var space: PhysicsDirectSpaceState3D = m.get_world_3d().direct_space_state
	var hits := {}
	var off := 0.0
	for e in [0, 2, 4, 5]:
		var x := 40.0
		while x < m.plan.edges[e].len:
			lay(m, [])
			var t = Train.new(m.plan, cars, e, 1, x)
			m.railway.trains.append(t)
			m._pose_all()
			for i in 2:
				var v = cars[i]
				for half in [-1.45, 1.45]:
					for up in [1.6, 3.2, 4.2]:
						var l: float = v.spec.half - 0.4
						var q := PhysicsRayQueryParameters3D.create(v.body.to_global(Vector3(-l, up - m.plan.rail_top, half)), v.body.to_global(Vector3(l, up - m.plan.rail_top, half)))
						q.exclude = skip
						if space.intersect_ray(q):
							hits["track %d at %d" % [e, x]] = true
				for bogie in v.bogies:
					var g: Vector3 = bogie.global_position
					var on: Array = m.plan.nearest(Vector2(g.x, g.z), 3.0)
					off = maxf(off, on[0] if v == a else 0.0)
			x += 6.0
	ok(hits.is_empty(), "the Allegheny clears the tunnel, platforms and scenery %s" % [hits.keys().slice(0, 6)])
	ok(off < 0.05 and a.bogies.size() == 3 and a.rods.size() == 12, "and each of its three trucks stays on the rails (%.3f cm)" % off)
	lay(m, [[[a, b] + passenger.slice(1) + goods.slice(1), 5, 1, 120.0]])
	a.regulator = 0.6
	run(m, 14.0)
	ok(a.speed > 12.0 and not m.railway.is_wrecked(), "and walks off with everything on the layout (%.1f cm/s)" % a.speed)
	lay(m, [])
	for v in cars:
		m.withdraw(v)
	await m.get_tree().process_frame


## Land of any shape: swept on at the edge, cut away, saved and undone, and what stands on it left in peace.
func _outline(m) -> void:
	m.start_again("elderwick")
	var land = m.land
	var b = m.builder
	var flat: int = hash(land.base)
	var was: int = m.scenery.items.size()
	ok(land.odd.is_empty() and land.loops.size() == 1 and land.nudge.is_empty() and not m.to_dict().land.has("out"), "the railway begins as a plain rectangle")
	b.set_open(true)
	b.pick("land")
	var sweep := func(what: String, way: Array, r: float) -> String:
		m.note.text = ""
		b.brush = what
		b.brush_size = r
		b.sweep = PackedVector2Array(way)
		b._finish_sweep()
		return m.note.text
	ok(sweep.call("add", [Vector2(300, 20), Vector2(330, 20)], 10.0) != "" and land.boards.size() == 1, "new land has to begin at the edge")
	ok(sweep.call("add", [Vector2(112, 30), Vector2(190, 20)], 16.0) == "", "land can be swept on")
	ok(land.on_board(Vector2(190, 20), 8.0) and not land.on_board(Vector2(190, 50)) and not land.on_board(Vector2(190, -30)) and absf(land.extent.end.x - 206.0) < 1.5, "just where it was swept (to %d cm)" % land.extent.end.x)
	ok(land.loops.size() == 1 and not land.nudge.is_empty(), "with one smooth edge round it all")
	# the edge bends gently: no steps are left of the squares
	var worst := 0.0
	var walk: Array = m.boards._walk(land.loops[0])
	for n in walk.size():
		var a: Vector2 = walk[n][1] - walk[n - 2][1]
		var c: Vector2 = walk[(n + 2) % walk.size()][1] - walk[n][1]
		if walk[n][1].x > 130.0:
			worst = maxf(worst, absf(a.angle_to(c)))
	ok(worst < 0.5, "the squares do not show in it (%d degrees at most)" % rad_to_deg(worst))
	var step := 0.0
	for z in range(18, 44):
		step = maxf(step, absf(land.at(121.3, z) - land.at(122.2, z)))
	ok(step < 0.8, "and no step in the land where it joins (%.2f cm)" % step)
	await m.get_tree().physics_frame
	await m.get_tree().physics_frame
	var space: PhysicsDirectSpaceState3D = m.get_world_3d().direct_space_state
	var down := func(p: Vector2) -> Dictionary:
		return space.intersect_ray(PhysicsRayQueryParameters3D.create(Vector3(p.x, 60, p.y), Vector3(p.x, -60, p.y)))
	var hit: Dictionary = down.call(Vector2(185, 12))
	var miss: Dictionary = down.call(Vector2(190, 60))
	ok(hit and absf(hit.position.y - land.at(185, 12)) < 0.6 and (miss.is_empty() or miss.position.y < -20.0), "it is solid, and there is nothing beside it")
	# by hand, with the mouse, from the edge out over the floor
	m.set_view(0)
	m.cam.look_at_from_position(Vector3(-60, 260, 160), Vector3(-60, 0, -40))
	b._choose_brush("add")
	b.brush_size = 12.0
	var mouse := func(at: Vector2, kind: String) -> void:
		var e: InputEventMouse = InputEventMouseMotion.new() if kind == "move" else InputEventMouseButton.new()
		e.position = m.cam.unproject_position(Vector3(at.x, 0, at.y))
		if kind != "move":
			e.button_index = MOUSE_BUTTON_LEFT
			e.pressed = kind == "down"
		b.input(e)
	mouse.call(Vector2(-60, -58), "down")
	for n in 9:
		mouse.call(Vector2(-60, -58 - n * 3), "move")
	ok(b.sweep.size() > 5 and b.swath.mesh.get_surface_count() == 1 and not land.on_board(Vector2(-60, -80)), "what will be joined on is shown while the button is held")
	mouse.call(Vector2(-60, -82), "up")
	ok(land.on_board(Vector2(-60, -88), 2.0) and b.sweep.is_empty(), "and is there when it is let go")
	# a sweep along the edge leaves no slot behind
	sweep.call("add", [Vector2(-60, 74), Vector2(-20, 84), Vector2(20, 74)], 14.0)
	ok(land.loops.size() == 1 and land.on_board(Vector2(-20, 67)), "a narrow gap is filled in")
	# cutting
	var before: int = m.plan.alive().size()
	sweep.call("cut", [Vector2(-130, 40), Vector2(0, 42)], 12.0)
	var bare := 0
	for e in m.plan.alive():
		for p in m.plan.edges[e].pts:
			bare += 0 if land.on_board(p, 2.0) else 1
	ok(bare == 0 and m.plan.alive().size() == before, "track keeps the ground it lies on")
	var adrift: Array = m.scenery.items.values().filter(func(i): return not land.on_board(Vector2(i.x, i.z)))
	ok(adrift.is_empty(), "nothing is left standing on air")
	ok(sweep.call("cut", [Vector2(150, 0), Vector2(150, 70)], 9.0) != "" and land.on_board(Vector2(190, 10)), "no piece is left by itself")
	# kept, and built on
	var kept: Dictionary = bytes_to_var(var_to_bytes(m.to_dict()))
	var shape: int = hash(land.out)
	m.from_dict(kept)
	ok(hash(land.out) == shape and land.on_board(Vector2(190, 10)) and not land.on_board(Vector2(190, 50)), "its shape is saved")
	ok(m.scenery.fits("cottage" if m.scenery.KINDS.has("cottage") else "signal_box", Vector2(180, 14), 0.0) == "", "and can be built on")
	m.start_again("elderwick")
	b.pick("land")
	sweep.call("add", [Vector2(112, 30), Vector2(190, 20)], 16.0)
	sweep.call("cut", [Vector2(200, 30), Vector2(200, -20)], 9.0)
	b.undo()
	ok(land.on_board(Vector2(199, 10)), "a cut can be undone")
	b.undo()
	ok(land.boards.size() == 1 and land.odd.is_empty() and hash(land.base) == flat and m.scenery.items.size() == was, "and so can new land, leaving all as it was")
	# a ready-made place takes the room it needs
	sweep.call("add", [Vector2(112, 30), Vector2(170, 30)], 14.0)
	m.add_harbour()
	ok(Vector2i(1, 1) in land.boards and not land.odd.has(Vector2i(1, 0)) and m.railway.trains.size() >= 3, "the harbour can still be joined on (%s)" % m.note.text)
	ok(sweep.call("cut", [Vector2(360, 60), Vector2(360, 120)], 10.0).contains("ready made"), "and keeps its own ground")
	b.set_open(false)


## Rivers, lakes, the sea, woods and other ground, wherever they are swept.
func _brushes(m) -> void:
	m.start_again("bare")
	var land = m.land
	var b = m.builder
	var sweep := func(what: String, way: Array, r: float) -> String:
		m.note.text = ""
		b.brush = what
		b.brush_size = r
		b.sweep = PackedVector2Array(way)
		b._finish_sweep()
		return m.note.text
	b.set_open(true)
	b.pick("land")
	ok(not land.painted and not m.to_dict().land.has("pool"), "nothing is kept for painted water until there is some")
	var grass := func() -> int:
		var rgb := PackedByteArray()
		for k in range(0, land.mask.size(), 28):
			rgb.append(land.mask[k])
			rgb.append(land.mask[k + 1])
			rgb.append(land.mask[k + 2])
		return hash(rgb)
	var spill := func() -> int:             # where painted water ends, the ground has to be higher than it
		var out := 0
		for j in range(1, land.D - 1):
			for i in range(1, land.W - 1):
				var k: int = j * land.W + i
				if land.pool[k] > land.DRY and land.rim[k] > 0 and land.height[k] < land.pool[k] - 0.05:
					for d in [1, -1, land.W, -land.W]:
						if land.pool[k + d] <= land.DRY and land.rim[k + d] > 0 and land.height[k + d] < land.pool[k] - 0.05:
							out += 1
							break
		return out
	# a river, from a hill, under the track twice and off the edge
	for n in 5:
		land.sculpt(Vector2(-60, -25), 22.0, "raise", 1.6, 0.0)
	land.push()
	var flat: int = hash(land.base)
	var cover: int = grass.call()
	var things: int = m.scenery.items.size()
	var ends := [Vector2(-62, -27), Vector2(-35, -15), Vector2(-20, 10), Vector2(20, 5), Vector2(60, 15), Vector2(90, 5), Vector2(135, 10)]
	ok(sweep.call("river", ends, 8.0) == "", "a river can be swept across the land (%s)" % m.note.text)
	var way: PackedVector2Array = b.Brushes._smooth(PackedVector2Array(ends), 8.0)
	var last := INF
	var up := 0.0
	var dry := 0
	for p in way:
		if land.on_board(p, 1.5) and p.distance_to(way[0]) > 6.0:
			up = maxf(up, land.water_at(p) - last)
			last = land.water_at(p)
			dry += 0 if land.base[land.point(p)] < last - 0.2 else 1
	ok(up < 0.02, "it runs downhill all the way (%.3f cm up at most)" % up)
	ok(dry == 0, "with water in it from end to end")
	ok(spill.call() == 0, "and banks to hold it (%d places where it would run out)" % spill.call())
	ok(land.water_at(way[4]) - last > 2.0, "down from the hill (%.1f cm)" % (land.water_at(way[4]) - last))
	var spanned := 0
	var sunk := 0
	for e in m.plan.alive():
		var edge: Dictionary = m.plan.edges[e]
		for i in edge.pts.size():
			if land.is_wet(edge.pts[i]) and land.base[land.point(edge.pts[i])] < land.water_at(edge.pts[i]) - 0.1:
				if edge.span.is_empty() or edge.span[i] != 1:
					sunk += 1
				else:
					spanned += 1
	ok(spanned > 10 and sunk == 0, "the track is carried over it (%d points, %d left in the water)" % [spanned, sunk])
	ok(m.plan.alive().all(func(e): return absf(m.plan.up(e, 10.0)) < 0.001), "and is as level as it was")
	# kept, and read back
	var pool: int = hash(land.pool)
	var kept: Dictionary = bytes_to_var(var_to_bytes(m.to_dict()))
	m.start_again("bare")
	ok(not land.painted and m.boards.streams.is_empty(), "a fresh start has no river")
	m.from_dict(kept)
	ok(land.painted and hash(land.pool) == pool and not m.boards.streams.is_empty(), "the river is saved")
	# undone
	m.start_again("bare")
	for n in 5:
		land.sculpt(Vector2(-60, -25), 22.0, "raise", 1.6, 0.0)
	land.push()
	sweep.call("river", ends, 8.0)
	b.undo()
	ok(hash(land.base) == flat and grass.call() == cover and m.scenery.items.size() == things and not land.painted and m.boards.streams.is_empty(), "undo takes it away again and leaves no trace")
	ok(m.plan.alive().all(func(e): return not 1 in m.plan.edges[e].span), "and the bridges with it")
	# into a lake, drawn the wrong way round
	ok(sweep.call("lake", [Vector2(-10, 0), Vector2(20, 0)], 14.0) == "" and land.is_wet(Vector2(5, 0)), "a lake can be swept out")
	ok(sweep.call("river", [Vector2(20, 0), Vector2(-15, -8), Vector2(-35, -18), Vector2(-60, -25)], 7.0) == "", "and a river drawn up from it (%s)" % m.note.text)
	ok(land.water_at(Vector2(-58, -24)) > land.water_at(Vector2(5, 0)) + 2.0 and absf(land.water_at(Vector2(5, 0)) - land.WATER) < 0.3, "runs down into it")
	# new track over a river has a bridge, and dry land again has not
	sweep.call("river", [Vector2(0, 8), Vector2(0, 30), Vector2(10, 52)], 7.0)
	b.pick("track")
	b.start = b._snap(Vector2(-35, 22))
	b.under = Vector2(40, 24)
	var found: Dictionary = b._propose()
	ok(found.why == "" and 1 in found.span, "level track laid over a river gets a bridge (%s)" % found.why)
	b._stop_track()
	b.pick("land")
	ok(sweep.call("dry", [Vector2(-10, 0), Vector2(20, 0)], 20.0) == "" and not land.is_wet(Vector2(5, 0)), "water can be filled in again")
	ok(sweep.call("dry", [Vector2(60, -20), Vector2(70, -20)], 6.0) != "", "where there is some")
	# a lake on a hill lies in the hill
	for n in 6:
		land.sculpt(Vector2(65, -20), 30.0, "raise", 1.6, 0.0)
	sweep.call("lake", [Vector2(63, -20), Vector2(67, -20)], 8.0)
	var y: float = land.water_at(Vector2(65, -20))
	ok(y > 2.0 and land.is_wet(Vector2(65, -20)) and spill.call() == 0, "a lake on a hill stays there (%.1f cm up, %d places where it would run out)" % [y, spill.call()])
	# woods
	var before: int = m.scenery.items.size()
	sweep.call("woods", [Vector2(-60, 20), Vector2(-20, 40), Vector2(50, 46)], 17.0)
	var near := 0
	var planted: Array = b.undos.back().ids.map(func(i): return m.scenery.items[i])
	for i in planted:
		var p := Vector2(i.x, i.z)
		near += 1 if land.is_wet(p) or not m.plan.nearest(p, 2.8).is_empty() or not land.on_board(p) else 0
	ok(planted.size() > 60 and near == 0, "woods grow where they are swept, clear of track and water (%d trees and bushes)" % planted.size())
	sweep.call("clear", [Vector2(-60, 20), Vector2(-20, 40), Vector2(50, 46)], 20.0)
	ok(m.scenery.items.size() <= before, "and can be cleared")
	b.undo()
	b.undo()
	ok(m.scenery.items.size() == before, "both can be undone")
	# ground
	for n in 12:
		land.paint(Vector2(-90, 0), 8.0, "sand")
	var k: int = land.point(Vector2(-90, 0)) * 4
	ok(land.kind[k + 3] > 240 and land.mask[k] < 10, "sand is laid with a brush")
	for n in 12:
		land.paint(Vector2(-90, 0), 8.0, "grass")
	ok(land.kind[k + 3] < 10 and land.mask[k] > 240, "and grows over")
	# the buttons
	for name in b.LAND:
		b.group = name
		b.brush = b.LAND[name][0][0]
		b.pick("land")
		for row in b.LAND[name]:
			b._choose_brush(row[0])
			ok(b.brush_plates[row[0]].text.begins_with("›") and b.hint.text != "", "%s can be chosen" % row[1])
	b.group = "Shape"
	# places that come ready made are left alone, and the sea at the edge of one is joined
	m.start_again("harbour")
	b.pick("land")
	var theirs := []
	for o in land.boards:
		if b.Outline.made(m, o):
			theirs.append(o)
	var ground := func() -> int:
		var all := []
		for o in theirs:
			var c: Vector2i = (o - land.low) * Vector2i(land.ACROSS, land.DEEP)
			for j in range(1, land.DEEP, 7):
				all.append(land.base.slice((c.y + j) * land.W + c.x + 1, (c.y + j) * land.W + c.x + land.ACROSS))
		return hash(all)
	var as_built: int = ground.call()
	ok(theirs.size() > 5 and sweep.call("lake", [land.rect(theirs[0]).get_center(), land.rect(theirs[0]).get_center() + Vector2(9, 0)], 12.0).contains("ready made"), "ready-made places keep their own ground")
	sweep.call("add", [Vector2(-115, 130), Vector2(-160, 125), Vector2(-175, 90)], 24.0)
	sweep.call("sea", [Vector2(-130, 130), Vector2(-165, 125)], 17.0)
	ok(ground.call() == as_built, "even where a bay is joined on to one")
	var bay := Vector2(-150, 127)
	m.tide.hurrying = false
	m.tide.phase = 0.5
	m.tide.run(0.01)
	var high: float = land.sea_at(bay)
	m.tide.phase = 0.0
	m.tide.run(0.01)
	ok(land.is_wet(bay) and high - land.sea_at(bay) > 2.0 and absf(land.sea_at(bay) - land.sea(Vector2i(0, 1))) < 0.01, "and its tide comes and goes with the sea's (%.1f cm)" % (high - land.sea_at(bay)))
	ok(land.at(bay.x, bay.y) < land.sea_at(bay), "but never leaves it dry")
	b.set_open(false)


## More tables: land that joins up, track across the seam, saving, and taking one away again.
func _more_tables(m) -> void:
	var land = m.land
	var b = m.builder
	var spots := [Vector2(-60, 20), Vector2(100, -40), Vector2(0, 0), Vector2(-101, 50)]
	var was := spots.map(func(p): return land.at(p.x, p.y))
	var things: int = m.scenery.items.size()
	ok(land.boards.size() == 1 and not land.on_board(Vector2(150, 0)) and land.free_places().size() == 4, "there is room for a table on every side")
	var t0 := Time.get_ticks_msec()
	m.add_table(Vector2i(1, 0), "hills")
	var took := Time.get_ticks_msec() - t0
	m.add_table(Vector2i(0, 1), "lake")
	m.add_table(Vector2i(-1, 0), "fields")      # this one shifts the whole grid
	var now := spots.map(func(p): return land.at(p.x, p.y))
	ok(range(4).all(func(i): return absf(now[i] - was[i]) < 0.001), "the first table is just as it was (a table takes %d ms)" % took)
	var step := 0.0
	for z in range(-58, 62, 3):
		for x in [land.rect(Vector2i(1, 0)).position.x, land.rect(Vector2i.ZERO).position.x]:
			step = maxf(step, absf(land.at(x - 0.4, z) - land.at(x + 0.4, z)))
	ok(step < 1.6, "the land meets without a step (%.2f cm)" % step)
	var high := 0.0
	var deep := 0.0
	for x in range(-110, 110, 4):
		for z in range(-55, 55, 4):
			high = maxf(high, land.at(x + 244, z))
			deep = minf(deep, land.at(x, z + 127))
	ok(high > 6.0 and deep < -1.5, "hills are hilly and the lake is wet (%.1f, %.1f cm)" % [high, deep])
	ok(m.scenery.items.size() > things + 40, "with some trees to start with")
	# from the end of a new piece of track, straight over the seam
	var ghost: Array = [Vector2(70, 20), Vector2(170, 20)]
	b._stop_track()
	var pts := TrackPlan.even(PackedVector2Array(ghost))
	var fault: String = b._fault(pts, {"at": ghost[0]}, {"at": ghost[1]})
	ok(not "edge" in fault, "track may cross from one table to the next (%s)" % fault)
	var e: int = m.plan.add_edge(pts, true)
	m.plan.refresh()
	b._press_land()
	lay(m, [])
	var t = Train.new(m.plan, [passenger[0]], e, 1, 20.0)
	m.railway.trains.append(t)
	passenger[0].regulator = 0.4
	run(m, 7.0)
	ok(t.behind(0.0).x > 125.0 and not m.railway.is_wrecked() and absf(land.at(150, 20)) < 0.2, "and a train runs over it (to %d cm)" % t.behind(0.0).x)
	ok("track" in m.why_keep_table(Vector2i(1, 0)) and m.why_keep_table(Vector2i(0, 1)) == "", "a table with track on it cannot be taken away")
	# solid ground in the right place
	await m.get_tree().physics_frame
	await m.get_tree().physics_frame
	var space: PhysicsDirectSpaceState3D = m.get_world_3d().direct_space_state
	var off := 0.0
	for p in [Vector2(-200, 10), Vector2(200, -30), Vector2(-60, 20), Vector2(30, 150)]:
		var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(Vector3(p.x, 60, p.y), Vector3(p.x, -60, p.y)))
		off = maxf(off, absf(hit.position.y - land.at(p.x, p.y)) if hit and hit.position.y > -20.0 else 9.0)
	ok(off < 0.6, "wreckage has solid ground to land on everywhere (%.2f cm)" % off)
	lay(m, [[passenger, 0, 1, 90.0], [goods, 3, 1, 70.0]])
	var kept: Dictionary = bytes_to_var(var_to_bytes(m.to_dict()))
	m.from_dict(kept)
	passenger = m.railway.trains[0].cars.duplicate()
	goods = m.railway.trains[1].cars.duplicate()
	ok(land.boards.size() == 4 and absf(land.at(-60, 20) - was[0]) < 0.001 and m.boards.lawns.size() == 4, "all of it is saved")
	m.plan.remove(e)
	m.plan.refresh()
	for x in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1)]:
		m.take_table(x)
	ok(land.boards.size() == 1 and absf(land.at(100, -40) - was[1]) < 0.001 and not land.on_board(Vector2(150, 0)), "and tables come away again")
	m.start_again("elderwick")
	passenger = m.railway.trains[0].cars.duplicate()
	goods = m.railway.trains[1].cars.duplicate()


## The seasons come round, the sky changes, and both are remembered.
func _year(m) -> void:
	var w = m.weather
	ok(w.snow == 0.0 and w.fall == 0.0 and w.season_text() == "Summer", "an ordinary summer day to begin with")
	w.season = 3
	w.sky = 2
	w.settle()
	ok(w.snow == 1.0 and w.bare == 1.0 and w.sky_text() == "Snow" and w.Vehicle.rail_grip <= 1.0, "winter brings snow and bare trees")
	w.run(DT)
	ok(w.Vehicle.rail_grip < 0.9 and w.drops.visible, "snow falls, and the rails are slippery")
	lay(m, [[passenger, 0, 1, 90.0], [goods, 3, 1, 70.0]])
	passenger[0].spun = 0.0
	passenger[0].regulator = 0.68
	run(m, 2.0)
	var slid: float = passenger[0].spun
	w.season = 1
	w.sky = 0
	w.settle()
	w.run(DT)
	lay(m, [[passenger, 0, 1, 90.0], [goods, 3, 1, 70.0]])
	passenger[0].spun = 0.0
	passenger[0].regulator = 0.64
	run(m, 2.0)
	ok(slid > 1.0 and passenger[0].spun == 0.0, "so the same start that grips in summer slips in winter (%.1f cm)" % slid)
	w.turning = true
	w.season = 2
	w.age = w.SEASON - 0.01
	for i in 4:
		w.run(DT)
	ok(w.season == 3 and w.snow < 0.1, "one season turns into the next, and gently")
	var kept: Dictionary = bytes_to_var(var_to_bytes(w.to_dict()))
	w.turning = false
	w.season = 0
	w.from_dict(kept)
	ok(w.turning and w.season == 3, "the time of year is saved")
	w.turning = false
	w.season = 1
	w.sky = 0
	w.settle()
	w.run(DT)


## The tunnel's darkness and echo follow the track, not just a rough box.
func _tunnel(m) -> void:
	var from: float = m.layout.tunnel[0]
	var to: float = m.layout.tunnel[1]
	var worst := 0.0
	for i in 200:
		var d := lerpf(from - 20.0, to + 15.0, i / 199.0)
		var p: Vector2 = m.plan.at(4, d)
		var want := minf(d - from, to - d)
		if want > 0.0:
			worst = maxf(worst, absf(m.depth(Vector3(p.x, 1, p.y)) - want))
			worst = maxf(worst, p.distance_to(m.in_tunnel((d - from) / (to - from))))
		elif m.depth(Vector3(p.x, 1, p.y)) > 0.2:
			worst = 99.0
	ok(worst < 0.3, "tunnel depth follows the line (within %.2f cm)" % worst)
	lay(m, [[passenger, 4, 1, 145.0], [goods, 3, 1, 70.0]])
	passenger[0].regulator = 0.5
	m.fug = 0.0
	for i in 90:
		m._process(DT)
	ok(m.gloom > 0.5 and m.fug > 0.05 and m.plume.puffs.size() > 0 and m.plume.puffs.all(func(p): return p[0].distance_to(passenger[0].body.global_position) > 12.0), "the cab darkens and smoke gathers under the hill")
	ok(passenger[0].headlamp.visible and not goods[0].headlamp.visible, "its headlamp lights in the tunnel, and only there by day")
	lay(m, [[passenger, 4, 1, 300.0], [goods, 3, 1, 70.0]])
	for i in 60 * 40:
		m._tunnel_smoke(DT)
	ok(m.fug < 0.03, "and clears once the train has gone")


func _crashes(m) -> void:
	var r = m.railway
	seed(5)
	lay(m, [[passenger, 4, 1, 120.0], [goods, 4, -1, m.plan.edges[4].len + m.plan.edges[5].len - 145.0]])
	r.trains[0].speed = 18.0
	r.trains[1].speed = 16.0
	await watch(m, 7.0)
	var down: Array = r.vehicles.filter(func(v): return v.wrecked)
	ok(down.size() >= 3, "a head-on crash derails them (%d vehicles)" % down.size())
	ok(down.all(func(v): return v.body.global_position.is_finite() and v.body.global_position.y > -1.5 and v.body.global_position.y < 9.0), "wreckage comes to rest on the layout, not through it")
	ok(down.all(func(v): return v.body.linear_velocity.length() < 2.0), "and settles")
	var tilt: float = down.map(func(v): return rad_to_deg(v.body.global_basis.y.angle_to(Vector3.UP))).max()
	print("      worst tilt %.0f degrees, couplings left %d" % [tilt, r.links.size()])
	r.rerail()
	await watch(m, 4.0)
	ok(r.trains.size() == 2 and not r.is_wrecked() and r.trains.all(func(t): return t.cars.size() in [3, 4] and not t.held), "re-railing rebuilds both trains")
	ok(gap(r.trains[0], r.trains[1]) > 4.0 and r.vehicles.all(func(v): return v.body.freeze and v.body.global_position.y < 1.0), "clear of each other and down on the rails")

	lay(m, [[passenger, 4, 1, 60.0], [goods, 3, 1, 70.0]])
	passenger[0].regulator = 1.0
	r.trains[0].speed = 21.0
	await watch(m, 6.0)
	ok(passenger[0].wrecked, "full regulator into the curve puts the engine off")
	var z: float = passenger[0].body.global_position.length()
	r.rerail()
	await watch(m, 4.0)
	ok(not r.is_wrecked() and z > 0.0, "and it goes back on")

	lay(m, [[passenger, 4, 1, 200.0], [goods, 3, 1, 50.0]])
	r.trains[1].speed = 4.0
	run(m, 3.0)
	ok(not r.is_wrecked(), "the buffer stops hold a slow train")
	lay(m, [[passenger, 4, 1, 200.0], [goods, 3, 1, 50.0]])
	r.trains[1].speed = 14.0
	await watch(m, 4.0)
	ok(goods[0].wrecked and not m.works.stops[Vector2i(3, 1)][0].freeze, "a fast one goes through them")
	r.rerail()
	await watch(m, 4.0)
	r.derailing = false
	lay(m, [[passenger, 4, 1, 120.0], [goods, 4, -1, m.plan.edges[4].len + m.plan.edges[5].len - 145.0]])
	r.trains[0].speed = 18.0
	r.trains[1].speed = 16.0
	run(m, 4.0)
	ok(not r.is_wrecked(), "with crashes off, nothing derails")
	r.derailing = true


## Lay, join, undo and lift track; shape land; place things; save and restore.
func _building(m) -> void:
	var b = m.builder
	var plan = m.plan
	lay(m, [[passenger, 4, 1, 120.0], [goods, 3, 1, 70.0]])
	var stood: Vector2 = r_pos(m, 0)
	var edges: int = plan.alive().size()
	b.start = b._snap(Vector2(-10, 46))          # out of the platform line
	b.under = Vector2(30, 34)
	var p: Dictionary = b._propose()
	ok(p.why != "", "track through the station is refused (%s)" % p.why)
	# a spur off the back straight towards the pond
	b.start = b._snap(Vector2(-10, -46))
	ok(b.start.has("edge"), "the pointer finds the main line")
	b._stop_track()
	b.start = b._snap(Vector2(-64, -40.8))
	ok(b.start.has("end"), "and the end of the siding")
	var x := TrackPlan.curve(Vector2(0, 0), Vector2.RIGHT, Vector2(60, 25), Vector2.RIGHT)
	ok(x[0].distance_to(Vector2.ZERO) < 0.01 and x[-1].distance_to(Vector2(60, 25)) < 0.01 and TrackPlan.tightest(TrackPlan.even(x)) > 30.0, "an S-curve joins two straights smoothly")
	b.start = {}
	b.under = Vector2(-12, 14)
	b._click_track()
	b.under = Vector2(18, 16)
	b._show_track()
	b._click_track()
	ok(plan.alive().size() == edges + 1 and b.start.has("end"), "track is laid on open ground, ready to go on")
	var laid: int = plan.edges.size() - 1
	ok(absf(m.land.at(3.0, 15.0)) < 0.05, "and the land is pressed flat for it")
	b._stop_track()
	b.undo()
	ok(plan.alive().size() == edges and not plan.edges[laid], "undo lifts it")
	# a siding off the platform line's loop, which has a train standing on the next edge
	var hit: Array = plan.nearest(Vector2(-90, 7), 60.0)
	b.start = b._snap(plan.at(5, 150.0))
	var h: Vector2 = plan.heading(5, 150.0)
	var target: Vector2 = plan.at(5, 150.0) + h * 40.0 + h.orthogonal() * -26.0
	if target.length() > plan.at(5, 150.0).length():
		target = plan.at(5, 150.0) + h * 40.0 + h.orthogonal() * 26.0
	b.under = target
	p = b._propose()
	print("      branch: ", p.why, " radius ", TrackPlan.tightest(p.pts) if p.pts.size() > 9 else 0.0)
	var n: int = plan.points.size()
	var far: Vector2i = b.lay(p.pts, b.start, p.b)
	ok(plan.points.size() == n + (1 if plan.links[far].is_empty() else 2) and plan.links[Vector2i(far.x, 0)].size() == 1, "a branch cuts in and makes a set of points")
	ok(r_pos(m, 0).distance_to(stood) < 0.01, "trains stay where they are")
	for f in plan.links:
		for to in plan.links[f]:
			if plan.end_pos(f).distance_to(plan.end_pos(to)) > 0.05 or not f in plan.links[to]:
				ok(false, "joint %s to %s" % [f, to])
	# run a train over it both ways
	var stem: Vector2i = plan.links[Vector2i(far.x, 0)][0]
	plan.points[stem] = plan.links[stem].find(Vector2i(far.x, 0))
	var t = Train.new(plan, [goods[1]], far.x, 1, plan.edges[far.x].len - 1.0)
	m.railway.trains[1].cars.erase(goods[1])
	m.railway.trains[1]._measure()
	ok(t.settle(), "wagons can stand on the branch")
	b.undo()
	ok(plan.points.size() == n, "and undo removes the points")
	lay(m, [[passenger, 4, 1, 120.0], [goods, 3, 1, 70.0]])
	ok(b.why_keep(0) == "" and b.why_keep(3) != "" and b.why_keep(4) != "", "track under a train, or in the tunnel, cannot be lifted")
	b.under = Vector2(30, 46)
	b._remove()
	ok(not plan.edges[0], "empty track can")
	b.undo()
	ok(plan.edges[0] and plan.onward(Vector2i(0, 1)).x == 4 and plan.links[Vector2i(4, 0)].size() == 2, "and goes back joined up")

	var y: float = m.land.at(-75, 12)
	b.pick("land")
	b.brush = "raise"
	b.under = Vector2(-75, 12)
	b._press()
	for i in 60:
		b._shape(DT)
	b._release()
	ok(m.land.at(-75, 12) > y + 5.0, "the land rises under the brush")
	b.undo()
	ok(absf(m.land.at(-75, 12) - y) < 0.01, "and undo puts it back")
	var count: int = m.scenery.items.size()
	b.kind = "house_brick"
	b.turn = 0.4
	b.under = Vector2(-60, 12)
	b.last = Vector2.INF
	b._place()
	ok(m.scenery.items.size() >= count - 12, "a house is built")
	b.undo()
	ok(m.scenery.items.size() == count, "and taken back")
	b.kind = "halt"
	b.under = plan.at(5, 60.0) + Vector2(0, -3)
	var s: Array = b._spot()
	ok(s.size() == 4 and s[2] == 0.0 and absf(plan.nearest(s[0], 5.0)[0] - 1.9) < 0.05, "a halt lines up beside the track")
	b.pick("track")

	goods[1].load = {"cargo": "coal"}
	var kept: Dictionary = bytes_to_var(var_to_bytes(m.to_dict()))
	var where: Array = m.railway.trains.map(func(q): return q.behind(0.0))
	m.from_dict(kept)
	ok(m.railway.trains.size() == 2 and range(2).all(func(i): return m.railway.trains[i].behind(0.0).distance_to(where[i]) < 0.01), "saving and loading puts every train back")
	ok(m.scenery.items.size() == count and m.plan.alive().size() == edges + 2, "and the layout with it")
	for w in ["bare", "elderwick"]:
		m.start_again(w)
		var shown: Texture2D = m.land.material.get_shader_parameter("land_h")
		ok(shown == m.land.height_tex, "the ground drawn is the ground there is (%s)" % w)
	m.from_dict(kept)
	passenger = m.railway.trains[0].cars.duplicate()
	goods = m.railway.trains[1].cars.duplicate()
	ok(goods[1].load.get("cargo", "") == "coal" and goods[0].number == 56, "and what the wagons carry")


func r_pos(m, i: int) -> Vector2:
	return m.railway.trains[i].behind(0.0)


## From the main line on to the bridge with nothing but the regulator, the brake and the points.
func _drive_on(m, id: int, road: int) -> void:
	var plan = m.plan
	var tip := Vector2i(-1, -1)
	for p in plan.points:
		for o in plan.links[p]:
			if o.x == road:
				tip = p
	ok(tip.x >= 0, "points lead to the turntable")
	lay(m, [[goods, 3, 1, 70.0]])
	# on the platform line, running west towards the points
	var t = Train.new(plan, [passenger[0]], 0, -1, 30.0)
	m.railway.trains.append(t)
	if plan.onward(tip).x != road:
		m.throw_points(tip)
	var c: Vector2 = m.tables.centre(id)
	passenger[0].crew = false
	passenger[0].reverser = 1.0
	passenger[0].brake = 0.0
	for i in 60 * 60:
		var left: float = t.behind(6.2).distance_to(c)
		# as a person would: roll up slowly, and brake when the engine is about in the middle
		passenger[0].regulator = 0.3 if t.speed < 6.0 and left > 12.0 or t.speed < 2.0 else 0.0
		if left < 1.5:
			passenger[0].regulator = 0.0
			passenger[0].brake = 1.0
		m.railway.step(DT)
		if left < 1.5 and t.speed == 0.0:
			break
	ok(m.tables.why_not(id) == "" and not m.tables.is_free(id) and not m.railway.is_wrecked(), "an engine drives off the main line and stops on the bridge, clear at both ends")
	passenger[0].brake = 0.0


## Wheels lose their grip under too much steam, and find it when the regulator is eased.
func _slipping(m) -> void:
	lay(m, [[passenger, 0, 1, 90.0], [goods, 3, 1, 70.0]])
	var e = passenger[0]
	e.regulator = 0.5
	run(m, 3.0)
	var fair: float = e.speed
	ok(e.slip == 0.0 and fair > 2.0, "half regulator pulls away cleanly")
	lay(m, [[passenger, 0, 1, 90.0], [goods, 3, 1, 70.0]])
	e.spun = 0.0
	e.regulator = 1.0
	run(m, 3.0)
	ok(e.slip > 8.0 and e.spun > 10.0 and e.speed < fair, "full regulator from rest spins the wheels and gets away slower")
	e.regulator = 0.3
	run(m, 1.5)
	ok(e.slip == 0.0, "easing it brings the grip back")


## An engine goes on the turntable, round, and back out facing the other way.
func _turning(m) -> void:
	var tt = m.tables
	var id: int = tt.ids()[0]
	var plan = m.plan
	var ends: Array = tt.approaches(id)
	ok(ends.size() == 1 and plan.links[ends[0]].size() == 1, "the turntable is joined to its track")
	ok(not m.works.stops.has(ends[0]) and m.land.at(tt.centre(id).x + 4.0, tt.centre(id).y + 5.0) < -1.0, "its pit is dug and no buffer stop bars the way")
	var road: int = ends[0].x
	var dir := 1 if ends[0].y == 1 else -1
	var l: float = plan.edges[road].len
	_drive_on(m, id, road)
	lay(m, [[goods, 3, 1, 70.0]])
	var t = Train.new(plan, [passenger[0]], road, dir, l - 1.0)
	m.railway.trains.append(t)
	var e: int = tt.bridge(id)
	t.speed = 4.0
	run(m, 1.2)
	ok(not tt.turn(id), "it will not turn while an engine is moving on to it")
	t.speed = 0.0
	while t.segs.size() > 1 or t.segs[0][0] != e:
		t.advance(0.2)
	t.advance(2.0)
	var was: Vector2 = t.heading(6.0)
	ok(tt.turn(id), "with the engine standing on it, it turns")
	ok(plan.onward(ends[0]).x < 0, "and the track is cut off meanwhile")
	var far := 0.0
	for i in 60 * 20:
		tt.run(DT)
		m.railway.step(DT)
		far = maxf(far, t.behind(6.0).distance_to(tt.centre(id)))
	ok(tt.moving.is_empty() and t.heading(6.0).dot(was) < -0.999 and far < 9.9, "half way round, carrying the engine with it")
	ok(plan.links[ends[0]].size() == 1, "and lines up with the track again")
	passenger[0].reverser = 1.0
	passenger[0].regulator = 0.25
	run(m, 7.0)
	ok(t.segs.all(func(s): return s[0] != e) and not m.railway.is_wrecked(), "the engine drives off forwards, turned round")
	var kept: Dictionary = bytes_to_var(var_to_bytes(m.to_dict()))
	m.from_dict(kept)
	ok(m.tables.ids() == [id] and m.plan.links[ends[0]].size() == 1 and m.land.at(-97, 55) < -1.0, "it is saved with the layout")
	passenger = [m.railway.trains[1].cars[0]] + passenger.slice(1)
	m.start_again("elderwick")
	passenger = m.railway.trains[0].cars.duplicate()
	goods = m.railway.trains[1].cars.duplicate()
	var b = m.builder
	var n: int = m.plan.alive().size()
	b.kind = "turntable"
	b.turn = PI / 6.0
	b.under = Vector2(8, 4)
	b.last = Vector2.INF
	b._place()
	ok(m.tables.ids().size() == 2 and m.plan.alive().size() == n + 1, "another can be built")
	var made: int = m.tables.ids()[1]
	var deck: Node3D = m.scenery.nodes[made].find_child("Bridge*", true, false)
	ok(absf(angle_difference(deck.global_rotation.y, PI / 6.0)) < 0.001 and absf(angle_difference(m.tables.angle(made), -PI / 6.0)) < 0.001, "turned the way it was shown before it was put down")
	var snap: Dictionary = b._snap(Vector2(20, 5))
	ok(snap.has("table") and absf(snap.at.distance_to(Vector2(8, 4)) - 9.9) < 0.01, "track finds its edge")
	b.undo()
	ok(m.tables.ids().size() == 1 and m.plan.alive().size() == n and m.land.at(8, 4) > -0.9, "and undone, pit and all")


## Leaving too soon must not put people down in the middle of nowhere.
func _missed(m, ids: Dictionary) -> void:
	var j = m.jobs
	var f = m.people
	f.reset()
	m.guards.reset()
	j.waiting = {}
	j.carried = 0
	passenger[1].riders = {ids.station: 6}
	passenger[2].riders = {}
	for i in 60 * 3:
		j.run(DT)
		f.run(DT)
	var on_foot: int = f.folk.filter(func(p): return p.state == "going" and p.aboard).size()
	var left: int = f.folk.filter(func(p): return p.state == "seated").size()
	var t = m.railway.trains[0]
	t.advance(90.0)
	t.speed = 6.0
	f.run(DT)
	t.speed = 0.0
	m._pose_all()
	for i in 60 * 12:
		j.run(DT)
		f.run(DT)
	var stayed: int = f.folk.filter(func(p): return p.state == "seated").size()
	ok(on_foot > 0 and stayed == on_foot + left and j._count(passenger[1].riders) == stayed and j.carried == 6 - stayed, "people who miss their stop sit down again and stay on (%d on their feet, %d still aboard)" % [on_foot, stayed])
	t.advance(-90.0)
	m._pose_all()


## Passengers use the doors and each finds a seat of their own.
func _seats(m, ids: Dictionary) -> void:
	var j = m.jobs
	var f = m.people
	f.reset()
	m.guards.reset()
	passenger[1].riders = {}
	passenger[2].riders = {}
	j.waiting = {ids.station: {ids.halt: 5}}
	var opened := 0.0
	var through := true
	var slams := {}
	var was := {}
	for i in 60 * 25:
		j.run(DT)
		f.run(DT)
		for v in f.doors:
			for d in f.doors[v].values():
				opened = maxf(opened, d.open)
				if d.open == 0.0 and was.get(d.node, 0.0) > 0.0:
					slams[d.node] = slams.get(d.node, 0) + 1
				was[d.node] = d.open
		for p in f.folk:
			# anyone in the wall of the coach must be in an open doorway
			var at: Vector3 = p.v.body.to_local(p.node.global_position)
			if absf(at.z) > 1.35 and absf(at.z) < 1.6 and (absf(at.x - f.DOORS[p.door]) > 0.2 or f.hold(p.v, p.door, p.side) < 0.7):
				through = false
	var sat: Array = f.folk.filter(func(p): return p.state == "seated")
	var places := {}
	for p in sat:
		places[[p.v, p.seat]] = true
	ok(sat.size() == 5 and places.size() == 5, "five passengers board and each has a seat of their own")
	ok(opened == 1.0 and through, "and nobody goes in except by an open door")
	ok(f.doors.values().all(func(c): return c.values().all(func(d): return d.open == 0.0 and d.node != null)), "the doors are shut after them")
	ok(slams.values().all(func(n): return n == 1), "each only once")
	passenger[1].riders = {ids.station: 1, ids.halt: 2}
	passenger[2].riders = {}
	f.run(DT)
	ok(f.folk.size() == 3, "the people in the seats match the numbers after loading")
	for i in 60 * 20:
		j.run(DT)
		f.run(DT)
	ok(f.folk.size() == 2 and j._count(passenger[1].riders) == 2, "one gets off and the others stay put")


## The guard gets down, waits for everyone, whistles, and gets back in.
func _guard(m, ids: Dictionary) -> void:
	_seats(m, ids)
	_missed(m, ids)
	var j = m.jobs
	var g = m.guards
	g.reset()
	m.life.reset()
	passenger[1].riders = {ids.station: 2}
	passenger[2].riders = {}
	j.waiting = {ids.station: {ids.halt: 4}}
	var stood := false
	var good := true
	var on := 0
	for i in 60 * 30:
		g.run(DT)
		j.run(DT)
		m.people.run(DT)
		m.life.run(DT)
		var s: Dictionary = g.out.get(m.railway.trains[0], {})
		if s.get("phase", "") == "watch":
			stood = stood or s.node.visible
		if s.get("whistles", 0) == 1 and on == 0:
			on = i
			good = j.waiting.get(ids.station, {}).is_empty() and not passenger[1].riders.has(ids.station) and not m.people.crossing(m.railway.trains[0])
		if s.get("phase", "") == "aboard":
			break
	ok(stood, "the guard gets down at the station")
	ok(on > 0 and good, "and whistles only when everyone is off and on")
	ok(g.ready(m.railway.trains[0]) and g.out.values()[0].node == null, "then gets back aboard")
	j.waiting = {ids.station: {ids.halt: 1}}
	for i in 60 * 14:
		g.run(DT)
		j.run(DT)
		m.people.run(DT)
		m.life.run(DT)
	ok(j._count(j.waiting.get(ids.station, {})) == 0, "if the train stays he opens up again for latecomers")
	g.reset()
	j.waiting = {}


## A crew with wagons on does the jobs without being told.
func _carrying(m, ids: Dictionary) -> void:
	lay(m, [[passenger, 0, 1, 90.0], [goods, 3, 1, 70.0]])
	var j = m.jobs
	j.reset()
	m.crew.forget()
	m.guards.reset()
	j.next_call = 9999.0
	j.next_person = 9999.0
	j.calls = [{"id": 91, "cargo": "coal", "from": ids.colliery, "to": ids.merchant, "n": 2, "loaded": 0, "done": 0}]
	goods[0].crew = true
	var most := 0
	var took := 0
	var said := {}
	for i in 60 * 240:
		m.crew.run(DT)
		if i % 20 == 0:
			said[m.crew.orders(goods[0].train)] = true
		m.railway.step(DT)
		m._pose_all()
		j.run(DT)
		most = maxi(most, goods.filter(func(v): return not v.load.is_empty()).size())
		if j.calls.is_empty():
			took = i / 60
			break
	ok(took > 0 and most == 2 and j.delivered == 2 and not m.railway.is_wrecked(), "a goods crew fetches two wagons of coal together and delivers them (%d s)" % took)
	ok(["Fetching coal from the colliery", "Loading coal", "Taking coal to the coal merchant", "Unloading coal"].all(func(w): return said.has(w)), "and the order slip says so at each stage %s" % [said.keys()])
	goods[0].crew = false


## It makes no odds whether the van is pulled or pushed, or has coaches along with it.
func _pushing(m, ids: Dictionary) -> void:
	var j = m.jobs
	var van = goods[3]
	var good := []
	for row in [["pulled", [goods[0], van], goods[0]], ["pushed", [van, goods[0]], goods[0]], ["pushed with coaches", [van, passenger[1], passenger[2], passenger[0]], passenger[0]]]:
		lay(m, [[row[1], 5, 1, 90.0]])
		m.guards.reset()
		m.crew.forget()
		j.reset()
		j.next_call = 9999.0
		j.next_person = 9999.0
		j.calls = [{"id": 92, "cargo": "parcels", "from": ids.goods_shed, "to": ids.colliery, "n": 1, "loaded": 0, "done": 0}]
		row[2].crew = true
		for i in 60 * 200:
			m.crew.run(DT)
			m.railway.step(DT)
			m._pose_all()
			m.people.run(DT)
			m.guards.run(DT)
			j.run(DT)
			if j.calls.is_empty():
				good.append(row[0])
				break
		row[2].crew = false
	ok(good.size() == 3, "a van of parcels gets through whether it is %s" % ", ".join(good))
	# driven by hand and pushed right up to the buffers
	lay(m, [[[van, goods[0]], 3, 1, m.plan.edges[3].len - 0.5]])
	ok(j.dock(van, m.scenery.items[ids.goods_shed]), "and it can be loaded at the very end of the siding")


## A coal train, a van train and a passenger train all get their work done on the one line.
func _sharing(m) -> void:
	var j = m.jobs
	var small = m.make_vehicle("saddle", 7)
	var van = goods[3]
	lay(m, [[passenger, 0, 1, 90.0], [goods.slice(0, 3), 4, 1, 120.0], [[small, van], 5, 1, 60.0]])
	for e in [passenger[0], goods[0], small]:
		e.brake = 0.0
		e.reverser = 1.0
		e.crew = true
	m.guards.reset()
	m.people.reset()
	m.crew.forget()
	j.reset()
	var parcels := 0
	var coal := 0
	var had := {}
	var stood := 0.0
	var longest := 0.0
	var took := 0
	for i in 60 * 1200:             # it stops as soon as they have all done something
		m.crew.run(DT)
		m.railway.step(DT)
		m._pose_all()
		m.people.run(DT)
		m.guards.run(DT)
		j.run(DT)
		for v in goods.slice(1):
			var full: bool = not v.load.is_empty()
			if had.get(v, false) and not full:
				if v == van:
					parcels += 1
				else:
					coal += 1
			had[v] = full
		stood = stood + DT if m.railway.trains.all(func(t): return absf(t.speed) < 0.05) else 0.0
		longest = maxf(longest, stood)
		took = i / 60
		if i > 60 * 200 and parcels > 0 and coal > 0 and j.carried > 10:
			break
	ok(not m.railway.is_wrecked() and parcels > 0 and coal > 0 and j.carried > 10 and longest < 40.0, "three crews share the line: %d wagons of coal, %d of parcels and %d passengers, in %d s, never all at a stand for more than %d s" % [coal, parcels, j.carried, took, longest])


## Two crews left to themselves must never bring the railway to a stand.
func _meetings(m) -> void:
	var a = passenger[0]
	var b = goods[0]
	for row in [["meeting nose to nose on the single line, one backs away", 5, 60.0, 5, 180.0, true, 1],
			["meeting at the loop, they pass", 0, 100.0, 2, 15.0, true, 0],
			["a train standing at the platform is passed by the loop", 5, 60.0, 0, 80.0, false, 0]]:
		lay(m, [])
		m.jobs.reset()
		m.crew.forget()
		m.jobs.next_call = 9999.0            # no work, only running
		m.railway.trains.append(Train.new(m.plan, passenger, row[1], 1, row[2]))
		m.railway.trains.append(Train.new(m.plan, goods, row[3], -1 if row[3] == 2 else 1, row[4] + (55.0 if row[3] == 2 else 0.0)))
		for e in [a, b]:
			e.brake = 0.0
			e.regulator = 0.0
			e.reverser = 1.0
		b.reverser = -1.0 if row[3] == 5 else 1.0
		a.crew = true
		b.crew = row[5]
		var gone := {a: 0.0, b: 0.0}
		var stood := {a: 0.0, b: 0.0}
		var longest := 0.0
		for i in 60 * 120:
			m.crew.run(DT)
			m.railway.step(DT)
			m._pose_all()
			m.people.run(DT)
			m.guards.run(DT)
			m.jobs.run(DT)
			for e in gone:
				if e.crew:
					gone[e] += absf(e.speed) * DT
					stood[e] = stood[e] + DT if absf(e.speed) < 0.05 else 0.0
					longest = maxf(longest, stood[e])
		ok(not m.railway.is_wrecked() and m.railway.trains.size() == 2 and gone[a] > 200.0 and (gone[b] > 250.0 or not row[5]) and longest < 75.0, "%s (%d and %d cm, longest wait %d s)" % [row[0], gone[a], gone[b], longest])
	b.crew = false


## Passengers, goods, a crew that drives itself, and the shop.
func _working(m) -> void:
	var j = m.jobs
	lay(m, [[passenger, 0, 1, 90.0], [goods, 3, 1, 25.0]])
	j.reset()
	m.life.reset()
	var ids := {}
	for i in m.scenery.items.values():
		ids[i.kind] = i.id
	j.waiting = {ids.station: {ids.halt: 3}}
	passenger[1].riders = {ids.station: 2}
	j.next_person = 999.0
	j.next_call = 999.0
	for i in 60 * 6:
		j.run(DT)
		m.people.run(DT)
		m.life.run(DT)
	ok(passenger[1].riders == {ids.halt: 3} or j._count(passenger[1].riders) + j._count(passenger[2].riders) == 3, "passengers get off and others get on")
	ok(j.carried == 2, "and are counted as carried")
	_guard(m, ids)
	# coal from the pit to the merchant
	j.calls = [{"id": 77, "cargo": "coal", "from": ids.colliery, "to": ids.merchant, "n": 1, "loaded": 0, "done": 0}]
	var pit: Dictionary = m.scenery.items[ids.colliery]
	var d: float = m.plan.nearest(Vector2(pit.x, pit.z), 4.0)[2]
	lay(m, [[passenger, 0, 1, 90.0], [[goods[1]], 6, 1, d + 3.9], [[goods[0], goods[2], goods[3]], 3, 1, 30.0]])
	for i in 60 * 40:              # however long it takes them
		j.run(DT)
		if not goods[1].load.is_empty():
			break
	ok(goods[1].load.get("cargo", "") == "coal" and goods[1].body.find_children("Load*", "MeshInstance3D", true, false)[0].visible, "a wagon at the pit is filled with coal")
	j.look = -1.0
	j.run(DT)
	ok(range(j.list.get_child_count()).any(func(k): return "coal wagon" in j.list.get_child(k).text), "the board names the wagon a job needs")
	ok(j.porters.has(ids.merchant) and not j.porters.has(ids.colliery), "the man with the lamp moves to where the coal is going")
	var yard: Dictionary = m.scenery.items[ids.merchant]
	d = m.plan.nearest(Vector2(yard.x, yard.z), 4.0)[2]
	var kept: Dictionary = goods[1].load
	lay(m, [[passenger, 0, 1, 90.0], [[goods[1]], 3, 1, d + 3.9], [[goods[0], goods[2], goods[3]], 5, 1, 120.0]])
	goods[1].load = kept
	for i in 60 * 40:
		j.run(DT)
		if goods[1].load.is_empty():
			break
	ok(goods[1].load.is_empty() and j.calls.is_empty(), "and the job is done when it is emptied at the merchant's")
	for i in 60 * 40:
		j.next_call = minf(j.next_call, 1.0)
		j._new_call()
	ok(j.calls.size() == 3 and j.calls.all(func(c): return c.from != c.to), "new work keeps coming, three jobs at a time")

	lay(m, [[passenger, 0, 1, 60.0], [goods, 3, 1, 70.0]])
	for p in m.plan.points:
		m.plan.points[p] = maxi(0, m.plan.links[p].find(Vector2i(0, 0)))   # by way of the platform
	passenger[0].crew = true
	j.reset()
	m.crew.forget()
	var called := {}
	var blown := 0
	var early := false
	var top := 0.0
	for i in 60 * 170:
		m.crew.run(DT)
		m.railway.step(DT)
		m._pose_all()
		m.guards.run(DT)
		blown = maxi(blown, 0 if m.guards.out.is_empty() else m.guards.out.values()[0].whistles)
		if m.railway.trains[0].speed > 0.5 and not m.guards.out.is_empty():
			early = true
		j.run(DT)
		m.people.run(DT)
		m.life.run(DT)
		top = maxf(top, m.railway.trains[0].speed)
		var st: Dictionary = m.crew.state.get(passenger[0], {})
		if st.get("served", -1) >= 0:
			called[st.served] = true
	ok(called.size() == 2 and not m.railway.is_wrecked(), "a crew drives round and calls at both stations")
	ok(blown == 1 and not early, "and never leaves before the guard has whistled and is back aboard")
	ok(top < 13.0 and j.carried > 3, "at a sensible speed, carrying %d people" % j.carried)
	# and stops for a train in the way
	lay(m, [[passenger, 5, 1, 80.0], [goods, 5, 1, 200.0]])
	passenger[0].crew = true
	m.crew.forget()
	var least := INF
	for i in 60 * 45:
		m.crew.run(DT)
		m.railway.step(DT)
		m._pose_all()
		least = minf(least, gap(m.railway.trains[0], m.railway.trains[1]))
	ok(m.railway.trains.size() == 2 and least > 5.0, "it waits behind another train (%.1f cm)" % least)

	lay(m, [[passenger, 5, 1, 80.0], [goods, 3, 1, 70.0]])
	var n: int = m.railway.vehicles.size()
	ok(m.shop.bring("express") and m.railway.vehicles.size() == n + 2, "an express engine arrives with its tender")
	var x = m.engines[-1]
	ok(m._fixed(x.train, 0) and x.train.held, "coupled for good, and lowered into place")
	ok(m.engine() == x, "and it is the one you drive")
	await watch(m, 3.0)
	ok(not x.train.held and x.body.global_position.y < 1.0, "on to the rails")
	m.shop.chosen = x
	m.shop.paint("a3301f")
	m.shop.number(5)
	ok(x.colour == "a3301f" and x.train.cars[1].colour == "a3301f", "it can be repainted")
	m.shop.put_away()
	ok(m.railway.vehicles.size() == n and m.engines.size() == 2, "and put away")
	m.tidy.bring_back()
	ok(m.railway.vehicles.size() == n + 2 and m.engines[-1].colour == "a3301f" and m._fixed(m.engines[-1].train, 0), "and brought back as it was")
	await watch(m, 3.0)
	ok(m.tidy.put_away(m.engines[-1].train.cars[1], false) and m.railway.vehicles.size() == n, "putting away the tender takes its engine too")
	ok(m.tidy.put_away(goods[2], true) and m.railway.vehicles.size() == n - goods.size(), "a whole train goes at once")
	ok(not m.tidy.put_away(passenger[1], true) and not passenger.is_empty(), "but never the last engine")
	m.tidy.bring_back()
	ok(m.railway.vehicles.size() == n, "and the train comes back")
	goods = m.railway.trains[-1].cars.duplicate()
	await watch(m, 3.0)
	var things: int = m.scenery.items.size()
	var one: int = m.scenery.items.keys()[0]
	ok(m.tidy.take(one) and m.scenery.items.size() == things - 1, "scenery goes too")
	m.tidy.bring_back()
	ok(m.scenery.items.size() == things and m.tidy.visible == false, "and comes back")
	# point at a train, and a label says what it is about
	var seen = m.railway.trains[0].engines()[0] if not m.railway.trains[0].engines().is_empty() else m.engines[0]
	m._pose_all()
	var look: Vector3 = seen.body.global_position + Vector3.UP * 2.4
	m.cam.look_at_from_position(look + Vector3(1, 44, 5), look)
	await physics_frame
	await physics_frame
	m.cam.look_at_from_position(look + Vector3(1, 44, 5), look)
	var mid: Vector2 = m.cam.unproject_position(look)
	m._write_slip(1.0, mid)
	ok(m.slip.visible and m.slip.text.begins_with("No. %d " % seen.number), "a label comes up beside the pointer: %s" % m.slip.text)
	m._write_slip(1.0, Vector2(4, 4))
	ok(not m.slip.visible, "and goes when it moves off")
	ok(m.shop.bring("hall"), "the crimson express fits on the track")
	var hall = m.engine()
	ok(hall.kind == "hall" and hall.train.cars[1].kind == "hall_tender" and m._fixed(hall.train, 0), "with its own tender, and %d coaches" % (hall.train.cars.size() - 2))
	ok(hall.bogies.size() == 1 and hall.rods.size() == 6 and hall.wheels.size() == 5, "its bogie, wheels and rods are all there")
	for v in hall.train.cars.duplicate():
		v.lift = 1.0
		m.withdraw(v)
	# wagons chosen one after another go on behind the engine, and come off again
	m.shop.fresh = true
	ok(m.shop.bring("loco"), "an engine to make a train up with")
	var lead = m.engine()
	var alone: bool = lead.train.cars.size() == 1 or m._fixed(lead.train, 0)
	var first_len: int = lead.train.cars.size()
	for k in ["open_wagon", "van"]:
		m.shop.bring(k)
	ok(alone and lead.train.cars.size() == first_len + 2 and lead.train.cars[-1].kind == "van" and lead.train.cars[0] == lead, "each wagon goes on behind it, in the order they were chosen")
	await watch(m, 4.0)
	m.shop.take_off(lead.train.cars[-2])
	ok(lead.train.cars.size() == first_len + 1 and lead.train.cars[-1].kind == "van" and not lead.train.held, "and one can be taken out of the middle")
	for v in lead.train.cars.duplicate():
		v.lift = 1.0
		m.withdraw(v)
	for k in ["saddle", "tank_wagon", "brake_van"]:
		ok(m.shop.bring(k), "a %s fits on the track" % k)
	m.shop.panel.visible = false
	for v in m.railway.vehicles.duplicate():
		if not v in passenger and not v in goods:
			v.lift = 1.0
			m.withdraw(v)
	await process_frame


## Every button, card and tool answers with a sound that exists.
func _sounds(m) -> void:
	# lettering belongs on boards and plates, never in the air
	var afloat: Array = m.find_children("*", "Label3D", true, false).filter(func(l): return l.billboard != BaseMaterial3D.BILLBOARD_DISABLED or l.no_depth_test)
	ok(afloat.is_empty(), "no writing floats in the world")
	var skies: Array = [m.env.sky] + m.consoles.map(func(c): return c.env.sky)
	ok(skies[0] != skies[1] and skies[1] != skies[2] and skies[0] != skies[2], "the cab and the diagram have reflections of their own, or they flicker in the rain")
	var before: bool = m.rate.visible
	m.rate_button.pressed.emit()
	ok(not before and m.rate.visible and m.rate_button.text == "Shown" and m.to_dict().show_rate, "the frame rate can be shown, and is remembered")
	m.rate_button.pressed.emit()
	ok(not m.rate.visible, "and hidden again")
	m.choose(0)
	m._pose_all()
	for i in 3:
		await physics_frame
	var other = m.engines[1]
	m.cam.look_at_from_position(other.body.global_position + Vector3(2, 26, 9), other.body.global_position + Vector3.UP * 2.5)
	ok(m._engine_at(m.cam.unproject_position(other.body.global_position + Vector3.UP * 2.5)) == other, "an engine can be picked by clicking on it")
	var wagon = other.train.cars[-1].body
	m.cam.look_at_from_position(wagon.global_position + Vector3(2, 26, 9), wagon.global_position + Vector3.UP * 2.0)
	ok(m._engine_at(m.cam.unproject_position(wagon.global_position + Vector3.UP * 2.0)) == other, "or on anything in its train")
	m.choose(1)
	ok(m.engine() == other and m._engine_at(m.cam.unproject_position(wagon.global_position + Vector3.UP * 2.0)) == null, "and then it is the one being driven")
	m.choose(0)
	# the wheel over a panel belongs to the panel
	var zooms := []
	for shown in [false, true]:
		if shown != m.shop.panel.visible:
			m.toggle_shop()
		await process_frame
		await process_frame
		var at: Vector2 = m.get_viewport().get_visible_rect().size * Vector2(0.5, 0.45)
		var move := InputEventMouseMotion.new()
		move.position = at
		move.global_position = at
		root.push_input(move, true)
		await process_frame
		var was: float = m.distance
		for k in 2:
			for down in [true, false]:
				var turn := InputEventMouseButton.new()
				turn.button_index = MOUSE_BUTTON_WHEEL_DOWN if k else MOUSE_BUTTON_WHEEL_UP
				turn.pressed = down
				turn.position = at
				turn.global_position = at
				root.push_input(turn, true)
			if k == 0:
				zooms.append(absf(m.distance - was))
	if m.shop.panel.visible:
		m.toggle_shop()
	ok(zooms[0] > 0.5 and zooms[1] < 0.001, "the wheel zooms over the layout, but not over the train menu (%.1f, %.1f)" % zooms)
	var w = m.weather
	var took := []
	for left in [true, false]:
		w.season = 1
		w.sky = 0
		w.settle()
		w.turning = left
		w.season = 2
		var secs := 0.0
		while w.autumn < 1.0 and secs < 400.0:
			w._drift(0.5)
			secs += 0.5
		took.append(secs)
	w.turning = false
	w.season = 1
	w.settle()
	ok(took[0] > 60.0 and took[1] < 20.0, "left to themselves the seasons change slowly (%d s, and %d when picked)" % took)
	m.options.visible = false
	ok(m.view_button.is_visible_in_tree() and "Orbit" in m.view_button.text, "the camera button is always in view")
	var missing := []
	for id in m.sounds.TOUCH:
		var n: int = m.sounds.TOUCH[id][1]
		for k in maxi(n, 1):
			var name: String = "%s_%d" % [id, k] if n else id
			if not m.sounds.bank.has(name) or m.sounds.bank[name] == null:
				missing.append(name)
		m.sounds.touch(id)
	ok(missing.is_empty(), "every touch has its sound %s" % [missing])
	var silent: Array = m.ui.find_children("*", "Button", true, false).filter(func(b): return b.button_down.get_connections().is_empty())
	ok(silent.is_empty(), "no button is silent (%d of %d)" % [silent.size(), m.ui.find_children("*", "Button", true, false).size()])


## Work the levers on screen with a mouse.
func _controls(m) -> void:
	# every engine has its own cab
	var panel = m.consoles[1]
	var faces := {}
	var true_ := true
	for kind in ["loco", "saddle", "express", "hall", "allegheny"]:
		var e = m.make_vehicle(kind, 5)
		e.pressure = 200.0
		m.engines.append(e) if not e in m.engines else null
		m.current = m.engines.find(e)
		panel.shown.clear()
		for n in 200:
			panel._move_cab(DT)
		faces[panel.faces.steam.albedo_texture.resource_path] = true
		# at its working pressure the needle stands at the red line, whatever the scale
		var red: float = {"loco": 200.0 / 250.0, "saddle": 150.0 / 200.0, "express": 200.0 / 250.0, "hall": 200.0 / 250.0, "allegheny": 260.0 / 350.0}[kind]
		true_ = true_ and absf(-panel.parts.NeedleSteam.rotation.z / panel.DIAL_SWEEP + 0.5 - red) < 0.01
		m.discard(e)
	m.current = 0
	ok(faces.size() == 4 and true_, "each engine has its own cab, and its dials read true")
	m.toggle_options()
	ok(m.options.visible, "the options open")
	_settings(m)
	m.toggle_console(0)
	ok(not m.consoles[0].visible and m.consoles[1].visible, "the diagram can be put away and the cab kept")
	m.toggle_build()
	ok(not m.options.visible and not m.consoles[1].visible, "building closes the options")
	m.toggle_build()
	ok(not m.consoles[0].visible and m.consoles[1].visible, "and afterwards all is as it was")
	m.toggle_console(0)
	m.jobs.shut.pressed.emit()
	ok(not m.jobs.board.visible and m.ui.visible, "the jobs can be hidden with the X on the board")
	var kept: Dictionary = m.jobs.to_dict()
	m.jobs.reset()
	m.jobs.from_dict(kept)
	m._show_jobs()
	ok(not m.jobs.board.visible and not m.settings.p.jobs, "and stay hidden, whatever layout is out")
	m.toggle_jobs()
	m.hide_ui(true)
	ok(not m.ui.visible and m.back.visible, "everything can be hidden, with a way back")
	m.hide_ui(false)
	ok(m.ui.visible and not m.back.visible and m.jobs.board.visible, "and brought back")
	var cab = m.ui.get_children().filter(func(c): return "kind" in c and c.kind == "cab")[0]
	var frame = m.ui.get_children().filter(func(c): return "kind" in c and c.kind == "frame")[0]
	m.choose(0)
	var t = m.engine()
	t.regulator = 0.0
	t.brake = 0.0
	t.reverser = 1.0
	for i in 40:
		cab._process(0.05)
	for row in [["Regulator", 0.75], ["Brake", 0.8], ["Reverser", -0.6]]:
		var lever: Dictionary = cab.LEVERS[row[0]]
		var reach: float = lever.reach * 0.9
		var pivot: Vector3 = cab.parts[row[0]].global_position
		var from: float = cab._angle_of(row[0])
		var to := remap(row[1], lever.from, lever.to, lever.a0, lever.a1)
		_mouse(cab, pivot + Vector3(sin(from), cos(from), 0) * reach, "down")
		for i in 9:
			var a := lerpf(from, to, i / 8.0)
			_mouse(cab, pivot + Vector3(sin(a), cos(a), 0) * reach, "move")
		_mouse(cab, pivot + Vector3(sin(to), cos(to), 0) * reach, "up")
		ok(absf(cab._value(row[0]) - row[1]) < 0.06, "dragging the %s sets it (%.2f)" % [row[0].to_lower(), cab._value(row[0])])
	_mouse(cab, Vector3(-12.4, 2.6, 0.5), "down")
	var blowing: bool = m.whistling
	_mouse(cab, Vector3(-12.4, 2.6, 0.5), "up")
	m.whistling = true
	m._process(DT)
	lay(m, [[passenger, 4, 1, 90.0], [goods, 4, 1, 300.0]])
	m.plume.puffs.clear()
	for i in 6:
		m.plume.run(DT)
	var bell: Vector3 = m.engine().body.to_global(m.engine().spec.whistle)
	ok(m.plume.puffs.any(func(p): return p[0].distance_to(bell) < 2.0), "steam shows at the engine's whistles")
	m.whistling = false
	ok(blowing and not m.whistling, "the whistle blows while its chain is held")
	lay(m, [[passenger, 4, 1, 160.0], [goods, 4, 1, 300.0]])   # clear of the points
	var was: Array = m.plan.points.values()
	m.works.rebuild()
	ok(m.works.levers.size() == m.plan.points.size() and m.works.levers.size() > 3, "every set of points has a lever beside it (%d)" % m.works.levers.size())
	var good := true
	for end in m.works.levers:
		var lever: Node3D = m.works.levers[end].node
		var p := Vector2(lever.global_position.x, lever.global_position.z)
		if m.plan.nearest(p, 2.6).size():
			good = false
		var arrow: float = m.works.levers[end].arrow.global_rotation.y
		m.cam.look_at_from_position(lever.global_position + Vector3(6, 14, 12), lever.global_position)
		if m.works.points_at(m.cam, m.cam.unproject_position(lever.global_position + Vector3.UP * 1.6)) != end:
			good = false
		m.throw_points(end)
		m.works.run(1.0)
		if absf(angle_difference(arrow, m.works.levers[end].arrow.global_rotation.y)) < 1.0:
			good = false
	ok(good, "clear of the trains, easy to pick out, and its arrow swings over")
	ok(range(was.size()).all(func(i): return m.plan.points.values()[i] != was[i]), "each throws its own points (%s)" % m.note.text)


func _mouse(on, spot: Vector3, what: String) -> void:
	var e: InputEventMouse = InputEventMouseMotion.new() if what == "move" else InputEventMouseButton.new()
	e.position = on.global_position + on._on_screen(spot)
	e.global_position = e.position
	if what != "move":
		e.button_index = MOUSE_BUTTON_LEFT
		e.pressed = what == "down"
	root.push_input(e, true)


func _initialize() -> void:
	root.size = Vector2i(1600, 900)
	var m = load("res://main.tscn").instantiate()
	root.add_child(m)
	await process_frame
	m.set_process(false)
	var plan = m.plan
	var r = m.railway
	passenger = r.trains[0].cars.duplicate()
	goods = r.trains[1].cars.duplicate()
	for from in plan.links:
		for to in plan.links[from]:
			if plan.end_pos(from).distance_to(plan.end_pos(to)) > 0.02:
				ok(false, "edges %s and %s meet" % [from, to])
	ok(r.trains.size() == 2 and passenger.size() == 3, "two trains on the layout")

	var half := OS.get_cmdline_user_args()      # "-- first", "-- second" and so on, to run them side by side
	if half.is_empty() or half.has("first"):
		await _first(m)
		await _put_away_wrecks(m)
	if half.is_empty() or half.has("second"):
		await _second(m)
	if half.is_empty() or half.has("third"):
		await _third(m)
	if half.is_empty() or half.has("crews"):
		var ids := {}
		for i in m.scenery.items.values():
			ids[i.kind] = i.id
		_meetings(m)
		_carrying(m, ids)
		_pushing(m, ids)
		_sharing(m)
	if half.is_empty() or half.has("harbour"):
		await _harbour(m)
	if half.is_empty() or half.has("outline"):
		await _outline(m)
	if half.is_empty() or half.has("brushes"):
		await _brushes(m)
	if half.is_empty() or half.has("blueprint"):
		await _blueprint(m)
	if half.is_empty() or half.has("tools"):
		await _tools(m)
		await _catalogue(m)
		_clouds(m)
		await _rooms(m)
		_parting(m)
	if half.is_empty() or half.has("city"):
		await _city(m)
	if half.is_empty() or half.has("coast"):
		await _coast(m)
	if half.is_empty() or half.has("airfield"):
		await _airfield(m)
	if half.is_empty() or half.has("forest"):
		await _forest(m)
	if half.is_empty() or half.has("dock"):
		await _dock(m)
	if half.is_empty() or half.has("downtown"):
		await _downtown(m)
	if half.is_empty() or half.has("fair"):
		await _fair(m)
	if half.is_empty() or half.has("quarry"):
		await _quarry(m)
		_mills(m)
		_village(m)
	if half.is_empty() or half.has("mountain"):
		await _mountain(m)
	if half.is_empty() or half.has("works"):
		await _works(m)
	if half.is_empty() or half.has("water"):
		await _water(m)
		_steepest(m)
	if half.is_empty() or half.has("signals"):
		await _signals(m)
	if half.is_empty() or half.has("traffic"):
		await _traffic(m)
		_outings(m)
		m.start_again("port")
		_busy(m)
	if half.is_empty() or half.has("junctions"):
		await _junctions(m)
	if half.is_empty() or half.has("callout"):
		await _callout(m)
	if half.is_empty() or half.has("busy"):
		m.start_again("port")
		_by_hand(m)
		_handling(m)
	print("%d failed" % fails)
	quit(1 if fails else 0)


func _first(m) -> void:
	var plan = m.plan
	var r = m.railway
	var t = r.trains[0]
	passenger[0].crew = false
	passenger[0].regulator = 0.6
	var seen := {}
	var worst := 0.0
	for i in 60 * 75:
		var was: Vector2 = t.behind(0.0)
		r.step(DT)
		worst = maxf(worst, was.distance_to(t.behind(0.0)))
		for s in t.segs:
			seen[s[0]] = true
	ok(seen.has(0) and seen.has(4) and seen.has(5) and not r.is_wrecked(), "the passenger train laps the main line")
	ok(worst < 0.6 and worst > 0.1, "it moves smoothly (largest step %.2f cm)" % worst)
	passenger[0].regulator = 0.0
	passenger[0].brake = 1.0
	run(m, 10.0)
	ok(t.speed == 0.0, "the brake stops it")

	# Both engines at random with the points thrown about and crashes off: nothing may overlap.
	seed(3)
	r.derailing = false
	lay(m, [[passenger, 4, 1, 470.0], [goods, 3, 1, 70.0]])
	var closest := INF
	var stretch := 0.0
	var moved := 0.0
	var most := 0
	for i in 60 * 480:
		if i % 240 == 0:
			for e in m.engines:
				e.regulator = randf()
				e.brake = 0.0
				if randf() < 0.4:
					e.regulator = 0.0
					e.brake = 1.0
				if e.speed == 0.0:
					e.reverser = -e.reverser
			for p in plan.points:
				if randf() < 0.5:
					m.throw_points(p)
			if randf() < 0.3:
				var x = r.trains.pick_random()
				if x.cars.size() > 1 and absf(x.speed) < 3.0:
					r.trains.append(x.cut(randi() % (x.cars.size() - 1)))
		r.step(DT)
		most = maxi(most, r.trains.size())
		if i % 12 == 0:
			for x in r.trains:
				moved += absf(x.speed) * 0.2
				for y in r.trains:
					if x != y:
						for p in x.cars.size():
							for q in y.cars.size():
								closest = minf(closest, x.behind(x.origins[p]).distance_to(y.behind(y.origins[q])))
				for c in x.cars.size():
					var pv: Array = x.pivots(c)
					stretch = maxf(stretch, absf(pv[0].distance_to(pv[1]) - 2.0 * x.cars[c].spec.pivots[0]))
	var count: int = r.trains.reduce(func(a, x): return a + x.cars.size(), 0)
	ok(moved > 500.0, "random running and shunting covers %d cm, up to %d separate trains" % [moved, most])
	ok(count == 7, "no vehicle is lost or duplicated")
	ok(closest > 2.6, "nothing overlaps (closest centres %.2f cm)" % closest)
	ok(stretch < 0.25, "every vehicle stays on the rails (%.3f cm)" % stretch)
	r.derailing = true

	_shunting(m)
	_slipping(m)
	await _crashes(m)


func _second(m) -> void:
	lay(m, [[passenger, 4, 1, 200.0], [goods, 4, 1, 300.0]])
	ok(passenger[0].rods.size() == 6, "the valve gear is connected")
	await _clearance(m)
	_tunnel(m)
	_year(m)
	await _giant(m)
	_building(m)
	await process_frame
	await _more_tables(m)


func _third(m) -> void:
	_turning(m)
	await process_frame
	await _working(m)
	await _sounds(m)
	await _controls(m)
	await _diesels(m)


## Every page of the options, and what they do.
## Oil engines: no fire or water, but gears, a throttle and horns.
func _diesels(m) -> void:
	m.start_again("bare")
	var derails: bool = m.railway.derailing
	m.railway.derailing = false            # they are driven flat out round the curves
	var panel = m.consoles[1]
	for row in [["shunter", 5], ["railcar", 4], ["port_diesel", 4]]:
		var e = m.make_vehicle(row[0], 8)
		lay(m, [[[e], 0, 1, 60.0]])
		m.choose(m.engines.find(e))
		e.crew = false
		e.reverser = 1.0
		e.brake = 0.0
		e.water = 0.5
		for i in 60 * 4:
			m.railway.step(DT)
		ok(e.stoked >= 1.0 and absf(e.rpm - e.spec.diesel[0]) < 1.0 and e.speed == 0.0, "the %s starts up and ticks over at %d turns a minute" % [row[0], e.rpm])
		e.regulator = 1.0
		var gears := {}
		var fell := false
		var most := 0.0
		var was := 0.0
		for i in 60 * 30:
			m.railway.step(DT)
			m.supply._use(e, DT)
			m._pose_all()
			gears[e.gear] = true
			fell = fell or e.changing > 0.0 and e.rpm < was
			was = e.rpm
			most = maxf(most, e.speed)
		ok(gears.size() == row[1] and fell and most <= e.spec.gears[-1] + 0.3 and most > e.spec.gears[-1] * 0.75, "it goes up through its %d gears, the engine slowing at each, to %.1f cm/s" % [gears.size(), most])
		ok(e.water == 0.5 and m.supply.thirsty(e.train, 2.0) == null and not m.supply.stranded(), "it needs no water")
		panel.shown.clear()
		for n in 200:
			panel._move_cab(DT)
		var at: float = (-panel.parts.NeedleSteam.rotation.z / panel.DIAL_SWEEP + 0.5) * 2000.0
		e.stopped = true
		for i in 60 * 3:
			m.railway.step(DT)
		ok(e.rpm < 1.0, "its engine stops at the button")
		panel.press("Start")
		for i in 60 * 4:
			m.railway.step(DT)
		ok(not e.stopped and e.rpm >= e.spec.diesel[0] - 1.0, "and starts again")
		panel.shown.clear()
		for n in 200:
			panel._move_cab(DT)
		at = (-panel.parts.NeedleSteam.rotation.z / panel.DIAL_SWEEP + 0.5) * 2000.0
		ok(absf(at - e.rpm) < 30.0 and panel.words.THROTTLE.visible and panel.parts.has("NeedleFuel") and not panel.sets.steam.model.visible and panel.faces.steam.albedo_texture.resource_path.ends_with("diesel.png"), "its cab shows the engine's turns (%d of %d)" % [at, e.rpm])
		m.sounds.forget()
		m.sounds._process(1.0)
		m.sounds.whistle(true, e)
		for i in 6:
			m.sounds._process(DT)
		var blown: bool = m.sounds.horn.stream == m.sounds.bank[e.spec.horn]
		m.sounds.whistle(false)
		var lasts := 0.1
		while m.sounds.horn_level > 0.0 and lasts < 5.0:
			m.sounds._process(DT)
			lasts += DT
		var two: bool = e.spec.has("tail")
		ok(blown and m.sounds.echoed == two and (lasts > m.sounds.HOLD if two else lasts < 0.5), "a touch on its horn sounds %s (%.1f s)" % ["both notes, and then their echo" if two else "its one note", lasts])
		if row[0] == "railcar":
			ok(range(1, 3).all(func(d): return e.body.find_child("Door%dL*" % d, true, false) != null and e.body.find_child("Door%dR*" % d, true, false) != null) and e.bogies.size() == 2, "it has doors for its passengers, and two bogies")
			e.riders = {m.jobs.places("station")[0].id: 3}
			m.people.run(DT)
			ok(m.people.folk.filter(func(p): return p.v == e and p.state == "seated").size() == 3, "and they have seats")
	m.railway.derailing = derails
	m.start_again("bare")


func _settings(m) -> void:
	var s = m.settings
	for name in s.pages:
		s.turn_to(name)
	ok(s.pages.size() == 6 and s.pages.Game.visible and not s.pages.World.visible, "with six pages to them")
	var was: Dictionary = s.p.duplicate()
	var seen := []
	for i in 3:
		s._next_quality()
		seen.append([s.quality(), s.p.edges, s.p.shadows, s.p.grass])
	ok(seen.size() == 3 and seen.map(func(x): return x[0]) == ["Low", "Medium", "High"] and m.sun.shadow_enabled, "the picture can be made plainer, and back (%s)" % [seen])
	s.set_to("grass", 0)
	ok(s.quality() == "A mixture", "or mixed to taste")
	var things: Array = m.get_tree().get_nodes_in_group("fine").filter(func(n): return n.get_meta("until") > 0.0)
	var far: float = things[0].visibility_range_end
	s.set_to("detail", 0)
	ok(things.size() > 20 and things[0].visibility_range_end < far * 0.8, "and quality changes something of its own (%d to %d cm)" % [far, things[0].visibility_range_end])
	s.set_to("Trains", 0.0)
	var bus := AudioServer.get_bus_index("Trains")
	ok(AudioServer.get_bus_volume_db(bus) < -60.0 and AudioServer.get_bus_volume_db(AudioServer.get_bus_index("World")) > -1.0, "trains can be silenced by themselves")
	s.p = was
	s.apply()
	# keys
	s.give(KEY_H, KEY_V)
	ok(s.meant(KEY_V) == KEY_H and s.meant(KEY_H) == 0 and s.meant(KEY_R) == KEY_R, "a key can be changed")
	s.give(KEY_R, KEY_V)
	ok(s.meant(KEY_V) == KEY_R and s.meant(KEY_R) == KEY_H, "and two that clash change places")
	for k in s.keys:
		s.keys[k] = k
	# movement
	var loco: Node3D = m.railway.trains[0].cars[0].body
	var moves := []
	var wheels := []
	var wheel: Node3D = m.railway.trains[0].cars[0].wheels[0][0]
	for kind in 3:
		m.motion = kind
		m.picture = 0.0
		m.railway.trains[0].speed = 8.0
		var n := 0
		var w := 0
		for i in 60:
			var at := loco.position
			var turned := wheel.rotation.z
			m.railway.trains[0].advance(0.02)
			m._take_picture(DT)
			n += 0 if loco.position.is_equal_approx(at) else 1
			w += 0 if is_equal_approx(wheel.rotation.z, turned) else 1
		moves.append(n)
		wheels.append(w)
	m.railway.trains[0].speed = 0.0
	m.motion = 1
	ok(moves.min() >= 58 and wheels[1] >= 58 and absi(wheels[2] - 15) <= 1, "trains always glide, and their wheels turn %s times a second when smooth, with props, and with all in stop-motion" % [wheels])
	# copies of a layout
	var copy: PackedByteArray = s.pack()
	var d: Dictionary = s.unpack(copy)
	ok(d.get("version", 0) == 1 and d.scenery.items.size() == m.scenery.items.size(), "a copy can be kept (%d kB)" % (copy.size() / 1024))
	copy.resize(copy.size() / 2)
	ok(s.unpack(copy).is_empty() and s.unpack("nonsense that is long enough to look at".to_utf8_buffer()).is_empty(), "and a damaged one, or something else, is turned away")


## The harbour line: height, bridges, and a train all the way there and back.
func _harbour(m) -> void:
	m.start_again("port")
	var plan = m.plan
	var land = m.land
	passenger = m.railway.trains[0].cars.duplicate()
	goods = m.railway.trains[1].cars.duplicate()
	var steep := 0.0
	var tight := INF
	var sharp := -1
	var bumps := 0.0
	for e in plan.alive():
		steep = maxf(steep, TrackPlan.steepest(plan.edges[e].up, plan.edges[e].len))
		if TrackPlan.tightest(plan.edges[e].pts) < tight:
			tight = TrackPlan.tightest(plan.edges[e].pts)
			sharp = e
		for end in [Vector2i(e, 0), Vector2i(e, 1)]:
			for o in plan.links[end]:
				bumps = maxf(bumps, absf(plan.end_up(end) - plan.end_up(o)))
	ok(steep < 0.045 and steep > 0.02 and bumps < 0.05, "the line climbs, no steeper than 1 in %d, without a step (%.3f cm)" % [roundi(1.0 / steep), bumps])
	ok(tight > 29.5, "no curve is too sharp (%.1f cm, on track %d)" % [tight, sharp])
	ok(plan.open_ends().size() == 3, "all of it is joined up (%d loose ends)" % plan.open_ends().size())
	var tall := 0.0
	var least := INF
	for e in plan.alive():
		for d in range(0, int(plan.edges[e].len), 2):
			var p: Vector2 = plan.at(e, d)
			tall = maxf(tall, plan.up(e, d) - land.at(p.x, p.y))
			for o in plan.alive():
				if o != e and not plan.edges[o].up.is_empty():
					var hit: Array = plan.nearest(p, 2.0, 1 << 30, e, plan.up(e, d) + 12.0, 10.0)
					if not hit.is_empty():
						least = minf(least, plan.up(hit[1], hit[2]) - plan.up(e, d))
	ok(tall > 9.0, "the viaduct stands %.1f cm above the river bed" % tall)
	ok(least > TrackPlan.CLEARANCE and least < 20.0, "and the river line passes beneath it with room to spare (%.1f cm)" % least)
	var sunk := 0
	for e in plan.alive():
		for d in range(0, int(plan.edges[e].len), 3):
			var p: Vector2 = plan.at(e, d)
			if not plan.bridged(e, d) and plan.edges[e].laid and not plan.edges[e].has("bridge") and absf(land.at(p.x, p.y) - plan.up(e, d)) > 0.3:
				sunk += 1
	ok(sunk == 0, "the land meets the track everywhere else (%d places it does not)" % sunk)
	await _level_clear(m)
	_slopes(m)
	_stories(m)
	# all of it comes back from a saved game
	m.start_again("port")
	var kept: Dictionary = bytes_to_var(var_to_bytes(m.to_dict()))
	var deck: float = plan.up(11, 200.0)
	m.start_again("bare")
	ok(land.deep.is_empty() and m.land.boards.size() == 1, "a bare board has no harbour about it")
	m.from_dict(kept)
	ok(land.deep.size() == 2 and absf(m.plan.up(11, 200.0) - deck) < 0.001 and m.plan.bridged(11, 120.0) and m.railway.trains.size() == 4, "the harbour, its bridges and four trains are all saved (%s)" % [[land.deep.size(), m.plan.up(11, 200.0) - deck, m.plan.bridged(11, 120.0), m.railway.trains.size()]])
	_first_built(m)
	# and the harbour can be joined on to a layout that is already in use
	var mine := {}
	for i in m.scenery.items.values():
		mine[i.id] = i.kind
	m.add_harbour()
	var lost: Array = mine.keys().filter(func(id): return not m.scenery.items.has(id) or m.scenery.items[id].kind != mine[id])
	ok(m.land.boards.size() == 3 and m.railway.trains.size() == 4 and lost.size() < 25 and lost.all(func(id): return mine[id] in ["tree0", "tree1", "tree2", "bush", "fence"]), "the harbour joins on to an old layout, clearing only %d bushes and trees from its path" % lost.size())
	m.add_harbour()
	ok(m.land.boards.size() == 3, "but only once")


## Nothing stands in the way of a train, at whatever height the track is.
func _level_clear(m) -> void:
	await physics_frame
	await physics_frame
	var space: PhysicsDirectSpaceState3D = m.get_world_3d().direct_space_state
	var skip: Array = m.railway.vehicles.map(func(v): return v.body.get_rid())
	for s in m.works.stops.values():
		skip.append(s[0].get_rid())
	var found := {}
	for e in m.plan.alive():
		for x in int(m.plan.edges[e].len) - 1:
			var a: Vector2 = m.plan.at(e, x)
			var b: Vector2 = m.plan.at(e, x + 1.0)
			var n := (b - a).orthogonal().normalized()
			for w in [-1.6, 0.0, 1.6]:
				for y in [1.2, 3.0, 4.9]:
					var q := PhysicsRayQueryParameters3D.create(Vector3(a.x + n.x * w, y + m.plan.up(e, x), a.y + n.y * w), Vector3(b.x + n.x * w, y + m.plan.up(e, x + 1.0), b.y + n.y * w))
					q.exclude = skip
					if space.intersect_ray(q):
						var what: Node = space.intersect_ray(q).collider
						found["track %d at %d cm, %s, %s under %s" % [e, x, a.round(), what.name, what.get_parent().get_parent().name]] = true
	ok(found.is_empty(), "every track is clear at its own level %s" % [found.keys().slice(0, 6)])


## Climbing: an engine pulls up the bank, stands on it, and runs back if it is let go.
func _slopes(m) -> void:
	var b = m.builder
	var l: float = m.plan.edges[11].len
	lay(m, [[passenger, 11, -1, l - 150.0]])
	var t = m.railway.trains[0]
	passenger[0].reverser = 1.0
	passenger[0].brake = 0.0
	passenger[0].regulator = 0.0
	run(m, 2.0)
	ok(t.speed == 0.0 and t.slope() > 0.02, "a train stands still on the bank (1 in %d)" % roundi(1.0 / maxf(t.slope(), 0.001)))
	var low: float = t.place(0.0).y
	passenger[0].regulator = 0.7
	run(m, 12.0)
	ok(t.place(0.0).y > low + 1.0 and not m.railway.is_wrecked(), "and climbs it (%.1f cm higher, at %.1f cm/s)" % [t.place(0.0).y - low, t.speed])
	var tilt: float = absf(passenger[0].body.global_basis.x.y)
	ok(tilt > 0.02, "its body tilts with the track")
	# the building tools know about height
	var pts := TrackPlan.even(PackedVector2Array([Vector2(-60, 0), Vector2(0, 0)]))
	ok("steep" in b._fault(pts, {}, {}, TrackPlan.climb(pts, [[5.0, 0.0], [55.0, 6.0]])), "too steep a climb is refused")
	pts = TrackPlan.even(PackedVector2Array([Vector2(118, 20), Vector2(204, 20)]))
	var flat := PackedFloat32Array()
	flat.resize(pts.size())
	flat.fill(m.plan.up(14, 120.0) + 3.0)
	ok("above or below" in b._fault(pts, {}, {}, flat), "and crossing without headroom (%s)" % b._fault(pts, {}, {}, flat))
	flat.fill(m.plan.up(14, 120.0) + 8.0)
	ok(not "track" in b._fault(pts, {}, {}, flat).replace("Too sharp", ""), "but crossing well above is allowed")


## Stop-motion: props move fifteen times a second while the world runs on, and climbing track can be laid.
func _by_hand(m) -> void:
	var boat: Node3D = m.scenery.nodes[m.scenery.of("puffer")[0].id]
	var moves := []
	for on in [true, false]:
		m.stop_motion = on
		m.frame = 0.0
		var n := 0
		for i in 60:
			var was := boat.transform
			m._props(DT)
			n += 0 if boat.transform == was else 1
		moves.append(n)
	m.stop_motion = true
	ok(absi(moves[0] - 15) <= 1 and moves[1] >= 58, "props move %d times a second in stop-motion, and %d without it" % moves)
	m.start_again("bare")
	var b = m.builder
	b._stop_track()
	b.climb = 3.0
	b.start = b._snap(Vector2(-50, -10))
	b.under = Vector2(45, -10)
	var p: Dictionary = b._propose()
	ok(p.why == "" and absf(p.ups[-1] - 3.0) < 0.01, "track can be laid uphill (%s)" % p.why)
	var end: Vector2i = b.lay(p.pts, b.start, p.b, p.ups, p.span)
	ok(absf(m.plan.end_up(end) - 3.0) < 0.01 and absf(b._snap(m.plan.end_pos(end)).up - 3.0) < 0.01, "and the next piece starts from that height")
	b.undo()
	b.climb = 0.0
	b._stop_track()


## Every little scene does its turn when clicked, and settles again.
func _stories(m) -> void:
	var s = m.stories
	s.run(DT)
	var by := {}
	for id in s.acts:
		if not by.has(s.acts[id].kind):
			by[s.acts[id].kind] = id
	var due: Array = s.CAST.keys().filter(func(k): return not k in ["mercer_station", "picture_palace", "fire_hydrant", "hotdog_cart", "subway_entrance", "office_block", "container_ship", "tug", "customs", "reach_stacker", "summit_cross", "alpine_church", "mountain_hut", "terminus", "bandstand", "rapide", "tiger_moth", "castle", "refuge_box", "seal", "balloon", "workshop", "autogiro", "caban", "crusher", "sawmill", "cookhouse", "faller", "bear"] + VILLAGE + RIDES + STALLS)      # those are on other tables
	ok(due.all(func(k): return by.has(k)), "all %d little scenes are out on the layout" % due.size())
	var caught := []
	for k in 2:
		s.click(by.angler)
		for i in 60 * 3:
			s.run(DT)
		for what in s.acts[by.angler].things:
			if s.acts[by.angler].things[what].visible:
				caught.append(what)
		for i in 60 * 6:
			s.run(DT)
	ok(caught == ["fish", "boot"], "the angler lands a fish, and then a boot")
	var crane: Dictionary = s.acts[by.harbour_crane]
	var was: Vector3 = crane.crate.position
	for k in by:
		s.click(by[k])
	var seen := false
	for i in 60 * 30:
		s.run(DT)
		m.supply.fuel.run(DT)
		seen = seen or s.acts[by.buoy].beast.visible and s.acts[by.buoy].beast.position.y > m.land.water(Vector2i(1, 1)) - 0.5
	ok(crane.crate.position.distance_to(was) > 10.0, "the crane moves a crate from ship to shore")
	ok(seen and not s.acts[by.buoy].beast.visible, "something comes up by the buoy, and goes away again")
	ok(s.acts.values().all(func(a): return a.t < 0.0 or a.kind == "harbour_crane"), "and everything settles down afterwards")
	m.cam.look_at_from_position(Vector3(287, 20, 110), Vector3(287, -3, 78))
	ok(s.find(m.cam, m.cam.unproject_position(s.acts[by.wedding].node.to_global(Vector3(0, 1.4, 0.4)))) == by.wedding, "the pointer finds the wedding")


const VILLAGE := ["field_gate", "swing", "children", "dog_walker", "gardener", "hens", "henhouse", "beehives", "village_pump", "garage", "forge", "school", "cinema", "windmill", "fire_station",
		"tractor", "steam_roller", "horse_and_cart", "footbridge", "coal_stage"]

## What came later to the catalogue: each can be put down, does its turn when clicked, and is as it was afterwards.
func _village(m) -> void:
	m.start_again("bare")
	var s = m.stories
	var ids := {}
	for k in VILLAGE:
		var n: int = ids.size()
		ids[k] = m.scenery.add(k, -60.0 + 24.0 * (n % 6), -30.0 + 20.0 * (n / 6), 0.3 * n).id
	for i in 30:
		s.run(DT * 4)
	var stands := func(id): return m.scenery.nodes[id].find_children("*", "MeshInstance3D", true, false).map(func(q): return q.visible and q.is_visible_in_tree())
	var still := {}
	for k in ids:
		still[k] = stands.call(ids[k])
		s.click(ids[k])
	var moved := {}
	var longest := 0.0
	for i in 15 * 30:
		for k in ids:
			if s.acts[ids[k]].t >= 0.0:
				longest = i / 15.0
		s.run(1.0 / 15.0)
		if i == 50:
			for k in ids:
				moved[k] = s.acts[ids[k]].t > 0.0
	ok(moved.size() == VILLAGE.size() and moved.values().all(func(v): return v), "%d new scenes do their turn when clicked" % moved.size())
	var unlike: Array = ids.keys().filter(func(k): return not k in ["beehives", "forge"] and stands.call(ids[k]) != still[k])
	ok(ids.values().all(func(id): return s.acts[id].t < 0.0) and unlike.is_empty(), "and are over within %d seconds, with everything back in its place %s" % [longest, unlike])
	ok(m.scenery.KINDS.keys().all(func(k): return m.scenery.KINDS[k].group == "" or ResourceLoader.exists("res://assets/models/%s.glb" % m.scenery.KINDS[k].get("model", k))), "everything in the catalogue has a model")


## Clicking a building should show something being done.
func _mills(m) -> void:
	m.start_again("harbour")
	var s = m.stories
	s.run(DT)
	var by := {}
	for id in s.acts:
		by[s.acts[id].kind] = id
	s.click(by.sawmill)
	s.click(by.crusher)
	s.click(by.puffer)
	s.click(by.mountain_hut)
	var saw: Dictionary = s.acts[by.sawmill]
	var mill: Dictionary = s.acts[by.crusher]
	var ship: Dictionary = s.acts[by.puffer]
	var tied: Vector3 = ship.node.position
	var carried := 0.0
	var poured := false
	var surged := 0.0
	for i in 60 * 30:
		s.run(DT)
		if saw.held.visible:
			carried = maxf(carried, saw.held.position.x)
		poured = poured or mill.pour.visible
		surged = maxf(surged, Vector2(ship.node.position.x - tied.x, ship.node.position.z - tied.z).length())
	ok(carried > 13.0 and saw.stack.all(func(n): return n.visible), "two men carry planks out on the sawmill's dock, and stack them")
	ok(poured and not mill.pour.visible and mill.boulder.visible, "the quarry's mill breaks a boulder, and there is another for next time")
	ok(surged > 0.8, "the steam coaster surges at her ropes (%.1f cm)" % surged)
	ok([saw, mill, ship, s.acts[by.mountain_hut]].all(func(a): return a.t < 0.0), "and all is quiet again")
	s.click(by.sawmill)
	for i in 60 * 30:
		s.run(DT)
	ok(saw.stack.all(func(n): return not n.visible), "another time, they take the planks in again")


## The building catalogue: drawers, search, favourites, what was used last, and rows of fence.
func _catalogue(m) -> void:
	m.start_again("bare")
	var c = m.builder.catalogue
	var b = m.builder
	var K: Dictionary = m.scenery.KINDS
	var all := []
	for d in c.DRAWERS:
		all += c.DRAWERS[d]
	ok(all.all(func(k): return K.has(k) and K[k].group != ""), "everything in the catalogue exists")
	var lost: Array = K.keys().filter(func(k): return K[k].group != "" and not k in all)
	ok(lost.is_empty(), "and everything there is to place is in a drawer %s" % [lost])
	ok(K.keys().all(func(k): return ResourceLoader.exists(m.MODELS + K[k].get("model", k) + ".glb")), "with a model of its own or a borrowed one")
	b.set_open(true)
	b.pick("place", "Town")
	ok(c.cards.size() == c.DRAWERS.Town.size() and b.kind == c.DRAWERS.Town[0], "opening a drawer shows its cards and takes up the first thing")
	c.search.text = "pub"
	c.show_cards()
	ok(c.cards.keys() == ["inn"], "searching for a pub finds the inn")
	c.search.text = "Tree"
	c.show_cards()
	ok(c.cards.has("tree0") and c.cards.has("tree6") and not c.cards.has("inn"), "and searching for a tree finds them all")
	c.search.text = "zeppelin"
	c.show_cards()
	ok(c.cards.is_empty() and c.none.visible, "it says so when there is no such thing")
	c.search.grab_focus()
	Input.action_press("ui_accept")
	Input.action_release("ui_accept")
	ok(not m.settings.held(KEY_W), "keys do not move the camera while typing")
	c.open("Favourites")
	ok(c.cards.is_empty() and c.none.visible, "there are no favourites to begin with")
	c.like("church")
	c.like("cow")
	c.open("Favourites")
	ok(c.cards.keys() == ["church", "cow"], "what is starred is kept with the favourites")
	c.like("church")
	c.like("cow")
	c.choose("cow")
	b.under = Vector2(20, 20)
	b.last = Vector2.INF
	b._place()
	c.choose("sheep")
	b.under = Vector2(24, 20)
	b.last = Vector2.INF
	b._place()
	ok(c.lately == ["sheep", "cow"], "what was used last comes first (%s)" % [c.lately])
	# a fence, drawn round a corner
	var n: int = m.scenery.items.size()
	c.choose("fence")
	b.under = Vector2(30, 0)
	b._press()
	for p in [Vector2(36, 0), Vector2(46.5, 0), Vector2(46.5, 9)]:
		b.under = p
		b._drag()
	b._release()
	var bays: Array = m.scenery.of("fence").slice(-6)
	var ends := []
	for i in bays:
		ends += b.ends(i)
	ok(m.scenery.items.size() >= n + 5 and range(1, ends.size() - 1, 2).all(func(k): return ends[k].distance_to(ends[k + 1]) < 0.05 or k < 3), "dragging lays a fence end to end (%d bays)" % (m.scenery.items.size() - n))
	b.undo()
	ok(m.scenery.items.size() == n, "and one undo takes up the whole of it")
	await m.get_tree().process_frame
	var tray: Vector2 = b.tray.get_combined_minimum_size()
	b.pick("place", "Railway")
	tray = tray.max(b.tray.get_combined_minimum_size())
	ok(tray.x <= 1600.0 and tray.y <= 420.0, "the tray fits on the screen (%d by %d)" % [tray.x, tray.y])
	b.set_open(false)


## Four crews at once, all over the line.
func _busy(m) -> void:
	for e in m.engines:
		e.crew = true
	var gone := {}
	var still := {}
	var worst := 0.0
	var high := -INF
	var low := INF
	for i in 60 * 150:
		m.crew.run(DT)
		m.railway.step(DT)
		m._pose_all()
		m._props(DT)
		for e in m.engines:
			gone[e] = gone.get(e, 0.0) + absf(e.speed) * DT
			still[e] = still.get(e, 0.0) + DT if absf(e.speed) < 0.05 else 0.0
			worst = maxf(worst, still[e])
			high = maxf(high, e.body.global_position.y)
			low = minf(low, e.body.global_position.y)
	ok(not m.railway.is_wrecked() and m.railway.trains.size() == 4 and gone.values().min() > 150.0 and worst < 120.0, "four crews keep out of each other's way (%s cm, longest wait %d s)" % [gone.values().map(func(x): return int(x)), worst])
	ok(high - low > 5.0, "and go up and down the line (%.1f cm between them)" % (high - low))


## Every sort of wagon is seen being filled and emptied, and nobody is left behind afterwards.
func _handling(m) -> void:
	m.start_again("harbour")
	var h = m.loading
	var lost := []
	for row in [["colliery", "open_wagon", 0.2, false, "spout"], ["colliery", "open_wagon", -9.0, false, "barrow"], ["merchant", "open_wagon", 0.0, true, "barrow"], ["crusher", "stone_wagon", 0.0, false, "spout"],
			["creamery", "tank_wagon", 0.0, false, "hose"], ["goods_shed", "van", 1.0, false, "truck"], ["goods_shed", "van", 12.0, true, "truck"], ["sawmill", "timber_wagon", 9.0, false, "pair"], ["merchant", "timber_wagon", 2.0, true, "pair"]]:
		var i: Dictionary = m.scenery.of(row[0])[0]
		var v = m.make_vehicle(row[1], 900)
		m.railway.vehicles.append(v)
		v.body.global_transform = Transform3D(Basis(Vector3.UP, i.turn), Vector3(i.x, i.y, i.z)) * Transform3D(Basis(), Vector3(row[2], 0.8, m.scenery.KINDS[row[0]].snap))
		v.train = m.railway.trains[0]
		v.load = {"cargo": v.spec.carries, "job": -1} if row[3] else {}
		m.cam.global_position = Vector3(i.x, 40.0, i.z + 30.0)
		var secs: float = h.begin(v, i, row[3])
		var a: Dictionary = h.acts[v]
		var some := false
		var most := 0
		var t := 0.0
		while t < secs:
			h.keep(v)
			h.run(1.0 / 15.0)
			t += 1.0 / 15.0
			var k: float = h._full(a)
			some = some or k > 0.2 and k < 0.8
			most = maxi(most, a.men.filter(func(p): return p.node.visible).size())
		a.done = true
		var full: float = h._full(a)
		for q in 60 * 15:
			h.run(1.0 / 15.0)
		if a.how != row[4] or not some or most < (0 if a.how == "spout" else 1) or secs > 22.0 or absf(full - (0.0 if row[3] else 1.0)) > 0.01 or h.acts.has(v):
			lost.append([row, a.how, some, most, secs, full, h.acts.has(v)])
		m.discard(v)
	ok(lost.is_empty() and h.get_child_count() <= 9, "every wagon is filled and emptied by hand, hose, chute or barrow %s" % [lost])


## Elderwick is kept just as it was when all this began. If this fails, the change has reached
## somewhere that it should not: put the original back, rather than altering the figures here.
func _first_built(m) -> void:
	m.start_again("elderwick")
	var track := 0.0
	for e in m.plan.alive():
		track += m.plan.edges[e].len
		for p in m.plan.edges[e].pts:
			track += p.x * 0.01 + p.y * 0.02
	var things := 0.0
	var kinds := {}
	for i in m.scenery.items.values():
		things += i.x + i.z * 2.0 + i.turn + i.scale
		kinds[i.kind] = kinds.get(i.kind, 0) + 1
	var ground := 0.0
	for k in range(0, m.land.height.size(), 7):
		ground += m.land.height[k]
	var found := [m.scenery.items.size(), kinds.size(), m.railway.trains.size(), m.land.boards.size(), snappedf(track, 0.1), snappedf(things, 0.1), snappedf(ground, 0.1)]
	var through := func(): return m.scenery.items.values().filter(func(i): return m.scenery.SPREAD.has(i.kind) and m.scenery.grown_into(i.kind, i.scale, Vector2(i.x, i.z)) >= 0).size()
	m.start_again("harbour")
	ok(through.call() == 0, "no tree grows through a building")
	var home: Dictionary = m.scenery.items.values().filter(func(i): return i.kind == "signal_box")[0]
	ok(m.scenery.fits("tree1", Vector2(home.x + 2.0, home.z), 0.0) != "", "nor can one be planted there")
	var oak: Dictionary = m.scenery.add("tree0", home.x, home.z, 0.0)
	m.from_dict(bytes_to_var(var_to_bytes(m.to_dict())))
	ok(m.scenery.items.has(oak.id) and through.call() == 0, "and one in a saved layout is moved out of the way")
	m.start_again("elderwick")
	ok(found.size() == FIRST.size() and range(FIRST.size()).all(func(k): return absf(found[k] - FIRST[k]) < 0.15 + absf(FIRST[k]) * 0.00001), "Elderwick is still as first built %s" % [found])


## Raise a hill by hand.
func _hill(m, c: Vector2, size: Vector2, high: float) -> void:
	var land = m.land
	for j in land.D:
		for i in land.W:
			var q: Vector2 = (Vector2(land.X0 + i * land.STEP, land.Z0 + j * land.STEP) - c) / size
			land.base[j * land.W + i] = maxf(land.base[j * land.W + i], high * smoothstep(1.0, 0.55, q.length()))
	m.builder._press_land_all()


## What a player needs to make a world like ours: tunnels, roads and deep valleys.
func _tools(m) -> void:
	m.start_again("bare")
	passenger = m.railway.trains[0].cars.duplicate()
	goods = m.railway.trains[1].cars.duplicate()
	var b = m.builder
	var land = m.land
	_hill(m, Vector2(5, 0), Vector2(34, 30), 15.0)
	var hill: float = land.at(5, 0)
	var flat: float = land.at(-45, 0)
	b.tunnelling = true
	b.start = b._snap(Vector2(-50, 0))
	b.under = Vector2(0, 0)
	ok("outside the hill" in b._propose().why, "a tunnel cannot stop inside the hill")
	b.under = Vector2(58, 0)
	var p: Dictionary = b._propose()
	ok(p.why == "" and 2 in p.span and not 1 in p.span, "track through a high hill makes a tunnel (%s)" % p.why)
	b.tunnelling = false
	var open: Dictionary = b._propose()
	ok(open.why == "" and not 2 in open.span, "or a cutting, if that is wanted")
	b.tunnelling = true
	var e: int = b.lay(p.pts, b.start, p.b, p.ups, p.span).x
	b._stop_track()
	var inside: float = m.tunnels.depth(Vector3(5, 1.5, 0))
	ok(absf(land.at(5, 0) - hill) < 0.1 and m.tunnels.mouths().size() == 2 and inside > 9.0 and 1 in land.cut, "the hill stands over it, open at each end (%.1f cm in)" % inside)
	ok(m.hidden(Vector2(5, 0)) and not m.hidden(Vector2(-45, 0)) and absf(land.at(-30, 0)) < 0.4, "and the way in is level")
	var gap := 0.0
	for mouth in m.tunnels.mouths():
		for w in [-2.0, 0.0, 2.0]:       # just behind the top of the portal the land is no higher than its coping
			var q: Vector2 = Vector2(mouth[0].x, mouth[0].z) - mouth[1] * 2.6 + mouth[1].orthogonal() * w
			gap = maxf(gap, land.at(q.x, q.y) - mouth[0].y - 9.65)
	ok(gap < 0.1, "no daylight shows above the portals (%.2f cm)" % gap)
	await _level_clear(m)
	lay(m, [[passenger, e, 1, 42.0]])
	passenger[0].reverser = 1.0
	passenger[0].brake = 0.0
	passenger[0].regulator = 0.35
	var dark := 0.0
	for i in 60 * 9:
		m.railway.step(DT)
		m._pose_all()
		dark = maxf(dark, m.depth(passenger[0].body.global_position))
		if m.railway.trains[0].place(0.0).x > 50.0:
			passenger[0].brake = 1.0
			passenger[0].regulator = 0.0
	ok(dark > 9.0 and not m.railway.is_wrecked() and m.railway.trains[0].place(0.0).x > 35.0, "a train goes through it (%.1f cm in, to %d cm)" % [dark, m.railway.trains[0].place(0.0).x])
	b.start = b._snap(Vector2(5, -25))
	b.under = Vector2(5, 25)
	ok(b._propose().why != "", "nothing is laid through the side of it (%s)" % b._propose().why)
	b._stop_track()
	# roads
	lay(m, [[passenger, 0, 1, 60.0]])
	var mask: PackedByteArray = land.mask.duplicate()
	var a := {"at": Vector2(-42, -56)}
	var road: Dictionary = Roads.propose(m, a, Vector2(-42, 56))
	ok(road.why == "", "a road can cross the line (%s)" % road.why)
	ok("run along" in Roads.propose(m, {"at": Vector2(-50, 40.5)}, Vector2(20, 40.5)).why, "but not run along it")
	b.lay_road(road.pts, a, road.b)
	ok(m.scenery.crossings.size() == 3 and m.scenery.lanes().size() == 1 and m.life.traffic.size() >= 1, "with %d gated crossings, and %d vehicles on it" % [m.scenery.crossings.size(), m.life.traffic.size()])
	var bump := 0.0
	for c in m.scenery.crossings:
		bump = maxf(bump, absf(land.at(c.at.x, c.at.y) - m.plan.up(c.edge, c.along)))
	ok(bump < 0.15, "level with the rails")
	var went := 0.0
	var close := INF
	var at: float = m.life.traffic[0].k
	var shut := 0.0
	passenger[0].regulator = 0.3
	passenger[0].brake = 0.0
	for i in 60 * 50:
		m.railway.step(DT)
		m._pose_all()
		m.life.run(DT)
		for t in m.life.traffic:
			for w in m.railway.trains[0].samples():
				close = minf(close, w.distance_to(Vector2(t.node.position.x, t.node.position.z)))
		went += absf(m.life.traffic[0].k - at)
		at = m.life.traffic[0].k
		for c in m.scenery.crossings:
			shut = maxf(shut, c.shut)
	ok(went > 60.0 and shut > 0.9 and close > 3.0, "traffic runs, and the gates keep it off the line (%d cm, never nearer than %.1f)" % [went, close])
	var side: Dictionary = Roads.propose(m, {"at": Vector2(72, -18)}, Vector2(72, 4))
	b.lay_road(side.pts, {"at": Vector2(72, -18)}, side.b)
	var on: Dictionary = Roads.snap(m, Vector2(72, 4))
	var more: Dictionary = Roads.propose(m, on, Vector2(82, 18))
	ok(more.why == "", "a road can be carried on round a bend (%s)" % more.why)
	if more.why == "":
		b.lay_road(more.pts, on, more.b)
		ok(m.scenery.lanes().size() == 2 and m.scenery.lanes()[1].size() > side.pts.size() + 10, "the next piece carries the same road on")
		b.undo()
	b.undo()
	b.undo()
	ok(m.scenery.lanes().is_empty() and m.scenery.crossings.is_empty() and range(0, mask.size(), 4).all(func(k): return absi(mask[k] - land.mask[k]) < 2), "undo takes it away, and the grass comes back")
	b.lay_road(road.pts, a, road.b)
	# a deep valley
	var was: float = land.lowest(Vector2(0, -50))
	m.deepen(Vector2i.ZERO)
	for i in 400:
		land.sculpt(Vector2(80, -40), 12.0, "lower", 0.2, 0.0)
	land.push()
	ok(was > -3.3 and land.at(80, -40) < -9.0 and land.water(Vector2i.ZERO) < -7.0, "a table can be cut lower and a deep valley dug (%.1f cm)" % land.at(80, -40))
	m.add_table(Vector2i(0, 1), "valley")
	var river := INF
	for x in range(-110, 110, 2):
		river = minf(river, land.at(x, 130))
	ok(land.deep.size() == 2 and river < land.water(Vector2i(0, 1)) - 0.5, "and a valley comes with a river in it (%.1f cm down)" % river)
	m.add_table(Vector2i(1, 0), "fields")
	ok(land.lowest(Vector2(120, -20)) > -0.6 and land.lowest(Vector2(125, -20)) > -0.6, "water at two levels is kept apart")
	var kept: Dictionary = bytes_to_var(var_to_bytes(m.to_dict()))
	var spot: float = land.at(5, 0)
	m.start_again("bare")
	ok(m.scenery.lanes().is_empty() and m.tunnels.runs.is_empty() and land.deep.is_empty(), "starting again clears it all")
	m.from_dict(kept)
	ok(m.scenery.lanes().size() == 1 and m.tunnels.runs.size() == 1 and land.deep.size() == 2 and absf(land.at(5, 0) - spot) < 0.01 and m.scenery.crossings.size() == 3, "and all of it is saved")
	passenger = m.railway.trains[0].cars.duplicate()
	lay(m, [])
	b._lift(e)
	ok(m.tunnels.runs.is_empty() and not 1 in land.cut and absf(land.at(5, 0) - spot) < 0.1, "lifting the track closes the hill again")
	m.take_table(Vector2i(0, 1))
	ok(land.deep.size() == 1, "a deep table can be taken away")
	# under the viaduct
	m.start_again("port")
	var best := ""
	var under := {}
	for x in range(176, 236, 3):
		under = Roads.propose(m, {"at": Vector2(x, 18)}, Vector2(x, 62))
		best = under.why
		if best == "":
			break
	ok(best == "", "a road can go under the viaduct (%s)" % best)
	if best == "":
		var gates: int = m.scenery.crossings.size()
		b.lay_road(under.pts, {"at": under.pts[0]}, under.b)
		ok(m.scenery.crossings.size() == gates, "without a level crossing")
		await physics_frame
		await physics_frame
		var hits := 0
		for i in range(1, under.pts.size()):
			var f := PhysicsRayQueryParameters3D.create(Vector3(under.pts[i - 1].x, land.at(under.pts[i - 1].x, under.pts[i - 1].y) + 1.4, under.pts[i - 1].y), Vector3(under.pts[i].x, land.at(under.pts[i].x, under.pts[i].y) + 1.4, under.pts[i].y))
			var hit: Dictionary = m.get_world_3d().direct_space_state.intersect_ray(f)
			if hit:
				hits += 1
				print("      in the road: ", hit.position, " ", hit.collider.get_path())
		ok(hits == 0, "and no pier stands in it")


## The tidal coast: the sea comes and goes over the line to the island, and the crews reckon with it.
func _coast(m) -> void:
	m.start_again("port")
	m.add_coast()
	var c = m.tide.Coast
	var s = m.tide
	ok(m.land.boards.size() == 4 and s.here(), "the coast joins on to the quay")
	ok(m.land.fitted.all(func(f): return f.get_shader_parameter("sands").z > f.get_shader_parameter("sands").x), "and its sands look like sand at once")
	var old := [{"kind": "fishing_boat", "x": 9.0, "z": 123.0, "turn": 2.6}]
	for q in [[-5.2, 132.6], [2.2, 129.0], [8.8, 124.0], [14.3, 118.0], [18.8, 111.0]]:
		old.append({"kind": "quay_wall", "x": q[0], "z": q[1], "turn": 3.5})
	var chapel: Dictionary = m.scenery.of("castle")[0]
	m.stories.run(0.05)
	m.stories.click(chapel.id)
	var swing := [0.0, 0.0]
	for i in 15 * 20:
		m.stories.run(1.0 / 15.0)
		swing = [minf(swing[0], m.stories.acts[chapel.id].bell.rotation.x), maxf(swing[1], m.stories.acts[chapel.id].bell.rotation.x)]
	var bell: Dictionary = m.stories.acts[chapel.id]
	ok(swing[0] < -0.6 and swing[1] > 0.6 and absf(bell.bell.rotation.x) < 0.01 and not bell.lit.visible and bell.t < 0.0, "the chapel bell rings, hangs still again, and can be rung once more")
	c.mend(old)
	ok(old.size() == 2 and old[1].kind == "pier" and Vector2(old[0].x, old[0].z).distance_to(Vector2(9, 123)) > 3.0, "a pier of loose lengths in an older layout is made whole")
	var halt: Dictionary = m.scenery.items.values().filter(func(i): return i.name == c.NAME)[0]
	var out: Array = m.plan.nearest(Vector2(halt.x, halt.z), 6.0, 1 << 30, -1, c.HALT)
	var e: Dictionary = m.plan.edges[out[1]]
	ok(TrackPlan.tightest(e.pts) > 29.5 and TrackPlan.steepest(e.up, e.len) < 0.043, "the line to it is neither too sharp nor too steep (%.1f cm, 1 in %d)" % [TrackPlan.tightest(e.pts), roundi(1.0 / TrackPlan.steepest(e.up, e.len))])
	await _level_clear(m)
	s.phase = 0.0
	s.run(0.01)
	var boat: Dictionary = m.scenery.of("rowing_boat").filter(func(i): return m.land.table_at(Vector2(i.x, i.z)) == c.PLACE)[0]
	var low: float = m.scenery.ground(boat)
	ok(not s.covered and not s.shut and m.land.sea(c.PLACE) < c.LEVEL - 1.0 and low > m.land.sea(c.PLACE) + 0.3, "at low water the line is dry and the boats are on the sand")
	s.phase = 0.5
	s.run(0.01)
	ok(s.covered and s.shut and m.land.sea(c.PLACE) > c.LEVEL + 0.8 and absf(m.scenery.ground(boat) - c.HIGH) < 0.2, "at high water its rails are under, and the boats float")
	ok(absf(m.boards.ponds[c.PLACE].position.y - c.HIGH) < 0.05, "and the sea that is seen is at the same level")
	# a train that wants to cross has to wait, and then goes; and is never on the bank with the rails under water
	var t = m.railway.trains.filter(func(x): return x.cars[0].number == 12)[0]
	for o in m.engines:
		o.crew = o.train == t
	var quay: Array = m.plan.nearest(Vector2(190, 172), 1.5, 1 << 30, -1, -5.8)
	passenger = t.cars.duplicate()
	lay(m, [[passenger, quay[1], 1 if m.plan.heading(quay[1], quay[2]).x < 0.0 else -1, quay[2] if m.plan.heading(quay[1], quay[2]).x < 0.0 else m.plan.edges[quay[1]].len - quay[2]]])
	t = m.railway.trains[0]
	passenger[0].crew = true
	passenger[0].reverser = 1.0
	s.phase = 0.40
	var waited := false
	var wet := false
	var there := false
	var back := false
	for i in 60 * 560:
		m.crew.run(DT)
		m.railway.step(DT)
		if i % 4 == 0:
			m._pose_all()
			m._props(DT * 4)
		waited = waited or m.crew.orders(t) == "Waiting for the tide"
		wet = wet or s.covered and s.astride(t)
		there = there or t.place(t.length / 2).x < c.LANDING.x - 10.0
		back = back or there and not s.astride(t) and t.place(t.length / 2).x > c.SHORE.x + 20.0
		if back:
			break
	ok(waited and there and not wet, "a crew waits for the tide, and gets over dry (%s)" % [[waited, there, wet]])
	ok(back and not m.railway.is_wrecked(), "and comes back again")
	s.phase = 0.1
	ok(s.hurry(), "the bell at the refuge calls the sea in")
	for i in 60 * 25:
		s.run(DT)
	ok(not s.hurrying and s.covered, "and it stops when it is high")
	var kept: Dictionary = bytes_to_var(var_to_bytes(m.to_dict()))
	m.start_again("bare")
	ok(not s.here(), "a bare board has no sea")
	m.from_dict(kept)
	m._props(0.1)
	ok(s.here() and s.covered and m.scenery.of("castle").size() == 1, "and all of it is saved, with the state of the tide (%s)" % [[s.here(), s.covered, s.phase, m.scenery.of("castle").size(), m.land.deep]])
	m.start_again("elderwick")


## The aerodrome, and the maintenance trains that wait beside it until they are wanted.
func _airfield(m) -> void:
	m.start_again("harbour")
	var on_call: Array = m.engines.filter(func(e): return not e.duty in ["", "boxes"])
	ok(m.land.boards.size() == TABLES and on_call.size() == 4, "four maintenance trains wait at the works depot")
	var chalk: Node3D = m._put("landing_circle", Vector3.ZERO, 0.0)
	var tall := 0.0
	for g in chalk.find_children("*", "MeshInstance3D", true, false):
		tall = maxf(tall, (g.transform * g.get_aabb()).end.y)
	chalk.queue_free()
	ok(tall > 0.0 and tall < 0.3, "the landing circle lies flat on the grass (%.2f cm high)" % tall)
	var tight := INF
	var steep := 0.0
	for e in m.plan.alive():
		tight = minf(tight, TrackPlan.tightest(m.plan.edges[e].pts))
		steep = maxf(steep, TrackPlan.steepest(m.plan.edges[e].up, m.plan.edges[e].len))
	ok(tight > 29.5 and steep < 0.045, "the line to it is neither too sharp nor too steep (%.1f cm, 1 in %d)" % [tight, roundi(1.0 / steep)])
	await _level_clear(m)
	# flying: over everything, and home again to where it stood
	m.evening = 0.001
	m.flying.run(0.01)
	for p in m.flying.planes.values():
		p.rest = 9999.0
	for i in 15 * 400:                       # any that went up by itself meanwhile comes home first
		if m.flying.busy == null and not m.flying.planes.values().any(func(p): return p.away):
			break
		m.flying.run(1.0 / 15.0)
	for plane in m.scenery.of("rapide") + m.scenery.of("autogiro") + m.scenery.of("tiger_moth"):
		var id: int = plane.id
		var kind: String = "%s at %d" % [plane.kind, plane.x]
		var was: Transform3D = m.flying.planes[id].node.transform
		var went: bool = m.flying.go(id)
		var p: Dictionary = m.flying.planes[id]
		var low := INF
		var hit := {}
		for q: Vector3 in p.path:
			var up: float = q.y - m.land.at(q.x, q.z)
			if q.y > 20.0:
				low = minf(low, up)
			if up < 7.0 and m.land.on_board(Vector2(q.x, q.z)):
				for i in m.scenery.items.values():
					var b: Array = m.scenery.KINDS[i.kind].box
					var l: Vector2 = m.scenery.local(i, Vector2(q.x, q.z))
					if i.id != id and not i.kind in ["weeds", "bush", "landing_circle", "sheep"] and not i.kind.begins_with("figure") and absf(l.x) < b[0] + 4.5 and l.y > b[1] - 4.5 and l.y < b[2] + 4.5:
						hit["%s %d,%d" % [i.kind, i.x, i.z]] = true
		ok(went and low > 10.0 and hit.is_empty(), "the %s goes up, and meets nothing on the ground %s" % [kind, hit.keys()])
		for i in 15 * 400:
			if not p.away:
				break
			m.flying.run(1.0 / 15.0)
		p.rest = 9999.0                      # and it stays down, or it might be up again when the next one is wanted
		ok(not p.away and p.node.transform.is_equal_approx(was), "and is put back where it stood (%d of %d)" % [p.d, p.path.size()])
	m.evening = 1.0
	ok(not m.flying.go(m.scenery.of("rapide")[0].id), "nobody flies at night")
	m.evening = 0.001
	# passengers are taken all over the railway, and crews can see every line from the first loop
	var home: Array = m.plan.nearest(Vector2(30, 46), 2.0)
	var reached := {}
	for way in m.crew._ways(home[1], home[2], 1) + m.crew._ways(home[1], home[2], -1):
		for h in way.hops:
			reached[h[0]] = true
	ok(reached.has(m.plan.nearest(Vector2(301, 36), 3.0)[1]), "crews on the first table see the line that leads off it")
	m.start_again("port")
	m.add_airfield()
	ok(m.land.boards.size() == 4 and m.engines.filter(func(e): return e.duty != "").size() == 4, "the airfield can be joined on to a harbour")
	m.start_again("elderwick")


## Downtown: the subway, the elevated line, the streetcars, the traffic, and the people.
func _downtown(m) -> void:
	m.start_again("harbour")
	var c = m.metro
	c.run(0.1)
	ok(m.land.boards.size() == TABLES and c.subway.size() == 2 and c.el.size() == 2 and c.trams.size() == 2 and c.cars.size() == 12 and c.folk.size() == 85, "two trains underground, two on the elevated line, two streetcars, and cars and people in the streets")
	var inside := {}
	for id in m.scenery.items:                     # nothing stands in another thing, in the road, or in the cutting
		var i: Dictionary = m.scenery.items[id]
		if m.land.table_at(Vector2(i.x, i.z)) != c.Downtown.PLACE or m.scenery.KINDS[i.kind].get("many", false):
			continue
		for q in c.trams + c.el:
			for k in range(0, int(q.long), 2):
				var p: Vector2 = q.spot(k)[0]
				var l: Vector2 = m.scenery.local(i, p)
				var b: Array = m.scenery.KINDS[i.kind].box
				if absf(l.x) < b[0] + 1.5 and l.y > b[1] - 1.5 and l.y < b[2] + 1.5:
					inside[i.kind] = Vector2(i.x, i.z)
		if m.scenery.place(i).origin.y < -0.1 and m.land.at(i.x, i.z) < -2.0 and i.x > 616.0:
			inside[i.kind + " fallen"] = Vector2(i.x, i.z)
	ok(inside.is_empty(), "nothing stands in the way of them %s" % [inside])
	# the main line, its station, and the street that comes in from the city
	var tight := INF
	var level := 0.0
	m.crew.run(0.1)
	var roads: Array = m.scenery.of("platform").filter(func(i): return i.name == c.Downtown.NAME)
	for e in m.plan.alive():
		if m.plan.edges[e].pts[-1].x > 620.0 or m.plan.edges[e].pts[0].x > 620.0:
			tight = minf(tight, TrackPlan.tightest(m.plan.edges[e].pts))
			for u in m.plan.edges[e].up:
				level = maxf(level, absf(u))
	ok(roads.size() == 2 and roads.all(func(i): return not m.crew.stops.get(i.id, {}).is_empty()) and tight > 29.5 and level < 0.1, "the main line comes into Mercer Street, two roads, neither sharp nor steep (%.1f cm)" % tight)
	var fouled := {}
	for id in m.scenery.items:
		var i: Dictionary = m.scenery.items[id]
		var spec: Dictionary = m.scenery.KINDS[i.kind]
		if m.land.table_at(Vector2(i.x, i.z)) != c.Downtown.PLACE or spec.get("many", false) or spec.get("over", false) or i.kind in ["platform", "signal"]:
			continue
		for x in range(645, 781, 2):
			for z in c.Downtown.RAILS:
				var l: Vector2 = m.scenery.local(i, Vector2(x, z))
				if absf(l.x) < spec.box[0] + 1.6 and l.y > spec.box[1] - 1.6 and l.y < spec.box[2] + 1.6:
					fouled[i.kind] = Vector2(i.x, i.z)
	ok(fouled.is_empty(), "and nothing stands on it %s" % [fouled])
	ok(m.scenery.lanes().any(func(l): return m.scenery.Roads.is_loop(l) and l[0].x > 395.0 and l[0].x < 621.0 and l[0].y > 140.0), "the city's streets meet, where the avenue begins")
	var stops := {}
	var was := {}
	var jump := 0.0
	var near := INF
	var bump := INF
	var out := 0.0
	for k in 15 * 300:
		for q in c.subway + c.el + c.trams:
			was[q] = q.engine.position
		c.run(1.0 / 15.0)
		for q in c.subway + c.el + c.trams:
			jump = maxf(jump, was[q].distance_to(q.engine.position))
			if q.here >= 0 and q.held < 0.1:
				stops[q] = stops.get(q, 0) + 1
			if q.ahead != q:
				near = minf(near, fposmod(q.ahead.at - q.ahead.long_train - q.at, q.long))
		for a in c.cars:
			for b in c.trams:
				for e in [-5.0, 0.0, 5.0]:
					var p: Vector3 = b.engine.to_global(Vector3(e, 0, 0))
					if a.node.visible:
						bump = minf(bump, a.node.to_local(p).abs().x - a.size + maxf(a.node.to_local(p).abs().z - 2.4, 0.0) * 9.0)
			for b in c.cars:
				if a != b and a.lane == b.lane and a.node.visible and b.node.visible:
					out = maxf(out, minf(a.size + b.size - a.node.position.distance_to(b.node.position), a.size + b.size - absf(a.at - b.at)))
	ok(stops.size() == 6 and stops.values().min() >= 2, "each of them goes round, stopping as it goes %s" % [stops.values()])
	ok(jump < 1.3 and near > 2.0 and out < 1.0 and bump > -0.5, "none of them jumps (%.2f cm), runs into the next (%.1f), or into a car (%.1f, %.1f)" % [jump, near, bump, out])
	ok(c.boarded >= 10, "%d people got on the subway in five minutes" % c.boarded)
	for kind in ["mercer_station", "picture_palace", "fire_hydrant", "hotdog_cart", "subway_entrance", "office_block"]:
		var i: Dictionary = m.scenery.of(kind)[0]
		m.stories.run(0.1)
		m.stories.click(i.id)
		ok(m.stories.acts[i.id].t == 0.0, "there is something to see at the %s" % kind)
		for k in 15 * 45:
			m.stories.run(1.0 / 15.0)
		ok(m.stories.acts[i.id].t < 0.0, "and it comes to an end")
	var saved: Dictionary = bytes_to_var(var_to_bytes(m.to_dict()))
	m.start_again("port")
	m.add_downtown()
	ok(m.land.boards.size() == 3, "downtown needs the city")
	m.add_city()
	m.add_downtown()
	c.look = 0.0
	c.run(0.1)
	ok(m.land.boards.size() == 5 and c.root != null, "and is joined on to it")
	m.start_again("bare")
	c.look = 0.0
	c.run(0.1)
	ok(c.root == null and c.subway.is_empty(), "there are no trains without it")
	m.from_dict(saved)
	c.look = 0.0
	c.run(0.1)
	ok(c.root != null and m.scenery.of("tower_deco").size() == 1, "and it is all saved")
	# the player drives them
	for q in [c.subway[0], c.el[0], c.trams[0]]:
		c.take(q)
		c.doors(false)
		for k in 120: c.glide(DT)
		c.handle("Regulator", 3)
		for k in 120: c.glide(DT)
		var moving: bool = q.speed > 1.0
		c.doors(true)
		moving = moving and not q.wide
		q.look_ahead(40.0)                         # one that there is still room to stop for
		var goal: int = q.next
		var there: float = q.run_far + fposmod(q.marks[goal][0] - q.at, q.long)
		for k in 60 * 90:
			var gap: float = there - q.run_far
			if q.speed * q.speed / (2.0 * (q.BRAKE + 0.1 + 0.008 * q.speed)) + q.speed * 0.5 - 0.1 >= gap:
				c.handle("Regulator", 0)
				c.handle("Brake", 2)
			c.glide(DT)
			if k % 4 == 0: c.run(DT * 4.0)
			if q.speed == 0.0 and gap < 3.0: break
			if q.speed == 0.0 and not q.tripped:      # held by a train or the gates: on again when it can
				c.handle("Brake", 0)
				c.handle("Regulator", 3)
		c.doors(true)
		for k in 90: c.glide(DT)
		ok(moving and q.here == goal and q.open == 1.0 and c.panel.visible, "the %s can be driven to its next stop, and the doors open there and not before" % q.title.to_lower())
		c.hand_back()
		for k in 15 * 120:
			c.run(1.0 / 15.0)
			if q.here >= 0 and q.here != goal: break
		ok(c.driving == null and not c.panel.visible and q.here >= 0 and q.here != goal, "its crew takes it on from there")
	c.take(c.subway[0])
	c.doors(false)
	for k in 120: c.glide(DT)
	c.handle("Regulator", 3)
	var closest := INF
	for k in 60 * 60:                              # the one ahead stays where it is
		c.glide(DT)
		closest = minf(closest, c.subway[0].room_ahead())
	ok(closest > 0.0 and c.subway[0].speed == 0.0, "the trip stop keeps it out of the train ahead (%.1f cm to spare)" % closest)
	m.choose(m.current)
	ok(c.driving == null, "choosing an engine gives it back to its crew")


## The container dock: its line, the cranes and tractors, and boxes taken to the city by train.
func _dock(m) -> void:
	m.start_again("harbour")
	var d = m.dockers
	var tight := INF
	var steep := 0.0
	for e in m.plan.alive():
		tight = minf(tight, TrackPlan.tightest(m.plan.edges[e].pts))
		steep = maxf(steep, TrackPlan.steepest(m.plan.edges[e].up, m.plan.edges[e].len))
	ok(m.land.boards.size() == TABLES and tight > 29.5 and steep < 0.045, "the line to the dock is neither too sharp nor too steep (%.1f cm, 1 in %d)" % [tight, roundi(1.0 / steep)])
	await _level_clear(m)
	d._look()
	ok(d.cranes.size() == 2 and d.gantry != null and d.tractors.size() == 3 and d.hold.size() == 36 and d.yard.size() == 20, "three cranes, three tractors and a ship are at work")
	var all: int = d.boxes.size()
	var near := INF
	var jump := 0.0
	var close := INF
	for i in 15 * 900:
		var was: Array = d.cranes.map(func(c): return c.spreader.position)
		d.run(1.0 / 15.0)
		near = minf(near, absf(d.cranes[0].at.x - d.cranes[1].at.x))
		for k in 2:
			jump = maxf(jump, was[k].distance_to(d.cranes[k].spreader.position))
		for a in d.tractors:
			for b in d.tractors:
				if a != b:
					close = minf(close, fposmod(a.s - b.s, d.along[-1]))
	var kept := {}
	for c in d.yard + d.hold:
		for b in c.stack:
			kept[b] = true
	for x in d.tractors:
		if x.box >= 0:
			kept[x.box] = true
	for c in d.cranes + [d.gantry]:
		if c.held >= 0:
			kept[c.held] = true
	ok(d.done >= 20 and d.boxes.size() == all and kept.size() == all, "%d boxes go between ship and yard in a quarter of an hour, and all %d are still there (%d)" % [d.done, all, kept.size()])
	ok(near > 20.0 and close > 17.0 and jump < 1.2, "the cranes keep apart (%.1f cm), and so do the tractors (%.1f), and nothing jumps (%.2f)" % [near, close, jump])
	# the train, to the city
	var j = m.jobs
	var e = m.engines.filter(func(x): return x.kind == "port_diesel")[0]
	var t = e.train
	var yard: Dictionary = m.scenery.of("yard_crane")[0]
	var depot: Dictionary = m.scenery.of("reach_stacker")[0]
	var s: Array = t.end_at(true)
	lay(m, [[t.cars.duplicate(), s[0], s[2], s[1] if s[2] > 0 else m.plan.edges[s[0]].len - s[1]]])       # by itself on the line: how long it waits for others is another matter
	t = e.train
	e.crew = true
	j.reset()
	j.next_call = 99999.0
	m.crew.forget()
	# only there: on the way back with boxes it can shuttle to and fro, which is for when the routing is gone over
	for way in [[yard, depot]]:
		j.calls = [{"id": 70, "cargo": "boxes", "from": way[0].id, "to": way[1].id, "n": 2, "loaded": 0, "done": 0}]
		var took := 0
		for i in 60 * 700:
			m.crew.run(DT)
			m.railway.step(DT)
			m._pose_all()
			if i % 4 == 0:
				d.run(4.0 * DT)
				j.run(4.0 * DT)
			took = i / 60
			if j.calls.is_empty():
				break
		ok(j.calls.is_empty(), "two boxes go from the %s to the %s in %d s" % [j.title(way[0].id), j.title(way[1].id), took])
	for kind in ["container_ship", "tug", "customs", "reach_stacker"]:
		var i: Dictionary = m.scenery.of(kind)[0]
		m.stories.run(0.1)
		m.stories.click(i.id)
		ok(m.stories.acts[i.id].t == 0.0, "there is something to see at the %s" % kind)
		for k in 15 * 26:
			m.stories.run(1.0 / 15.0)
			d.run(1.0 / 15.0)
		ok(m.stories.acts[i.id].t < 0.0, "and it comes to an end")
	# joined on to what is there already, in either order
	m.start_again("bare")
	m.add_docks()
	ok(m.land.boards.size() == 1, "the dock needs the harbour")
	m.start_again("port")
	m.add_docks()
	m.add_coast()
	d._look()
	ok(m.land.boards.size() == 5 and d.gantry != null and m.railway.trains.size() == 5, "and is joined on to it, and the coast to that")
	var saved: Dictionary = bytes_to_var(var_to_bytes(m.to_dict()))
	m.start_again("bare")
	d._look()
	ok(d.gantry == null and d.boxes.is_empty(), "there are no cranes without it")
	m.from_dict(saved)
	d._look()
	ok(d.gantry != null and m.engines.any(func(x): return x.duty == "boxes" and x.home != Vector2.INF), "it is all saved")


## The quarry: its line, its own little railway, the shovel, the ramp, blasting, and stone carried away.
func _quarry(m) -> void:
	for row in [[m.quarrymen.LOOP, m.quarrymen.ROUND]]:
		var ring: PackedVector2Array = m.quarrymen.Narrow.rounded(row[0], row[1])
		var back := 0
		var on := Vector2.ZERO
		for i in ring.size() - 1:
			var d: Vector2 = ring[i + 1] - ring[i]
			if d.length() > 0.001:
				back += int(on.dot(d) < 0.0)
				on = d
		ok(back == 0 and ring[0].distance_to(ring[-1]) < 0.01, "the little railway's track meets without running back over itself")
	m.start_again("harbour")
	var q = m.quarrymen
	var tight := INF
	var steep := 0.0
	for e in m.plan.alive():
		tight = minf(tight, TrackPlan.tightest(m.plan.edges[e].pts))
		steep = maxf(steep, TrackPlan.steepest(m.plan.edges[e].up, m.plan.edges[e].len))
	ok(m.land.boards.size() == TABLES and tight > 29.5 and steep < 0.045, "the line to the quarry is neither too sharp nor too steep (%.1f cm, 1 in %d)" % [tight, roundi(1.0 / steep)])
	await _level_clear(m)
	q._look()
	var t = q.train
	ok(t != null and t.wagons.size() == 6 and q.ramp.cars.size() == 2 and q.men.size() == 5, "the little train, the ramp and the masons are at work")
	var bad := 0.0
	var inside := {}
	for k in int(t.long * 2.0):              # it stands on the ground all the way round, and nothing is in its way
		var p: Vector2 = t.spot(k * 0.5)[0]
		bad = maxf(bad, absf(m.land.at(p.x, p.y) - t.level))
		var id: int = m.scenery.under(p, 0.8)
		if id >= 0 and m.scenery.items[id].kind != "crusher":
			inside[m.scenery.items[id].kind] = true
	ok(bad < 0.35 and inside.is_empty(), "the little railway lies on the quarry floor (within %.2f cm), clear of everything %s" % [bad, inside.keys()])
	var sunk: Array = m.scenery.items.values().filter(func(i): return m.land.table_at(Vector2(i.x, i.z)) == q.Quarry.PLACE and i.kind != "crusher" and m.scenery.place(i).origin.y < m.land.at(i.x, i.z) - 0.5).map(func(i): return i.kind)
	ok(sunk.is_empty(), "nothing in the quarry is buried %s" % [sunk])
	var emptied := 0
	var loaded := 0
	var full: Array = q.filled.duplicate()
	var gap := 0.0
	for i in 60 * 260:
		q.glide(DT)
		if i % 4 == 0:
			q.run(4.0 * DT)
			gap = maxf(gap, absf(q.ramp.cars[0][0].position.z + q.ramp.cars[1][0].position.z - 2.0 * (q.Quarry.FOOT + q.Quarry.HEAD - 0.2) / 2.0))
		for k in 6:
			if full[k] != q.filled[k]:
				loaded += 1 if q.filled[k] else 0
				emptied += 0 if q.filled[k] else 1
				full[k] = q.filled[k]
	ok(emptied >= 12 and loaded >= 12, "it goes round and round: %d skips tipped and %d filled in four minutes" % [emptied, loaded])
	ok(gap < 0.05, "one wagon on the ramp goes down as the other comes up")
	q.due = 9999.0
	q.blast = -1.0
	ok(q.fire() and not q.fire(), "a blast is let off once at a time")
	for i in 60 * 7:
		q.run(DT)
	ok(q.fallen != null, "and brings some rock down")
	for i in 60 * 90:
		q.run(DT)
	ok(q.fallen == null, "which is cleared away")
	# stone goes from the mill to the merchant
	var j = m.jobs
	var saddle = m.engines.filter(func(e): return e.number == 7)[0]
	var mill: Dictionary = m.scenery.of("crusher")[0]
	var buyer: Dictionary = m.scenery.of("merchant").filter(func(i): return i.x > 400.0)[0]
	var cars: Array = saddle.train.cars.duplicate()
	var road: Array = m.plan.nearest(Vector2(500, -78), 1.0)
	lay(m, [[cars, road[1], 1, road[2]]])
	j.reset()
	j.next_call = 99999.0
	j.calls = [{"id": 5, "cargo": "stone", "from": mill.id, "to": buyer.id, "n": 2, "loaded": 0, "done": 0}]
	m.crew.forget()
	saddle.crew = true
	saddle.water = 1.0
	var took := 0
	for i in 60 * 900:
		m.crew.run(DT)
		m.railway.step(DT)
		m._pose_all()
		j.run(DT)
		saddle.water = 1.0
		took = i / 60
		if j.calls.is_empty():
			break
	ok(j.calls.is_empty(), "a crew carries two wagons of granite from the mill to the city, in %d s" % took)
	# joined on to what is there already, or not at all
	m.start_again("port")
	m.add_quarry()
	ok(m.land.boards.size() == 3, "the quarry needs the airfield line")
	m.add_airfield()
	m.add_quarry()
	q._look()
	ok(m.land.boards.size() == 5 and q.open(), "and can be joined on to it")
	m.scenery.remove(m.scenery.of("crusher")[0].id)
	q._look()
	ok(q.train == null, "without the mill there is no little railway")
	m.start_again("elderwick")
	q._look()
	ok(q.train == null and not q.near_rails(Vector2(500, -93.8), 2.0), "nor anywhere else")


## The forest: its line, the loggers' railway and all they do, and timber for the goods trains.
func _forest(m) -> void:
	m.start_again("harbour")
	var l = m.loggers
	var F = l.Forest
	await _level_clear(m)
	l._look()
	ok(F.PLACE in m.land.boards and l.train != null and l.train.wagons.size() == 4 and l.train.trucks.size() == 10, "the loggers' train is at work, each car on two trucks")
	# two ways round between the same two places, so that one train can go by the other
	var a: Array = m.plan.nearest(Vector2(-30, F.LINE), 0.5)
	var b: Array = m.plan.nearest(Vector2(-30, F.JOIN), 0.5)
	ok(not a.is_empty() and not b.is_empty() and a[1] != b[1], "the line through the woods leaves Elderwick and comes back to it")
	var t = l.train
	var high := 0.0
	var low := 0.0
	var steep := 0.0
	var inside := {}
	for k in int(t.long * 2.0):
		var s: Array = t.spot(k * 0.5)
		var on: float = m.land.at(s[0].x, s[0].y)
		high = maxf(high, on - s[2])
		if F.off_gully(s[0]) > 9.0:
			low = maxf(low, s[2] - on)
		steep = maxf(steep, absf(t.spot(k * 0.5 + 0.5)[2] - s[2]) / 0.5)
		var id: int = m.scenery.under(s[0], 0.9)
		if id >= 0:
			inside[m.scenery.items[id].kind] = true
	ok(high < 0.1 and low < 0.9 and inside.is_empty(), "its track is never buried (%.2f) nor in the air (%.2f) but where there are trestles, and nothing stands on it %s" % [high, low, inside.keys()])
	ok(steep < 0.1, "nor is it too steep for a geared engine (1 in %d)" % roundi(1.0 / steep))
	var sunk: Array = m.scenery.items.values().filter(func(i): return m.land.table_at(Vector2(i.x, i.z)) == F.PLACE and i.kind != "sawmill" and i.kind != "rowing_boat" and m.scenery.place(i).origin.y < m.land.at(i.x, i.z) - 0.5).map(func(i): return i.kind)
	ok(sunk.is_empty(), "nothing in the forest is buried %s" % [sunk])
	var firs: int = m.scenery.items.values().filter(func(i): return i.kind == "tree6").size()
	ok(firs > 350, "and it is a forest: %d spruces" % firs)
	var loads := 0
	var dumps := 0
	var full: Array = l.load_of.map(func(w): return w.visible)
	var dry := true
	var sawn := 0
	var was := -1.0
	for i in 60 * 260:
		l.glide(DT)
		if i % 4 == 0:
			l.run(4.0 * DT)
			for k in 4:
				if full[k] != l.load_of[k].visible:
					full[k] = l.load_of[k].visible
					loads += 1 if full[k] else 0
					dumps += 0 if full[k] else 1
			for p in l.pond:
				dry = dry and m.land.at(p.at.x, p.at.y) < -0.3
			if l.climbing < 0.0 and was >= 0.0:
				sawn += 1
			was = l.climbing
	ok(loads >= 4 and dumps >= 4, "it goes round and round: %d cars loaded and %d emptied in four minutes" % [loads, dumps])
	ok(dry and l.pond.size() > 4 and l.pond.size() <= l.MOST, "%d logs float in the pond, none of them up the bank" % l.pond.size())
	ok(sawn >= 3, "and %d have gone up to the saw" % sawn)
	# timber goes from the mill to whoever wants it
	var j = m.jobs
	var shunter = m.engines.filter(func(e): return e.number == 4)[0]
	var mill: Dictionary = m.scenery.of("sawmill")[0]
	var buyer: Dictionary = m.scenery.of("colliery")[0]
	var cars: Array = shunter.train.cars.duplicate()
	ok(cars.filter(func(c): return c.kind == "timber_wagon").size() == 2, "the shunter has two timber wagons")
	var road: Array = m.plan.nearest(Vector2(-52, F.LINE + 0.1), 2.0)
	lay(m, [[cars, road[1], 1 if m.plan.heading(road[1], road[2]).x > 0.0 else -1, road[2]]])
	j.reset()
	j.next_call = 99999.0
	j.calls = [{"id": 5, "cargo": "timber", "from": mill.id, "to": buyer.id, "n": 2, "loaded": 0, "done": 0}]
	m.crew.forget()
	shunter.crew = true
	var took := 0
	for i in 60 * 900:
		m.crew.run(DT)
		m.railway.step(DT)
		m._pose_all()
		j.run(DT)
		took = i / 60
		if j.calls.is_empty():
			break
	ok(j.calls.is_empty(), "a crew carries two wagons of timber from the sawmill to the colliery, in %d s" % took)
	# by itself, on to the first table
	m.start_again("bare")
	var boards: int = m.land.boards.size()
	m.add_forest()
	ok(m.land.boards.size() == boards, "where there is no line to join, no forest is added")
	m.start_again("elderwick")
	var before: int = m.scenery.items.size()
	m.add_forest()
	l._look()
	ok(m.land.boards.size() == 2 and m.scenery.of("sawmill").size() == 1 and l.train != null and m.scenery.items.size() > before, "but it joins on to Elderwick by itself")
	m.add_forest()
	ok(m.land.boards.size() == 2, "and only once")
	var saved = m.to_dict()
	m.from_dict(saved)
	l._look()
	ok(m.scenery.of("sawmill").size() == 1 and l.train != null, "and is there again when the layout is loaded")


## The fair: its line and station, the rides and stalls, and the people who go round them.
const RIDES := ["garden_palace", "garden_fountain", "peacock_theatre", "pagoda", "coaster", "dragon_boat", "gallopers", "helter_skelter", "big_wheel", "chair_o_planes", "swing_boats", "punch_and_judy", "fair_organ"]
const STALLS := ["dodgems", "coconut_shy", "hoopla", "shooting_gallery", "striker", "showmans_engine"]      # and these are only in the catalogue

func _fair(m) -> void:
	m.start_again("harbour")
	var F = m.Fair
	await _level_clear(m)
	ok(F.PLACE in m.land.boards and RIDES.all(func(k): return not m.scenery.of(k).is_empty()), "the gardens are on the railway, with all %d things to see" % RIDES.size())
	var a: Array = m.plan.nearest(Vector2(-250, F.SOUTH), 0.5)
	var b: Array = m.plan.nearest(Vector2(-250, -F.SOUTH), 0.5)
	ok(not a.is_empty() and not b.is_empty() and m.scenery.items.values().any(func(i): return i.kind == "halt" and absf(i.x + 250.0) < 1.0), "their line goes right round them, with a station on it")
	var inside := {}
	var pts: PackedVector2Array = F.line()
	for i in range(0, pts.size(), 2):
		var id: int = m.scenery.under(pts[i], 1.5)
		if id >= 0 and m.scenery.items[id].kind != "turntable":      # a round pit, whose corners are not there
			inside[m.scenery.items[id].kind] = true
	ok(inside.is_empty(), "nothing stands on the rails %s" % [inside.keys()])
	var sunk: Array = m.scenery.items.values().filter(func(i): return m.land.table_at(Vector2(i.x, i.z)) == F.PLACE and i.kind != "dragon_boat" and absf(m.scenery.place(i).origin.y - m.land.at(i.x, i.z)) > 0.6).map(func(i): return i.kind)
	ok(sunk.is_empty(), "and nothing is buried, or up in the air %s" % [sunk])
	# everything does its turn, and is finished in a while
	var s = m.stories
	for k in STALLS:
		m.scenery.add(k, -60.0 + 20.0 * STALLS.find(k), 0.0, 0.0)
	s.run(DT)
	var ids := {}
	for k in RIDES + STALLS:
		ids[k] = m.scenery.of(k)[0].id
		s.click(ids[k])
	var began: bool = ids.values().all(func(id): return s.acts[id].t >= 0.0)
	var out := 0
	var apart := 9.0
	var dry := 0
	var laps := 0
	var was_out := 0.0
	for i in 15 * 90:
		s.run(1.0 / 15.0)
		m.fairfolk.run(1.0 / 15.0)
		for c in s.acts[ids.dodgems].cars:
			out += int(absf(c.at.x) > 7.6 or absf(c.at.y) > 4.45)
			for d in s.acts[ids.dodgems].cars:
				if c != d:
					apart = minf(apart, c.at.distance_to(d.at))
		for boat in m.scenery.of("dragon_boat"):
			var at: Vector2 = s.acts[boat.id].at
			dry += int(m.land.at(at.x, at.y) > m.land.water(F.PLACE) - 0.3)
		var x: float = s.acts[ids.coaster].out
		laps += int(x < was_out - 50.0)
		was_out = x
	ok(began and ids.values().all(func(id): return s.acts[id].t < 0.0), "each of them does its turn when clicked, and is over in a minute and a half")
	ok(out == 0 and apart > 0.9, "the dodgems keep to their floor, and bump without going through each other (%.1f cm)" % apart)
	ok(dry == 0, "the dragon boats keep to the lake")
	ok(laps >= 1, "and the switchback goes round and comes home (%d)" % laps)
	for k in STALLS:
		m.scenery.remove(ids[k])
	# people walk between the stalls, never through them
	var through := {}
	var walked := 0
	var was: Array = m.fairfolk.folk.map(func(p): return p.at)
	for i in 15 * 120:
		m.fairfolk.run(1.0 / 15.0)
		if i % 15 == 0:
			for p in m.fairfolk.folk:
				var id: int = m.scenery.under(p.at, 0.0)
				if id >= 0 and m.scenery.KINDS[m.scenery.items[id].kind].has("round") and p.at.distance_to(Vector2(m.scenery.items[id].x, m.scenery.items[id].z)) > m.scenery.KINDS[m.scenery.items[id].kind].box[0]:
					continue                    # past the corner of its box, but outside the thing itself
				if id >= 0 and m.scenery.items[id].kind in RIDES + ["toffee_stall", "bandstand"]:
					through[m.scenery.items[id].kind] = through.get(m.scenery.items[id].kind, 0) + 1
	for k in was.size():
		walked += int(was[k].distance_to(m.fairfolk.folk[k].at) > 3.0)
	ok(was.size() > 60 and walked > 30, "%d people are in the gardens, and %d of them have gone to see something else" % [was.size(), walked])
	ok(through.is_empty(), "walking round things and not through them %s" % [through])
	# legs and arms go when somebody does, and stop when they do; an arm with something in its hand keeps still
	var walker := Node3D.new()
	m.add_child(walker)
	m._put("railwayman", Vector3.ZERO, 0.0, walker)
	var arm: Node3D = m._put("arm", Vector3(0, 1.42, 0.2), 0.0, walker)
	var legs: MeshInstance3D = walker.find_children("Figure*", "MeshInstance3D", true, false)[0]
	var sleeve: MeshInstance3D = arm.find_children("Arm*", "MeshInstance3D", true, false)[0]
	var seen := []
	for laden in [0.0, 1.0]:
		arm.rotation.z = laden
		for i in 30:
			walker.position.x += 0.2
			m.gait.run(1.0 / 15.0)
		seen.append([legs.get_instance_shader_parameter("gait").y, sleeve.get_instance_shader_parameter("gait").y])
	for i in 15:
		m.gait.run(1.0 / 15.0)
	ok(seen[0][0] > 0.3 and seen[0][1] > 0.3 and seen[1][0] < -0.3 and seen[1][1] == 0.0 and absf(legs.get_instance_shader_parameter("gait").y) < 0.01, "people swing their arms and legs as they walk, keep a laden arm still, and stand when they stop %s" % [seen])
	walker.free()
	# by itself, on to the first table
	m.start_again("bare")
	var boards: int = m.land.boards.size()
	m.add_fair()
	ok(m.land.boards.size() == boards, "where there is no line to join, no gardens are laid out")
	m.start_again("elderwick")
	m.add_fair()
	m.add_fair()
	ok(m.land.boards.size() == 2 and m.scenery.of("gallopers").size() == 1, "but it joins on to Elderwick by itself, once")
	m.from_dict(m.to_dict())
	m.stories.run(DT)
	m.fairfolk.run(DT)
	ok(m.scenery.of("gallopers").size() == 1 and m.fairfolk.folk.size() > 60, "and is there again when the layout is loaded")



## The gardens as a blueprint: set down anywhere, more than once, with a line that joins whatever is near.
func _blueprint(m) -> void:
	m.start_again("bare")
	var F = m.Fair
	var b = m.builder
	b.set_open(true)
	b.pick("table")
	b._choose_land("fair")
	var hold := func(p: Vector2, turn: float) -> String:
		b.under = p
		b.place_turn = turn
		b.place_still = 0.0
		b._show_place(0.1)
		b._show_place(0.3)
		return b.place_why
	ok(hold.call(Vector2(0, 0), 0.0) != "" and hold.call(Vector2(-700, 0), 0.0) != "", "gardens cannot stand on the track, nor away from the land")
	var track: int = m.plan.alive().size()
	ok(hold.call(Vector2(-280, 0), 0.0) == "" and b.ribbon.mesh != null, "held near the edge they come up against it, and show where their line would join")
	b._set_place()
	ok(m.land.sites.size() == 1 and m.land.sites[0].joined == 2 and m.plan.open_ends().is_empty(), "set down there, their line joins the railway both ways")
	var at: Transform2D = m.land.sites[0].at
	_look_over(m, at, "the first gardens")
	# the train finds its own way there and back
	var halt: Dictionary = m.scenery.of("halt").filter(func(i): return i.name == "MERRYMEAD")[0]
	var there := -1
	var back := -1
	var t = m.engines[0].train
	m.engines[0].crew = true
	for i in 60 * 900:
		m.crew.run(DT)
		m.railway.step(DT)
		m._pose_all()
		m.jobs.run(DT)
		if i % 30 == 0:
			var near: bool = t.cars.any(func(c): return Vector2(c.body.global_position.x, c.body.global_position.z).distance_to(Vector2(halt.x, halt.z)) < 14.0)
			if there < 0 and near and absf(t.speed) < 0.05:
				there = i / 60
			if there >= 0 and t.cars.all(func(c): return not m.land.claimed(Vector2(c.body.global_position.x, c.body.global_position.z))):
				back = i / 60
				break
	ok(there >= 0 and back > there and not m.railway.is_wrecked(), "a train calls at their station by itself, and goes home again (%d and %d s)" % [there, back])
	# a second one, turned
	b.pick("table")
	b._choose_land("fair")
	var why: String = hold.call(Vector2(40, -230), PI / 2.0)
	b._set_place()
	ok(why == "" and m.land.sites.size() == 2 and m.scenery.of("gallopers").size() == 2, "a second set goes down beside them, turned %s" % why)
	_look_over(m, m.land.sites[-1].at, "the second")
	var names: Array = m.scenery.of("halt").map(func(i): return i.name)
	ok(names.size() == 3 and names.all(func(n): return names.count(n) == 1), "each has a station with a name of its own %s" % [names])
	for i in 15 * 40:
		m.fairfolk.run(1.0 / 15.0)
		m.stories.run(1.0 / 15.0)
	ok(m.fairfolk.folk.size() > 150 and m.fairfolk.folk.all(func(p): return m.land.inside(m.land.sites[p.garden], p.at) > 0.0), "people walk about in both")
	ok(m.scenery.of("dragon_boat").all(func(i): return m.land.is_wet(m.stories.acts[i.id].at)), "and the boats keep to the lakes")
	# nobody cuts a piece out of them
	var op := {"what": "outline", "items": [], "ids": [], "grew": false}
	ok(m.Outline.cut(m, PackedVector2Array([at * Vector2(-366, 0)]), 10.0, op) != "" and m.land.on_board(at * Vector2(-360, 0)), "their ground cannot be cut away")
	ok(hold.call(at * F.MIDDLE, 0.0) != "", "nor can others be set down on top of them")
	# saving, loading and undoing
	var sum := hash(m.land.base)
	m.from_dict(bytes_to_var(var_to_bytes(m.to_dict())))
	m.fairfolk.run(DT)
	ok(m.land.sites.size() == 2 and hash(m.land.base) == sum and m.fairfolk.folk.size() > 150, "both are there again when the layout is loaded")
	b.undo()
	ok(m.land.sites.size() == 1 and m.scenery.of("gallopers").size() == 1, "undoing takes the second away")
	m.start_again("bare")
	b.pick("table")
	b._choose_land("fair")
	hold.call(Vector2(-280, 0), 0.0)
	var things: int = m.scenery.items.size()
	b._set_place()
	b.undo()
	ok(m.land.sites.is_empty() and m.land.boards.size() == 1 and m.scenery.items.size() == things and m.plan.alive().size() == track, "and a bare board is as bare as it was")
	# beside Elderwick there is a spot that was made for them
	m.start_again("elderwick")
	b.pick("table")
	b._choose_land("fair")
	hold.call(F.MIDDLE + Vector2(10, 6), 0.0)
	b._set_place()
	ok(m.land.sites.is_empty() and F.PLACE in m.land.boards, "west of Elderwick they join the village road and the bend, as they always have")
	b.set_open(false)


func _look_over(m, at: Transform2D, what: String) -> void:
	var on_rails := {}
	for e in m.plan.alive():
		var pts: PackedVector2Array = m.plan.edges[e].pts
		for n in range(0, pts.size(), 4):
			if not m.land.claimed(pts[n]):
				continue
			var id: int = m.scenery.under(pts[n], 1.5)
			if id >= 0:
				on_rails[m.scenery.items[id].kind] = true
	var buried := {}
	for i in m.scenery.items.values():
		if m.land.claimed(Vector2(i.x, i.z)) and i.kind != "dragon_boat" and absf(m.scenery.place(i).origin.y - m.land.at(i.x, i.z)) > 0.6:
			buried[i.kind] = true
	ok(on_rails.is_empty() and buried.is_empty(), "nothing in %s stands on the rails %s, or is buried %s" % [what, on_rails.keys(), buried.keys()])
	ok(m.land.is_wet(at * m.Fair.LAKE) and not m.land.is_wet(at * Vector2(-250, 30)), "and there is water in the lake, and only there")


## The great station: four platforms that are all one place, and five trains that can find their way to it.
func _city(m) -> void:
	m.start_again("harbour")
	var plan = m.plan
	var faces: Array = m.scenery.of("platform").filter(func(i): return i.name == "WESTERMERE")
	ok(m.land.boards.size() == TABLES and m.railway.trains.size() == TRAINS and faces.size() == 4, "the city has a table of its own, and a train waiting")
	ok(faces.all(func(i): return m.jobs.head(i) == faces[0].id and i.name == "WESTERMERE"), "its four platforms are one station")
	var tight := INF
	var steep := 0.0
	for e in plan.alive():
		tight = minf(tight, TrackPlan.tightest(plan.edges[e].pts))
		steep = maxf(steep, TrackPlan.steepest(plan.edges[e].up, plan.edges[e].len))
	ok(tight > 29.5 and steep < 0.045, "the way there is neither too sharp nor too steep (%.1f cm, 1 in %d)" % [tight, roundi(1.0 / steep)])
	await _level_clear(m)
	# somebody for the city gets off at whichever platform the train comes to
	var k: Vector2 = Vector2(531, 106.9)
	var hit: Array = plan.nearest(k, 1.0)
	var train = m.railway.trains[0]
	passenger = train.cars.duplicate()
	lay(m, [[passenger, hit[1], 1, hit[2] + 18.0]])
	m.jobs.reset()
	passenger[1].riders = {faces[0].id: 2}
	m.people.reset()
	var off := false
	for i in 60 * 30:
		m._props(DT)
		m.jobs.run(0.0)
		off = off or m.jobs._count(passenger[1].riders) == 0
	ok(off and m.jobs.carried == 2, "people for the city get off at any platform")
	# on to a harbour that is there already
	m.start_again("port")
	m.add_city()
	ok(m.land.boards.size() == 4 and m.railway.trains.size() == 5, "the city can be joined on to a harbour")
	m.start_again("elderwick")
	m.add_city()
	ok(m.land.boards.size() == 1, "but not to a layout without one")


## The mountain: the climb to the top station, and what comes down it.
func _mountain(m) -> void:
	m.start_again("port")
	m.add_mountain()
	var plan = m.plan
	var land = m.land
	ok(land.boards.size() == 4 and m.railway.trains.size() == 5 and m.alpine.alps(), "the mountain joins on to the line by the mill")
	var foot: Dictionary = m.scenery.items.values().filter(func(i): return i.name == "FELLFOOT")[0]
	var head: Dictionary = m.scenery.items.values().filter(func(i): return i.name == "STORMFELL")[0]
	ok(head.y - foot.y > 24.0, "the top station is %.1f cm above the village" % (head.y - foot.y))
	var hit: Array = plan.nearest(Vector2(160, -80), 1.0, 1 << 30, -1, -5.8)
	var e: int = hit[1]
	var edge: Dictionary = plan.edges[e]
	ok(TrackPlan.tightest(edge.pts) > 29.5 and TrackPlan.steepest(edge.up, edge.len) < 0.043, "the climb is neither too sharp nor too steep (1 in %d)" % roundi(1.0 / TrackPlan.steepest(edge.up, edge.len)))
	var gap := INF                            # where it goes over itself, outside and in the dark
	for i in range(0, edge.pts.size(), 8):
		for j in range(i + 240, edge.pts.size(), 8):
			if edge.pts[i].distance_to(edge.pts[j]) < 2.0:
				gap = minf(gap, absf(edge.up[i] - edge.up[j]))
	ok(gap > TrackPlan.CLEARANCE and gap < 20.0 and Tunnels.stretches(edge).size() == 2, "it crosses over itself with %.1f cm to spare, and is twice inside the mountain" % gap)
	await _level_clear(m)
	# a crew takes a train to the top and brings it down again
	for t in m.railway.trains.duplicate():
		if t.cars[0].number != 63:
			m.railway.trains.erase(t)
	var t = m.railway.trains[0]
	t.cars[0].crew = true
	var top := 0
	var down := 0
	m.crew.run(DT)
	for i in m.jobs.places("station"):           # the two on the mountain have waited longest
		if not m.jobs.head(i) in [m.jobs.head(head), m.jobs.head(foot)]:
			m.crew.called[m.jobs.head(i)] = 2000.0
	for i in 60 * 330:
		m.crew.run(DT)
		m.railway.step(DT)
		m._pose_all()
		if i % 4 == 0:
			m.guards.run(DT * 4)
			m.jobs.run(DT * 4)
			m.supply.run(DT * 4)
			m.people.run(DT * 4)
		if top == 0 and m.jobs.at(t.cars[1], head) and absf(t.speed) < 0.05:
			top = i / 60
		if top > 0 and down == 0 and m.jobs.at(t.cars[1], foot) and absf(t.speed) < 0.05:
			down = i / 60
			break
	ok(top > 0 and down > 0 and not m.railway.is_wrecked(), "a crew climbs to the top station and comes down again (%d and %d s)" % [top, down])
	# snow: never on a train, and then on the line until a plough has been through
	var a = m.alpine
	a.known = []
	a._look()
	var loco: Array = t.cars.duplicate()
	var put := func(cars: Array, x: float) -> void:
		m.railway.trains.clear()
		m.railway.put(cars, e, 1, x)
		m._pose_all()
	put.call(loco, a.track[2] - 30.0)
	ok(not a.track.is_empty() and not a.slip() and a.heap.is_empty(), "no snow comes down with a train near")
	put.call(loco, 70.0)
	ok(a.slip(), "but it does when the line is empty")
	for i in 20 * 5:
		a.run(0.05)
	ok(not a.heap.is_empty(), "and lies across the rails")
	put.call(loco, a.track[2] - 120.0)
	m.crew.forget()
	for i in 60 * 30:
		m.crew.run(DT)
		m.railway.step(DT)
		m._pose_all()
		if i % 4 == 0:
			a.run(DT * 4)
	ok(not a.heap.is_empty() and t.place(0.0).distance_to(a.heap.at) > 8.0 and not m.railway.is_wrecked(), "a crew stops short of it")
	var plough = m.make_vehicle("snowplough", 5)
	var push = m.make_vehicle("loco", 64)
	plough.lift = 1.0
	push.lift = 1.0
	put.call([plough, push], a.track[2] - 110.0)
	push.crew = true
	m.crew.forget()
	var clear := 0
	for i in 60 * 40:
		m.crew.run(DT)
		m.railway.step(DT)
		m._pose_all()
		if i % 4 == 0:
			a.run(DT * 4)
		if a.heap.is_empty():
			clear = i / 60
			break
	ok(clear > 0 and clear < 38 and a.heap.is_empty(), "a plough goes through it (%d s)" % clear)
	# cable cars, one up as the other goes down
	a.known = []
	a._look()
	ok(a.lines.size() == 1, "a cable runs between its two stations")
	var high := 0.0
	for i in 200:
		a.run(0.25)
		var c: Array = a.lines[0].cars
		high = maxf(high, absf(c[0].position.y - c[1].position.y))
	var ends: Array = m.scenery.of("cable_station")
	ok(a.clearance(m, ends[0], ends[1]) > 0.3, "the cars clear the rock all the way (%.1f cm)" % a.clearance(m, ends[0], ends[1]))
	ok(high > 25.0, "and its cars balance one another")
	var s = m.stories
	s.run(DT)
	var bells: int = s.acts.keys().filter(func(id): return s.acts[id].kind == "alpine_church")[0]
	s.click(bells)
	for i in 60 * 5:
		s.run(DT)
	var up: int = s.acts[bells].doves.filter(func(d): return d[0].visible and d[0].position.y > 10.0).size()
	for i in 60 * 14:
		s.run(DT)
	ok(up > 4 and s.acts[bells].t < 0.0 and s.acts[bells].doves.all(func(d): return not d[0].visible), "the bells ring, and doves go up from the tower and settle again")
	var kept: Dictionary = bytes_to_var(var_to_bytes(m.to_dict()))
	m.start_again("bare")
	ok(not m.alpine.alps(), "a bare board has no mountain about it")
	m.from_dict(kept)
	ok(m.alpine.alps() and m.scenery.of("chalet").size() > 5 and Tunnels.stretches(m.plan.edges[e]).size() == 2, "and all of it is saved")
	m.add_mountain()
	ok(m.land.boards.size() == 4, "there is only one of it")


## Cotton-wool clouds: they drift over the tables with their shadows, and keep out of the way.
func _clouds(m) -> void:
	m.start_again("harbour")
	var c = m.clouds
	m.weather.sky = 0
	m.weather.settle()
	m.set_view(0)
	m.cam.look_at_from_position(Vector3(120, 330, 700), Vector3(120, 0, 300))
	for i in 120:
		c.run(DT)
	var up: Array = c.shown.values().filter(func(s): return s.node.visible)
	ok(up.size() >= 5 and up.size() <= 24, "there are clouds over the tables (%d)" % up.size())
	ok(up.all(func(s): return s.node.position.y > 80.0), "above the mountain and the aeroplanes")
	var was: float = c.drift.x
	var key = c.shown.keys()[0]
	var x: float = c.shown[key].node.position.x
	c.run(1.0)
	ok(c.drift.x > was and absf(c.shown[key].node.position.x - x - (c.drift.x - was)) < 0.01 if c.shown.has(key) else true, "and they drift")
	var map: Image = c._shadows()
	var k: Dictionary = c.clouds[4]
	var q: Vector2 = Vector2(fposmod(k.at.x, c.PATCH.x), fposmod(k.at.y, c.PATCH.y)) / c.PATCH * Vector2(c.SIZE)
	ok(map.get_pixelv(Vector2i(q)).r > 0.8, "each with a shadow of its own")
	var eye := Vector3(0, 200, 0)
	m.cam.look_at_from_position(eye, Vector3(1, 0, 0))
	ok(c._clear(Vector3(0, 90, 0), 30.0) < 0.05 and c._clear(Vector3(300, 90, 0), 30.0) > 0.95, "one that is in the way is pulled thin")
	m.settings.p.clouds = 0
	c.run(DT)
	ok(c.shown.is_empty() and c.told.cloud_at.z == 0.0, "and they can be put away")
	m.settings.p.clouds = 2


## The engineers: wear and mending, the plough, and the breakdown crane.
func _works(m) -> void:
	m.start_again("elderwick")
	var up = m.upkeep
	passenger = m.railway.trains[0].cars.duplicate()
	goods = m.railway.trains[1].cars.duplicate()
	lay(m, [[passenger, 0, 1, 90.0]])
	for i in 60 * 40:
		m.railway.trains[0].speed = 9.0
		up._wear(DT)
	ok(not up.wear.is_empty() and up.wear.values().max() > 0.0, "trains wear the track")
	# a gang turns out to a worn place, mends it and goes
	up.reset()
	lay(m, [])
	var spot := {}
	for x in range(-50, 50, 5):
		spot = up._place(m.plan.at(4 if x % 2 else 5, 60.0 + x), 0.0)
		if not spot.is_empty():
			break
	ok(not spot.is_empty(), "there is somewhere for the gang to stand")
	up.wear[up._key(spot.at)] = 1.1
	up.look = 0.0
	up.run(DT)
	ok(up.sites.size() == 1 and up.sites[0].men.size() == 3, "a gang turns out to worn track")
	if up.sites.is_empty():
		return
	spot = up.sites[0]
	var clear := INF
	for i in 60 * 20:
		up.run(DT)
		for man in up.sites[0].men:
			var q: Vector3 = man.node.position
			if q.y < 3.0:
				clear = minf(clear, m.plan.nearest(Vector2(q.x, q.z), 9.0)[0])
	ok(clear > 2.3, "they keep clear of the rails (%.1f cm)" % clear)
	lay(m, [[passenger, 5, 1, 30.0]])
	var t = m.railway.trains[0]
	var near: Array = m.plan.nearest(Vector2(up.sites[0].at.x, up.sites[0].at.z), 3.0)
	lay(m, [[passenger, near[1], 1, near[2] + 4.0]])
	t = m.railway.trains[0]
	ok(up.pace(t, true) < 6.0, "trains go by them slowly")
	up.run(DT)
	up.run(1.0)
	ok(up.sites[0].back > 0.9, "and they stand back to let one pass")
	lay(m, [])
	for i in 60 * 60:
		up.run(DT)
	ok(up.sites.is_empty() and up.worn(spot.at) == 0.0, "when it is mended they are gone")
	# every made-up train arrives whole, with its crew
	for k in m.Vehicle.SETS:
		m.railway.trains.clear()
		ok(m.shop.bring_set(k), "the %s fits on the track" % m.Vehicle.SETS[k].label.to_lower())
		t = m.railway.trains[-1]
		for v in t.cars:
			v.lift = 1.0
		t.held = false
		ok(t.engines().size() == 1 and t.engines()[0].crew and t.cars.size() == m.Vehicle.SETS[k].cars.size(), "with somebody to drive it")
		if k == "ballast":
			var at: Array = m.plan.nearest(Vector2(spot.at.x, spot.at.z), 3.0)
			lay(m, [[t.cars, at[1], 1, at[2] - 2.0]])
			up.wear[up._key(spot.at)] = 0.9
			run(m, 0.1)
			m.railway.trains[0].speed = 5.0
			for i in 60 * 9:
				m.railway.trains[0].speed = 5.0
				m.railway._move(m.railway.trains[0], DT)
				m._pose_all()
				up.run(DT)
			ok(up.worn(spot.at) < 0.05, "it mends the track it passes over")
		elif k == "grind":
			var g = m.grinding
			var at: Array = m.plan.nearest(Vector2(spot.at.x, spot.at.z), 3.0)
			lay(m, [[t.cars, at[1], 1, at[2] + 18.0]])
			t = m.railway.trains[0]
			g.reset()
			for i in 40:
				var q: Vector3 = t.place(i * 3.0 - 60.0) if i > 30 else spot.at
				g.rough[g._key(q)] = 0.9
			g.rough[g._key(spot.at)] = 1.0
			ok(g.pace(t, true) <= 5.0 or g.pace(t, false) <= 5.0 or not g.worst(0.95, spot.at).is_empty(), "the rail grinder knows where the rails are rough")
			m.evening = 1.0
			ok(g.due(false), "and goes out to them by night")
			m.evening = 0.0
			ok(not g.due(false), "but not by day, unless they are very bad")
			var sparks := 0
			var fans := 0
			for i in 60 * 14:
				t.speed = 5.0
				m.railway._move(t, DT)
				m._pose_all()
				g.run(DT)
				sparks += int(g.sets[t.cars[2]].on)
				fans += int(g.sets[t.cars[2]].on and g.sets[t.cars[2]].water.get_children().all(func(c): return c.emitting))
			ok(g.at(spot.at) < 0.05 and sparks > 30, "it leaves the rails smooth, and throws sparks at it (%.2f, %d)" % [g.at(spot.at), sparks])
			ok(fans == sparks, "and sprays water all the while it does")
			for i in 60 * 3:
				t.speed = 20.0
				g.run(DT)
			ok(not g.sets[t.cars[2]].on and g.sets[t.cars[2]].down == 0.0, "and lifts its stones to run home")
		elif k == "plough":
			m.weather.season = 3
			m.weather.sky = 2
			m.weather.settle()
			lay(m, [[t.cars, 5, 1, 90.0]])
			m._pose_all()
			var ahead: Vector3 = m.railway.trains[0].place(-8.0)
			var held: float = up.grip(t.engines()[0])
			for i in 60 * 8:
				m.railway.trains[0].speed = 6.0
				m.railway._move(m.railway.trains[0], DT)
				m._pose_all()
				up.run(DT)
			ok(up.swept.size() > 60 and up.is_swept(m.railway.trains[0].cars[0].body.global_position) and up.map != null, "it sweeps the line clean (%d squares)" % up.swept.size())
			ok(up.grip(m.railway.trains[0].engines()[0]) > held + 0.05, "and the rails hold better where it has been")
			m.weather.season = 1
			m.weather.sky = 0
			m.weather.settle()
			up.run(DT)
			ok(up.swept.is_empty(), "the thaw puts an end to it")
	# a crash, and the crane goes to it by itself
	var crane = m.railway.trains[-1].cars.duplicate()
	lay(m, [[goods, 5, 1, 120.0], [crane, 0, 1, 100.0]])
	for v in crane:
		v.crew = v.is_engine
	m.crew.forget()
	for i in 4:
		m._pose_all()
		await physics_frame
	m.railway._derail(m.railway.trains[0], true, 14.0)
	ok(m.railway.is_wrecked(), "a goods train comes off the rails")
	var lifted := false
	var out := false
	var secs := 0
	for i in 60 * 110:
		m.crew.run(DT)
		m.railway.step(DT)
		m._pose_all()
		up.run(DT)
		if i % 2 == 0:
			await physics_frame
		lifted = lifted or up.lifting(crane[1].train) if crane[1].train else lifted
		out = out or crane[1].train != null and absf(crane[1].train.speed) > 3.0
		if not m.railway.is_wrecked() and m.railway.vehicles.all(func(v): return v.lift >= 1.0):
			secs = i / 60
			break
	ok(out and lifted, "the breakdown train goes to it and the crane sets to work")
	ok(not m.railway.is_wrecked() and m.railway.vehicles.all(func(v): return not v.wrecked), "and everything is back on the rails after %d s" % secs)
	var kept: Dictionary = bytes_to_var(var_to_bytes(m.to_dict()))
	m.upkeep.wear = {Vector3i(1, 0, 1): 0.5}
	kept = bytes_to_var(var_to_bytes(m.to_dict()))
	m.from_dict(kept)
	ok(m.upkeep.wear.get(Vector3i(1, 0, 1), 0.0) == 0.5, "the state of the track is saved")


## One moment of everything that moves, for the water checks.
func _moment(m) -> void:
	m.crew.run(DT)
	m.railway.step(DT)
	m._pose_all()
	m.supply.run(DT)


## Trains held up on the steepest hill there is have to be able to get away again, in the dry and the wet.
func _steepest(m) -> void:
	m.start_again("harbour")
	var at := []
	for e in m.plan.alive():
		for d in range(40, int(m.plan.edges[e].len) - 90, 12):
			var s: float = (m.plan.up(e, d) - m.plan.up(e, d - 34.0)) / 34.0
			if at.is_empty() or absf(s) > absf(at[0]) + 0.0001:
				at = [s, e, d]
	for wet in [0.0, 1.0]:
		for row in [["saddle", "ballast_hopper", "ballast_hopper", "brake_van"], ["shunter", "van", "timber_wagon", "timber_wagon"]]:
			var made: Array = row.map(func(k): return m.make_vehicle(k, 50))
			var up: int = 1 if at[0] > 0.0 else -1
			lay(m, [[made, at[1], up, at[2] if up > 0 else m.plan.edges[at[1]].len - at[2] + 34.0]])
			m.crew.forget()
			m.weather.wet = wet
			made[0].crew = true
			made[0].reverser = 1.0
			made[0].regulator = 1.0              # the last driver had it wide open
			made[0].slip = 20.0
			made[0].rolled = 35.0
			var from: Vector3 = made[0].body.global_position
			var d = m.crew.dispatch              # on up the hill, and not back down it
			d.run(0.2, [made[0].train])
			ok(d.give(made[0].train, [d.goal_on(at[1], at[2] + 60.0 * up, 0.0, {"lead": true, "slack": 20.0, "kind": "spot"})], false), "the %s is sent on up the hill" % row[0])
			var far := 0.0
			for i in 60 * 25:
				m.weather.wet = wet
				_moment(m)
				far = maxf(far, made[0].body.global_position.y - from.y)
			ok(far > 1.0, "the %s train gets away again on the steepest hill, %s (%.1f cm up it)" % [row[0], "in the rain" if wet else "in the dry", far])
	m.weather.wet = 0.0


## Water: used up, filled up, and what happens to a driver who forgets it.
func _water(m) -> void:
	for which in ["elderwick", "port", "harbour"]:
		m.start_again(which)
		m.supply._find()
		ok(not m.supply.taps.is_empty(), "there is water to be had in the %s layout (%d places)" % [which, m.supply.taps.size()])
	ok(m.supply.taps.any(func(t): return t.at.x < 130.0), "with the tower at Elderwick still in use in the largest")
	m.start_again("elderwick")
	m.supply._find()
	passenger = m.railway.trains[0].cars.duplicate()
	goods = m.railway.trains[1].cars.duplicate()
	var e = passenger[0]
	# working uses it, standing hardly does
	lay(m, [[passenger, 0, 1, 90.0]])
	e.water = 1.0
	for i in 60 * 30:
		m.supply._use(e, DT)
	var idle: float = 1.0 - e.water
	e.regulator = 0.3
	e.train.speed = 11.0
	for i in 60 * 30:
		m.supply._use(e, DT)
	ok(idle < 0.01 and 1.0 - e.water > idle * 5.0, "an engine uses water as it works (%.3f standing, %.3f pulling)" % [idle, 1.0 - e.water - idle])
	# a crew runs low, and finds its own way to a fill
	lay(m, [[passenger, 0, 1, 90.0]])
	e.crew = true
	e.water = 0.09
	m.crew.forget()
	m.supply.look = 0.0
	var secs := -1
	var lowest := 1.0
	for i in 60 * 150:
		_moment(m)
		lowest = minf(lowest, e.water)
		if e.water > 0.97:
			secs = i / 60
			break
	ok(secs >= 0, "a crew that is low goes and fills up (%d s, water %.2f)" % [secs, e.water])
	ok(lowest > 0.0 and not m.railway.is_wrecked(), "and never runs out")
	var at: Vector3 = e.body.global_position
	for i in 60 * 40:
		_moment(m)
	ok(at.distance_to(e.body.global_position) > 20.0 or absf(e.train.speed) > 1.0, "then it goes on its way")
	# a driver who forgets
	lay(m, [[passenger, 0, 1, 90.0]])
	e.crew = false
	m.choose(m.engines.find(e))
	m.supply.reset()
	m.supply._find()
	e.water = 0.0
	e.pressure = 190.0
	for i in 60 * 40:
		m.supply.run(DT)
		m.railway.step(DT)
	e.regulator = 0.5
	for i in 60 * 5:
		m.railway.step(DT)
	ok(e.pressure < 1.0 and absf(e.train.speed) < 0.05, "an engine that runs dry loses its steam and stands still")
	e.regulator = 0.0
	ok(m.supply.stranded(), "and help can be called for")
	var before: int = m.railway.vehicles.size()
	ok(m.supply.call_help() and m.railway.vehicles.size() == before + 1, "a rescue engine is sent")
	var joined := false
	secs = -1
	for i in 60 * 260:
		_moment(m)
		joined = joined or not m.supply.help.is_empty() and m.supply.help.stage == "hauling"
		if joined and m.supply.help.is_empty() and m.supply.going.is_empty():
			secs = i / 60
			break
	ok(joined, "it comes up and couples on")
	ok(secs >= 0 and e.water > 0.9 and e.pressure > 100.0 and not m.railway.is_wrecked(), "hauls it to water, and goes (%d s, water %.2f)" % [secs, e.water])
	ok(m.railway.vehicles.size() == before and m.engine() == e and passenger.all(func(v): return v.train == e.train), "leaving the train whole, and its driver in charge")
	# a diesel takes oil instead, and a man brings the hose
	m.start_again("harbour")
	m.supply._find()
	ok(m.supply.fuel.taps.size() >= 2, "there is fuel for the diesels at the depot and on the quay")
	var oil = m.make_vehicle("shunter", 9)
	var tap: Dictionary = m.supply.fuel.taps[0]
	lay(m, [[[oil], tap.edge, 1, tap.along + oil.spec.front]])
	oil.water = 0.5
	m._pose_all()
	var across := false
	for i in 60 * 30:
		_moment(m)
		across = across or m.supply.fuel.busy(oil)
		if oil.water > 0.98 and not m.supply.fuel.busy(oil):
			break
	ok(across and oil.water > 0.98 and not m.supply.fuel.busy(oil), "its tank is filled through the hose, which is put back (%.2f)" % oil.water)
	m.supply.fuel.run(DT)
	# a driver need not be exact; and one who stops too far off is told so
	var twelve = m.make_vehicle("express", 12)
	var its = m.make_vehicle("tender", 12)
	var jet: Dictionary = m.supply.taps[2]
	for row in [[0.0, true], [4.5, true], [10.0, false]]:
		lay(m, [[[twelve, its], jet.edge, 1, jet.along + twelve.spec.front + twelve.spec.rear + its.spec.front + row[0]]])
		m.choose(m.engines.find(twelve))
		twelve.crew = false
		twelve.regulator = 0.0
		twelve.water = 0.4
		m.supply.hinted = false
		m._pose_all()
		for i in 60 * 5:
			_moment(m)
		ok((twelve.water > 0.5) == row[1] and m.supply.hinted != row[1], "with the tender %.1f cm beyond the crane, %s" % [row[0], "it fills" if row[1] else "the driver is told"])
	# where there is no water anywhere
	m.start_again("bare")
	e = m.engines[0]
	m.choose(0)
	e.crew = false
	e.water = 0.0
	e.train.speed = 0.0
	m.supply.look = 9.0
	m.supply.taps.clear()
	before = m.railway.vehicles.size()
	ok(m.supply.call_help() and e.water > 0.2 and m.railway.vehicles.size() == before, "with no tower on the layout, water comes by road")
	# put down in the game, and saved
	e.water = 0.42
	var kept: Dictionary = bytes_to_var(var_to_bytes(m.to_dict()))
	m.from_dict(kept)
	ok(m.engines.any(func(x): return absf(x.water - 0.42) < 0.001), "how much is left is saved")


## Signalling: one train to a junction, nobody sent to meet another on single line, and arms that say so.
func _signals(m) -> void:
	_dispatcher(m)
	m.start_again("elderwick")
	var g = m.crew.signals
	g.measure()
	g._fit_posts()
	ok(m.scenery.of("signal").size() == 2 and g.posts.size() == 2, "Elderwick has the two signals it always had, and both are in use")
	passenger = m.railway.trains[0].cars.duplicate()
	goods = m.railway.trains[1].cars.duplicate()
	# two trains coming up to the same points
	lay(m, [[passenger, 0, 1, 60.0], [goods, 2, 1, 50.0]])
	m.crew.forget()
	var a = m.railway.trains[0]
	var b = m.railway.trains[1]
	passenger[0].crew = true
	goods[0].crew = true
	var off := {}
	var held := Vector2i(-1, -1)
	var moved := true
	for i in 60 * 40:
		m.crew.run(DT)
		m.railway.step(DT)
		for end in [Vector2i(0, 1), Vector2i(2, 1)]:
			if g.clear(end):
				off[end] = true
		if not off.is_empty() and held.x < 0:
			for end in m.plan.points:
				for t in [a, b]:
					if g.locked(end, t):
						held = end
						moved = m.set_points(end, 1 - m.plan.points[end], t)
	ok(off.size() >= 1 and not m.railway.is_wrecked(), "of two trains at the same points one goes first, and its signal is off")
	ok(held.x >= 0 and not moved, "and nobody else can move the points under it")
	# the signal a player passes
	m.start_again("harbour")
	g.measure()
	g._fit_posts()
	var wanting := 0
	for end in g.zone_of:
		wanting += 1
	ok(g.posts.size() >= 12, "there are signals at the junctions of the harbour and the city (%d for %d ways in)" % [g.posts.size(), wanting])
	var clear := true
	for i in m.scenery.of("signal"):
		var near: Array = m.plan.nearest(Vector2(i.x, i.z), 1.7)
		clear = clear and near.is_empty()
	ok(clear, "and none of them stands too near the rails")
	ok(m.plan.open_ends().all(func(q): return m.plan.links.keys().all(func(o): return o.x == q.x or m.plan.end_pos(o).distance_to(m.plan.end_pos(q)) > 0.5)), "every line that should be joined is joined, the city goods line too")
	# a layout saved before that was put right
	var goods_line := -1
	for e in m.plan.alive():
		if absf(m.plan.end_pos(Vector2i(e, 1)).y - 89.6) < 0.5 and m.plan.end_pos(Vector2i(e, 1)).x > 500.0:
			goods_line = e
	var d: Dictionary = bytes_to_var(var_to_bytes(m.to_dict()))
	var root_end: Vector2i = m.plan.links[Vector2i(goods_line, 0)][0]
	d.plan.edges[goods_line].up = PackedFloat32Array()
	d.plan.links[Vector2i(goods_line, 0)] = []
	d.plan.links[root_end] = d.plan.links[root_end].filter(func(q): return q.x != goods_line)
	m.from_dict(d)
	ok(m.plan.links[Vector2i(goods_line, 0)].size() == 1 and absf(m.plan.end_up(Vector2i(goods_line, 0)) - m.plan.end_up(root_end)) < 0.01, "and an older layout is mended when it is opened")
	# one that the player puts up
	m.start_again("bare")
	m.builder.kind = "signal"
	m.builder.under = Vector2(10, 43)
	var spot: Array = m.builder._spot()
	ok(absf(m.plan.nearest(spot[0], 9.0)[0] - 2.6) < 0.1, "a signal put up beside the track stands in its proper place")


## The dispatcher: whole paths, kept in order, that end out of the way.
func _dispatcher(m) -> void:
	m.start_again("harbour")
	var d = m.crew.dispatch
	for e in m.engines:
		e.crew = true
	var slow = m.railway.trains[1].engines()[0]
	var double := 0
	var bare := {}
	var stuck := 0
	var shut := 0
	var given := 0
	for i in 60 * 100:
		m.crew.run(DT)
		if i > 60 * 30 and i < 60 * 70:                # one of them stops for forty seconds where nobody expected it
			slow.regulator = 0.0
			slow.brake = 1.0
		m.railway.step(DT)
		if i % 15:
			continue
		m._pose_all()
		m._props(DT * 15)
		for res in d.order:                            # nobody has leave for a piece of track that somebody else has
			var has := {}
			for x in d.order[res]:
				if x.ok and not x.done:
					has[x.t] = true
			double += 1 if has.size() > 1 and res >= d.FIRST else 0
		for t in d.plans:                              # and nobody is on a piece that they have no leave for
			var p = d.plans[t]
			if t in m.railway.trains and absf(t.speed) > 0.5:
				for res in d._has(d._path(t, p.runs[p.r].front), t.length, t.length):
					if not d.order.get(res, []).any(func(x): return x.t == t and x.ok):
						bare[res] = t.engines()[0].number
			if p.runs.size() > 1 or p.steps.size() > 2:
				given += 1
		stuck += d._project().size()
	ok(double == 0 and bare.is_empty(), "every train has leave for the track it is on, and nobody else has (%d, %s)" % [double, bare])
	ok(stuck == 0 and given > 200, "the paths can all be run to the end, even with one of them late (%d, %d)" % [stuck, given])
	for t in d.plans:
		var l: Array = d.order.values().filter(func(q): return q.any(func(x): return x.t == t and x.to == INF and not x.done))
		if t.engines()[0].duty == "" and l.size() > 1 and d.plans[t].runs.size() > 1:
			shut += 1
	ok(shut <= 1, "and they end out of the way of the rest (%d)" % shut)
	# where a train may be left
	var block := func(p: Vector2) -> int: return m.crew.signals.chain_of[m.plan.nearest(p, 12.0)[1]]
	ok(not d._rounds(block.call(Vector2(260, 172))).is_empty(), "there is a way round a train at Gull Haven")
	ok(d._rounds(block.call(Vector2(298, 38.5))).is_empty(), "and none round one on the short link that everybody needs")


## Every crew out at once on the whole railway.
func _traffic(m) -> void:
	m.start_again("harbour")
	for e in m.engines:
		e.crew = true
	var gone := {}
	var seen := {}
	var astray := {}
	var spurs := []
	for id in m.tables.ids():
		spurs += m.tables.approaches(id).map(func(end): return end.x)
	for i in 60 * 110:
		m.crew.run(DT)
		m.railway.step(DT)
		m._pose_all()
		m._props(DT)
		for e in m.engines:
			gone[e] = gone.get(e, 0.0) + absf(e.speed) * DT
			if e.train.segs.any(func(s): return s[0] in spurs):
				astray[e.number] = true
			if e.body.global_position.x > 380.0:
				seen[e] = true
	ok(not m.railway.is_wrecked() and m.railway.trains.size() == TRAINS and gone.values().max() > 400.0 and gone.values().filter(func(x): return x > 60.0).size() >= 3, "every crew shares the whole line (%s cm)" % [gone.values().map(func(x): return int(x))])
	ok(not seen.is_empty(), "with %d of them in the city at one time or another" % seen.size())
	ok(spurs.size() > 0 and astray.is_empty(), "nobody wanders on to the road to the turntable %s" % [astray.keys()])
	var kept: Dictionary = bytes_to_var(var_to_bytes(m.to_dict()))
	m.start_again("bare")
	m.from_dict(kept)
	ok(m.land.boards.size() == TABLES and m.railway.trains.size() == TRAINS and m.scenery.of("terminus").size() == 1, "and all of it is saved")


## Trains find their way to the gardens.
func _outings(m) -> void:
	m.start_again("harbour")
	var F = m.Fair
	for e in m.engines:
		e.crew = e.duty == ""
	var there := {}
	for i in 60 * 900:
		m.crew.run(DT)
		m.railway.step(DT)
		m._pose_all()
		if i % 4 == 0:
			m._props(DT * 4)
		if i % 60 == 0:
			for t in m.railway.trains:
				var p: Vector3 = t.place(t.length / 2)
				if m.land.table_at(Vector2(p.x, p.z)) == F.PLACE and absf(t.speed) < 0.05 and absf(p.x + 250.0) < 25.0 and p.z > 40.0:
					there[t] = i / 60
			if not there.is_empty():
				break
	ok(not there.is_empty() and not m.railway.is_wrecked(), "a train calls at the gardens %s" % [there.values()])


## Never two trains on one junction.


func _junctions(m) -> void:
	var g = m.crew.signals
	m.start_again("harbour")
	for e in m.engines:
		e.crew = true
	var shared := 0
	var ups := {}
	var nose := 0
	for i in 60 * 110:
		m.crew.run(DT)
		m.railway.step(DT)
		m._pose_all()
		m._props(DT)
		if i % 15 == 0:
			var on := {}
			for t in m.railway.trains:
				for s in t.segs:
					var z: int = g.chains[g.chain_of[s[0]]].zone
					if z >= 0:
						if on.has(z) and on[z] != t:
							shared += 1
						on[z] = t
			for id in g.posts:
				if g.clear(g.posts[id]):
					ups[id] = true
			for s in m.crew.state.values():            # two that stand nose to nose; waiting for one to go by is as it should be
				if s.may.size() > 1 and s.may[1] == "facing" and s.may[2] != null and m.crew._driver(s.may[2]) != null and s.stuck > 8.0 and absf(s.may[2].speed) < 0.05:
					nose += 1
	ok(shared == 0 and not m.railway.is_wrecked(), "never two trains on one junction (%d)" % shared)
	ok(ups.size() >= 5, "and the signals work for them (%d have been cleared, trains at %s)" % [ups.size(), m.engines.map(func(x): return x.body.global_position.round())])
	ok(nose == 0, "and no two of them ever meet nose to nose")


## The breakdown train is called out to a crash.
func _callout(m) -> void:
	m.start_again("harbour")
	var on_call: Array = m.engines.filter(func(e): return not e.duty in ["", "boxes"])
	m.evening = 0.001
	# nothing wrong: they stay at home. A crash: the crane goes by itself, and puts it right
	for e in m.engines:
		e.crew = true
	m.upkeep.wear.clear()
	for i in 60 * 6:
		m.crew.run(DT)
		m.railway.step(DT)
	for i in 60 * 16:
		m.crew.run(DT)
		m.railway.step(DT)
	ok(on_call.all(func(e): return absf(e.speed) < 0.1 and m.crew.orders(e.train) == "Standing by at the depot" and e.stoked < 0.05), "with nothing wrong they stand by, and make no smoke")
	var crane = on_call.filter(func(e): return e.duty == "breakdown")[0]
	m._pose_all()
	var hurt: Array = m.railway.trains[0].engines()
	for e in hurt:
		e.crew = false
	m.railway._derail(m.railway.trains[0], true, 60.0)
	for i in 300:
		await physics_frame
	var mins := 0
	for i in 60 * 240:
		m.crew.run(DT)
		m.railway.step(DT)
		m._pose_all()
		if i % 4 == 0:
			m.upkeep.run(DT * 4)
		if i % 60 == 0 and m.railway.is_wrecked():
			mins = i / 60
		if not m.railway.is_wrecked() and not crane.called:
			break
	ok(hurt.all(func(e): return e.crew), "and a crew takes over what it has put back")
	ok(not m.railway.is_wrecked() and not crane.called, "the breakdown train goes out to a crash by itself and clears it up (%d seconds)" % mins)
	# a train is never left hanging, and the crane is not left lying
	var victim = m.railway.trains.filter(func(t): return t.engines().all(func(e): return e.duty == ""))[0]
	victim.held = true
	victim.cars[0].lift = 0.0
	victim.cars[0].lift_from = victim.cars[0].body.global_transform
	victim.cars[0].lift_wait = 1.0e9
	for i in 60 * 52:                        # with the others driven, or one of them rolls into it
		m.crew.run(DT)
		m.railway.step(DT)
		m._pose_all()
	ok(not victim.held and victim.cars[0].lift == 1.0, "no train is held for ever while it is put back")
	m._pose_all()
	m.railway._derail(crane.train, true, 60.0)
	var fallen: bool = crane.wrecked
	for i in 60 * 50:
		m.railway.step(DT)
		if i % 4 == 0:
			m.upkeep.run(DT * 4)
	ok(fallen and not crane.wrecked and not crane.train.held, "the gang put the breakdown train itself back")
	var more := 0                            # it may have knocked another over as it fell, and that it goes and fetches, from the top of the mountain if need be
	for i in 60 * 480:
		if not m.railway.is_wrecked():
			break
		more = i / 60
		m.crew.run(DT)
		m.railway.step(DT)
		m._pose_all()
		if i % 4 == 0:
			m.upkeep.run(DT * 4)
	ok(not m.railway.is_wrecked(), "and nothing it fell against is left lying (%d seconds more)" % more)
	var back := -1
	for i in 60 * 420:
		m.crew.run(DT)
		m.railway.step(DT)
		m._pose_all()
		if i % 4 == 0:
			m.upkeep.run(DT * 4)
		if i % 60 == 0 and not crane.called and m.crew.orders(crane.train) == "Standing by at the depot":
			back = i / 60
			break
	ok(back >= 0, "and then it goes home to the depot (%d seconds)" % back)
	var kept: Dictionary = bytes_to_var(var_to_bytes(m.to_dict()))
	m.start_again("bare")
	m.from_dict(kept)
	ok(m.engines.filter(func(e): return not e.duty in ["", "boxes"] and e.home != Vector2.INF).size() == 4, "and all of them are saved")


## Two lines part on a viaduct: no wall of either may stand across the other.
func _parting(m) -> void:
	m.start_again("bare")
	m.add_table(Vector2i(1, 0), "fields")
	for bend in [0.0, 0.0085]:
		var pts := PackedVector2Array()
		var at := Vector2(140, 0)
		for i in 130:
			pts.append(at)
			at += Vector2.from_angle(bend * 0.6 * i) * 0.6
		var ups := PackedFloat32Array()
		ups.resize(pts.size())
		ups.fill(9.0)
		var span := PackedByteArray()
		span.resize(pts.size())
		span.fill(1)
		for i in 12:
			span[i] = 0
		m.builder.lay(pts, {}, {}, ups, span)
	m.works.rebuild()
	var walls := 0
	var across := 0
	for e in m.works.made:
		for n in m.works.made[e].find_children("*", "MeshInstance3D", true, false):
			for s in n.mesh.get_surface_count():
				if n.mesh.surface_get_material(s) != m.surf.get_material("Flag"):
					continue
				for p in n.mesh.surface_get_arrays(s)[Mesh.ARRAY_VERTEX]:
					if p.y > 9.9:
						walls += 1
						if not m.plan.nearest(Vector2(p.x, p.z), 1.7, 1 << 30, -1, 9.0).is_empty():
							across += 1
	ok(walls > 200 and across == 0, "where lines part on a viaduct, no wall stands on the rails (%d of %d)" % [across, walls])


## The attic, the shed and the spare room: each goes round the tables, and never stands in the way.
func _rooms(m) -> void:
	m.start_again("harbour")
	var was: int = m.settings.p.room
	var land: Rect2 = m.room.size
	for k in [1, 2, 3]:
		m.room.fit(k)
		var r = m.room
		ok(r.x0 < land.position.x - 200.0 and r.x1 > land.end.x + 200.0 and r.z0 < land.position.y - 200.0 and r.z1 > land.end.y + 200.0, "%s: there is room to walk round the tables" % r.NAMES[k])
		ok(not r.wins.is_empty() and r.wins.size() <= r.MOST_WINDOWS and not r.old_floor.visible, "%s: %d windows, and a floor of its own" % [r.NAMES[k], r.wins.size()])
		var mid := Vector3((r.x0 + r.x1) / 2.0, 60.0, (r.z0 + r.z1) / 2.0)
		m.cam.global_position = mid
		r.run(20.0)
		var shown: int = r.sides.filter(func(s): return s.node.visible).size()
		ok(shown == r.sides.size(), "%s: all of it is there from the middle" % r.NAMES[k])
		for d in [Vector3.RIGHT, Vector3.LEFT, Vector3.BACK, Vector3.FORWARD, Vector3.UP]:
			m.cam.global_position = mid + d * 1400.0
			r.run(20.0)
			var clear: bool = r.sides.all(func(s): return not s.node.visible or s.planes.all(func(p): return p.distance_to(m.cam.global_position) > 0.0))
			if not clear or not r.sides.any(func(s): return not s.node.visible):
				ok(false, "%s: nothing stands between the camera and the tables from %s" % [r.NAMES[k], d])
		ok(r.hands.size() == 2, "%s: the clock has its hands" % r.NAMES[k])
	# another room is seen from the same good place, wherever the camera had got to
	for k in [2, 3, 0, 1]:
		m.yaw = 2.9
		m.pitch = 0.1
		m.distance = 30.0
		m.settings.set_to("room", k)
		var seen: bool = absf(m.yaw) < 0.8 and m.distance > 90.0
		for b in m.land.boards:
			seen = seen and m.cam.is_position_in_frustum(Vector3(m.land.rect(b).get_center().x, 0.0, m.land.rect(b).get_center().y))
		if not seen:
			ok(false, "%s does not open on the whole railway" % m.room.NAMES[k])
	ok(true, "every room opens on the whole railway")
	# and so it is in the game itself, as it runs, wherever the camera is taken
	var was_at := [m.yaw, m.pitch, m.distance, m.view]
	m.set_view(0)
	for k in [1, 2, 3]:
		m.room.fit(k)
		for look in [[0.0, 0.5, 900.0], [2.2, 0.9, 1000.0], [-1.6, 0.35, 1000.0], [3.1, 1.2, 800.0]]:
			m.yaw = look[0]
			m.pitch = look[1]
			m.distance = look[2]
			for i in 40:
				m._process(1.0 / 30.0)
			var eye: Vector3 = m.cam.global_position
			var hidden: bool = m.room.sides.any(func(s): return s.node.visible and s.planes.any(func(p): return p.distance_to(eye) < 0.0))
			if hidden or eye.distance_to(m.focus) < 500.0:
				ok(false, "%s: a wall is in the way while the game runs, seen from %s" % [m.room.NAMES[k], look])
	ok(true, "no wall stays in the way while the game runs")
	m.yaw = was_at[0]
	m.pitch = was_at[1]
	m.distance = was_at[2]
	m.set_view(was_at[3])
	var long: float = m.room.x1 - m.room.x0
	m.start_again("bare")
	ok(m.room.kind == 3 and m.room.x1 - m.room.x0 < long, "the room fits itself to the tables there are")
	m.room.fit(0)
	ok(m.room.sides.is_empty() and m.room.old_floor.visible, "and can be done without")
	m.room.fit(was)
	await process_frame


## Whatever has come off the rails can be put away where it lies.
func _put_away_wrecks(m) -> void:
	m.start_again("bare")
	var r = m.railway
	var n: int = r.vehicles.size()
	var t = r.trains.filter(func(x): return x.engines()[0].kind == "saddle")[0]
	var all: Array = t.cars.duplicate()
	t.speed = 20.0
	r._derail(t, true, 60.0)
	for i in 90:
		r.step(DT)
		await physics_frame
	var down: Array = all.filter(func(v): return v.wrecked)
	ok(down.size() > 1 and down.all(func(v): return v.train == null), "a crash leaves %d of them lying by the line" % down.size())
	var one = down.filter(func(v): return not v.is_engine)[0]
	ok(m.tidy.put_away(one, false) and r.vehicles.size() == n - 1 and not one in r.vehicles, "a wagon is put away from where it lies")
	await process_frame
	ok(r.links.all(func(l): return is_instance_valid(l[1]) and is_instance_valid(l[3])), "and nothing is left tied to it")
	for i in 30:
		r.step(DT)
		m._props(DT)
		await physics_frame
	m.tidy.bring_back()
	ok(r.vehicles.size() == n, "it can be brought back")
	var held = r.vehicles.filter(func(v): return v.train != null and v.train.held)[0]
	ok(m.tidy.put_away(held, false) and r.vehicles.size() == n - 1, "or put away again while it is still in the air")
	var left: Array = all.filter(func(v): return v in r.vehicles)
	ok(m.tidy.put_away(left.filter(func(v): return v.wrecked)[0], true) and left.all(func(v): return not v in r.vehicles) and not r.is_wrecked(), "and the rest of the train all at once, which ends the crash")
	for i in 30:
		r.step(DT)
		m._props(DT)
		m.crew.run(DT)
		await physics_frame
	m._pose_all()
	ok(r.vehicles.size() == 3 and r.trains.size() == 1, "with the other train as it was")
