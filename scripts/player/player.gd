class_name Player
extends CharacterBody3D
## First-person survivor. Holds one item at a time (like Granny).

signal held_changed(item_id: String)
signal pocket_changed(item_id: String)
## Emitted when touching down after a fall, with the downward speed (m/s).
signal landed(speed: float)

const WALK_SPEED := 3.3
const CROUCH_SPEED := 1.7
const SPRINT_SPEED := 5.8
const STAND_EYE := 1.6
const CROUCH_EYE := 0.95
const GRAVITY := 18.0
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
var input_locked := false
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


func _ready() -> void:
	add_to_group("player")
	collision_layer = GameState.L_PLAYER
	collision_mask = GameState.L_WORLD | GameState.L_DOOR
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
	camera.add_child(flashlight)

	_ray = RayCast3D.new()
	_ray.target_position = Vector3(0, 0, -REACH)
	_ray.collision_mask = GameState.L_WORLD | GameState.L_INTERACT | GameState.L_DOOR
	_ray.exclude_parent = true
	camera.add_child(_ray)

	hand = Node3D.new()
	hand.position = Vector3(0.32, -0.3, -0.55)
	hand.rotation = Vector3(0.2, -0.4, 0)
	camera.add_child(hand)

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
	if get_tree().paused or input_locked:
		return
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		add_look(event.relative * _mouse_sens)
	elif event is InputEventMouseButton and event.pressed and not GameState.touch_mode:
		if Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
			get_viewport().set_input_as_handled()


func _physics_process(delta: float) -> void:
	_update_focus()
	if input_locked or get_tree().paused:
		velocity = Vector3.ZERO
		return

	if Input.is_action_just_pressed("interact"):
		_use()
	if hidden_in:
		_eye = lerpf(_eye, hidden_in.cam_height, 10.0 * delta)
		head.position.y = _eye
		return

	if Input.is_action_just_pressed("drop"):
		drop_item()
	if Input.is_action_just_pressed("swap"):
		swap_items()
	if Input.is_action_just_pressed("flashlight"):
		set_flashlight(not flashlight_on)
	if Input.is_action_just_pressed("crouch"):
		crouching = not crouching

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
	else:
		velocity.y -= GRAVITY * delta
	var fall_speed := -velocity.y
	move_and_slide()
	if airborne and is_on_floor() and fall_speed > 4.0:
		landed.emit(fall_speed)

	# Stay out of deep water and off the open sea. The dock is fine: it is
	# above the waterline and counts as in bounds all the way to its end.
	var island := _island()
	var deep := island != null and island.height_at(global_position.x, global_position.z) < -0.6 and global_position.y < 0.3
	var outside := not island.in_bounds(global_position) if island else Vector2(global_position.x, global_position.z).length() > ISLAND_LIMIT
	if deep or outside:
		global_position = _last_safe
		velocity = Vector3.ZERO
	else:
		_last_safe = global_position

	_eye = lerpf(_eye, CROUCH_EYE if crouching else STAND_EYE, 10.0 * delta)
	head.position.y = _eye + (sin(_step_t * TAU) * 0.035 if moving else 0.0)
	_footsteps(delta, moving, speed)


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
	if crouching:
		Sfx.play("step", -22.0, randf_range(0.8, 1.0))
	elif sprinting:
		Sfx.play("step", -6.0, randf_range(0.9, 1.1))
		NoiseBus.emit_noise(global_position, 1.0, "player")
	else:
		Sfx.play("step", -14.0, randf_range(0.9, 1.1))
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


func set_flashlight(on: bool) -> void:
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
		m.scale = Vector3.ONE * 0.6
		hand.add_child(m)
	held_changed.emit(held)


func take_item(p: Pickup) -> void:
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
	if not GameState.two_hands or (held == "" and pocket == ""):
		return
	var was := held
	set_held(pocket)
	set_pocket(was)
	Sfx.play("pickup", -6.0, 0.8)


func consume_item() -> void:
	set_held("")


func drop_item() -> void:
	if held == "":
		return
	var forward := -global_basis.z
	var from := global_position + Vector3(0, 1.0, 0) + forward * 0.9
	var q := PhysicsRayQueryParameters3D.create(from, from + Vector3(0, -4, 0), GameState.L_WORLD)
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	var at: Vector3 = hit.position if hit else global_position
	_island().spawn_pickup(held, at)
	Sfx.play_3d("drop", at)
	NoiseBus.emit_noise(at, 1.1, "player")
	GameState.say("You dropped the %s. Loudly." % GameState.item_name(held))
	set_held("")


func _fire_flare() -> void:
	consume_item()
	var from := camera.global_position
	var to := from - camera.global_basis.z * 35.0
	var q := PhysicsRayQueryParameters3D.create(from, to, GameState.L_WORLD | GameState.L_HERMIT | GameState.L_DOOR)
	q.exclude = [get_rid()]
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	var end: Vector3 = hit.position if hit else to
	Sfx.play_3d("flare", from, 2.0)
	NoiseBus.emit_noise(from, 1.3, "player")
	_spawn_flare_fx(from, end)
	if hit and hit.collider is Caveman:
		(hit.collider as Caveman).stun()
	else:
		GameState.say("Missed. The flare fizzles out.")


func _spawn_flare_fx(from: Vector3, to: Vector3) -> void:
	var fx := Node3D.new()
	get_parent().add_child(fx)
	fx.global_position = from
	LowPoly.mesh(fx, LowPoly.sphere(0.08, 5, 3), Color(1.0, 0.3, 0.1), Vector3.ZERO, Vector3.ZERO, 8.0)
	var light := OmniLight3D.new()
	light.light_color = Color(1.0, 0.35, 0.15)
	light.light_energy = 4.0
	light.omni_range = 9.0
	fx.add_child(light)
	var tw := fx.create_tween()
	tw.tween_property(fx, "global_position", to, maxf(0.1, from.distance_to(to) / 45.0))
	tw.tween_property(light, "light_energy", 0.0, 2.5)
	tw.tween_callback(fx.queue_free)


# --- hiding / moving ----------------------------------------------------

func enter_hide(spot: HideSpot) -> void:
	hidden_in = spot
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
	flashlight_on = _light_before_hide
	flashlight.visible = flashlight_on
	Sfx.play("step", -10.0, 0.7)


## Used when caught: leave the hiding spot without moving.
func force_unhide() -> void:
	hidden_in = null
	flashlight.visible = flashlight_on


## Climbs a ladder along `points` (feet positions), facing `face_yaw`.
## Input is locked meanwhile. Steep legs go rung by rung (every 0.3 m) with
## a hand-over-hand bob and a clank; the rest is a short step.
func climb(points: Array[Vector3], face_yaw: float) -> void:
	if climbing:
		return
	_climb_id += 1
	var id := _climb_id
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
				return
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
	climbing = false
	input_locked = false


func cancel_climb() -> void:
	if climbing:
		_climb_id += 1
		climbing = false
		head.position = Vector3(0, _eye, 0)


func teleport_to(pos: Vector3) -> void:
	cancel_climb()
	velocity = Vector3.ZERO
	global_position = pos
	_last_safe = pos


func respawn(pos: Vector3, yaw: float) -> void:
	force_unhide()
	crouching = false
	stamina = 1.0
	teleport_to(pos)
	set_look(yaw, -0.1)


func _island() -> Island:
	return get_tree().get_first_node_in_group("island") as Island
