class_name IntroCutscene
extends Node3D
## Opening cutscene (about 50 s, any key or tap skips), with a narrator:
##   1. your boat, whole, alone in a storm at sea. Lightning strikes the
##      mast: a blinding flash, thunder right on top of you, sparks and an
##      electric crackle; the sail catches fire, the top of the mast snaps
##      and falls over the side, planks burst out of the hull, and she
##      heels over, holed
##   2. she drifts slowly in to the island and slams onto the beach
##   3. first person: you wake up in the wreck and sit up
##   4. you find a flashlight and switch it on
##   5. you climb out and look back at the boat: holed hull, dry motor.
##      This same boat is the one you repair (escape #1).
##   6. you face the jungle; the game begins by the wreck

signal finished

var main: Node3D
var island: Island
var player: Player
var hud: Hud
var cam: Camera3D
var skipped := false
var _done := false
var _drift: Node3D
var _torch: Node3D
var _torch_light: SpotLight3D
var _follow := false
var _tweens: Array[Tween] = []
var _clock := 0.0
## How far the boat heels over once she is holed (matches the wreck).
var _list := 0.0
## The camera slowly circles the boat at the start.
var _orbit := 0.0
var _orbit_speed := 0.0
var _follow_offset := Vector3(-6.5, 2.4, -7.0)
## How far above the boat the camera aims (raised for the strike, so the
## bolt and the sky are in the shot).
var _look_lift := 1.0
## Planks blown out of the hull: [node, velocity, spin axis, spin speed].
var _debris: Array = []

## Where the hull is holed and where the motor hangs (wreck space, bow = +Z).
const HOLE := BoatStation.HOLE
const MOTOR := BoatStation.MOTOR


func setup(game: Node3D) -> void:
	main = game
	island = game.island
	player = game.player
	hud = game.hud


func play() -> void:
	cam = Camera3D.new()
	cam.fov = 62.0
	cam.far = 260.0
	add_child(cam)
	cam.make_current()
	hud.set_cinematic(true)
	player.set_flashlight(false)
	island.wreck.visible = false
	hud.subtitle("Press any key to skip", 1.4)

	await _shot_storm()
	if not skipped:
		await _shot_impact()
	if not skipped:
		await _shot_wake()
	if not skipped:
		await _shot_flashlight()
	if not skipped:
		await _shot_step_out()
	_finish()


func _input(event: InputEvent) -> void:
	if _done:
		return
	var pressed: bool = (event is InputEventKey or event is InputEventMouseButton or event is InputEventScreenTouch) and event.is_pressed()
	if pressed and not (event is InputEventKey and event.echo):
		skipped = true


# --- shots -------------------------------------------------------------------

func _shot_storm() -> void:
	_drift = Assets.instance("boat_intact")
	if _drift == null:
		_drift = Assets.instance("boat_wreck")
	if _drift == null:
		_drift = Node3D.new()
	add_child(_drift)
	# A little cold light on the boat, so she reads against the black sea.
	var rim := OmniLight3D.new()
	rim.name = "Rim"
	rim.light_color = Color(0.6, 0.7, 0.95)
	rim.light_energy = 0.9
	rim.omni_range = 11.0
	rim.position = Vector3(-3.0, 4.5, -2.0)
	_drift.add_child(rim)
	var start := island.wreck_point(Vector3(0, -0.35, -64))
	var end := island.wreck_point(Vector3(0, -0.2, -5))
	_drift.global_transform = Transform3D(island.wreck.global_basis, start)
	# Wide and slow: the boat alone in the storm, the island far behind it.
	_follow = true
	_follow_offset = Vector3(-8.0, 3.0, -9.0)
	_orbit_speed = 0.07
	hud.fade(0.0, 2.0)
	_lightning(0.8)
	await _wait(1.2)
	await _line("intro_storm", 0.3)
	if skipped:
		return
	# The strike, and she starts to come apart.
	_orbit_speed = 0.0
	_follow_offset = Vector3(-7.5, 1.6, -6.5)
	_look_lift = 3.2
	await _strike()
	if skipped:
		return
	# Holed and dismasted, she drifts in to the island: slowly, on the swell.
	_follow_offset = Vector3(-6.5, 2.4, -7.0)
	_look_lift = 1.0
	var tw := _tween()
	tw.tween_property(_drift, "global_position", end, 14.0).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	_lightning(5.5)
	var t0 := _clock
	await _wait(1.0)
	await _line("intro_sea", 0.5)
	await _wait(14.0 - (_clock - t0))
	_follow = false


## Lightning hits the top of the mast: the bolt, a blinding flash, thunder
## and an electric crackle with sparks, the sail burning; then the mast top
## snaps and falls over the side and the planks burst out of the hull.
func _strike() -> void:
	var top := _drift.find_child("mast_top", true, false) as Node3D
	var tip := (top.global_transform * Vector3(0, 2.3, 0)) if top else _drift.global_position + Vector3(0, 4.5, 0)
	await _wait(0.4)
	_bolt(tip)
	var flash := OmniLight3D.new()
	flash.light_color = Color(0.85, 0.9, 1.0)
	flash.light_energy = 30.0
	flash.omni_range = 45.0
	add_child(flash)
	flash.global_position = tip + Vector3(0, 2, 0)
	var base_moon: float = main.moon.light_energy if main.moon else 0.0
	if main.moon:
		main.moon.light_energy = 5.0
	var fade := _tween()
	fade.tween_property(flash, "light_energy", 0.0, 0.7).set_ease(Tween.EASE_OUT)
	if main.moon:
		fade.parallel().tween_property(main.moon, "light_energy", base_moon, 0.7)
	Sfx.play("thunder", 6.0, 1.15)
	Sfx.play("zap", 2.0)
	_sparks(tip, 90, Color(0.75, 0.85, 1.0))
	_shake(0.6, 0.25)
	_line("intro_strike", 0.0)
	await _wait(0.45)
	# The sail catches fire.
	if top:
		var fire := _flames(top, Vector3(0.05, 1.3, -0.4))
		get_tree().create_timer(3.5).timeout.connect(func(): if is_instance_valid(fire): fire.emitting = false)
	await _wait(0.4)
	# The top of the mast snaps and topples over the port bow (across the
	# shot), then breaks away and sinks behind the boat.
	Sfx.play("creak", 2.0, 0.6)
	Sfx.play("drop", 2.0, 0.5)
	if top:
		var rest := top.basis
		var axis := Vector3(1, 0, 1).normalized()
		var fall := _tween()
		fall.tween_method(func(a: float): top.basis = Basis(axis, a) * rest, 0.0, 1.75, 1.5).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
		fall.tween_callback(func():
			Sfx.play("splash", 2.0, 0.9)
			_splash(top.global_transform * Vector3(0, 1.6, 0))
			top.reparent(self, true)
			var sink := _tween().set_parallel(true)
			sink.tween_property(top, "global_position:y", top.global_position.y - 4.0, 4.5).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
			var lying := top.global_basis
			sink.tween_method(func(a: float): top.global_basis = Basis(Vector3.UP, a) * lying, 0.0, 0.4, 4.5)
			sink.chain().tween_callback(top.queue_free))
	await _wait(0.5)
	# The hull splits: planks burst out of the port side and she heels over.
	Sfx.play("fix", 4.0, 0.45)
	var side := _drift.global_basis * Vector3(-1, 0, 0)
	for k in 8:
		var plank := _drift.find_child("plank_%d" % k, true, false) as Node3D
		if plank == null:
			continue
		var v := side * randf_range(2.5, 4.5) + Vector3(0, randf_range(2.0, 4.0), 0) + _drift.global_basis.z * randf_range(-1.0, 1.0)
		plank.reparent(self, true)
		_debris.append([plank, v, Vector3(randf(), randf(), randf()).normalized(), randf_range(4.0, 9.0)])
	var hole := _drift.global_transform * Vector3(-0.8, 0.6, 0.4)
	_sparks(hole, 40, Color(0.6, 0.45, 0.3))
	_smoke(hole)
	var heel := _tween()
	heel.tween_method(func(v: float): _list = v, 0.0, -0.3, 1.6).set_trans(Tween.TRANS_SINE)
	await _wait(2.2)


## A jagged bolt from the sky down to `to`, flickering twice.
func _bolt(to: Vector3) -> void:
	var bolt := Node3D.new()
	add_child(bolt)
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = Color(0.85, 0.92, 1.0)
	m.emission_enabled = true
	m.emission = Color(0.7, 0.85, 1.0)
	m.emission_energy_multiplier = 6.0
	m.disable_fog = true
	# A random walk up from the mast tip to the clouds: short zig-zag steps,
	# with a few forks breaking off sideways.
	var points: Array[Vector3] = [to]
	var p := to
	var lean := Vector3(randf_range(-0.3, 0.3), 0, randf_range(-0.3, 0.3))
	while p.y < to.y + 45.0:
		var step := randf_range(0.7, 1.7)
		p += Vector3(randf_range(-0.8, 0.8), step, randf_range(-0.8, 0.8)) + lean * step
		points.append(p)
	for i in points.size() - 1:
		_segment(bolt, points[i], points[i + 1], 0.06, m)
	for i: int in [3, 6, 10, 15]:
		if i >= points.size():
			continue
		var a := points[i]
		var out := Vector3(randf_range(-1, 1), 0, randf_range(-1, 1)).normalized()
		for _k in 3:
			var b := a + out * randf_range(0.8, 1.6) + Vector3(randf_range(-0.4, 0.4), -randf_range(0.6, 1.3), randf_range(-0.4, 0.4))
			_segment(bolt, a, b, 0.03, m)
			a = b
	# A wide faint glow around the core.
	var glow := StandardMaterial3D.new()
	glow.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	glow.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	glow.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	glow.albedo_color = Color(0.45, 0.6, 1.0, 0.35)
	glow.disable_fog = true
	for i in points.size() - 1:
		_segment(bolt, points[i], points[i + 1], 0.22, glow)
	# Real lightning flickers: on, off, on again, off, a last pulse.
	var tw := _tween()
	tw.tween_callback(func(): bolt.visible = false).set_delay(0.12)
	tw.tween_callback(func(): bolt.visible = true).set_delay(0.06)
	tw.tween_callback(func(): bolt.visible = false).set_delay(0.18)
	tw.tween_callback(func(): bolt.visible = true).set_delay(0.05)
	tw.tween_callback(bolt.queue_free).set_delay(0.1)


func _segment(parent: Node3D, a: Vector3, b: Vector3, r: float, m: Material) -> void:
	var mi := MeshInstance3D.new()
	var c := CylinderMesh.new()
	c.top_radius = r
	c.bottom_radius = r
	c.height = a.distance_to(b)
	c.radial_segments = 5
	c.rings = 1
	mi.mesh = c
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	var dir := (b - a).normalized()
	var x := dir.cross(Vector3.FORWARD if absf(dir.z) < 0.9 else Vector3.RIGHT).normalized()
	mi.global_transform = Transform3D(Basis(x, dir, x.cross(dir)), (a + b) * 0.5)


func _sparks(at: Vector3, amount: int, color: Color) -> void:
	var p := CPUParticles3D.new()
	p.amount = amount
	p.lifetime = 1.0
	p.one_shot = true
	p.explosiveness = 0.9
	p.local_coords = false
	p.spread = 180.0
	p.initial_velocity_min = 2.0
	p.initial_velocity_max = 7.0
	p.gravity = Vector3(0, -9.0, 0)
	var ramp := Gradient.new()
	ramp.set_color(0, Color(color.r, color.g, color.b, 1.0))
	ramp.set_color(1, Color(1.0, 0.4, 0.1, 0.0))
	p.color_ramp = ramp
	p.mesh = _dot_mesh(0.07, true)
	add_child(p)
	p.global_position = at
	p.emitting = true
	get_tree().create_timer(2.0).timeout.connect(p.queue_free)


func _flames(parent: Node3D, at: Vector3) -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.amount = 40
	p.lifetime = 0.8
	p.local_coords = false
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	p.emission_box_extents = Vector3(0.1, 0.8, 0.5)
	p.direction = Vector3.UP
	p.spread = 15.0
	p.initial_velocity_min = 1.0
	p.initial_velocity_max = 2.2
	p.gravity = Vector3(0, 1.5, 0)
	var ramp := Gradient.new()
	ramp.set_color(0, Color(1.0, 0.8, 0.3, 1.0))
	ramp.set_color(1, Color(0.9, 0.2, 0.05, 0.0))
	p.color_ramp = ramp
	p.mesh = _dot_mesh(0.3, true)
	parent.add_child(p)
	p.position = at
	p.emitting = true
	var light := OmniLight3D.new()
	light.light_color = Color(1.0, 0.5, 0.2)
	light.light_energy = 3.0
	light.omni_range = 8.0
	p.add_child(light)
	var tw := _tween()
	tw.tween_property(light, "light_energy", 0.0, 3.5)
	return p


func _smoke(at: Vector3) -> void:
	var p := CPUParticles3D.new()
	p.amount = 20
	p.lifetime = 3.0
	p.local_coords = false
	p.direction = Vector3.UP
	p.spread = 25.0
	p.initial_velocity_min = 0.6
	p.initial_velocity_max = 1.4
	p.gravity = Vector3(0.6, 0.3, 0)
	var curve := Curve.new()
	curve.add_point(Vector2(0.0, 0.4))
	curve.add_point(Vector2(1.0, 1.5))
	p.scale_amount_curve = curve
	var ramp := Gradient.new()
	ramp.set_color(0, Color(0.3, 0.3, 0.3, 0.5))
	ramp.set_color(1, Color(0.2, 0.2, 0.2, 0.0))
	p.color_ramp = ramp
	p.mesh = _dot_mesh(1.2, false)
	add_child(p)
	p.global_position = at
	p.emitting = true
	get_tree().create_timer(4.0).timeout.connect(func(): p.emitting = false)
	get_tree().create_timer(8.0).timeout.connect(p.queue_free)


## White water thrown up where something heavy hits the sea.
func _splash(at: Vector3) -> void:
	var p := CPUParticles3D.new()
	p.amount = 50
	p.lifetime = 1.2
	p.one_shot = true
	p.explosiveness = 0.95
	p.local_coords = false
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	p.emission_sphere_radius = 0.8
	p.direction = Vector3.UP
	p.spread = 35.0
	p.initial_velocity_min = 2.5
	p.initial_velocity_max = 5.5
	p.gravity = Vector3(0, -9.8, 0)
	var ramp := Gradient.new()
	ramp.set_color(0, Color(0.75, 0.82, 0.9, 0.8))
	ramp.set_color(1, Color(0.6, 0.7, 0.8, 0.0))
	p.color_ramp = ramp
	p.mesh = _dot_mesh(0.35, false)
	add_child(p)
	p.global_position = Vector3(at.x, 0.0, at.z)
	p.emitting = true
	get_tree().create_timer(2.0).timeout.connect(p.queue_free)


func _dot_mesh(size: float, additive: bool) -> QuadMesh:
	var mesh := QuadMesh.new()
	mesh.size = Vector2(size, size)
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.vertex_color_use_as_albedo = true
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.albedo_texture = Campfire._soft_dot()
	if additive:
		m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		m.albedo_color = Color(2.0, 1.8, 1.6)
	else:
		m.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	mesh.material = m
	return mesh


## A short shudder of the camera (`amount` metres for `seconds`).
func _shake(seconds: float, amount: float) -> void:
	var tw := _tween()
	var steps := int(seconds / 0.04)
	for i in steps:
		var a := amount * (1.0 - float(i) / steps)
		tw.tween_property(cam, "h_offset", randf_range(-a, a), 0.04)
		tw.parallel().tween_property(cam, "v_offset", randf_range(-a, a), 0.04)
	tw.tween_property(cam, "h_offset", 0.0, 0.05)
	tw.parallel().tween_property(cam, "v_offset", 0.0, 0.05)


func _shot_impact() -> void:
	_drift.global_transform = island.wreck.global_transform
	var rim := _drift.get_node_or_null("Rim")
	if rim:
		rim.queue_free()
	cam.global_position = island.wreck_point(Vector3(4.5, 2.0, -6.0))
	cam.look_at(island.wreck.global_position + Vector3(0, 0.6, 0))
	Sfx.play("drop", 6.0, 0.5)
	Sfx.play("fix", 0.0, 0.6)
	var base := cam.global_position
	var shake := 0.0
	while shake < 0.45 and not skipped:
		cam.global_position = base + Vector3(randf_range(-0.15, 0.15), randf_range(-0.1, 0.1), randf_range(-0.15, 0.15))
		await get_tree().process_frame
		shake += get_process_delta_time()
	cam.global_position = base
	await _wait(0.6)
	await hud.fade(1.0, 0.8)
	await _wait(1.2)


func _shot_wake() -> void:
	_drift.queue_free()
	_drift = null
	island.wreck.visible = true
	var bow := island.wreck.global_basis.z
	var yaw := atan2(-bow.x, -bow.z)
	# Lying in the bottom of the boat, looking up at the sky.
	cam.global_position = island.wreck_point(Vector3(0.0, 0.55, -1.2))
	cam.rotation = Vector3(deg_to_rad(75), yaw, 0)
	Sfx.play("breath", -2.0)
	# Blink awake.
	await hud.fade(0.6, 1.2)
	await hud.fade(1.0, 0.2)
	await hud.fade(0.3, 0.8)
	await hud.fade(0.85, 0.25)
	await hud.fade(0.0, 1.0)
	await _line("intro_alive", 0.2)
	# Sit up and look at the island.
	var tw := _tween().set_parallel(true)
	tw.tween_property(cam, "rotation:x", deg_to_rad(-4), 2.6).set_trans(Tween.TRANS_SINE)
	tw.tween_property(cam, "global_position", island.wreck_point(Vector3(0.0, 1.15, -0.9)), 2.6).set_trans(Tween.TRANS_SINE)
	await _wait(2.8)
	Sfx.play("breath", -6.0, 0.9)
	var look := _tween()
	look.tween_property(cam, "rotation:y", yaw + 0.5, 1.6).set_trans(Tween.TRANS_SINE)
	look.tween_property(cam, "rotation:y", yaw - 0.35, 2.2).set_trans(Tween.TRANS_SINE)
	await _wait(1.8)
	Sfx.play("hum", -16.0, 0.85)
	await _wait(0.6)
	await _line("intro_hum", 0.2)


func _shot_flashlight() -> void:
	# Something glints at your feet.
	_torch = Assets.instance("flashlight")
	if _torch == null:
		_torch = Node3D.new()
	add_child(_torch)
	_torch.global_position = island.wreck_point(Vector3(0.25, 0.62, 0.15))
	_torch.rotation = Vector3(0, randf() * TAU, PI / 2)
	var down := _tween().set_parallel(true)
	down.tween_property(cam, "rotation:x", deg_to_rad(-55), 1.2).set_trans(Tween.TRANS_SINE)
	down.tween_property(cam, "rotation:y", cam.rotation.y + 0.25, 1.2).set_trans(Tween.TRANS_SINE)
	await _wait(1.6)
	_line("intro_torch")
	# Bring it up into your hand.
	var hand := cam.global_transform * Vector3(0.22, -0.2, -0.5)
	var pick := _tween().set_parallel(true)
	pick.tween_property(_torch, "global_position", hand, 0.9).set_trans(Tween.TRANS_SINE)
	pick.tween_property(_torch, "global_rotation", cam.global_rotation + Vector3(0, PI, 0), 0.9)
	pick.tween_property(cam, "rotation:x", deg_to_rad(-15), 0.9).set_trans(Tween.TRANS_SINE)
	await _wait(1.0)
	_torch.reparent(cam)
	_torch.position = Vector3(0.22, -0.2, -0.45)
	_torch.rotation = Vector3(0, PI, 0)
	# Click... click. On.
	_torch_light = SpotLight3D.new()
	_torch_light.light_color = Color(1.0, 0.93, 0.78)
	_torch_light.spot_range = 22.0
	_torch_light.spot_angle = 30.0
	_torch_light.light_energy = 0.0
	cam.add_child(_torch_light)
	Sfx.play("click")
	await _wait(0.5)
	Sfx.play("click")
	for e: float in [2.5, 0.0, 3.0, 0.4, 3.2]:
		_torch_light.light_energy = e
		await _wait(0.08)
	await _wait(0.6)


func _shot_step_out() -> void:
	var eye := island.wreck_spawn + Vector3(0, Player.STAND_EYE, 0)
	var walk := _tween().set_parallel(true)
	walk.tween_property(cam, "global_position", eye, 3.0).set_trans(Tween.TRANS_SINE)
	walk.tween_property(cam, "rotation", Vector3(deg_to_rad(-2), island.wreck_spawn_yaw, 0), 3.0).set_trans(Tween.TRANS_SINE)
	for i in 5:
		await _wait(0.55)
		Sfx.play("step", -10.0, randf_range(0.9, 1.1))
	await _wait(0.3)
	# Turn back: the flashlight finds the hole in the hull and the dry motor.
	var hole := island.wreck_point(HOLE)
	var turn := _tween()
	turn.tween_property(cam, "rotation", _look_rot(cam.global_position, hole), 1.4).set_trans(Tween.TRANS_SINE)
	await _wait(1.5)
	var motor := _tween()
	motor.tween_property(cam, "rotation", _look_rot(cam.global_position, island.wreck_point(MOTOR)), 2.6).set_trans(Tween.TRANS_SINE).set_delay(2.0)
	await _line("intro_boat", 0.3)
	# And face the jungle.
	var back := _tween()
	back.tween_property(cam, "rotation", Vector3(deg_to_rad(-2), _near_angle(cam.rotation.y, island.wreck_spawn_yaw), 0), 1.6).set_trans(Tween.TRANS_SINE)
	await _wait(1.4)
	hud.show_card("ESCAPE THE BLACK", "Day 1. Find a way off this island before he finds you.", true)
	await _line("intro_title", 0.6)
	await _wait(0.6)
	hud.hide_card()


# --- helpers -----------------------------------------------------------------

func _process(delta: float) -> void:
	_clock += delta
	if _drift and is_instance_valid(_drift):
		var t := _clock
		var basis := island.wreck.global_basis
		# Rolling on the swell (and heeled over once she is holed).
		_drift.global_basis = basis * Basis.from_euler(Vector3(sin(t * 1.3) * 0.08, 0, sin(t * 0.9) * 0.12 + _list))
		if _follow:
			_orbit += _orbit_speed * delta
			var target := _drift.global_position + basis * (Basis(Vector3.UP, _orbit) * _follow_offset)
			var k := 1.0 - exp(-delta * 3.0)
			cam.global_position = cam.global_position.lerp(target, k) if cam.global_position != Vector3.ZERO else target
			var look := cam.global_transform.looking_at(_drift.global_position + Vector3(0, _look_lift, 0) + basis.z * 2.0, Vector3.UP)
			cam.global_basis = cam.global_basis.slerp(look.basis.orthonormalized(), 1.0 - exp(-delta * 5.0)).orthonormalized()
	# Planks blown out of the hull: they fly, spin, splash down and float.
	for d: Array in _debris:
		var n := d[0] as Node3D
		if not is_instance_valid(n):
			continue
		var v: Vector3 = d[1]
		if n.global_position.y > -0.05:
			v.y -= 9.8 * delta
			n.rotate(d[2], d[3] * delta)
		else:
			if v.y < -1.0:
				Sfx.play_3d("splash", n.global_position, -6.0, randf_range(1.2, 1.6))
			v = Vector3(v.x * 0.96, 0.0, v.z * 0.96)
			n.global_position.y = -0.05 + sin(_clock * 2.0 + d[3]) * 0.04
		d[1] = v
		n.global_position += v * delta


func _lightning(at: float) -> void:
	await _wait(at)
	if skipped or main.moon == null:
		return
	var base: float = main.moon.light_energy
	for e: float in [4.0, 0.2, 3.0, base]:
		main.moon.light_energy = e
		await _wait(0.07)
	main.moon.light_energy = base
	await _wait(0.5)
	Sfx.play("thunder", -2.0, randf_range(0.85, 1.05))


func _tween() -> Tween:
	var tw := create_tween()
	_tweens.append(tw)
	return tw


## Waits in game time (in step with the tweens, even on a slow device).
func _wait(seconds: float) -> void:
	var t := 0.0
	while not skipped and t < seconds:
		await get_tree().process_frame
		t += get_process_delta_time()


## Narrator: plays a voice line with its subtitle and waits until it ends.
## Without the audio file the subtitle stays up for a reading-speed time.
func _line(id: String, pause := 0.0) -> void:
	if skipped:
		return
	var text := Sfx.voice_text(id)
	var length := Sfx.voice(id)
	if length <= 0.0:
		length = maxf(1.6, text.length() * 0.065)
	hud.subtitle(text, length + 0.4)
	await _wait(length + pause)


## Camera rotation that looks from `from` at `target`, turning the short way.
func _look_rot(from: Vector3, target: Vector3) -> Vector3:
	var d := target - from
	var yaw := atan2(-d.x, -d.z)
	var pitch := atan2(d.y, Vector2(d.x, d.z).length())
	return Vector3(pitch, _near_angle(cam.rotation.y, yaw), 0)


func _near_angle(from: float, to: float) -> float:
	return from + wrapf(to - from, -PI, PI)


func _finish() -> void:
	if _done:
		return
	_done = true
	if skipped:
		Sfx.stop_voice()
	for tw in _tweens:
		if tw.is_valid():
			tw.kill()
	if _drift and is_instance_valid(_drift):
		_drift.queue_free()
	island.wreck.visible = true
	hud.hide_card()
	hud.set_cinematic(false)
	player.respawn(island.wreck_spawn, island.wreck_spawn_yaw)
	player.camera.make_current()
	player.set_flashlight(true)
	main.apply_darkness()
	await hud.fade(0.0, 0.6)
	finished.emit()
