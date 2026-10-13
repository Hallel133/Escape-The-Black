class_name PlayerActions
extends Node
## Actions you can see, in first person: the hand (and the item in it) does
## the work - pouring, hammering, placing, fitting, cutting, lighting,
## eating, pulling a cord. The view turns to the work first, and the game
## only counts the action when its animation is done. While acting you can
## look around but not walk. A catch (or any teleport) cancels it: nothing
## is counted and the item stays in your hand.

## Tests set this to finish every action at once.
static var instant := false

const HAND_POS := Vector3(0.32, -0.3, -0.55)
const HAND_ROT := Vector3(0.2, -0.4, 0.0)

var player: Player
var busy := false
var _id := 0
var _tweens: Array[Tween] = []
var _temp: Array[Node] = []


func setup(p: Player) -> PlayerActions:
	player = p
	return self


## Stops the current action without counting it.
func cancel() -> void:
	if not busy:
		return
	_id += 1
	_restore()


## Plays `kind` at the world point `target`. `on_hit(i)` is called on every
## blow of a hammer or a blade. `prop` is the thing in the world being used
## (the food being eaten). Returns true if it finished.
func run(kind: String, target: Vector3, on_hit := Callable(), prop: Node3D = null) -> bool:
	if busy:
		return false
	if instant:
		if on_hit.is_valid():
			for i in 3:
				on_hit.call(i)
		return true
	_id += 1
	var id := _id
	busy = true
	player.acting = true
	player.show_hand(true)
	if not await _face(target, 0.3, id):
		return false
	var ok := false
	match kind:
		"pour":
			ok = await _pour(target, id)
		"hammer":
			ok = await _blows(target, id, on_hit, "hammer_hit", false)
		"cut":
			ok = await _blows(target, id, on_hit, "chop", true)
		"insert":
			ok = await _insert(target, id)
		"light":
			ok = await _light(target, id)
		"eat":
			ok = await _eat(prop, id)
		"pull":
			ok = await _pull(target, id)
		_:
			ok = await _place(target, id)
	if not ok or id != _id:
		return false
	await _to(HAND_POS, HAND_ROT, 0.25, id)
	_restore()
	return id == _id


# --- the actions -----------------------------------------------------------------

## Tips the can over the target and pours: a stream of liquid and a glug.
func _pour(target: Vector3, id: int) -> bool:
	if not await _to(Vector3(0.14, -0.3, -0.85), Vector3(0.25, -0.15, -1.45), 0.5, id):
		return false
	var spout := player.hand.global_transform * Vector3(0.07, 0.3, 0.0)
	var stream := _particles(spout, Vector3.DOWN, 50, 0.7, Color(0.75, 0.48, 0.12, 0.85), 0.05, 3.0)
	stream.gravity = Vector3(0, -12, 0)
	var glug := Sfx.make_loop("pour", player, -4.0)
	glug.call("play")
	var t := 0.0
	while t < 1.6:
		if not await _hold(0.1, id):
			glug.queue_free()
			return false
		t += 0.1
		stream.global_position = player.hand.global_transform * Vector3(0.07, 0.3, 0.0)
		# Small sway while pouring.
		player.hand.rotation.z = -1.45 + sin(t * 9.0) * 0.06
	stream.emitting = false
	glug.queue_free()
	return await _to(Vector3(0.16, -0.3, -0.75), Vector3(0.2, -0.2, -0.3), 0.3, id)


## Three blows: raise, strike, a knock and splinters (or leaves) where it lands.
func _blows(target: Vector3, id: int, on_hit: Callable, sound: String, blade: bool) -> bool:
	for i in 3:
		var up_rot := Vector3(-0.9, -0.3, 0.25) if not blade else Vector3(-0.6, -0.9, 0.9)
		if not await _to(Vector3(0.24, -0.1, -0.48), up_rot, 0.24, id, Tween.EASE_OUT):
			return false
		var down_rot := Vector3(0.95, -0.2, 0.0) if not blade else Vector3(0.6, 0.2, -0.6)
		if not await _to(Vector3(0.1, -0.32, -0.66), down_rot, 0.1, id, Tween.EASE_IN):
			return false
		Sfx.play_3d(sound, target, 2.0, randf_range(0.9, 1.1))
		NoiseBus.emit_noise(target, 0.9, "player")
		_burst(target, Color(0.55, 0.38, 0.2) if not blade else Color(0.3, 0.55, 0.15), 18, blade)
		if not blade:
			_spark(target)
		_shake(0.04)
		if on_hit.is_valid():
			on_hit.call(i)
		if not await _hold(0.12, id):
			return false
	return true


## Holds the item out, sends it to the target and gives it a twist.
func _place(target: Vector3, id: int) -> bool:
	if not await _to(Vector3(0.14, -0.24, -0.75), Vector3(0.3, -0.2, 0.0), 0.35, id):
		return false
	_fly_item(target, 0.45)
	Sfx.play_3d("pickup", target, -4.0, 0.7)
	return await _hold(0.5, id)


func _insert(target: Vector3, id: int) -> bool:
	if not await _to(Vector3(0.1, -0.25, -0.72), Vector3(0.35, -0.1, 0.0), 0.35, id):
		return false
	_fly_item(target, 0.3)
	if not await _hold(0.32, id):
		return false
	for k in 2:
		Sfx.play_3d("click", target, -2.0, 0.8 + k * 0.2)
		if not await _to(Vector3(0.1, -0.25, -0.74), Vector3(0.35, -0.1, 0.7), 0.15, id):
			return false
		if not await _to(Vector3(0.1, -0.25, -0.74), Vector3(0.35, -0.1, -0.3), 0.15, id):
			return false
	return true


## Flick the lighter: a spark, a flame, then hold it to the wick.
func _light(target: Vector3, id: int) -> bool:
	if not await _to(Vector3(0.08, -0.2, -0.48), Vector3(0.1, -0.1, 0.0), 0.3, id):
		return false
	Sfx.play("flick", -2.0)
	var flame := Node3D.new()
	player.hand.add_child(flame)
	_temp.append(flame)
	flame.position = Vector3(0.0, 0.06, 0.0)
	var core := LowPoly.mesh(flame, LowPoly.sphere(0.012, 8, 6), Color(1.0, 0.7, 0.3), Vector3.ZERO, Vector3.ZERO, 8.0)
	core.scale = Vector3(1, 2.2, 1)
	var glow := OmniLight3D.new()
	glow.light_color = Color(1.0, 0.65, 0.3)
	glow.light_energy = 1.5
	glow.omni_range = 3.0
	flame.add_child(glow)
	_spark(player.hand.global_position + Vector3(0, 0.06, 0))
	if not await _hold(0.45, id):
		return false
	if not await _to(Vector3(0.05, -0.18, -0.85), Vector3(0.2, -0.1, 0.0), 0.35, id):
		return false
	_spark(target)
	return await _hold(0.45, id)


## Brings the food up and takes three bites.
func _eat(prop: Node3D, id: int) -> bool:
	if prop == null:
		return await _hold(0.8, id)
	var food := prop.duplicate() as Node3D
	player.camera.add_child(food)
	_temp.append(food)
	food.global_transform = prop.global_transform
	prop.visible = false
	var tw := _tween()
	tw.tween_property(food, "position", Vector3(0.0, -0.16, -0.36), 0.35).set_trans(Tween.TRANS_SINE)
	tw.parallel().tween_property(food, "scale", Vector3.ONE * 0.7, 0.35)
	if not await _hold(0.4, id):
		prop.visible = true
		return false
	for k in 3:
		Sfx.play("eat", -6.0, randf_range(0.9, 1.15))
		var bite := _tween()
		bite.tween_property(food, "position:z", -0.24, 0.1)
		bite.tween_property(food, "position:z", -0.36, 0.12)
		bite.parallel().tween_property(food, "scale", Vector3.ONE * (0.55 - k * 0.17), 0.12)
		if not await _hold(0.32, id):
			prop.visible = true
			return false
	food.visible = false
	return true


## Grab the starter cord and yank it, twice.
func _pull(target: Vector3, id: int) -> bool:
	if not await _to(Vector3(0.12, -0.28, -0.85), Vector3(0.4, -0.2, 0.0), 0.4, id):
		return false
	for k in 2:
		Sfx.play_3d("motor_pull", target, 1.0, 1.0 + k * 0.08)
		if not await _to(Vector3(0.3, -0.18, -0.2), Vector3(-0.2, -0.6, 0.2), 0.16, id, Tween.EASE_OUT):
			return false
		_shake(0.03)
		if not await _to(Vector3(0.12, -0.28, -0.85), Vector3(0.4, -0.2, 0.0), 0.3, id):
			return false
	return true


# --- helpers ---------------------------------------------------------------------

## Turns the view to look at `target`.
func _face(target: Vector3, seconds: float, id: int) -> bool:
	var d := target - player.camera.global_position
	if d.length() < 0.3:
		return true
	var yaw := atan2(-d.x, -d.z)
	var pitch := clampf(atan2(d.y, Vector2(d.x, d.z).length()), -1.2, 1.0)
	var from_yaw := player.rotation.y
	var to_yaw := from_yaw + wrapf(yaw - from_yaw, -PI, PI)
	var from_pitch := player.head.rotation.x
	var tw := _tween()
	tw.tween_method(func(k: float): player.set_look(lerpf(from_yaw, to_yaw, k), lerpf(from_pitch, pitch, k)), 0.0, 1.0, seconds).set_trans(Tween.TRANS_SINE)
	return await _hold(seconds, id)


## Moves the hand (camera space) and waits for it.
func _to(pos: Vector3, rot: Vector3, seconds: float, id: int, ease := Tween.EASE_IN_OUT) -> bool:
	var tw := _tween().set_parallel(true)
	tw.tween_property(player.hand, "position", pos, seconds).set_trans(Tween.TRANS_SINE).set_ease(ease)
	tw.tween_property(player.hand, "rotation", rot, seconds).set_trans(Tween.TRANS_SINE).set_ease(ease)
	return await _hold(seconds, id)


## Waits `seconds` of game time; false if the action was cancelled meanwhile.
func _hold(seconds: float, id: int) -> bool:
	var t := 0.0
	while t < seconds:
		await get_tree().process_frame
		if id != _id or not is_inside_tree():
			return false
		if not get_tree().paused:
			t += get_process_delta_time()
	return id == _id


func _tween() -> Tween:
	var tw := create_tween()
	_tweens.append(tw)
	return tw


## A copy of the held item flies from the hand to `target`; the real one is
## hidden meanwhile (and shown again if the action is cancelled).
func _fly_item(target: Vector3, seconds: float) -> void:
	var item := player.held_model()
	if item == null:
		return
	var copy := item.duplicate() as Node3D
	get_tree().current_scene.add_child(copy)
	_temp.append(copy)
	copy.global_transform = item.global_transform
	for mi in copy.find_children("*", "MeshInstance3D", true, false):
		(mi as MeshInstance3D).layers = 1
	item.visible = false
	var tw := _tween()
	tw.tween_property(copy, "global_position", target, seconds).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tw.parallel().tween_property(copy, "scale", copy.scale * 0.8, seconds)


func _particles(at: Vector3, dir: Vector3, amount: int, life: float, color: Color, size: float, speed: float) -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.amount = amount
	p.lifetime = life
	p.local_coords = false
	p.direction = dir
	p.spread = 6.0
	p.initial_velocity_min = speed * 0.7
	p.initial_velocity_max = speed
	var mesh := QuadMesh.new()
	mesh.size = Vector2(size, size)
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.albedo_texture = Campfire._soft_dot()
	m.albedo_color = color
	mesh.material = m
	p.mesh = mesh
	get_tree().current_scene.add_child(p)
	_temp.append(p)
	p.global_position = at
	p.emitting = true
	return p


## Splinters (or shredded leaves) flying off where a blow lands.
func _burst(at: Vector3, color: Color, amount: int, leaves: bool) -> void:
	var p := CPUParticles3D.new()
	p.amount = amount
	p.lifetime = 0.9
	p.one_shot = true
	p.explosiveness = 0.9
	p.local_coords = false
	p.direction = Vector3.UP
	p.spread = 70.0
	p.initial_velocity_min = 1.5
	p.initial_velocity_max = 3.5
	p.gravity = Vector3(0, -9.0 if not leaves else -2.5, 0)
	p.angular_velocity_min = -400.0
	p.angular_velocity_max = 400.0
	var mesh := BoxMesh.new()
	mesh.size = Vector3(0.025, 0.006, 0.07) if not leaves else Vector3(0.05, 0.003, 0.05)
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = 0.9
	mesh.material = m
	p.mesh = mesh
	get_tree().current_scene.add_child(p)
	p.global_position = at
	p.emitting = true
	get_tree().create_timer(1.5).timeout.connect(p.queue_free)


## A quick bright spark (metal on metal, the lighter wheel).
func _spark(at: Vector3) -> void:
	var fx := Node3D.new()
	get_tree().current_scene.add_child(fx)
	fx.global_position = at
	var l := OmniLight3D.new()
	l.light_color = Color(1.0, 0.85, 0.5)
	l.light_energy = 3.0
	l.omni_range = 2.5
	fx.add_child(l)
	var tw := fx.create_tween()
	tw.tween_property(l, "light_energy", 0.0, 0.12)
	tw.tween_callback(fx.queue_free)


## A small kick of the view (each blow lands).
func _shake(amount: float) -> void:
	var cam := player.camera
	var tw := _tween()
	tw.tween_property(cam, "h_offset", amount, 0.04)
	tw.tween_property(cam, "v_offset", -amount, 0.04)
	tw.tween_property(cam, "h_offset", 0.0, 0.08)
	tw.parallel().tween_property(cam, "v_offset", 0.0, 0.08)


## Puts the hand back and drops anything temporary.
func _restore() -> void:
	for tw in _tweens:
		if tw.is_valid():
			tw.kill()
	_tweens.clear()
	for n in _temp:
		if is_instance_valid(n):
			n.queue_free()
	_temp.clear()
	player.hand.position = HAND_POS
	player.hand.rotation = HAND_ROT
	player.camera.h_offset = 0.0
	player.camera.v_offset = 0.0
	var item := player.held_model()
	if item:
		item.visible = true
	busy = false
	player.acting = false
	player.show_hand(player.held != "")
