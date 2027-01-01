extends Node
## Takes catalogue photographs: small pictures of models, made once each when first needed.

const SIZE := Vector2i(192, 132)
var game
var shots := {}             # key -> ImageTexture
var queue: Array = []       # [key, model, paints, callback]
var port: SubViewport
var cam: Camera3D
var stage: Node3D
var busy := false


func setup(g) -> void:
	game = g
	port = SubViewport.new()
	port.size = SIZE
	port.own_world_3d = true
	port.transparent_bg = true
	port.msaa_3d = Viewport.MSAA_4X
	port.render_target_update_mode = SubViewport.UPDATE_DISABLED
	add_child(port)
	var env := Environment.new()
	env.background_mode = Environment.BG_CLEAR_COLOR
	env.sky = g.env.sky.duplicate()      # see console.gd
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.ambient_light_energy = 1.6
	env.tonemap_mode = Environment.TONE_MAPPER_AGX
	env.tonemap_exposure = 1.3
	var we := WorldEnvironment.new()
	we.environment = env
	port.add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-42, 32, 0)
	sun.light_energy = 2.0
	port.add_child(sun)
	cam = Camera3D.new()
	cam.fov = 20.0
	cam.near = 1.0
	cam.far = 900.0
	port.add_child(cam)


func shoot(model: String, paints: Dictionary, done: Callable) -> void:
	var key := model + str(paints)
	if shots.has(key):
		done.call(shots[key])
		return
	queue.append([key, model, paints, done])
	if not busy:
		_work()


func _work() -> void:
	busy = true
	while not queue.is_empty():
		var job: Array = queue.pop_front()
		if not shots.has(job[0]):
			stage = game._put(job[1], Vector3(0, 500, 0), 0.0, port, job[2])      # well above any tunnel
			var box := AABB()
			var first := true
			for m in stage.find_children("*", "MeshInstance3D", true, false):
				var b: AABB = m.global_transform * m.get_aabb()
				box = b if first else box.merge(b)
				first = false
			var c := box.get_center()
			var r := box.size.length() / 2.0
			var away := Vector3(0.75, 0.42, 1.0).normalized()
			cam.look_at_from_position(c + away * r / sin(deg_to_rad(11.0)) * 0.80, c)
			port.render_target_update_mode = SubViewport.UPDATE_ONCE
			await RenderingServer.frame_post_draw
			await RenderingServer.frame_post_draw
			var img := port.get_texture().get_image()
			if img:
				shots[job[0]] = ImageTexture.create_from_image(img)
			stage.free()
		if shots.has(job[0]) and job[3].is_valid():
			job[3].call(shots[job[0]])
	busy = false
