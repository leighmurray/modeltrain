extends Node
## For taking pictures of the browser build while working on it. It is only there in a debug build.
## In the browser's console:  darkroom = [eye x, y, z, target x, y, z]   and   darkroom = null  to let go.

var game
var held = null


## The engineers at work: a gang, a ploughed line in the snow, and a crash being cleared.
func _works() -> void:
	game.start_again("elderwick")
	game.weather.turning = false
	game.weather.changing = false
	game.weather.season = 3
	game.weather.sky = 2
	game.weather.settle()
	game.railway.trains.clear()
	for v in game.railway.vehicles.duplicate():
		game.discard(v)
	for k in ["breakdown", "plough", "ballast", "grind"]:
		game.shop.bring_set(k)
	for v in game.railway.vehicles:
		v.lift = 1.0
	for t in game.railway.trains:
		t.held = false
	for x in range(10, 200, 6):
		var q: Vector2 = game.plan.at(0, x * 0.6)
		var s: Dictionary = game.upkeep._place(q, 0.0)
		if not s.is_empty():
			game.upkeep.wear[game.upkeep._key(s.at)] = 1.15
			break
	game.upkeep.look = 0.0


## A bare board with one of each of the newer tools used on it.
func _demo() -> void:
	game.start_again("bare")
	var b = game.builder
	var land = game.land
	for j in land.D:
		for i in land.W:
			var q: Vector2 = (Vector2(land.X0 + i * land.STEP, land.Z0 + j * land.STEP) - Vector2(5, -4)) / Vector2(36, 30)
			land.base[j * land.W + i] = maxf(land.base[j * land.W + i], 16.0 * smoothstep(1.0, 0.45, q.length()))
	b._press_land_all()
	b.start = b._snap(Vector2(-50, 0))
	b.under = Vector2(58, 0)
	var p: Dictionary = b._propose()
	b.lay(p.pts, b.start, p.b, p.ups, p.span)
	b._stop_track()
	var a := {"at": Vector2(-42, -56)}
	var r: Dictionary = b.Roads.propose(game, a, Vector2(-36, 56))
	b.lay_road(r.pts, a, r.b)
	game.shop.bring("hall")


func _process(_delta: float) -> void:
	var order = JavaScriptBridge.eval("(()=>{const o=window.order||'';window.order='';return o})()", true)
	match order:
		"elderwick", "harbour": game.start_again(order)
		"lens": game.tilt_shift = not game.tilt_shift
		"evening": game.toggle_evening()
		"demo": _demo()
		"works": _works()
		"run":
			for e in game.engines:
				e.crew = true
		"fine", "mist", "wet", "storm", "snow":
			game.weather.turning = false
			game.weather.changing = false
			game.weather.season = 3 if order == "snow" else 1
			game.weather.sky = ["fine", "mist", "wet", "storm"].find(order) if order != "snow" else 2
		"lawns":
			for l in game.boards.lawns.values() if game.boards.lawns is Dictionary else game.boards.lawns:
				l.visible = not l.visible
	var loco: Vector3 = game.engine().body.global_position
	JavaScriptBridge.eval("window.loco=[%f,%f,%f,%f]" % [loco.x, loco.y, loco.z, game.engine().body.global_rotation.y], true)
	JavaScriptBridge.eval("window.report='%d fps, %.1f ms in scripts, %d draws, %d k triangles'" % [Engine.get_frames_per_second(), Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0, Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME), Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME) / 1000], true)
	JavaScriptBridge.eval("window.cab=[%f,%f,%f,%f]" % [game.evening, game.gloom, game.consoles[0].glow_light.light_energy, game.consoles[0].key_light.light_energy], true)
	var s = JavaScriptBridge.eval("JSON.stringify(window.darkroom || null)", true)
	var v = JSON.parse_string(s) if s is String else null
	if v is Array and v.size() == 6:
		if held == null:
			game.ui.visible = false
		held = v
		game.cam.look_at_from_position(Vector3(v[0], v[1], v[2]), Vector3(v[3], v[4], v[5]))
		game.cam.fov = 32.0
	elif held != null:
		held = null
		game.ui.visible = true
