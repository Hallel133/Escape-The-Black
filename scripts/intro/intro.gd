class_name IntroCutscene
extends Node3D
## Opening cutscene (about 30 s, any key or tap skips):
##   1. a broken boat drifts towards the island in a storm
##   2. it slams onto the beach
##   3. first person: you wake up in the wreck and sit up
##   4. you find a flashlight and switch it on
##   5. you climb out and face the jungle; the game begins by the wreck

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
	hud.subtitle("Press any key to skip", 2.5)

	await _shot_drift()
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

func _shot_drift() -> void:
	_drift = Assets.instance("boat_wreck")
	if _drift == null:
		_drift = Node3D.new()
	add_child(_drift)
	var start := island.wreck_point(Vector3(0, -0.45, -46))
	var end := island.wreck_point(Vector3(0, -0.2, -5))
	_drift.global_transform = Transform3D(island.wreck.global_basis, start)
	_follow = true
	hud.fade(0.0, 2.0)
	var tw := _tween()
	tw.tween_property(_drift, "global_position", end, 9.0).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
	_lightning(1.6)
	_lightning(6.2)
	hud.subtitle("The storm broke the mast three nights ago.", 4.0)
	await _wait(4.5)
	hud.subtitle("The sea finally gave up on you.", 4.0)
	await _wait(4.6)
	_follow = false


func _shot_impact() -> void:
	_drift.global_transform = island.wreck.global_transform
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
	hud.subtitle("...still alive.", 3.0)
	await _wait(1.5)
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
	hud.subtitle("Someone is humming in the trees.", 3.5)
	await _wait(2.4)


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
	hud.subtitle("A flashlight.", 2.0)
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
	await _wait(0.4)
	hud.show_card("ESCAPE THE BLACK", "Day 1. Find a way off this island before he finds you.")
	await _wait(3.2)
	hud.hide_card()


# --- helpers -----------------------------------------------------------------

func _process(_delta: float) -> void:
	if _drift and is_instance_valid(_drift):
		var t := Time.get_ticks_msec() / 1000.0
		var basis := island.wreck.global_basis
		_drift.global_basis = basis * Basis.from_euler(Vector3(sin(t * 1.3) * 0.08, 0, sin(t * 0.9) * 0.12))
		if _follow:
			var target := _drift.global_position + basis * Vector3(6.5, 2.4, -7.0)
			cam.global_position = cam.global_position.lerp(target, 0.08) if cam.global_position != Vector3.ZERO else target
			cam.look_at(_drift.global_position + Vector3(0, 0.5, 0) + basis.z * 4.0)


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


func _finish() -> void:
	if _done:
		return
	_done = true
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
