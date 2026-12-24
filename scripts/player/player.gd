class_name Player
extends CharacterBody3D
## First-person survivor. Holds one item at a time (like Granny).

signal held_changed(item_id: String)
signal pocket_changed(item_id: String)
## Emitted when touching down after a fall, with the downward speed (m/s).
signal landed(speed: float)
## A landing after a drop: how far you fell (from the highest point of the
## fall to where you landed) and how fast you hit the ground.
signal fell(height: float, speed: float)

const WALK_SPEED := 3.3
const CROUCH_SPEED := 1.7
const SPRINT_SPEED := 5.8
const STAND_EYE := 1.6
## Render layer for your own hand and what it holds: the flashlight skips it
## (it would burn them white at that distance); a soft light of its own does.
const HAND_LAYER := 1 << 1
const CROUCH_EYE := 0.95
const GRAVITY := 18.0
## About a 1 m jump.
const JUMP_VELOCITY := 6.0
## Grace time to jump just after running off an edge.
const COYOTE_TIME := 0.12
## Landing faster than this (m/s, about a 2.25 m drop) knocks you down.
const HARD_LANDING := 9.0
const ISLAND_LIMIT := 64.0
const REACH := 2.8

var held := ""
## Second item, in the satchel from the rarest fate leaf (GameState.two_hands).
var pocket := ""
var hidden_in: HideSpot = null
var crouching := false
var sprinting := false
var stamina := 1.0
var flashlight_on := true
## NIGHTMARE: the flashlight's batteries (1 = fresh, 0 = dead). They only
## drain in NIGHTMARE, while the light is on; Batteries (an item) refill them.
var battery := 1.0
const BATTERY_LIFE := 180.0
const FLASH_ENERGY := 3.2
var _flicker_t := 0.0
var input_locked := false
## Co-op: the menu is open (the game doesn't pause for it).
var menu_open := false
## Movement vector from the on-screen joystick (x = right, y = back).
var touch_move := Vector2.ZERO
var focus: Interactable = null

var head: Node3D
var camera: Camera3D
var flashlight: SpotLight3D
var hand: Node3D

var _ray: RayCast3D
var _yaw := 0.0
var _pitch := 0.0
var _step_t := 0.0
var _eye := STAND_EYE
var _light_before_hide := true
var _mouse_sens := 0.0025
var _last_safe := Vector3.ZERO
var climbing := false
var _climb_id := 0
## Where you lie if you are caught on a ladder (its standable end).
var _climb_safe := Vector3.ZERO
var _off_ladder := false
## Busy with an animated action (pouring, hammering...): you can look, not walk.
var acting := false
## Co-op: down on the ground (caught, collapsed) until your partner helps
## you up; hauling your partner up.
var downed := false
## He has you, or you just collapsed: nothing you press does anything and
## whatever you were doing is over, until you wake up (respawn) or lie
## there `downed`. Stronger than input_locked, which a climb, a fall or a
## terminal takes and gives back by itself.
var helpless := false
var reviving := false
var _jumps := 0
var _lands := 0
var _land_hard := false
var _acts := 0
## Riding a vehicle (boat, raft, helicopter, the UFO's beam): you sit at a
## seat on it and move with it every frame; you can still look around.
var riding := false
var ride_node: Node3D
var ride_seat := Vector3.ZERO
var _ride_yaw := 0.0
var _saved_layers := Vector2i.ZERO
var _walk_id := 0
var actions: PlayerActions
var chalk: Chalk
## Knocked down by a hard landing (lying on the ground, then getting up).
var knocked_down := false
## The highest point since you last stood on the ground (fall height).
var _apex_y := 0.0
var _coyote := 0.0
## Field of view (the jumpscare pulls it in); the fall widens it from here.
var view_fov := 72.0
## 0..1: how much the walk bob and sway apply (eases in and out).
var _bob := 0.0
var _breath_t := 0.0
var _land_dip := 0.0
var _fall_look := 0.0


func _ready() -> void:
	add_to_group("player")
	collision_layer = GameState.L_PLAYER
	collision_mask = GameState.L_WORLD | GameState.L_DOOR | GameState.L_ROOF
	floor_max_angle = deg_to_rad(50)

	var cs := CollisionShape3D.new()
	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.35
	capsule.height = 1.75
	cs.shape = capsule
	cs.position.y = 0.875
	add_child(cs)

	head = Node3D.new()
	head.position.y = STAND_EYE
	add_child(head)
	camera = Camera3D.new()
	camera.fov = 72.0
	camera.near = 0.05
	camera.far = 260.0
	head.add_child(camera)
	camera.make_current()

	flashlight = SpotLight3D.new()
	flashlight.light_color = Color(1.0, 0.93, 0.78)
	flashlight.light_energy = 3.2
	flashlight.spot_range = 22.0
	flashlight.spot_angle = 30.0
	flashlight.spot_attenuation = 0.8
	flashlight.position = Vector3(0.2, -0.15, 0)
	# Shadows from the flashlight sell the jungle, but cost too much on phones.
	flashlight.shadow_enabled = not GameState.touch_mode
	flashlight.shadow_bias = 0.05
	flashlight.light_cull_mask = 0xFFFFF & ~HAND_LAYER
	camera.add_child(flashlight)
	var hand_light := OmniLight3D.new()
	hand_light.light_color = Color(1.0, 0.92, 0.8)
	hand_light.light_energy = 0.55
	hand_light.omni_range = 1.6
	hand_light.position = Vector3(0.05, 0.25, 0.1)
	hand_light.light_cull_mask = HAND_LAYER
	camera.add_child(hand_light)

	_ray = RayCast3D.new()
	_ray.target_position = Vector3(0, 0, -REACH)
	_ray.collision_mask = GameState.L_WORLD | GameState.L_INTERACT | GameState.L_DOOR | GameState.L_ROOF
	_ray.exclude_parent = true
	camera.add_child(_ray)

	hand = Node3D.new()
	hand.position = PlayerActions.HAND_POS
	hand.rotation = PlayerActions.HAND_ROT
	camera.add_child(hand)
	actions = PlayerActions.new()
	actions.name = "Actions"
	add_child(actions)
	actions.setup(self)
	chalk = Chalk.new()
	chalk.name = "Chalk"
	chalk.setup(self)
	add_child(chalk)

	if not GameState.touch_mode:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func set_look(yaw: float, pitch := 0.0) -> void:
	_yaw = yaw
	_pitch = pitch
	_apply_look()


func add_look(delta: Vector2) -> void:
	_yaw -= delta.x
	_pitch = clampf(_pitch - delta.y, -1.45, 1.45)
	_apply_look()


func _apply_look() -> void:
	rotation.y = _yaw
	head.rotation.x = _pitch


func _unhandled_input(event: InputEvent) -> void:
	if get_tree().paused or menu_open or helpless or downed or (input_locked and not riding):
		return
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		add_look(event.relative * _mouse_sens)
	elif event is InputEventMouseButton and event.pressed and not GameState.touch_mode:
		if Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
			get_viewport().set_input_as_handled()


func _process(delta: float) -> void:
	if riding:
		_follow_ride()
	_battery(delta)


func _physics_process(delta: float) -> void:
	if riding:
		_follow_ride()
		_apex_y = global_position.y
		return
	if helpless or downed:
		# Nothing here listens to the controls. Lying there you still fall
		# to the ground.
		focus = null
		_apex_y = global_position.y
		velocity = Vector3(0, 0.0 if helpless or is_on_floor() else velocity.y - GRAVITY * delta, 0)
		if downed and not helpless:
			move_and_slide()
		return
	_update_focus()
	if input_locked or menu_open or get_tree().paused:
		velocity = Vector3.ZERO
		# Climbing, hiding, cutscenes: being carried down isn't falling.
		if not get_tree().paused:
			_apex_y = global_position.y
		return
	if acting:
		# Doing something with your hands: stand still (gravity still works).
		velocity.x = 0.0
		velocity.z = 0.0
		velocity.y = -0.5 if is_on_floor() else velocity.y - GRAVITY * delta
		move_and_slide()
		return

	if Input.is_action_just_pressed("interact") and not chalk.takes_click():
		_use()
	if hidden_in:
		_eye = lerpf(_eye, hidden_in.cam_height, 10.0 * delta)
		head.position.y = _eye
		_apex_y = global_position.y
		return

	if Input.is_action_just_pressed("drop"):
		drop_item()
	if Input.is_action_just_pressed("swap"):
		swap_items()
	if Input.is_action_just_pressed("flashlight"):
		set_flashlight(not flashlight_on)
	if Input.is_action_just_pressed("crouch"):
		crouching = not crouching
	var want_jump := Input.is_action_just_pressed("jump")

	var input := Input.get_vector("move_left", "move_right", "move_forward", "move_back") + touch_move
	input = input.limit_length(1.0)
	var moving := input.length() > 0.1
	sprinting = Input.is_action_pressed("sprint") and moving and stamina > 0.05 and not crouching
	if sprinting:
		stamina = maxf(0.0, stamina - delta / 5.0)
	else:
		stamina = minf(1.0, stamina + delta / (3.0 if moving else 2.0))

	var speed := CROUCH_SPEED if crouching else (SPRINT_SPEED if sprinting else WALK_SPEED)
	if GameState.debug.fast:
		speed *= 3.0
	if GameState.debug.noclip:
		_fly(input, speed * 2.5, delta)
		return
	var dir := (global_basis * Vector3(input.x, 0, input.y))
	dir.y = 0
	dir = dir.normalized() * input.length()
	velocity.x = dir.x * speed
	velocity.z = dir.z * speed
	var airborne := not is_on_floor()
	if is_on_floor():
		velocity.y = -0.5
		_coyote = COYOTE_TIME
	else:
		velocity.y -= GRAVITY * delta
		_coyote -= delta
	# Jump: only from the ground (or just after leaving it), never in the air.
	if want_jump and _coyote > 0.0:
		_coyote = 0.0
		crouching = false
		velocity.y = JUMP_VELOCITY
		_jumps += 1
		_land_dip = 0.06
		Sfx.play("step", -12.0, 0.8)
		NoiseBus.emit_noise(global_position, 0.35, "player")
	var fall_speed := -velocity.y
	if airborne:
		_apex_y = maxf(_apex_y, global_position.y)
	move_and_slide()
	if airborne and is_on_floor() and fall_speed > 3.0:
		# Landing: the head dips with the impact, and hard landings knock you down.
		var height := maxf(0.0, _apex_y - global_position.y)
		_apex_y = global_position.y
		_land_dip = clampf(fall_speed * 0.018, 0.04, 0.22)
		Sfx.play("step", lerpf(-12.0, -2.0, clampf(fall_speed / 14.0, 0.0, 1.0)), 0.75)
		landed.emit(fall_speed)
		fell.emit(height, fall_speed)
		_lands += 1
		_land_hard = fall_speed > HARD_LANDING
		if fall_speed > HARD_LANDING:
			fall_down(clampf((height - 2.0) / 8.0, 0.0, 1.0))
			return
	elif is_on_floor():
		_apex_y = global_position.y

	# The island's barrier: stay out of deep water and off the open sea. It
	# checks the position itself, so jumping can't get you past it either.
	var island := _island()
	var outside := not island.allowed(global_position) if island else Vector2(global_position.x, global_position.z).length() > ISLAND_LIMIT
	if outside:
		global_position = _last_safe
		velocity = Vector3.ZERO
	elif is_on_floor():
		# Only remember spots you stood on: a mid-jump spot over the water
		# would leave you hovering there.
		_last_safe = global_position

	_eye = lerpf(_eye, CROUCH_EYE if crouching else STAND_EYE, 10.0 * delta)
	_land_dip = lerpf(_land_dip, 0.0, 9.0 * delta)
	# Walking: the head dips with every step and sways side to side once a
	# stride, more when running; standing still you just breathe.
	_bob = lerpf(_bob, 1.0 if moving and is_on_floor() else 0.0, 8.0 * delta)
	_breath_t += delta
	var stride_amp := clampf(speed / WALK_SPEED, 0.6, 1.8)
	var dip := -absf(sin(_step_t * PI)) * 0.05 * stride_amp + 0.025 * stride_amp
	var sway := sin(_step_t * PI) * 0.022 * stride_amp
	var breath := sin(_breath_t * 1.7) * 0.006
	head.position.y = _eye - _land_dip + dip * _bob + breath * (1.0 - _bob)
	head.position.x = sway * _bob
	camera.rotation.z = -sway * 0.35 * _bob
	# Falling: the view tips down towards the ground and widens a little.
	var falling := not is_on_floor() and velocity.y < -6.5
	_fall_look = lerpf(_fall_look, 1.0 if falling else 0.0, (4.0 if falling else 8.0) * delta)
	camera.rotation.x = -0.35 * _fall_look
	camera.fov = view_fov + 10.0 * _fall_look
	_footsteps(delta, moving, speed)


## Gets on a vehicle: from now on you sit at `seat` (in the vehicle's own
## space) and move with it. You keep looking where you were looking, and
## the view turns along with the vehicle.
func ride(vehicle: Node3D, seat: Vector3, eye := STAND_EYE) -> void:
	if not riding:
		cancel_climb()
		if actions:
			actions.cancel()
	riding = true
	head.position.y = eye
	input_locked = true
	ride_node = vehicle
	ride_seat = seat
	_ride_yaw = vehicle.global_rotation.y
	velocity = Vector3.ZERO
	if collision_layer != 0:
		_saved_layers = Vector2i(collision_layer, collision_mask)
	collision_layer = 0
	collision_mask = 0
	_follow_ride()


func end_ride() -> void:
	if not riding:
		return
	riding = false
	ride_node = null
	head.position.y = STAND_EYE
	collision_layer = _saved_layers.x
	collision_mask = _saved_layers.y


## Where your seat is right now, in the world.
func ride_seat_world() -> Vector3:
	return ride_node.global_transform * ride_seat if ride_node and is_instance_valid(ride_node) else global_position


func _follow_ride() -> void:
	if ride_node == null or not is_instance_valid(ride_node):
		end_ride()
		return
	global_position = ride_seat_world()
	var yaw := ride_node.global_rotation.y
	_yaw += wrapf(yaw - _ride_yaw, -PI, PI)
	_ride_yaw = yaw
	_apply_look()


## Stops a walk_to() where you are.
func stop_walk() -> void:
	_walk_id += 1


## Walks you to `to` on your own two feet (footsteps, facing the way you
## go). Used to walk up to a vehicle before getting on.
func walk_to(to: Vector3, speed := 2.2) -> void:
	_walk_id += 1
	var id := _walk_id
	var from := global_position
	var d := to - from
	var dist := Vector2(d.x, d.z).length()
	var island := _island()
	if dist > 0.2:
		var face := atan2(-d.x, -d.z)
		var start_yaw := _yaw
		var target_yaw := _yaw + wrapf(face - _yaw, -PI, PI)
		var t := 0.0
		var dur := dist / speed
		var step := 0.0
		while t < dur and is_inside_tree():
			await get_tree().process_frame
			if id != _walk_id:
				return
			var dt := get_process_delta_time()
			t = minf(dur, t + dt)
			var k := t / dur
			var p := from.lerp(to, k)
			# Keep your feet on the ground over bumps (not below it).
			if island:
				p.y = maxf(p.y, island.height_at(p.x, p.z) + 0.05)
			global_position = p
			_yaw = lerp_angle(start_yaw, target_yaw, minf(1.0, k * 4.0))
			_pitch = lerpf(_pitch, 0.0, minf(1.0, dt * 3.0))
			_apply_look()
			head.position.y = STAND_EYE + sin(t * speed * 2.2 * PI) * 0.03
			step += dt * speed
			if step > 0.75:
				step = 0.0
				Sfx.play("step", -12.0, randf_range(0.9, 1.1))
	head.position.y = STAND_EYE


## Hard landing: you crash to the ground, lie there a moment, then get up.
## The worse the fall (`severity` 0..1), the harder you hit and the longer
## you lie there before you can drag yourself up. Controls come back when
## you are standing again (a catch cancels it).
func fall_down(severity := 0.0) -> void:
	if knocked_down or helpless or downed:
		return
	_climb_id += 1
	var id := _climb_id
	knocked_down = true
	input_locked = true
	velocity = Vector3.ZERO
	crouching = false
	Sfx.play("drop", lerpf(-2.0, 6.0, severity), lerpf(0.55, 0.42, severity))  # the thud; losing health has its own sound
	if severity > 0.35:
		Sfx.play("fix", -2.0 + severity * 4.0, 0.5)  # something cracks
	var down := create_tween().set_parallel(true)
	down.tween_property(head, "position:y", lerpf(0.35, 0.2, severity), 0.24).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	down.tween_property(camera, "rotation:z", lerpf(0.55, 1.1, severity), 0.24).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	down.tween_property(camera, "rotation:x", lerpf(0.15, 0.4, severity), 0.24)
	down.tween_property(camera, "fov", 72.0, 0.24)
	# A jolt through the view as you hit.
	var jolt := create_tween()
	for i in 6:
		var a := 0.06 * (1.0 + severity * 2.0) * (1.0 - i / 6.0)
		jolt.tween_property(camera, "v_offset", randf_range(-a, a), 0.035)
	jolt.tween_property(camera, "v_offset", 0.0, 0.05)
	await _game_time(1.25 + severity * 2.2)
	if id != _climb_id:
		return
	Sfx.play("breath", -8.0 + severity * 4.0, 1.1 - severity * 0.2)
	var rise := 1.2 + severity * 1.0
	var up := create_tween().set_parallel(true)
	up.tween_property(head, "position:y", STAND_EYE, rise).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	up.tween_property(camera, "rotation:z", 0.0, rise - 0.2).set_trans(Tween.TRANS_SINE)
	up.tween_property(camera, "rotation:x", 0.0, rise - 0.2).set_trans(Tween.TRANS_SINE)
	await _game_time(rise + 0.05)
	if id != _climb_id:
		return
	_eye = STAND_EYE
	_fall_look = 0.0
	_land_dip = 0.0
	knocked_down = false
	input_locked = false


## Waits `seconds` of unpaused game time.
func _game_time(seconds: float) -> void:
	var t := 0.0
	while t < seconds and is_inside_tree():
		await get_tree().physics_frame
		if not get_tree().paused:
			t += get_physics_process_delta_time()


## Puts the head and camera back to normal (after being caught mid-animation).
func reset_view() -> void:
	knocked_down = false
	head.position = Vector3(0, STAND_EYE, 0)
	head.rotation.z = 0.0
	camera.rotation = Vector3.ZERO
	camera.fov = 72.0
	_eye = STAND_EYE
	_land_dip = 0.0
	_fall_look = 0.0


## Debug noclip: fly where the camera looks, through walls. Sprint = up, crouch = down.
func _fly(input: Vector2, speed: float, delta: float) -> void:
	var dir := camera.global_basis * Vector3(input.x, 0, input.y)
	if Input.is_action_pressed("sprint"):
		dir.y += 1.0
	if crouching:
		dir.y -= 1.0
	global_position += dir.limit_length(1.0) * speed * delta
	velocity = Vector3.ZERO
	_last_safe = global_position


func _footsteps(delta: float, moving: bool, speed: float) -> void:
	if not moving or not is_on_floor():
		return
	var before := _step_t
	_step_t += delta * speed / 1.6
	if floor(before) == floor(_step_t):
		return
	var island := _island()
	var surface := island.surface_at(global_position) if island else "grass"
	if crouching:
		Sfx.step(surface, -22.0, randf_range(0.8, 1.0))
	elif sprinting:
		Sfx.step(surface, -5.0, randf_range(0.95, 1.1))
		NoiseBus.emit_noise(global_position, 1.0, "player")
	else:
		Sfx.step(surface, -13.0, randf_range(0.9, 1.1))
		NoiseBus.emit_noise(global_position, 0.3, "player")


func _update_focus() -> void:
	focus = null
	if hidden_in:
		focus = hidden_in
		return
	_ray.force_raycast_update()
	var c := _ray.get_collider()
	if c is Interactable:
		focus = c


func _use() -> void:
	if GameState.debug_panel_open:
		return  # clicks belong to the debug panel
	if hidden_in:
		exit_hide()
	elif focus and focus.get_prompt(self) != "":
		focus.interact(self)
	elif held == "flaregun":
		_fire_flare()
	elif held == "cells":
		change_batteries()


## Swaps fresh batteries into the flashlight (the Batteries item is used up).
func change_batteries() -> void:
	if acting or held != "cells":
		return
	var at := camera.global_transform * Vector3(0.1, -0.25, -0.6)
	if not await actions.run("insert", at):
		return
	battery = 1.0
	set_held("")
	Sfx.play("click", -4.0, 1.2)
	set_flashlight(true)
	GameState.say("Fresh batteries. The beam steadies.")


## NIGHTMARE: the batteries drain; near the end the beam browns out and
## stutters, then dies.
func _battery(delta: float) -> void:
	if not GameState.nightmare():
		flashlight.light_energy = FLASH_ENERGY
		return
	if flashlight_on and not hidden_in and not input_locked:
		battery = maxf(0.0, battery - delta / BATTERY_LIFE)
	if battery <= 0.0 and flashlight_on:
		set_flashlight(false)
		Sfx.play("flash_dead", -2.0)
		GameState.say("The flashlight sputters and dies.")
		return
	var e := FLASH_ENERGY
	if battery < 0.2:
		e *= 0.35 + 0.65 * battery / 0.2
		_flicker_t -= delta
		if _flicker_t <= 0.0:
			_flicker_t = randf_range(0.04, 0.6 * battery / 0.2 + 0.05)
			if randf() < 0.35:
				e *= randf_range(0.0, 0.3)
		elif randf() < 0.02:
			e *= 0.2
	flashlight.light_energy = e


func set_flashlight(on: bool) -> void:
	if on and GameState.nightmare() and battery <= 0.0:
		GameState.say("Click. Nothing. The batteries are dead - find new ones.")
		Sfx.play("click", -6.0, 0.7)
		on = false
	flashlight_on = on
	flashlight.visible = on
	Sfx.play("pickup", -12.0, 1.6)


# --- items -------------------------------------------------------------

func set_held(id: String) -> void:
	held = id
	for c in hand.get_children():
		c.queue_free()
	if id != "":
		var m := LowPoly.item_model(id)
		m.name = "Held"
		m.scale = Vector3.ONE * 0.6
		hand.add_child(m)
		_to_hand_layer(m)
	held_changed.emit(held)


func _to_hand_layer(root: Node) -> void:
	for mi in root.find_children("*", "MeshInstance3D", true, false):
		(mi as MeshInstance3D).layers = HAND_LAYER
		(mi as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


## The model of the item in your hand (null if empty-handed).
func held_model() -> Node3D:
	for c in hand.get_children():
		if not c.is_queued_for_deletion():
			return c as Node3D
	return null


func take_item(p: Pickup) -> void:
	chalk.put_away()
	var at := p.global_position
	var id := p.item_id
	p.queue_free()
	if held != "" and GameState.two_hands and pocket == "":
		set_pocket(held)
		GameState.say("%s goes in the satchel. Picked up %s." % [GameState.item_name(held), GameState.item_name(id)])
	else:
		if held != "":
			_island().spawn_pickup(held, at)
		GameState.say("Picked up %s." % GameState.item_name(id))
	set_held(id)
	Sfx.play("pickup")
	GameState.mark_activity(at)


func set_pocket(id: String) -> void:
	pocket = id
	pocket_changed.emit(pocket)


## Swaps the item in your hand with the one in the satchel.
func swap_items() -> void:
	if chalk.in_hand():
		chalk.put_away()
		return
	if not GameState.two_hands or (held == "" and pocket == ""):
		return
	var was := held
	set_held(pocket)
	set_pocket(was)
	Sfx.play("pickup", -6.0, 0.8)


func consume_item() -> void:
	set_held("")


func drop_item() -> void:
	if chalk.in_hand():
		chalk.put_away()  # it goes back in its box, never on the floor
		return
	if held == "":
		return
	var forward := -global_basis.z
	var from := global_position + Vector3(0, 1.0, 0) + forward * 0.9
	var q := PhysicsRayQueryParameters3D.create(from, from + Vector3(0, -4, 0), GameState.L_WORLD | GameState.L_ROOF)
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	var at: Vector3 = hit.position if hit else global_position
	_island().spawn_pickup(held, at)
	Sfx.play_3d("drop", at)
	NoiseBus.emit_noise(at, 1.1, "player")
	GameState.say("You dropped the %s. Loudly." % GameState.item_name(held))
	set_held("")


## Fires the flare gun: a muzzle flash at the barrel, the hand kicks back,
## and a real flare flies off along where you are looking (see FlareShot).
func _fire_flare() -> FlareShot:
	consume_item()
	var forward := -camera.global_basis.z
	var muzzle := camera.global_position + camera.global_basis * Vector3(0.3, -0.22, -0.75)
	Sfx.play_3d("flare", muzzle, 2.0)
	NoiseBus.emit_noise(muzzle, 1.3, "player")
	_muzzle_flash(muzzle)
	var kick := create_tween()
	kick.tween_property(hand, "rotation:x", hand.rotation.x + 0.55, 0.06).set_ease(Tween.EASE_OUT)
	kick.parallel().tween_property(hand, "position:z", hand.position.z + 0.09, 0.06)
	kick.tween_property(hand, "rotation:x", hand.rotation.x, 0.35).set_trans(Tween.TRANS_SINE)
	kick.parallel().tween_property(hand, "position:z", hand.position.z, 0.35).set_trans(Tween.TRANS_SINE)
	# Aim from the eye so the flare goes where the crosshair is.
	var shot := FlareShot.new()
	get_parent().add_child(shot)
	shot.launch(muzzle, (camera.global_position + forward * 35.0) - muzzle, [get_rid()])
	return shot


func _muzzle_flash(at: Vector3) -> void:
	var fx := Node3D.new()
	get_parent().add_child(fx)
	fx.global_position = at
	var light := OmniLight3D.new()
	light.light_color = Color(1.0, 0.55, 0.25)
	light.light_energy = 9.0
	light.omni_range = 7.0
	fx.add_child(light)
	var flash := LowPoly.mesh(fx, LowPoly.sphere(0.09, 8, 6), Color(1.0, 0.8, 0.45), Vector3.ZERO, Vector3.ZERO, 12.0)
	var tw := fx.create_tween().set_parallel(true)
	tw.tween_property(light, "light_energy", 0.0, 0.14)
	tw.tween_property(flash, "scale", Vector3.ONE * 2.2, 0.1)
	tw.chain().tween_callback(fx.queue_free)


# --- hiding / moving ----------------------------------------------------

func enter_hide(spot: HideSpot) -> void:
	hidden_in = spot
	Sfx.set_muffled(true)
	velocity = Vector3.ZERO
	global_position = spot.hide_point
	_light_before_hide = flashlight_on
	flashlight_on = false
	flashlight.visible = false
	crouching = false
	Sfx.play("step", -10.0, 0.7)
	GameState.say("You hide and hold your breath...")


func exit_hide() -> void:
	if hidden_in == null:
		return
	global_position = hidden_in.exit_point
	hidden_in = null
	Sfx.set_muffled(false)
	flashlight_on = _light_before_hide
	flashlight.visible = flashlight_on
	Sfx.play("step", -10.0, 0.7)


## Used when caught: leave the hiding spot without moving.
## Co-op: what the partner needs to show you (RemotePlayer.push_pose).
func net_pose() -> Dictionary:
	if acting and not _was_acting:
		_acts += 1
	_was_acting = acting
	return {"p": global_position, "y": _yaw, "pi": _pitch, "c": crouching, "f": flashlight_on and battery > 0.0,
		"cl": climbing, "dn": downed, "h": held, "hd": Net.id_of(hidden_in) if hidden_in else "",
		"a": acting, "rv": reviving, "fl": is_on_floor() or climbing, "vy": velocity.y,
		"j": _jumps, "l": _lands, "lh": _land_hard, "i": _acts}


var _was_acting := false


func force_unhide() -> void:
	if hidden_in:
		Sfx.set_muffled(false)
	hidden_in = null
	flashlight.visible = flashlight_on


## Climbs a ladder along `points` (feet positions), facing `face_yaw`.
## Input is locked meanwhile. Steep legs go rung by rung (every 0.3 m) with
## a hand-over-hand bob and a clank; the rest is a short step. `safe` is
## where you end up if you are caught on the way (default: where you began).
## Returns whether you got there.
func climb(points: Array[Vector3], face_yaw: float, safe := Vector3.INF) -> bool:
	if climbing or helpless or downed:
		return false
	_climb_id += 1
	var id := _climb_id
	_climb_safe = safe if safe.is_finite() else global_position
	climbing = true
	input_locked = true
	crouching = false
	velocity = Vector3.ZERO
	var target_yaw := _yaw + wrapf(face_yaw - _yaw, -PI, PI)
	var from := global_position
	for p in points:
		var seg := p - from
		var vertical := absf(seg.y) > seg.length() * 0.7
		var dur := maxf(0.2, seg.length() / (2.5 if vertical else 1.5))
		var t := 0.0
		var rung := 0
		while t < dur:
			await get_tree().physics_frame
			if id != _climb_id or not is_inside_tree():
				return false
			if get_tree().paused:
				continue
			var d := get_physics_process_delta_time()
			t = minf(dur, t + d)
			var k := t / dur
			global_position = from.lerp(p, k if vertical else smoothstep(0.0, 1.0, k))
			_yaw = lerp_angle(_yaw, target_yaw, minf(1.0, d * 6.0))
			var look := (0.35 if seg.y > 0.0 else -0.45) if vertical else -0.05
			_pitch = lerpf(_pitch, look, minf(1.0, d * 3.0))
			_apply_look()
			if vertical:
				var climbed := absf(global_position.y - from.y)
				head.position = Vector3(sin(climbed / 0.6 * PI) * 0.05, STAND_EYE + absf(sin(climbed / 0.6 * TAU)) * 0.06, 0)
				if int(climbed / 0.3) > rung:
					rung = int(climbed / 0.3)
					Sfx.play("step", -13.0, randf_range(1.35, 1.6))
					if rung % 4 == 0:
						NoiseBus.emit_noise(global_position, 0.25, "player")
		from = p
	head.position = Vector3(0, STAND_EYE, 0)
	_eye = STAND_EYE
	_last_safe = global_position
	_apex_y = global_position.y
	climbing = false
	input_locked = false
	return true


## Caught or collapsed: whatever you were doing stops this moment (a climb,
## a fall, work with your hands, a line of chalk).
func seize() -> void:
	helpless = true
	_off_ladder = climbing
	cancel_climb()
	stop_walk()
	if actions:
		actions.cancel()
	chalk.put_away()
	sprinting = false
	touch_move = Vector2.ZERO
	velocity = Vector3.ZERO


## Caught on a ladder: puts you at its foot (under the black screen).
func off_ladder() -> void:
	if _off_ladder:
		_off_ladder = false
		global_position = _climb_safe
		_last_safe = _climb_safe


## Changes when a climb is cut short.
func climb_id() -> int:
	return _climb_id


func cancel_climb() -> void:
	if climbing or knocked_down:
		_climb_id += 1
		climbing = false
		reset_view()


func teleport_to(pos: Vector3) -> void:
	cancel_climb()
	end_ride()
	stop_walk()
	if actions:
		actions.cancel()
	velocity = Vector3.ZERO
	global_position = pos
	_last_safe = pos
	_apex_y = pos.y


func respawn(pos: Vector3, yaw: float) -> void:
	force_unhide()
	helpless = false
	_off_ladder = false
	crouching = false
	stamina = 1.0
	teleport_to(pos)
	set_look(yaw, -0.1)


func _island() -> Island:
	return get_tree().get_first_node_in_group("island") as Island
