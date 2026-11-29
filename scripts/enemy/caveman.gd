class_name Caveman
extends CharacterBody3D
## The caveman: a primal cannibal who eats anything that moves, breathes or
## lives. He hunts by sound and sight. Model and animations come from
## assets/models/caveman.glb (built by tools/blender/caveman.py).
##
## PATROL -> wanders between the island's landmarks, humming.
## INVESTIGATE -> walks to a noise he heard.
## CHASE -> runs at the player while he can see them.
## SEARCH -> lost the player: checks around the last known position.
## STUNNED -> hit by a flare.

signal caught_player
signal state_changed(state: int)

enum State { PATROL, INVESTIGATE, CHASE, SEARCH, STUNNED }
const STATE_NAMES := ["Patrol", "Investigate", "Chase", "Search", "Stunned"]

const CATCH_DISTANCE := 1.35
const EYE_HEIGHT := 1.9
const BASE_HEARING := 14.0

var state: int = State.PATROL
var player: Player
var waypoints: Array[Vector3] = []
var agent: NavigationAgent3D
var model: Node3D
var enabled := true

var _target := Vector3.ZERO
var _wait := 0.0
var _sense_t := 0.0
var _repath_t := 0.0
var _last_seen := Vector3.ZERO
var _since_seen := 99.0
var _search_t := 0.0
var _stun_t := 0.0
var _hum_t := 4.0
var _stuck_t := 0.0
var _ignore_sight_t := 0.0
var _saw_hide := false
var anim: AnimationPlayer
var _current_anim := ""
var _attacking := 0.0
var _say_t := 0.0
var _eyes: OmniLight3D
## Roaring when he first spots you (he stops for it), and the pounce once
## he is close.
var _roar_t := 0.0
var _lunge_t := 0.0
## Following you down (or up) a sewer shaft: which one, and how long he has
## been at its mouth.
var _step_t := 0.0
var _voice_t := 3.0
var _follow := ""
var _follow_t := 0.0
var _follow_repath := 0.0


func _ready() -> void:
	add_to_group("caveman")
	collision_layer = GameState.L_HERMIT
	collision_mask = GameState.L_WORLD | GameState.L_DOOR | GameState.L_ROOF
	var cs := CollisionShape3D.new()
	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.4
	capsule.height = 2.1
	cs.shape = capsule
	cs.position.y = 1.05
	add_child(cs)

	model = Assets.instance("caveman")
	add_child(model)
	anim = model.find_child("AnimationPlayer", true, false) as AnimationPlayer
	_play("idle")
	# Faint red glow from the eyes, so you can spot him in the dark.
	_eyes = OmniLight3D.new()
	_eyes.light_color = Color(1.0, 0.1, 0.05)
	_eyes.light_energy = 0.6
	_eyes.omni_range = 2.5
	_eyes.position = Vector3(0, 1.75, 0.45)
	_eyes.add_to_group("enemy_light")
	model.add_child(_eyes)

	agent = NavigationAgent3D.new()
	agent.path_desired_distance = 0.8
	agent.target_desired_distance = 1.0
	agent.radius = 0.5
	agent.height = 2.0
	agent.path_max_distance = 4.0
	add_child(agent)

	NoiseBus.noise_made.connect(_on_noise)


func setup(p: Player, points: Array[Vector3]) -> void:
	player = p
	waypoints = points
	_enter(State.PATROL)


func reset_to(pos: Vector3) -> void:
	global_position = pos
	velocity = Vector3.ZERO
	_since_seen = 99.0
	_saw_hide = false
	_ignore_sight_t = 3.0
	_roar_t = 0.0
	_lunge_t = 0.0
	model.rotation = Vector3.ZERO
	_enter(State.PATROL)


func stun() -> void:
	_stun_t = GameState.by_difficulty(25.0, 20.0, 14.0, 7.0)
	_enter(State.STUNNED)
	Sfx.play_3d("stun", global_position, 4.0)
	GameState.say("Direct hit! He's down - RUN!")


# --- tuning ----------------------------------------------------------------

func _speed() -> float:
	var day_bonus := 0.15 * (GameState.day - 1)
	match state:
		State.CHASE:
			if _roar_t > 0.0:
				return 0.0
			var chase := GameState.by_difficulty(4.2, 4.8, 5.4, 6.2) + day_bonus
			return chase * (1.25 if _lunge_t > 0.0 else 1.0)
		State.INVESTIGATE:
			return GameState.by_difficulty(2.8, 3.3, 3.8, 4.4) + day_bonus
		State.SEARCH:
			return GameState.by_difficulty(2.6, 2.6, 2.6, 3.3) + day_bonus
		State.STUNNED:
			return 0.0
	return GameState.by_difficulty(1.8, 2.1, 2.4, 2.8) + day_bonus


func _vision_range() -> float:
	var r := lerpf(15.0, 11.0, GameState.darkness())
	if player.flashlight_on:
		r += 12.0
	if player.crouching:
		r *= 0.6
	return r


# --- state machine -------------------------------------------------------

func _enter(s: int) -> void:
	var prev := state
	state = s
	match s:
		State.PATROL:
			_pick_waypoint()
		State.INVESTIGATE:
			_wait = 0.0
		State.CHASE:
			_stuck_t = 0.0
			if prev != State.CHASE:
				Sfx.play("stinger", -2.0)
				# He throws his head back and roars before he comes for you.
				_roar_t = 0.6
				_lunge_t = 0.0
				_lock_anim("roar", 0.6)
				Sfx.play_3d("roar", global_position + Vector3.UP * 1.8, 2.0, randf_range(0.95, 1.1))
		State.SEARCH:
			_search_t = 10.0
			_go(_last_seen)
		State.STUNNED:
			velocity = Vector3.ZERO
	if prev != s:
		state_changed.emit(s)


func _go(pos: Vector3) -> void:
	_target = pos
	agent.target_position = pos


func _pick_waypoint() -> void:
	var pts := waypoints
	var island := _island()
	if island and island.level_of(global_position) == 1 and not island.underground.waypoints.is_empty():
		pts = island.underground.waypoints  # prowling the tunnels
	if pts.is_empty():
		return
	var choice := pts[randi() % pts.size()]
	for i in 4:
		if choice.distance_to(global_position) > 12.0:
			break
		choice = pts[randi() % pts.size()]
	_wait = 0.0
	_go(choice)


func _on_noise(pos: Vector3, loudness: float, source: String) -> void:
	if GameState.debug.freeze:
		return
	if not enabled or source == "caveman" or state == State.STUNNED or state == State.CHASE:
		return
	var radius := BASE_HEARING * loudness * GameState.by_difficulty(0.75, 1.0, 1.3, 1.6)
	if global_position.distance_to(pos) > radius:
		return
	var island := _island()
	if island and island.level_of(pos) != island.level_of(global_position):
		return  # through forty metres of rock
	if state == State.PATROL and source in ["player", "trap"] and _say_t <= 0.0:
		GameState.say("...he heard that.")
		_say_t = 6.0
	_enter(State.INVESTIGATE)
	_go(pos)


func _physics_process(delta: float) -> void:
	if not enabled or player == null:
		return
	if GameState.debug.freeze:
		velocity = Vector3.ZERO
		_play("idle")
		return
	_say_t -= delta
	_roar_t -= delta
	_lunge_t -= delta
	_ignore_sight_t -= delta
	_since_seen += delta

	_sense_t -= delta
	if _sense_t <= 0.0:
		_sense_t = 0.15
		_sense()

	if _update_follow(delta):
		_move(delta)
		_animate(delta)
		return

	match state:
		State.PATROL:
			_hum_t -= delta
			if _hum_t <= 0.0:
				_hum_t = randf_range(6.0, 11.0)
				Sfx.play_3d("hum", global_position + Vector3.UP * 1.8, 0.0, randf_range(0.9, 1.05), 45.0)
			if _arrived():
				_wait += delta
				if _wait > 2.5:
					_pick_waypoint()
		State.INVESTIGATE:
			if _arrived():
				_wait += delta
				if _wait > 4.0:
					_enter(State.PATROL)
		State.CHASE:
			_update_chase(delta)
		State.SEARCH:
			_search_t -= delta
			if _arrived():
				var off := Vector3(randf_range(-7, 7), 0, randf_range(-7, 7))
				_go(_closest_nav_point(_last_seen + off))
			if _search_t <= 0.0:
				_enter(State.PATROL)
		State.STUNNED:
			_stun_t -= delta
			if _stun_t <= 0.0:
				GameState.say("You hear him get back up...")
				_enter(State.SEARCH)

	_move(delta)
	_animate(delta)


func _update_chase(delta: float) -> void:
	_repath_t -= delta
	var target := player.global_position
	if player.hidden_in:
		# He catches you if he watched you climb in.
		if not _saw_hide and _since_seen < 0.6:
			_saw_hide = true
		if not _saw_hide:
			_enter(State.SEARCH)
			return
		target = player.hidden_in.exit_point
	if _repath_t <= 0.0:
		_repath_t = 0.2
		_go(target)

	var flat_dist := Vector2(global_position.x - target.x, global_position.z - target.z).length()
	# Close enough: he pounces.
	if flat_dist < 3.2 and _lunge_t < -1.5 and _roar_t <= 0.0:
		_lunge_t = 0.7
		_lock_anim("lunge", 0.7)
		Sfx.play_3d("growl", global_position + Vector3.UP * 1.6, 4.0, 1.2)
	if flat_dist < CATCH_DISTANCE + (0.4 if player.hidden_in else 0.0) and absf(global_position.y - target.y) < 1.8 and not GameState.debug.god:
		_catch()
		return

	if _since_seen > 1.8 and not _saw_hide:
		_enter(State.SEARCH)
		return

	# Can't reach the player (e.g. up the tower)? Give up after a while.
	if agent.is_navigation_finished() and flat_dist > 2.5:
		_stuck_t += delta
		if _stuck_t > 5.0:
			_ignore_sight_t = 8.0
			GameState.say("He grunts and turns away...")
			_enter(State.PATROL)
	else:
		_stuck_t = 0.0


func _island() -> Island:
	return get_tree().get_first_node_in_group("island") as Island


## You went down (or up) a sewer shaft. If he was onto you - chasing,
## searching, or he heard the grate go - he goes to its mouth, sniffs, and
## climbs after you. He never comes up onto the other island: down in the
## tunnels he waits. Returns true while he is busy following.
func _update_follow(delta: float) -> bool:
	var island := _island()
	if island == null or island.underground == null or state == State.STUNNED:
		return false
	var ug := island.underground
	var me := island.level_of(global_position)
	var you := island.level_of(player.global_position)
	if me == you or you == 2:
		_follow = ""
		return false
	if _follow == "":
		var recent := Time.get_ticks_msec() / 1000.0 - ug.last_shaft_time < 90.0
		if ug.last_shaft == "" or ug.last_shaft == "exit" or not recent:
			return false
		var mouth := _shaft_mouth(ug.last_shaft, me)
		var onto_you := me == 1 or state == State.CHASE or state == State.SEARCH \
			or (state == State.INVESTIGATE and _target.distance_to(mouth) < 12.0)
		if not onto_you:
			return false
		_follow = ug.last_shaft
		_follow_t = 0.0
		_follow_repath = 0.0
	var mouth := _shaft_mouth(_follow, me)
	state = State.INVESTIGATE
	_follow_repath -= delta
	if _follow_repath <= 0.0:
		_follow_repath = 0.5
		_go(mouth)
	if Vector2(global_position.x - mouth.x, global_position.z - mouth.z).length() < 1.8:
		velocity = Vector3.ZERO
		_follow_t += delta
		if _follow_t > 2.5:
			_cross(_follow, me)
	return true


func _shaft_mouth(name: String, level: int) -> Vector3:
	var island := _island()
	if level == 1:
		return island.underground.shafts[name].foot
	var e: Node3D = island.shaft_exits.get(name)
	return e.global_position if e else global_position


## Climbs through the shaft to the other end and carries on hunting there.
func _cross(name: String, from_level: int) -> void:
	var island := _island()
	var to: Vector3
	if from_level == 1:
		var e: SewerEntrance = island.shaft_exits[name]
		e.open_up()
		to = e.out_path()[-1]
	else:
		to = island.underground.shafts[name].foot
	global_position = to
	velocity = Vector3.ZERO
	_follow = ""
	_last_seen = player.global_position
	Sfx.play_3d("growl", to + Vector3.UP * 1.6, 6.0, 0.8, 50.0)
	_enter(State.SEARCH)


func _catch() -> void:
	velocity = Vector3.ZERO
	play_attack()
	_saw_hide = false
	caught_player.emit()


func _sense() -> void:
	if state == State.STUNNED:
		return
	if player.hidden_in:
		return
	_saw_hide = false
	if _ignore_sight_t > 0.0:
		return
	if _can_see_player():
		_last_seen = player.global_position
		_since_seen = 0.0
		if state != State.CHASE:
			if state == State.PATROL or state == State.INVESTIGATE or state == State.SEARCH:
				GameState.say("HE SEES YOU!")
			_enter(State.CHASE)


func can_see_player() -> bool:
	return _can_see_player()


func _can_see_player() -> bool:
	if player.hidden_in:
		return false
	var eye := global_position + Vector3.UP * EYE_HEIGHT
	var target := player.camera.global_position
	var to := target - eye
	var dist := to.length()
	if dist > _vision_range():
		return false
	var forward := model.global_basis.z
	forward.y = 0
	var flat_to := Vector3(to.x, 0, to.z).normalized()
	if dist > 2.5 and forward.normalized().dot(flat_to) < cos(deg_to_rad(65)):
		return false
	var q := PhysicsRayQueryParameters3D.create(eye, target, GameState.L_WORLD | GameState.L_DOOR | GameState.L_ROOF)
	q.exclude = [get_rid()]
	return get_world_3d().direct_space_state.intersect_ray(q).is_empty()


func _arrived() -> bool:
	return agent.is_navigation_finished()


func _move(delta: float) -> void:
	var speed := _speed()
	var horizontal := Vector3.ZERO
	if speed > 0.0 and not agent.is_navigation_finished():
		var next := agent.get_next_path_position()
		horizontal = next - global_position
		horizontal.y = 0
		if horizontal.length() > 0.05:
			horizontal = horizontal.normalized() * speed
		else:
			horizontal = Vector3.ZERO
	velocity.x = horizontal.x
	velocity.z = horizontal.z
	velocity.y = -0.5 if is_on_floor() else velocity.y - 18.0 * delta
	move_and_slide()
	if horizontal.length() > 0.1:
		# The model faces +Z.
		var yaw := atan2(horizontal.x, horizontal.z)
		rotation.y = lerp_angle(rotation.y, yaw, 8.0 * delta)


func _animate(delta: float) -> void:
	_sounds(delta)
	if anim == null:
		return
	_attacking -= delta
	if _attacking > 0.0:
		return
	var moving := Vector2(velocity.x, velocity.z).length()
	if state == State.STUNNED:
		_play("stunned")
	elif moving > 3.4:
		_play("run", moving / 4.5)
	elif moving > 0.3:
		_play("walk", moving / 1.6)
	elif state == State.SEARCH and anim.has_animation("sniff"):
		_play("sniff")
	elif state == State.INVESTIGATE or state == State.SEARCH:
		_play("search")
	else:
		_play("idle")


func _play(name: String, speed := 1.0) -> void:
	if anim == null or not anim.has_animation(name):
		return
	anim.speed_scale = clampf(speed, 0.4, 2.5)
	if _current_anim != name:
		_current_anim = name
		anim.play(name, 0.25)


## Plays an animation directly (cutscenes, while the AI is off).
func act(name: String, speed := 1.0) -> void:
	_current_anim = ""
	_attacking = 0.0
	_play(name, speed)


## Heavy footfalls, grunts while he runs at you, sniffing while he searches.
func _sounds(delta: float) -> void:
	var moving := Vector2(velocity.x, velocity.z).length()
	var head := global_position + Vector3.UP * 1.6
	if moving > 0.4:
		_step_t -= delta * moving / 1.4
		if _step_t <= 0.0:
			_step_t = 1.0
			Sfx.play_3d("cave_step", global_position, -6.0 if moving < 3.4 else 1.0, randf_range(0.85, 1.05), 35.0)
	_voice_t -= delta
	if _voice_t <= 0.0:
		_voice_t = randf_range(2.0, 4.0)
		if state == State.CHASE and _roar_t <= 0.0:
			# Ragged breathing when he is right behind you, grunts further off.
			var close := player != null and global_position.distance_to(player.global_position) < 9.0
			Sfx.play_3d("monster_breath" if close and randf() < 0.6 else "grunt", head, 0.0, randf_range(0.9, 1.05), 30.0)
		elif state == State.SEARCH or state == State.INVESTIGATE:
			Sfx.play_3d("sniff", head, -2.0, randf_range(0.9, 1.1), 18.0)


## Plays a one-shot animation over the AI's choice for `seconds`.
func _lock_anim(name: String, seconds: float) -> void:
	if anim == null or not anim.has_animation(name):
		return
	_attacking = seconds
	_current_anim = name
	anim.speed_scale = 1.0
	anim.play(name, 0.12)


## The catch: he seizes you (falls back to the club swing).
func play_grab() -> void:
	if anim and anim.has_animation("grab"):
		_lock_anim("grab", 1.4)
	else:
		play_attack()


## His eyes blaze for a moment (the jumpscare).
func flare_eyes(seconds: float) -> void:
	if _eyes == null:
		return
	var tw := create_tween()
	tw.tween_property(_eyes, "light_energy", 7.0, 0.08)
	tw.parallel().tween_property(_eyes, "omni_range", 4.0, 0.08)
	tw.tween_property(_eyes, "light_energy", 0.6, seconds).set_ease(Tween.EASE_IN)
	tw.parallel().tween_property(_eyes, "omni_range", 2.5, seconds)


func play_attack() -> void:
	_attacking = 1.2
	_current_anim = "attack"
	anim.speed_scale = 1.0
	anim.play("attack", 0.1)


func _closest_nav_point(p: Vector3) -> Vector3:
	return NavigationServer3D.map_get_closest_point(get_world_3d().navigation_map, p)
