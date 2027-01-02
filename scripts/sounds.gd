extends Node
## What the railway sounds like. Every engine has its own voice, driven by its wheels, steam
## and brakes; tools/audio.py makes the samples from recordings of real locomotives.

const AUDIO := "res://assets/audio/"
const JOINT := 22.0          # cm between rail joints: a 60 ft rail to scale
const FAR := -60.0
# These belong to the place rather than to a train, and go by the volume for that.
const PLACES := ["rain", "wind", "thunder", "splash", "chime", "coal", "crate", "door", "guard_whistle", "turntable", "crusher", "stone_pour", "plank_0", "plank_1", "siren", "alphorn", "ship_horn", "reed_horn", "barrow", "milk_pump", "fuel_pump", "fair_organ", "coaster", "shrieks", "theatre", "applause", "fanfare", "fountain", "gong", "oars", "whirl", "dodgem_hum", "dynamo", "slide", "air_rifle", "hoop", "swazzle", "box_land", "box_lock", "crane_motor", "reverse_beep", "sizzle", "squeegee", "tram_gong", "air_doors", "el_joint", "metro_in", "anvil_0", "anvil_1", "anvil_2", "creak", "school_bell", "fire_bell", "pump_stroke", "bees", "hens", "ball", "tread", "hoof", "mill_stones", "old_engine", "roller", "projector"]
const Sound = preload("res://scripts/sounds.gd")


## A player that sits in the scene. How loud it is comes from Main.near(); the engine only
## has to place it left or right of the listener.
static func source(s: AudioStream) -> AudioStreamPlayer3D:
	var p := AudioStreamPlayer3D.new()
	p.stream = s
	p.attenuation_model = AudioStreamPlayer3D.ATTENUATION_DISABLED
	p.attenuation_filter_cutoff_hz = 20500.0
	p.panning_strength = 1.4
	p.max_db = 6.0
	p.bus = "Trains"
	return p


class Voice extends Node:
	const RUN_DB := -6.1
	var train                 # the engine this voice belongs to
	var bank: Dictionary
	var loops := {}
	var level := {}
	var chuffs: Array = []
	var next_chuff := 0
	var beat := 0
	var turn_of := 5.5       # distance for one turn of the driving wheels
	var cocks := 0.0
	var was_moving := false
	var last_vacuum := 21.0
	var echoes: Array = []
	var next_echo := 0

	func _init(t, b: Dictionary) -> void:
		train = t
		turn_of = TAU * t.spec.driver
		bank = b

	func _ready() -> void:
		for id in ["simmer", "jet", "roar", "run_5", "run_10"]:
			loops[id] = _player(bank[id])
			level[id] = FAR
			loops[id].volume_db = FAR
		for i in 6:
			chuffs.append(_player(null))
		for i in 7:
			echoes.append(_player(null))
		beat = _beats()

	func _player(s: AudioStream) -> AudioStreamPlayer3D:
		var p: AudioStreamPlayer3D = Sound.source(s)
		p.position = train.spec.chimney
		train.body.add_child(p)
		return p

	func hush() -> void:
		for id in loops:
			loops[id].stop()
			level[id] = FAR

	func _beats() -> int:
		return floori(train.turned / turn_of * 4.0)

	func _hold(id: String, amount: float, top_db: float, near: float, delta: float, pitch := 1.0, beat_part := 0.0) -> void:
		var want := FAR if amount < 0.004 else top_db + linear_to_db(clampf(amount, 0.0, 1.0)) + near
		level[id] = lerpf(level[id], want, 1.0 - exp(-delta * 9.0))
		var p: AudioStreamPlayer3D = loops[id]
		if level[id] < -52.0:
			p.stop()
			return
		p.volume_db = level[id]
		p.pitch_scale = pitch
		if not p.playing:
			var from := randf() * 2.0
			if beat_part > 0.0:      # come in on the beat
				var one: float = p.stream.get_length() * beat_part
				from = one * (posmod(beat, 8) + fposmod(train.turned / turn_of * 4.0, 1.0))
			p.play(from)

	func run(near: float, delta: float, cover: float, with_us: bool) -> void:
		# From outside, an engine under the hill is muffled and reaches us mostly as echo.
		var outside := near
		if not with_us:
			near -= 15.0 * cover
		var v := absf(train.rim)
		var steam: float = train.effort()
		var rate := v / turn_of * 4.0
		var moving := v > 0.05
		if moving and not was_moving and steam > 0.02:
			cocks = 4.0          # the driver blows the water out of the cylinders on starting
		was_moving = moving
		cocks = maxf(0.0, cocks - delta) if steam > 0.02 else 0.0

		var now := _beats()
		if now != beat:
			beat = now
			if steam > 0.02:
				if rate < 4.6:
					_chuff(rate, steam, near + linear_to_db(maxf(0.05, 1.0 - smoothstep(3.6, 4.6, rate))))
				if cover > 0.05 and (rate < 4.5 or beat % 2 == 0):
					_echo(steam, (near if with_us else outside - 4.0) + linear_to_db(cover))
		var turn: float = train.turned / turn_of * 4.0
		var pulse := pow(0.5 + 0.5 * cos(TAU * (turn - 0.15)), 2.0)

		_hold("simmer", (1.0 if not moving else 0.5) * train.stoked, -25.0, near, delta)
		var blow := 0.0
		if cocks > 0.0:
			blow = (0.25 + 0.75 * pulse) * smoothstep(0.0, 1.0, cocks) * (0.4 + 0.6 * steam)
		var air := clampf((last_vacuum - train.vacuum) / maxf(delta, 0.001) / 17.0, 0.0, 1.0)
		last_vacuum = train.vacuum
		_hold("jet", maxf(blow * 0.6, maxf(0.45 if train.blowing else 0.0, air * 0.16)) if not train.wrecked else train.pressure / 200.0, -11.0, near, delta, 1.25 if train.blowing else 1.0)
		# Up to about four beats a second each is played on the stroke. Above that they come too fast
		# for single sounds, and two recordings of an engine running are played at the pace of the wheels.
		var loud := pow(steam, 0.55) if steam > 0.02 else 0.0
		_hold("run_5", loud * smoothstep(3.6, 4.6, rate) * (1.0 - smoothstep(7.0, 8.6, rate)), RUN_DB, near, delta, clampf(rate / 5.0, 0.6, 1.8), 1.0 / 17.0)
		_hold("run_10", loud * smoothstep(7.0, 8.6, rate), RUN_DB, near, delta, clampf(rate / 10.0, 0.6, 1.7), 1.0 / 34.0)
		_hold("roar", steam * smoothstep(9.0, 20.0, rate), -21.0, near, delta, 0.9 + 0.01 * rate)

	## The same beat coming back off the brickwork.
	func _echo(steam: float, near: float) -> void:
		var p: AudioStreamPlayer3D = echoes[next_echo]
		next_echo = (next_echo + 1) % echoes.size()
		p.stream = bank["echo_%d" % posmod(beat, 4)]
		p.volume_db = near - 26.0 + 9.0 * pow(steam, 0.55)
		p.pitch_scale = randf_range(0.97, 1.03)
		p.play()

	## One stroke's exhaust up the chimney. Four to a turn, each with its own character.
	func _chuff(rate: float, steam: float, near: float) -> void:
		var q := posmod(beat, 4)
		var length := "slow" if rate < 2.0 else "mid"
		var p: AudioStreamPlayer3D = chuffs[next_chuff]
		next_chuff = (next_chuff + 1) % chuffs.size()
		p.stream = bank["chuff_%s_%d" % [length, q]]
		p.volume_db = near - 18.0 + 9.0 * pow(steam, 0.55) + randf_range(-0.8, 0.8)
		p.pitch_scale = lerpf(0.90, 1.04, steam) * randf_range(0.985, 1.015) * train.spec.get("tone", 1.0)
		p.play()


## An oil engine: ticking over, turning fast with little to do, and pulling. Each is heard at the pace the engine is turning.
class Motor extends Voice:
	const AT := 0.5              # how fast it was turning, between slowest and fastest, when the last two were made
	var push := 0.0

	func _init(t, b: Dictionary) -> void:
		super(t, b)

	func _ready() -> void:
		for id in ["idle", "run", "pull", "jet"]:
			loops[id] = _player(bank[id if id == "jet" else "%s_%s" % [train.spec.voice, id]])
			level[id] = FAR
			loops[id].volume_db = FAR

	func run(near: float, delta: float, cover: float, with_us: bool) -> void:
		if not with_us:
			near -= 11.0 * cover
		var slowest: float = train.spec.diesel[0]
		var made: float = lerpf(slowest, train.spec.diesel[1], AT)
		var turns: float = maxf(train.rpm, slowest * 0.45)
		push = lerpf(push, train.effort() if train.changing <= 0.0 else 0.0, 1.0 - exp(-delta * 7.0))
		var alive := smoothstep(0.05, 0.5, train.stoked)
		var fast := smoothstep(0.04, 0.24, train.revs)
		_hold("idle", alive * sqrt(1.0 - fast), -16.0, near, delta, turns / slowest)
		_hold("run", alive * sqrt(fast) * (1.0 - 0.6 * push) * (0.55 + 0.45 * train.revs), -14.0, near, delta, clampf(turns / made, 0.4, 2.0))
		_hold("pull", alive * fast * pow(push, 0.6), -9.0, near, delta, clampf(turns / made, 0.4, 2.0))
		var air := clampf((last_vacuum - train.vacuum) / maxf(delta, 0.001) / 17.0, 0.0, 1.0)
		last_vacuum = train.vacuum
		_hold("jet", air * 0.16, -11.0, near, delta)


var bank := {}
var voices := {}
var loops := {}
var level := {}
var digger: AudioStreamPlayer
var pool: Array = []         # placed in the scene as they are needed
var next := 0
var passed := {}             # vehicle -> rail joints each axle has gone over
const HOLD := 1.05               # where the held part of horn_two begins (tools/diesel.py)
var horn: AudioStreamPlayer3D    # moves to the whistle of whichever engine is blowing
var blower = null
var horn_on := false
var horn_level := 0.0
var horn_time := 0.0
var echoed := false                      # the recorded echo has been set going


func _ready() -> void:
	for id in ["simmer", "jet", "roar", "run_5", "run_10", "rolling", "brakes", "scrape", "whistle_hold", "horn_low", "horn_two", "horn_tail", "saw_cut", "tree_fall", "gardner_idle", "gardner_run", "gardner_pull", "aec_idle", "aec_run", "aec_pull", "clunk", "notch", "chime", "aero", "grind", "band", "telephone", "grip", "drawer_open", "drawer_shut", "digging", "turntable", "rain", "wind", "thunder", "guard_whistle", "door", "pry", "coal", "crate", "splash", "offer", "refuse", "crash", "buffers_0", "buffers_1", "impact_0", "impact_1", "impact_2", "crusher", "stone_pour", "plank_0", "plank_1", "siren", "alphorn", "ship_horn", "reed_horn", "barrow", "milk_pump", "fuel_pump", "fair_organ", "coaster", "shrieks", "theatre", "applause", "fanfare", "fountain", "gong", "oars", "whirl", "dodgem_hum", "dynamo", "slide", "air_rifle", "hoop", "swazzle", "box_land", "box_lock", "crane_motor", "reverse_beep", "sizzle", "squeegee", "tram_gong", "air_doors", "el_joint", "metro_in", "anvil_0", "anvil_1", "anvil_2", "creak", "school_bell", "fire_bell", "pump_stroke", "bees", "hens", "ball", "tread", "hoof", "mill_stones", "old_engine", "roller", "projector"]:
		bank[id] = load(AUDIO + id + ".wav")
	for i in 4:
		for l in ["slow", "mid"]:
			bank["echo_%d" % i] = load(AUDIO + "echo_%d.wav" % i)
			bank["chuff_%s_%d" % [l, i]] = load(AUDIO + "chuff_%s_%d.wav" % [l, i])
	for row in [["press", 3], ["card", 4], ["hammer", 3], ["spade", 3]]:
		for i in row[1]:
			bank["%s_%d" % [row[0], i]] = load(AUDIO + "%s_%d.wav" % [row[0], i])
	for i in 3:
		bank["joint_%d" % i] = load(AUDIO + "joint_%d.wav" % i)
	for id in ["simmer", "jet", "roar", "run_5", "run_10", "rolling", "brakes", "scrape", "digging", "turntable", "rain", "wind", "whistle_hold", "horn_low", "horn_two", "gardner_idle", "gardner_run", "gardner_pull", "aec_idle", "aec_run", "aec_pull", "aero", "grind"]:
		var s: AudioStreamWAV = bank[id]
		s.loop_mode = AudioStreamWAV.LOOP_FORWARD
		s.loop_begin = int(HOLD * s.mix_rate) if id == "horn_two" else 0
		s.loop_end = int(s.get_length() * s.mix_rate)
	for id in ["rolling", "brakes", "scrape", "rain", "wind"]:
		loops[id] = AudioStreamPlayer.new()
		loops[id].stream = bank[id]
		loops[id].bus = "World" if id in PLACES else "Trains"
		add_child(loops[id])
		level[id] = FAR
	digger = AudioStreamPlayer.new()
	digger.stream = bank.digging
	digger.volume_db = -14.0
	digger.bus = "Hands"
	add_child(digger)
	for i in 14:
		pool.append(source(null))
		add_child(pool[i])
	horn = source(bank.whistle_hold)
	add_child(horn)


## Time has stopped: nothing is heard of this engine.
func hush(e) -> void:
	if voices.has(e):
		voices[e].hush()
	for id in loops:
		loops[id].stop()
		level[id] = FAR


func add_engine(e) -> void:
	var v: Voice = Motor.new(e, bank) if e.is_diesel else Voice.new(e, bank)
	voices[e] = v
	add_child(v)


## `near` is how loud things are where the engine stands, in decibels.
func run(e, near: float, delta: float, cover := 0.0, with_us := false) -> void:
	voices[e].run(near, delta, cover, with_us)


## Wheels on rail joints, rumble and brakes, for every vehicle whether hauled or loose.
func run_wheels(railway, near_at: Callable, delta: float) -> void:
	var roll := FAR
	var squeal := FAR
	var fast := 0.0
	for t in railway.trains:
		var v := absf(t.speed)
		if v < 0.05:
			continue
		var here: float = near_at.call(t.cars[t.cars.size() / 2].body.global_position)
		var amount := smoothstep(0.0, 26.0, v)
		here += 5.0 * smoothstep(0.3, 1.0, railway.game.grinding.at(t.place(t.length / 2.0)))      # rough rails roar
		if amount > 0.004 and here - 12.0 + linear_to_db(amount) > roll:
			roll = here - 12.0 + linear_to_db(amount)
			fast = v
		var grip: float = 1.0 - t.vacuum / 21.0
		var bite := smoothstep(0.15, 0.7, grip) * smoothstep(0.2, 3.0, v) * (1.0 - 0.6 * smoothstep(6.0, 20.0, v))
		bite = maxf(bite, 0.5 * smoothstep(15.0, 20.0, v) * (1.0 if t.radius(t.length * 0.5) < 80.0 else 0.0))   # flanges in a curve
		if bite > 0.004:
			squeal = maxf(squeal, here - 23.0 + linear_to_db(bite))
		for c in t.cars:
			var axles: Array = c.spec.axles
			if not passed.has(c):
				passed[c] = axles.map(func(a): return floori((c.rolled + a) / JOINT))
			for i in axles.size():
				var j := floori((c.rolled + axles[i]) / JOINT)
				if j != passed[c][i]:
					passed[c][i] = j
					if v > 0.6:
						_play("joint_%d" % (randi() % 3), near_at.call(c.body.global_position) - 21.0 + 7.0 * smoothstep(1.0, 20.0, v) + (2.0 if c.is_engine else 0.0) + randf_range(-1.5, 1.0), randf_range(0.93, 1.06) * (0.88 if c.is_engine else 1.0), c.body.global_position)
	var scraping := FAR
	for v in railway.vehicles:
		if v.wrecked and not v.body.sleeping and v.body.get_contact_count() > 0:
			var s := smoothstep(0.6, 14.0, v.body.linear_velocity.length())
			if s > 0.01:
				scraping = maxf(scraping, near_at.call(v.body.global_position) - 9.0 + linear_to_db(s))
	_loop("rolling", roll, 0.75 + 0.022 * fast, delta)
	_loop("brakes", squeal, 0.86 + 0.012 * fast, delta)
	_loop("scrape", scraping, 1.0, delta)


func _loop(id: String, want: float, pitch: float, delta: float) -> void:
	level[id] = lerpf(level[id], want, 1.0 - exp(-delta * 9.0))
	var p: AudioStreamPlayer = loops[id]
	if level[id] < -52.0:
		p.stop()
		return
	p.volume_db = level[id]
	p.pitch_scale = pitch
	if not p.playing:
		p.play(randf() * 2.0)


## Play a short sound on the next free player of a small shared pool.
func _play(id: String, db: float, pitch := 1.0, at := Vector3.INF) -> void:
	var p: AudioStreamPlayer3D = pool[next]
	p.global_position = at if at.is_finite() else get_viewport().get_camera_3d().global_position + Vector3.FORWARD * 0.01
	next = (next + 1) % pool.size()
	p.stream = bank[id]
	p.bus = "World" if id in PLACES else "Trains"
	p.volume_db = db
	p.pitch_scale = pitch
	p.play()


## Buffers meeting, then the shock running back through the couplings.
func clash(at: Vector3, near: float, force: float) -> void:
	var db := near - 24.0 + 14.0 * clampf(force / 10.0, 0.0, 1.0)
	_play("buffers_%d" % (randi() % 2), db, randf_range(0.94, 1.05), at)
	for i in 2:
		get_tree().create_timer(0.07 + 0.09 * i).timeout.connect(func(): _play("buffers_%d" % (i % 2), db - 6.0 - 4.0 * i, randf_range(1.0, 1.12), at))


func crash(near: float, force: float, at := Vector3.INF) -> void:
	_play("crash", near - 19.0 + 10.0 * clampf(force / 25.0, 0.0, 1.0), lerpf(1.12, 0.86, clampf(force / 30.0, 0.0, 1.0)), at)


func knock(near: float, force: float, at := Vector3.INF) -> void:
	_play("impact_%d" % (randi() % 3), near - 30.0 + 18.0 * clampf(force / 14.0, 0.0, 1.0), randf_range(0.85, 1.12), at)


func _process(delta: float) -> void:
	var tail: String = blower.spec.get("tail", "") if blower else ""
	var on := horn_on or tail != "" and horn_level > 0.0 and not echoed and horn_time < HOLD      # a two-tone horn always sounds both its notes
	if tail != "" and not on and horn_level > 0.0 and not echoed:
		echoed = true
		var from: Vector3 = blower.body.to_global(blower.spec.whistle)
		_play(tail, get_parent().near(from) - 8.0, 1.0, from)
	horn_level = move_toward(horn_level, 1.0 if on else 0.0, delta * (9.0 if on else 5.0 if tail == "" else 12.0))
	if horn_level <= 0.0:
		horn.stop()
		return
	horn_time += delta
	var note: AudioStream = bank[blower.spec.get("horn", "whistle_hold") if blower else "whistle_hold"]
	if horn.stream != note:
		horn.stream = note
	if not horn.playing:
		horn.play()
	if blower and blower.is_diesel:
		horn.global_position = blower.body.to_global(blower.spec.whistle)
		horn.volume_db = get_parent().near(horn.global_position) - 8.0 + linear_to_db(horn_level)
		horn.pitch_scale = 1.0 if tail != "" else 0.985 + 0.015 * horn_level
		return
	if blower:
		horn.global_position = blower.body.to_global(blower.spec.whistle)
		horn.volume_db = get_parent().near(horn.global_position) - 7.0 + linear_to_db(horn_level)
	horn.pitch_scale = (0.93 + 0.07 * sqrt(horn_level)) * (blower.spec.get("tone", 1.0) if blower else 1.0)   # it scoops up to the note as steam arrives


func whistle(on: bool, e = null) -> void:
	if on and not horn_on and (echoed or horn_level <= 0.0 or horn_time >= HOLD or e != blower):
		horn_time = 0.0
		echoed = false
		horn.stop()
	horn_on = on
	if on:
		blower = e


## A short touch on the whistle, as a crew gives when setting off.
func toot(e) -> void:
	if horn_on:
		return
	whistle(true, e)
	get_tree().create_timer(0.45).timeout.connect(func(): if not get_parent().whistling: horn_on = false)


func chime() -> void:
	_once("chime", -11.0)


# How loud each of the interface's own sounds is, in decibels, and how many takes there are of it.
const TOUCH := {"press": [-15.0, 3], "card": [-13.0, 4], "hammer": [-14.0, 3], "spade": [-12.0, 3], "drawer_open": [-13.0, 0], "drawer_shut": [-13.0, 0],
	"grip": [-17.0, 0], "pry": [-13.0, 0], "offer": [-22.0, 0], "refuse": [-14.0, 0], "splash": [-14.0, 0], "coal": [-16.0, 0]}
var last_take := {}


## A sound made by the player's own hand, so it has no place in the scene.
func touch(id: String) -> void:
	var row: Array = TOUCH[id]
	if row[1] == 0:
		_once(id, row[0])
		return
	var k: int = (last_take.get(id, randi()) + 1 + randi() % (row[1] - 1)) % row[1]   # never the same take twice running
	last_take[id] = k
	_once("%s_%d" % [id, k], row[0])


## Digging goes on for as long as the brush is held down.
func dig(on: bool) -> void:
	if on and not digger.playing:
		digger.play(randf() * 1.5)
	elif not on:
		digger.stop()


## Loading or emptying a wagon.
## Rain on the roofs and wind in the trees, muffled inside the hill.
func weather(rain: float, wind: float, under: bool, delta: float) -> void:
	var less := -16.0 if under else 0.0
	_loop("rain", FAR if rain < 0.01 else -17.0 + linear_to_db(rain) + less, 1.0, delta * 0.4)
	_loop("wind", FAR if wind < 0.01 else -19.0 + linear_to_db(wind) + less, 0.85 + 0.25 * wind, delta * 0.4)


func thunder() -> void:
	_play("thunder", -7.0, randf_range(0.85, 1.1))


## Points moving, out on the line.
func points(at: Vector3, near: float) -> void:
	_play("clunk", near - 16.0, randf_range(0.95, 1.05), at)


## A carriage door slamming.
func door(at: Vector3, near: float) -> void:
	_play("door", near - 20.0, randf_range(0.93, 1.06), at)


## The guard's whistle: the pea kind, sharp and warbling.
func guard(at: Vector3, near: float) -> void:
	_play("guard_whistle", near - 11.4, randf_range(0.98, 1.02), at)


func handle(cargo: String, at: Vector3, near: float) -> void:
	_play("coal" if cargo == "coal" else "crate", near - 13.0, randf_range(0.95, 1.05), at)


func drop(e) -> void:
	if voices.has(e):
		voices[e].queue_free()
		voices.erase(e)
	if blower == e:
		blower = null
		horn_on = false


func forget() -> void:
	for v in voices.values():
		v.queue_free()
	voices.clear()
	passed.clear()
	blower = null
	horn_on = false


func _once(id: String, db: float) -> void:
	var p := AudioStreamPlayer.new()
	p.stream = bank[id]
	p.volume_db = db
	p.pitch_scale = randf_range(0.95, 1.05)
	p.bus = "World" if id in PLACES else "Hands"
	p.finished.connect(p.queue_free)
	add_child(p)
	p.play()


func clunk() -> void:
	_once("clunk", -9.0)


func notch() -> void:
	_once("notch", -14.0)
