extends Node
## How people walk. They are cast figures whose arms and legs swing from the shoulder and the hip; the shader does the swinging
## (WALKS in surface.gdshaderinc), and this tells it how far each of them is through a stride. Nobody has to say that they are walking: it is
## seen from how far they have moved, so that the foot on the ground stays where it is. Whoever is carried along by something, like a driver,
## is measured from that: any vehicle, or a node with `carries` set in its meta.

var game
var folk: Array = []          # { node, on, at, stride, wide, leg, arm }: arm is the right arm, where that is a model of its own


func setup(g) -> void:
	game = g


## How wide the legs swing at this speed, for somebody with legs this long.
static func width(speed: float, leg: float) -> float:
	return clampf(0.3 + 0.07 * speed / leg, 0.0, 0.62) if speed > 0.12 else 0.0


## How far on through a pair of steps, which is a whole turn, this distance takes them.
static func stride(far: float, wide: float, leg: float) -> float:
	return PI * far / (2.0 * leg * sin(maxf(wide, 0.3)))


func run(delta: float) -> void:
	for n in game.surf.folk:
		if is_instance_valid(n) and n.is_inside_tree():
			var on: Node = n.get_parent()
			while on and not (on is RigidBody3D or on.has_meta("carries")):
				on = on.get_parent()
			folk.append({"node": n, "arm": _arm(n), "on": on, "at": _where(n, on), "stride": 0.0, "wide": 0.0, "leg": 0.86 * clampf(n.mesh.get_aabb().end.y / 1.85, 0.5, 1.0) if n.mesh.get_aabb().end.y > 0.5 else 0.86})
	game.surf.folk = game.surf.folk.filter(func(n): return is_instance_valid(n) and not n.is_inside_tree())
	if delta <= 0.0:
		return
	var gone := false
	for p in folk:
		if not is_instance_valid(p.node) or not p.node.is_inside_tree() or p.on and not is_instance_valid(p.on):
			p.node = null
			gone = true
			continue
		var at := _where(p.node, p.on)
		var go: Vector3 = at - p.at
		if go == Vector3.ZERO and p.wide == 0.0:
			continue
		p.at = at
		go.y = 0.0
		var far := go.length()
		if far > 1.6:                       # put somewhere else, not walking there
			far = 0.0
		var wide := width(far / delta, p.leg)
		p.wide = move_toward(p.wide, wide, delta * 3.5)
		if far > 0.0:
			var ahead: Vector3 = p.node.global_basis.x if p.on == null else p.on.global_basis.inverse() * p.node.global_basis.x
			p.stride = fposmod(p.stride + stride(far, p.wide, p.leg) * (-1.0 if go.dot(ahead) < -0.3 * far else 1.0), TAU)
		var sway: float = p.wide
		if is_instance_valid(p.arm) and (absf(p.arm.rotation.z) > 0.05 or p.arm.get_children().any(func(c): return c is Node3D and not c is MeshInstance3D and c.visible)):
			sway = 0.0 if p.arm.is_ancestor_of(p.node) else -minf(p.wide, 0.42)
		p.node.set_instance_shader_parameter("gait", Vector2(p.stride, sway))
	if gone:
		folk = folk.filter(func(p): return p.node != null)


## The arm that goes with this figure, or that this is.
static func _arm(n: Node) -> Node3D:
	var root: Node = n.get_parent()
	if root == null or root.get_parent() == null or n.name.begins_with("Arm"):
		return root as Node3D
	for c in root.get_parent().get_children():
		if c is Node3D and c.find_child("Arm*", false, false):
			return c
	return null


static func _where(n: Node3D, on) -> Vector3:
	return on.to_local(n.global_position) if on else n.global_position
