extends Node
## Sound effects. Every sound is synthesized at startup into an
## AudioStreamWAV; the richer rendered versions in assets/audio/sfx/*.ogg
## (tools/audio/make_sfx.py: 44.1 kHz stereo, convolution reverb, ambience
## beds, tension music, footsteps per surface) replace them when present.
##
## Buses: SFX (with a reverb for the tunnels and a low-pass for when you
## are hiding), Ambience, Music (the tension drone and the chase loop) and
## Voice.
## The narrator's lines are pre-rendered (tools/audio/make_voice.py) into
## assets/audio/voice/<id>.ogg and played with voice().

const RATE := 22050
const VOICE_DIR := "res://assets/audio/voice/"
## Narrator lines (the subtitles; the .ogg files say the same thing).
const VOICE := {
	"intro_storm": "For three nights, the storm followed you.",
	"intro_strike": "Then the sky split your mast in two.",
	"intro_sea": "And the sea... finally gave up on you.",
	"intro_alive": "Still alive.",
	"intro_hum": "Someone is humming. Somewhere in the trees.",
	"intro_boat": "The hull is holed. The old motor is dry. But she could float again.",
	"intro_torch": "A flashlight.",
	"intro_title": "Five days. Find a way off this island... before he finds you.",
	"end_boat": "The engine coughs, catches, and roars. You don't look back. Behind you, across the water, someone is still humming.",
	"end_radio": "Searchlights cut through the black. Hands pull you up, into the wind and the noise. Below, a figure in a bone mask watches you go.",
	"end_aliens": "The stones sing, and the sky answers. You rise into the light. Whatever came for you... it was not human.",
	"end_fate": "The leaf burns gold. A fishing boat's lamp sweeps the beach, and finds you. You never learn why the island let you go.",
	"end_doom": "The leaf turned black in your hand. You never heard him coming.",
	"end_gameover": "Five days. Five chances. The fire is lit... and he is humming.",
	"faint": "Your legs give way. The black closes in.",
	"end_raft": "The breakers let you go, and the tarp fills with wind. On the beach, a shape wades into the surf after you... and stops.",
	"end_beacon": "The old light burns again. A ship's boat grinds onto the sand, and strong hands pull you aboard. Behind you, the lamp gutters out... and the humming starts again.",
}

const SFX_DIR := "res://assets/audio/sfx/"
## Rendered sounds that loop.
const LOOPS := ["ambient", "sewer", "wind", "drone", "chase", "engine", "radio", "ritual", "fire", "rotor", "ufo", "pour"]
const SURFACES := ["sand", "grass", "wood", "metal", "water", "concrete"]

var _streams := {}
var _reverb: AudioEffectReverb
var _muffle: AudioEffectLowPassFilter
var _drone: AudioStreamPlayer
var _chase: AudioStreamPlayer
var _tension := 0.0
var _chasing := false
var _rng := RandomNumberGenerator.new()
var _voice: AudioStreamPlayer


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_rng.seed = 1337
	_build_all()
	_load_rendered()
	_setup_buses()


## Swaps in the rendered .ogg sounds (they outrank the synthesized ones).
func _load_rendered() -> void:
	var names: Array = _streams.keys() + ["sewer", "wind", "drone", "chase", "jumpscare", "grunt", "sniff",
		"cave_step", "whisper", "squeak", "scrape", "beep", "flash_dead", "monster_breath"]
	for k: String in SURFACES:
		for i in 4:
			names.append("step_%s_%d" % [k, i])
	for n: String in names:
		var path := SFX_DIR + n + ".ogg"
		if not ResourceLoader.exists(path):
			continue
		var st := load(path) as AudioStreamOggVorbis
		if st == null:
			continue
		st.loop = n in LOOPS
		_streams[n] = st


func _setup_buses() -> void:
	for b: String in ["SFX", "Ambience", "Music", "Voice"]:
		if AudioServer.get_bus_index(b) == -1:
			AudioServer.add_bus()
			var i := AudioServer.bus_count - 1
			AudioServer.set_bus_name(i, b)
			AudioServer.set_bus_send(i, "Master")
	var sfx := AudioServer.get_bus_index("SFX")
	_reverb = AudioEffectReverb.new()
	_reverb.room_size = 0.85
	_reverb.damping = 0.4
	_reverb.wet = 0.0
	_reverb.dry = 1.0
	AudioServer.add_bus_effect(sfx, _reverb)
	_muffle = AudioEffectLowPassFilter.new()
	_muffle.cutoff_hz = 20000.0
	AudioServer.add_bus_effect(sfx, _muffle)
	AudioServer.set_bus_volume_db(AudioServer.get_bus_index("Music"), -3.0)


## Down in the tunnels every sound rings off the brick.
func set_underground(on: bool) -> void:
	if _reverb:
		create_tween().tween_property(_reverb, "wet", 0.32 if on else 0.0, 1.0)


## Hiding (in a locker, a barrel, under a bed): the world goes muffled.
func set_muffled(on: bool) -> void:
	if _muffle:
		create_tween().tween_property(_muffle, "cutoff_hz", 900.0 if on else 20000.0, 0.4)


## Tension music: a low drone that swells as he gets closer (0..1), and
## the drum loop while he is chasing you.
func set_tension(amount: float, chasing: bool) -> void:
	if not _streams.has("drone"):
		return
	if _drone == null:
		_drone = _music("drone")
		_chase = _music("chase")
	_tension = amount
	_drone.volume_db = lerpf(-40.0, -9.0, clampf(amount, 0.0, 1.0)) if amount > 0.02 else -60.0
	if chasing != _chasing:
		_chasing = chasing
		var tw := create_tween()
		tw.tween_property(_chase, "volume_db", -6.0 if chasing else -60.0, 0.4 if chasing else 2.5)


func stop_music() -> void:
	set_underground(false)
	set_muffled(false)
	if _drone:
		_drone.volume_db = -60.0
		_chase.volume_db = -60.0
		_chasing = false


func _music(name: String) -> AudioStreamPlayer:
	var p := AudioStreamPlayer.new()
	p.stream = _streams.get(name)
	p.bus = "Music"
	p.volume_db = -60.0
	add_child(p)
	p.play()
	return p


## A footstep on `surface` (sand, grass, wood, metal, water, concrete).
func step(surface: String, volume_db := 0.0, pitch := 1.0) -> void:
	var n := "step_%s_%d" % [surface, _rng.randi_range(0, 3)]
	play(n if _streams.has(n) else "step", volume_db, pitch)


func has(name: String) -> bool:
	return _streams.has(name)


func get_stream(name: String) -> AudioStream:
	return _streams.get(name)


## Plays a narrator line and returns how long it lasts (0 if the file is
## missing). A new line cuts off the previous one.
func voice(id: String, volume_db := 1.0) -> float:
	var path: String = VOICE_DIR + id + ".ogg"
	if not ResourceLoader.exists(path):
		return 0.0
	var stream := load(path) as AudioStream
	if stream == null:
		return 0.0
	if _voice == null:
		_voice = AudioStreamPlayer.new()
		_voice.bus = "Voice"
		add_child(_voice)
	_voice.stream = stream
	_voice.volume_db = volume_db
	_voice.play()
	return stream.get_length()


func stop_voice() -> void:
	if _voice:
		_voice.stop()


func voice_text(id: String) -> String:
	return VOICE.get(id, "")


## Plays a non-positional sound (UI, heartbeat, stingers).
func play(name: String, volume_db := 0.0, pitch := 1.0) -> AudioStreamPlayer:
	if not _streams.has(name):
		return null
	var p := AudioStreamPlayer.new()
	p.stream = _streams[name]
	p.volume_db = volume_db
	p.pitch_scale = pitch
	p.bus = "SFX"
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
	p.bus = "SFX"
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
		p3.bus = "SFX"
		p = p3
	else:
		var p2 := AudioStreamPlayer.new()
		p2.volume_db = volume_db
		p2.stream = _streams.get(name)
		p2.bus = "Ambience" if name in ["ambient", "sewer", "wind"] else "SFX"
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
	_streams["fire"] = _wav(_fire(), true)
	_streams["rotor"] = _wav(_rotor(), true)
	_streams["ufo"] = _wav(_ufo(), true)
	_streams["motor_pull"] = _wav(_motor_pull())
	_streams["growl"] = _wav(_growl())
	_streams["eat"] = _wav(_eat())
	_streams["hurt"] = _wav(_hurt())
	_streams["splash"] = _wav(_splash())
	_streams["flare_pop"] = _wav(_flare_pop())
	_streams["pour"] = _wav(_pour(), true)
	_streams["hammer_hit"] = _wav(_hammer_hit())
	_streams["chop"] = _wav(_chop())
	_streams["flick"] = _wav(_flick())
	_streams["zap"] = _wav(_zap())
	_streams["chalk"] = _wav(_chalk(), true)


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


## Campfire: a low roar with random crackles and pops.
func _fire() -> PackedFloat32Array:
	var b := _buf(2.0)
	var lp := 0.0
	for i in b.size():
		lp = lerpf(lp, _noise(), 0.03)
		b[i] = lp * 0.8
	for k in 46:
		var at := _rng.randi_range(0, b.size() - 600)
		var amp := _rng.randf_range(0.15, 0.75)
		var n := _rng.randi_range(30, 500)
		for j in n:
			b[at + j] += _noise() * amp * exp(-float(j) / (n * 0.2))
	return b


## Helicopter rotor: 11 blade thumps a second over a turbine whine.
func _rotor() -> PackedFloat32Array:
	var b := _buf(1.0)
	var lp := 0.0
	for i in b.size():
		var t := float(i) / RATE
		lp = lerpf(lp, _noise(), 0.12)
		var ph := fmod(t * 11.0, 1.0)
		var thump := exp(-ph * 8.0)
		b[i] = lp * thump * 1.3 + sin(TAU * 55.0 * t) * thump * 0.35 + sin(TAU * 660.0 * t) * 0.025
	return b


## Alien craft: a deep pulsing drone and a wavering, theremin-like tone.
func _ufo() -> PackedFloat32Array:
	var b := _buf(2.0)
	var phase := 0.0
	for i in b.size():
		var t := float(i) / RATE
		phase += (600.0 + 90.0 * sin(TAU * 0.5 * t)) / RATE
		var drone := (sin(TAU * 70.0 * t) + 0.6 * sin(TAU * 105.0 * t)) * (0.7 + 0.3 * sin(TAU * 4.0 * t))
		b[i] = drone * 0.28 + sin(TAU * phase) * 0.12 + sin(TAU * phase * 2.01) * 0.03
	return b


## Starter cord: a zip of rope and a few sputters.
func _motor_pull() -> PackedFloat32Array:
	var b := _buf(1.3)
	var lp := 0.0
	for i in b.size():
		var t := float(i) / RATE
		if t < 0.35:
			lp = lerpf(lp, _noise(), 0.2 + t)
			b[i] = lp * sin(PI * t / 0.35) * 0.7
	for at: float in [0.45, 0.7, 0.85, 1.05]:
		for i in range(int(at * RATE), mini(b.size(), int((at + 0.12) * RATE))):
			var t := float(i) / RATE - at
			lp = lerpf(lp, (1.0 if fmod(t * 30.0, 1.0) < 0.4 else -0.6) + _noise() * 0.5, 0.1)
			b[i] += lp * exp(-t * 18.0) * 0.8
	return b


## Empty stomach: a low, bubbling gurgle.
func _growl() -> PackedFloat32Array:
	var b := _buf(1.5)
	var phase := 0.0
	var lp := 0.0
	for i in b.size():
		var t := float(i) / RATE
		phase += (95.0 + 40.0 * sin(t * 9.0) + 25.0 * sin(t * 23.0)) / RATE
		lp = lerpf(lp, _noise(), 0.05)
		var env := sin(PI * t / 1.5) * (0.6 + 0.4 * sin(t * 31.0))
		b[i] = (sin(TAU * phase) * 0.6 + lp * 2.0) * env * 0.5
	return b


## Eating: three wet crunches.
func _eat() -> PackedFloat32Array:
	var b := _buf(0.9)
	for hit: float in [0.0, 0.3, 0.6]:
		var lp := 0.0
		for i in range(int(hit * RATE), mini(b.size(), int((hit + 0.2) * RATE))):
			var t := float(i) / RATE - hit
			lp = lerpf(lp, _noise(), 0.5)
			b[i] += lp * exp(-t * 22.0) * 0.8
	return b


## Taking damage: a dull thud and a pained exhale.
func _hurt() -> PackedFloat32Array:
	var b := _buf(0.6)
	var phase := 0.0
	var lp := 0.0
	for i in b.size():
		var t := float(i) / RATE
		phase += (150.0 - 70.0 * t) / RATE
		lp = lerpf(lp, _noise(), 0.15)
		b[i] = sin(TAU * phase) * exp(-t * 6.0) * 0.5 + lp * exp(-t * 4.0) * 0.6 + sin(TAU * 60.0 * t) * exp(-t * 25.0) * 0.6
	return b


## A boat sliding into the water.
func _splash() -> PackedFloat32Array:
	var b := _buf(1.6)
	var lp := 0.0
	for i in b.size():
		var t := float(i) / RATE
		lp = lerpf(lp, _noise(), 0.35)
		b[i] = lp * (exp(-t * 3.0) * clampf(t * 20.0, 0.0, 1.0)) * 0.7
	return b


## A flare bursting: a sharp pop and a crackling fizz.
func _flare_pop() -> PackedFloat32Array:
	var b := _buf(1.4)
	var lp := 0.0
	for i in b.size():
		var t := float(i) / RATE
		var pop := _noise() * exp(-t * 30.0) * 0.9 + sin(TAU * 90.0 * t) * exp(-t * 18.0) * 0.6
		lp = lerpf(lp, _noise(), 0.6)
		var fizz := lp * exp(-t * 2.2) * 0.35 * (0.6 + 0.4 * sin(t * 90.0))
		b[i] = pop + fizz
	return b


## Liquid glugging out of a can (loops).
func _pour() -> PackedFloat32Array:
	var b := _buf(1.0)
	var lp := 0.0
	for i in b.size():
		var t := float(i) / RATE
		lp = lerpf(lp, _noise(), 0.18)
		var glug := maxf(0.0, sin(TAU * 5.0 * t)) ** 3
		var bubble := sin(TAU * (180.0 + 90.0 * glug) * t) * glug * 0.25
		b[i] = lp * (0.35 + 0.4 * glug) + bubble
	return b


## Chalk on brick: a dry hiss that catches on every grain.
func _chalk() -> PackedFloat32Array:
	var b := _buf(0.7)
	var lp := 0.0
	var grit := 0.5
	for i in b.size():
		var n := _noise()
		lp = lerpf(lp, n, 0.35)
		if i % 90 == 0:
			grit = lerpf(grit, _rng.randf_range(0.25, 1.0), 0.6)
		b[i] = (n - lp) * grit * 0.7
	return b


## One hammer blow on wood: a knock and a short metallic ring.
func _hammer_hit() -> PackedFloat32Array:
	var b := _buf(0.35)
	for i in b.size():
		var t := float(i) / RATE
		b[i] = (_noise() * 0.6 * exp(-t * 60.0) + sin(TAU * 140.0 * t) * 0.7 * exp(-t * 30.0)
			+ sin(TAU * 1850.0 * t) * 0.18 * exp(-t * 14.0))
	return b


## A blade biting into a bamboo stalk.
func _chop() -> PackedFloat32Array:
	var b := _buf(0.3)
	var lp := 0.0
	for i in b.size():
		var t := float(i) / RATE
		lp = lerpf(lp, _noise(), 0.7)
		b[i] = lp * exp(-t * 35.0) * 0.9 + sin(TAU * 420.0 * t) * exp(-t * 40.0) * 0.4
	return b


## A petrol lighter: the wheel scratch, then the soft whoomph of the flame.
func _flick() -> PackedFloat32Array:
	var b := _buf(0.6)
	var lp := 0.0
	for i in b.size():
		var t := float(i) / RATE
		var scratch := _noise() * 0.5 * exp(-t * 50.0)
		lp = lerpf(lp, _noise(), 0.05)
		var flame := lp * 2.5 * clampf((t - 0.08) * 20.0, 0.0, 1.0) * exp(-(t - 0.08) * 4.0)
		b[i] = scratch + flame
	return b


## Electricity: a crackling buzz (lightning hitting the mast).
func _zap() -> PackedFloat32Array:
	var b := _buf(1.2)
	for i in b.size():
		var t := float(i) / RATE
		var buzz := (1.0 if fmod(t * 120.0, 1.0) < 0.5 else -1.0) * 0.25
		var crackle := _noise() * (0.6 if _rng.randf() < 0.08 else 0.15)
		b[i] = (buzz + crackle) * exp(-t * 2.5)
	return b
