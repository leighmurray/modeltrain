extends Node3D
## Everyone who travels. They cross the platform to a door, it is opened, they climb in, walk down
## the gangway to their own seat, and sit at the window until they get where they are going.
## `riders` on each coach says how many are going where; this is where they are.

const DOORS := [-7.7, -3.85, 3.85, 7.7]     # the doors that open; the end ones are for the guard
const WAYS := [1, 2]                        # and these are for passengers
const FLOOR := 1.80
const PLATFORM := 1.75
const SEAT_UP := 2.36
const PACE := 3.4

var game
var folk: Array = []          # { v, dest, seat, look, node, state, path, step, side, door }
var doors := {}               # coach -> name -> { node, side, open, held }


func setup(g) -> void:
	game = g


func reset() -> void:
	for p in folk:
		if is_instance_valid(p.node):
			p.node.queue_free()
	folk.clear()
	doors.clear()


## Where seat `n` is, and which way it faces along the coach. There is one at every window.
static func seat(n: int) -> Array:
	var bay := n >> 1
	var x := [-6.51, -5.04, -2.66, -1.19, 1.19, 2.66, 5.04, 6.51][bay] as float
	var way := 1.0 if (bay + n) % 2 == 0 else -1.0
	return [Vector3(x - 0.40 * way, SEAT_UP, 1.0 if n % 2 == 0 else -1.0), way]


func _free_seat(v) -> int:
	var taken := folk.filter(func(p): return p.v == v).map(func(p): return p.seat)
	var left := range(v.spec.seats).filter(func(n): return not n in taken)
	return left.pick_random() if not left.is_empty() else -1


static func _side(v, at: Vector3) -> float:
	return 1.0 if v.body.to_local(at).z > 0.0 else -1.0


## Get on: from a place on the platform to a seat.
func board(v, dest: int, from: Vector3, look: int) -> void:
	var n := _free_seat(v)
	if n < 0:
		return
	var side := _side(v, from)
	var here: Vector3 = v.body.to_local(from)
	var spot: Array = seat(n)
	var d: int = WAYS[0] if absf(DOORS[WAYS[0]] - here.x) < absf(DOORS[WAYS[1]] - here.x) else WAYS[1]
	var x: float = DOORS[d]
	var node: Node3D = game._put("figure%d" % look, from, 0.0, self)
	folk.append({"v": v, "dest": dest, "seat": n, "look": look, "node": node, "state": "coming", "side": side, "door": d, "step": 0, "wait": 0.0, "aboard": false,
		"path": [from, v.body.to_global(Vector3(x, 0, side * 2.25)), Vector3(x, FLOOR, side * 1.1), Vector3(x, FLOOR, 0), Vector3(spot[0].x + 0.4 * spot[1], FLOOR, 0), Vector3(spot[0].x + 0.4 * spot[1], FLOOR, signf(spot[0].z) * 0.75)]})
	folk[-1].path[1].y = from.y
	folk[-1].stand = from.y             # the height of this platform


## Get off: from a seat, out of the nearest door, and away to `to`.
func alight(v, dest: int, to: Vector3) -> void:
	for p in folk:
		if p.v != v or p.dest != dest or p.state != "seated":
			continue
		var spot: Array = seat(p.seat)
		p.side = _side(v, to)
		p.door = WAYS[0] if spot[0].x < 0.0 else WAYS[1]
		var x: float = DOORS[p.door]
		_stand(p)
		p.state = "going"
		p.step = 0
		var out: Vector3 = v.body.to_global(Vector3(x, 0, p.side * 2.25))
		out.y = to.y
		p.stand = to.y
		p.path = [Vector3(spot[0].x + 0.4 * spot[1], FLOOR, signf(spot[0].z) * 0.6), Vector3(spot[0].x + 0.4 * spot[1], FLOOR, 0), Vector3(x, FLOOR, 0), Vector3(x, FLOOR, p.side * 1.1), out, to]
		p.node.position = p.path[0]
		return


func _swap(p: Dictionary, model: String, parent: Node3D) -> void:
	var was: Vector3 = p.node.global_position if p.node else Vector3.ZERO
	if p.node:
		p.node.queue_free()
	p.node = game._put(model, Vector3.ZERO, 0.0, parent)
	if parent == self:
		p.node.position = was
	else:
		for m in p.node.find_children("*", "MeshInstance3D", true, false):
			m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


func _stand(p: Dictionary) -> void:
	_swap(p, "figure%d" % p.look, p.v.body)


func _sit(p: Dictionary) -> void:
	_swap(p, "sitting%d" % p.look, p.v.body)
	var spot: Array = seat(p.seat)
	p.node.position = spot[0]
	p.node.rotation.y = 0.0 if spot[1] > 0.0 else PI
	p.state = "seated"
	p.aboard = true


## Is anyone still on the platform on their way to this train, or getting down from it?
func crossing(t) -> bool:
	return folk.any(func(p): return p.v in t.cars and (p.state == "coming" and not p.aboard or p.state == "going" and p.aboard))


## Keep a door open for someone.
func hold(v, d: int, side: float) -> float:
	if not doors.has(v):
		doors[v] = {}
	var key := "Door%d%s" % [d, "R" if side > 0.0 else "L"]
	if not doors[v].has(key):
		doors[v][key] = {"node": v.body.find_child(key + "*", true, false), "side": side, "open": 0.0, "held": 0.0}
	doors[v][key].held = 0.35
	return doors[v][key].open


func run(delta: float) -> void:
	_agree()
	for p in folk:
		if p.state != "seated":
			_walk(p, delta)
	folk = folk.filter(func(p): return p.state != "gone")
	for v in doors.keys():
		if not v in game.railway.vehicles:
			doors.erase(v)
			continue
		for key in doors[v]:
			var d: Dictionary = doors[v][key]
			d.held -= delta
			# once open it stays open until the last of those making for it is through
			if d.open > 0.0 and folk.any(func(p): return p.v == v and "Door%d%s" % [p.door, "R" if p.side > 0.0 else "L"] == key and (p.state == "coming" and not p.aboard or p.state == "going" and p.aboard)):
				d.held = 0.9
			var was: float = d.open
			d.open = move_toward(d.open, 1.0 if d.held > 0.0 else 0.0, delta * (2.6 if d.held > 0.0 else 3.2))
			if d.node and d.open != was:
				d.node.rotation.y = -d.side * 1.62 * smoothstep(0.0, 1.0, d.open)
				if d.open == 0.0:
					game.sounds.door(d.node.global_position, game.near(d.node.global_position))


func _walk(p: Dictionary, delta: float) -> void:
	var coming: bool = p.state == "coming"
	var cut := 2 if coming else 4            # the step of the path that goes through the doorway
	# The train has left while they were still outside: those coming are bundled in.
	if p.v.speed != 0.0 and coming and not p.aboard:
		_stand(p)
		p.aboard = true
		p.step = 2
		p.node.position = p.path[2]
	# Away before they could get down: back to their seat, to try again next time round.
	if p.v.speed != 0.0 and not coming and p.aboard:
		_sit(p)
		p.v.riders[p.dest] = p.v.riders.get(p.dest, 0) + 1
		game.jobs.carried -= 1
		return
	if p.v.wrecked and p.aboard:
		_sit(p)
		return
	var to: int = p.step + 1
	if to >= p.path.size():
		if coming:
			_sit(p)
		else:
			p.node.queue_free()
			p.state = "gone"
		return
	if to == cut:
		if hold(p.v, p.door, p.side) < 0.75:
			p.node.position.y = p.stand if coming else FLOOR
			return
		if coming and not p.aboard:
			_stand(p)
			p.aboard = true
			p.path[1] = p.v.body.to_local(p.path[1])
			p.node.position = p.path[1]
		elif not coming and p.aboard:
			_swap(p, "figure%d" % p.look, self)
			p.aboard = false
			p.path[3] = p.v.body.to_global(p.path[3])
			p.node.position = p.path[3]
	elif to == cut + 1 and coming and p.node.position.distance_to(p.path[p.step]) < 0.5:
		hold(p.v, p.door, p.side)
	var goal: Vector3 = p.path[to]
	var go: Vector3 = goal - p.node.position
	go.y = 0.0
	var stride := (PACE if not p.aboard else 2.4) * delta
	if go.length() <= stride:
		p.node.position = goal
		p.step = to
		return
	var on: Vector3 = go.normalized() * stride
	p.wait += delta
	p.node.position += on
	p.node.position.y = move_toward(p.node.position.y, goal.y + absf(sin(p.wait * 9.0)) * 0.05, delta * 1.2)
	p.node.rotation.y = lerp_angle(p.node.rotation.y, atan2(-go.z, go.x), 1.0 - exp(-delta * 12.0))


## Make the people match the numbers, after loading or when a coach is taken away.
func _agree() -> void:
	for p in folk:
		if p.state != "gone" and (not p.v in game.railway.vehicles or not is_instance_valid(p.node)):
			if is_instance_valid(p.node):
				p.node.queue_free()
			p.state = "gone"
	folk = folk.filter(func(p): return p.state != "gone")
	for v in game.railway.vehicles:
		if not v.spec.has("seats"):
			continue
		var have := {}
		for p in folk:
			if p.v == v and p.state != "going":
				have[p.dest] = have.get(p.dest, 0) + 1
				if have[p.dest] > v.riders.get(p.dest, 0):
					p.node.queue_free()
					p.state = "gone"
		for d in v.riders:
			for i in v.riders[d] - have.get(d, 0):
				var n := _free_seat(v)
				if n < 0:
					break
				var p := {"v": v, "dest": d, "seat": n, "look": 1 + (n * 7 + v.id) % 3, "node": null, "state": "seated", "side": 1.0, "door": 1, "step": 0, "wait": 0.0, "aboard": true, "path": []}
				folk.append(p)
				_sit(p)
	folk = folk.filter(func(p): return p.state != "gone")
