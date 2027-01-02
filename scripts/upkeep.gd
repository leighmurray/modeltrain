extends Node3D
## Looking after the line. Trains wear the track, some places sooner than others; a gang turns out to mend
## it, and a ballast train mends whatever it passes over. A snowplough clears what has fallen on the rails.
## When there has been a crash, the breakdown crane goes to it and lifts everything back.

const CELL := 6.0             # track is looked after in lengths of about this many centimetres
const TIRED := 0.35           # worn enough for a ballast train to stop for
const WORN := 1.0             # worn enough for the gang to come out
const STAY := 46.0            # how long they are at it
const SLOW := 5.0             # the pace past them
const COVERS := 260.0         # seconds of falling snow that hide a swept line again
const REACH := 46.0           # of the crane
const SITES := 2

var game
var wear := {}                # place -> how worn the track is there
var sites: Array = []         # where the gang is: { "at", "side", "way", "node", "men", "things", "time", "level" }
var look := 5.0
var swept := {}               # place on the land -> when it was last cleared
var order: Array = []         # the same places, oldest first
var snow_age := 0.0           # seconds for which snow has been falling
var map: Image
var texture: ImageTexture
var map_due := 0.0
var stale := false
var dropped := 0.0
var jacks := 0.0
var cranes := {}              # crane -> { "top", "jib", "rope", "turn", "rise", "wait", "job" }


func setup(g) -> void:
	game = g
	RenderingServer.global_shader_parameter_set("swept_at", Vector4.ZERO)


func reset() -> void:
	for s in sites:
		s.node.queue_free()
	sites.clear()
	wear.clear()
	swept.clear()
	order.clear()
	map = null
	texture = null
	RenderingServer.global_shader_parameter_set("swept_at", Vector4.ZERO)
	cranes.clear()


func to_dict() -> Dictionary:
	return {"wear": wear.duplicate()}


func from_dict(d: Dictionary) -> void:
	reset()
	wear = d.get("wear", {}).duplicate()


func run(delta: float) -> void:
	_wear(delta)
	look -= delta
	if look < 0.0:
		look = 3.0
		_look_round()
	for s in sites.duplicate():
		_work(s, delta)
	_plough(delta)
	_ballast(delta)
	_cranes(delta)


static func _key(p: Vector3) -> Vector3i:
	return Vector3i(floori(p.x / CELL), roundi(p.y / 5.0), floori(p.z / CELL))


# --- wear -----------------------------------------------------------------

## Some lengths were always poorly laid: from 0.2 to 3 times the usual wear, and mostly little.
static func _poor(k: Vector3i) -> float:
	var h := fposmod(sin(k.x * 12.9898 + k.z * 78.233 + k.y * 37.7) * 43758.5453, 1.0)
	return 0.2 + 2.8 * h * h * h * h


func _wear(delta: float) -> void:
	for t in game.railway.trains:
		if t.held or absf(t.speed) < 0.5:
			continue
		for i in t.cars.size():
			var k := _key(t.place(t.origins[i]))
			wear[k] = minf(1.2, wear.get(k, 0.0) + absf(t.speed) * delta * t.cars[i].spec.mass * 0.000022 * _poor(k))


func worn(p: Vector3) -> float:
	return wear.get(_key(p), 0.0)


## The most worn length of track there is, as [edge, distance along it], or [] if none is worse than `least`.
func worst(least := TIRED) -> Array:
	var bad: Array = wear.keys().filter(func(k): return wear[k] > least)
	bad.sort_custom(func(a, b): return wear[a] > wear[b])
	for k in bad:
		var hit: Array = game.plan.nearest(Vector2((k.x + 0.5) * CELL, (k.z + 0.5) * CELL), CELL, 1 << 30, -1, k.y * 5.0, 3.5)
		if not hit.is_empty():
			return [hit[1], hit[2]]
	return []


## How much of the line, 0 to 1, still lies under snow.
func unswept() -> float:
	var n := 0
	var white := 0
	for e in game.plan.alive():
		var d := 15.0
		while d < game.plan.edges[e].len - 15.0:
			if game.plan.way(e, d) != 2 and not game.first_tunnel(game.plan.at(e, d)):
				var p: Vector2 = game.plan.at(e, d)
				n += 1
				white += 0 if is_swept(Vector3(p.x, 0, p.y)) else 1
			d += 30.0
	return float(white) / maxf(n, 1)


## Made good again, for a little way either side.
func mend(p: Vector3) -> void:
	var k := _key(p)
	for x in [-1, 0, 1]:
		for z in [-1, 0, 1]:
			wear.erase(k + Vector3i(x, 0, z))


# --- the gang -------------------------------------------------------------

func _look_round() -> void:
	if sites.size() >= mini(SITES, game.land.boards.size()) or game.railway.is_wrecked():
		return
	var worst := Vector3i.ZERO
	var most := WORN
	for k in wear:
		if wear[k] >= most and not sites.any(func(s): return _key(s.at) == k):
			most = wear[k]
			worst = k
	if most == WORN and not wear.get(worst, 0.0) >= WORN:
		return
	var mid := Vector2((worst.x + 0.5) * CELL, (worst.z + 0.5) * CELL)
	var spot := {}
	for shift in [Vector2.ZERO, Vector2(6, 0), Vector2(-6, 0), Vector2(0, 6), Vector2(0, -6)]:
		if spot.is_empty():
			spot = _place(mid + shift, worst.y * 5.0)
	if spot.is_empty():
		wear[worst] = 0.3               # nowhere to stand; left for the ballast train
		return
	_turn_out(spot)


## Somewhere beside the track where men can work, or {}.
func _place(p: Vector2, level: float) -> Dictionary:
	var hit: Array = game.plan.nearest(p, CELL, 1 << 30, -1, level, 3.0)
	if hit.is_empty() or game.plan.way(hit[1], hit[2]) != 0 or game.hidden(hit[3]):
		return {}
	var l: float = game.plan.edges[hit[1]].len
	if hit[2] < 9.0 or hit[2] > l - 9.0 or game.plan.edges[hit[1]].has("bridge"):
		return {}
	var h: Vector2 = game.plan.heading(hit[1], hit[2])
	var up: float = game.plan.up(hit[1], hit[2])
	for side in [1.0, -1.0]:
		var out: Vector2 = h.orthogonal() * side
		var good := true
		for along in [-5.0, -2.5, 0.0, 2.5, 5.0]:
			for off in [3.0, 5.4]:
				var q: Vector2 = hit[3] + h * along + out * off
				if not game.land.on_board(q, 2.0) or not game.plan.nearest(q, 2.5).is_empty() or game.scenery.under(q, 0.4) >= 0 or absf(game.land.at(q.x, q.y) - up) > 1.1:
					good = false
				elif game.land.at(q.x, q.y) < game.land.water(game.land.table_at(q)) + 0.2 or not Roads.nearest(game, q, 2.6).is_empty():
					good = false
		if good:
			return {"at": Vector3(hit[3].x, up, hit[3].y), "way": h, "out": out}
	return {}


const Roads = preload("res://scripts/roads.gd")


## They are set down one by one, as everything is on this table.
func _turn_out(spot: Dictionary) -> void:
	var node := Node3D.new()
	add_child(node)
	var s := {"at": spot.at, "way": spot.way, "out": spot.out, "node": node, "men": [], "things": [], "time": 0.0, "back": 0.0}
	var face := Basis(Vector3.UP, -spot.way.angle())
	for row in [["hand_trolley", -4.2, 5.4, 0.1], ["sleeper_stack", 2.6, 5.5, 0.0], ["slow_board", 8.0, 3.5, PI / 2.0]]:
		var n: Node3D = game._put(row[0], Vector3.ZERO, 0.0, node)
		var q: Vector3 = _spot(s, row[1], row[2])
		n.transform = Transform3D(face * Basis(Vector3.UP, row[3]), q)
		if row[0] == "slow_board":
			for way in [0.0, PI]:
				var l: Label3D = game._sign(n, "SLOW", Vector3(0.05, 2.05, 0.105), 0.0072, Color("17171a"))
				if way > 0.0:
					l.position = Vector3(-0.05, 2.05, -0.03)
					l.rotation.y = PI
		s.things.append([n, q])
	for k in 3:
		var n := Node3D.new()
		node.add_child(n)
		game._put("figure0" if k == 0 else "railwayman", Vector3.ZERO, 0.0, n)
		var arm: Node3D = null
		if k > 0:
			arm = game._put("arm", Vector3(0, 1.42, 0.2), 0.0, n)
			game._put("shovel", Vector3(0, -0.56, 0), 0.0, arm)
		var along: float = [-1.6, 0.4, 2.0][k]
		s.men.append({"node": n, "arm": arm, "along": along, "beat": k * 1.7})
		s.things.append([n, _spot(s, along, 3.9)])
	sites.append(s)


func _spot(s: Dictionary, along: float, off: float) -> Vector3:
	var q: Vector2 = Vector2(s.at.x, s.at.z) + s.way * along + s.out * off
	return Vector3(q.x, game.land.at(q.x, q.y), q.y)


## The nearest any moving train is to the gang.
func _train_near(s: Dictionary) -> float:
	var near := INF
	for t in game.railway.trains:
		if t.held:
			continue
		for d in [0.0, t.length * 0.33, t.length * 0.67, t.length]:
			near = minf(near, t.place(d).distance_to(s.at))
	return near


func _work(s: Dictionary, delta: float) -> void:
	s.time += delta
	var busy: bool = s.time > 3.0 and s.time < STAY - 3.0
	var near := _train_near(s)
	s.back = move_toward(s.back, 1.0 if near < 34.0 or not busy else 0.0, delta * 1.6)
	if near < 34.0 and busy:
		s.time -= delta * 0.9          # they cannot get on with it while that is about
	for i in s.things.size():
		var row: Array = s.things[i]
		var on := smoothstep(0.0, 0.8, s.time - i * 0.32) * smoothstep(0.0, 0.8, STAY - s.time - (s.things.size() - i) * 0.2)
		row[0].visible = on > 0.01
		row[0].position = row[1] + Vector3.UP * (1.0 - on) * 26.0
	for m in s.men:
		if not busy:
			continue
		var n: Node3D = m.node
		var q := _spot(s, m.along, lerpf(2.75, 4.1, s.back))
		n.position = q
		var to_track := atan2(s.out.y, -s.out.x)
		var toil: float = (1.0 - s.back) * (1.0 if m.arm else 0.0)
		var beat: float = s.time * 3.4 + m.beat
		n.rotation = Vector3(0, to_track + 0.25 * sin(s.time * 0.5 + m.beat), -0.30 * toil * (0.6 + 0.4 * sin(beat)))
		if m.arm:
			m.arm.rotation.z = lerpf(0.12, 0.75 + 0.55 * sin(beat), toil)
		if toil > 0.9 and sin(beat) > 0.0 and sin(beat - 3.4 * delta) <= 0.0:
			game.sounds._play("spade_%d" % (randi() % 3), game.near(q) - 19.0, randf_range(0.85, 1.05), q)
	if s.time > STAY:
		mend(s.at)
		s.node.queue_free()
		sites.erase(s)


## How fast a crew should take the next bit of line: past the gang, and with ballast to lay.
func pace(t, front: bool) -> float:
	var best := INF
	for s in sites:
		if s.time < 1.0:
			continue
		for d in [0.0, t.length * 0.25, t.length * 0.5, t.length * 0.75, t.length]:
			if t.place(d).distance_to(s.at) < 17.0:
				best = SLOW
	if t.cars.any(func(c): return c.kind == "ballast_hopper"):
		for i in t.cars.size():
			if t.cars[i].kind == "ballast_hopper" and worn(t.place(t.origins[i] + (-5.0 if front else 5.0))) > TIRED:
				best = minf(best, 4.5)
	return best


# --- ballast --------------------------------------------------------------

func _ballast(delta: float) -> void:
	for v in game.railway.vehicles:
		if v.kind != "ballast_hopper" or v.train == null or v.wrecked or v.lift < 1.0 or absf(v.train.speed) < 0.3:
			continue
		var i: int = v.train.cars.find(v)
		var p: Vector3 = v.train.place(v.train.origins[i])
		if worn(p) < TIRED:
			continue
		dropped += delta
		for k in 2:
			game.plume.puff(v.body.to_global(Vector3(randf_range(-0.8, 0.8), 0.7, randf_range(-1.0, 1.0))), Vector3(randf_range(-0.5, 0.5), 0.25, randf_range(-0.5, 0.5)), 1.3, 0.3, 0.8, 0.5, 0.45, 0.05)
		if dropped > 0.25:
			dropped = 0.0
			game.sounds._play("coal", game.near(p) - 12.0, randf_range(0.9, 1.15), p)
			mend(p)


# --- snow -----------------------------------------------------------------

func _plough(delta: float) -> void:
	var w = game.weather
	if w.season == 3 and w.fall > 0.05:
		snow_age += delta * w.fall
	if w.snow < 0.05:
		if not order.is_empty():
			swept.clear()
			order.clear()
			map = null
			RenderingServer.global_shader_parameter_set("swept_at", Vector4.ZERO)
		return
	while not order.is_empty() and snow_age - order[0][1] > COVERS:
		var old: Array = order.pop_front()
		if swept.get(old[0], -1.0) == old[1]:
			swept.erase(old[0])
			_mark(old[0], 0.0, 0.0)
	for v in game.railway.vehicles:
		if v.kind != "snowplough" or v.train == null or v.wrecked or v.lift < 1.0:
			continue
		var t = v.train
		if t.speed * v.face < 0.4 or v != (t.cars[0] if v.face > 0 else t.cars[-1]):
			continue                       # it has to be in front, blade first
		var tip: Vector3 = v.body.to_global(Vector3(4.4, 0, 0))
		var up: float = tip.y - game.plan.rail_top
		var c: Rect2i = game.land._cells(Vector2(tip.x, tip.z), 3.0)
		var fresh := 0
		for j in range(c.position.y, c.end.y):
			for i in range(c.position.x, c.end.x):
				var far := Vector2(game.land.X0 + i * game.land.STEP, game.land.Z0 + j * game.land.STEP).distance_to(Vector2(tip.x, tip.z))
				if far < 2.9:
					var k := Vector2i(i, j)
					if not swept.has(k):
						fresh += 1
					if not swept.has(k) or snow_age - swept[k] > 8.0:
						swept[k] = snow_age
						order.append([k, snow_age])
					_mark(k, 1.0 - smoothstep(2.2, 2.9, far) * 0.6, up)
		if fresh > 0:
			for s in [-1.0, 1.0]:
				for n in 2:
					game.plume.puff(v.body.to_global(Vector3(randf_range(0.5, 3.4), randf_range(1.2, 3.0), s * randf_range(0.9, 1.8))), v.body.global_basis * Vector3(randf_range(0.0, 2.5), randf_range(2.0, 4.0), s * randf_range(3.5, 7.0)) * (0.5 + 0.06 * absf(t.speed)), 1.1, 0.42, 1.1, 0.0, 0.85, 0.0)
	map_due -= delta
	if stale and map_due <= 0.0 and map:
		map_due = 0.25
		stale = false
		if texture and Vector2i(texture.get_size()) == map.get_size():
			texture.update(map)
		else:
			texture = ImageTexture.create_from_image(map)
			RenderingServer.global_shader_parameter_set("swept_map", texture)
		var land = game.land
		RenderingServer.global_shader_parameter_set("swept_at", Vector4(land.X0 - land.STEP / 2.0, land.Z0 - land.STEP / 2.0, land.W * land.STEP, land.D * land.STEP))


func _mark(k: Vector2i, much: float, up: float) -> void:
	if map == null or map.get_size() != Vector2i(game.land.W, game.land.D):
		map = Image.create(game.land.W, game.land.D, false, Image.FORMAT_RGBA8)
		map.fill(Color(0, 0, 0, 1))
		for o in swept:
			if o != k and o.x < game.land.W and o.y < game.land.D:
				map.set_pixel(o.x, o.y, Color(1, clampf((up + 12.0) / 40.0, 0.0, 1.0), 0))
	if k.x < game.land.W and k.y < game.land.D:
		map.set_pixel(k.x, k.y, Color(maxf(much, map.get_pixel(k.x, k.y).r if much > 0.0 else 0.0), clampf((up + 12.0) / 40.0, 0.0, 1.0), 0))
	stale = true


## Is the line clear of snow here?
func is_swept(p: Vector3) -> bool:
	return swept.has(Vector2i(roundi((p.x - game.land.X0) / game.land.STEP), roundi((p.z - game.land.Z0) / game.land.STEP)))


## How well the rails hold an engine: as the weather leaves them, but better where the plough has been.
func grip(e) -> float:
	return 1.0 - 0.08 * game.weather.wet - (0.02 if is_swept(e.body.global_position) else 0.12) * game.weather.snow


# --- the breakdown crane --------------------------------------------------

## What the crane has to see to: everything off the rails, and any wagons of the same train that were left on them with no engine.
## Those may have rolled away down the line, and stand between it and the rest.
func _wrecked() -> Array:
	var astray := {}
	for w in game.railway.wrecks:
		for row in w:
			if row[0].train != null and row[0].train.engines().is_empty():
				astray[row[0]] = true
	return game.railway.vehicles.filter(func(v): return v.wrecked or astray.has(v))


static func crane_of(t):
	for v in t.cars:
		if v.kind == "steam_crane":
			return v
	return null


## Where the crew of the breakdown train should make for: the track nearest to a wreck, or [].
func call_out(t) -> Array:
	if not game.railway.is_wrecked() or crane_of(t) == null:
		return []
	var near := []
	var all := _wrecked()
	var astray := all.filter(func(v): return not v.wrecked)      # those first: the rest may lie beyond them
	for v in astray if not astray.is_empty() else all:
		var p: Vector3 = v.body.global_position
		var hit: Array = game.plan.nearest(Vector2(p.x, p.z), 150.0)
		if not hit.is_empty() and (near.is_empty() or hit[0] < near[0]):
			near = hit
	return near


## How far from the track it has ended up: a long way, sometimes, and then the crane has a long rope.
func _off_line(o) -> float:
	var p: Vector3 = o.body.global_position
	var hit: Array = game.plan.nearest(Vector2(p.x, p.z), 150.0)
	return hit[0] if not hit.is_empty() else 0.0


## Is it standing at its work?
func lifting(t) -> bool:
	var c = crane_of(t)
	return c != null and cranes.has(c) and not cranes[c].job.is_empty()


func _cranes(delta: float) -> void:
	# with the breakdown train itself off the rails, and no other to come for it, the gang see to it with jacks
	var all: Array = game.railway.vehicles.filter(func(v): return v.kind == "steam_crane")
	jacks = jacks + delta if not all.is_empty() and all.all(func(v): return v.wrecked) else 0.0
	if jacks > 14.0:
		jacks = 0.0
		game.railway.rerail(3.4)
		game.say("The gang are putting the breakdown train back with jacks")
	for v in cranes.keys():
		if not v in game.railway.vehicles:
			cranes.erase(v)
	for v in game.railway.vehicles:
		if v.kind != "steam_crane":
			continue
		if not cranes.has(v):
			var made := {"top": v.body.find_child("CraneTop*", true, false), "jib": v.body.find_child("CraneJib*", true, false), "turn": 0.0, "rise": 0.12, "wait": 0.0, "job": []}
			made.rope = game.stories._rope(self, 0.05)
			made.hook = game.stories._rope(self, 0.3)
			v.body.tree_exiting.connect(made.rope.queue_free)
			v.body.tree_exiting.connect(made.hook.queue_free)
			cranes[v] = made
		_crane(v, cranes[v], delta)


func _crane(v, c: Dictionary, delta: float) -> void:
	var t = v.train
	if v.wrecked or t == null:
		c.job = []
		c.rope.visible = false
		c.hook.visible = false
		return
	c.job = c.job.filter(func(o): return is_instance_valid(o.body) and o.lift < 1.0)
	c.still = clampf(c.get("still", 0.0) + (delta if absf(t.speed) < 1.5 else -3.0 * delta), 0.0, 20.0)
	# it sets to when it has come to a stand within reach of something on its side
	if c.job.is_empty() and game.railway.is_wrecked() and absf(t.speed) < (0.05 if c.still < 8.0 else 1.5) and not t.held:
		var here: Vector3 = v.body.global_position
		var near: Array = _wrecked().filter(func(o): return o.body.global_position.distance_to(here) < maxf(REACH, _off_line(o) + 20.0) + (110.0 if c.still > 8.0 else 0.0))      # held up in a queue, it works over the others
		c.wait = c.wait + delta if not near.is_empty() else 0.0
		if c.wait > 2.5 and near.all(func(o): return o.body.linear_velocity.length() < 0.5) or c.wait > 9.0:     # one may never lie quite still
			c.wait = 0.0
			c.job = game.railway.rerail(3.4)
			if c.job.is_empty():
				c.wait = -12.0
			else:
				game.say("The breakdown crane is putting things right")
	var aim := Vector3.INF
	var rise := 0.12
	if not c.job.is_empty():
		var o = c.job[0]
		aim = o.body.global_position
		rise = clampf(acos(clampf((Vector2(aim.x, aim.z).distance_to(Vector2(v.body.global_position.x, v.body.global_position.z)) - 1.0) / 10.4, 0.2, 0.97)), 0.25, 1.15)
	else:                                   # the jib lies along the wagon that runs under it
		var i: int = t.cars.find(v)
		for k in [i - 1, i + 1]:
			if k >= 0 and k < t.cars.size() and t.cars[k].kind == "jib_runner":
				aim = t.cars[k].body.global_position
	var turn := 0.0
	if aim != Vector3.INF:
		var q: Vector3 = v.body.to_local(aim)
		turn = atan2(-q.z, q.x)
	c.turn = lerp_angle(c.turn, turn, 1.0 - exp(-delta * (1.6 if not c.job.is_empty() or absf(angle_difference(c.turn, turn)) > 0.3 else 12.0)))
	c.rise = move_toward(c.rise, rise, delta * 0.35)
	c.top.rotation.y = c.turn
	c.jib.rotation.z = c.rise
	var tip: Vector3 = c.jib.to_global(Vector3(10.4, 0.1, 0))
	var long := 1.1
	if not c.job.is_empty():
		long = maxf(1.1, tip.y - aim.y - 3.6)
	c.rope.visible = true
	c.hook.visible = true
	c.rope.global_position = tip + Vector3.DOWN * long / 2.0
	c.rope.scale.y = long
	c.hook.global_position = tip + Vector3.DOWN * (long + 0.2)
	c.hook.scale.y = 0.45
