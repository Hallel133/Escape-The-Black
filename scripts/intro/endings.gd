class_name EndingCutscene
extends Node3D
## How every ending plays out, narrated and skippable (any key or tap).
## In the escapes you really go: you walk to the vehicle, get in, and ride
## it in first person (look around freely) while it moves through the world;
## a smooth outside shot follows it away before the victory screen.
##   boat     - you climb into the wreck you fixed; she slides into the sea,
##              rights herself and motors out (a bar shows the open sea);
##              he runs onto the beach and roars after you
##   radio    - the rescue helicopter comes in over the sea and lands on the
##              radio hill (or hovers and winches you up if you are far
##              away); you climb in, it lifts off, banks and flies away
##   aliens   - the saucer comes down over you, its beam takes you and
##              carries you up into it, and it streaks away with you
##   raft     - still on the raft, past the breakers and out to sea while he
##              wades in after you and stops
##   beacon   - a fishing boat answers the light; you wade out and climb
##              aboard, and it takes you away
##   fate     - the leaf bursts into gold; on the beach a fishing boat comes
##              for you
##   doom     - he drags you away into the dark (cutscene)
##   unmask   - caught on the last day: he crouches over you and takes off
##              his mask
##   gameover - day five is over: his fire, his humming (cutscene)

signal finished

const ENDINGS := ["boat", "radio", "aliens", "raft", "beacon", "fate", "doom", "unmask", "gameover"]
## The endings you ride out in first person.
const RIDES := ["boat", "radio", "aliens", "raft", "beacon", "fate"]
## Seats (in each vehicle's own space): the helicopter's open doorway (you
## sit on the sill, legs out, the way rescue crews do), the fishing boat's
## foredeck.
const HELI_SEAT := Vector3(1.3, 0.55, -0.2)
const BOAT_SEAT := Vector3(0.3, 1.4, 1.2)

var main: Node3D
var island: Island
var player: Player
var hud: Hud
var caveman: Caveman
var cam: Camera3D
var skipped := false
var _done := false
var _tweens: Array[Tween] = []
var _spinners: Array = []  # [node, axis, speed]
var _follow: Node3D
var _follow_offset := Transform3D.IDENTITY
var _bob: Array = []  # [node, base_y, amount]
var _clock := 0.0
## Keys held from running for your life don't skip the first seconds.
var _no_skip := 0.0
## The vehicle you ride in this ending (tests check you stay on it).
var vehicle: Node3D
var _chase_node: Node3D
var _chase_offset := Vector3.ZERO
var _progress: Array = []  # [node, from, to] for the ride bar


func setup(game: Node3D) -> EndingCutscene:
	main = game
	island = game.island
	player = game.player
	hud = game.hud
	caveman = game.caveman
	return self


func play(ending: String) -> void:
	cam = Camera3D.new()
	cam.fov = 60.0
	cam.far = 400.0
	add_child(cam)
	hud.hide_card()
	hud.fade(0.0, 0.8)
	caveman.enabled = false
	if ending in RIDES:
		# First person: your own eyes, the gameplay HUD out of the way.
		player.camera.make_current()
		hud.set_ride(true)
	else:
		cam.make_current()
		hud.set_cinematic(true)
	match ending:
		"boat":
			await _boat()
		"radio":
			await _radio()
		"aliens":
			await _aliens()
		"raft":
			await _raft()
		"beacon":
			await _beacon()
		"fate":
			await _fate()
		"doom":
			await _doom()
		"unmask":
			await _unmask()
		_:
			await _gameover()
	_finish()


## Skips to the end (the same as pressing a key).
func skip() -> void:
	skipped = true
	player.stop_walk()


func _input(event: InputEvent) -> void:
	if _done or _clock < _no_skip:
		return
	var pressed: bool = (event is InputEventKey or event is InputEventMouseButton or event is InputEventScreenTouch) and event.is_pressed()
	if pressed and not (event is InputEventKey and event.echo):
		skipped = true
		player.stop_walk()


func _physics_process(delta: float) -> void:
	_clock += delta
	for s: Array in _spinners:
		if is_instance_valid(s[0]):
			(s[0] as Node3D).rotate_object_local(s[1], s[2] * delta)
	for b: Array in _bob:
		if is_instance_valid(b[0]):
			(b[0] as Node3D).global_position.y = b[1] + sin(_clock * 1.7) * b[2]
			(b[0] as Node3D).rotation.z = sin(_clock * 1.3) * b[2] * 0.4


func _process(delta: float) -> void:
	if _follow and is_instance_valid(_follow):
		cam.global_transform = _follow.global_transform * _follow_offset
	# The outside shot eases after the vehicle and keeps it in frame.
	if _chase_node and is_instance_valid(_chase_node):
		var want := _chase_node.global_transform * _chase_offset
		cam.global_position = cam.global_position.lerp(want, 1.0 - exp(-delta * 2.2))
		var look := cam.global_transform.looking_at(_chase_node.global_position + Vector3(0, 1.0, 0), Vector3.UP)
		cam.global_basis = cam.global_basis.slerp(look.basis.orthonormalized(), 1.0 - exp(-delta * 4.0)).orthonormalized()
	if not _progress.is_empty() and is_instance_valid(_progress[0]):
		var from: Vector3 = _progress[1]
		var to: Vector3 = _progress[2]
		var at: Vector3 = (_progress[0] as Node3D).global_position
		hud.set_ride_progress(Vector2(at.x - from.x, at.z - from.z).length() / maxf(0.1, Vector2(to.x - from.x, to.z - from.z).length()))


# --- the endings ---------------------------------------------------------------

func _boat() -> void:
	var b: BoatStation = island.boat_station
	vehicle = b
	b.sailing = true
	var start := b.global_position
	var out := _seaward(start)
	# Climb over the side and sit down by the motor.
	var side := b.global_transform * Vector3(-1.8, 0, -0.9)
	await player.walk_to(island.ground(side.x, side.z) + Vector3(0, 0.05, 0))
	if skipped:
		return
	await _hop_to(b.global_transform * BoatStation.SEAT, 0.6)
	player.ride(b, BoatStation.SEAT, 1.05)
	var engine := Sfx.make_loop("engine", b, 4.0)
	engine.play()
	var lamp := OmniLight3D.new()
	lamp.light_color = Color(1.0, 0.8, 0.55)
	lamp.light_energy = 2.5
	lamp.omni_range = 12.0
	lamp.position = Vector3(0, 2.0, 0.5)
	b.add_child(lamp)
	# She slides off the sand, turns her bow to the sea and rights herself.
	Sfx.play_3d("splash", start, 2.0)
	var water := start + out * 8.0
	_move_xz(b, water, 4.0, Tween.TRANS_SINE, Tween.EASE_IN_OUT)
	var turn := _tween().set_parallel(true)
	turn.tween_property(b, "rotation:y", _near(b.rotation.y, atan2(out.x, out.z)), 4.0).set_trans(Tween.TRANS_SINE)
	turn.tween_property(b, "global_position:y", -0.32, 4.0)
	b.float_upright(3.0)
	_caveman_to(start - out * 10.0, start - out * 1.5, 3.5)
	await _wait(4.0)
	if skipped:
		return
	# Out to the open sea: the island slides away behind you.
	hud.set_ride(true, "Open sea")
	_bob.append([b, -0.32, 0.12])
	var far := water + out * 75.0
	_progress = [b, water, far]
	_move_xz(b, far, 15.0, Tween.TRANS_QUAD, Tween.EASE_IN)
	_roar_at(1.5)
	_line("end_boat", 0.0)
	await _wait(10.5)
	if skipped:
		return
	await _chase(b, Vector3(3.0, 3.5, -12.0), 4.5)
	await hud.fade(1.0, 1.2)


func _raft() -> void:
	var r: RaftStation = island.raft_station
	vehicle = r
	var base := r._rest if r._rest != Vector3.ZERO else r.global_position
	var out := _seaward(base)
	if not player.riding:
		r._rest = base
		r.global_position = base
		await player.walk_to(base - out * 1.4)
		player.ride(r, RaftStation.SEAT, 0.95)
	# The tarp fills; out past the breakers to the open sea.
	hud.set_ride(true, "Open sea")
	r._sail.visible = true
	var from := r.global_position
	_bob.append([r, -0.15, 0.14])
	var far := Vector3(from.x, -0.15, from.z) + out * 60.0
	_progress = [r, from, far]
	_move_xz(r, far, 16.0, Tween.TRANS_SINE, Tween.EASE_IN)
	Sfx.play_3d("splash", from, 2.0)
	# He wades into the surf after you, up to his waist, and stops.
	_caveman_to(base - out * 10.0, base + out * 3.5 - Vector3(0, 0.9, 0), 5.0)
	_roar_at(6.0)
	_line("end_raft", 0.0)
	await _wait(11.0)
	if skipped:
		return
	await _chase(r, Vector3(-11.0, 3.5, 2.5), 4.5)
	await hud.fade(1.0, 1.2)


func _radio() -> void:
	var heli := _make_heli()
	vehicle = heli
	var here := player.global_position
	var pad := island.ground_v((Island.RADIO + Island.TOWER) * 0.5 + Vector2(0, -6.0))
	var land := here.distance_to(pad) < 45.0
	var spot := pad if land else here
	var out := _seaward(spot)
	# In from the sea, low and fast, nose down; you turn to watch it come.
	heli.global_position = spot + out * 130.0 + Vector3(0, 32.0, 0)
	_heli_attitude(heli, -out, 0.18, 0.0)
	var approach := spot + out * 16.0 + Vector3(0, 14.0 if land else 13.0, 0)
	_move(heli, approach, 8.0, Tween.TRANS_SINE, Tween.EASE_OUT)
	_player_look_at(heli, 2.0)
	await _wait(8.0)
	if skipped:
		return
	if land:
		# Flare (nose up), hover over the pad, and set down in a storm of dust.
		_heli_attitude(heli, -out, -0.12, 0.0, 1.5)
		_move(heli, spot + Vector3(0, 6.0, 0), 3.0, Tween.TRANS_SINE, Tween.EASE_IN_OUT)
		await _wait(3.0)
		_heli_attitude(heli, -out, 0.0, 0.0, 1.0)
		_dust(spot)
		_move(heli, spot + Vector3(0, 0.05, 0), 3.0, Tween.TRANS_SINE, Tween.EASE_OUT)
		await _wait(3.2)
		if skipped:
			return
		# Run to the open door and climb in.
		var door := heli.global_transform * Vector3(2.2, 0, -0.3)
		await player.walk_to(island.ground(door.x, door.z) + Vector3(0, 0.05, 0), 3.0)
		await _hop_to(heli.global_transform * HELI_SEAT, 0.7)
		player.ride(heli, HELI_SEAT, 1.0)
		_face_local(heli, Vector3(1, -0.25, 0.3), 1.0)
		await _wait(0.8)
		# Lift off.
		_move(heli, spot + Vector3(0, 14.0, 0), 4.0, Tween.TRANS_SINE, Tween.EASE_IN_OUT)
		await _wait(4.0)
	else:
		# Too far from the clearing: it hovers over you and winches you up.
		_heli_attitude(heli, -out, 0.0, 0.0, 1.5)
		_move(heli, spot + Vector3(0, 13.0, 0), 2.5, Tween.TRANS_SINE, Tween.EASE_OUT)
		await _wait(2.6)
		var door := heli.global_transform * Vector3(1.3, 0.6, -0.3)
		var cable := _cable(door, here)
		var hook := Node3D.new()
		add_child(hook)
		hook.global_position = here
		player.ride(hook, Vector3.ZERO)
		var up := _tween()
		up.tween_property(hook, "global_position", door - Vector3(0, 1.0, 0), 5.0).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
		up.parallel().tween_method(func(k: float): _stretch_cable(cable, door, hook.global_position), 0.0, 1.0, 5.0)
		await _wait(5.0)
		cable.queue_free()
		await _hop_to(heli.global_transform * HELI_SEAT, 0.5)
		player.ride(heli, HELI_SEAT, 1.0)
		_face_local(heli, Vector3(1, -0.25, 0.3), 1.0)
	if skipped:
		return
	# Bank round towards the open sea and go, nose down.
	_line("end_radio", 0.0)
	_heli_attitude(heli, out, 0.05, 0.4, 3.0)
	await _wait(3.0)
	_heli_attitude(heli, out, 0.2, 0.0, 2.0)
	_move(heli, heli.global_position + out * 260.0 + Vector3(0, 40.0, 0), 11.0, Tween.TRANS_QUAD, Tween.EASE_IN)
	await _wait(5.5)
	if skipped:
		return
	await _chase(heli, Vector3(5.0, 3.0, -20.0), 4.5)
	await hud.fade(1.0, 1.2)


func _aliens() -> void:
	var here := player.global_position
	var ufo := _make_ufo()
	vehicle = ufo
	var over := here + Vector3(0, 20.0, 0)
	ufo.global_position = over + Vector3(-70, 80, -40)
	_move(ufo, over, 7.0, Tween.TRANS_SINE, Tween.EASE_OUT)
	_player_look_at(ufo, 3.0)
	_line("end_aliens", 0.0)
	await _wait(7.0)
	if skipped:
		return
	# The beam: it locks onto you, and lifts you up into the light.
	var beam := _beam(Color(0.55, 1.0, 0.8, 0.12), 3.0, 20.0)
	beam.global_position = here + Vector3(0, 10.0, 0)
	Sfx.play("zap", 0.0, 0.8)
	Sfx.play("ritual", 0.0, 1.4)
	_shake(player.camera, 1.0)
	var carrier := Node3D.new()
	add_child(carrier)
	carrier.global_position = here
	player.ride(carrier, Vector3.ZERO)
	var rise := _tween().set_parallel(true)
	rise.tween_property(carrier, "global_position", over + Vector3(0, -2.4, 0), 6.5).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	rise.tween_property(carrier, "rotation:y", TAU * 0.6, 6.5).set_trans(Tween.TRANS_SINE)
	await _wait(6.5)
	if skipped:
		return
	# Inside: a flash of white, and the saucer is gone with you in it.
	player.ride(ufo, Vector3(0, -0.6, 0))
	await hud.flash(Color(0.85, 1.0, 0.9), 0.5)
	beam.queue_free()
	cam.global_position = here + Vector3(14, 2.5, 14)
	cam.look_at(ufo.global_position)
	cam.make_current()
	hud.set_cinematic(true)
	var away := _tween()
	away.tween_property(ufo, "global_position", ufo.global_position + Vector3(40, 260, -80), 1.8).set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_IN)
	_follow_target(ufo, 1.8)
	await _wait(2.0)
	await hud.fade(1.0, 1.0)


func _beacon() -> void:
	var bc := island.beacon_station.global_position
	GameState.progress.beacon_lit = true
	island.beacon_station._refresh()
	Sfx.play("win", -8.0, 0.7)
	_line("end_beacon", 0.0)
	await _picked_up(bc)


func _fate() -> void:
	var here := player.global_position
	# The leaf bursts into gold around you.
	var fwd := -player.global_basis.z
	var gold := _gold_motes(here + Vector3(0, 1.2, 0) + fwd * 2.0)
	var col := _beam(Color(1.0, 0.8, 0.3, 0.1), 1.2, 60.0)
	col.global_position = here + Vector3(0, 30.0, 0)
	Sfx.play("leaf", 2.0)
	Sfx.play("win", -4.0)
	_line("end_fate", 0.0)
	await _wait(3.2)
	if skipped:
		return
	# The island lets you go: you come to on the beach by the wreck.
	await hud.fade(1.0, 1.0)
	gold.queue_free()
	col.queue_free()
	player.global_position = island.wreck_spawn
	await hud.fade(0.0, 1.0)
	await _picked_up(island.wreck_spawn)


## A fishing boat comes in to the beach nearest `near`; you wade out, climb
## aboard, and it takes you away.
func _picked_up(near: Vector3) -> void:
	var out := _seaward(near)
	var shore := _shore_point(near, out)
	var stop := shore + out * 9.0
	stop.y = -0.2
	var boat := _instance("fishing_boat")
	vehicle = boat
	boat.global_position = stop + out * 90.0
	boat.look_at(stop, Vector3.UP, true)
	_bob.append([boat, -0.2, 0.15])
	_add_lantern(boat)
	var spot := SpotLight3D.new()
	spot.light_energy = 8.0
	spot.spot_range = 70.0
	spot.spot_angle = 12.0
	spot.position = Vector3(0, 3.0, 3.5)
	boat.add_child(spot)
	spot.look_at(shore + Vector3(0, 1.0, 0))
	_move_xz(boat, stop, 12.0, Tween.TRANS_SINE, Tween.EASE_OUT)
	# Down to the water's edge while it comes in.
	await player.walk_to(shore - out * 1.0 + Vector3(0, 0.05, 0), 2.0)
	_player_look_at(boat, 1.5)
	await _wait(maxf(0.0, 12.0 - 4.0))
	if skipped:
		return
	# Wade out to it and climb aboard.
	var wade := shore + out * 5.5
	wade.y = maxf(island.height_at(wade.x, wade.z), -0.5)
	await player.walk_to(wade, 1.3)
	Sfx.play("splash", -6.0, 1.2)
	await _hop_to(boat.global_transform * BOAT_SEAT, 0.9)
	player.ride(boat, BOAT_SEAT, 1.05)
	_face_local(boat, Vector3(0.2, -0.05, 1.0), 1.2)
	await _wait(0.6)
	# It turns for the open sea and takes you away.
	hud.set_ride(true, "Open sea")
	var turn := _tween()
	turn.tween_property(boat, "rotation:y", boat.rotation.y + PI, 3.5).set_trans(Tween.TRANS_SINE)
	var far := stop + out * 110.0
	_progress = [boat, stop, far]
	_move_xz(boat, far, 15.0, Tween.TRANS_QUAD, Tween.EASE_IN)
	await _wait(7.0)
	if skipped:
		return
	await _chase(boat, Vector3(3.0, 4.0, -15.0), 4.5)
	await hud.fade(1.0, 1.2)


func _doom() -> void:
	# You are on the ground. He looms over you, then drags you into the dark.
	var here := player.global_position
	if caveman.global_position.distance_to(here) > 3.0:
		var spot := here - player.global_basis.z * 1.4
		caveman.global_position = Vector3(spot.x, island.height_at(spot.x, spot.z), spot.z)
		var face := here - caveman.global_position
		caveman.rotation.y = atan2(face.x, face.z)
	var to := caveman.global_position - here
	to.y = 0
	var dir := to.normalized() if to.length() > 0.1 else -player.global_basis.z
	cam.global_position = here + Vector3(0, 0.3, 0)
	cam.look_at(caveman.global_position + Vector3(0, 1.9, 0))
	cam.rotation.z = 0.5
	caveman.act("idle")
	Sfx.play("roar", 4.0, 0.8)
	_line("end_doom", 0.0)
	await _wait(2.0)
	if skipped:
		return
	caveman.act("walk", 0.6)
	var drag := _tween().set_parallel(true)
	drag.tween_property(cam, "global_position", here + dir * 6.0 + Vector3(0, 0.25, 0), 4.0).set_trans(Tween.TRANS_SINE)
	drag.tween_property(caveman, "global_position", caveman.global_position + dir * 6.0, 4.0).set_trans(Tween.TRANS_SINE)
	for i in 4:
		Sfx.play("step", -6.0, 0.7)
		await _wait(0.9)
	await hud.fade(1.0, 1.2)


func _unmask() -> void:
	_no_skip = 2.5
	# You are on your back; he is over you, where he caught you.
	var away := caveman.global_position - player.global_position
	away.y = 0.0
	away = away.normalized() if away.length() > 0.1 else -player.global_basis.z
	var here := player.global_position
	caveman.global_position = here + away * 1.05
	caveman.rotation.y = atan2(-away.x, -away.z)
	caveman.hold_position(60.0)
	caveman.act("idle")
	var eye := here + Vector3(0, 0.55, 0) - away * 0.45
	cam.near = 0.03
	cam.fov = 52.0
	cam.global_position = eye
	var light := OmniLight3D.new()
	light.light_color = Color(1.0, 0.78, 0.55)
	light.omni_range = 5.0
	light.light_energy = 0.7
	add_child(light)
	light.global_position = eye + Vector3(0, 0.55, 0) + away.cross(Vector3.UP) * 0.5
	Sfx.play("monster_breath", -2.0, 0.8)
	var length := caveman.act_once("unmask")
	var t := 0.0
	var shown := false
	var seen := false
	while not skipped and t < length + 2.6:
		# Your head rolls a little as you fight to stay awake.
		cam.look_at(caveman.head_position() + Vector3(0, 0.02, 0), Vector3.UP)
		cam.rotate_object_local(Vector3.FORWARD, 0.10 + 0.03 * sin(t * 1.3))
		if not shown and t > length * 0.47:
			# The mask comes loose.
			shown = true
			caveman.show_face()
		if not seen and t > length * 0.6:
			# He draws it aside: there he is.
			seen = true
			Sfx.play("stinger", -2.0, 0.8)
			hud.shock(0.6, 0.5)
		if t > length * 0.75:
			cam.fov = lerpf(cam.fov, 34.0, 1.0 - exp(-get_process_delta_time() * 1.2))
		await get_tree().process_frame
		t += get_process_delta_time()
	Sfx.play("caught", -2.0)
	await hud.fade(1.0, 0.15)
	caveman.show_face()
	caveman.drop_mask()
	light.queue_free()
	cam.near = 0.05
	cam.fov = 60.0


func _gameover() -> void:
	# His fire. He sits by it and hums.
	var fire := island.campfire_pos
	caveman.global_position = fire + Vector3(1.6, 0, -0.6)
	caveman.look_at(Vector3(fire.x, caveman.global_position.y, fire.z), Vector3.UP, true)
	caveman.act("idle", 0.6)
	_look(fire + Vector3(-2.8, 0.5, 2.6), fire + Vector3(0.6, 0.9, -0.2))
	var push := _tween()
	push.tween_property(cam, "global_position", fire + Vector3(-1.8, 0.45, 1.7), 9.0).set_trans(Tween.TRANS_SINE)
	Sfx.play("hum", -6.0, 0.8)
	await _line("end_gameover", 1.0)
	Sfx.play("hum", -8.0, 0.75)
	await hud.fade(1.0, 2.0)


# --- helpers -------------------------------------------------------------------

## The outside shot: the camera eases after `node` from `offset` (in its
## own space), with letterbox bars, for `seconds`.
func _chase(node: Node3D, offset: Vector3, seconds: float) -> void:
	cam.global_position = node.global_transform * offset
	cam.look_at(node.global_position)
	cam.make_current()
	hud.set_cinematic(true)
	_chase_node = node
	_chase_offset = offset
	await _wait(seconds)


## Tweens a node's x and z only (its height is left to the waves).
func _move_xz(node: Node3D, to: Vector3, seconds: float, trans: int, ease: int) -> void:
	var from := node.global_position
	var tw := _tween()
	tw.tween_method(func(k: float):
		var p := from.lerp(to, k)
		node.global_position = Vector3(p.x, node.global_position.y, p.z), 0.0, 1.0, seconds).set_trans(trans).set_ease(ease)


func _move(node: Node3D, to: Vector3, seconds: float, trans: int, ease: int) -> void:
	var tw := _tween()
	tw.tween_property(node, "global_position", to, seconds).set_trans(trans).set_ease(ease)


## A short hop/step up from where you stand to `to` (into a boat, a cabin).
func _hop_to(to: Vector3, seconds: float) -> void:
	var from := player.global_position
	var tw := _tween()
	tw.tween_method(func(k: float):
		player.global_position = from.lerp(to, k) + Vector3(0, sin(k * PI) * 0.35, 0), 0.0, 1.0, seconds).set_trans(Tween.TRANS_SINE)
	Sfx.play("step", -8.0, 0.8)
	await _wait(seconds)


## Turns your view towards `node` over `seconds` (you can look away after).
func _player_look_at(node: Node3D, seconds: float) -> void:
	var d := node.global_position - player.camera.global_position
	var yaw := atan2(-d.x, -d.z)
	var pitch := clampf(atan2(d.y, Vector2(d.x, d.z).length()), -1.2, 1.3)
	var from_yaw := player.rotation.y
	var to_yaw := from_yaw + wrapf(yaw - from_yaw, -PI, PI)
	var from_pitch := player.head.rotation.x
	var tw := _tween()
	tw.tween_method(func(k: float): player.set_look(lerpf(from_yaw, to_yaw, k), lerpf(from_pitch, pitch, k)), 0.0, 1.0, seconds).set_trans(Tween.TRANS_SINE)


## Turns your view to look along `dir` in the vehicle's own space.
func _face_local(node: Node3D, dir: Vector3, seconds: float) -> void:
	var d := node.global_basis * dir
	var yaw := atan2(-d.x, -d.z)
	var pitch := atan2(d.y, Vector2(d.x, d.z).length())
	var from_yaw := player.rotation.y
	var to_yaw := from_yaw + wrapf(yaw - from_yaw, -PI, PI)
	var from_pitch := player.head.rotation.x
	var tw := _tween()
	tw.tween_method(func(k: float): player.set_look(lerpf(from_yaw, to_yaw, k), lerpf(from_pitch, pitch, k)), 0.0, 1.0, seconds).set_trans(Tween.TRANS_SINE)


## The last dry point walking from `from` out to sea along `out`.
func _shore_point(from: Vector3, out: Vector3) -> Vector3:
	var p := Vector2(from.x, from.z)
	var dir := Vector2(out.x, out.z)
	for i in 400:
		if island.height_at(p.x, p.y) < 0.05:
			break
		p += dir * 0.5
	return Vector3(p.x, maxf(island.height_at(p.x, p.y), 0.0), p.y)


func _make_heli() -> Node3D:
	var heli := _instance("helicopter")
	var rotor := _instance("helicopter_rotor", heli, Vector3(0, 3.6, -0.2))
	var tail := _instance("helicopter_tail_rotor", heli, Vector3(0.18, 2.9, -8.7), Vector3(0, 0, PI / 2))
	_spinners.append([rotor, Vector3.UP, 18.0])
	_spinners.append([tail, Vector3.UP, 30.0])
	var lamp := SpotLight3D.new()
	lamp.light_color = Color(1.0, 0.97, 0.88)
	lamp.light_energy = 12.0
	lamp.spot_range = 70.0
	lamp.spot_angle = 16.0
	lamp.position = Vector3(0, 0.4, 2.3)
	heli.add_child(lamp)
	lamp.basis = Basis.looking_at(Vector3(0, -0.8, 0.6))
	var shaft := _beam(Color(1.0, 0.95, 0.85, 0.05), 3.0, 30.0)
	shaft.reparent(lamp, false)
	shaft.rotation = Vector3(-PI / 2, 0, 0)
	shaft.position = Vector3(0, 0, -15.0)
	var fill := OmniLight3D.new()
	fill.light_color = Color(1.0, 0.6, 0.4)
	fill.light_energy = 2.0
	fill.omni_range = 12.0
	fill.position = Vector3(0, 4.5, 0)
	heli.add_child(fill)
	var cabin := OmniLight3D.new()
	cabin.light_color = Color(0.6, 0.8, 1.0)
	cabin.light_energy = 0.8
	cabin.omni_range = 3.0
	cabin.position = Vector3(0, 2.0, 0)
	heli.add_child(cabin)
	var noise := Sfx.make_loop("rotor", heli, 8.0)
	(noise as AudioStreamPlayer3D).max_distance = 300.0
	noise.play()
	return heli


## Points the helicopter's nose along `heading` with a pitch (nose down > 0)
## and a bank, smoothly over `seconds` (instantly when 0).
func _heli_attitude(heli: Node3D, heading: Vector3, pitch: float, roll: float, seconds := 0.0) -> void:
	var yaw := _near(heli.rotation.y, atan2(heading.x, heading.z))
	var to := Vector3(pitch, yaw, roll)
	if seconds <= 0.0:
		heli.rotation = to
		return
	var tw := _tween()
	tw.tween_property(heli, "rotation", to, seconds).set_trans(Tween.TRANS_SINE)


func _make_ufo() -> Node3D:
	var root := Node3D.new()
	add_child(root)
	var body := _instance("ufo", root)
	_spinners.append([body, Vector3.UP, 0.7])
	var glow := OmniLight3D.new()
	glow.light_color = Color(0.5, 1.0, 0.75)
	glow.light_energy = 4.0
	glow.omni_range = 40.0
	glow.position = Vector3(0, -1.5, 0)
	root.add_child(glow)
	var hum := Sfx.make_loop("ufo", root, 10.0)
	(hum as AudioStreamPlayer3D).max_distance = 300.0
	hum.play()
	return root


## Dust and spray kicked up under a landing helicopter.
func _dust(at: Vector3) -> void:
	var p := CPUParticles3D.new()
	p.amount = 60
	p.lifetime = 2.0
	p.local_coords = false
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_RING
	p.emission_ring_axis = Vector3.UP
	p.emission_ring_radius = 3.0
	p.emission_ring_inner_radius = 1.0
	p.emission_ring_height = 0.2
	p.direction = Vector3(1, 0.3, 0)
	p.spread = 180.0
	p.flatness = 0.8
	p.initial_velocity_min = 3.0
	p.initial_velocity_max = 7.0
	p.damping_min = 2.0
	p.damping_max = 4.0
	var curve := Curve.new()
	curve.add_point(Vector2(0.0, 0.5))
	curve.add_point(Vector2(1.0, 1.4))
	p.scale_amount_curve = curve
	var ramp := Gradient.new()
	ramp.set_color(0, Color(0.6, 0.55, 0.45, 0.35))
	ramp.set_color(1, Color(0.5, 0.48, 0.42, 0.0))
	p.color_ramp = ramp
	var mesh := QuadMesh.new()
	mesh.size = Vector2(1.2, 1.2)
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.vertex_color_use_as_albedo = true
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.albedo_texture = Campfire._soft_dot()
	m.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	mesh.material = m
	p.mesh = mesh
	add_child(p)
	p.global_position = at + Vector3(0, 0.2, 0)
	p.emitting = true


## The winch cable from the helicopter door down to you.
func _cable(top: Vector3, bottom: Vector3) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var c := CylinderMesh.new()
	c.top_radius = 0.02
	c.bottom_radius = 0.02
	c.height = 1.0
	c.radial_segments = 6
	mi.mesh = c
	mi.material_override = LowPoly.mat(Color(0.2, 0.2, 0.22))
	add_child(mi)
	_stretch_cable(mi, top, bottom)
	return mi


func _stretch_cable(mi: MeshInstance3D, top: Vector3, bottom: Vector3) -> void:
	var length := maxf(0.05, top.distance_to(bottom))
	mi.global_position = (top + bottom) * 0.5
	mi.scale = Vector3(1, length, 1)


## A shudder of the view (the beam grabbing you).
func _shake(camera: Camera3D, seconds: float) -> void:
	var tw := _tween()
	var steps := int(seconds / 0.05)
	for i in steps:
		var a := 0.06 * (1.0 - float(i) / steps)
		tw.tween_property(camera, "h_offset", randf_range(-a, a), 0.05)
		tw.parallel().tween_property(camera, "v_offset", randf_range(-a, a), 0.05)
	tw.tween_property(camera, "h_offset", 0.0, 0.05)
	tw.parallel().tween_property(camera, "v_offset", 0.0, 0.05)


## Direction from the island's centre out to sea, through `p`.
func _seaward(p: Vector3) -> Vector3:
	var v := Vector3(p.x, 0, p.z)
	return v.normalized() if v.length() > 0.1 else Vector3.FORWARD


func _look(from: Vector3, at: Vector3) -> void:
	cam.global_position = from
	if from.distance_to(at) > 0.01:
		cam.look_at(at, Vector3.UP if absf((at - from).normalized().y) < 0.98 else Vector3.FORWARD)


## Keeps the camera pointed at `node` for `seconds`.
func _follow_target(node: Node3D, seconds: float) -> void:
	var t := 0.0
	while t < seconds and not skipped and is_instance_valid(node) and _follow == null:
		await get_tree().process_frame
		t += get_process_delta_time()
		var to := node.global_position - cam.global_position
		if to.length() > 0.5:
			var want := cam.global_transform.looking_at(node.global_position, Vector3.UP)
			cam.global_basis = cam.global_basis.slerp(want.basis, 0.08)


func _instance(name: String, parent: Node3D = null, pos := Vector3.ZERO, rot := Vector3.ZERO) -> Node3D:
	var n := Assets.instance(name)
	if n == null:
		n = Node3D.new()
	(parent if parent else self).add_child(n)
	n.position = pos
	n.rotation = rot
	return n


func _add_lantern(boat: Node3D) -> OmniLight3D:
	var l := OmniLight3D.new()
	l.light_color = Color(1.0, 0.75, 0.4)
	l.light_energy = 5.0
	l.omni_range = 30.0
	l.position = Vector3(0, 5.3, 1.4)
	boat.add_child(l)
	return l


## A soft additive cone of light (UFO beam, column of gold).
func _beam(color: Color, radius: float, height: float) -> MeshInstance3D:
	var mesh := CylinderMesh.new()
	mesh.top_radius = radius * 0.6
	mesh.bottom_radius = radius
	mesh.height = height
	mesh.radial_segments = 24
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.albedo_color = color
	m.disable_fog = true
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = m
	add_child(mi)
	var light := OmniLight3D.new()
	light.light_color = Color(color.r, color.g, color.b)
	light.light_energy = 3.0
	light.omni_range = radius * 5.0
	light.position = Vector3(0, -height * 0.45, 0)
	mi.add_child(light)
	return mi


func _gold_motes(at: Vector3) -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.amount = 90
	p.lifetime = 2.5
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	p.emission_sphere_radius = 2.0
	p.direction = Vector3.UP
	p.spread = 60.0
	p.initial_velocity_min = 0.4
	p.initial_velocity_max = 1.6
	p.gravity = Vector3(0, 0.8, 0)
	p.orbit_velocity_min = 0.2
	p.orbit_velocity_max = 0.5
	var ramp := Gradient.new()
	ramp.set_color(0, Color(1.0, 0.85, 0.4, 1.0))
	ramp.set_color(1, Color(1.0, 0.5, 0.1, 0.0))
	p.color_ramp = ramp
	var mesh := QuadMesh.new()
	mesh.size = Vector2(0.07, 0.07)
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.vertex_color_use_as_albedo = true
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.albedo_texture = Campfire._soft_dot()
	m.albedo_color = Color(2.5, 2.0, 1.2)
	mesh.material = m
	p.mesh = mesh
	add_child(p)
	p.global_position = at
	return p


## He comes out of the trees at `from` and runs to `to`, then stands.
func _caveman_to(from: Vector3, to: Vector3, seconds: float) -> void:
	caveman.global_position = from
	caveman.visible = true
	var dir := to - from
	caveman.rotation.y = atan2(dir.x, dir.z)
	caveman.act("run", 1.2)
	var tw := _tween()
	tw.tween_property(caveman, "global_position", to, seconds)
	tw.tween_callback(func(): caveman.act("idle"))


func _caveman_at(pos: Vector3, look: Vector3) -> void:
	caveman.global_position = Vector3(pos.x, island.height_at(pos.x, pos.z), pos.z)
	var dir := look - pos
	caveman.rotation.y = atan2(dir.x, dir.z)
	caveman.act("idle")


func _roar_at(at: float) -> void:
	await _wait(at)
	if skipped:
		return
	caveman.play_attack()
	Sfx.play_3d("roar", caveman.global_position, 8.0, 0.85, 200.0)


func _near(from: float, to: float) -> float:
	return from + wrapf(to - from, -PI, PI)


## Tweens run in the physics step, before the frame's _process, so whatever
## you ride has already moved when your seat follows it (no lag, no jitter).
func _tween() -> Tween:
	var tw := create_tween().set_process_mode(Tween.TWEEN_PROCESS_PHYSICS)
	_tweens.append(tw)
	return tw


## Waits in game time; returns early when skipped.
func _wait(seconds: float) -> void:
	var t := 0.0
	while not skipped and t < seconds:
		await get_tree().process_frame
		t += get_process_delta_time()


## Narrator line with its subtitle; waits for it (plus `pause`).
func _line(id: String, pause := 0.0) -> void:
	if skipped:
		return
	var text := Sfx.voice_text(id)
	var length := Sfx.voice(id)
	if length <= 0.0:
		length = maxf(2.0, text.length() * 0.065)
	hud.subtitle(text, length + 0.5)
	await _wait(length + pause)


func _finish() -> void:
	if _done:
		return
	_done = true
	if skipped:
		Sfx.stop_voice()
	for tw in _tweens:
		if tw.is_valid():
			tw.kill()
	_follow = null
	_chase_node = null
	_progress = []
	player.stop_walk()
	player.end_ride()
	player.camera.h_offset = 0.0
	player.camera.v_offset = 0.0
	hud.set_ride(false)
	hud.set_cinematic(false)
	finished.emit()
