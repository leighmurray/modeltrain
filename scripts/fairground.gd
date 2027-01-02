extends "res://scripts/stories.gd"
## All the fun of the fair. The rides take turns to run by themselves; click one and it goes at once. The stalls do their turn when
## they are clicked. `tools/fair.py` makes the models, and `fair.gd` the table they stand on.

const CHUTE := [10.2, 0.35, 2.25]          # the helter-skelter's: its top, its bottom and its turns, as in tools/fair.py
# the switchback's rails go through these, as in tools/fair.py
const SWITCHBACK := [[8, -10, 1.2], [2, -10, 1.2], [-4, -10, 1.2], [-11, -10, 1.4], [-15.5, -6, 2.5], [-15.5, 1, 5.5], [-14, 7.5, 8], [-9, 10.5, 9.2], [-2, 10.5, 6], [4, 10.5, 3.2], [9, 10.5, 5.6], [14, 8.5, 5.4],
	[16, 3, 3.4], [15, -3, 3.9], [10.5, -5.5, 4.6], [4, -5.5, 3.6], [-2, -5.5, 2.0], [-7, -4.5, 3.4], [-9.5, 0, 4.0], [-7, 4.6, 3.2], [-1, 5.5, 2.0], [5, 5.0, 2.9], [10, 3.2, 2.2], [12, -1, 1.1], [12.4, -5.5, 0.9], [11.5, -9, 1.1]]


## Several of one thing, all drawn at once, to be put where they are wanted every time.
func _many(parent: Node3D, model: String, n: int) -> MultiMesh:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = game._mesh_of(model)
	mm.instance_count = n
	var node := MultiMeshInstance3D.new()
	node.multimesh = mm
	parent.add_child(node)
	return mm


## A ride gets up to speed, runs, slows down, and waits while people change over.
func _ride(a: Dictionary, delta: float, top: float, up: float, runs: float, waits: float) -> void:
	if not a.has("pace"):
		a.pace = 0.0
		a.turn = randf() * TAU
		a.goes = -randf() * waits
	a.goes -= delta
	if a.t >= 0.0 and a.t < delta * 1.5 or a.goes < -waits:
		a.goes = runs
	a.pace = move_toward(a.pace, top if a.goes > 0.0 else 0.0, delta * top / up)
	a.turn += a.pace * delta


# --- rides -----------------------------------------------------------------------

func _set_gallopers(a: Dictionary) -> void:
	a.spin = _part(a, "Spin")
	a.horses = [_many(a.spin, "galloper0", 10), _many(a.spin, "galloper1", 10), _many(a.spin, "galloper2", 10)]


func _click_gallopers(a: Dictionary) -> void:
	_sound(a, "fair_organ", 1.0, 1.06, Vector3(0, 2, 0))
	_after(a, 14.9 / 1.06, func(): _sound(a, "fair_organ", 1.0, 1.06, Vector3(0, 2, 0)))


func _run_gallopers(a: Dictionary, delta: float) -> void:
	_ride(a, delta, 0.78, 5.0, 27.0, 16.0)
	a.spin.rotation.y = -a.turn
	for k in 30:
		var row := k / 3
		var side := k % 3
		var at := TAU * row / 10.0
		var r: float = 4.2 + 1.12 * side
		var up: float = 0.3 + 0.3 * sin(a.turn * 4.0 + row * 2.4 + side * 2.1)
		a.horses[(row + side) % 3].set_instance_transform(row, Transform3D(Basis(Vector3.UP, -at - PI / 2.0), Vector3(cos(at) * r, up, sin(at) * r)))
	_over(a, 29.0)


func _set_big_wheel(a: Dictionary) -> void:
	a.wheel = _part(a, "Wheel")
	a.cars = [_many(a.node, "wheel_car0", 4), _many(a.node, "wheel_car1", 4), _many(a.node, "wheel_car2", 4)]


func _click_big_wheel(a: Dictionary) -> void:
	_sound(a, "old_engine", -5.0, 0.9, Vector3(3.3, 1, 0))
	_after(a, 9.0, func(): _sound(a, "old_engine", -5.0, 0.88, Vector3(3.3, 1, 0)))
	for k in 5:
		_after(a, 1.5 + 3.3 * k, func(): _sound(a, "creak", -12.0, 0.6, Vector3(0, 7.9, 0)))


func _run_big_wheel(a: Dictionary, delta: float) -> void:
	_ride(a, delta, 0.42, 4.0, 30.0, 12.0)
	a.wheel.rotation.z = -a.turn
	for k in 12:
		var at: float = TAU * k / 12.0 - a.turn
		var sway: float = 0.05 * sin(a.time * 2.1 + k) + 0.25 * a.pace * cos(at) * 0.4
		a.cars[k % 3].set_instance_transform(k / 3, Transform3D(Basis(Vector3.BACK, sway), Vector3(cos(at) * 6.3, 7.9 + sin(at) * 6.3, 0)))
	_over(a, 22.0)


func _set_chair_o_planes(a: Dictionary) -> void:
	a.spin = _part(a, "Spin")
	a.chairs = [_many(a.spin, "chair0", 6), _many(a.spin, "chair1", 6), _many(a.spin, "chair2", 6)]


func _click_chair_o_planes(a: Dictionary) -> void:
	_sound(a, "whirl", 0.0, 1.0, Vector3(0, 4, 0))
	_after(a, 9.0, func(): _sound(a, "whirl", 0.0, 1.05, Vector3(0, 4, 0)))


## The faster it goes, the farther out they fly.
func _run_chair_o_planes(a: Dictionary, delta: float) -> void:
	_ride(a, delta, 1.35, 6.0, 20.0, 15.0)
	a.spin.rotation.y = -a.turn
	var out: float = 0.86 * (a.pace / 1.35) ** 2
	for k in 18:
		var at := TAU * k / 18.0
		var swing: float = out + 0.03 * sin(a.time * 2.3 + k * 1.9) * (0.4 + out)
		a.chairs[k % 3].set_instance_transform(k / 3, Transform3D(Basis(Vector3.UP, -at - PI / 2.0) * Basis(Vector3.RIGHT, swing), Vector3(cos(at) * 3.8, -0.6, sin(at) * 3.8)))
	_over(a, 20.0)


func _set_swing_boats(a: Dictionary) -> void:
	a.boats = [_part(a, "Boat0"), _part(a, "Boat1"), _part(a, "Boat2")]
	a.high = [0.3, 0.1, 0.22]


func _click_swing_boats(a: Dictionary) -> void:
	for k in 11:
		_after(a, 0.3 + k * 1.15, func(): _sound(a, "creak", -9.0, 0.8 + 0.08 * (k % 2), Vector3(0, 4.7, 0)))


func _run_swing_boats(a: Dictionary, delta: float) -> void:
	for k in 3:
		var top: float = 0.95 - 0.1 * k if a.t >= 0.0 and a.t < 10.0 else 0.30 + 0.26 * sin(a.time * 0.13 + k * 2.0)
		a.high[k] = move_toward(a.high[k], top, delta * 0.16)
		a.boats[k].rotation.x = a.high[k] * sin(a.time * TAU / 2.3 + k * 1.3)
	_over(a, 14.0)


static func chute(w: float) -> Vector3:
	var at: float = -PI / 2.0 + TAU * CHUTE[2] * (1.0 - w)
	var y: float = lerpf(CHUTE[0], CHUTE[1], w)
	var r: float = 2.15 - 0.065 * y + 0.5
	return Vector3(r * cos(at), y, -r * sin(at))


func _set_helter_skelter(a: Dictionary) -> void:
	a.riders = []
	for k in 3:
		a.riders.append([game._put("slider", Vector3.ZERO, 0.0, a.node), -2.0 - 6.0 * k])


func _click_helter_skelter(a: Dictionary) -> void:
	for k in 3:
		a.riders[k][1] = -0.9 * k
		_after(a, 0.9 * k, func(): _sound(a, "slide", 0.0, randf_range(0.94, 1.06), Vector3(0, 5, 2)))
		_after(a, 0.9 * k + 5.0, func(): _sound(a, "ball", -3.0, 0.7, Vector3(0, 0, 3)))


func _run_helter_skelter(a: Dictionary, delta: float) -> void:
	for k in 3:
		var row: Array = a.riders[k]
		row[1] += delta
		var t: float = row[1]
		if t > 6.2:
			row[1] = randf_range(-14.0, -5.0)
		row[0].visible = t > 0.0 and t < 6.2
		if not row[0].visible:
			continue
		var w := minf(t / 5.0, 1.0)
		w = 0.55 * w + 0.45 * w * w            # faster and faster
		var here := chute(w)
		var go := chute(minf(w + 0.01, 1.0)) - chute(minf(w + 0.01, 1.0) - 0.01)
		if t > 5.0:                              # and out on to the mat at the bottom
			here += Vector3(go.x, 0, go.z).normalized() * 0.8 * smoothstep(5.0, 5.5, t) + Vector3.DOWN * 0.3 * smoothstep(5.0, 5.4, t)
			go.y = 0.0
		row[0].position = here
		row[0].rotation = Vector3(0, atan2(-go.z, go.x), atan2(go.y, Vector2(go.x, go.z).length()))
	_over(a, 8.2)


func _set_dodgems(a: Dictionary) -> void:
	a.cars = []
	for k in 9:
		a.cars.append({"at": Vector2(-6.0 + 1.5 * k, -3.0 + 3.0 * (k % 3)), "way": randf() * TAU, "speed": 0.0, "turn": 0.0, "think": 0.0, "hit": 0.0})
	a.draw = [_many(a.node, "dodgem0", 3), _many(a.node, "dodgem1", 3), _many(a.node, "dodgem2", 3)]
	a.spark = OmniLight3D.new()
	a.spark.light_color = Color(0.7, 0.85, 1.0)
	a.spark.omni_range = 5.0
	a.spark.light_energy = 0.0
	a.node.add_child(a.spark)


func _click_dodgems(a: Dictionary) -> void:
	_sound(a, "dodgem_hum", -2.0, 1.0, Vector3(0, 1, 0))
	_after(a, 7.6, func(): _sound(a, "dodgem_hum", -2.0, 1.03, Vector3(0, 1, 0)))


func _run_dodgems(a: Dictionary, delta: float) -> void:
	_ride(a, delta, 1.0, 1.5, 24.0, 11.0)
	a.spark.light_energy = move_toward(a.spark.light_energy, 0.0, delta * 30.0)
	for c in a.cars:
		c.think -= delta
		if c.think < 0.0:
			c.think = randf_range(0.5, 1.8)
			c.turn = randf_range(-1.7, 1.7)
		c.hit = maxf(0.0, c.hit - delta)
		c.way += c.turn * delta * a.pace
		c.speed = move_toward(c.speed, 3.6 * a.pace, delta * 5.0)
		c.at += Vector2.from_angle(c.way) * c.speed * delta
		if absf(c.at.x) > 7.5 or absf(c.at.y) > 4.35:
			c.at = c.at.clamp(Vector2(-7.5, -4.35), Vector2(7.5, 4.35))
			c.way = lerp_angle(c.way, (-c.at).angle(), 0.35)
			_bump(a, c)
	for i in 9:
		for j in i:
			var c: Dictionary = a.cars[i]
			var o: Dictionary = a.cars[j]
			var off: Vector2 = c.at - o.at
			var far: float = off.length()
			if far < 1.75 and far > 0.01:
				c.at += off / far * (1.75 - far) * 0.5
				o.at -= off / far * (1.75 - far) * 0.5
				if a.pace > 0.2:
					_bump(a, c)
					o.speed *= -0.3
	for i in 9:
		var c: Dictionary = a.cars[i]
		c.at = c.at.clamp(Vector2(-7.5, -4.35), Vector2(7.5, 4.35))      # a push does not put anyone through the side
		a.draw[i % 3].set_instance_transform(i / 3, Transform3D(Basis(Vector3.UP, -c.way), Vector3(c.at.x, 0.3, c.at.y)))
	_over(a, 15.5)


func _bump(a: Dictionary, c: Dictionary) -> void:
	if c.hit > 0.0 or a.pace < 0.3:
		return
	c.hit = 0.8
	c.speed *= -0.45
	if a.t >= 0.0:
		_sound(a, "ball", 0.0, randf_range(0.55, 0.8), Vector3(c.at.x, 0.5, c.at.y))
		a.spark.position = Vector3(c.at.x, 3.3, c.at.y)
		a.spark.light_energy = 4.0


# --- stalls and sideshows ----------------------------------------------------------

func _set_coconut_shy(a: Dictionary) -> void:
	a.man = _part(a, "Thrower")
	a.man.rotation.y = PI / 2.0
	a.wood = _part(a, "Wood")
	a.hand = a.wood.position
	a.nuts = []
	for k in 5:
		var n := _part(a, "Nut%d" % k)
		a.nuts.append([n, n.position])
	a.aim = [2, 4, 1, 0]


func _click_coconut_shy(a: Dictionary) -> void:
	a.aim = range(5)
	a.aim.shuffle()
	for k in 4:
		_after(a, 1.0 + 1.9 * k, func(): _sound(a, "plank_0", -3.0, 1.9 if k != 1 else 0.9, Vector3(0, 1, -0.8)))
		if k != 1:
			_after(a, 1.5 + 1.9 * k, func(): _sound(a, "ball", -2.0, 1.1, Vector3(0, 0, -1)))


## Four throws. The second one misses, as it always does.
func _run_coconut_shy(a: Dictionary, _delta: float) -> void:
	var k := int(a.t / 1.9) if a.t >= 0.0 else -1
	var u: float = fposmod(a.t, 1.9) if k >= 0 and k < 4 else -1.0
	a.man.rotation.z = (0.16 * smoothstep(0.1, 0.55, u) - 0.42 * smoothstep(0.55, 0.75, u) + 0.26 * smoothstep(1.0, 1.5, u)) if u >= 0.0 else 0.0
	a.wood.visible = u >= 0.0 and u < 1.0 or a.t < 0.0
	a.wood.position = a.hand
	if u >= 0.6:
		var to: Vector3 = a.nuts[a.aim[k]][1] + (Vector3(0.42, 0.25, -0.6) if k == 1 else Vector3.ZERO)
		var v := clampf((u - 0.6) / 0.4, 0.0, 1.0)
		a.wood.position = a.hand.lerp(to, v) + Vector3.UP * 0.5 * 4.0 * v * (1.0 - v)
	for j in 5:
		var n: Array = a.nuts[j]
		var when: int = a.aim.find(j)
		n[0].position = n[1]
		n[0].rotation = Vector3.ZERO
		if a.t >= 0.0 and when >= 0 and when < 4 and when != 1 and a.t < 9.0:
			var s: float = a.t - 1.9 * when - 1.0
			if s > 0.0:
				var y: float = maxf(n[1].y + 1.2 * s - 9.0 * s * s, 0.15)
				n[0].position = Vector3(n[1].x + 0.3 * minf(s, 0.6), y, n[1].z - 0.9 * minf(s, 0.6))
				n[0].rotation.x = -7.0 * minf(s, 0.6)
	_over(a, 9.4)


func _set_hoopla(a: Dictionary) -> void:
	a.hoops = [_part(a, "Hoop0"), _part(a, "Hoop1"), _part(a, "Hoop2")]
	a.player = _part(a, "Player")
	a.player.rotation.y = PI / 2.0
	a.keeper = _part(a, "Keeper")


func _click_hoopla(a: Dictionary) -> void:
	for k in 3:
		_after(a, 0.95 + 1.5 * k, func(): _sound(a, "hoop", 0.0, randf_range(0.95, 1.08), Vector3(0, 1, 1)))


func _run_hoopla(a: Dictionary, _delta: float) -> void:
	a.keeper.rotation.y = -PI / 2.0 + 0.8 * sin(a.time * 0.5)
	a.player.rotation.z = -0.13 * sin(fposmod(a.t, 1.5) / 1.5 * PI) if a.t >= 0.0 and a.t < 4.5 else 0.0
	for k in 3:
		var from := Vector3(0.2, 1.25, 2.75)
		var to: Vector3 = [Vector3(-0.5, 1.0, 1.15), Vector3(0.75, 0.72, 1.0), Vector3(0.1, 1.0, 1.35)][k]
		var s: float = a.t - 1.5 * k - 0.35
		var v := clampf(s / 0.6, 0.0, 1.0) if a.t >= 0.0 else 0.0
		a.hoops[k].visible = a.t >= 0.0 and s > 0.0
		a.hoops[k].position = from.lerp(to, v) + Vector3.UP * 0.7 * 4.0 * v * (1.0 - v)
		a.hoops[k].rotation.x = 0.5 * sin(s * 14.0) * clampf(1.4 - s, 0.0, 1.0)
	_over(a, 6.5)


func _set_shooting_gallery(a: Dictionary) -> void:
	a.man = _part(a, "Shot")
	a.man.rotation.y = PI / 2.0
	a.ducks = []
	for k in 10:
		var d := _part(a, "Duck%d" % k)
		a.ducks.append([d, d.position, -1.0])


func _click_shooting_gallery(a: Dictionary) -> void:
	for k in 5:
		_after(a, 0.6 + 1.2 * k, func():
			_sound(a, "air_rifle", 0.0, randf_range(0.96, 1.04), Vector3(0, 1.4, 1.5))
			var best := 0
			for j in 10:                         # the nearest one that is still up
				if a.ducks[j][2] < 0.0 and absf(a.ducks[j][0].position.x) < absf(a.ducks[best][0].position.x) + (9.0 if a.ducks[best][2] >= 0.0 else 0.0):
					best = j
			a.ducks[best][2] = 0.0)


func _run_shooting_gallery(a: Dictionary, delta: float) -> void:
	a.man.rotation.z = 0.05 if a.t >= 0.6 and fposmod(a.t - 0.6, 1.2) < 0.12 and a.t < 5.6 else 0.0
	for k in 10:
		var d: Array = a.ducks[k]
		var way := -1.0 if k < 5 else 1.0
		d[0].position.x = fposmod(d[1].x + way * a.time * 0.45 + 3.0, 6.0) - 3.0
		d[0].position.y = d[1].y + 0.04 * sin(a.time * 3.0 + k)
		if d[2] >= 0.0:
			d[2] += delta
			if d[2] > 4.5:
				d[2] = -1.0
		d[0].rotation.x = -1.5 * smoothstep(0.0, 0.15, d[2]) * (1.0 - smoothstep(4.0, 4.5, d[2]))
	_over(a, 11.0)


func _set_striker(a: Dictionary) -> void:
	a.man = _part(a, "Man")
	a.mallet = _part(a, "Mallet")
	a.puck = _part(a, "Puck")
	a.bell = _part(a, "Bell")
	a.man.rotation.y = PI / 2.0


const HITS := [0.52, 0.8, 1.0]                # three tries, and the last one rings the bell

func _click_striker(a: Dictionary) -> void:
	for k in 3:
		_after(a, 1.1 + 2.6 * k, func(): _sound(a, "ball", 3.0, 0.6, Vector3(0, 0, 1.2)))
	_after(a, 1.1 + 5.2 + 0.42, func(): _sound(a, "school_bell", 2.0, 1.35, Vector3(0, 8, 0)))


func _run_striker(a: Dictionary, _delta: float) -> void:
	var k := int(a.t / 2.6) if a.t >= 0.0 else 9
	var u: float = fposmod(a.t, 2.6) if k < 3 else 0.0
	var up: float = smoothstep(0.1, 0.85, u) * (1.0 - smoothstep(0.92, 1.1, u)) if k < 3 else 0.0
	a.mallet.basis = Basis(Vector3.UP, PI / 2.0) * Basis(Vector3.BACK, lerpf(-0.78, 2.2, up))
	a.man.rotation.z = 0.12 * up - 0.06
	var s: float = u - 1.1
	var high := 0.0
	if k < 3 and s > 0.0:
		var top: float = HITS[k]
		high = top * (1.0 - (1.0 - minf(s / 0.42, 1.0)) ** 2) if s < 0.42 else maxf(0.0, top * (1.0 - ((s - 0.42) / 0.7) ** 2))
	a.puck.position.y = lerpf(0.75, 7.05, high)
	a.bell.rotation.z = 0.25 * sin(a.t * 40.0) * clampf(1.0 - (a.t - 6.72) / 1.2, 0.0, 1.0) if a.t > 6.72 else 0.0
	_over(a, 9.0)


func _set_punch_and_judy(a: Dictionary) -> void:
	a.punch = _part(a, "Punch")
	a.judy = _part(a, "Judy")
	a.home = a.punch.position.y


func _click_punch_and_judy(a: Dictionary) -> void:
	for k in 4:
		_after(a, 0.3 + 2.3 * k, func(): _sound(a, "swazzle", 0.0, [1.0, 1.1, 0.94, 1.16][k], Vector3(0, 2.3, 0.6)))
	for at in [3.0, 3.4, 3.8, 7.4, 7.7, 8.0, 8.3]:
		_after(a, at, func(): _sound(a, "plank_0", -6.0, 1.7, Vector3(0, 2.3, 0.6)))


func _run_punch_and_judy(a: Dictionary, _delta: float) -> void:
	var on: bool = a.t >= 0.0
	var fast := 7.0 if on else 1.6
	var hits: bool = on and (a.t > 2.9 and a.t < 4.1 or a.t > 7.3 and a.t < 8.6)
	a.punch.position.y = a.home - 0.05 + 0.06 * sin(a.time * fast)
	a.punch.rotation.z = -0.5 * absf(sin(a.t * 8.5)) if hits else 0.14 * sin(a.time * fast * 0.5)
	a.judy.position.y = a.home - 0.05 + 0.06 * sin(a.time * fast * 0.9 + 2.0) - (0.28 * absf(sin(a.t * 8.5)) if hits else 0.0)
	a.judy.rotation.z = 0.12 * sin(a.time * fast * 0.55 + 1.0)
	_over(a, 9.8)


func _set_fair_organ(a: Dictionary) -> void:
	a.arms = [_part(a, "ArmL"), _part(a, "ArmR")]
	a.sticks = [_part(a, "StickL"), _part(a, "StickR")]
	a.man = _part(a, "Leader")
	a.man.rotation.y = -PI / 2.0


func _click_fair_organ(a: Dictionary) -> void:
	_sound(a, "fair_organ", 5.0, 1.0, Vector3(0, 3, 1))
	_after(a, 14.88, func(): _sound(a, "fair_organ", 5.0, 1.0, Vector3(0, 3, 1)))


## The bandmaster beats three in a bar, a bar to every 0.93 seconds, as the music in tools/clatter.py has it.
func _run_fair_organ(a: Dictionary, _delta: float) -> void:
	var on: bool = a.t >= 0.0 and a.t < 29.7
	var beat: float = fposmod(a.t / 0.31, 3.0) if on else 0.0
	var lift: float = absf(sin(beat * PI)) if on else 0.0
	a.arms[0].rotation.x = -0.25 * lift
	a.arms[1].rotation.x = -0.75 * lift
	a.arms[1].rotation.y = 0.5 * (1.0 if int(beat) == 1 else -0.4) * lift
	a.man.rotation.y = -PI / 2.0 + (0.25 * sin(a.t * 0.9) if on else 0.0)
	a.sticks[0].rotation.y = 0.7 * absf(sin(beat * PI)) if on and beat < 1.0 else 0.0
	a.sticks[1].rotation.y = -0.7 * absf(sin(beat * PI)) if on and beat >= 1.0 else 0.0
	_over(a, 30.0)


func _set_showmans_engine(a: Dictionary) -> void:
	a.fly = _part(a, "Flywheel")
	a.turn = 0.0
	a.pace = 0.0
	a.beam = OmniLight3D.new()
	a.beam.light_color = Color(1.0, 0.8, 0.5)
	a.beam.omni_range = 11.0
	a.beam.position = Vector3(0, 3.7, 2.2)
	a.beam.light_energy = 0.0
	a.node.add_child(a.beam)


func _click_showmans_engine(a: Dictionary) -> void:
	_sound(a, "dynamo", 2.0, 1.0, Vector3(0, 2.5, 0))


## It stands all evening with a belt to the dynamo. The regulator is opened, and every lamp on it burns brighter.
func _run_showmans_engine(a: Dictionary, delta: float) -> void:
	var hard: bool = a.t >= 0.0 and a.t < 9.0
	a.pace = move_toward(a.pace, 16.0 if hard else 6.0, delta * 5.0)
	a.turn += a.pace * delta
	a.fly.rotation.z = -a.turn
	a.beam.light_energy = move_toward(a.beam.light_energy, (3.5 + 0.4 * sin(a.time * 30.0)) if hard else 1.0, delta * 3.0)
	if fposmod(a.turn, TAU * (1.0 if hard else 2.0)) < a.pace * delta:
		game.plume.puff(a.node.to_global(Vector3(1.55, 5.2, 0)), Vector3(randf_range(-0.2, 0.2), 2.6, randf_range(-0.2, 0.2)), 2.6, 0.13, 0.9, 0.35 if hard else 0.1, 0.55 if hard else 0.25, 0.7)
	_over(a, 11.0)


# --- the gardens ------------------------------------------------------------------

func _set_coaster(a: Dictionary) -> void:
	var way := PackedVector3Array()
	var n := SWITCHBACK.size()
	for i in n + 1:
		var p := []
		for k in [-1, 0, 1, 2]:
			var q: Array = SWITCHBACK[posmod(i + k, n)]
			p.append(Vector3(q[0], q[2], -q[1]))
		for s in (14 if i < n else 1):
			var t := s / 14.0
			way.append(0.5 * (2.0 * p[1] + (p[2] - p[0]) * t + (2.0 * p[0] - 5.0 * p[1] + 4.0 * p[2] - p[3]) * t * t + (3.0 * p[1] - p[0] - 3.0 * p[2] + p[3]) * t * t * t))
	a.way = way
	a.far = PackedFloat32Array([0.0])
	a.top = 0
	for i in range(1, way.size()):
		a.far.append(a.far[-1] + way[i].distance_to(way[i - 1]))
		if way[i].y > way[a.top].y:
			a.top = i
	a.cars = _many(a.node, "coaster_car", 4)
	a.home = a.far[14]                        # the front of the train stands here, by the platform
	a.out = a.home
	a.pace = 0.0
	a.rest = randf_range(4.0, 16.0)


## A place on the switchback, and which way the rails go there.
func rail(a: Dictionary, x: float) -> Transform3D:
	x = fposmod(x, a.far[-1])
	var i := clampi(a.far.bsearch(x), 1, a.way.size() - 1)
	var on: Vector3 = (a.way[i] - a.way[i - 1]).normalized()
	var at: Vector3 = a.way[i - 1].lerp(a.way[i], (x - a.far[i - 1]) / maxf(a.far[i] - a.far[i - 1], 0.001))
	var side := on.cross(Vector3.UP).normalized()
	return Transform3D(Basis(on, side.cross(on), side), at + Vector3.UP * 0.07)


func _click_coaster(a: Dictionary) -> void:
	if a.rest > 0.0:
		a.rest = 0.3
		_sound(a, "coaster", 2.0, 1.0, Vector3(-4, 4, 0))
	else:                                     # already on its way: they wave and shriek
		_sound(a, "shrieks", 2.0, 1.0, rail(a, a.out - 3.0).origin)


## The brakeman lets it go; the chain takes it up; and after that it is all downhill, more or less.
func _run_coaster(a: Dictionary, delta: float) -> void:
	if a.rest > 0.0:
		a.rest -= delta
		a.pace = 0.0
	else:
		var gone: float = fposmod(a.out - a.home, a.far[-1])
		var mid: float = a.out - 3.0
		var high: float = rail(a, mid).origin.y
		if a.far[a.top] + 2.5 > a.out and gone < a.far[a.top]:
			a.pace = move_toward(a.pace, 3.4, delta * 2.0)
		else:
			a.pace = clampf(sqrt(maxf(0.0, 2.0 * 9.0 * (a.way[a.top].y - high))) * 0.72, 3.4, 9.5)
		var left: float = a.far[-1] - gone
		if left < 9.0 and gone > 20.0:                 # the brake
			a.pace = minf(a.pace, 0.5 + left * 0.75)
		a.out += a.pace * delta
		if gone > 20.0 and left < a.pace * delta + 0.05:
			a.out = a.home
			a.rest = randf_range(9.0, 18.0)
	for k in 4:
		a.cars.set_instance_transform(k, rail(a, a.out - 1.95 * k))
	_over(a, 33.0)


func _set_peacock_theatre(a: Dictionary) -> void:
	a.tails = [_part(a, "TailL"), _part(a, "TailR")]
	a.cast = [_part(a, "Pierrot"), _part(a, "Harlequin"), _part(a, "Columbine")]
	a.homes = a.cast.map(func(c): return c.position)


func _click_peacock_theatre(a: Dictionary) -> void:
	_sound(a, "theatre", 3.0, 1.0, Vector3(0, 2, 0))
	_after(a, 24.0, func(): _sound(a, "applause", 0.0, 1.0, Vector3(0, 1, 5)))


## The tail folds down either side, the three of them dance, and bow, and up it comes again.
func _run_peacock_theatre(a: Dictionary, _delta: float) -> void:
	var open: float = smoothstep(0.5, 3.2, a.t) * (1.0 - smoothstep(26.5, 29.0, a.t)) if a.t >= 0.0 else 0.0
	a.tails[0].rotation.z = open * PI * 0.53
	a.tails[1].rotation.z = -open * PI * 0.53
	for k in 3:
		a.cast[k].visible = open > 0.02
	if open <= 0.02:
		_over(a, 30.0)
		return
	var t: float = a.t
	var dance: float = smoothstep(3.0, 4.0, t) * (1.0 - smoothstep(22.5, 23.5, t))
	var bow: float = 0.75 * smoothstep(23.8, 24.4, t) * (1.0 - smoothstep(25.4, 26.0, t))
	var beat := t * TAU / 0.96
	for k in 3:
		var c: Node3D = a.cast[k]
		var go := Vector3.ZERO
		var face := -PI / 2.0                      # to the audience
		if k == 0:                                 # Pierrot mopes about after her, and trips
			go = Vector3(0.9 * sin(t * 0.55), 0.03 * absf(sin(beat / 2.0)), 0.25 * sin(t * 0.8))
			face += 0.9 * cos(t * 0.55)
		elif k == 1:                               # Harlequin leaps
			go = Vector3(-0.8 * sin(t * 0.7), 0.42 * maxf(0.0, sin(beat / 2.0)) ** 2, 0.3 * cos(t * 0.5))
			face += fposmod(t, 7.7) / 1.0 * TAU if fposmod(t, 7.7) < 1.0 else 0.4 * sin(t)
		else:                                      # and Columbine turns on her toes
			go = Vector3(1.1 * sin(t * 0.4), 0.05, 0.5 * sin(t * 0.8))
			face += t * (3.2 if fposmod(t, 6.0) < 3.5 else 0.5)
		c.position = a.homes[k] + go * dance
		c.rotation = Vector3(0.0, lerp_angle(-PI / 2.0, face, dance), -bow)
	_over(a, 30.0)


func _set_garden_palace(a: Dictionary) -> void:
	a.man = _part(a, "Trumpeter")
	a.man.rotation.y = -PI / 2.0
	a.home = a.man.position
	a.glow = []
	for x in [-9.0, 0.0, 9.0]:
		var l := OmniLight3D.new()
		l.light_color = Color(1.0, 0.82, 0.5)
		l.omni_range = 9.0
		l.light_energy = 0.0
		l.visible = false
		l.position = Vector3(x, 3.4, 4.6)
		a.node.add_child(l)
		a.glow.append(l)


func _click_garden_palace(a: Dictionary) -> void:
	_after(a, 1.6, func(): _sound(a, "fanfare", 3.0, 1.0, Vector3(0, 4.5, 3)))


## Somebody comes out on the balcony and blows a fanfare, and the lamps run along the front.
func _run_garden_palace(a: Dictionary, _delta: float) -> void:
	var t: float = a.t
	var out: float = smoothstep(0.0, 1.2, t) * (1.0 - smoothstep(5.8, 7.0, t)) if t >= 0.0 else 0.0
	a.man.visible = out > 0.01
	a.man.position = a.home + Vector3(0, 0, -1.0 * (1.0 - out))
	a.man.rotation.z = 0.16 * smoothstep(1.3, 1.6, t) * (1.0 - smoothstep(5.0, 5.4, t))
	for k in 3:
		var e: float = 2.6 * maxf(0.0, sin(t * 3.0 - k * 1.1)) * out
		a.glow[k].visible = e > 0.01
		a.glow[k].light_energy = e
	_over(a, 7.5)


func _set_garden_fountain(a: Dictionary) -> void:
	a.low = _part(a, "JetsLow")
	a.high = _part(a, "JetsHigh")


func _click_garden_fountain(a: Dictionary) -> void:
	_sound(a, "fountain", 2.0, 1.0, Vector3(0, 1.5, 0))


## It plays quietly all day. Click, and it dances.
func _run_garden_fountain(a: Dictionary, _delta: float) -> void:
	var on: float = smoothstep(0.0, 0.6, a.t) * (1.0 - smoothstep(9.0, 10.5, a.t)) if a.t >= 0.0 else 0.0
	var low: float = 0.55 + 0.05 * sin(a.time * 5.0) + on * (0.45 + 0.55 * sin(a.t * 2.6))
	var high: float = 0.6 + 0.05 * sin(a.time * 6.1) + on * (0.5 + 0.6 * sin(a.t * 2.6 + PI * 0.8))
	a.low.scale = Vector3(1.0, maxf(low, 0.08), 1.0)
	a.high.scale = Vector3(1.0 + 0.25 * on, maxf(high, 0.08), 1.0 + 0.25 * on)
	a.low.rotation.y = a.time * 0.15 + on * 0.5 * sin(a.t * 1.3)
	_over(a, 11.0)


func _set_pagoda(a: Dictionary) -> void:
	a.gong = _part(a, "Gong")
	a.man = _part(a, "Ringer")
	a.man.rotation.y = PI / 2.0


func _click_pagoda(a: Dictionary) -> void:
	for k in 3:
		_after(a, 0.8 + 2.6 * k, func(): _sound(a, "gong", 2.0, 1.0 - 0.015 * k, Vector3(3.5, 1.5, 4)))


func _run_pagoda(a: Dictionary, _delta: float) -> void:
	var u: float = fposmod(a.t, 2.6) if a.t >= 0.0 and a.t < 7.8 else 0.0
	a.man.rotation.z = 0.12 * smoothstep(0.2, 0.55, u) - 0.34 * smoothstep(0.65, 0.8, u) + 0.22 * smoothstep(1.0, 1.6, u)
	var since: float = a.t - 0.8 - 2.6 * clampf(floorf((a.t - 0.8) / 2.6), 0.0, 2.0)
	a.gong.rotation.x = 0.3 * sin(since * 5.0) * exp(-since * 0.8) if a.t > 0.8 else 0.0
	_over(a, 11.0)


func _set_dragon_boat(a: Dictionary) -> void:
	a.at = Vector2(a.item.x, a.item.z)
	a.way = -a.item.turn
	a.bend = 0.0
	a.fast = 0.0


func _click_dragon_boat(a: Dictionary) -> void:
	_sound(a, "oars", 0.0, 1.0, Vector3(0, 0.5, 0))


## Round and about the lake, keeping off the banks and away from the other boats.
func _run_dragon_boat(a: Dictionary, delta: float) -> void:
	var wet := _water(a) - 0.35
	a.fast = move_toward(a.fast, 1.9 if a.t >= 0.0 else 0.75, delta)
	var clear := func(way: float) -> bool:
		for far in [2.6, 4.2]:
			var p: Vector2 = a.at + Vector2.from_angle(way) * far
			if not game.land.on_board(p, 1.0) or game.land.at(p.x, p.y) > wet:
				return false
		for o in acts.values():
			if o.kind == "dragon_boat" and o.node != a.node and o.has("at") and o.at.distance_to(a.at + Vector2.from_angle(way) * 3.0) < 3.8:
				return false
		return true
	var turn := 0.25 * sin(a.time * 0.21 + a.item.id)
	if not clear.call(a.way):
		turn = 0.0
		for off in [0.5, -0.5, 1.0, -1.0, 1.7, -1.7, 2.5, -2.5]:
			if clear.call(a.way + off):
				turn = signf(off) * 0.9
				break
		if turn == 0.0:
			a.fast = 0.0
			turn = 0.5
	a.bend = move_toward(a.bend, turn, delta * 1.5)
	a.way += a.bend * delta
	var on: Vector2 = a.at + Vector2.from_angle(a.way) * a.fast * delta
	if game.land.at(on.x, on.y) <= wet:
		a.at = on
	a.node.position = Vector3(a.at.x, _water(a) + 0.03 * sin(a.time * 1.1 + a.item.id), a.at.y)
	a.node.rotation = Vector3(0.03 * sin(a.time * 0.9) - a.bend * 0.05, -a.way, 0.02 * sin(a.time * 0.7))
	_over(a, 9.0)
