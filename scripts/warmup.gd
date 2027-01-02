extends CanvasLayer
## Gets the graphics card ready before play begins.
##
## The first time a lamp shines on something, or a kind of thing is first drawn, the card has to
## build a shader for it, and everything stops while it does. So, behind a loading screen, one of
## everything is drawn in daylight, by lamplight, by headlamp and by both. They go by a few at a time,
## so that the bar moves with the work.

const Vehicle = preload("res://scripts/vehicle.gd")
const Scenery = preload("res://scripts/scenery.gd")

signal finished

var game
var bar: ColorRect
var label: Label
var doing: Label             # what is being got ready
var things: Array = []       # all there is to draw: the layout's own nodes, then one of each kind
var done := 0.0
var began := 0
var slow := false            # frames are slow to come, so take fewer of them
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
	doing = Label.new()
	doing.add_theme_font_override("font", preload("res://assets/fonts/Cabin.ttf"))
	doing.add_theme_font_size_override("font_size", 20)
	doing.add_theme_color_override("font_color", Color("c9b28a"))
	doing.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(doing)


## Draw these in so many goes, a share of them at a time, while the bar moves from one place to another.
func _show(what: Array, goes: int, from: float, to: float) -> void:
	var k := 0
	while k < what.size():
		var some := what.slice(k, what.size() if _away() else k + ceili(float(what.size()) / (2 if slow else goes)))
		k += some.size()
		for c in some:
			c.visible = true
		await _step(lerpf(from, to, float(k) / what.size()))
		for c in some:
			c.visible = false


## A browser gives a hidden page one frame a second, so there everything goes by at once.
func _away() -> bool:
	return OS.has_feature("web") and JavaScriptBridge.eval("document.hidden", true)


## Another frame, with the bar moved on to `part` of the way (0 to 1).
func _step(part: float) -> void:
	done = maxf(done, part)
	bar.size.x = 420.0 * done
	var at := Time.get_ticks_msec()
	await get_tree().process_frame
	slow = slow or Time.get_ticks_msec() - at > 700


## One of everything that may turn up later, gathered where the camera can see it.
func _gather() -> void:
	var spent := 0
	props = Node3D.new()
	game.add_child(props)
	var kinds := Vehicle.KINDS.keys() + Scenery.KINDS.keys() + ["figure3", "point_lever", "subway_car", "el_car", "streetcar", "el_deck", "el_bent", "el_station", "tile_wall", "tile_name", "metro_column", "metro_stair", "wire_pole", "window_cradle", "figure1", "figure2", "sitting1", "sitting2", "sitting3", "railwayman", "arm", "flag", "gate", "crossing", "buffer_stop", "rod", "fish", "boot", "bride", "groom", "vicar", "gull", "pigeon", "dove", "band", "serpent", "crate", "crane_jib", "mill_wheel", "hat", "shovel", "hand_trolley", "sack_truck", "wheelbarrow", "slow_board", "sleeper_stack", "water_arm", "cable_car", "snow_slip", "quarry_engine", "skip", "incline_wagon", "steam_shovel", "log_engine", "log_car", "log", "spar", "donkey", "boulder", "alphorn", "pupil0", "pupil1", "sack", "slider", "coaster_car", "galloper0", "box0", "box1", "box2", "box3", "box4", "box5", "spreader", "dock_tractor", "dock_trailer", "crane_rail", "quay_front", "wheel_car0", "chair0", "dodgem0", "motor_controls", "redcap"]
	kinds = kinds.filter(func(k): return ResourceLoader.exists(game.MODELS + k + ".glb"))
	for n in kinds.size():
		var t := Time.get_ticks_msec()
		things.append(game._put(kinds[n], Vector3(-105 + (n % 14) * 16.0, 30, -58 + (n / 14) * 19.0), 0.0, props))
		spent += Time.get_ticks_msec() - t
		if spent > (300 if slow else 60) and not _away():
			spent = 0
			await _step(lerpf(0.1, 0.45, float(n) / kinds.size()))
			for k in things:
				k.visible = false
	var n := kinds.size()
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
	var fall := MeshInstance3D.new()
	fall.mesh = PlaneMesh.new()
	fall.mesh.size = Vector2(6, 6)
	fall.material_override = preload("res://scripts/alpine.gd").material(game)
	fall.position = Vector3(20, 30, 20)
	props.add_child(fall)
	var paper: CPUParticles3D = game.stories.confetti()
	paper.position = Vector3(10, 30, 20)
	paper.gravity = Vector3.ZERO
	paper.lifetime = 60.0
	paper.explosiveness = 1.0
	paper.one_shot = false
	props.add_child(paper)
	paper.emitting = true
	var hot: Node3D = preload("res://scripts/grinding.gd").sparks()
	hot.position = Vector3(-10, 30, 20)
	props.add_child(hot)
	for jet in hot.get_children():
		if jet is CPUParticles3D:
			jet.gravity = Vector3.ZERO
			jet.lifetime = 60.0
			jet.emitting = true
		jet.visible = true
	var wet: Node3D = preload("res://scripts/grinding.gd").water()
	wet.position = Vector3(10, 30, 20)
	props.add_child(wet)
	for fan in wet.get_children():
		fan.gravity = Vector3.ZERO
		fan.lifetime = 60.0
		fan.emitting = true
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
	began = Time.get_ticks_msec()
	# the loading screen comes up first, with nothing behind it
	var world: Array = game.get_children().filter(func(c): return c is Node3D and c.visible and not c is Light3D and not c is Camera3D)
	for c in world:
		c.visible = false
	game.cam.near = 0.4
	game.cam.fov = 60.0
	game.cam.look_at_from_position(Vector3(0, 205, 105), Vector3(0, 0, -4))
	doing.text = "Setting out the tables"
	for f in 2:
		await _step(0.0)
	await _show(world, 5, 0.0, 0.1)
	_say("tables")
	doing.text = "Unpacking the trains"
	await _gather()
	_say("models")
	things = world + things
	var steps := [[false, false, 0.0, "Waiting for daylight"], [true, false, 0.0, "Lighting the lamps"], [false, true, 0.0, "Trimming the headlamps"],
		[true, true, 1.0, "Trying them in the dark"], [true, false, 1.0, "Trying them in the dark"], [false, false, 1.0, "Drawing the curtains"]]
	for i in steps.size():
		doing.text = steps[i][3]
		omni.visible = steps[i][0]
		spot.visible = steps[i][1]
		game.evening = maxf(steps[i][2], 0.001)
		game._apply_evening()
		game.gloom = steps[i][2]
		game.weather.drops.visible = true
		await _show(things, 5, 0.45 + 0.075 * i, 0.45 + 0.075 * (i + 1))
		_say("light %d" % i)
	for c in world:
		c.visible = true
	doing.text = "Opening the catalogue"
	await _step(0.91)
	# the building tray and the catalogue, once each
	game.builder.set_open(true)
	await get_tree().process_frame
	game.builder.pick("place", "Town")
	for f in 3:
		await get_tree().process_frame
	game.builder.set_open(false)
	await _step(0.95)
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
	_say("catalogue")
	for f in 2:
		await _step(1.0)
	_say("first sight")
	finished.emit()
	queue_free()


func _say(what: String) -> void:
	if OS.is_debug_build():
		print("warm-up: %s at %d ms" % [what, Time.get_ticks_msec() - began])
