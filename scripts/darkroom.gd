extends Node
## For taking pictures of the browser build while working on it. It is only there in a debug build.
## In the browser's console:  darkroom = [eye x, y, z, target x, y, z]   and   darkroom = null  to let go.

var game
var held = null


func _process(_delta: float) -> void:
	var order = JavaScriptBridge.eval("(()=>{const o=window.order||'';window.order='';return o})()", true)
	match order:
		"elderwick", "harbour": game.start_again(order)
		"lens": game.tilt_shift = not game.tilt_shift
		"evening": game.toggle_evening()
		"fine", "mist", "wet", "storm", "snow":
			game.weather.turning = false
			game.weather.changing = false
			game.weather.season = 3 if order == "snow" else 1
			game.weather.sky = ["fine", "mist", "wet", "storm"].find(order) if order != "snow" else 2
		"lawns":
			for l in game.boards.lawns.values() if game.boards.lawns is Dictionary else game.boards.lawns:
				l.visible = not l.visible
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
