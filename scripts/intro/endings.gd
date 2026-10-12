class_name EndingCutscene
extends Node3D
## A short cutscene for every ending, narrated, letterboxed, and skippable
## with any key or tap. The end screen comes up after it.
##   boat     - the wreck you came in slides into the sea and motors away;
##              he runs onto the beach and roars after you
##   radio    - a rescue helicopter comes in low over the sea, its
##              searchlight finds you, and you are lifted out
##   aliens   - the saucer descends over the stone circle and its beam
##              lifts you up into it
##   raft     - the raft clears the breakers; he wades after you and stops
##   beacon   - the lighthouse beam sweeps the sea; a fishing boat answers
##   fate     - the leaf bursts into gold; a fishing boat's lamp finds you
##   doom     - he drags you away into the dark
##   gameover - day five is over: his fire, his humming

signal finished

const ENDINGS := ["boat", "radio", "aliens", "raft", "beacon", "fate", "doom", "gameover"]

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
	cam.make_current()
	hud.hide_card()
	hud.set_cinematic(true)
	hud.fade(0.0, 0.8)
	caveman.enabled = false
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
		_:
			await _gameover()
	_finish()


func _input(event: InputEvent) -> void:
	if _done:
		return
	var pressed: bool = (event is InputEventKey or event is InputEventMouseButton or event is InputEventScreenTouch) and event.is_pressed()
	if pressed and not (event is InputEventKey and event.echo):
		skipped = true


func _process(delta: float) -> void:
	_clock += delta
	for s: Array in _spinners:
		if is_instance_valid(s[0]):
			(s[0] as Node3D).rotate_object_local(s[1], s[2] * delta)
	for b: Array in _bob:
		if is_instance_valid(b[0]):
			(b[0] as Node3D).global_position.y = b[1] + sin(_clock * 1.7) * b[2]
			(b[0] as Node3D).rotation.z = sin(_clock * 1.3) * b[2] * 0.4
	if _follow and is_instance_valid(_follow):
		cam.global_transform = _follow.global_transform * _follow_offset


# --- the endings ---------------------------------------------------------------

func _boat() -> void:
	var b: BoatStation = island.boat_station
	var start := b.global_position
	var out := _seaward(start)
	var side := Vector3(-out.z, 0, out.x)
	# Shot 1: from the beach, she slides off the sand and turns to the sea.
	_look(start + side * 7.0 - out * 3.0 + Vector3(0, 2.2, 0), start + Vector3(0, 0.6, 0))
	var engine := Sfx.make_loop("engine", b, 4.0)
	engine.play()
	var lamp := OmniLight3D.new()
	lamp.light_color = Color(1.0, 0.8, 0.55)
	lamp.light_energy = 2.5
	lamp.omni_range = 12.0
	lamp.position = Vector3(0, 2.0, 0.5)
	b.add_child(lamp)
	Sfx.play_3d("splash", start, 2.0)
	var water := start + out * 7.0
	water.y = -0.3
	var tw := _tween().set_parallel(true)
	tw.tween_property(b, "global_position", water, 3.5).set_trans(Tween.TRANS_SINE)
	tw.tween_property(b, "rotation:y", _near(b.rotation.y, atan2(out.x, out.z)), 3.5).set_trans(Tween.TRANS_SINE)
	await _wait(3.6)
	if skipped:
		return
	# Shot 2: from the stern, the island falls behind. He comes out of the trees.
	_bob.append([b, -0.3, 0.12])
	_follow = b
	# Bow is +Z, so the camera's -Z looks back over the motor at the island.
	_follow_offset = Transform3D(Basis(Vector3.RIGHT, -0.06), Vector3(0.3, 1.8, -2.2))
	var far := water + out * 90.0
	var go := _tween()
	go.tween_property(b, "global_position", Vector3(far.x, -0.3, far.z), 16.0).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	_caveman_to(start - out * 9.0, start - out * 1.5, 2.5)
	_roar_at(5.5)
	await _line("end_boat", 1.5)
	await hud.fade(1.0, 1.5)


func _radio() -> void:
	var here := player.global_position
	var out := _seaward(here)
	var heli := _instance("helicopter")
	var rotor := _instance("helicopter_rotor", heli, Vector3(0, 3.6, -0.2))
	var tail := _instance("helicopter_tail_rotor", heli, Vector3(0.18, 2.9, -8.7), Vector3(0, 0, PI / 2))
	_spinners.append([rotor, Vector3.UP, 18.0])
	_spinners.append([tail, Vector3.UP, 30.0])
	var lamp := SpotLight3D.new()
	lamp.light_color = Color(1.0, 0.97, 0.88)
	lamp.light_energy = 12.0
	lamp.spot_range = 70.0
	lamp.spot_angle = 14.0
	lamp.position = Vector3(0, 0.4, 2.3)
	heli.add_child(lamp)
	lamp.basis = Basis.looking_at(Vector3(0, -0.8, 0.6))
	var shaft := _beam(Color(1.0, 0.95, 0.85, 0.06), 3.0, 30.0)
	shaft.reparent(lamp, false)
	shaft.rotation = Vector3(-PI / 2, 0, 0)
	shaft.position = Vector3(0, 0, -15.0)
	var fill := OmniLight3D.new()
	fill.light_color = Color(1.0, 0.6, 0.4)
	fill.light_energy = 2.0
	fill.omni_range = 12.0
	fill.position = Vector3(0, 4.5, 0)
	heli.add_child(fill)
	var hover := here + Vector3(0, 14.0, 0) + out * 5.0
	heli.global_position = hover + out * 70.0 + Vector3(0, 12.0, 0)
	heli.look_at(hover, Vector3.UP, true)
	var noise := Sfx.make_loop("rotor", heli, 8.0)
	(noise as AudioStreamPlayer3D).max_distance = 300.0
	noise.play()
	# Shot 1: from the ground, the light comes in low over the water.
	_look(here + Vector3(0, 1.6, 0), heli.global_position)
	var tw := _tween()
	tw.tween_property(heli, "global_position", hover, 8.0).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	_follow_target(heli, 8.0)
	_caveman_at(here - out * 14.0, here)
	_line("end_radio", 0.0)
	await _wait(8.5)
	if skipped:
		return
	# Shot 2: the searchlight swings onto you; you rise into the glare.
	var aim := _tween()
	aim.tween_method(func(t: float): lamp.look_at(here + Vector3(sin(t * 6.0) * 5.0, 0, cos(t * 5.0) * 4.0) * (1.0 - t)), 0.0, 1.0, 2.0)
	var up := _tween()
	up.tween_property(cam, "global_position", here + Vector3(0, 9.0, 0), 4.0).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN).set_delay(1.8)
	await _wait(3.4)
	await hud.fade(1.0, 1.8)


func _aliens() -> void:
	var circle := island.ground_v(Island.CIRCLE)
	var ufo := _instance("ufo")
	_spinners.append([ufo, Vector3.UP, 0.7])
	var glow := OmniLight3D.new()
	glow.light_color = Color(0.5, 1.0, 0.75)
	glow.light_energy = 4.0
	glow.omni_range = 40.0
	glow.position = Vector3(0, -1.5, 0)
	ufo.add_child(glow)
	var hum := Sfx.make_loop("ufo", ufo, 10.0)
	(hum as AudioStreamPlayer3D).max_distance = 300.0
	hum.play()
	var over := circle + Vector3(0, 22.0, 0)
	ufo.global_position = over + Vector3(-60, 70, -40)
	# Shot 1: looking up from the circle as it comes down out of the sky.
	_look(circle + Vector3(6, 1.5, 6), ufo.global_position)
	var tw := _tween()
	tw.tween_property(ufo, "global_position", over, 7.0).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	_follow_target(ufo, 7.0)
	_line("end_aliens", 0.0)
	await _wait(7.0)
	if skipped:
		return
	# Shot 2: the beam. You rise along it into the light.
	var beam := _beam(Color(0.55, 1.0, 0.8, 0.12), 3.2, 22.0)
	beam.global_position = circle + Vector3(0, 11.0, 0)
	Sfx.play("ritual", 2.0, 1.4)
	cam.global_position = circle + Vector3(0, 1.6, 0)
	cam.look_at(ufo.global_position, Vector3.FORWARD)
	var rise := _tween().set_parallel(true)
	rise.tween_property(cam, "global_position", over + Vector3(0, -1.5, 0), 5.0).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	rise.tween_property(cam, "rotation:z", 3.0, 5.0)
	await _wait(4.2)
	await hud.fade(1.0, 0.8)
	# The saucer leaves in a streak.
	if not skipped:
		beam.queue_free()
		cam.global_position = circle + Vector3(15, 3, 15)
		cam.look_at(ufo.global_position)
		await hud.fade(0.0, 0.4)
		var away := _tween()
		away.tween_property(ufo, "global_position", ufo.global_position + Vector3(40, 260, -80), 1.6).set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_IN)
		await _wait(1.8)
		await hud.fade(1.0, 1.0)


func _raft() -> void:
	var r: RaftStation = island.raft_station
	var start := r.global_position
	var out := _seaward(start)
	r.global_position = Vector3(start.x, -0.15, start.z) + out * 4.0
	_bob.append([r, -0.15, 0.18])
	_follow = r
	# From the raft, looking back at the beach.
	_follow_offset = Transform3D(Basis.looking_at(Vector3(-1, 0.05, 0)), Vector3(0.6, 1.3, 0))
	var go := _tween()
	go.tween_property(r, "global_position", Vector3(start.x, -0.15, start.z) + out * 70.0, 18.0).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
	Sfx.play_3d("splash", start, 2.0)
	# He wades into the surf after you, up to his waist, and stops.
	_caveman_to(start - out * 10.0, start + out * 4.5 - Vector3(0, 0.9, 0), 5.0)
	_roar_at(7.0)
	await _line("end_raft", 2.0)
	await hud.fade(1.0, 1.5)


func _beacon() -> void:
	var bc := island.beacon_station.global_position
	var out := _seaward(bc)
	var shore := bc + out * 14.0
	shore.y = 0.0
	GameState.progress.beacon_lit = true
	island.beacon_station._refresh()
	var boat := _instance("fishing_boat")
	boat.global_position = shore + out * 90.0 + Vector3(0, -0.2, 0)
	boat.look_at(shore, Vector3.UP, true)
	_bob.append([boat, -0.2, 0.15])
	_add_lantern(boat)
	# From the beach below the ruin: the beam sweeps the water and a boat comes in.
	var side := Vector3(-out.z, 0, out.x)
	var stand := bc + out * 9.0 + side * 6.0
	_look(island.ground(stand.x, stand.z) + Vector3(0, 1.7, 0), boat.global_position + Vector3(0, 4.0, 0))
	var tw := _tween()
	tw.tween_property(boat, "global_position", shore + out * 10.0 + Vector3(0, -0.2, 0), 14.0).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	_follow_target(boat, 14.0)
	Sfx.play("win", -8.0, 0.7)
	await _line("end_beacon", 1.0)
	await hud.fade(1.0, 1.5)


func _fate() -> void:
	var here := player.global_position
	# The leaf bursts into gold around you.
	var fwd := -player.global_basis.z
	_look(here + Vector3(0, 1.6, 0) - fwd * 1.5, here + Vector3(0, 1.4, 0) + fwd * 3.0)
	var gold := _gold_motes(here + Vector3(0, 1.2, 0) + fwd * 2.0)
	var col := _beam(Color(1.0, 0.8, 0.3, 0.1), 1.2, 60.0)
	col.global_position = here + Vector3(0, 30.0, 0)
	Sfx.play("leaf", 2.0)
	Sfx.play("win", -4.0)
	_line("end_fate", 0.0)
	var tilt := _tween()
	tilt.tween_property(cam, "rotation:x", 0.9, 3.0).set_trans(Tween.TRANS_SINE)
	await _wait(3.2)
	if skipped:
		return
	await hud.fade(1.0, 0.6)
	gold.queue_free()
	col.queue_free()
	# A fishing boat's lamp sweeps the beach by the wreck, and finds you.
	var w := island.wreck_spawn
	var out := _seaward(w)
	var boat := _instance("fishing_boat")
	var sea := Vector3(w.x, -0.2, w.z) + out * 15.0
	boat.global_position = sea + out * 50.0
	boat.look_at(sea, Vector3.UP, true)
	_bob.append([boat, -0.2, 0.12])
	var lamp := _add_lantern(boat)
	var spot := SpotLight3D.new()
	spot.light_energy = 8.0
	spot.spot_range = 70.0
	spot.spot_angle = 12.0
	spot.position = Vector3(0, 3.0, 3.5)
	boat.add_child(spot)
	_look(w + Vector3(0, 1.6, 0), sea)
	await hud.fade(0.0, 1.0)
	var tw := _tween()
	tw.tween_property(boat, "global_position", sea, 6.0).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	var sweep := _tween()
	sweep.tween_method(func(t: float): spot.look_at(w + Vector3(sin(t * 5.0) * 10.0 * (1.0 - t), 1.0, 0)), 0.0, 1.0, 6.0)
	await _wait(6.5)
	lamp.light_energy = 3.0
	await hud.fade(1.0, 1.5)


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


func _tween() -> Tween:
	var tw := create_tween()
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
	hud.set_cinematic(false)
	finished.emit()
