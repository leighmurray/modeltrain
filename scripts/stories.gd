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
	"field_gate": [Vector3(0, 0.8, 0), 1.9], "swing": [Vector3(0, 1.2, 0), 1.7], "children": [Vector3(0, 0.7, 0), 1.6], "dog_walker": [Vector3(0.3, 0.9, 0), 1.5],
	"gardener": [Vector3(0.1, 0.9, 0), 1.4], "hens": [Vector3(0, 0.3, 0), 1.3], "henhouse": [Vector3(0, 1.1, 0.5), 2.2], "beehives": [Vector3(0, 0.8, 0), 1.9], "village_pump": [Vector3(0, 1.1, 0), 1.3],
	"garage": [Vector3(0, 2.0, 3.5), 4.2], "forge": [Vector3(0, 1.8, 2.0), 4.0], "school": [Vector3(0, 3.0, 1.0), 5.0], "cinema": [Vector3(0, 4.2, 4.0), 5.0], "windmill": [Vector3(0, 8.0, 0), 6.0],
	"fire_station": [Vector3(0, 2.8, 3.0), 4.6], "tractor": [Vector3(0.2, 1.1, 0), 1.9], "steam_roller": [Vector3(0, 1.6, 0), 2.7], "horse_and_cart": [Vector3(-0.8, 1.1, 0), 2.6],
	"footbridge": [Vector3(0, 6.8, 5.4), 4.5], "coal_stage": [Vector3(0, 2.6, -2.0), 4.2],
	"coaster": [Vector3(0, 4.0, 0), 13.0], "peacock_theatre": [Vector3(0, 2.8, 2), 6.0], "garden_palace": [Vector3(0, 4.0, 0), 10.0], "garden_fountain": [Vector3(0, 1.5, 0), 4.2], "pagoda": [Vector3(0, 6.0, 0), 6.5], "dragon_boat": [Vector3(0, 0.7, 0), 2.0],
	"gallopers": [Vector3(0, 4.0, 0), 8.5], "helter_skelter": [Vector3(0, 7.0, 0), 5.5], "big_wheel": [Vector3(0, 7.9, 0), 7.2], "chair_o_planes": [Vector3(0, 4.5, 0), 6.0], "swing_boats": [Vector3(0, 2.6, 0), 4.5],
	"dodgems": [Vector3(0, 2.0, 0), 8.0], "coconut_shy": [Vector3(0, 1.6, 0.6), 3.2], "hoopla": [Vector3(0, 2.0, 0), 2.9], "shooting_gallery": [Vector3(0, 1.7, 0), 3.2], "striker": [Vector3(0, 4.0, 0), 3.6], "punch_and_judy": [Vector3(0, 2.0, 0.8), 2.6],
	"fair_organ": [Vector3(0, 3.0, 0), 4.0], "showmans_engine": [Vector3(0, 2.6, 0), 3.4],
	"caban": [Vector3(0, 2.2, 0), 3.6], "crusher": [Vector3(-2, 8.0, -5.0), 9.0],
	"picture_palace": [Vector3(0, 5.0, 9.0), 8.0], "fire_hydrant": [Vector3(0, 1.0, 0), 2.0], "hotdog_cart": [Vector3(0, 1.6, 0), 3.0], "subway_entrance": [Vector3(0, 1.5, 0), 4.0], "office_block": [Vector3(3.0, 14.0, 8.5), 12.0], "mercer_station": [Vector3(0, 7.0, 4.3), 11.0],
	"container_ship": [Vector3(-53, 12.0, 0), 12.0], "tug": [Vector3(0, 3.6, 0), 8.0], "customs": [Vector3(0, 3.0, 0), 8.0], "reach_stacker": [Vector3(0, 3.0, 0), 5.0],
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
		man.position = Vector3(5.5 + 1.9 * k + 7.15 * far, 1.3, 4.75)
		man.rotation = Vector3(0, PI if back and a.t >= 0.0 else 0.0, 0.0 if walking else 0.02 * sin(a.time * 0.8 + k * 2.0))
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


# --- in the country ---------------------------------------------------------

func _part(a: Dictionary, name: String) -> Node3D:
	return a.node.find_child(name + "*", true, false)


func _clink(a: Dictionary, ids: Array, db: float, pitch: float, at: Vector3) -> void:
	_sound(a, ids[randi() % ids.size()], db, pitch * randf_range(0.96, 1.04), at)


## How far along something is that goes there, stays a while and comes back: 0, up to 1, and 0 again.
static func _there(t: float, go: float, stay: float, back: float) -> float:
	return smoothstep(0.0, go, t) * (1.0 - smoothstep(go + stay, go + stay + back, t)) if t >= 0.0 else 0.0


func _over(a: Dictionary, secs: float) -> void:
	if a.t > secs:
		a.t = -1.0


func _set_field_gate(a: Dictionary) -> void:
	a.gate = _part(a, "Gate")


func _click_field_gate(a: Dictionary) -> void:
	_sound(a, "creak", 0.0, 1.0, Vector3(-1.7, 1, 0))
	_after(a, 5.0, func(): _sound(a, "creak", -2.0, 1.12, Vector3(-1.7, 1, 0)))
	_after(a, 6.9, func(): _sound(a, "plank_0", -4.0, 1.5, Vector3(1.8, 1, 0)))


func _run_field_gate(a: Dictionary, _delta: float) -> void:
	a.gate.rotation.y = 1.45 * _there(a.t, 1.8, 3.0, 2.1)
	_over(a, 7.2)


func _set_swing(a: Dictionary) -> void:
	a.seat = _part(a, "Seat")
	a.high = 0.16


func _click_swing(a: Dictionary) -> void:
	for k in 8:
		_after(a, 0.4 + k * 1.42, func(): _sound(a, "creak", -9.0, 1.5 + 0.1 * (k % 2), Vector3(0, 2.5, 0)))


func _run_swing(a: Dictionary, delta: float) -> void:
	a.high = move_toward(a.high, 0.85 if a.t >= 0.0 and a.t < 8.5 else 0.16, delta * 0.16)
	a.seat.rotation.x = a.high * sin(a.time * TAU / 2.84)
	_over(a, 13.0)


func _set_children(a: Dictionary) -> void:
	for k in ["Boy", "Girl", "Friend", "Ball", "Rope"]:
		a[k] = _part(a, k)
	a.girl = a.Girl.position
	a.rope = a.Rope.position


func _click_children(a: Dictionary) -> void:
	_sound(a, "ball", 0.0, 0.8)
	for k in 3:
		_after(a, 2.1 + 0.5 * k, func(): _sound(a, "ball", -4.0 - 4.0 * k, 1.0 + 0.1 * k))


## The boys kick the ball to and fro, and the girl skips.
func _run_children(a: Dictionary, _delta: float) -> void:
	var from := Vector3(-0.72, 0.11, -0.25)
	var to := Vector3(-0.1, 0.11, 0.55)
	var u := fposmod(a.time / 1.5, 2.0)
	var w := clampf((u if u < 1.0 else u - 1.0) * 1.6, 0.0, 1.0)
	var at: Vector3 = (from.lerp(to, w) if u < 1.0 else to.lerp(from, w)) + Vector3.UP * 0.25 * sin(w * PI)
	if a.t >= 0.0:                            # one goes up, and up
		var v: float = clampf(a.t / 2.1, 0.0, 1.0)
		at = from.lerp(to, v) + Vector3.UP * 5.5 * 4.0 * v * (1.0 - v)
		if a.t > 2.1:
			at = to + Vector3.UP * 0.5 * absf(sin((a.t - 2.1) * TAU)) * clampf(3.6 - a.t, 0.0, 1.0)
	a.Ball.position = at
	a.Boy.rotation.z = 0.12 * maxf(0.0, sin(u * PI))
	a.Friend.rotation.z = -0.12 * minf(0.0, sin(u * PI))
	for k in [a.Boy, a.Friend]:
		k.rotation.y = atan2(k.position.z - at.z, at.x - k.position.x)
	var turn: float = a.time * TAU * 1.15
	a.Rope.rotation.z = -turn
	a.Girl.position = a.girl + Vector3.UP * maxf(0.0, cos(turn)) * 0.17
	_over(a, 4.0)


func _set_dog_walker(a: Dictionary) -> void:
	a.walker = _part(a, "Walker")
	a.dog = _part(a, "Dog")
	a.stick = _part(a, "Stick")
	a.home = a.dog.position
	a.hand = a.stick.position


func _click_dog_walker(a: Dictionary) -> void:
	_sound(a, "card_0", -3.0, 1.5)
	_after(a, 1.1, func(): _sound(a, "card_0", -8.0, 1.0, Vector3(7, 0, 1)))


## The stick is thrown, and the dog fetches it.
func _run_dog_walker(a: Dictionary, _delta: float) -> void:
	var goal := Vector3(7.2, 0.0, 1.4)
	var fly: float = clampf((a.t - 0.25) / 0.9, 0.0, 1.0)
	var out: float = smoothstep(0.6, 2.9, a.t)
	var back: float = smoothstep(3.5, 6.3, a.t)
	var at: Vector3 = a.home.lerp(goal, out - back) if a.t >= 0.0 else a.home
	var running: bool = a.t > 0.6 and a.t < 2.9 or a.t > 3.5 and a.t < 6.3
	at.y = _level(a, at) + (0.14 * absf(sin(a.t * 11.0)) if running else 0.0)
	a.dog.position = at
	a.dog.rotation.y = -(goal - a.home).signed_angle_to(Vector3.RIGHT, Vector3.UP) + (PI if a.t > 3.3 and a.t < 6.5 else 0.0)
	if a.t < 0.0:
		a.dog.rotation.y = 0.25 * sin(a.time * 0.7)
	a.dog.rotation.z = 0.16 * sin(a.t * 11.0) if running else 0.0
	a.walker.rotation.z = -0.14 * sin(clampf(a.t / 0.5, 0.0, 1.0) * PI) if a.t >= 0.0 else 0.0
	if a.t < 0.25 or a.t > 6.3:
		a.stick.position = a.hand
		a.stick.rotation = Vector3.ZERO
	elif a.t < 3.2:
		var end := goal + Vector3.UP * (_level(a, goal) + 0.05)
		a.stick.position = a.hand.lerp(end, fly) + Vector3.UP * 2.6 * 4.0 * fly * (1.0 - fly)
		a.stick.rotation = Vector3(0, 0, fly * 15.0)
	else:                                     # in the dog's mouth
		a.stick.position = at + Vector3(-0.55, 0.62, 0) * (1.0 if back < 1.0 else 0.0)
		a.stick.rotation = Vector3(0, PI / 2.0, 0)
	_over(a, 6.6)


## How much higher the ground is at a place beside something than where that stands.
func _level(a: Dictionary, at: Vector3) -> float:
	var p: Vector3 = a.node.to_global(Vector3(at.x, 0, at.z))
	return game.land.at(p.x, p.z) - a.node.global_position.y


func _set_gardener(a: Dictionary) -> void:
	a.top = _part(a, "Digger")


func _click_gardener(a: Dictionary) -> void:
	for k in 4:
		_after(a, 0.4 + k * 1.6, func(): _clink(a, ["spade_0", "spade_1"], -6.0, 1.15, Vector3(0.7, 0, 0)))


func _run_gardener(a: Dictionary, _delta: float) -> void:
	var pace := 1.6 if a.t >= 0.0 else 4.2
	var u: float = fposmod((a.t if a.t >= 0.0 else a.time) / pace, 1.0)
	a.top.rotation.z = -0.12 * sin(u * PI) ** 2 + 0.42 * smoothstep(0.45, 0.7, u) * (1.0 - smoothstep(0.8, 1.0, u))
	a.top.rotation.y = 0.5 * smoothstep(0.55, 0.75, u) * (1.0 - smoothstep(0.85, 1.0, u))
	_over(a, 6.4)


func _fowls(a: Dictionary, corn: Vector3) -> void:
	a.corn = corn
	a.birds = []
	for n in a.node.find_children("Hen*", "MeshInstance3D", true, false):
		a.birds.append([n, n.get_child(0), n.position, randf() * 7.0])


func _set_hens(a: Dictionary) -> void:
	_fowls(a, Vector3(0, 0, 0))


func _click_hens(a: Dictionary) -> void:
	_sound(a, "hens")


## Hens peck about, a little here and a little there. When there is corn they all come running.
func _run_hens(a: Dictionary, delta: float) -> void:
	for k in a.birds.size():
		var b: Array = a.birds[k]
		var n: Node3D = b[0]
		var goal: Vector3 = b[2] + Vector3(sin(floorf((a.time + b[3]) / 4.0) * 2.1 + k), 0, cos(floorf((a.time + b[3]) / 4.0) * 1.7 + k)) * 0.35
		if a.t >= 0.0 and a.t < 5.5:
			goal = a.corn + Vector3.RIGHT.rotated(Vector3.UP, TAU * k / a.birds.size() + 0.4) * 0.3
		var go := goal - n.position
		go.y = 0.0
		if go.length() > 0.05:
			var step: float = minf(go.length(), delta * (2.6 if a.t >= 0.0 else 0.35))
			n.position += go.normalized() * step
			n.rotation.y = lerp_angle(n.rotation.y, atan2(-go.z, go.x), minf(1.0, delta * 9.0))
		n.position.y = _level(a, n.position) if a.kind == "hens" else 0.0
		var peck: float = maxf(0.0, sin(a.time * (9.0 if a.t >= 0.0 else 3.1) + b[3] * 3.0))
		b[1].rotation.z = -1.5 * peck if go.length() < 0.1 and (a.t >= 0.0 or sin(a.time * 0.6 + b[3]) > -0.2) else 0.0
	_over(a, 7.0)


func _set_henhouse(a: Dictionary) -> void:
	_fowls(a, Vector3(0.1, 0, 1.8))


func _click_henhouse(a: Dictionary) -> void:
	_sound(a, "hens")


func _run_henhouse(a: Dictionary, delta: float) -> void:
	_run_hens(a, delta)


func _set_beehives(a: Dictionary) -> void:
	a.bees = []
	for k in 26:
		game._box(a.node, Vector3.ZERO, Vector3(0.028, 0.02, 0.02), "Black" if k % 2 else "FruitOrange")
		a.bees.append(a.node.get_child(-1))
		a.bees[k].cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


func _click_beehives(a: Dictionary) -> void:
	_sound(a, "bees")


## A few come and go at the doors. Knock, and they all come out to see.
func _run_beehives(a: Dictionary, _delta: float) -> void:
	var out: float = _there(a.t, 1.0, 3.6, 2.2)
	for k in a.bees.size():
		var door := Vector3(-1.35 + 1.35 * (k % 3), 0.32, 0.45 if k % 3 != 1 else 0.6)
		var u: float = a.time * (0.9 + 0.05 * k) + k * 1.7
		var wide := 0.25 + 1.2 * out
		var ring := Vector3(sin(u * 2.3) * wide, 0.5 + 0.35 * sin(u * 3.1) + 1.1 * out * (0.5 + 0.5 * sin(u)), 0.45 + cos(u * 1.9) * wide * 0.8)
		var busy: float = out if k > 5 else maxf(out, 0.5 - 0.5 * cos(u * 0.8))
		a.bees[k].visible = busy > 0.04
		a.bees[k].position = door + ring * busy
	_over(a, 7.0)


# --- in the village -----------------------------------------------------------

func _set_village_pump(a: Dictionary) -> void:
	a.handle = _part(a, "Handle")
	a.woman = game._put("figure2", Vector3(1.2, 0.0, -0.15), PI, a.node)
	game._box(a.node, Vector3.ZERO, Vector3(0.07, 1.0, 0.07), "White")
	a.water = a.node.get_child(-1)
	a.water.visible = false


func _click_village_pump(a: Dictionary) -> void:
	for k in 5:
		_after(a, 0.1 + k * 1.3, func(): _sound(a, "pump_stroke", 0.0, randf_range(0.95, 1.05), Vector3(0, 1, 0)))


func _run_village_pump(a: Dictionary, _delta: float) -> void:
	var on: bool = a.t >= 0.0 and a.t < 6.6
	var u: float = fposmod(a.t / 1.3, 1.0) if on else 0.0
	a.handle.rotation.z = 0.95 * sin(u * PI)
	a.woman.rotation.x = 0.0
	a.woman.rotation.z = -0.10 * sin(u * PI)
	a.water.visible = on and u > 0.3 and u < 0.95
	_stretch(a.water, Vector3(0, 1.12, 0.33), 0.74)
	_over(a, 7.0)


func _set_garage(a: Dictionary) -> void:
	a.man = _part(a, "Man")
	a.petrol = [_part(a, "Petrol0"), _part(a, "Petrol1")]


func _click_garage(a: Dictionary) -> void:
	for k in 4:
		_after(a, 1.4 + k * 1.1, func(): _sound(a, "barrow", -6.0, 1.7, Vector3(1.1, 1.2, 5.6)))
		_after(a, 6.2 + k * 1.3, func(): _sound(a, "fire_bell", -10.0, 1.9, Vector3(1.1, 2.0, 5.6)))


## He goes to the pump, winds the petrol up into the globe, and lets it out again a gallon at a time.
func _run_garage(a: Dictionary, _delta: float) -> void:
	var to: float = _there(a.t, 1.2, 10.4, 1.2)
	a.man.position.x = -0.2 + 0.72 * to
	a.man.rotation.y = 0.0 if a.t < 11.6 else PI
	a.man.rotation.x = 0.0
	a.man.rotation.z = (-0.09 * sin(a.t * 6.0) if a.t > 1.3 and a.t < 5.8 else 0.02 * sin(a.time))
	var full := 1.0
	if a.t >= 0.0:
		full = lerpf(0.12, 1.0, smoothstep(1.3, 5.8, a.t)) if a.t < 6.0 else 1.0
		for k in 4:
			full -= 0.22 * smoothstep(6.2 + k * 1.3, 7.1 + k * 1.3, a.t)
		full = lerpf(full, 1.0, smoothstep(12.0, 13.2, a.t))
	a.petrol[1].scale.y = maxf(full, 0.05)
	_over(a, 13.5)


func _set_forge(a: Dictionary) -> void:
	a.smith = _part(a, "Smith")
	a.arm = _part(a, "Hammer")
	a.sparks = []
	for k in 16:
		game._box(a.node, Vector3.ZERO, Vector3(0.05, 0.03, 0.03), "Lamp")
		var s: Node3D = a.node.get_child(-1)
		s.visible = false
		s.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		a.sparks.append([s, Vector3.ZERO])
	a.fire = OmniLight3D.new()
	a.fire.light_color = Color(1.0, 0.55, 0.2)
	a.fire.omni_range = 5.0
	a.fire.position = Vector3(0, 1.2, 3.2)
	a.node.add_child(a.fire)


const BLOWS := [0.5, 1.05, 1.6, 2.15, 2.7, 4.0, 4.55, 5.1, 5.65, 6.2, 6.5, 6.8]

func _click_forge(a: Dictionary) -> void:
	for at in BLOWS:
		_after(a, at, func():
			_clink(a, ["anvil_0", "anvil_1", "anvil_2"], 0.0 if at < 6.3 else -7.0, 1.0, Vector3(0, 1, 4.3))
			for s in a.sparks:
				s[1] = Vector3(randf_range(-2.2, 2.2), randf_range(0.8, 3.2), randf_range(-1.6, 2.2)))


## The smith strikes, the iron sings, and sparks fly off it.
func _run_forge(a: Dictionary, delta: float) -> void:
	var lift := 0.25 + 0.06 * sin(a.time * 1.4)
	var since := 9.0
	if a.t >= 0.0:
		for at in BLOWS:
			var d: float = a.t - at
			if d < 0.0 and d > -0.5:
				lift = 1.75 * sin(clampf(-d / 0.5, 0.0, 1.0) * PI) ** 0.6
				break
			elif d >= 0.0:
				since = d
				lift = -0.05
	a.arm.rotation.z = lift
	a.smith.rotation.z = -0.08 * (1.0 - clampf(lift, 0.0, 1.0)) if a.t >= 0.0 else 0.0
	for s in a.sparks:
		s[0].visible = since < 0.45
		s[0].position = Vector3(0.05, 1.05, 4.3) + s[1] * since + Vector3.DOWN * 7.0 * since * since
	a.fire.light_energy = 1.2 + 0.25 * sin(a.time * 11.0) + 0.2 * sin(a.time * 17.3) + (0.9 if a.t >= 0.0 else 0.0)
	_over(a, 7.6)


func _set_school(a: Dictionary) -> void:
	a.bell = _part(a, "Bell")
	a.pupils = []
	for k in 8:
		var n: Node3D = game._put("pupil%d" % (k % 2), Vector3.ZERO, 0.0, a.node)
		n.visible = false
		a.pupils.append(n)


func _click_school(a: Dictionary) -> void:
	for k in 9:
		_after(a, 0.2 + k * 0.62, func(): _sound(a, "school_bell", 0.0 if k < 8 else -5.0, 1.0 if k % 2 == 0 else 0.985, Vector3(-3.1, 6, 0)))
	for k in 30:
		_after(a, 2.6 + k * 0.42, func(): _sound(a, "tread", -16.0, randf_range(1.5, 2.0), Vector3(0, 0, 4)))


## Playtime: the bell is rung, and they all run out, round the yard and in again.
func _run_school(a: Dictionary, _delta: float) -> void:
	a.bell.rotation.x = 0.7 * sin(a.t * TAU / 1.24) * (1.0 - smoothstep(5.0, 6.4, a.t)) if a.t >= 0.0 else 0.0
	const PATH := [Vector2(-1.55, 2.9), Vector2(-1.55, 3.8), Vector2(1.5, 4.0), Vector2(4.3, 4.3), Vector2(3.8, 5.2), Vector2(0.0, 5.3), Vector2(-4.0, 5.2), Vector2(-4.4, 3.6), Vector2(-3.0, 3.1), Vector2(0.5, 4.6), Vector2(3.4, 4.9), Vector2(-0.6, 4.7), Vector2(-1.55, 3.8), Vector2(-1.55, 2.9)]
	for k in a.pupils.size():
		var u: float = (a.t - 2.4 - k * 0.45) / 0.95
		var n: Node3D = a.pupils[k]
		n.visible = a.t >= 0.0 and u > 0.0 and u < PATH.size() - 1.0
		if not n.visible:
			continue
		var i := int(u)
		var p: Vector2 = PATH[i].lerp(PATH[i + 1], u - i)
		var h: Vector2 = (PATH[i + 1] - PATH[i]).normalized()
		var side: float = (0.22 if k % 2 else -0.22) * minf(1.0, minf(u, PATH.size() - 1.0 - u))
		n.position = Vector3(p.x - h.y * side, 0.06 + 0.1 * absf(sin(a.t * 10.0 + k)), p.y + h.x * side)
		n.rotation = Vector3(0, -h.angle(), 0.1 * sin(a.t * 10.0 + k))
	_over(a, 19.0)


func _set_cinema(a: Dictionary) -> void:
	a.bulbs = [_part(a, "Bulbs0"), _part(a, "Bulbs1"), _part(a, "Bulbs2")]
	a.show = SpotLight3D.new()
	a.show.position = Vector3(0, 1.6, 4.7)
	a.show.rotation = Vector3(-0.25, PI, 0)
	a.show.spot_range = 9.0
	a.show.spot_angle = 50.0
	a.show.light_color = Color(0.75, 0.85, 1.0)
	a.show.light_energy = 0.0
	a.node.add_child(a.show)


func _click_cinema(a: Dictionary) -> void:
	_sound(a, "projector", 0.0, 1.0, Vector3(0, 3, 4))
	_after(a, 7.0, func(): _sound(a, "projector", -2.0, 1.0, Vector3(0, 3, 4)))


## The bulbs run round the canopy. When a film is on, its light flickers out through the doors.
func _run_cinema(a: Dictionary, _delta: float) -> void:
	var lit := int(a.time * (7.0 if a.t >= 0.0 else 2.0)) % 3
	for k in 3:
		a.bulbs[k].scale = Vector3.ONE * (1.0 if k == lit else 0.995)
		a.bulbs[k].transparency = 0.0 if k == lit else 0.72
	var on: float = _there(a.t, 0.8, 11.5, 1.2)
	a.show.light_energy = on * (3.2 + 2.2 * sin(a.time * 9.0) * sin(a.time * 3.7) + 1.1 * sin(a.time * 23.0))
	_over(a, 14.0)


func _set_windmill(a: Dictionary) -> void:
	a.sails = _part(a, "Sails")
	a.fan = _part(a, "Fan")
	a.sack = game._put("sack", Vector3(0, 0, 3.35), 0.0, a.node)
	a.sack.visible = false
	a.chain = _rope(a.node, 0.04)
	a.chain.visible = false
	a.spin = randf() * TAU
	a.pace = 0.5


func _click_windmill(a: Dictionary) -> void:
	_sound(a, "mill_stones", 0.0, 1.0, Vector3(0, 3, 0))
	_after(a, 7.0, func(): _sound(a, "mill_stones", -1.0, 0.97, Vector3(0, 3, 0)))
	_after(a, 11.8, func(): _sound(a, "plank_1", -5.0, 0.9, Vector3(0, 3.4, 3)))


## The sails go round with the wind. Clicked, they are let out, and hoist three sacks up to the stage.
func _run_windmill(a: Dictionary, delta: float) -> void:
	a.pace = move_toward(a.pace, 1.7 if a.t >= 0.0 and a.t < 12.0 else 0.5, delta * 0.45)
	a.spin += a.pace * delta
	a.sails.rotation.z = -a.spin
	a.fan.rotation.x = a.time * 0.4
	var u: float = a.t / 4.0
	a.sack.visible = a.t >= 0.0 and u < 3.0
	a.chain.visible = a.sack.visible
	if a.sack.visible:
		var y: float = 0.75 + 3.6 * smoothstep(0.15, 0.85, fposmod(u, 1.0))
		a.sack.position = Vector3(0.06 * sin(a.time * 2.0), y, 3.72)
		_stretch(a.chain, Vector3(0.0, 11.9, 3.72), 11.9 - y)
	_over(a, 14.5)


func _set_fire_station(a: Dictionary) -> void:
	a.doors = [_part(a, "Door0"), _part(a, "Door1")]
	a.bell = _part(a, "Bell")
	a.engine = _part(a, "Engine")


func _click_fire_station(a: Dictionary) -> void:
	for k in 26:
		_after(a, 0.1 + k * 0.17, func(): _sound(a, "fire_bell", -3.0, 1.0, Vector3(0, 3.6, 4.5)))
	_after(a, 2.2, func(): _sound(a, "old_engine", 0.0, 1.25, Vector3(-1.9, 1, 3)))
	for at in [1.0, 14.6]:
		_after(a, at, func(): _sound(a, "creak", -7.0, 0.8, Vector3(-2, 2, 4)))
	for k in 12:
		_after(a, 5.4 + k * 0.25, func(): _sound(a, "fire_bell", -9.0, 1.5, Vector3(-1.6, 1.6, 6)))


## The alarm: the doors fly open and the engine stands ready on the apron, its own bell going, until word comes that it was nothing.
func _run_fire_station(a: Dictionary, _delta: float) -> void:
	a.bell.rotation.x = 0.35 * sin(a.t * 37.0) if a.t >= 0.0 and a.t < 4.5 else 0.0
	var open: float = _there(a.t, 1.9, 12.4, 1.6) if a.t >= 0.0 else 0.0
	a.doors[0].rotation.y = -1.9 * open
	a.doors[1].rotation.y = 1.9 * open
	a.engine.position.z = 4.4 * _there(a.t - 3.2, 2.2, 4.0, 3.4)
	a.engine.position.y = 0.012 * sin(a.t * 40.0) if a.t > 2.2 and a.t < 12.8 else 0.0
	_over(a, 16.5)


# --- on wheels ----------------------------------------------------------------------

func _wheels(a: Dictionary, parts: Array) -> void:
	a.wheels = []
	for row in parts:
		var n := _part(a, row[0])
		if n:
			a.wheels.append([n, row[1]])
	a.parts = []
	for n in a.node.get_children():
		a.parts.append([n, n.position])
	a.gone = 0.0


## Move the whole of it along by itself, leaving its place where it is, and turn the wheels to match.
func _roll(a: Dictionary, x: float) -> void:
	a.gone = x
	var fore := _level(a, Vector3(x + 1.2, 0, 0))
	var aft := _level(a, Vector3(x - 1.2, 0, 0))
	var tilt := atan2(fore - aft, 2.4)
	var b := Basis(Vector3.BACK, tilt)
	for row in a.parts:
		row[0].position = b * row[1] + Vector3(x, (fore + aft) / 2.0, 0)
		row[0].rotation.z = tilt
	for w in a.wheels:
		w[0].rotation.z = tilt - x / w[1]


## How far it can go forward before something stands in the way.
func _room_ahead(a: Dictionary, half: float, most: float) -> float:
	var mine: Dictionary = a.item
	var far := 0.0
	while far < most:
		var p: Vector3 = a.node.to_global(Vector3(half + far + 0.6, 0, 0))
		var at := Vector2(p.x, p.z)
		var id: int = game.scenery.under(at, 0.5)
		if id >= 0 and id != mine.id or not game.land.on_board(at, 1.0) or not game.plan.nearest(at, 2.8).is_empty() or absf(game.land.at(at.x, at.y) - a.node.global_position.y) > 1.6:
			break
		far += 0.5
	return far


func _set_tractor(a: Dictionary) -> void:
	_wheels(a, [["Wheel0", 0.74], ["Wheel1", 0.74], ["Steer0", 0.42], ["Steer1", 0.42]])
	a.far = 0.0


func _click_tractor(a: Dictionary) -> void:
	a.far = _room_ahead(a, 1.8, 9.0)
	_sound(a, "old_engine", 0.0, 1.0, Vector3(0.9, 1, 0))


## He takes it down the field and back again.
func _run_tractor(a: Dictionary, _delta: float) -> void:
	if a.t >= 0.0:
		_roll(a, a.far * _there(a.t - 1.4, 3.4, 0.6, 3.4))
		if fposmod(a.t, 0.16) < 0.07 and a.t < 9.3:
			var p := Vector3(0.9 + a.gone, 2.3, -0.1)
			game.plume.puff(a.node.to_global(p), Vector3(randf_range(-0.2, 0.2), 1.6, randf_range(-0.2, 0.2)), 0.8, 0.07, 0.35, 0.5, 0.35, 0.3)
	if a.t > 9.6:
		_roll(a, 0.0)
		a.t = -1.0


func _set_steam_roller(a: Dictionary) -> void:
	_wheels(a, [["Wheel0", 0.86], ["Wheel1", 0.86], ["Steer0", 0.6]])
	a.fly = _part(a, "Flywheel")
	a.turned = 0.0
	a.far = 0.0


func _click_steam_roller(a: Dictionary) -> void:
	a.far = _room_ahead(a, 2.6, 7.0)
	_sound(a, "roller", 0.0, 1.0)
	_after(a, 8.6, func(): _sound(a, "roller", 0.0, 0.97))


## Up the road and down it, twice, until it is flat.
func _run_steam_roller(a: Dictionary, delta: float) -> void:
	if a.t >= 0.0:
		_roll(a, a.far * (0.5 - 0.5 * cos(clampf(a.t / 17.2, 0.0, 1.0) * TAU * 2.0)))
		a.turned += delta * 9.0 * sin(clampf(a.t / 17.2, 0.0, 1.0) * TAU * 2.0)
		if fposmod(a.t, 0.42) < 0.07:
			game.plume.puff(a.node.to_global(Vector3(1.5 + a.gone, 3.1, 0)), Vector3(randf_range(-0.2, 0.2), 2.4, randf_range(-0.2, 0.2)), 2.0, 0.16, 0.7, 0.4, 0.6, 0.6)
	a.fly.rotation.z = a.turned
	if a.t > 17.4:
		_roll(a, 0.0)
		a.t = -1.0


func _set_horse_and_cart(a: Dictionary) -> void:
	a.bed = _part(a, "Bed")
	a.roots = _part(a, "Roots")
	a.heap = _part(a, "Heap")
	a.man = _part(a, "Carter")
	a.body = _part(a, "Body")
	a.home = a.man.position
	a.heap.visible = false


func _click_horse_and_cart(a: Dictionary) -> void:
	_sound(a, "creak", -4.0, 0.7, Vector3(-2, 1, 0))
	_after(a, 1.7, func(): _sound(a, "stone_pour", -5.0, 0.62, Vector3(-3.6, 0, 0)))
	for k in 3:
		_after(a, 0.6 + k * 0.5, func(): _sound(a, "hoof", -5.0, randf_range(0.9, 1.1), Vector3(0.8, 0, 0)))
	_after(a, 5.6, func(): _sound(a, "plank_0", -3.0, 0.8, Vector3(-2, 1, 0)))
	for k in 7:
		_after(a, 8.6 + k * 1.5, func(): _clink(a, ["spade_0", "spade_1"], -7.0, 1.0, Vector3(-3.6, 0, 0)))


## The cart is tipped, and the roots tumble out. Then he has to shovel them all in again.
func _run_horse_and_cart(a: Dictionary, _delta: float) -> void:
	var tip: float = smoothstep(0.1, 1.9, a.t) * (1.0 - smoothstep(4.2, 5.6, a.t)) if a.t >= 0.0 else 0.0
	a.bed.rotation.z = 0.95 * tip
	var out: float = smoothstep(1.4, 2.9, a.t) if a.t >= 0.0 else 0.0
	var back: float = smoothstep(8.4, 19.0, a.t) if a.t >= 0.0 else 0.0
	a.roots.visible = out < 0.98 or back > 0.03
	a.roots.position = Vector3(-1.9 * out if back <= 0.03 else 0.0, 0.11, 0)
	a.roots.scale = Vector3(1, 1.0 - 0.7 * out, 1) if back <= 0.03 else Vector3(1, maxf(back, 0.1), 1)
	a.heap.visible = out > 0.25 and back < 0.97
	a.heap.scale = Vector3.ONE * maxf(smoothstep(0.2, 1.0, out) * pow(1.0 - back, 0.5), 0.05)
	a.body.rotation.y = 0.02 * sin(a.time * 0.8)
	var work: float = smoothstep(6.4, 8.0, a.t) * (1.0 - smoothstep(19.4, 21.0, a.t)) if a.t >= 0.0 else 0.0
	a.man.position = a.home.lerp(Vector3(-3.3, 0, 1.15), work) + Vector3.BACK * 0.5 * sin(work * PI)
	a.man.rotation.y = lerp_angle(0.0, PI / 2.0 + 0.35, smoothstep(0.9, 1.0, work)) if work > 0.9 or work == 0.0 else (PI if a.t < 10.0 else 0.0)
	a.man.rotation.z = -0.3 * maxf(0.0, sin((a.t - 8.3) * TAU / 1.5)) if work > 0.99 else 0.0
	_over(a, 21.4)


# --- about the railway ----------------------------------------------------------------

func _set_footbridge(a: Dictionary) -> void:
	a.man = game._put("figure1", Vector3.ZERO, 0.0, a.node)
	a.man.visible = false


func _click_footbridge(a: Dictionary) -> void:
	for k in 34:
		_after(a, 0.5 + k * 0.52, func(): _sound(a, "tread", -9.0, randf_range(0.9, 1.1), Vector3(0, 6, 5)))


## Somebody comes up the steps, over the line, and down the other side.
func _run_footbridge(a: Dictionary, _delta: float) -> void:
	const WAY := [Vector3(9.6, 0, -0.2), Vector3(5.5, 3.3, -0.2), Vector3(4.6, 3.3, -0.2), Vector3(0.5, 6.35, -0.2), Vector3(0.0, 6.35, 0.3), Vector3(0.0, 6.35, 10.5), Vector3(0.5, 6.35, 11.0), Vector3(4.6, 3.3, 11.0), Vector3(5.5, 3.3, 11.0), Vector3(9.6, 0, 11.0)]
	a.man.visible = a.t >= 0.0
	if a.t < 0.0:
		return
	var gone: float = a.t * 1.75
	for k in WAY.size() - 1:
		var l: float = WAY[k].distance_to(WAY[k + 1])
		if gone <= l:
			var h: Vector3 = WAY[k + 1] - WAY[k]
			a.man.position = WAY[k] + h * gone / l
			a.man.rotation.y = atan2(-h.z, h.x)
			return
		gone -= l
	a.t = -1.0
	a.man.visible = false


func _set_coal_stage(a: Dictionary) -> void:
	a.jib = _part(a, "Jib")


func _click_coal_stage(a: Dictionary) -> void:
	_sound(a, "creak", -4.0, 0.75, Vector3(3.4, 4, -1.9))
	_after(a, 3.0, func(): _sound(a, "coal", -3.0, 1.0, Vector3(2.5, 3, 1)))
	_after(a, 6.0, func(): _sound(a, "creak", -5.0, 0.8, Vector3(3.4, 4, -1.9)))


## A tub is swung out over the line and back. It stays in on its own side while a train is going by.
func _run_coal_stage(a: Dictionary, _delta: float) -> void:
	a.jib.rotation.y = lerpf(-1.9, 0.25, _there(a.t, 2.8, 2.4, 2.8))
	_over(a, 8.4)


# --- at the container dock -------------------------------------------------------

func _set_container_ship(a: Dictionary) -> void:
	a.radar = _part(a, "Radar")
	a.lights = []
	for k in 7:
		var l := OmniLight3D.new()
		l.light_color = Color(1.0, 0.9, 0.7)
		l.omni_range = 13.0
		l.visible = false
		l.position = Vector3(-45.6 + 15.3 * k, 12.5, 0)
		a.node.add_child(l)
		a.lights.append(l)


func _click_container_ship(a: Dictionary) -> void:
	_sound(a, "ship_horn", 9.0, 0.72, Vector3(-52, 20, 0))
	for k in 3:
		_after(a, 4.6 + k * 2.4, func(): _sound(a, "splash", -3.0, 0.5 + 0.05 * k, Vector3(52, 0, 9)))


## The radar goes round all day. Click, and she sounds her horn, lights her decks one after another, and tries the thruster in her bow.
func _run_container_ship(a: Dictionary, delta: float) -> void:
	a.radar.rotation.y = a.time * 2.4
	for k in 7:
		var e: float = smoothstep(0.5 + 0.45 * k, 0.9 + 0.45 * k, a.t) * (1.0 - smoothstep(13.0 + 0.3 * k, 13.5 + 0.3 * k, a.t)) if a.t >= 0.0 else 0.0
		a.lights[k].visible = e > 0.01
		a.lights[k].light_energy = 5.0 * e
	var push: float = smoothstep(4.0, 5.2, a.t) * (1.0 - smoothstep(10.5, 12.5, a.t)) if a.t >= 0.0 else 0.0
	if push > 0.1 and randf() < delta * 60.0:
		var p: Vector3 = a.node.to_global(Vector3(51.0 + randf_range(-1.5, 1.5), 0, 7.5 + 4.0 * randf()))
		game.plume.puff(Vector3(p.x, _water(a) + 0.12, p.z), a.node.global_basis * Vector3(randf_range(-0.8, 0.8), 0.6, randf_range(1.0, 3.4)), 1.3, 0.3, 1.0, 0.0, 0.75, 0.05)
	a.next = a.get("next", 0.0) - delta
	if a.next < 0.0 and game.cam.position.distance_to(a.node.global_position) < 300.0:
		a.next = 0.4
		game.plume.puff(a.node.to_global(Vector3(-61.5, 21.8, 0)), Vector3(0.3, 1.7, 0.1), 3.0, 0.5, 0.9, 0.5, 0.22, 0.6)
	_over(a, 16.0)


const DROPS := 260

func _set_tug(a: Dictionary) -> void:
	a.guns = [_part(a, "Cannon0"), _part(a, "Cannon1")]
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = SphereMesh.new()
	mm.mesh.radius = 0.5
	mm.mesh.height = 1.0
	mm.mesh.radial_segments = 8
	mm.mesh.rings = 4
	mm.instance_count = DROPS * 2
	mm.visible_instance_count = 0
	mm.custom_aabb = AABB(Vector3(-45, -5, -45), Vector3(90, 45, 90))
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.93, 0.97, 1.0, 0.34)
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.roughness = 0.25
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	a.water = MultiMeshInstance3D.new()
	a.water.multimesh = mm
	a.water.material_override = m
	a.water.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	a.node.add_child(a.water)


func _click_tug(a: Dictionary) -> void:
	_sound(a, "ship_horn", 3.0, 1.35, Vector3(0, 6, 0))
	for k in 2:
		_after(a, 1.4 + k * 5.2, func(): _sound(a, "fountain", 4.0, 0.8, Vector3(3, 4, 0)))


## She rides at her berth, and shows what her two water cannon can do: up, out and over in an arc that swings from side to side.
func _run_tug(a: Dictionary, delta: float) -> void:
	_bob(a, 0.5)
	var on: float = smoothstep(1.2, 2.8, a.t) * (1.0 - smoothstep(9.5, 10.6, a.t)) if a.t >= 0.0 else 0.0
	var gone: float = clampf((a.t - 9.5) / 2.4, 0.0, 1.0) if a.t >= 0.0 else 0.0           # the last of it is still in the air
	a.water.multimesh.visible_instance_count = DROPS * 2 if on > 0.0 or gone > 0.0 and gone < 1.0 else 0
	for g in 2:
		var side := -1.0 if g == 0 else 1.0
		var yaw: float = (-0.75 - side * 0.20 + 0.25 * sin(a.t * 0.9 + g)) * minf(on * 3.0, 1.0)       # out over the water, away from the quay
		var up := 0.15 + 0.72 * smoothstep(0.3, 1.4, a.t) * (1.0 - smoothstep(10.8, 12.0, a.t)) if a.t >= 0.0 else 0.15
		a.guns[g].rotation = Vector3(0, yaw, up)
		if a.water.multimesh.visible_instance_count == 0:
			continue
		var out := Vector3(cos(up) * cos(yaw), sin(up), -cos(up) * sin(yaw))
		var from: Vector3 = a.guns[g].position + out * 1.5
		var fast := 15.5 * maxf(sqrt(on), 0.5)
		for k in DROPS:
			var t: float = fposmod(fposmod(k * 0.618034, 1.0) + a.time * 0.47, 1.0) * 2.15
			var p := from + out * fast * t + Vector3.DOWN * 5.0 * t * t
			var v := out * fast + Vector3.DOWN * 10.0 * t
			var loose := 0.05 + 1.1 * t * t / 4.6
			p += Vector3(sin(k * 12.9), sin(k * 78.2), sin(k * 37.7)) * loose
			var seen := t > gone * 2.3 and p.y > -0.1 and (on > 0.02 or gone > 0.0)
			var x := v.normalized()
			var z := x.cross(Vector3.UP).normalized()
			var wide := (0.13 + 0.10 * t + 0.07 * sin(k * 5.3)) if seen else 0.0001
			a.water.multimesh.set_instance_transform(g * DROPS + k, Transform3D(Basis(x * (wide * 2.0 + 1.3), z.cross(x) * wide, z * wide), p))
		if on > 0.5 and randf() < delta * 22.0:
			var fall := (fast * out.y + sqrt(fast * fast * out.y * out.y + 20.0 * from.y)) / 10.0
			var hit: Vector3 = a.node.to_global(from + Vector3(out.x, 0, out.z) * fast * fall)
			game.plume.puff(Vector3(hit.x, _water(a) + 0.2, hit.z), Vector3(randf_range(-1, 1), 1.6, randf_range(-1, 1)), 1.0, 0.5, 1.5, 0.0, 0.6, 0.0)
	_over(a, 12.5)


## The customs open one up. Something is in it that was not on the list.
func _set_customs(a: Dictionary) -> void:
	a.doors = [_part(a, "Door0"), _part(a, "Door1")]
	a.car = game._put("car", Vector3(-4.0, 0.62, 0), 0.0, a.node, {"Paint": "5c1f1c"})
	a.men = [game._put("railwayman", Vector3(6.4, 0.06, 2.9), PI, a.node), game._put("railwayman", Vector3(7.6, 0.06, -2.9), PI, a.node)]
	a.dog = game._put("dog", Vector3(8.2, 0.06, -2.1), PI, a.node)


func _click_customs(a: Dictionary) -> void:
	_sound(a, "box_lock", 2.0, 1.0, Vector3(5, 2, 0))
	_after(a, 0.9, func(): _sound(a, "creak", 0.0, 0.8, Vector3(5, 2, 0)))
	_after(a, 4.2, func(): _sound(a, "old_engine", -6.0, 1.5, Vector3(4, 1, 0)))
	_after(a, 21.4, func(): _sound(a, "creak", 0.0, 0.7, Vector3(5, 2, 0)))
	_after(a, 23.0, func(): _sound(a, "box_land", -8.0, 1.5, Vector3(5, 2, 0)))


func _run_customs(a: Dictionary, _delta: float) -> void:
	var t: float = a.t
	var wide: float = smoothstep(0.7, 2.6, t) * (1.0 - smoothstep(21.0, 23.0, t)) if t >= 0.0 else 0.0
	a.doors[0].rotation.y = -2.5 * wide
	a.doors[1].rotation.y = 2.5 * wide
	var out: float = smoothstep(5.0, 9.0, t) * (1.0 - smoothstep(16.0, 20.0, t)) if t >= 0.0 else 0.0
	var x: float = lerpf(-4.0, 10.2, out)
	var level := func(q: float) -> float: return lerpf(0.62, 0.06, clampf((q - 4.8) / 2.9, 0.0, 1.0))
	var nose: float = level.call(x + 1.3)
	var tail: float = level.call(x - 1.3)
	a.car.position = Vector3(x, (nose + tail) / 2.0, 0)
	a.car.rotation.z = atan2(nose - tail, 2.6)
	# they look in, stand clear of it, and go round it with the dog
	var seen: float = smoothstep(2.6, 4.0, t) * (1.0 - smoothstep(4.2, 5.2, t)) if t >= 0.0 else 0.0
	var round: float = smoothstep(9.4, 12.5, t) * (1.0 - smoothstep(13.0, 15.6, t)) if t >= 0.0 else 0.0
	a.men[0].position = Vector3(6.4 - 1.2 * seen + 5.0 * round, 0.06, 2.9 - 1.3 * seen - 0.7 * round)
	a.men[1].position = Vector3(7.6 + 4.6 * round, 0.06, -2.9 + 0.8 * round)
	a.dog.position = Vector3(8.2 - 2.6 * seen + 4.4 * round, 0.06, -2.1 + 0.8 * seen + 0.3 * round)
	for k in 2:
		a.men[k].rotation.y = PI / 2.0 * (1.0 if k == 0 else -1.0) + (0.5 if k == 0 else -0.5) * sin(a.time * 0.3 + k)
	a.dog.rotation.y = PI + 0.5 * sin(a.time * 0.7) - 1.1 * round
	_over(a, 24.5)


func _click_reach_stacker(a: Dictionary) -> void:
	game.dockers.show_off(a.item.id)


func _run_reach_stacker(a: Dictionary, _delta: float) -> void:
	_over(a, 3.0)


# --- downtown ---------------------------------------------------------------------

## The picture palace: the bulbs round the marquee chase each other, and the evening's audience goes in.
func _set_picture_palace(a: Dictionary) -> void:
	a.bulbs = [_part(a, "Bulbs0"), _part(a, "Bulbs1")]
	a.doors = [_part(a, "Door0"), _part(a, "Door1")]
	a.queue = []
	for k in 7:
		var n: Node3D = game._put(["figure1", "figure2", "pupil0"][k % 3], Vector3.ZERO, 0.0, a.node)
		n.visible = false
		a.queue.append(n)


func _click_picture_palace(a: Dictionary) -> void:
	_sound(a, "fanfare", -4.0, 1.0, Vector3(0, 5, 9))
	_after(a, 2.0, func(): _sound(a, "door", 0.0, 1.0, Vector3(0, 1, 6)))
	_after(a, 15.5, func(): _sound(a, "projector", 2.0, 1.0, Vector3(0, 4, 4)))


func _run_picture_palace(a: Dictionary, _delta: float) -> void:
	var t: float = a.t
	var turn: float = a.time * (5.0 if t >= 0.0 else 0.8)
	for k in 2:
		a.bulbs[k].visible = int(turn) % 2 == k or t < 0.0 and int(turn) % 5 == 4
	var wide: float = smoothstep(1.8, 2.8, t) * (1.0 - smoothstep(14.0, 15.0, t)) if t >= 0.0 else 0.0
	a.doors[0].rotation.y = -1.3 * wide
	a.doors[1].rotation.y = 1.3 * wide
	for k in a.queue.size():                       # from either side along the pavement, and in between the doors
		var n: Node3D = a.queue[k]
		var s := -1.0 if k % 2 else 1.0
		var far: float = (t - 0.4 - k * 1.25) * 1.9 if t >= 0.0 else -1.0
		n.visible = far > 0.0 and far < 11.0
		var across := maxf(6.8 - far, 0.0)
		n.position = Vector3(s * (0.3 + across), 0.0, 10.2 - clampf(far - 6.8, 0.0, 5.2))
		n.rotation.y = (PI if s > 0.0 else 0.0) if across > 0.0 else PI / 2.0
	_over(a, 17.0)


## Somebody has opened a hydrant, as they do in the heat, and the children run through the spray.
func _set_fire_hydrant(a: Dictionary) -> void:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = SphereMesh.new()
	mm.mesh.radius = 0.5
	mm.mesh.height = 1.0
	mm.mesh.radial_segments = 6
	mm.mesh.rings = 3
	mm.instance_count = 420
	mm.visible_instance_count = 0
	mm.custom_aabb = AABB(Vector3(-4, -1, -1), Vector3(8, 5, 9))
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.9, 0.95, 1.0, 0.36)
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.roughness = 0.2
	a.water = MultiMeshInstance3D.new()
	a.water.multimesh = mm
	a.water.material_override = m
	a.water.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	a.node.add_child(a.water)
	a.kids = []
	for k in 3:
		var n: Node3D = game._put("pupil%d" % (k % 2), Vector3.ZERO, 0.0, a.node)
		n.visible = false
		a.kids.append(n)


func _click_fire_hydrant(a: Dictionary) -> void:
	_sound(a, "creak", -4.0, 1.5)
	for k in 3:
		_after(a, 1.0 + k * 3.4, func(): _sound(a, "fountain", 0.0, 1.25))
	_after(a, 3.0, func(): _sound(a, "shrieks", -12.0, 1.3))


func _run_fire_hydrant(a: Dictionary, _delta: float) -> void:
	var t: float = a.t
	var on: float = smoothstep(0.8, 1.6, t) * (1.0 - smoothstep(10.5, 11.6, t)) if t >= 0.0 else 0.0
	var mm: MultiMesh = a.water.multimesh
	mm.visible_instance_count = mm.instance_count if on > 0.02 else 0
	for k in mm.visible_instance_count:
		var f := fposmod(fposmod(k * 0.618034, 1.0) + a.time * 1.1, 1.0)
		var s := f * 0.95
		var p := Vector3(sin(k * 12.9) * 0.55 * f, 0.55 + 1.5 * on * s - 2.4 * s * s + sin(k * 7.7) * 0.18 * f, 0.25 + 4.6 * on * s)
		var w := 0.022 + 0.05 * f
		mm.set_instance_transform(k, Transform3D(Basis.from_scale(Vector3(w, w, w * 2.0 + 0.16) if p.y > -0.15 else Vector3.ONE * 0.0001), p))
	for k in 3:                                   # to and fro across it
		var n: Node3D = a.kids[k]
		n.visible = t >= 0.0 and t < 14.0
		var q: float = a.time * 0.55 + k * 2.1
		n.position = Vector3(3.0 * sin(q) * (1.0 + 0.15 * k), -0.16, 1.9 + 0.8 * k + 0.4 * cos(q * 1.7))
		n.rotation.y = 0.0 if cos(q) > 0.0 else PI
	_over(a, 14.0)


## The man at the cart has somebody to serve.
func _set_hotdog_cart(a: Dictionary) -> void:
	a.cook = game._put("railwayman", Vector3(0.1, 0, -1.2), -PI / 2.0, a.node)
	a.buyer = game._put("figure1", Vector3(5, 0, 1.4), PI, a.node)
	a.buyer.visible = false


func _click_hotdog_cart(a: Dictionary) -> void:
	_sound(a, "school_bell", -12.0, 1.9)
	_after(a, 3.2, func(): _sound(a, "sizzle", 2.0))


func _run_hotdog_cart(a: Dictionary, delta: float) -> void:
	var t: float = a.t
	a.cook.rotation.y = -PI / 2.0 + 0.5 * sin(a.time * 0.5) * (0.2 if t >= 0.0 else 1.0)
	a.cook.position.x = 0.1 + (0.35 * sin(t * 3.0) if t > 3.0 and t < 7.0 else 0.0)
	a.buyer.visible = t >= 0.0 and t < 13.0
	if a.buyer.visible:
		var x := lerpf(5.0, 0.2, smoothstep(0.0, 3.0, t)) if t < 8.0 else lerpf(0.2, -5.5, smoothstep(8.0, 13.0, t))
		a.buyer.position = Vector3(x, 0, 1.5)
		a.buyer.rotation.y = PI / 2.0 if t > 2.8 and t < 8.0 else PI
	if t > 3.2 and t < 7.0 and randf() < delta * 9.0:
		game.plume.puff(a.node.to_global(Vector3(0.3, 1.5, 0)), Vector3(0.1, 1.6, 0.1), 0.9, 0.10, 0.45, 0.0, 0.4, 0.0)
	_over(a, 13.2)


## A train has come in below, and everybody who was on it comes up the steps.
func _set_subway_entrance(a: Dictionary) -> void:
	a.out = []
	for k in 8:
		var n: Node3D = game._put(["figure2", "figure1", "pupil1", "figure0"][k % 4], Vector3.ZERO, 0.0, a.node)
		n.visible = false
		a.out.append(n)


func _click_subway_entrance(a: Dictionary) -> void:
	_sound(a, "metro_in", -3.0, 1.0, Vector3(0, -3, 0))
	_after(a, 4.6, func(): _sound(a, "air_doors", -3.0, 1.0, Vector3(0, -3, 0)))


func _run_subway_entrance(a: Dictionary, _delta: float) -> void:
	for k in a.out.size():
		var n: Node3D = a.out[k]
		var far: float = (a.t - 5.0 - k * 0.85) * 1.7 if a.t >= 0.0 else -1.0
		n.visible = far > 0.0 and far < 13.0
		var s := -1.0 if k % 3 == 0 else 1.0
		if far < 5.6:                              # up the steps, and then away along the pavement
			n.position = Vector3(-2.3 + far, lerpf(-3.7, 0.0, clampf(far / 4.6, 0.0, 1.0)), -0.35 + 0.7 * (k % 2))
			n.rotation.y = 0.0
		else:
			n.position = Vector3(3.3 + (far - 5.6), 0.0, (-0.35 + 0.7 * (k % 2)) + 0.3 * s * smoothstep(5.6, 8.0, far))
	_over(a, 20.0)


## Two men in a cradle come down the front, cleaning the windows a floor at a time.
func _set_office_block(a: Dictionary) -> void:
	a.cradle = game._put("window_cradle", Vector3(4.2, 27.0, 8.62), 0.0, a.node)
	a.men = [a.cradle.find_child("Cleaner0", true, false), a.cradle.find_child("Cleaner1", true, false)]
	a.ropes = []
	for s in [-1.0, 1.0]:
		var r := MeshInstance3D.new()
		r.mesh = BoxMesh.new()
		r.mesh.size = Vector3(0.045, 1.0, 0.045)
		r.material_override = game.surf.get_material("Iron")
		a.node.add_child(r)
		a.ropes.append([r, 4.2 + s * 1.4])


func _click_office_block(a: Dictionary) -> void:
	for k in 4:
		_after(a, 0.2 + k * 5.0, func(): _sound(a, "pry", -4.0, 0.8, Vector3(4, 20, 9)))
		_after(a, 2.4 + k * 5.0, func(): _sound(a, "squeegee", 0.0, randf_range(0.9, 1.1), Vector3(4, 20, 9)))


func _run_office_block(a: Dictionary, _delta: float) -> void:
	var t: float = a.t
	var y := 27.0
	if t >= 0.0:
		for k in 4:
			y -= 2.9 * smoothstep(0.2 + k * 5.0, 2.2 + k * 5.0, t)
		y += 11.6 * smoothstep(21.0, 27.0, t)
	a.cradle.position = Vector3(4.2, y, 8.62)
	var wipe: bool = t > 0.0 and t < 20.5 and fposmod(t - 0.2, 5.0) > 2.2
	for k in 2:
		a.men[k].position.x += ((0.16 * sin(a.time * 5.0 + k * 1.7) if wipe else 0.0) - a.men[k].get_meta("slid", 0.0))
		a.men[k].set_meta("slid", 0.16 * sin(a.time * 5.0 + k * 1.7) if wipe else 0.0)
	for r in a.ropes:
		r[0].position = Vector3(r[1], (y + 34.0) / 2.0 + 4.0, 9.1)
		r[0].scale.y = maxf(34.0 - y - 8.0, 0.1)
	_over(a, 27.5)


const ROAD := -0.15         # the avenue, below the pavement that the station stands on


## The station: a redcap wheels a truck of cases out to the cab, puts them in its boot and takes the truck back in. His round is worked out
## once, as legs of [when it ends, x, z, which way he faces (or null, the way he is going)], and the rest is timed by it.
func _set_mercer_station(a: Dictionary) -> void:
	a.hands = [_part(a, "ClockMinute"), _part(a, "ClockHour")]
	a.doors = [_part(a, "Door4"), _part(a, "Door5")]
	a.wide = 0.0
	a.cab = game._put("yellow_cab", Vector3(9.9, ROAD, 10.2), 0.0, a.node)
	var kit: Node3D = game._put("redcap", Vector3.ZERO, 0.0, a.node)
	a.man = kit.find_child("Redcap", true, false)
	a.truck = kit.find_child("CaseTruck", true, false)
	a.lid = kit.find_child("CabLid", true, false)
	a.cases = [0, 1, 2].map(func(k): return kit.find_child("Case%d" % k, true, false))
	var boot := kit.find_child("CabBoot", true, false)
	for n in [a.lid, boot]:
		n.reparent(a.cab, false)
	a.lid.position = Vector3(-1.5, 1.235, 0)
	boot.position = Vector3(-2.56, 1.16, 0)
	boot.rotation.z = 0.055
	var legs := [[0.0, 7.75, 7.2, -PI / 2.0]]
	var go := func(secs: float, x: float, z: float, face = null): legs.append([legs[-1][0] + secs, x, z, face]); return legs[-1][0]
	go.call(1.5, 6.1, 5.3)
	go.call(2.9, 6.0, -0.6)
	a.out = go.call(0.6, 6.0, -0.6, -PI / 2.0)
	a.stop = go.call(4.2, 6.0, 6.7)
	go.call(0.6, 6.85, 7.4)
	go.call(1.5, 6.72, 10.2)
	a.open = legs[-1][0] + 0.1
	go.call(0.8, 6.72, 10.2, 0.0)
	a.picks = []
	for k in 3:
		var z: float = 8.25 + [0.62, 0.1, -0.48][k]
		go.call(0.3 + (10.2 - z) / 2.0, 6.85, z)
		a.picks.append([legs[-1][0] + 0.25])
		go.call(0.75, 6.85, z, PI)
		go.call(0.3 + (10.2 - z) / 2.0, 6.72, 10.2)
		a.picks[k].append(legs[-1][0] + 0.25)
		go.call(0.95, 6.72, 10.2, 0.0)
	a.shut = legs[-1][0] + 0.15
	go.call(0.8, 6.72, 10.2, 0.0)
	go.call(1.5, 6.85, 7.4)
	go.call(0.6, 6.0, 6.7)
	a.back = legs[-1][0]
	a.gone = go.call(4.0, 6.0, -0.6)
	go.call(0.4, 6.0, -0.6, -PI / 2.0)
	go.call(2.9, 6.1, 5.3)
	go.call(1.5, 7.75, 7.2)
	a.done = go.call(0.4, 7.75, 7.2, -PI / 2.0)
	a.legs = legs


func _click_mercer_station(a: Dictionary) -> void:
	var at := Vector3(6, 1, 5)
	_after(a, 1.1, func(): _sound(a, "door", -5.0, 0.95, at))
	for k in 3:
		_after(a, a.out + 0.5 + k * 1.1, func(): _sound(a, "barrow", -5.0, 1.15, at))
		_after(a, a.back + 0.2 + k * 1.1, func(): _sound(a, "barrow", -8.0, 1.3, at))
		_after(a, a.picks[k][0], func(): _sound(a, "creak", -14.0, 1.7, at))
		_after(a, a.picks[k][1] + 0.5, func(): _sound(a, "crate", -5.0, 0.9 + k * 0.08, Vector3(8, 1, 10)))
	_after(a, a.open, func(): _sound(a, "creak", -7.0, 1.35, Vector3(8, 1, 10)))
	_after(a, a.shut + 0.32, func(): _sound(a, "door", 0.0, 1.3, Vector3(8, 1, 10)))
	_after(a, a.done - 1.4, func(): _sound(a, "door", -5.0, 0.9, at))


## How high the ground is before the station: the floor of the hall, the ramp, the pavement and the road.
func _forecourt(z: float) -> float:
	return lerpf(0.32, 0.01, clampf((z - 4.6) / 1.4, 0.0, 1.0)) if z < 9.1 else ROAD


func _run_mercer_station(a: Dictionary, delta: float) -> void:
	var hour: float = game.life.hour if game.life.ticking else (20.0 if game.evening_on else 10.25)
	a.hands[0].rotation.z = -fmod(hour, 1.0) * TAU
	a.hands[1].rotation.z = -fmod(hour, 12.0) / 12.0 * TAU
	var t: float = maxf(a.t, 0.0)
	var here := Vector2(a.legs[0][1], a.legs[0][2])
	var face: float = a.legs[0][3]
	for k in range(1, a.legs.size()):
		var was: Array = a.legs[k - 1]
		var leg: Array = a.legs[k]
		if t <= was[0]:
			break
		var to := Vector2(leg[1], leg[2])
		var along: Vector2 = to - Vector2(was[1], was[2])
		here = Vector2(was[1], was[2]) + along * clampf((t - was[0]) / (leg[0] - was[0]), 0.0, 1.0)
		face = lerp_angle(face, atan2(-along.y, along.x) if leg[3] == null else leg[3], clampf((t - was[0]) / 0.3, 0.0, 1.0))
	a.man.position = Vector3(here.x, _forecourt(here.y), here.y)
	a.man.rotation.y = face
	var z: float = 8.25 if t > a.stop and t < a.back else here.y + 1.55 if t > a.out and t < a.gone else 0.95
	var fore := _forecourt(z + 0.72)
	var aft := _forecourt(z - 0.72)
	a.truck.transform = Transform3D(Basis(Vector3.UP, -PI / 2.0) * Basis(Vector3.BACK, atan2(fore - aft, 1.44)), Vector3(6.0, (fore + aft) / 2.0, z))
	var inside := 0
	for k in 3:
		var c: Node3D = a.cases[k]
		var on: Transform3D = a.truck.transform * Transform3D(Basis(), Vector3([0.62, 0.1, -0.48][k], 0.56, 0))
		var held := Transform3D(Basis(Vector3.UP, face), a.man.position + Vector3(cos(face) * 0.42, 0.62, -sin(face) * 0.42))
		var into := Transform3D(Basis(), Vector3(7.95, 0.4, 10.2 + (k - 1) * 0.4))
		var up := smoothstep(0.0, 0.45, t - a.picks[k][0])
		var away := smoothstep(0.0, 0.6, t - a.picks[k][1])
		c.visible = away < 1.0 or t > a.gone
		if away >= 1.0 or up <= 0.0:
			c.transform = on
		elif away > 0.0:
			c.transform = held.interpolate_with(into, away)
			c.position.y += 0.75 * sin(away * PI)
		else:
			c.transform = on.interpolate_with(held, up)
			c.position.y += 0.12 * sin(up * PI)
		inside += 1 if away >= 1.0 and t < a.gone else 0
	a.cab.position.y = move_toward(a.cab.position.y, ROAD - 0.012 * inside, delta * 0.05)
	a.lid.rotation.z = 0.055 - 1.15 * smoothstep(0.0, 0.6, t - a.open) * (1.0 - smoothstep(0.0, 0.35, t - a.shut))
	var want: bool = a.t >= 0.0 and (z > 1.4 or absf(here.y - 4.1) < 1.7 and absf(here.x - 6.0) < 0.5)
	a.wide = move_toward(a.wide, 1.0 if want else 0.0, delta * 2.2)
	a.doors[0].rotation.y = 1.4 * smoothstep(0.0, 1.0, a.wide)
	a.doors[1].rotation.y = -1.4 * smoothstep(0.0, 1.0, a.wide)
	_over(a, a.done)
