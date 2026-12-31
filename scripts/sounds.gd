extends Node
## What the railway sounds like. Every engine has its own voice, driven by its wheels, steam
## and brakes; tools/audio.py makes the samples from recordings of real locomotives.

const AUDIO := "res://assets/audio/"
const DRIVER_TURN := TAU * 0.88
const JOINT := 22.0          # cm between rail joints: a 60 ft rail to scale
const FAR := -60.0


class Voice extends Node:
	var train
	var bank: Dictionary
	var loops := {}
	var level := {}
	var chuffs: Array = []
	var knocks: Array = []
	var next_chuff := 0
	var next_knock := 0
	var beat := 0
	var axles: Array = []     # [distance behind the front, joints passed, is the engine]
	var cocks := 0.0
	var was_moving := false
	var last_vacuum := 21.0

	func _init(t, b: Dictionary) -> void:
		train = t
		bank = b

	func _ready() -> void:
		for id in ["simmer", "jet", "roar", "rolling", "brakes"]:
			loops[id] = _player(bank[id])
			level[id] = FAR
			loops[id].volume_db = FAR
		for i in 6:
			chuffs.append(_player(null))
		for i in 6:
			knocks.append(_player(null))
		beat = _beats()
		for c in train.cars.size():
			var at: Array = {"loco": [2.15, 0.0, -2.15], "coach": [6.8, 4.4, -4.4, -6.8]}.get(train.cars[c], [1.85, -1.85])
			for a in at:
				var d: float = train.origins[c] - a
				axles.append([d, floori((train.rolled - d) / JOINT), c == 0])

	func _player(s: AudioStream) -> AudioStreamPlayer:
		var p := AudioStreamPlayer.new()
		p.stream = s
		add_child(p)
		return p

	func _beats() -> int:
		return floori(train.rolled / DRIVER_TURN * 4.0)

	func _hold(id: String, amount: float, top_db: float, near: float, delta: float, pitch := 1.0) -> void:
		var want := FAR if amount < 0.004 else top_db + linear_to_db(clampf(amount, 0.0, 1.0)) + near
		level[id] = lerpf(level[id], want, 1.0 - exp(-delta * 9.0))
		var p: AudioStreamPlayer = loops[id]
		if level[id] < -52.0:
			p.stop()
			return
		p.volume_db = level[id]
		p.pitch_scale = pitch
		if not p.playing:
			p.play(randf() * 2.0)

	func run(near: float, delta: float) -> void:
		var v := absf(train.speed)
		var steam: float = train.effort()
		var rate := v / DRIVER_TURN * 4.0
		var moving := v > 0.05
		if moving and not was_moving and steam > 0.02:
			cocks = 4.0          # the driver blows the water out of the cylinders on starting
		was_moving = moving
		cocks = maxf(0.0, cocks - delta) if steam > 0.02 else 0.0

		var now := _beats()
		if now != beat:
			beat = now
			if steam > 0.02:
				_chuff(rate, steam, near)
		var turn: float = train.rolled / DRIVER_TURN * 4.0
		var pulse := pow(0.5 + 0.5 * cos(TAU * (turn - 0.15)), 2.0)

		_hold("simmer", 1.0 if not moving else 0.5, -25.0, near, delta)
		var blow := 0.0
		if cocks > 0.0:
			blow = (0.25 + 0.75 * pulse) * smoothstep(0.0, 1.0, cocks) * (0.4 + 0.6 * steam)
		var air := clampf((last_vacuum - train.vacuum) / maxf(delta, 0.001) / 17.0, 0.0, 1.0)
		last_vacuum = train.vacuum
		_hold("jet", maxf(blow * 0.6, maxf(0.45 if train.blowing else 0.0, air * 0.16)), -11.0, near, delta, 1.25 if train.blowing else 1.0)
		_hold("roar", steam * smoothstep(5.0, 15.0, rate), -15.0, near, delta, 0.9 + 0.02 * rate)
		_hold("rolling", smoothstep(0.0, 26.0, v), -12.0, near, delta, 0.75 + 0.022 * v)
		var grip: float = 1.0 - train.vacuum / 21.0
		_hold("brakes", smoothstep(0.15, 0.7, grip) * smoothstep(0.2, 3.0, v) * (1.0 - 0.6 * smoothstep(6.0, 20.0, v)), -23.0, near, delta, 0.86 + 0.012 * v)

		for a in axles:
			var j := floori((train.rolled - a[0]) / JOINT)
			if j != a[1]:
				a[1] = j
				if v > 0.6:
					var p: AudioStreamPlayer = knocks[next_knock]
					next_knock = (next_knock + 1) % knocks.size()
					p.stream = bank["joint_%d" % (randi() % 3)]
					p.volume_db = near - 21.0 + 7.0 * smoothstep(1.0, 20.0, v) - a[0] * 0.10 + (2.0 if a[2] else 0.0) + randf_range(-1.5, 1.0)
					p.pitch_scale = randf_range(0.93, 1.06) * (0.88 if a[2] else 1.0)
					p.play()

	## One stroke's exhaust up the chimney. Four to a turn, each with its own character.
	func _chuff(rate: float, steam: float, near: float) -> void:
		var q := posmod(beat, 4)
		var length := "slow" if rate < 2.4 else ("mid" if rate < 5.5 else "fast")
		var p: AudioStreamPlayer = chuffs[next_chuff]
		next_chuff = (next_chuff + 1) % chuffs.size()
		p.stream = bank["chuff_%s_%d" % [length, q]]
		# Beats run together into a roar as the wheels gather speed.
		p.volume_db = near - 15.5 + 9.0 * pow(steam, 0.55) - 7.0 * smoothstep(5.0, 15.0, rate) + randf_range(-0.8, 0.8)
		p.pitch_scale = lerpf(0.90, 1.04, steam) * randf_range(0.985, 1.015)
		p.play()


var bank := {}
var voices := {}
var horn: AudioStreamPlayer
var horn_on := false
var horn_level := 0.0


func _ready() -> void:
	for id in ["simmer", "jet", "roar", "rolling", "brakes", "whistle_hold", "clunk", "notch"]:
		bank[id] = load(AUDIO + id + ".wav")
	for i in 4:
		for l in ["slow", "mid", "fast"]:
			bank["chuff_%s_%d" % [l, i]] = load(AUDIO + "chuff_%s_%d.wav" % [l, i])
	for i in 3:
		bank["joint_%d" % i] = load(AUDIO + "joint_%d.wav" % i)
	for id in ["simmer", "jet", "roar", "rolling", "brakes", "whistle_hold"]:
		var s: AudioStreamWAV = bank[id]
		s.loop_mode = AudioStreamWAV.LOOP_FORWARD
		s.loop_begin = 0
		s.loop_end = int(s.get_length() * s.mix_rate)
	horn = AudioStreamPlayer.new()
	horn.stream = bank.whistle_hold
	add_child(horn)


func add_train(t) -> void:
	var v := Voice.new(t, bank)
	voices[t] = v
	add_child(v)


## `distance` is from the camera to the engine, in centimetres.
func run(t, distance: float, delta: float) -> void:
	voices[t].run(clampf(-7.0 * log(distance / 34.0) / log(2.0), -26.0, 3.0) + 6.5, delta)


func _process(delta: float) -> void:
	horn_level = move_toward(horn_level, 1.0 if horn_on else 0.0, delta * (9.0 if horn_on else 5.0))
	if horn_level <= 0.0:
		horn.stop()
		return
	if not horn.playing:
		horn.play()
	horn.volume_db = -5.0 + linear_to_db(horn_level)
	horn.pitch_scale = 0.93 + 0.07 * sqrt(horn_level)   # it scoops up to the note as steam arrives


func whistle(on: bool) -> void:
	horn_on = on


func _once(id: String, db: float) -> void:
	var p := AudioStreamPlayer.new()
	p.stream = bank[id]
	p.volume_db = db
	p.pitch_scale = randf_range(0.95, 1.05)
	p.finished.connect(p.queue_free)
	add_child(p)
	p.play()


func clunk() -> void:
	_once("clunk", -9.0)


func notch() -> void:
	_once("notch", -14.0)
