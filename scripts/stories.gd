extends Node3D
## Little scenes that reward a closer look. Each belongs to something standing on the land, goes on
## quietly by itself, and does something more when it is clicked.

const Sounds = preload("res://scripts/sounds.gd")
# what can be clicked: the middle of it, and how far round that the pointer may be
const CAST := {
	"angler": [Vector3(0, 1.0, 0.3), 1.6], "wedding": [Vector3(0, 1.4, 0.4), 3.0], "broken_lorry": [Vector3(0.6, 1.2, 0), 2.6],
	"harbour_crane": [Vector3(0, 4.2, 0), 3.4], "fishing_boat": [Vector3(0, 1.8, 0), 3.4], "puffer": [Vector3(0, 2.2, 0), 5.5],
	"summit_cross": [Vector3(0, 1.6, 0), 3.2], "castle": [Vector3(0, 5.0, 0), 7.5], "refuge_box": [Vector3(0, 4.6, 0), 2.6], "seal": [Vector3(0, 0.4, 0), 1.5], "balloon": [Vector3(0, 9.0, 0), 6.0], "workshop": [Vector3(0, 1.4, 0), 4.5], "autogiro": [Vector3(0, 2.2, 0), 4.0], "rapide": [Vector3(0, 2.0, 0), 5.5], "tiger_moth": [Vector3(0, 1.8, 0), 4.0], "alpine_church": [Vector3(-1.5, 5.5, 0), 5.0], "mountain_hut": [Vector3(0, 2.4, 0), 3.6], "buoy": [Vector3(0, 0.8, 0), 1.5],
	"faller": [Vector3(0, 2.0, 0), 3.4], "cookhouse": [Vector3(0, 2.2, 1.0), 4.0], "sawmill": [Vector3(-1, 5.0, 1.0), 9.0], "bear": [Vector3(0, 1.1, 0), 1.9],
	"fuel_point": [Vector3(0, 1.6, -1.8), 3.2],
	"caban": [Vector3(0, 2.2, 0), 3.6], "crusher": [Vector3(-2, 8.0, -5.0), 9.0],
	"terminus": [Vector3(0, 14.0, 4.5), 9.0], "bandstand": [Vector3(0, 2.2, 0), 3.4], "phone_box": [Vector3(0, 1.3, 0), 1.3], "scarecrow": [Vector3(0, 1.3, 0), 1.5],
}
const QUIET := ["rowing_boat", "lighthouse", "mill"]      # these only move
const CATCHES := ["fish", "boot", "fish", "fish", "boot"]

var game
var acts := {}                # item -> { "node", "kind", "time", "t" (since it was clicked, or -1), ... }
var later: Array = []         # [seconds, what to do, whose node]
var under := -1               # the one the pointer is on
var clock := 0.0


func setup(g) -> void:
	game = g


func run(delta: float) -> void:
	clock += delta
	for id in acts.keys():
		if not game.scenery.nodes.has(id) or not is_instance_valid(acts[id].node) or acts[id].node != game.scenery.nodes[id]:
			acts.erase(id)
	for kind in CAST.keys() + QUIET:
		for i in game.scenery.of(kind):
			if not acts.has(i.id) and game.scenery.nodes.has(i.id):
				var a := {"node": game.scenery.nodes[i.id], "kind": kind, "item": i, "time": float(i.id % 17), "t": -1.0, "n": 0}
				acts[i.id] = a
				if has_method("_set_" + kind):
					call("_set_" + kind, a)
	for row in later.duplicate():
		row[0] -= delta
		if row[0] <= 0.0:
			later.erase(row)
			if is_instance_valid(row[2]):
				row[1].call()
	for a in acts.values():
		a.time += delta
		if a.t >= 0.0:
			a.t += delta
		if has_method("_run_" + a.kind):
			call("_run_" + a.kind, a, delta)


## Light is not an animated prop: the lighthouse goes round smoothly.
func smooth(delta: float) -> void:
	for a in acts.values():
		if a.kind == "lighthouse" and is_instance_valid(a.node):
			a.beams.rotation.y += delta * 0.75


func find(cam: Camera3D, at: Vector2) -> int:
	under = -1
	var best := INF
	for id in acts:
		if not CAST.has(acts[id].kind) or not is_instance_valid(acts[id].node):
			continue
		var c: Array = CAST[acts[id].kind]
		var p: Vector3 = acts[id].node.to_global(c[0])
		if cam.is_position_behind(p):
			continue
		var far := cam.global_position.distance_to(p)
		var wide: float = maxf(c[1] / far * get_viewport().get_visible_rect().size.y / (2.0 * tan(deg_to_rad(cam.fov) / 2.0)), 7.0)
		var d := cam.unproject_position(p).distance_to(at)
		if d < wide and d / wide + far * 0.002 < best:
			best = d / wide + far * 0.002
			under = id
	return under


func click(id: int) -> void:
	if acts.has(id) and CAST.has(acts[id].kind) and (acts[id].t < 0.0):
		acts[id].t = 0.0
		acts[id].n += 1
		call("_click_" + acts[id].kind, acts[id])


func _after(a: Dictionary, secs: float, what: Callable) -> void:
	later.append([secs, what, a.node])


func _sound(a: Dictionary, id: String, db := 0.0, pitch := 1.0, at := Vector3.ZERO) -> void:
	var p: Vector3 = a.node.to_global(at)
	game.sounds._play(id, game.near(p) - 14.0 + db, pitch, p)


## A steam whistle, for as long as it is wanted. Only for things that have steam up, like the loggers' winding engine.
func _blast(a: Dictionary, secs: float, pitch: float, db: float) -> void:
	var p: AudioStreamPlayer3D = Sounds.source(game.sounds.bank.whistle_hold)
	a.node.add_child(p)
	p.bus = "World"
	p.pitch_scale = pitch
	p.volume_db = -50.0
	p.play(randf())
	var loud: float = game.near(a.node.global_position) - 12.0 + db
	var t := p.create_tween()
	t.tween_property(p, "volume_db", loud, 0.09)
	t.tween_interval(secs)
	t.tween_property(p, "volume_db", -50.0, 0.3)
	t.tween_callback(p.queue_free)


func _water(a: Dictionary) -> float:
	var p: Vector3 = a.node.global_position
	return game.land.sea(game.land.table_at(Vector2(p.x, p.z)))


func _rope(into: Node3D, thick := 0.03) -> MeshInstance3D:
	game._box(into, Vector3.ZERO, Vector3(thick, 1.0, thick), "Rope")
	return into.get_child(-1)


func _stretch(rope: MeshInstance3D, top: Vector3, long: float) -> void:
	rope.position = top + Vector3.DOWN * long / 2.0
	rope.scale.y = maxf(long, 0.01)


# --- on the mountain --------------------------------------------------------

const TOWER := Vector3(-3.65, 9.4, -1.2)


func _set_alpine_church(a: Dictionary) -> void:
	_flock(a, "dove", 7, TOWER)


## The bells ring out over the valley, and the doves go up from the tower, fly round it and settle again.
func _click_alpine_church(a: Dictionary) -> void:
	for round in 5:
		for k in 4:
			var note: float = [0.84, 0.70, 0.63, 0.47][(k + round) % 4]
			_after(a, 0.1 + round * 2.2 + k * 0.52, func(): _sound(a, "chime", 4.0, note, TOWER))


func _run_alpine_church(a: Dictionary, _delta: float) -> void:
	_wheel_about(a, TOWER, 1.0)


func _flock(a: Dictionary, kind: String, many: int, from: Vector3) -> void:
	a.doves = []
	for k in many:
		var g: Node3D = game._put(kind, from, 0.0, a.node)
		g.visible = false
		a.doves.append([g, g.find_child("WingL*", true, false), g.find_child("WingR*", true, false), k * 0.9])


## Birds that have been startled go up, round and round, and come down again.
func _wheel_about(a: Dictionary, from: Vector3, wide: float) -> void:
	var t: float = a.t
	for d in a.doves:
		var g: Node3D = d[0]
		var s: float = t - 0.4 - d[3] * 0.35
		g.visible = t >= 0.0 and s > 0.0 and s < 13.0
		if not g.visible:
			continue
		var out := smoothstep(0.0, 2.5, s) * (1.0 - smoothstep(10.0, 13.0, s))
		var round: float = s * 1.05 + d[3]
		var was := g.position
		g.position = from + Vector3(cos(round) * (2.0 + 7.5 * out) * wide, 5.0 * out + 1.1 * sin(s * 0.9 + d[3]), sin(round) * (2.0 + 6.0 * out) * wide) * lerpf(0.1, 1.0, out)
		var go := g.position - was
		if Vector2(go.x, go.z).length() > 0.001:
			g.rotation.y = -atan2(go.z, go.x)
		var beat := sin(s * 15.0 + d[3]) * 0.75
		if d[1] and d[2]:
			d[1].rotation.x = beat
			d[2].rotation.x = -beat
	if t > 16.0:
		a.t = -1.0


## The man on the terrace blows the long horn, and the mountains answer.
func _set_mountain_hut(a: Dictionary) -> void:
	a.man = game._put("figure0", Vector3(3.2, 0.1, 3.0), -PI / 2.0 - 0.25, a.node)
	a.horn = game._put("alphorn", Vector3(0.14, 1.52, 0), 0.0, a.man)


func _run_mountain_hut(a: Dictionary, _delta: float) -> void:
	var up: float = smoothstep(0.0, 0.35, a.t) * (1.0 - smoothstep(4.0, 4.8, a.t)) if a.t >= 0.0 else 0.0
	a.horn.rotation.z = -0.06 * (1.0 - up) + 0.012 * sin(a.time * 5.0) * up
	a.man.rotation.z = 0.07 * up + 0.015 * sin(a.time * 0.9)


func _click_mountain_hut(a: Dictionary) -> void:
	var call := [[0.0, 0.50], [1.0, 0.75], [1.8, 1.0], [2.6, 0.75]]
	for echo in 3:
		for n in call:
			_after(a, 0.4 + n[0] + echo * 1.7, func(): _sound(a, "alphorn", 3.0 - echo * 9.0, n[1] * 2.0, Vector3(3.2, 1.0, 5.0)))
	_after(a, 9.0, func(): a.t = -1.0)


## Two men with a long saw at the foot of a tall fir. Down it comes, and by and by another has grown there.
const DOWN := 5.0                         # when it starts to go, and when it is cleared away
const GONE := 22.0

func _set_faller(a: Dictionary) -> void:
	a.hinge = Node3D.new()
	a.node.add_child(a.hinge)
	a.hinge.position = Vector3(0.35, 0.76, 0)
	a.tree = game._put("tree6", Vector3(-0.35, 0.0, 0), 0.0, a.hinge)
	a.men = []
	for s in [-1.0, 1.0]:
		a.men.append(game._put("railwayman", Vector3(-0.5, 0, 1.75 * s), PI / 2.0 * s, a.node))
	a.saw = Node3D.new()
	a.node.add_child(a.saw)
	game._box(a.saw, Vector3(-0.5, 1.0, 0), Vector3(0.16, 0.03, 2.9), "Steel")
	a.due = 200.0


func _click_faller(a: Dictionary) -> void:
	_after(a, DOWN - 0.9, func(): _sound(a, "tree_fall", 6.0, 1.0, Vector3(3, 3, 0)))
	_after(a, DOWN + 3.1, func():
		_sound(a, "crash", -2.0, 0.55, Vector3(8, 1, 0))
		for k in 26:
			var x := randf_range(2, 17)
			game.plume.puff(a.node.to_global(Vector3(x, 0.6, randf_range(-1.5, 1.5))), Vector3(randf_range(-1, 1), randf_range(0.8, 3.0), randf_range(-3, 3)), 2.2, 0.5, 1.4, 0.0, 0.4, 0.0))


func _run_faller(a: Dictionary, delta: float) -> void:
	a.due -= delta
	if a.due < 0.0 and a.t < 0.0:
		a.due = randf_range(180.0, 340.0)
		a.t = 0.0
		_click_faller(a)
	var t: float = a.t
	var fall: float = clampf((t - DOWN) / 3.1, 0.0, 1.0)
	fall = pow(fall, 2.6)
	var bounce := 0.05 * sin(clampf((t - DOWN - 3.1) / 0.5, 0.0, 1.0) * PI)
	a.hinge.rotation.z = -(PI / 2.0 - 0.05) * fall + bounce
	var size := 1.15
	if t > GONE:
		size *= lerpf(0.05, 1.0, smoothstep(GONE + 1.0, GONE + 26.0, t))
		a.hinge.rotation.z = 0.0
	elif t > GONE - 2.0:
		size *= maxf(0.02, (GONE - t) / 2.0)
	a.tree.scale = Vector3.ONE * size
	var back: float = smoothstep(DOWN - 1.4, DOWN, t) * (1.0 - smoothstep(GONE + 20.0, GONE + 26.0, t))      # they stand well clear
	var busy: bool = back < 0.01
	var pull: float = 0.28 * sin(a.time * (4.4 if t >= 0.0 else 2.6)) if busy and (t >= 0.0 or sin(a.time * 0.21) > -0.3) else 0.0
	a.saw.position.z = pull
	a.saw.visible = back < 0.5
	for k in 2:
		var s := -1.0 if k == 0 else 1.0
		a.men[k].position = Vector3(-0.5 - 3.0 * back, 0, s * (1.75 + 1.5 * back))
		a.men[k].position.y = game.land.at(a.men[k].global_position.x, a.men[k].global_position.z) - a.node.global_position.y
		a.men[k].rotation.x = 0.0 if not busy else 0.16 + pull * s * 0.4
	if t > GONE + 27.0:
		a.t = -1.0


## Dinner: the cook swings on the triangle.
func _click_cookhouse(a: Dictionary) -> void:
	for k in 14:
		_after(a, 0.15 * k, func(): _sound(a, "hammer_%d" % (k % 3), -4.0, 2.3 + 0.15 * (k % 2), Vector3(1.8, 1.6, 3.5)))
	_after(a, 4.0, func(): a.t = -1.0)


func _set_cookhouse(a: Dictionary) -> void:
	a.iron = a.node.find_child("Triangle*", true, false)
	game._put("figure0", Vector3(1.0, 0, 4.3), 0.6, a.node)


func _run_cookhouse(a: Dictionary, delta: float) -> void:
	if a.iron:
		a.iron.rotation.z = 0.3 * sin(a.time * 9.0) * exp(-maxf(0.0, a.t - 2.1) * 1.6) if a.t >= 0.0 else 0.02 * sin(a.time)
	if randf() < delta * 1.6:
		game.plume.puff(a.node.to_global(Vector3(3.95, 5.1, 0)), Vector3(0.2, 1.9, 0.1), 3.6, 0.3, 0.9, 0.1, 0.4, 0.6)


func _set_sawmill(a: Dictionary) -> void:
	a.men = []
	for k in 2:
		a.men.append(game._put("figure0", Vector3.ZERO, 0.0, a.node))
	a.stack = []                       # the planks out on the dock, over the last of the piles there
	for k in 2 * TRIPS:
		var n := Node3D.new()
		a.node.add_child(n)
		n.position = Vector3(13.6, 1.3 + 6 * 0.19 + 0.07 + (k / 4) * 0.15, 5.28 + (k % 4) * 0.27)
		game._box(n, Vector3.ZERO, Vector3(3.2, 0.13, 0.25), "Wood")
		n.visible = false
		a.stack.append(n)
	a.held = Node3D.new()
	a.node.add_child(a.held)
	game._box(a.held, Vector3.ZERO, Vector3(3.2, 0.13, 0.25), "Wood")
	a.out = 0


const TRIP := 9.0             # seconds to carry one plank along the dock and come back
const TRIPS := 3

## Two men carry new planks along the dock, one at a time, and add them to the pile. Another time they take them in again to dry.
func _run_sawmill(a: Dictionary, _delta: float) -> void:
	var t: float = fposmod(a.t, TRIP) if a.t >= 0.0 else 0.0
	var putting: bool = a.n % 2 == 1
	var far := smoothstep(0.3, 4.0, t) * (1.0 - smoothstep(5.0, 8.7, t))
	var walking: bool = a.t >= 0.0 and (t > 0.3 and t < 4.0 or t > 5.0 and t < 8.7)
	var carrying: bool = a.t >= 0.0 and (t > 0.3 and t < 4.5 if putting else t > 4.5 and t < 8.7)
	var back := t > 4.5
	for k in 2:
		var man: Node3D = a.men[k]
		man.position = Vector3(5.5 + 1.9 * k + 7.15 * far, 1.3 + (0.05 * absf(sin(a.time * 7.0 + k)) if walking else 0.0), 4.75)
		man.rotation = Vector3(0, PI if back and a.t >= 0.0 else 0.0, 0.05 * sin(a.time * 7.0 + k) if walking else 0.02 * sin(a.time * 0.8 + k * 2.0))
	a.held.visible = carrying
	var down := smoothstep(4.0, 4.5, t) if putting else 1.0 - smoothstep(4.5, 5.0, t)
	a.held.position = Vector3(6.45 + 7.15 * far, 2.82, 4.95).lerp(Vector3(13.6, 2.7, 5.5), down)
	if a.t < 0.0:
		return
	var moved := int(a.t / TRIP) + (1 if t > 4.5 else 0)
	if moved != a.out:
		a.out = moved
		for k in a.stack.size():
			a.stack[k].visible = k < moved * 2 if putting else k < a.stack.size() - moved * 2
		_sound(a, "plank_%d" % (moved % 2), 2.0, randf_range(0.94, 1.06), Vector3(13.6, 2.6, 5.5))
	if a.t > TRIP * TRIPS:
		a.out = 0
		a.t = -1.0


func _click_sawmill(a: Dictionary) -> void:
	_sound(a, "door", 0.0, 0.9, Vector3(4.2, 3.3, 4.3))


## He noses about in the bushes, and if he hears anybody he stands up to see who it is.
func _set_bear(a: Dictionary) -> void:
	a.body = a.node.find_child("Body*", true, false)
	a.head = a.node.find_child("Head*", true, false)
	a.arms = a.node.find_children("Arm*", "MeshInstance3D", true, false)
	a.was = a.body.position


func _click_bear(a: Dictionary) -> void:
	_sound(a, "spade_1", -6.0, 0.6)
	_after(a, 7.0, func(): a.t = -1.0)


func _run_bear(a: Dictionary, _delta: float) -> void:
	var up: float = smoothstep(0.0, 1.1, a.t) * (1.0 - smoothstep(5.2, 6.4, a.t)) if a.t >= 0.0 else 0.0
	a.body.rotation.z = 1.3 * up
	a.body.position = a.was + Vector3(0.0, 0.1, 0) * up
	for i in 2:
		a.arms[i].rotation.z = (-0.75 + 0.06 * sin(a.time * 1.7 + i * 2.0)) * up
	a.head.rotation.z = lerpf(-0.55 - 0.18 * sin(a.time * 2.3) * (1.0 if sin(a.time * 0.37) > 0.0 else 0.0), -1.0 + 0.1 * sin(a.time * 5.0), up)
	a.head.rotation.y = lerpf(0.3 * sin(a.time * 0.5), 0.7 * sin(a.time * 1.6), up)


## Somebody winds the siren on the quarrymen's hut, and then there is a blast.
func _click_fuel_point(a: Dictionary) -> void:
	game.supply.fuel.click(a.item.id)


func _run_fuel_point(a: Dictionary, _delta: float) -> void:
	if a.t > 0.0 and not game.supply.fuel.acts.has(a.item.id):
		a.t = -1.0


func _click_caban(a: Dictionary) -> void:
	if not game.quarrymen.fire():
		_sound(a, "siren", 2.0)
	_after(a, 10.0, func(): a.t = -1.0)


const STONES := 170
const SPOUT := Vector3(8.3, 9.2, -8.4)        # the end of the elevator, and the top of the heap under it
const HEAP := Vector3(8.5, 3.15, -8.0)

## A great boulder goes over the lip at the back into the jaws of the crusher. What is left of it goes up the elevator, pours off the
## end, and runs down the heap.
func _set_crusher(a: Dictionary) -> void:
	a.boulder = game._put("boulder", Vector3.ZERO, 0.0, a.node)
	a.man = game._put("railwayman", Vector3(-7.4, 5.95, -12.0), 0.3, a.node)
	a.pour = MultiMeshInstance3D.new()
	a.pour.multimesh = MultiMesh.new()
	a.pour.multimesh.transform_format = MultiMesh.TRANSFORM_3D
	a.pour.multimesh.mesh = game._mesh_of("boulder")
	a.pour.multimesh.instance_count = STONES
	a.pour.custom_aabb = AABB(Vector3(4, -1, -13), Vector3(9, 11, 10))
	a.pour.visible = false
	a.node.add_child(a.pour)
	a.stones = []
	for k in STONES:
		a.stones.append({"at": 4.6 + 6.2 * pow(float(k) / STONES, 1.15), "way": randf() * TAU, "far": 3.7 * sqrt(randf_range(0.04, 1.0)), "size": randf_range(0.2, 0.42), "spin": Vector3(randf(), randf(), randf()).normalized()})


func _run_crusher(a: Dictionary, _delta: float) -> void:
	var t: float = maxf(a.t, 0.0)
	# it rocks as the man leans on his bar, goes over, and tumbles in
	var over := smoothstep(0.9, 1.9, t)
	a.boulder.visible = t < 1.9 or t > 15.0
	a.boulder.scale = Vector3.ONE * 0.95 * (smoothstep(15.0, 16.0, t) if t > 15.0 else 1.0)
	a.boulder.position = Vector3(-5.2, 6.75, -12.45) + (Vector3(0, 0.35 * sin(over * PI) - 0.9 * over, 1.6 * over) if t < 2.0 else Vector3.ZERO)
	a.boulder.rotation = Vector3(0.12 * sin(t * 9.0) * (1.0 - over) + 2.4 * over if t > 0.0 and t < 2.0 else 0.0, 0.4, 0)
	a.man.position = Vector3(-6.55, 6.28, -12.6)
	a.man.rotation.z = -0.3 * smoothstep(0.1, 0.5, t) * (1.0 - smoothstep(1.3, 1.8, t))
	a.pour.visible = t > 4.5
	if a.t < 0.0 or not a.pour.visible:
		return
	var gone := 1.0 - smoothstep(14.5, 16.5, t)
	for k in STONES:
		var s: Dictionary = a.stones[k]
		var u: float = t - s.at
		var drop := clampf(u / 1.0, 0.0, 1.0)
		var roll := clampf((u - 1.0) / 1.4, 0.0, 1.0)
		var run: float = s.far * (1.0 - pow(1.0 - roll, 2.0))
		var p := SPOUT.lerp(HEAP, drop)
		p.y = lerpf(SPOUT.y, HEAP.y, drop * drop)
		p += Vector3(cos(s.way), 0, sin(s.way)) * (run + 0.12 + 0.06 * s.far * drop)
		p.y += -run * 0.83 + (1.0 - roll) * 0.4 * absf(sin(roll * 11.0))
		var q := Basis(s.spin, (drop * 5.0 + run * 3.0) * 1.3)
		a.pour.multimesh.set_instance_transform(k, Transform3D(q.scaled(Vector3.ONE * (s.size * gone if u > 0.0 else 0.0001) + Vector3.ONE * 0.0001), p))
	if t > 16.6:
		a.t = -1.0


func _click_crusher(a: Dictionary) -> void:
	_after(a, 1.5, func(): _sound(a, "crusher", 6.0, 1.0, Vector3(-4, 7, -8)))
	_after(a, 5.3, func(): _sound(a, "stone_pour", 3.0, 1.0, HEAP))


## The chapel bell at the castle: it swings in its bellcote and rings, there is candlelight in the windows, and the gulls go up.
const TOLL := 1.55            # from one stroke to the next
const STROKES := 7

func _click_castle(a: Dictionary) -> void:
	for k in STROKES:
		_after(a, 0.35 + k * TOLL, func(): _sound(a, "chime", 3.0, 0.56, Vector3(4.3, 7.5, 2.2)))


func _run_castle(a: Dictionary, _delta: float) -> void:
	if not a.has("doves"):
		_flock(a, "gull", 9, Vector3(0, 9.0, 0))
		a.flag = a.node.find_child("Flag*", true, false)
		a.bell = a.node.find_child("Bell*", true, false)
		a.lit = a.node.find_child("Lit*", true, false)
	var ringing: float = 0.0 if a.t < 0.0 else smoothstep(0.0, 0.35, a.t) * (1.0 - smoothstep(STROKES * TOLL - 1.0, STROKES * TOLL + 1.4, a.t))
	a.bell.rotation.x = 0.75 * ringing * cos((a.t - 0.35) * PI / TOLL)      # at the end of each swing the clapper strikes
	a.lit.visible = ringing > 0.05
	_wheel_about(a, Vector3(0, 9.0, 0), 1.7)
	if a.flag:
		a.flag.rotation = Vector3(0.05 * sin(a.time * 2.3), 0.25 * sin(a.time * 0.9) + 0.12 * sin(a.time * 3.1), 0)


## The bell at the refuge calls the tide.
func _click_refuge_box(a: Dictionary) -> void:
	for k in 5:
		_after(a, 0.05 + k * 0.8, func(): _sound(a, "chime", 2.0, 1.1, Vector3(1, 6, 1)))
	_after(a, 4.5, func(): a.t = -1.0)
	if not game.tide.hurry() and not game.tide.hurrying:
		game.say("Not with a train on the sands")


## Seals sleep on the sandbank, swim when it is covered, and look up to see who is there.
func _run_seal(a: Dictionary, _delta: float) -> void:
	if not a.has("head"):
		a.head = a.node.find_child("Head*", true, false)
	var i: Dictionary = a.item
	var bed: float = game.land.at(i.x, i.z)
	var sea := _water(a)
	var swims := smoothstep(0.1, 0.5, sea - bed)
	var round: float = a.time * 0.16 + i.id * 2.0
	var out := Vector2.from_angle(round) * 7.0 * swims
	var turn: float = lerp_angle(i.turn, -round - PI / 2.0, swims)
	a.node.transform = Transform3D(Basis(Vector3.UP, turn), Vector3(i.x + out.x, maxf(bed, sea - 0.42 + 0.06 * sin(a.time * 1.3)), i.z + out.y))
	var up := 0.0 if a.t < 0.0 else smoothstep(0.0, 0.5, a.t) * (1.0 - smoothstep(3.0, 4.0, a.t))
	if a.head:
		a.head.rotation = Vector3(0, 0.5 * sin(a.time * 0.5 + i.id) * (1.0 - up), 0.1 * sin(a.time * 0.8) - 0.25 * (1.0 - swims) * smoothstep(0.2, 0.9, sin(a.time * 0.21 + i.id)) + 0.5 * up)
	if a.t > 4.0:
		a.t = -1.0


func _click_seal(a: Dictionary) -> void:
	_sound(a, "splash", 0.0, 1.3)
	for k in 7:
		game.plume.puff(a.node.to_global(Vector3(-1.2, 0.5, randf_range(-0.3, 0.3))), Vector3(randf_range(-0.6, 0.6), 2.0, randf_range(-0.8, 0.8)), 0.8, 0.1, 0.4, 0.03, 0.4, 0.05)


func _click_autogiro(a: Dictionary) -> void:
	_click_rapide(a)


## The balloon goes up on its rope for the view, hangs there a while, and is wound down again.
func _set_balloon(a: Dictionary) -> void:
	a.bag = a.node.find_child("Balloon*", true, false)
	a.rope = _rope(a.node, 0.03)


func _click_balloon(a: Dictionary) -> void:
	_sound(a, "guard_whistle", 0.0, 0.9)


func _run_balloon(a: Dictionary, _delta: float) -> void:
	var t: float = a.t
	var high := 0.0 if t < 0.0 else 27.0 * smoothstep(0.5, 13.0, t) * (1.0 - smoothstep(28.0, 42.0, t))
	var blow: float = 0.35 + game.weather.gale
	var off := Vector3(sin(a.time * 0.31) + 0.4 * sin(a.time * 0.83), 0, cos(a.time * 0.27)) * (0.03 + 0.075 * high) * blow
	a.bag.position = Vector3(0, 0.1 + high, 0) + off
	a.bag.rotation = Vector3(0.02 * sin(a.time * 0.9) * blow, 0.02 * a.time, 0.02 * cos(a.time * 0.7) * blow)
	_stretch(a.rope, a.bag.position, maxf(0.1, high + 0.1))
	if t > 42.5:
		a.t = -1.0


## An engine is run up on its stand.
func _click_workshop(a: Dictionary) -> void:
	for k in 4:
		_after(a, 0.05 + k * 0.45, func(): _sound(a, "impact_%d" % (k % 3), -4.0, 1.9, Vector3(3, 1, 0)))
	_after(a, 2.2, func():
		var p: AudioStreamPlayer3D = Sounds.source(game.sounds.bank.aero)
		a.node.add_child(p)
		p.bus = "World"
		p.pitch_scale = 0.5
		p.volume_db = game.near(a.node.global_position) - 20.0
		p.play()
		var w := p.create_tween()
		w.tween_property(p, "pitch_scale", 1.0, 1.6)
		w.tween_interval(2.6)
		w.tween_property(p, "pitch_scale", 0.45, 1.2)
		w.tween_callback(p.queue_free))
	_after(a, 9.0, func(): a.t = -1.0)


func _run_workshop(a: Dictionary, delta: float) -> void:
	if a.t > 2.2 and a.t < 7.4 and randf() < delta * 12.0:
		game.plume.puff(a.node.to_global(Vector3(-4.2, 1.0, -0.5)), Vector3(randf_range(-0.6, 0.6), 0.9, randf_range(-1.6, -0.6)), 1.6, 0.14, 0.7, 0.35, 0.3, 0.3)


## Contact! It goes up as soon as the field is clear.
func _click_rapide(a: Dictionary) -> void:
	a.t = -1.0
	if not game.flying.go(a.item.id):
		game.say("Already flying" if game.flying.planes.has(a.item.id) and game.flying.planes[a.item.id].away else "Not flying weather" if not game.flying.fit_to_fly() else "Waiting for the field to be clear")


func _click_tiger_moth(a: Dictionary) -> void:
	_click_rapide(a)


## Somebody has shouted on the summit.
func _click_summit_cross(a: Dictionary) -> void:
	a.t = -1.0
	if not game.alpine.slip():
		game.say("The snow is holding, while there is a train about" if game.alpine.alps() and game.alpine.heap.is_empty() else "Only an echo")


# --- someone fishing ------------------------------------------------------

func _set_angler(a: Dictionary) -> void:
	a.who = game._put("sitting1", Vector3(0, 0.56, 0), -PI / 2.0, a.node)
	a.rod = game._put("rod", Vector3(0.12, 1.0, 0.35), -PI / 2.0, a.node)
	a.line = _rope(a.node, 0.014)
	a.catch = Node3D.new()
	a.node.add_child(a.catch)
	a.things = {}
	for k in ["fish", "boot"]:
		a.things[k] = game._put(k, Vector3.ZERO, 0.0, a.catch)
		a.things[k].visible = false


func _run_angler(a: Dictionary, _delta: float) -> void:
	var t: float = a.t
	var pull := 0.0
	if t >= 0.0:
		pull = smoothstep(0.0, 0.5, t) * (1.0 - smoothstep(6.0, 7.0, t))
		if t > 7.2:
			a.t = -1.0
			for k in a.things.values():
				k.visible = false
	a.rod.rotation.z = 0.05 * sin(a.time * 0.7) + pull * (0.62 + 0.05 * sin(t * 9.0) * (1.0 - smoothstep(1.0, 4.0, t)))
	var tip: Vector3 = a.rod.transform * Vector3(3.9, 1.05, 0)
	var wet: float = a.node.to_local(Vector3(0, maxf(_water(a), game.land.at(a.node.to_global(tip).x, a.node.to_global(tip).z)), 0)).y
	var long := lerpf(maxf(tip.y - wet + 0.1, 0.4), 1.5, pull)
	_stretch(a.line, tip, long)
	a.catch.position = tip + Vector3.DOWN * long
	a.catch.rotation = Vector3(0.18 * sin(t * 5.0), a.time * 0.8, 0.25 * sin(t * 7.0) * (1.0 - smoothstep(1.0, 5.0, t)))


func _click_angler(a: Dictionary) -> void:
	var what: String = CATCHES[(a.n - 1) % CATCHES.size()]
	_sound(a, "splash", 4.0, 1.1 if what == "fish" else 0.8)
	_after(a, 0.2, func(): a.things[what].visible = true)
	_after(a, 6.6, func(): _sound(a, "splash", -2.0, 1.25); a.things[what].visible = false)


# --- a wedding ------------------------------------------------------------

func _set_wedding(a: Dictionary) -> void:
	game._put("vicar", Vector3(0, 0, -0.9), -PI / 2.0, a.node)
	a.pair = [game._put("bride", Vector3(-0.38, 0, 0.3), -PI / 2.0, a.node), game._put("groom", Vector3(0.38, 0, 0.3), -PI / 2.0, a.node)]
	a.guests = []
	for row in [["figure2", -1.7, 0.4], ["figure1", -2.1, 1.3], ["figure3", -1.6, 2.1], ["figure2", 1.75, 1.2], ["figure3", 2.0, 0.3], ["figure1", 1.6, 2.1]]:
		a.guests.append(game._put(row[0], Vector3(row[1], 0, row[2]), 0.0 if row[1] < 0.0 else PI, a.node))
	a.confetti = confetti()
	a.node.add_child(a.confetti)


static func confetti() -> CPUParticles3D:
	var c := CPUParticles3D.new()
	c.mesh = QuadMesh.new()
	c.mesh.size = Vector2(0.11, 0.08)
	var m := StandardMaterial3D.new()
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.vertex_color_use_as_albedo = true
	m.roughness = 0.9
	c.mesh.material = m
	c.amount = 90
	c.lifetime = 4.5
	c.explosiveness = 0.72
	c.one_shot = true
	c.emitting = false
	c.position = Vector3(0, 2.2, 1.0)
	c.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	c.emission_box_extents = Vector3(1.5, 0.2, 0.9)
	c.direction = Vector3.UP
	c.spread = 50.0
	c.initial_velocity_min = 1.0
	c.initial_velocity_max = 3.2
	c.gravity = Vector3(0.15, -1.5, 0)
	c.damping_min = 0.5
	c.damping_max = 1.1
	c.angular_velocity_min = -300.0
	c.angular_velocity_max = 300.0
	c.particle_flag_rotate_y = true
	c.angle_max = 360.0
	var g := Gradient.new()
	g.colors = PackedColorArray([Color("fff6d8"), Color("f7d774"), Color("ffffff"), Color("9db8e8")])
	g.offsets = PackedFloat32Array([0.0, 0.33, 0.66, 1.0])
	c.color_initial_ramp = g
	return c


func _run_wedding(a: Dictionary, _delta: float) -> void:
	var cheer := 0.0 if a.t < 0.0 else smoothstep(0.0, 0.6, a.t) * (1.0 - smoothstep(7.0, 8.5, a.t))
	if a.t > 9.0:
		a.t = -1.0
	for k in a.guests.size():
		a.guests[k].position.y = absf(sin(a.time * 5.5 + k * 1.9)) * 0.22 * cheer
	# they turn to each other, and then to everyone else
	var turn := smoothstep(0.3, 1.2, a.t) * (1.0 - smoothstep(4.0, 5.0, a.t)) if a.t >= 0.0 else 0.0
	a.pair[0].rotation.y = lerpf(-PI / 2.0, 0.0, turn)
	a.pair[1].rotation.y = lerpf(-PI / 2.0, -PI, turn)
	a.pair[0].position.x = lerpf(-0.38, -0.27, turn)
	a.pair[1].position.x = lerpf(0.38, 0.27, turn)


func _click_wedding(a: Dictionary) -> void:
	a.confetti.fixed_fps = int(game.FRAMES) if game.stop_motion else 0
	a.confetti.restart()
	_after(a, 2.6, func(): a.confetti.restart())
	var bells := [1.0, 0.89, 0.79, 0.75, 0.67, 0.595]
	for round in 4:
		for k in bells.size():
			_after(a, 0.1 + round * 1.9 + k * 0.27, func(): _sound(a, "chime", 3.0, bells[k] * 0.62, Vector3(0, 9, 0)))


# --- a lorry that will not go ---------------------------------------------

func _set_broken_lorry(a: Dictionary) -> void:
	a.home = a.node.transform
	a.driver = game._put("figure1", Vector3(3.9, 0, 0.5), PI * 0.9, a.node)
	a.next = 0.0


func _run_broken_lorry(a: Dictionary, delta: float) -> void:
	var t: float = a.t
	var going := t > 2.6 and t < 15.0
	a.next -= delta
	var hot: Vector3 = a.node.to_global(Vector3(2.5, 1.75, 0))
	if going:
		if a.next <= 0.0:
			a.next = 0.16
			game.plume.puff(a.node.to_global(Vector3(-3.1, 0.45, 0.5)), a.node.global_basis * Vector3(-1.2, 0.4, 0), 0.9, 0.22, 0.7, 0.25, 0.25, 0.3)
	elif a.next <= 0.0 and game.cam.position.distance_to(hot) < 170.0:
		a.next = randf_range(0.14, 0.3)
		game.plume.puff(hot, Vector3(randf_range(-0.3, 0.3), randf_range(1.0, 1.9), randf_range(-0.3, 0.3)), 2.4, 0.3, 0.8, 0.0, 0.5, 0.4)
	var shake := 0.012 if going else 0.05 * exp(-4.0 * fposmod(t, 0.8)) if t >= 0.0 and t < 2.6 else 0.0
	var model: Node3D = a.node.get_child(0)
	model.rotation.x = shake * sin(a.time * (70.0 if going else 45.0))
	# he leans in to the engine, and stands back when it goes
	a.driver.rotation.z = -0.35 * (1.0 - smoothstep(2.4, 3.0, t)) * smoothstep(0.0, 0.4, t) if t >= 0.0 and not going else -0.1 - 0.08 * sin(a.time * 0.8)
	a.driver.position.y = absf(sin(t * 7.0)) * 0.25 if t > 2.8 and t < 4.6 else 0.0
	if t > 16.5:
		a.t = -1.0


func _click_broken_lorry(a: Dictionary) -> void:
	for k in 3:
		_after(a, 0.1 + 0.8 * k, func(): _sound(a, "notch", 2.0, 0.55))
	_after(a, 2.6, func():                  # running, after a fashion
		var p: AudioStreamPlayer3D = Sounds.source(game.sounds.bank.gardner_idle)
		a.node.add_child(p)
		p.bus = "World"
		p.pitch_scale = 1.9
		p.volume_db = game.near(a.node.global_position) - 12.0
		p.play()
		var w := p.create_tween()
		for k in 9:
			w.tween_property(p, "pitch_scale", randf_range(1.3, 2.3), 1.2)
		w.parallel().tween_property(p, "pitch_scale", 0.7, 1.4)
		w.tween_callback(p.queue_free))
	_after(a, 15.0, func():
		_sound(a, "impact_1", 2.0, 1.2)
		for k in 14:
			game.plume.puff(a.node.to_global(Vector3(2.5, 1.7, 0)), Vector3(randf_range(-1, 1), randf_range(1.5, 3.5), randf_range(-1, 1)), 2.6, 0.5, 1.4, 0.15, 0.8, 0.5))


# --- the crane on the quay ------------------------------------------------

const SHIP := PI / 2.0        # which way the jib points, over the water and over the quay
const SHORE := -PI / 2.0
const LOW := 8.15             # how much rope reaches the ground, and how much into the ship
const HOLD := 7.5


func _set_harbour_crane(a: Dictionary) -> void:
	a.jib = game._put("crane_jib", Vector3(0, 3.1, 0), -SHIP, a.node)
	a.rope = _rope(a.jib, 0.05)
	a.crate = game._put("crate", Vector3.ZERO, 0.0, a.node)
	a.aboard = true                     # where the crate is waiting
	a.long = 3.0
	a.wait = 14.0
	a.crate.position = _hook(a, -SHIP, HOLD)


func _hook(a: Dictionary, turn: float, long: float) -> Vector3:
	return Vector3(0, 3.1 + 6.6 - long, 0) + Vector3(8.2, 0, 0).rotated(Vector3.UP, turn)


func _run_harbour_crane(a: Dictionary, delta: float) -> void:
	if a.t < 0.0:
		a.wait -= delta
		if a.wait < 0.0:
			a.t = 0.0
			a.n += 1
		return
	var from: float = -SHIP if a.aboard else -SHORE
	var to: float = -SHORE if a.aboard else -SHIP
	var down: float = HOLD if a.aboard else LOW
	var land_at: float = LOW if a.aboard else HOLD
	var t: float = a.t
	# round to the load, down, up, round, down, and up again
	var turn: float = a.jib.rotation.y
	if t < 4.0:
		turn = lerp_angle(a.get("was", turn), from, smoothstep(0.0, 4.0, t))
	elif t < 11.0:
		turn = from
	elif t < 17.0:
		turn = lerpf(from, to, smoothstep(11.0, 17.0, t))
	a.jib.rotation.y = turn
	a.long = lerpf(3.0, down, smoothstep(4.0, 7.0, t) - smoothstep(8.0, 11.0, t)) if t < 14.0 else lerpf(3.0, land_at, smoothstep(17.0, 20.0, t) - smoothstep(21.0, 24.0, t))
	_stretch(a.rope, Vector3(8.2, 6.6, 0), a.long)
	if t > 7.5 and t < 20.5:
		a.crate.position = _hook(a, turn, a.long)
		a.crate.rotation.y = turn
	if t > 24.0:
		a.was = turn
		a.aboard = not a.aboard
		a.t = -1.0
		a.wait = randf_range(25.0, 60.0)


func _click_harbour_crane(a: Dictionary) -> void:
	_sound(a, "notch", 0.0, 0.8, Vector3(0, 4, 0))
	_after(a, 7.5, func(): _sound(a, "crate", 0.0, 1.0))
	_after(a, 20.4, func(): _sound(a, "crate", 2.0, 0.9))


# --- boats ----------------------------------------------------------------

func _bob(a: Dictionary, much: float) -> void:
	var p: Transform3D = game.scenery.place(a.item)
	if p.origin.y > _water(a) + 0.12:          # aground: it lies over on its side a little, and waits
		a.node.transform = p * Transform3D(Basis.from_euler(Vector3(0.16 if a.item.id % 2 else -0.16, 0, 0)), Vector3.ZERO)
		return
	p.origin.y += 0.07 * much * sin(a.time * 0.9)
	a.node.transform = p * Transform3D(Basis.from_euler(Vector3(0.035 * much * sin(a.time * 0.73), 0, 0.02 * much * sin(a.time * 0.57 + 1.0))), Vector3.ZERO)


func _run_rowing_boat(a: Dictionary, _delta: float) -> void:
	_bob(a, 1.3)


func _set_fishing_boat(a: Dictionary) -> void:
	a.gulls = []
	for k in 4:
		var g: Node3D = game._put("gull", Vector3.ZERO, 0.0, self)
		a.gulls.append([g, g.find_child("WingL*", true, false), g.find_child("WingR*", true, false), k * 1.6 + randf()])
		a.node.tree_exiting.connect(g.queue_free)


func _run_fishing_boat(a: Dictionary, _delta: float) -> void:
	_bob(a, 1.0)
	var fuss := 0.0 if a.t < 0.0 else smoothstep(0.0, 0.8, a.t) * (1.0 - smoothstep(5.0, 9.0, a.t))
	if a.t > 9.0:
		a.t = -1.0
	a.spin = a.get("spin", 0.0) + _delta * (0.45 + 1.1 * fuss)
	for g in a.gulls:
		var q: float = a.spin + g[3]
		var r := 4.5 + 2.0 * sin(g[3] * 5.0) + 4.0 * fuss
		var up := 7.5 + 1.5 * sin(q * 1.3 + g[3]) + 3.5 * fuss
		g[0].global_position = a.node.global_position + Vector3(cos(q) * r, up, sin(q) * r)
		g[0].rotation = Vector3(-0.3, -q - PI / 2.0, 0)
		var beat := sin(a.time * (9.0 + 5.0 * fuss) + g[3] * 9.0) * (0.55 if fuss > 0.1 or fmod(a.time + g[3] * 3.0, 7.0) < 3.0 else 0.08)
		g[1].rotation.x = -beat - 0.1
		g[2].rotation.x = beat + 0.1


func _click_fishing_boat(a: Dictionary) -> void:
	_sound(a, "reed_horn", 2.0)
	_after(a, 1.9, func(): _sound(a, "splash", -2.0, 1.2))


## Her screw is given a turn while she is still tied up: the water boils white astern, and she surges against her ropes.
func _run_puffer(a: Dictionary, delta: float) -> void:
	_bob(a, 0.35)
	var push := smoothstep(2.6, 4.0, a.t) * (1.0 - smoothstep(8.0, 11.0, a.t)) if a.t >= 0.0 else 0.0
	a.node.position += a.node.global_basis.x * (1.1 * push + 0.15 * sin(a.time * 2.2) * push)
	if push > 0.15 and randf() < delta * 40.0:
		var aft: Vector3 = a.node.to_global(Vector3(-11.6 - 2.5 * randf(), 0, randf_range(-1.3, 1.3)))
		game.plume.puff(Vector3(aft.x, _water(a) + 0.1, aft.z), a.node.global_basis * Vector3(randf_range(-3.0, -1.0), 0.7, randf_range(-0.8, 0.8)), 1.1, 0.25, 0.9, 0.0, 0.7, 0.05)
	a.next = a.get("next", 0.0) - delta
	if a.next < 0.0 and game.cam.position.distance_to(a.node.global_position) < 260.0:
		a.next = 0.45 if a.t < 0.0 else 0.1
		game.plume.puff(a.node.to_global(Vector3(-7.7, 6.2, 0)), Vector3(0.3, 1.5 if a.t < 0.0 else 3.2, 0.1), 3.4, 0.45, 0.9, 0.55, 0.35 if a.t < 0.0 else 0.6, 0.6)
	if a.t > 11.5:
		a.t = -1.0


func _click_puffer(a: Dictionary) -> void:
	_sound(a, "ship_horn", 6.0)
	for k in 4:
		_after(a, 3.0 + k * 1.9, func(): _sound(a, "splash", -4.0, 0.55 + 0.05 * k, Vector3(-11, 0, 0)))


# --- what is under the buoy -----------------------------------------------

func _set_buoy(a: Dictionary) -> void:
	a.beast = game._put("serpent", Vector3.ZERO, 0.0, self)
	a.beast.visible = false
	a.node.tree_exiting.connect(a.beast.queue_free)


func _run_buoy(a: Dictionary, _delta: float) -> void:
	_bob(a, 2.2)
	var t: float = a.t
	a.beast.visible = t >= 0.0
	if t < 0.0:
		return
	var up := smoothstep(0.4, 2.4, t) * (1.0 - smoothstep(8.5, 10.5, t))
	var home: Vector3 = game.scenery.place(a.item).origin
	a.beast.position = home + Vector3(-3.0, lerpf(-5.6, 0.1 * sin(t * 2.0), up), 0.6)
	# a look one way, a look the other, and then straight at whoever is watching
	var eye: Vector3 = game.cam.global_position - a.beast.position
	var stare := atan2(-eye.z, eye.x)
	a.beast.rotation.y = lerp_angle(stare + 1.5 * sin((t - 2.0) * 1.3), stare, smoothstep(5.6, 6.6, t))
	a.beast.rotation.z = 0.06 * sin(t * 1.7)
	if t > 11.0:
		a.t = -1.0


func _click_buoy(a: Dictionary) -> void:
	_sound(a, "chime", -8.0, 1.5)
	_after(a, 0.8, func(): _sound(a, "splash", 4.0, 0.6))
	_after(a, 9.4, func(): _sound(a, "splash", 4.0, 0.7))


# --- and in the field -----------------------------------------------------

func _set_scarecrow(a: Dictionary) -> void:
	a.hat = game._put("hat", Vector3(0, 1.86, 0), 0.0, a.node.get_child(0))


## Nobody is there to be polite to, of course. It is only the wind.
func _run_scarecrow(a: Dictionary, _delta: float) -> void:
	var lift := 0.0 if a.t < 0.0 else smoothstep(0.1, 0.6, a.t) * (1.0 - smoothstep(1.6, 2.2, a.t))
	a.hat.position = Vector3(0.10 * lift, 1.86 + 0.42 * lift, 0)
	a.hat.rotation.z = -0.5 * lift
	a.node.get_child(0).rotation.z = -0.16 * lift + 0.02 * sin(a.time * 1.1)
	if a.t > 2.6:
		a.t = -1.0


func _click_scarecrow(a: Dictionary) -> void:
	_sound(a, "card_0", 0.0, 0.8)


# --- light and water ------------------------------------------------------

func _set_lighthouse(a: Dictionary) -> void:
	a.beams = Node3D.new()
	a.beams.position = Vector3(0, 13.7, 0)
	a.node.add_child(a.beams)
	var s := SpotLight3D.new()
	s.rotation = Vector3(-0.13, 0, 0)
	s.spot_range = 190.0
	s.spot_angle = 9.0
	s.spot_attenuation = 0.5
	s.light_color = Color("ffe9bd")
	s.visible = false
	a.beams.add_child(s)
	a.beam = s


func _run_lighthouse(a: Dictionary, _delta: float) -> void:
	a.beam.visible = game.evening > 0.3
	a.beam.light_energy = 60.0 * game.evening


## Four clocks, which tell the time of day on the layout.
func _set_terminus(a: Dictionary) -> void:
	a.hands = []
	var face := StandardMaterial3D.new()
	face.albedo_texture = load("res://assets/ui/dial_clock.png")
	face.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
	face.roughness = 0.4
	a.face = face
	for k in 4:
		var n := Node3D.new()
		n.position = Vector3(0, 17.9, 5.0) + Vector3(sin(PI / 2.0 * k), 0, cos(PI / 2.0 * k)) * 3.17
		n.rotation.y = PI / 2.0 * k
		a.node.add_child(n)
		var dial := MeshInstance3D.new()
		dial.mesh = QuadMesh.new()
		dial.mesh.size = Vector2.ONE * 3.75
		dial.material_override = face
		n.add_child(dial)
		for row in [[1.35, 0.13], [0.95, 0.19]]:
			var pivot := Node3D.new()
			pivot.position.z = 0.06
			n.add_child(pivot)
			game._box(pivot, Vector3(0, row[0] / 2.0 - 0.15, 0), Vector3(row[1], row[0] + 0.3, 0.03), "Black")
			a.hands.append(pivot)


## The quarters, and then the hour, which put up the pigeons from the station roof.
func _click_terminus(a: Dictionary) -> void:
	var notes := [1.26, 1.122, 1.0, 0.749]
	var tune := [[0, 1, 2, 3], [2, 0, 1, 3], [2, 1, 0, 2], [0, 2, 1, 3]]
	for p in 4:
		for k in 4:
			var pitch: float = notes[tune[p][k]] * 0.62
			_after(a, 0.1 + p * 2.3 + k * 0.5, func(): _sound(a, "chime", 4.0, pitch, Vector3(0, 17, 4)))
	var hour: float = game.life.hour if game.life.ticking else (20.0 if game.evening_on else 10.25)
	var strikes := posmod(int(hour) - 1, 12) + 1
	a.until = 10.5 + strikes * 1.5
	for k in strikes:
		_after(a, 10.2 + k * 1.5, func(): _sound(a, "chime", 7.0, 0.31, Vector3(0, 17, 4)))


func _run_terminus(a: Dictionary, _delta: float) -> void:
	if not a.has("doves"):
		_flock(a, "pigeon", 12, Vector3(0, 12.0, 3.0))
	var t: float = a.t
	_wheel_about(a, Vector3(0, 12.0, 3.0), 1.9)
	if t >= 0.0 and t < a.get("until", 0.0):
		a.t = t                              # the birds are down again before it has finished striking twelve
	var hour: float = game.life.hour if game.life.ticking else (20.0 if game.evening_on else 10.25)
	for k in a.hands.size():
		a.hands[k].rotation.z = -(fmod(hour, 1.0) if k % 2 == 0 else fmod(hour, 12.0) / 12.0) * TAU
	a.face.emission_enabled = game.evening > 0.05
	a.face.emission = Color("ffe2a8")
	a.face.emission_energy_multiplier = 0.5 * game.evening


func _set_bandstand(a: Dictionary) -> void:
	a.players = []
	var band: Node3D = game._put("band", Vector3(0, 0.7, 0), 0.0, a.node)
	for k in 7:
		a.players.append(band.find_child("Player%d*" % k, true, false))


## The band strikes up.
func _click_bandstand(a: Dictionary) -> void:
	var p: AudioStreamPlayer3D = Sounds.source(game.sounds.bank.band)
	a.node.add_child(p)
	p.bus = "World"
	p.volume_db = -50.0
	p.play()
	a.tune = p


func _run_bandstand(a: Dictionary, _delta: float) -> void:
	var playing: bool = a.t >= 0.0 and a.t < 33.4
	var beat: float = maxf(a.t, 0.0) * 116.0 / 60.0
	for k in a.players.size():
		var p: Node3D = a.players[k]
		if p:
			p.rotation.x = 0.07 * sin(beat * PI + k * 0.5) if playing else 0.0
			p.rotation.z = (0.05 * sin(beat * TAU) if k < 6 else 0.12 * sin(beat * TAU)) if playing else 0.0
	if a.has("tune") and is_instance_valid(a.tune):
		a.tune.volume_db = game.near(a.node.global_position) - 9.0
		if not playing:
			a.tune.queue_free()
	if a.t > 34.0:
		a.t = -1.0


## Somebody is wanted on the telephone.
func _click_phone_box(a: Dictionary) -> void:
	for k in 3:
		_after(a, 0.05 + k * 3.0, func(): _sound(a, "telephone", -2.0, 1.0, Vector3(0, 2, 0)))
	_after(a, 9.0, func(): a.t = -1.0)


func _set_mill(a: Dictionary) -> void:
	a.wheel = game._put("mill_wheel", Vector3(0.6, 1.45, -7.15), 0.0, a.node)


func _run_mill(a: Dictionary, _delta: float) -> void:
	a.wheel.rotation.z = a.time * 0.5
