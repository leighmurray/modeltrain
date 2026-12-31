extends RefCounted
## One engine, carriage or wagon. On the rails it follows its train; when it comes off, its
## body is handed over to the physics engine. Distances are centimetres, masses are tonnes.

# Overhang from the origin to the buffer faces, pivots, axles, half-length and mass. "solid" is
# the shape used in a wreck: boxes as [x0, x1, half width, y0, y1].
const KINDS := {
	"loco": {"front": 6.12, "rear": 6.32, "pivots": [2.6, -2.6], "axles": [2.15, 0.0, -2.15], "half": 5.75, "mass": 62.0,
		"solid": [[-5.7, 5.5, 1.40, 0.45, 1.95], [-5.6, 2.5, 1.38, 1.95, 3.45], [2.5, 4.8, 0.88, 1.95, 4.0], [-3.9, -1.9, 1.45, 3.45, 4.45], [3.8, 4.3, 0.3, 4.0, 4.75], [-5.0, 5.0, 0.95, 0.02, 0.45]]},
	"coach": {"front": 8.90, "rear": 8.90, "pivots": [5.6, -5.6], "axles": [6.8, 4.4, -4.4, -6.8], "half": 8.3, "mass": 31.0,
		"solid": [[-8.3, 8.3, 1.50, 1.0, 3.9], [-8.2, 8.2, 1.00, 3.9, 4.4], [4.0, 7.2, 1.1, 0.02, 1.0], [-7.2, -4.0, 1.1, 0.02, 1.0]]},
	"open_wagon": {"front": 3.92, "rear": 3.92, "pivots": [1.85, -1.85], "axles": [1.85, -1.85], "half": 3.35, "mass": 17.0,
		"solid": [[-3.35, 3.35, 1.42, 1.0, 3.05], [-2.4, 2.4, 1.0, 0.02, 1.0]]},
	"van": {"front": 3.92, "rear": 3.92, "pivots": [1.85, -1.85], "axles": [1.85, -1.85], "half": 3.35, "mass": 12.0,
		"solid": [[-3.35, 3.35, 1.42, 1.0, 3.7], [-3.3, 3.3, 0.9, 3.7, 4.05], [-2.4, 2.4, 1.0, 0.02, 1.0]]},
}

var kind := ""
var spec: Dictionary
var title := ""
var train = null            # the train it belongs to, or null when wrecked
var face := 1               # 1 when it points towards the front of its train
var rolled := 0.0           # its own mileage, forwards positive
var body: RigidBody3D
var bogies: Array = []
var wheels: Array = []
var rods := {}
var steam: GPUParticles3D
var fire: OmniLight3D         # glow of the firebox on the tunnel walls
var headlamp: SpotLight3D     # throws its beam from whichever end is leading
var lenses: Array = []       # front and rear headlamp glasses
var whistle: GPUParticles3D  # the jet of steam at the whistles

# slack in the couplings: the vehicle surges on its buffers after a jolt
var shift := 0.0
var surge := 0.0
var jolts: Array = []       # [seconds from now, push]

# being put back on the track
var lift := 1.0             # 0 at the wreck, 1 when it is down on the rails
var lift_wait := 0.0
var lift_from := Transform3D()

# engines only
var regulator := 0.0
var reverser := 1.0         # 1 full forward gear, 0 mid-gear, -1 full backward gear
var brake := 0.0            # 0..1, how far the brake handle is over
var pressure := 192.0       # boiler, pounds per square inch
var blowing := false        # safety valves lifting

var is_engine: bool:
	get: return kind == "loco"
var wrecked: bool:
	get: return train == null
## Speed the way the vehicle itself faces, cm/s.
var speed: float:
	get: return train.speed * face if train else 0.0
var vacuum: float:
	get: return train.vacuum if train else 0.0


func _init(k: String) -> void:
	kind = k
	spec = KINDS[k]


func ahead() -> float:
	return spec.front if face > 0 else spec.rear


func behind() -> float:
	return spec.rear if face > 0 else spec.front


func km_h() -> float:
	return absf(speed) * 0.036 * 87.0


## How hard the engine is working, 0..1. Notching up towards mid-gear uses less steam.
func effort() -> float:
	return regulator * pow(absf(reverser), 0.6) if train else 0.0


## Pull towards its own front, before weight is taken into account.
func pull() -> float:
	return signf(reverser) * effort() * 640.0 * pressure / 192.0


func boil(delta: float) -> void:
	if wrecked:
		regulator = 0.0
		pressure = move_toward(pressure, 0.0, 14.0 * delta)
		return
	# The fireman keeps up with moderate working; hard running draws the boiler down.
	pressure += (0.55 * (200.0 - pressure) / 8.0 - 2.4 * effort() * absf(speed) / 32.0) * delta
	if pressure > 198.0:
		blowing = true
	if blowing:
		pressure -= 1.5 * delta
		blowing = pressure > 191.0


func ride(delta: float) -> void:
	for j in jolts:
		j[0] -= delta
		if j[0] <= 0.0:
			surge += j[1]
	jolts = jolts.filter(func(j): return j[0] > 0.0)
	surge += (-190.0 * shift - 11.0 * surge) * delta
	shift = clampf(shift + surge * delta, -0.26, 0.26)


func make_body() -> RigidBody3D:
	body = RigidBody3D.new()
	body.mass = spec.mass
	body.freeze_mode = RigidBody3D.FREEZE_MODE_KINEMATIC
	body.freeze = true
	body.center_of_mass_mode = RigidBody3D.CENTER_OF_MASS_MODE_CUSTOM
	body.center_of_mass = Vector3(0, 1.55, 0)
	body.angular_damp = 0.5
	body.linear_damp = 0.05
	body.contact_monitor = true
	body.max_contacts_reported = 6
	var m := PhysicsMaterial.new()
	m.friction = 0.62
	m.bounce = 0.06
	body.physics_material_override = m
	body.set_meta("vehicle", self)
	for b in spec.solid:
		var s := BoxShape3D.new()
		s.size = Vector3(b[1] - b[0], b[4] - b[3], b[2] * 2.0)
		s.margin = 0.02
		var c := CollisionShape3D.new()
		c.shape = s
		c.position = Vector3((b[0] + b[1]) / 2.0, (b[3] + b[4]) / 2.0, 0)
		body.add_child(c)
	return body
