extends Node
## Procedural sound effects. Every sound is synthesized at startup into an
## AudioStreamWAV, so the project ships without audio files.
## Swap any entry in `_streams` for a real recording later.

const RATE := 22050

var _streams := {}
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_rng.seed = 1337
	_build_all()


func has(name: String) -> bool:
	return _streams.has(name)


func get_stream(name: String) -> AudioStream:
	return _streams.get(name)


## Plays a non-positional sound (UI, heartbeat, stingers).
func play(name: String, volume_db := 0.0, pitch := 1.0) -> AudioStreamPlayer:
	if not _streams.has(name):
		return null
	var p := AudioStreamPlayer.new()
	p.stream = _streams[name]
	p.volume_db = volume_db
	p.pitch_scale = pitch
	add_child(p)
	p.play()
	p.finished.connect(p.queue_free)
	return p


## Plays a sound in the world at `pos`.
func play_3d(name: String, pos: Vector3, volume_db := 0.0, pitch := 1.0, max_distance := 60.0) -> void:
	var scene := get_tree().current_scene
	if not _streams.has(name) or not (scene is Node3D):
		play(name, volume_db - 6.0, pitch)
		return
	var p := AudioStreamPlayer3D.new()
	p.stream = _streams[name]
	p.volume_db = volume_db
	p.pitch_scale = pitch
	p.unit_size = 6.0
	p.max_distance = max_distance
	scene.add_child(p)
	p.global_position = pos
	p.play()
	p.finished.connect(p.queue_free)


## Creates a looping player owned by `parent` (3D if parent is a Node3D).
func make_loop(name: String, parent: Node, volume_db := 0.0) -> Node:
	var p: Node
	if parent is Node3D:
		var p3 := AudioStreamPlayer3D.new()
		p3.unit_size = 6.0
		p3.max_distance = 70.0
		p3.volume_db = volume_db
		p3.stream = _streams.get(name)
		p = p3
	else:
		var p2 := AudioStreamPlayer.new()
		p2.volume_db = volume_db
		p2.stream = _streams.get(name)
		p = p2
	parent.add_child(p)
	return p


# --- synthesis -------------------------------------------------------------

func _build_all() -> void:
	_streams["step"] = _wav(_step())
	_streams["drop"] = _wav(_drop())
	_streams["pickup"] = _wav(_pickup())
	_streams["twig"] = _wav(_twig())
	_streams["cans"] = _wav(_cans())
	_streams["creak"] = _wav(_creak())
	_streams["heartbeat"] = _wav(_heartbeat())
	_streams["hum"] = _wav(_hum())
	_streams["stinger"] = _wav(_stinger())
	_streams["caught"] = _wav(_caught())
	_streams["flare"] = _wav(_flare())
	_streams["stun"] = _wav(_stun())
	_streams["engine"] = _wav(_engine(), true)
	_streams["radio"] = _wav(_radio(), true)
	_streams["ritual"] = _wav(_ritual(), true)
	_streams["ambient"] = _wav(_ambient(), true)
	_streams["win"] = _wav(_win())
	_streams["fix"] = _wav(_fix())
	_streams["thunder"] = _wav(_thunder())
	_streams["breath"] = _wav(_breath())
	_streams["click"] = _wav(_click())
	_streams["leaf"] = _wav(_leaf())
	_streams["roar"] = _wav(_roar())


func _wav(samples: PackedFloat32Array, loop := false) -> AudioStreamWAV:
	var data := PackedByteArray()
	data.resize(samples.size() * 2)
	for i in samples.size():
		data.encode_s16(i * 2, int(clampf(samples[i], -1.0, 1.0) * 32000.0))
	var s := AudioStreamWAV.new()
	s.format = AudioStreamWAV.FORMAT_16_BITS
	s.mix_rate = RATE
	s.stereo = false
	s.data = data
	if loop:
		s.loop_mode = AudioStreamWAV.LOOP_FORWARD
		s.loop_begin = 0
		s.loop_end = samples.size()
	return s


func _buf(seconds: float) -> PackedFloat32Array:
	var b := PackedFloat32Array()
	b.resize(int(seconds * RATE))
	return b


func _noise() -> float:
	return _rng.randf_range(-1.0, 1.0)


func _step() -> PackedFloat32Array:
	var b := _buf(0.09)
	var lp := 0.0
	for i in b.size():
		var t := float(i) / RATE
		lp = lerpf(lp, _noise(), 0.25)
		b[i] = lp * exp(-t * 45.0) * 0.9
	return b


func _drop() -> PackedFloat32Array:
	var b := _buf(0.4)
	for i in b.size():
		var t := float(i) / RATE
		var thump := sin(TAU * 85.0 * t) * exp(-t * 12.0)
		var clank := sin(TAU * 1250.0 * t) * exp(-t * 25.0) * 0.3
		b[i] = (thump + clank + _noise() * exp(-t * 40.0) * 0.5) * 0.8
	return b


func _pickup() -> PackedFloat32Array:
	var b := _buf(0.08)
	for i in b.size():
		var t := float(i) / RATE
		b[i] = sin(TAU * 700.0 * t) * exp(-t * 60.0) * 0.4
	return b


func _twig() -> PackedFloat32Array:
	var b := _buf(0.18)
	for i in b.size():
		var t := float(i) / RATE
		var crack := 1.0 if (i % 900) < 60 else 0.2
		b[i] = _noise() * exp(-t * 22.0) * crack
	return b


func _cans() -> PackedFloat32Array:
	var b := _buf(0.9)
	for hit: float in [0.0, 0.13, 0.27, 0.44]:
		var f := _rng.randf_range(900.0, 1500.0)
		for i in range(int(hit * RATE), b.size()):
			var t := float(i) / RATE - hit
			var v := (sin(TAU * f * t) + 0.6 * sin(TAU * f * 1.51 * t) + 0.4 * sin(TAU * f * 2.37 * t)) * exp(-t * 14.0)
			b[i] += v * 0.25
	return b


func _creak() -> PackedFloat32Array:
	var b := _buf(0.7)
	var phase := 0.0
	for i in b.size():
		var t := float(i) / RATE
		var f := 140.0 + 60.0 * sin(t * 9.0) + 30.0 * t
		phase += f / RATE
		var saw := fmod(phase, 1.0) * 2.0 - 1.0
		b[i] = saw * sin(PI * t / 0.7) * 0.35
	return b


func _heartbeat() -> PackedFloat32Array:
	var b := _buf(0.6)
	for start: float in [0.0, 0.2]:
		for i in range(int(start * RATE), b.size()):
			var t := float(i) / RATE - start
			b[i] += sin(TAU * 52.0 * t) * exp(-t * 16.0) * (0.9 if start == 0.0 else 0.6)
	return b


func _hum() -> PackedFloat32Array:
	var notes := [196.0, 185.0, 207.6, 174.6]
	var b := _buf(2.4)
	var phase := 0.0
	for i in b.size():
		var t := float(i) / RATE
		var n: float = notes[mini(int(t / 0.6), notes.size() - 1)]
		var f := n * (1.0 + 0.012 * sin(TAU * 5.5 * t))
		phase += f / RATE
		var v := sin(TAU * phase) + 0.45 * sin(TAU * phase * 2.0) + 0.2 * sin(TAU * phase * 3.0)
		var env := clampf(t * 4.0, 0.0, 1.0) * clampf((2.4 - t) * 3.0, 0.0, 1.0)
		b[i] = v * env * 0.28
	return b


func _stinger() -> PackedFloat32Array:
	var b := _buf(1.6)
	var freqs := [110.0, 116.5, 164.8, 174.6, 233.1]
	for i in b.size():
		var t := float(i) / RATE
		var v := 0.0
		for f: float in freqs:
			v += fmod(t * f, 1.0) * 2.0 - 1.0
		var env := exp(-t * 1.6)
		b[i] = (v / freqs.size() * 0.8 + _noise() * exp(-t * 10.0) * 0.4) * env
	return b


func _caught() -> PackedFloat32Array:
	var b := _buf(1.2)
	var phase := 0.0
	for i in b.size():
		var t := float(i) / RATE
		phase += (900.0 - 600.0 * t) / RATE
		var scream := sin(TAU * phase) * 0.5 + (fmod(phase * 1.03, 1.0) - 0.5) * 0.5
		b[i] = (scream + _noise() * 0.5) * exp(-t * 1.8) * 0.8
	return b


func _flare() -> PackedFloat32Array:
	var b := _buf(0.7)
	var lp := 0.0
	for i in b.size():
		var t := float(i) / RATE
		lp = lerpf(lp, _noise(), 0.05 + t * 0.5)
		b[i] = lp * (1.0 - t / 0.7) * 1.4 + sin(TAU * 60.0 * t) * exp(-t * 20.0) * 0.6
	return b


func _stun() -> PackedFloat32Array:
	var b := _buf(1.0)
	var phase := 0.0
	for i in b.size():
		var t := float(i) / RATE
		phase += (220.0 - 140.0 * t) / RATE
		b[i] = (sin(TAU * phase) + 0.5 * sin(TAU * phase * 1.5)) * exp(-t * 2.5) * 0.45
	return b


func _engine() -> PackedFloat32Array:
	var b := _buf(1.0)
	var lp := 0.0
	for i in b.size():
		var t := float(i) / RATE
		var pulse := 1.0 if fmod(t * 24.0, 1.0) < 0.35 else -0.6
		lp = lerpf(lp, pulse + _noise() * 0.4, 0.08)
		b[i] = lp * 0.6
	return b


func _radio() -> PackedFloat32Array:
	var b := _buf(1.5)
	var hp := 0.0
	var prev := 0.0
	for i in b.size():
		var t := float(i) / RATE
		var n := _noise()
		hp = 0.9 * (hp + n - prev)
		prev = n
		var beep := sin(TAU * 1000.0 * t) * 0.25 if fmod(t, 0.75) < 0.12 else 0.0
		b[i] = hp * 0.22 * (0.6 + 0.4 * sin(TAU * 2.0 * t)) + beep
	return b


func _ritual() -> PackedFloat32Array:
	var b := _buf(2.0)
	for i in b.size():
		var t := float(i) / RATE
		var drone := sin(TAU * 55.0 * t) + 0.7 * sin(TAU * 82.5 * t) + 0.3 * sin(TAU * 110.0 * t)
		var shimmer := (sin(TAU * 880.0 * t) + sin(TAU * 1318.5 * t)) * (0.5 + 0.5 * sin(TAU * 3.0 * t))
		b[i] = drone * 0.22 + shimmer * 0.06
	return b


func _ambient() -> PackedFloat32Array:
	var b := _buf(4.0)
	var lp := 0.0
	for i in b.size():
		var t := float(i) / RATE
		lp = lerpf(lp, _noise(), 0.02)
		var waves := 0.55 + 0.45 * sin(TAU * t / 4.0)
		b[i] = lp * 1.6 * waves
	return b


func _win() -> PackedFloat32Array:
	var b := _buf(2.5)
	var freqs := [261.6, 329.6, 392.0, 523.3]
	for i in b.size():
		var t := float(i) / RATE
		var v := 0.0
		for f: float in freqs:
			v += sin(TAU * f * t)
		b[i] = v / freqs.size() * clampf(t * 2.0, 0.0, 1.0) * exp(-t * 0.8) * 0.6
	return b


func _fix() -> PackedFloat32Array:
	var b := _buf(0.5)
	for hit: float in [0.0, 0.18, 0.33]:
		for i in range(int(hit * RATE), b.size()):
			var t := float(i) / RATE - hit
			b[i] += (sin(TAU * 420.0 * t) * 0.5 + _noise() * 0.5) * exp(-t * 35.0) * 0.6
	return b


func _thunder() -> PackedFloat32Array:
	var b := _buf(3.0)
	var lp := 0.0
	var lp2 := 0.0
	for i in b.size():
		var t := float(i) / RATE
		var crack := _noise() * exp(-t * 9.0)
		lp = lerpf(lp, _noise(), 0.02)
		lp2 = lerpf(lp2, lp, 0.05)
		var rumble := lp2 * 9.0 * exp(-t * 0.9) * (0.7 + 0.3 * sin(t * 11.0))
		b[i] = clampf(crack * 0.7 + rumble, -1.0, 1.0)
	return b


func _breath() -> PackedFloat32Array:
	var b := _buf(2.4)
	var lp := 0.0
	for i in b.size():
		var t := float(i) / RATE
		lp = lerpf(lp, _noise(), 0.12)
		var env := maxf(0.0, sin(PI * fmod(t, 1.2) / 1.2)) * (1.0 if fmod(t, 1.2) < 0.7 else 0.5)
		b[i] = lp * env * 0.9
	return b


func _click() -> PackedFloat32Array:
	var b := _buf(0.06)
	for i in b.size():
		var t := float(i) / RATE
		b[i] = (_noise() * 0.6 + sin(TAU * 2400.0 * t) * 0.4) * exp(-t * 120.0)
	return b


func _leaf() -> PackedFloat32Array:
	var b := _buf(1.6)
	var lp := 0.0
	for i in b.size():
		var t := float(i) / RATE
		lp = lerpf(lp, _noise(), 0.3)
		var rustle := lp * exp(-t * 6.0) * 0.6
		var chime := (sin(TAU * 1318.5 * t) + sin(TAU * 1975.5 * t) * 0.6) * exp(-t * 2.2) * clampf(t * 8.0, 0.0, 1.0) * 0.25
		b[i] = rustle + chime
	return b


func _roar() -> PackedFloat32Array:
	var b := _buf(1.8)
	var phase := 0.0
	var lp := 0.0
	for i in b.size():
		var t := float(i) / RATE
		phase += (95.0 + 30.0 * sin(t * 7.0) - 25.0 * t) / RATE
		var saw := fmod(phase, 1.0) * 2.0 - 1.0
		lp = lerpf(lp, saw + _noise() * 0.5, 0.25)
		var env := clampf(t * 6.0, 0.0, 1.0) * exp(-t * 1.1)
		b[i] = lp * env * 0.9
	return b
