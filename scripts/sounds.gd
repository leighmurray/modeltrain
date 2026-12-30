extends Node
## Every sound is synthesised at start-up, so there are no audio files to ship.

const RATE := 22050
var chuffs: Array = []
var whistle: AudioStreamPlayer
var clack: AudioStreamPlayer
var next := 0


func _ready() -> void:
	var exhaust := _wav(0.34, func(t, n): return n * exp(-t * 11.0) * minf(t * 160.0, 1.0) * 0.9)
	for i in 4:
		chuffs.append(_player(exhaust, -13.0))
	whistle = _player(_wav(1.5, func(t, n):
		var v := 0.0
		for f in [587.0, 739.0, 880.0]:
			v += sin(TAU * f * t * (1.0 - 0.012 * exp(-t * 14.0)) + 0.25 * sin(TAU * 6.0 * t))
		return (v * 0.22 + n * 0.16) * minf(t * 18.0, 1.0) * clampf((1.5 - t) * 3.0, 0.0, 1.0)), -9.0)
	clack = _player(_wav(0.09, func(t, n): return (n * 0.5 + sin(TAU * 210.0 * t)) * exp(-t * 70.0) * 0.5), -22.0)


func _player(s: AudioStream, db: float) -> AudioStreamPlayer:
	var p := AudioStreamPlayer.new()
	p.stream = s
	p.volume_db = db
	add_child(p)
	return p


func _wav(secs: float, f: Callable) -> AudioStreamWAV:
	var data := PackedByteArray()
	var n := int(secs * RATE)
	data.resize(n * 2)
	var low := 0.0
	for i in n:
		low = lerpf(low, randf_range(-1.0, 1.0), 0.34)
		data.encode_s16(i * 2, int(clampf(f.call(float(i) / RATE, low * 1.6), -1.0, 1.0) * 32000.0))
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = RATE
	w.data = data
	return w


func chuff(effort: float, speed: float) -> void:
	var p: AudioStreamPlayer = chuffs[next]
	next = (next + 1) % chuffs.size()
	p.volume_db = lerpf(-27.0, -9.0, effort)
	p.pitch_scale = randf_range(0.92, 1.06) * lerpf(0.8, 1.35, clampf(speed / 30.0, 0.0, 1.0))
	p.play()
