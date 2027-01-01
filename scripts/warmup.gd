extends CanvasLayer
## Gets the graphics card ready before play begins.
##
## The first time a lamp shines on something, or a kind of thing is first drawn, the card has to
## build a shader for it, and everything stops while it does. So, behind a loading screen, one of
## everything is drawn in daylight, by lamplight, by headlamp and by both.

const Vehicle = preload("res://scripts/vehicle.gd")
const Scenery = preload("res://scripts/scenery.gd")

signal finished

var game
var bar: ColorRect
var label: Label
var props: Node3D
var omni: OmniLight3D
var spot: SpotLight3D


func setup(g) -> void:
	game = g
	layer = 50
	var back := ColorRect.new()
	back.color = Color("1c120b")
	back.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(back)
	var box := VBoxContainer.new()
	box.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	box.grow_horizontal = Control.GROW_DIRECTION_BOTH
	box.grow_vertical = Control.GROW_DIRECTION_BOTH
	box.add_theme_constant_override("separation", 22)
	add_child(box)
	label = Label.new()
	label.text = "Raising steam"
	label.add_theme_font_override("font", preload("res://assets/fonts/Cabin.ttf"))
	label.add_theme_font_size_override("font_size", 34)
	label.add_theme_color_override("font_color", Color("f0cf86"))
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(label)
	var trough := ColorRect.new()
	trough.color = Color("4a3018")
	trough.custom_minimum_size = Vector2(420, 10)
	box.add_child(trough)
	bar = ColorRect.new()
	bar.color = Color("e0b158")
	bar.size = Vector2(0, 10)
	trough.add_child(bar)


## One of everything that may turn up later, gathered where the camera can see it.
func _gather() -> void:
	props = Node3D.new()
	game.add_child(props)
	var kinds := Vehicle.KINDS.keys() + Scenery.KINDS.keys() + ["figure3", "point_lever", "figure1", "figure2", "sitting1", "sitting2", "sitting3", "railwayman", "arm", "flag", "gate", "crossing", "buffer_stop", "rod", "fish", "boot", "bride", "groom", "vicar", "gull", "serpent", "crate", "crane_jib", "mill_wheel", "hat", "shovel", "hand_trolley", "slow_board", "sleeper_stack", "water_arm"]
	var n := 0
	for k in kinds:
		if not ResourceLoader.exists(game.MODELS + k + ".glb"):
			continue
		game._put(k, Vector3(-105 + (n % 14) * 16.0, 30, -58 + (n / 14) * 19.0), 0.0, props)
		n += 1
	for m in [game.builder.good, game.builder.bad]:      # the see-through shapes used in building
		for over in 2:
			var b := MeshInstance3D.new()
			b.mesh = BoxMesh.new()
			b.position = Vector3(-60 + n * 2.0, 34, 40)
			if over:
				b.material_override = game.surf.get_material("White")
				b.material_overlay = m
			else:
				b.material_override = m
			props.add_child(b)
	for i in 12:
		game.plume.puff(Vector3(-60 + i * 9.0, 26, 10), Vector3.ZERO, 30.0, 2.0, 1.0, 0.3, 0.8, 0.5)
	game.dust.global_position = Vector3(0, 26, 20)
	game.dust.restart()
	var paper: CPUParticles3D = game.stories.confetti()
	paper.position = Vector3(10, 30, 20)
	paper.gravity = Vector3.ZERO
	paper.lifetime = 60.0
	paper.explosiveness = 1.0
	paper.one_shot = false
	paper.emitting = true
	props.add_child(paper)
	omni = OmniLight3D.new()
	omni.position = Vector3(0, 60, 0)
	omni.omni_range = 420.0
	omni.light_energy = 0.02
	props.add_child(omni)
	spot = SpotLight3D.new()
	spot.position = Vector3(0, 190, 0)
	spot.rotation.x = -PI / 2.0
	spot.spot_range = 420.0
	spot.spot_angle = 75.0
	spot.light_energy = 0.02
	props.add_child(spot)


func run() -> void:
	var evening: float = game.evening
	var on: bool = game.evening_on
	_gather()
	var steps := [[false, false, 0.0], [true, false, 0.0], [false, true, 0.0], [true, true, 1.0], [true, false, 1.0], [false, false, 1.0]]
	for i in steps.size():
		omni.visible = steps[i][0]
		spot.visible = steps[i][1]
		game.evening = maxf(steps[i][2], 0.001)
		game._apply_evening()
		game.gloom = steps[i][2]
		game.weather.drops.visible = true
		game.cam.near = 0.4
		game.cam.fov = 60.0
		game.cam.look_at_from_position(Vector3(0, 205, 105), Vector3(0, 0, -4))
		for f in 2:
			await get_tree().process_frame
		bar.size.x = 420.0 * (i + 1) / (steps.size() + 2)
	# the building tray and the catalogue, once each
	game.builder.set_open(true)
	await get_tree().process_frame
	game.builder.pick("place", "Village")
	for f in 3:
		await get_tree().process_frame
	game.builder.set_open(false)
	bar.size.x = 420.0 * 7 / 8
	game.shop.open(true)
	for f in 3:
		await get_tree().process_frame
	game.shop.open(false)
	props.queue_free()
	game.plume.forget()
	game.dust.emitting = false
	game.gloom = 0.0
	game.weather.drops.visible = false
	game.evening = evening
	game.evening_on = on
	game._apply_evening()
	bar.size.x = 420.0
	for f in 2:
		await get_tree().process_frame
	finished.emit()
	queue_free()
