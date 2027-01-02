extends Node3D
## Filling up the diesels. A man takes the hose off its hook by the pump, carries it across, puts it in the filler and holds it
## there while the pump runs, then hangs it up again. `water.gd` says which engines need it, and the crews ask there.

const FILL := 16.0            # seconds to fill from empty
const WALK := 1.7             # centimetres a second
const ARM := 7.0              # how far from the line it may stand
const HOOK := Vector3(1.7, 1.38, -0.4)      # where the hose hangs, and where it comes out of the pump
const PUMP := Vector3(1.55, 0.8, -0.4)
const CAN := Vector3(-2.55, 0.68, -0.35)
const LINKS := 46

var game
var taps: Array = []          # { "item", "edge", "along", "at" }, as for water
var acts := {}                # item -> what is being done there


func setup(g) -> void:
	game = g


func reset() -> void:
	for id in acts.keys():
		_drop(id)
	taps.clear()


func find() -> void:
	taps.clear()
	for i in game.scenery.of("fuel_point"):
		var p := Vector2(i.x, i.z)
		for e in game.plan.alive():
			if game.plan.edges[e].has("bridge"):
				continue
			var best := ARM
			var at := -1.0
			var x := 2.0
			while x <= game.plan.edges[e].len - 2.0:
				var q: Vector2 = game.plan.at(e, x)
				var d := q.distance_to(p)
				if d < best and game.scenery.local(i, q).y > 0.0:        # only in front of it
					best = d
					at = x
				x += 0.5 if d < ARM + 2.0 else maxf(0.5, (d - ARM) * 0.9)
			if at < 0.0 or absf(game.plan.up(e, at) - game.scenery.ground(i)) > 1.5:
				continue
			var s: Vector2 = game.plan.at(e, at)
			taps.append({"item": i.id, "edge": e, "along": at, "at": Vector3(s.x, game.plan.up(e, at), s.y)})


## Is the hose still across to this engine?
func busy(e) -> bool:
	return acts.values().any(func(a): return a.engine == e and a.out > 0.0)


## Bring the hose to an engine that is standing by the pump.
func fill(e) -> void:
	if e.water > 0.985 or e.regulator > 0.02 or e.crew and e.water > 0.9:
		return
	var p: Vector3 = e.body.global_position
	for tap in taps:
		if Vector2(p.x - tap.at.x, p.z - tap.at.z).length() > 3.4 or absf(p.y - game.plan.rail_top - tap.at.y) > 2.0:
			continue
		if acts.has(tap.item):
			if acts[tap.item].engine != null or acts[tap.item].out > 0.1:
				return
			_drop(tap.item)
		_begin(tap.item, e)
		return


## Nobody to fill up: he fills a can instead.
func click(id: int) -> void:
	if not acts.has(id):
		_begin(id, null)


func _begin(id: int, e) -> void:
	var i: Dictionary = game.scenery.items[id]
	var root := Node3D.new()
	root.transform = Transform3D(Basis(Vector3.UP, i.turn), Vector3(i.x, game.scenery.ground(i), i.z))
	add_child(root)
	var man := Node3D.new()
	root.add_child(man)
	game._put("railwayman", Vector3.ZERO, 0.0, man)
	var arm: Node3D = game._put("arm", Vector3(0, 1.42, 0.2), 0.0, man)
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = CylinderMesh.new()
	mm.mesh.top_radius = 0.05
	mm.mesh.bottom_radius = 0.05
	mm.mesh.height = 1.0
	mm.mesh.radial_segments = 8
	mm.mesh.rings = 0
	mm.instance_count = LINKS
	var hose := MultiMeshInstance3D.new()
	hose.multimesh = mm
	hose.material_override = game.surf.get_material("Rubber")
	root.add_child(hose)
	var model = game.scenery.nodes.get(id)
	acts[id] = {"engine": e, "root": root, "man": man, "arm": arm, "hose": mm, "out": 0.0, "up": 0.0, "off": 0.0, "given": 0.0, "sound": 0.0, "back": false, "model": model, "to": CAN}


func _drop(id: int) -> void:
	_coil(acts[id], true)
	acts[id].root.queue_free()
	acts.erase(id)


func _coil(a: Dictionary, there: bool) -> void:
	if is_instance_valid(a.model):
		for n in a.model.find_children("Coil*", "MeshInstance3D", true, false):
			n.visible = there


func run(delta: float) -> void:
	for id in acts.keys():
		var a: Dictionary = acts[id]
		if not game.scenery.items.has(id):
			a.root.queue_free()
			acts.erase(id)
			continue
		var e = a.engine
		if e != null and not a.back:
			if not e in game.railway.vehicles or e.train == null or e.wrecked or absf(e.train.speed) > 0.05 or e.regulator > 0.02:
				a.back = true                # off it goes: he has the hose out of the way at once
				a.up = minf(a.up, 0.4)
			else:
				var f: Vector3 = e.spec.filler
				var side := signf(e.body.to_local(a.root.global_position).z)
				a.to = a.root.to_local(e.body.to_global(Vector3(f.x, f.y, f.z * side)))
		_work(a, delta)
		if a.back and a.out <= 0.0 and a.off <= 0.0:
			_drop(id)


func _work(a: Dictionary, delta: float) -> void:
	var start := Vector3(HOOK.x - 0.1, 0, 0.35)
	var stand := Vector3(a.to.x + (0.45 if a.engine == null else 0.0), 0, maxf(a.to.z - 0.62, 0.5) if a.engine != null else 0.25)
	var far := maxf(start.distance_to(stand), 0.5)
	var full := false
	if not a.back:
		a.off = minf(1.0, a.off + delta / 0.9)              # off the hook, across, and in
		if a.off >= 1.0:
			a.out = minf(1.0, a.out + delta * WALK / far)
		if a.out >= 1.0:
			a.up = minf(1.0, a.up + delta / 0.9)
		if a.up >= 1.0:
			if a.sound <= 0.0:
				a.sound = 5.2
				var p: Vector3 = a.root.to_global(PUMP)
				game.sounds._play("fuel_pump", game.near(p) - 13.0, randf_range(0.97, 1.03), p)
			a.sound -= delta
			if a.engine != null:
				var was: float = a.engine.water
				a.engine.water = minf(1.0, was + delta / FILL)
				a.given += a.engine.water - was
				full = a.engine.water >= 1.0
			else:
				a.given += delta / FILL
				full = a.given > 0.3
			if full:
				a.back = true
				if a.engine == game.engine() and not a.engine.crew:
					game.say("Full of fuel")
	else:
		a.up = maxf(0.0, a.up - delta / 0.7)
		if a.up <= 0.0:
			a.out = maxf(0.0, a.out - delta * WALK * 1.15 / far)
		if a.out <= 0.0:
			a.off = maxf(0.0, a.off - delta / 0.9)
	var man: Node3D = a.man
	var k := smoothstep(0.0, 1.0, a.out)
	var s := start.lerp(stand, k)
	var ground := clampf(game.land.at(a.root.to_global(s).x, a.root.to_global(s).z) - a.root.position.y, -0.8, 0.3)
	s.y = ground + absf(sin(k * far * 3.0)) * 0.05
	man.position = s
	var go := stand - start
	var way := atan2(-go.z, go.x) + (PI if a.back else 0.0)
	var face: Vector3 = (a.to if a.out > 0.5 else HOOK) - s
	var still := 1.0 if a.out >= 1.0 or a.out <= 0.0 else 0.0
	man.rotation.y = lerp_angle(man.rotation.y, atan2(-face.z, face.x) if still > 0.5 else way, 1.0 - exp(-delta * 9.0))
	a.arm.rotation.z = lerpf(0.55, 1.2 if a.engine != null else 0.45, a.up)
	_coil(a, a.off < 0.5)
	if is_instance_valid(a.model) and a.up >= 1.0:
		for n in a.model.find_children("Needle*", "MeshInstance3D", true, false):
			n.rotation.z = -fposmod(a.given * 40.0, TAU)
	_lay(a, man.transform * Vector3(0.52, lerpf(0.95, 1.5 if a.engine != null else 0.85, a.up), 0.2), ground)


## The hose: from the pump down to the ground, slack across it to where he stands, up to his hand, and in.
func _lay(a: Dictionary, hand: Vector3, ground: float) -> void:
	var mm: MultiMesh = a.hose
	var pts := PackedVector3Array()
	if a.off >= 0.5:
		var foot := Vector3(hand.x, ground + 0.07, hand.z - 0.25)
		var low := Vector3(PUMP.x + 0.35, 0.12, 0.1)
		pts = PackedVector3Array([PUMP, PUMP + Vector3(0.28, -0.12, 0.04), low])
		var long := low.distance_to(foot)
		for n in range(1, 14):
			var f := n / 14.0
			var p := low.lerp(foot, f)
			p += Vector3(0.9, 0, 0.35) * sin(f * PI) * minf(1.0, long * 0.25) + Vector3(0.12 * sin(f * 13.0), 0, 0.1 * cos(f * 11.0)) * sin(f * PI)
			var g: Vector3 = a.root.to_global(p)
			p.y = clampf(game.land.at(g.x, g.z) - a.root.position.y, -0.8, 0.3) + 0.06
			if p.z < 0.1 and absf(p.x) < 3.3:
				p.y = maxf(p.y, 0.12)
			pts.append(p)
		pts.append(foot)
		pts.append(foot.lerp(hand, 0.5) + Vector3(0.1, -0.05, -0.12))
		pts.append(hand)
		if a.up > 0.6:
			pts.append(hand.lerp(a.to, 0.6) + Vector3.UP * 0.18)
			pts.append(a.to + Vector3.UP * 0.04)
	for k in mm.instance_count:
		if k >= (pts.size() - 1) * 2:
			mm.set_instance_transform(k, Transform3D(Basis().scaled(Vector3.ZERO), Vector3.ZERO))
			continue
		var p := _bend(pts, k / 2.0)
		var q := _bend(pts, (k + 1) / 2.0)
		var d := q - p
		var along := d.normalized() if d.length() > 0.0001 else Vector3.UP
		var flat := along.cross(Vector3.RIGHT if absf(along.x) < 0.8 else Vector3.FORWARD).normalized()
		mm.set_instance_transform(k, Transform3D(Basis(flat, along * (d.length() + 0.03), flat.cross(along)), (p + q) / 2.0))


func _bend(pts: PackedVector3Array, at: float) -> Vector3:
	var i := clampi(int(at), 0, pts.size() - 2)
	return pts[i].cubic_interpolate(pts[i + 1], pts[maxi(i - 1, 0)], pts[mini(i + 2, pts.size() - 1)], at - i)
