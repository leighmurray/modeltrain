extends Node3D
## Downtown's streets, and all that moves in them: the subway under the avenue, two trains on the elevated line, the streetcars, cars that keep
## clear of each other, and the people on the pavements and the platforms. None of it needs the crews: each line is a ring of its own.

const Downtown = preload("res://scripts/downtown.gd")
const Narrow = preload("res://scripts/narrow.gd")
const Trackwork = preload("res://scripts/trackwork.gd")
const Gait = preload("res://scripts/gait.gd")
const Bridges = preload("res://scripts/bridges.gd")
const HALF := 0.82
const RAIL := [Vector2(-0.05, 0.1), Vector2(-0.04, 0.22), Vector2(0.04, 0.22), Vector2(0.05, 0.1)]
const FRONT := 183.9                      # the subway's two tracks
const REAR := 172.7
const PLATFORM := Rect2(658.0, 174.4, 147.0, 7.8)
const SILL := Downtown.BED + 1.4          # the top of the platform
const STAIRS := [692.6, 765.4]            # where the stairs come down to it
const DECK_LOOKS := ["figure1", "figure2", "figure0", "pupil0", "pupil1"]
const WALKERS := [20, 22, 10, 6, 6]
const WAITING := [8, 9, 4, 0, 0]
const NOSE := 8.8                         # half as long as a car
const NEAR := 3.0                         # as near to the mark as will do


## A train on a ring of track, one of several, that stops where it is told and will not come too near the one before it.
class Line extends Narrow:
	const PULL := 1.9                     # how hard it starts and stops when somebody drives it
	const BRAKE := 3.0
	var long_train := 0.0
	var ahead = null                     # the one in front
	var rest := 0.0
	var doors: Array = []                 # [part, which side, which way it slides, where it was]
	var open := 0.0
	var side := 0                         # which side's doors: 1 is the left
	var here := -1                        # the stop it is standing at
	var held := 0.0
	# in the player's hands
	var gate := -1.0                      # where it has to stop if the railway's gates are shut, and whether they are
	var shut := false
	var title := ""
	var mine := false
	var notch := 0                        # of the controller: off, 1, 2, 3
	var valve := 0                        # of the brake: release, hold, apply
	var air := 0.0                        # in the brake cylinders
	var wide := false                     # the doors have been told to open
	var tripped := false                  # the brakes have been put on for it, because of the train ahead
	var told := ""                        # something the driver should hear, until it has been said

	func fit(g, path: PackedVector2Array, y: float, model: String, n: int, gap: float, axle: float, r: float) -> void:
		game = g
		pts = path
		level = y
		apart = [axle, axle]
		wheel = [r, r]
		ups.resize(pts.size())
		ups.fill(y)
		for i in pts.size():
			if i:
				long += pts[i].distance_to(pts[i - 1])
			from.append(long)
		for k in n:
			var c: Node3D = g._put(model, Vector3.ZERO, 0.0, self)
			if k == 0:
				engine = c
				axles = c.find_children("Axle*", "MeshInstance3D", true, false)
			else:
				wagons.append({"node": c, "back": k * gap, "axles": c.find_children("Axle*", "MeshInstance3D", true, false)})
			_find_trucks(c, k * gap)
			for d in c.find_children("Doors*", "MeshInstance3D", true, false):
				doors.append([d, 1 if "DoorsL" in d.name else -1, 1.0 if d.name.ends_with("B") else -1.0, d.position.x])
		long_train = (n - 1) * gap + axle * 2.0 + 5.0

	func cars() -> Array:
		return [engine] + wagons.map(func(w): return w.node)

	func _slide(to: float) -> void:
		if to != open:
			open = to
			for d in doors:
				if d[1] == side:
					d[0].position.x = d[3] + d[2] * 0.52 * open

	## Free track before it, up to the one in front.
	func room_ahead() -> float:
		var room := maxf(fposmod(ahead.at - ahead.long_train - at, long) - 6.0, 0.0) if ahead and ahead != self else INF
		if shut:
			var d := fposmod(gate - at, long)
			room = minf(room, d if d < long - 2.0 else 0.0)
		return room

	## The stop nearest to where it stands, and how far past it that is.
	func nearest() -> Array:
		var best := [-1, INF]
		for i in marks.size():
			var d := wrapf(at - marks[i][0], -long / 2.0, long / 2.0)
			if absf(d) < absf(best[1]):
				best = [i, d]
		return best

	## The next stop that it could still pull up at.
	func look_ahead(least: float) -> void:
		var near := INF
		for i in marks.size():
			var d := fposmod(marks[i][0] - at, long)
			if d >= least and d < near:
				near = d
				next = i

	## As it is driven: the controller gives a pull that falls away as it nears the speed for that notch, and the brake is as strong as the air in it.
	func drive(delta: float) -> void:
		_slide(move_toward(open, 1.0 if wide else 0.0, delta * 1.25))
		var room := room_ahead()
		if speed > 0.3 and room < speed * speed / (2.0 * BRAKE) + speed * 0.9 + 1.5:
			if not tripped:
				told = "The gates are shut for a train: the brakes are on" if shut and fposmod(gate - at, long) < 40.0 else "The trip stop has put the brakes on: there is a train just ahead"
			tripped = true
		if tripped:
			notch = 0
			valve = 2
			tripped = speed > 0.0
		air = clampf(air + [-1.3, 0.0, 1.0][valve] * delta, 0.0, 1.0)
		var pull := 0.0
		if notch > 0 and open == 0.0 and room > 3.0:       # the doors have to be shut before the motors get any current
			pull = PULL * maxf(1.0 - speed / (top_speed * [0.4, 0.75, 1.15][notch - 1]), 0.0)
		speed = maxf(speed + (pull - BRAKE * air - (0.1 + 0.012 * speed if speed > 0.0 else 0.0)) * delta, 0.0)
		var d := minf(speed * delta, room)
		at = fposmod(at + d, long)
		run_far += d
		if d > 0.0:
			here = -1
		if here < 0:
			look_ahead(0.0)
		else:
			held += delta
		_place()
		_spin()

	func _spin() -> void:
		for x in axles:
			x.rotation.z = -run_far / wheel[0]
		for w in wagons:
			for x in w.axles:
				x.rotation.z = -run_far / wheel[0]

	## Back to its crew, from wherever it is.
	func give_back() -> void:
		mine = false
		wide = false
		notch = 0
		valve = 0
		air = 0.0
		tripped = false
		if here >= 0 and open > 0.0:          # they see everybody aboard first
			held = 1.4
			rest = 4.5
			next = here
		else:
			look_ahead(speed * speed / (2.0 * PICK) + (4.0 if here >= 0 else 0.5))      # not the stop it has just been at
			here = -1

	func run(delta: float) -> void:
		if here < 0 and open > 0.0:           # left open by somebody, away from a platform
			_slide(move_toward(open, 0.0, delta * 1.25))
			return
		if here >= 0:                         # at a stop
			held += delta
			_slide(clampf(minf(held - 0.6, rest - 1.6 - held) / 0.8, 0.0, 1.0))
			if held > rest and _clear():
				here = -1
				go_on()
			return
		if marks.is_empty():
			return
		var gap := fposmod(marks[next][0] - at, long)
		var room := gap
		room = minf(room, room_ahead())
		speed = minf(minf(speed + PICK * delta, top_speed), sqrt(2.0 * PICK * room) + (0.06 if room > 0.03 else 0.0))
		var d := minf(speed * delta, room)
		at = fposmod(at + d, long)
		run_far += d
		_place()
		_spin()
		if gap - d < 0.03:
			speed = 0.0
			here = next
			held = 0.0
			reached.call(self, marks[next])

	func _clear() -> bool:
		if ahead == null or ahead == self:
			return true
		return fposmod(ahead.at - ahead.long_train - at, long) > 14.0


var game
var root: Node3D = null
var look := 0.0
var subway: Array = []
var el: Array = []
var trams: Array = []
var cars: Array = []                      # { node, pts, from, long, at, speed, top, size, loop }
var lanes: Array = []                     # [points, how far along each is, whether it is a ring]
var folk: Array = []
var draw: Array = []
var walks: Array = []                     # the ways people go on the pavements
var joint := 0.0
var lamps: Array = []                     # over the platform
var gates: Array = []                     # across the street where the railway crosses it: [gate, turn when shut, turn when open]
var closed := 0.0
var boarded := 0                          # for the checks
var driving: Line = null                  # the one that the player drives
var panel: Control = null                 # and what they drive it with
var hum: AudioStreamPlayer3D = null
var horn: AudioStreamPlayer3D = null
var held_key := 0                         # which way the controller's key is being held, and for how much longer until it moves again
var again := 0.0
var braked := false


func setup(g) -> void:
	game = g


func reset() -> void:
	if driving:
		hand_back(false)
	hum = null
	horn = null
	if root:
		root.queue_free()
	root = null
	look = 0.0
	subway = []
	el = []
	trams = []
	cars = []
	lanes = []
	folk = []
	draw = []
	walks = []
	lamps = []
	gates = []
	closed = 0.0


func open() -> bool:
	return Downtown.PLACE in game.land.boards


func run(delta: float) -> void:
	look -= delta
	if look < 0.0:
		look = 1.0
		if open() and root == null and not game.land.hush:
			_build()
		elif not open() and root:
			reset()
	if root == null:
		return
	for q in subway + el + trams:
		if q != driving:                   # that one glides along with every picture, like the engines
			q.run(delta)
	_mind_gates(delta)
	for l in lamps:
		l.light_energy = lerpf(3.0, 16.0, game.evening)
	_rattle(delta)
	_drive(delta)
	_people(delta)


# --- driving them -----------------------------------------------------------------

## The train at this place on the screen, unless the street or a building is in front of it.
func find(cam: Camera3D, at: Vector2) -> Line:
	if root == null:
		return null
	var from := cam.project_ray_origin(at)
	var way := cam.project_ray_normal(at)
	var best: Line = null
	var least := 1400.0
	for q in subway + el + trams:
		if q == driving:
			continue
		for c in q.cars():
			var back: Transform3D = c.global_transform.affine_inverse()
			var hit = AABB(Vector3(-NOSE, 0.4, -1.6), Vector3(NOSE * 2.0, 4.0, 3.2)).intersects_ray(back * from, back.basis * way)
			if hit != null and from.distance_to(c.global_transform * hit) < least:
				least = from.distance_to(c.global_transform * hit)
				best = q
	if best == null:
		return null
	if best in subway and way.y < 0.0:                   # under the street
		var p := from + way * ((Downtown.KERB - from.y) / way.y)
		if Downtown.level(Vector2(p.x, p.z)) < INF:
			return null
	for id in game.scenery.nodes:
		var i: Dictionary = game.scenery.items.get(id, {})
		if i.is_empty() or game.land.table_at(Vector2(i.x, i.z)) != Downtown.PLACE or Vector2(i.x - from.x, i.z - from.z).length() > least + 20.0:
			continue
		for m in game.scenery.nodes[id].find_children("*", "MeshInstance3D", true, false):
			var back: Transform3D = m.global_transform.affine_inverse()
			var hit = m.get_aabb().intersects_ray(back * from, back.basis * way)
			if hit != null and from.distance_to(m.global_transform * hit) < least:
				return null
	return best


func take(q: Line) -> void:
	if driving:
		hand_back(false)
	driving = q
	q.mine = true
	q.title = "STREETCAR" if q in trams else "SUBWAY" if q in subway else "ELEVATED LINE"
	q.wide = q.open > 0.0 and q.here >= 0
	q.valve = 2 if q.speed == 0.0 else 0
	q.air = 1.0 if q.speed == 0.0 else 0.0
	if q in subway:                          # it is only to be seen from the front of the table
		game.yaw = 0.0
		game.pitch = minf(game.pitch, 0.25)
	game._show_consoles()
	game._name_plates()
	game.say("You have the %s train. Tab hands it back" % q.title.to_lower() if not q in trams else "You have the streetcar. Tab hands it back")


func hand_back(say := true) -> void:
	if driving == null:
		return
	blow(false)
	if is_instance_valid(hum):
		hum.stop()
	driving.give_back()
	driving = null
	game._show_consoles()
	game._name_plates()
	if say:
		game.say("The crew has it again")


## A hand on the controller or on the brake.
func handle(id: String, to: int) -> void:
	var q := driving
	if id == "Brake":
		to = clampi(to, 0, 2)
		if to == q.valve:
			return
		if q.tripped:
			return
		q.valve = to
		if to == 2:
			_hear("air_doors", q.engine.global_position, -8.0, 0.8)
	else:
		to = clampi(to, 0, 3)
		if to == q.notch or q.tripped:
			return
		if to > 0 and q.open > 0.0:
			game.say("Shut the doors first")
		elif to > 0 and q.room_ahead() < 3.0:
			game.say("The gates are shut for a train" if q.shut else "There is a train standing just ahead")
		elif to > q.notch and q.valve > 0:        # nobody pulls against the brake
			q.valve = 0
		q.notch = to
	game.sounds.notch()


func doors(want: bool) -> void:
	var q := driving
	if q == null or want == q.wide:
		return
	if not want:
		q.wide = false
		_hear("air_doors", q.engine.global_position)
		return
	if q.speed > 0.05:
		game.say("The doors only open when the train is standing")
		game.sounds.touch("refuse")
		return
	var at := q.nearest()
	if absf(at[1]) > 14.0:
		game.say("There is nowhere to get out here")
		game.sounds.touch("refuse")
		return
	q.notch = 0
	q.side = q.marks[at[0]][2]
	q.wide = true
	if absf(at[1]) > NEAR:
		_hear("air_doors", q.engine.global_position)
		game.say("%.0f cm %s: too far for anybody to get on" % [absf(at[1]), "past the mark" if at[1] > 0.0 else "short of the mark"])
		return
	if q.here < 0:
		q.here = at[0]
		q.next = at[0]
		q.held = 0.0
		_arrived(q, q.marks[at[0]])
	game.say("Right on the mark" if absf(at[1]) < 0.5 else "%.1f cm %s: well stopped" % [absf(at[1]), "past the mark" if at[1] > 0.0 else "short of the mark"])


func blow(on: bool) -> void:
	if driving == null:
		return
	if driving in trams:
		if on:
			_hear("tram_gong", driving.engine.global_position, 4.0)
		return
	if horn == null or not is_instance_valid(horn):
		horn = _voice("horn_low")
	if horn == null:
		return
	if on:
		horn.global_position = driving.engine.global_position
		horn.pitch_scale = 1.45
		horn.volume_db = _near(horn.global_position) - 12.0
		horn.play()
	else:
		horn.stop()


func _voice(id: String) -> AudioStreamPlayer3D:
	if root == null or not game.sounds.bank.has(id):
		return null
	var p := AudioStreamPlayer3D.new()
	p.stream = game.sounds.bank[id]
	p.bus = "Trains"
	p.attenuation_model = AudioStreamPlayer3D.ATTENUATION_DISABLED
	root.add_child(p)
	return p


## The keys, which are those of the engines: a notch at a time, and again if they are held.
func keys(delta: float) -> void:
	var turn := int(game.settings.held(KEY_UP)) - int(game.settings.held(KEY_DOWN))
	again -= delta
	if turn != 0 and (turn != held_key or again <= 0.0):
		handle("Regulator", driving.notch + turn)
		again = 0.5
	held_key = turn
	if game.settings.held(KEY_SPACE):
		driving.notch = 0
		if driving.valve != 2:
			handle("Brake", 2)
		braked = true
	elif braked:
		braked = false
		if driving.speed > 0.0:              # standing, it stays on
			handle("Brake", 0)


## With every picture, for the one that is being driven.
func glide(delta: float) -> void:
	var q := driving
	if q == null or root == null:
		return
	q.drive(delta)
	if q.told != "":
		game.say(q.told)
		game.sounds.touch("refuse")
		q.told = ""
	if hum == null or not is_instance_valid(hum):
		hum = _voice("dodgem_hum")
	if hum:
		var on: bool = q.speed > 0.2
		if on and not hum.playing:
			hum.play(0.6)
		elif not on and hum.playing:
			hum.stop()
		hum.global_position = q.engine.global_position
		hum.pitch_scale = 0.5 + 0.9 * q.speed / q.top_speed
		hum.volume_db = _near(hum.global_position) - (14.0 if q.notch > 0 else 21.0)


## Where the motorman looks out from, and where to.
func eye() -> Array:
	var front: float = 8.1 if driving in trams else 9.1
	return [driving.engine.to_global(Vector3(front, 3.15, 0.35)), driving.engine.to_global(Vector3(front + 14.0, 2.3, 0.35))]


# --- streets ----------------------------------------------------------------------

func _build() -> void:
	root = Node3D.new()
	add_child(root)
	_pave()
	_cut()
	_elevate()
	_rails()
	_traffic()
	_gather()


func _mesh(mesh: Mesh, paint: String, shadow := true) -> MeshInstance3D:
	var m := MeshInstance3D.new()
	m.mesh = mesh
	m.material_override = game.surf.get_material(paint)
	if not shadow:
		m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(m)
	return m


func _box(a: Vector3, b: Vector3, paint: String) -> void:
	var t := SurfaceTool.new()                 # measured in centimetres, so that no texture is stretched
	t.begin(Mesh.PRIMITIVE_TRIANGLES)
	var low := a.min(b)
	var size := (b - a).abs()
	for f in [[Vector3.RIGHT, Vector3.BACK, Vector3.UP], [Vector3.LEFT, Vector3.BACK, Vector3.UP], [Vector3.UP, Vector3.RIGHT, Vector3.BACK], [Vector3.DOWN, Vector3.RIGHT, Vector3.BACK], [Vector3.BACK, Vector3.RIGHT, Vector3.UP], [Vector3.FORWARD, Vector3.RIGHT, Vector3.UP]]:
		var n: Vector3 = f[0]
		var from: Vector3 = low + size * n.max(Vector3.ZERO)
		var u: Vector3 = f[1] * size
		var v: Vector3 = f[2] * size
		var q := [from, from + u, from + u + v, from + v]
		if f[1].cross(f[2]).dot(n) > 0.0:
			q.reverse()
		for k in [0, 1, 2, 0, 2, 3]:
			t.set_normal(n)
			t.set_uv(Vector2(q[k].dot(f[1]), q[k].dot(f[2])))
			t.add_vertex(q[k])
	_mesh(t.commit(), paint)


## A layer of the street, with the wells left open where the steps go down.
func _holed(x0: float, x1: float, z0: float, z1: float, y0: float, y1: float, paint: String) -> void:
	_box(Vector3(x0, y0, z0), Vector3(x1, y1, Downtown.WELL.x), paint)
	_box(Vector3(x0, y0, Downtown.WELL.y), Vector3(x1, y1, z1), paint)
	var x := x0
	for w in Downtown.WELLS + [x1 + 2.5]:
		_box(Vector3(x, y0, Downtown.WELL.x), Vector3(w - 2.5, y1, Downtown.WELL.y), paint)
		x = w + 2.5


## A flat piece of any outline, with edges so deep.
func _plate(outline: PackedVector2Array, y: float, deep: float, paint: String) -> void:
	var t := SurfaceTool.new()
	t.begin(Mesh.PRIMITIVE_TRIANGLES)
	var tri := Geometry2D.triangulate_polygon(outline)
	for k in range(0, tri.size(), 3):
		var q := [outline[tri[k]], outline[tri[k + 1]], outline[tri[k + 2]]]
		if (q[1] - q[0]).cross(q[2] - q[0]) < 0.0:
			q.reverse()
		for p in q:
			t.set_normal(Vector3.UP)
			t.set_uv(p)
			t.add_vertex(Vector3(p.x, y, p.y))
	var turn := Geometry2D.is_polygon_clockwise(outline)
	for i in outline.size():
		var a := outline[i]
		var b := outline[(i + 1) % outline.size()]
		if turn:
			var c := a
			a = b
			b = c
		var out := (b - a).normalized().orthogonal()
		for p in [[a, y], [b, y], [b, y - deep], [a, y], [b, y - deep], [a, y - deep]]:
			t.set_normal(Vector3(out.x, 0, out.y))
			t.set_uv(Vector2(p[0].x + p[0].y, p[1]))
			t.add_vertex(Vector3(p[0].x, p[1], p[0].y))
	_mesh(t.commit(), paint)


func _line(t: SurfaceTool, pts: PackedVector2Array, wide: float, y: float, dash := 0.0, gap := 0.0) -> void:
	var gone := 0.0
	for i in pts.size() - 1:
		var a := pts[i]
		var l := a.distance_to(pts[i + 1])
		if l < 0.001:
			continue
		var on := (pts[i + 1] - a) / l
		var s := on.orthogonal() * wide / 2.0
		var at := 0.0
		while at < l - 0.001:
			var end := l
			var show := true
			if dash > 0.0:
				var f := fposmod(gone + at, dash + gap)
				show = f < dash
				end = minf(l, at + maxf((dash if show else dash + gap) - f, 0.01))
			if show:
				var q := [a + on * at + s, a + on * end + s, a + on * end - s, a + on * at - s]
				for k in [0, 1, 2, 0, 2, 3]:
					t.set_normal(Vector3.UP)
					t.add_vertex(Vector3(q[k].x, y, q[k].y))
			at = end
		gone += l


func _pave() -> void:
	var a := Downtown.AREA
	var w := Downtown.WEST
	var yard := Downtown.YARD
	var k := Downtown.KERB
	_plate(PackedVector2Array([Vector2(w, 157.0), Vector2(a.end.x, 157.0), Vector2(a.end.x, Downtown.PIT.position.y), Vector2(w, Downtown.PIT.position.y)]), 0.0, 0.5, "Street")
	var block := Downtown.ring(7.4)
	_plate(block.slice(0, block.size() - 1), 0.0, 0.5, "Street")
	for q in [[0, 121.0, yard.position.y + 0.4], [0, yard.end.y - 0.4, 158.0], [1, 121.0, 158.0]]:
		var x: float = Downtown.CROSS[q[0]]
		_plate(PackedVector2Array([Vector2(x - 5.0, q[1]), Vector2(x + 5.0, q[1]), Vector2(x + 5.0, q[2]), Vector2(x - 5.0, q[2])]), -0.004, 0.5, "Street")
	for x in [[w, Downtown.PIT.position.x], [Downtown.PIT.end.x, a.end.x]]:
		_plate(PackedVector2Array([Vector2(x[0], Downtown.PIT.position.y), Vector2(x[1], Downtown.PIT.position.y), Vector2(x[1], a.end.y), Vector2(x[0], a.end.y)]), 0.0, 0.5, "Street")
	var disc := PackedVector2Array()
	var island := PackedVector2Array()
	for n in 48:
		disc.append(Downtown.CIRCLE + Vector2.from_angle(TAU * n / 48.0) * 6.8)
		island.append(Downtown.CIRCLE + Vector2.from_angle(TAU * n / 48.0) * 2.5)
	_plate(disc, -0.002, 0.4, "Street")
	_plate(island, k, k, "Sidewalk")
	for q in Downtown.TREES:
		_plate(PackedVector2Array([Vector2(q[0] - 0.75, q[1] - 0.75), Vector2(q[0] + 0.75, q[1] - 0.75), Vector2(q[0] + 0.75, q[1] + 0.75), Vector2(q[0] - 0.75, q[1] + 0.75)]), k + 0.015, 0.05, "Earth")
	# over the railway: planks between the rails and up to them
	var x0: float = Downtown.CROSS[0]
	var top: float = game.plan.rail_top
	for q in [[yard.position.y + 0.4, 133.6, 0.0], [133.9, 135.1, 0.0], [135.4, 138.8, 0.0], [139.1, 140.3, 0.0], [140.6, yard.end.y - 0.4, 0.0]]:
		_box(Vector3(x0 - 4.6, -0.3, q[0]), Vector3(x0 + 4.6, top - 0.03, q[1]), "Sleeper")
	# pavements, on both sides of the ring and along the avenue
	var mid: float = (Downtown.SIDES[0] + Downtown.SIDES[1]) / 2.0
	var inner := Downtown.ring(-7.0)
	_plate(inner.slice(0, inner.size() - 1), k, k, "Sidewalk")
	var out := Downtown.BEND + 7.0
	var far := Downtown.BEND + Downtown.WALK
	var arc := func(e: int, from: float, to: float, r: float) -> PackedVector2Array:
		var q := PackedVector2Array()
		for i in 21:
			q.append(Vector2(Downtown.ENDS[e], mid) + Vector2.from_angle(lerpf(from, to, i / 20.0)) * r)
		return q
	var up := asin((mid - Downtown.NORTH) / far)           # where the pavement round the curve meets the others
	var down := asin((Downtown.SOUTH - mid) / far)
	var north := PackedVector2Array([a.position, Vector2(a.end.x, a.position.y), Vector2(a.end.x, Downtown.NORTH)])
	north.append_array(arc.call(1, -up, 0.0, far))
	north.append_array(arc.call(1, 0.0, -PI / 2.0, out))
	north.append_array(arc.call(0, -PI / 2.0, -PI, out))
	north.append_array(arc.call(0, -PI, -PI + up, far))
	north.append(Vector2(a.position.x, Downtown.NORTH))
	_plate(north, k, k, "Sidewalk")
	var road: float = Downtown.AVENUE.x
	var line: float = yard.position.y
	var west: PackedVector2Array = arc.call(0, PI, PI / 2.0, out)
	west.append_array([Vector2(x0 - 4.6, mid + out), Vector2(x0 - 4.6, line), Vector2(a.position.x, line), Vector2(a.position.x, Downtown.SOUTH)])
	west.append_array(arc.call(0, PI - down, PI, far))
	_plate(west, k, k, "Sidewalk")
	var east: PackedVector2Array = arc.call(1, 0.0, PI / 2.0, out)
	var x1: float = Downtown.CROSS[1]
	east.append_array([Vector2(x1 + 4.6, mid + out), Vector2(x1 + 4.6, road), Vector2(a.end.x, road), Vector2(a.end.x, Downtown.SOUTH)])
	east.append_array(arc.call(1, down, 0.0, far))
	_plate(east, k, k, "Sidewalk")
	_plate(PackedVector2Array([Vector2(x0 + 4.6, mid + out), Vector2(x1 - 4.6, mid + out), Vector2(x1 - 4.6, line), Vector2(x0 + 4.6, line)]), k, k, "Sidewalk")
	_plate(PackedVector2Array([Vector2(644.0, yard.end.y), Vector2(x0 - 4.6, yard.end.y), Vector2(x0 - 4.6, road), Vector2(w, road), Vector2(w, road - 3.0), Vector2(644.0, road - 3.0)]), k, k, "Sidewalk")
	_plate(PackedVector2Array([Vector2(x0 + 4.6, yard.end.y), Vector2(x1 - 4.6, yard.end.y), Vector2(x1 - 4.6, road), Vector2(x0 + 4.6, road)]), k, k, "Sidewalk")
	_holed(w, a.end.x, Downtown.AVENUE.y, a.end.y, -0.35, k, "Sidewalk")
	# paint
	var white := SurfaceTool.new()
	white.begin(Mesh.PRIMITIVE_TRIANGLES)
	var z := 169.3
	_line(white, PackedVector2Array([Vector2(w + 12.0, z), Vector2(a.end.x, z)]), 0.14, 0.02, 2.4, 2.4)
	_line(white, Downtown.ring(0.0), 0.14, 0.02, 2.4, 2.4)
	for x in Downtown.CROSS:                 # where people cross
		for i in 9:
			_line(white, PackedVector2Array([Vector2(x - 4.0 + i, 157.2), Vector2(x - 4.0 + i, 159.6)]), 0.45, 0.02)
			_line(white, PackedVector2Array([Vector2(x - 4.0 + i, 123.6), Vector2(x - 4.0 + i, 126.0)]), 0.45, 0.02)
		for s in [-6.6, 6.6]:
			for i in 13:
				_line(white, PackedVector2Array([Vector2(x + s - 1.2, 160.8 + i), Vector2(x + s + 1.2, 160.8 + i)]), 0.45, 0.02)
	_mesh(white.commit(), "White", false)
	var joints := SurfaceTool.new()
	joints.begin(Mesh.PRIMITIVE_TRIANGLES)
	for x in range(int(w) + 2, int(a.end.x), 3):
		for q in [[157.6, 160.0], [173.7, 177.0], [66.1, 69.9]]:
			if q[0] < 153.0 and (x < 659 or x > 810) or q[1] == 160.0 and Downtown.CROSS.any(func(c): return absf(x - c) < 4.7):
				continue
			_line(joints, PackedVector2Array([Vector2(x, q[0]), Vector2(x, q[1])]), 0.05, k + 0.012)
	_mesh(joints.commit(), "Groove", false)


## The front of the table: the street in section, and what is under it.
func _cut() -> void:
	var p := Downtown.PIT
	var x0 := p.position.x
	var x1 := p.end.x
	# the street over the back of it, in layers
	_box(Vector3(x0, -0.35, p.position.y), Vector3(x1, 0.0, Downtown.AVENUE.y), "Street")
	_holed(x0, x1, p.position.y, Downtown.EDGE - 0.06, -2.5, -0.35, "Earth")
	_holed(x0, x1, p.position.y, Downtown.EDGE, -3.7, -2.5, "OldConcrete")
	for x in range(int(x0) + 6, int(x1), 16):        # pipes in the ground
		_box(Vector3(x, -1.9, Downtown.EDGE - 0.1), Vector3(x + 0.9, -1.0, Downtown.EDGE + 0.05), "Terracotta" if x % 32 < 16 else "Iron")
	# the floor, the walls at the ends with a hole for each track, and the dark beyond
	_box(Vector3(x0 - 26.0, Downtown.BED - 0.6, 166.0), Vector3(x1 + 26.0, Downtown.BED, 189.6), "OldConcrete")
	for s in [-1.0, 1.0]:
		var a: float = x0 if s < 0.0 else x1
		for q in [[p.position.y - 0.4, 170.7, Downtown.BED, 0.05], [174.5, 182.0, Downtown.BED, 0.05], [185.8, 189.7, Downtown.BED, 0.05], [170.7, 174.5, -6.3, -3.7], [182.0, 185.8, -6.3, 0.05]]:
			_box(Vector3(a - 0.3, q[2], q[0]), Vector3(a + 0.5, q[3], q[1]), "OldConcrete")
		var b: float = a + s * 30.0
		for q in [[Vector3(a, -6.2, 166.0), Vector3(b, -6.0, 189.5)], [Vector3(a, Downtown.BED, 166.0), Vector3(b, -6.0, 166.2)], [Vector3(a, Downtown.BED, 189.4), Vector3(b, -6.0, 189.6)], [Vector3(b, Downtown.BED, 166.0), Vector3(b + 0.2, -6.0, 189.6)], [Vector3(a + s * 0.5, Downtown.BED, 176.6), Vector3(a + s * 18.0, -6.0, 180.0)]]:
			_box(q[0], q[1], "Groove")
	_box(Vector3(PLATFORM.position.x, Downtown.BED, PLATFORM.position.y), Vector3(PLATFORM.end.x, SILL, PLATFORM.end.y), "OldConcrete")
	for z in [PLATFORM.position.y, PLATFORM.end.y - 0.3]:          # along both edges
		_box(Vector3(PLATFORM.position.x, SILL, z), Vector3(PLATFORM.end.x, SILL + 0.012, z + 0.3), "CastYellow")
	_many("tile_wall", range(int(x0) + 4, int(x1) - 2, 8).map(func(x): return Transform3D(Basis.IDENTITY, Vector3(x + 0.0, SILL, p.position.y + 0.3))))
	_box(Vector3(x0, Downtown.BED, p.position.y), Vector3(x1, SILL, p.position.y + 0.3), "OldConcrete")
	for x in [674, 731, 788]:
		game._put("tile_name", Vector3(x, SILL + 2.5, p.position.y + 0.32), 0.0, root)
	_many("metro_column", range(666, 804, 9).filter(func(x): return STAIRS.all(func(s): return absf(s - x) > 5.6)).map(func(x): return Transform3D(Basis.IDENTITY, Vector3(x, SILL, 176.4))))
	game._put("metro_stair", Vector3(STAIRS[0], SILL, 176.0), 0.0, root)
	game._put("metro_stair", Vector3(STAIRS[1], SILL, 176.0), PI, root)
	for x in [709, 731, 753]:
		game._put("bench", Vector3(x, SILL, 178.0), 0.0, root)
	# lamps under the roof: a shade each, and one light for every third
	var n := 0
	for x in range(int(x0) + 8, int(x1), 9):
		_box(Vector3(x - 1.2, -3.85, 173.9), Vector3(x + 1.2, -3.7, 174.3), "Lamp")
		if n % 4 == 1:
			var l := OmniLight3D.new()
			l.position = Vector3(x, -4.6, 176.5)
			l.omni_range = 24.0
			lamps.append(l)
			l.light_color = Color(1.0, 0.9, 0.72)
			l.shadow_enabled = false
			root.add_child(l)
		n += 1
	# a railing along the edge of the pavement
	var bars: Array = []
	for x in range(int(x0), int(x1) + 1, 3):
		bars.append(Transform3D(Basis.from_scale(Vector3(0.07, 1.0, 0.07)), Vector3(x, 0.66, Downtown.EDGE - 0.15)))
	for y in [0.65, 1.15]:
		bars.append(Transform3D(Basis.from_scale(Vector3(x1 - x0, 0.06, 0.06)), Vector3((x0 + x1) / 2.0, y, Downtown.EDGE - 0.15)))
	var bar := BoxMesh.new()
	bar.material = game.surf.get_material("IronPaint")
	_scatter(bar, bars)


func _many(model: String, spots: Array) -> void:
	_scatter(game._mesh_of(model), spots)


func _scatter(mesh: Mesh, spots: Array) -> void:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = mesh
	mm.instance_count = spots.size()
	for i in spots.size():
		mm.set_instance_transform(i, spots[i])
		mm.set_instance_color(i, Color.WHITE)
	var m := MultiMeshInstance3D.new()
	m.multimesh = mm
	root.add_child(m)


# --- the lines ----------------------------------------------------------------------

func _reverse(p: PackedVector2Array) -> PackedVector2Array:
	var q := p.duplicate()
	q.reverse()
	return q


func _elevate() -> void:
	var deck: Array = []
	var mid: float = (Downtown.SIDES[0] + Downtown.SIDES[1]) / 2.0
	for z in Downtown.SIDES:
		var n := roundi((Downtown.ENDS[1] - Downtown.ENDS[0]) / 8.0)
		for k in n:
			deck.append(Transform3D(Basis.IDENTITY, Vector3(Downtown.ENDS[0] + 8.0 * (k + 0.5), Downtown.EL, z)))
	var turn := 16
	for e in 2:
		for k in turn:
			var a: float = PI * (k + 0.5) / turn + (PI / 2.0 if e == 0 else -PI / 2.0)
			var at := Vector2(Downtown.ENDS[e], mid) + Vector2.from_angle(a) * Downtown.BEND
			deck.append(Transform3D(Basis(Vector3.UP, -(a + PI / 2.0)) * Basis.from_scale(Vector3(PI * (Downtown.BEND + 2.5) / turn / 8.0, 1, 1)), Vector3(at.x, Downtown.EL - 0.004 * (k % 2), at.y)))
	_many("el_deck", deck)
	var legs: Array = []
	for z in Downtown.SIDES:
		for x in [660.0, 685.0, 702.0, 719.0, 743.0, 760.0, 776.0, 809.0]:
			legs.append(Transform3D(Basis.IDENTITY, Vector3(x, Downtown.EL, z)))
	for e in 2:
		for k in 3:
			var a: float = PI * (k + 1) / 4.0 + (PI / 2.0 if e == 0 else -PI / 2.0)
			var at := Vector2(Downtown.ENDS[e], mid) + Vector2.from_angle(a) * Downtown.BEND
			legs.append(Transform3D(Basis(Vector3.UP, -(a + PI / 2.0)), Vector3(at.x, Downtown.EL, at.y)))
	_many("el_bent", legs)
	for z in Downtown.SIDES:
		game._put("el_station", Vector3(731, Downtown.EL, z), 0.0, root)


func _lay(pts: PackedVector2Array, y: float, profile: Array, paint := "Tyre") -> void:
	var ups := PackedFloat32Array()
	ups.resize(pts.size())
	ups.fill(y)
	var mesh := ArrayMesh.new()
	Trackwork.surface(mesh, [Trackwork.sweep(pts, -HALF, profile, ups), Trackwork.sweep(pts, HALF, profile, ups)], game.surf.get_material(paint))
	var m := MeshInstance3D.new()
	m.mesh = mesh
	root.add_child(m)


func _start(path: PackedVector2Array, y: float, model: String, trains: int, n: int, gap: float, axle: float, r: float, fast: float, stops: Array, told: Callable) -> Array:
	var out := []
	for k in trains:
		var q := Line.new()
		root.add_child(q)
		q.fit(game, path, y, model, n, gap, axle, r)
		q.top_speed = fast
		q.reached = told
		var from: Array = stops.map(func(s): return [fposmod(q.along(s[0]) + s[1], q.long), s[2], s[3]])
		from.sort_custom(func(a, b): return a[0] < b[0])
		q.marks = from
		q.at = fposmod(q.long * k / trains + 20.0, q.long)
		var least := INF
		for i in from.size():
			var d := fposmod(from[i][0] - q.at, q.long)
			if d < least:
				least = d
				q.next = i
		q._place()
		out.append(q)
	for k in trains:
		out[k].ahead = out[(k + 1) % trains]
	return out


func _rails() -> void:
	# the subway: seen along the front and the back of the platform, and round out of sight at each end
	var ring := PackedVector2Array()
	var mid := (FRONT + REAR) / 2.0
	var r := (FRONT - REAR) / 2.0
	for k in 17:
		ring.append(Vector2(837.0, mid) + Vector2.from_angle(PI / 2.0 - PI * k / 16.0) * r)
	for k in 17:
		ring.append(Vector2(626.0, mid) + Vector2.from_angle(-PI / 2.0 - PI * k / 16.0) * r)
	ring.append(ring[0])
	var ups := PackedFloat32Array()
	ups.resize(ring.size())
	ups.fill(Downtown.BED)
	Narrow.lay(game, ring, ups, root, HALF, 0.72)
	subway = _start(ring, Downtown.BED, "subway_car", 2, 3, 17.9, 6.2, 0.48, 17.0, [[Vector2(731, FRONT), 27.0, 13.0, -1], [Vector2(731, REAR), 27.0, 13.0, -1]], _arrived)
	for s in [-1.0, 1.0]:                    # one train each way on the elevated line
		var way := Downtown.ring(2.6 * s)
		if s > 0.0:
			way = _reverse(way)
		_lay(way, Downtown.EL, RAIL)
		el += _start(way, Downtown.EL, "el_car", 1, 2, 17.9, 6.2, 0.48, 13.0, [[Vector2(731, Downtown.SIDES[0]), 18.0, 11.0, 1 if s > 0.0 else -1], [Vector2(731, Downtown.SIDES[1]), 18.0, 11.0, 1 if s > 0.0 else -1]], _arrived)
	# and the streetcars, whose rails lie flush with the street
	var z: float = Downtown.AVENUE.x + 3.85
	var far: float = Downtown.SIDES[1] + 2.2
	var street := Narrow.rounded([Vector2(Downtown.CROSS[0], z), Vector2(Downtown.CROSS[1], z), Vector2(Downtown.CROSS[1], far), Vector2(Downtown.CROSS[0], far)], 13.0)
	for q in [[0.15, 0.011, "Groove"], [0.055, 0.02, "Tyre"]]:
		_lay(street, 0.0, [Vector2(-q[0], q[1]), Vector2(q[0], q[1])], q[2])
	trams = _start(street, -Narrow.TOP, "streetcar", 2, 1, 0.0, 4.2, 0.38, 9.0, [[Vector2(718, z), 6.0, 7.0, 1], [Vector2(744, far), 6.0, 7.0, 1]], _arrived)
	for q in trams:
		q.gate = q.along(Vector2(Downtown.CROSS[0], 127.2)) - 5.4
	for s in [-1.0, 1.0]:                    # one each side, hinged on the left
		var g: Node3D = game._put("gate", Vector3(Downtown.CROSS[0] - s * 2.3, 0.0, 137.1 + s * 6.2), 0.0, root)
		var turn: float = 0.0 if s > 0.0 else PI
		gates.append([g, turn, turn - PI / 2.0])
		g.rotation.y = turn - PI / 2.0
	var wire := PackedVector2Array(street)
	var high := PackedFloat32Array()
	high.resize(wire.size())
	high.fill(6.18)
	var mesh := ArrayMesh.new()
	Trackwork.surface(mesh, [Trackwork.sweep(wire, 0.0, [Vector2(-0.03, 0), Vector2(0, 0.03), Vector2(0.03, 0), Vector2(0, -0.03), Vector2(-0.03, 0)], high)], game.surf.get_material("Copper"))
	_mesh(mesh, "Copper", false)
	var poles: Array = []
	for x in range(690, 780, 18):
		poles.append(Transform3D(Basis(Vector3.UP, PI), Vector3(x, 0.0, z - 4.95)))
	for x in Downtown.CROSS:
		poles.append(Transform3D(Basis(Vector3.UP, PI / 2.0 if x > 744.0 else -PI / 2.0), Vector3(x + (4.9 if x > 744.0 else -4.9), 0.0, 149.0)))
	_many("wire_pole", poles)


## The gates are shut while a train is near and moving, or is on the crossing; but never on a streetcar.
func _mind_gates(delta: float) -> void:
	var at := Vector2(Downtown.CROSS[0], (Downtown.RAILS[0] + Downtown.RAILS[1]) / 2.0)
	var coming := false
	for t in game.railway.trains:
		var moving: bool = absf(t.speed) > 0.05 or t.engines().any(func(e): return e.regulator > 0.02)
		for q in t.samples():
			if q.distance_to(at) < (46.0 if moving else 7.5) and q.y > Downtown.YARD.position.y - 24.0:
				coming = true
	var on_it: bool = trams.any(func(q): return fposmod(q.at - q.gate, q.long) < 30.0)
	for q in trams:
		q.shut = coming or closed > 0.02
	closed = move_toward(closed, 1.0 if coming and not on_it else 0.0, delta * 0.7)
	for g in gates:
		g[0].rotation.y = lerp_angle(g[2], g[1], smoothstep(0.0, 1.0, closed))


func _near(p: Vector3) -> float:
	return game.near(p)


func _hear(id: String, p: Vector3, more := 0.0, pitch := 1.0) -> void:
	if game.sounds.bank.has(id) and _near(p) > -16.0:
		game.sounds._play(id, _near(p) - 15.0 + more, pitch * randf_range(0.97, 1.03), p)


func _arrived(q, mark: Array) -> void:
	q.rest = mark[1] * randf_range(0.9, 1.3)
	q.side = mark[2]
	if q in trams:
		q.rest = mark[1]
		_hear("tram_gong", q.engine.global_position)
	else:
		_hear("air_doors", q.engine.global_position)
	if q in subway:
		_call(q)


func _rattle(delta: float) -> void:
	joint -= delta
	if joint > 0.0:
		return
	joint = 0.62
	for q in el:
		if q.speed > 4.0:
			_hear("el_joint", q.engine.global_position, -6.0, 0.8 + q.speed / 50.0)
	for q in subway:
		var gap: float = fposmod(q.marks[q.next][0] - q.at, q.long)
		if q.here < 0 and gap < 70.0 and not q.has_meta("coming"):
			q.set_meta("coming", true)
			_hear("metro_in", Vector3(731, -7, 179))
		elif q.here >= 0:
			q.remove_meta("coming")


# --- traffic ------------------------------------------------------------------------

func _traffic() -> void:
	lanes = []
	var avenue := PackedVector2Array([Vector2(852.0, 171.0), Vector2(640.0, 171.0)])       # down one side, round the circle and back
	for k in 25:
		avenue.append(Downtown.CIRCLE + Vector2.from_angle(PI / 2.0 + PI * k / 24.0) * 4.6)
	for k in range(1, 9):
		avenue.append(Vector2(626.0 + 2.0 * k, lerpf(162.2, 167.5, smoothstep(0.0, 8.0, k))))
	avenue.append(Vector2(852.0, 167.5))
	for q in [[Downtown.ring(-2.2), true], [avenue, false]]:
		var from := PackedFloat32Array([0.0])
		for i in range(1, q[0].size()):
			from.append(from[-1] + q[0][i].distance_to(q[0][i - 1]))
		lanes.append([q[0], from, q[1]])
	cars = []
	for row in [[0, ["yellow_cab", "car", "yellow_cab", "lorry", "car", "yellow_cab"]], [1, ["yellow_cab", "bus", "car", "car", "yellow_cab", "car"]]]:
		var all: float = lanes[row[0]][1][-1]
		for k in row[1].size():
			var n: Node3D = game._put(row[1][k], Vector3.ZERO, 0.0, root)
			cars.append({"node": n, "lane": row[0], "at": all * (k + 0.3) / row[1].size(), "speed": 5.0, "top": randf_range(7.5, 9.5), "size": {"bus": 6.0, "lorry": 4.4}.get(row[1][k], 2.9), "halt": 0.0})


func _on(lane: int, d: float) -> Array:
	var pts: PackedVector2Array = lanes[lane][0]
	var from: PackedFloat32Array = lanes[lane][1]
	d = fposmod(d, from[-1]) if lanes[lane][2] else clampf(d, 0.0, from[-1])
	var i := clampi(from.bsearch(d) - 1, 0, pts.size() - 2)
	return [pts[i].lerp(pts[i + 1], (d - from[i]) / maxf(from[i + 1] - from[i], 0.001)), (pts[i + 1] - pts[i]).normalized()]


func _drive(delta: float) -> void:
	for c in cars:
		var all: float = lanes[c.lane][1][-1]
		var room := INF
		for o in cars:
			if o != c and o.lane == c.lane:
				var gap: float = o.at - c.at
				if lanes[c.lane][2]:
					gap = fposmod(gap, all)
				if gap > 0.0:
					room = minf(room, gap - o.size - c.size - 1.0)
		c.halt -= delta
		if c.halt < -40.0 and randf() < delta * 0.02:        # somebody gets in or out
			c.halt = randf_range(2.0, 4.0)
		var want: float = 0.0 if c.halt > 0.0 else minf(c.top, sqrt(maxf(room, 0.0) * 6.0))
		c.speed = move_toward(c.speed, want, delta * (4.0 if want > c.speed else 9.0))
		c.at += minf(c.speed * delta, maxf(room, 0.0))
		if c.at > all:
			c.at -= all
			if not lanes[c.lane][2] and cars.any(func(o): return o != c and o.lane == c.lane and o.at < o.size + c.size + 2.0):
				c.at = all                        # wait outside until there is room
		var a := _on(c.lane, c.at + c.size * 0.55)
		var b := _on(c.lane, c.at - c.size * 0.55)
		var way: Vector2 = a[1] if a[0].distance_to(b[0]) < 0.5 else a[0] - b[0]
		var p: Vector2 = (a[0] + b[0]) / 2.0
		c.node.position = Vector3(p.x, 0.0, p.y)
		c.node.rotation.y = -way.angle()
		c.node.visible = lanes[c.lane][2] or c.at > c.size and c.at < all - c.size


# --- people -------------------------------------------------------------------------

func _gather() -> void:
	var k := Downtown.KERB
	walks = [
		[Downtown.ring(-9.0), k], [Downtown.ring(-8.3), k],
		[PackedVector2Array([Vector2(632, 67.8), Vector2(660, 67.8), Vector2(845, 67.8)]), k],
		[PackedVector2Array([Vector2(630, 158.9), Vector2(668, 158.9)]), k],
		[PackedVector2Array([Vector2(681, 158.9), Vector2(783, 158.9)]), k],
		[PackedVector2Array([Vector2(795, 158.9), Vector2(845, 158.9)]), k],
		[PackedVector2Array([Vector2(630, 176.1), Vector2(680, 176.4), Vector2(689, 176.4), Vector2(844, 176.1)]), k],
		[PackedVector2Array([Vector2(688, 175.0), Vector2(770, 175.0)]), k],
		[PackedVector2Array([Vector2(681, 125.4), Vector2(714, 125.9), Vector2(783, 125.9)]), k],
	]
	for l in DECK_LOOKS.size():
		var m := MultiMeshInstance3D.new()
		m.multimesh = MultiMesh.new()
		m.multimesh.transform_format = MultiMesh.TRANSFORM_3D
		m.multimesh.use_custom_data = true
		m.multimesh.use_colors = true
		m.multimesh.mesh = game._mesh_of(DECK_LOOKS[l])
		m.multimesh.instance_count = WALKERS[l] + WAITING[l]
		m.custom_aabb = AABB(Vector3(610, -14, 63), Vector3(244, 30, 128))
		root.add_child(m)
		draw.append(m)
		for j in m.multimesh.instance_count:
			m.multimesh.set_instance_color(j, Color.WHITE)
			var small := l > 2
			var p := {"step": randf() * 6.0, "wide": 0.0, "leg": 0.58 if small else 0.86, "pace": randf_range(1.1, 1.6) * (1.25 if small else 1.0), "going": false, "wait": randf_range(0.0, 12.0), "face": randf() * TAU, "to": [], "hid": false}
			if j < WALKERS[l]:
				p.walk = (folk.size() * 7) % walks.size()
				var w: PackedVector2Array = walks[p.walk][0]
				p.leg_of = randi() % (w.size() - 1)
				p.way = 1 if randf() < 0.5 else -1
				p.off = Vector2(randf_range(-0.5, 0.5), randf_range(-0.4, 0.4))
				p.at = w[p.leg_of].lerp(w[p.leg_of + 1], randf()) + p.off
				p.y = walks[p.walk][1]
				p.under = false
			else:
				p.under = true
				p.at = _stand()
				p.y = SILL
				p.face = PI / 2.0 * (1 if randf() < 0.5 else -1)
			folk.append(p)


## Somewhere to wait on the platform, out of the way of the stairs.
func _stand() -> Vector2:
	return Vector2(randf_range(705.0, 754.0), randf_range(177.4, 181.0) if randf() < 0.75 else randf_range(175.2, 175.8))


## A train has come in: some of those waiting get on it, and others get off.
func _call(q) -> void:
	var doors: Array = []
	var z: float = PLATFORM.end.y if q.engine.position.z > 178.0 else PLATFORM.position.y
	for c in q.cars():
		for x in [-5.3, 0.0, 5.3]:
			if Rect2(PLATFORM).grow(-1.0).has_point(Vector2(c.position.x + x, 178.0)):
				doors.append(Vector2(c.position.x + x, z))
	if doors.is_empty():
		return
	for p in folk:
		if not p.under:
			continue
		if p.hid and randf() < 0.6:                  # gets off, and goes up to the street
			p.hid = false
			p.at = doors.pick_random() + Vector2(0, -0.6 if z > 178.0 else 0.6)
			p.face = -PI / 2.0 if z > 178.0 else PI / 2.0
			p.wait = randf_range(1.6, 4.0)
			var s: int = 0 if p.at.x < 731.0 else 1
			var foot := Vector2(STAIRS[s] + (4.9 if s == 0 else -4.9), 176.0)
			p.to = [Vector2(p.at.x, 178.9), Vector2(foot.x + (2.0 if s == 0 else -2.0), 178.4), foot, foot + Vector2(-9.0 if s == 0 else 9.0, 0)]
			p.then = "up"
		elif not p.hid and p.to.is_empty() and randf() < 0.5:
			var best: Vector2 = doors[0]
			for d in doors:
				if d.distance_to(p.at) < best.distance_to(p.at):
					best = d
			if best.distance_to(p.at) < 9.0:
				p.wait = randf_range(1.8, 3.4)
				p.to = [Vector2(best.x, clampf(best.y, 175.3, 181.3)), best]
				p.then = "on"


func _people(delta: float) -> void:
	var k := 0
	for m in draw:
		for j in m.multimesh.instance_count:
			var p: Dictionary = folk[k]
			k += 1
			if p.under:
				_wait(p, delta)
			else:
				_walk(p, delta)
			p.wide = move_toward(p.wide, Gait.width(p.pace, p.leg) if p.going else 0.0, delta * 3.5)
			m.multimesh.set_instance_transform(j, Transform3D(Basis(Vector3.UP, -p.face) if not p.hid else Basis.from_scale(Vector3.ONE * 0.001), Vector3(p.at.x, p.y, p.at.y)))
			m.multimesh.set_instance_custom_data(j, Color(p.step, p.wide, 0, 0))


func _step(p: Dictionary, to: Vector2, delta: float) -> bool:
	var go: Vector2 = to - p.at
	if go.length() < 0.15:
		return true
	p.going = true
	p.face = lerp_angle(p.face, go.angle(), minf(1.0, delta * 6.0))
	p.at += go.normalized() * minf(go.length(), p.pace * delta)
	p.step = fposmod(p.step + Gait.stride(delta * p.pace, p.wide, p.leg), TAU)
	return false


func _walk(p: Dictionary, delta: float) -> void:
	p.going = false
	p.wait -= delta
	if p.wait > 0.0 and p.wait < 5.0:             # stops now and then to look at something
		p.face = lerp_angle(p.face, -PI / 2.0 if p.at.y > 153.0 else PI / 2.0, minf(1.0, delta * 2.0))
		return
	if p.wait < -60.0 and randf() < delta * 0.05:
		p.wait = randf_range(2.0, 5.0)
	var w: PackedVector2Array = walks[p.walk][0]
	var to: int = p.leg_of + (1 if p.way > 0 else 0)
	if _step(p, w[to] + p.off, delta):
		var ring: bool = w[0].distance_to(w[-1]) < 0.1
		p.leg_of += p.way
		if p.leg_of < 0 or p.leg_of > w.size() - 2:
			if ring:
				p.leg_of = posmod(p.leg_of, w.size() - 1)
			else:
				p.way = -p.way
				p.leg_of = clampi(p.leg_of, 0, w.size() - 2)


func _wait(p: Dictionary, delta: float) -> void:
	p.going = false
	p.wait -= delta
	if p.hid:
		if p.wait < -25.0 and randf() < delta * 0.12:     # comes down from the street
			var s := randi() % 2
			var foot := Vector2(STAIRS[s] + (4.9 if s == 0 else -4.9), 176.0)
			p.at = foot + Vector2(-9.0 if s == 0 else 9.0, 0)
			p.hid = false
			p.to = [foot, Vector2(foot.x + (2.0 if s == 0 else -2.0), 178.4), _stand()]
			p.then = "stay"
			p.wait = 0.0
		return
	if p.wait > 0.0 or p.to.is_empty():
		p.face += 0.1 * delta * sin(p.wait * 0.6)
	elif _step(p, p.to[0], delta):
		p.to.pop_front()
		if p.to.is_empty():
			match p.then:
				"stay":
					p.face = PI / 2.0 if p.at.y > 177.0 else -PI / 2.0
				"on":
					boarded += 1
					p.hid = true
					p.wait = 0.0
				"up":
					p.hid = true
					p.wait = -8.0
	# as high as the stair is under them
	p.y = SILL
	for s in 2:
		var up: float = (STAIRS[s] + 4.2 - p.at.x) if s == 0 else (p.at.x - STAIRS[s] + 4.2)
		if absf(p.at.y - 176.0) < 0.9 and up > 0.0 and up < 9.6:
			p.y = SILL + minf(up / 8.8, 1.0) * 6.4
