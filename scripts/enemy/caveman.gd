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
## Who he is after: the player (or in co-op the one of them he goes for:
## a Player here, or another's RemotePlayer).
var player: Node3D
## Co-op: everyone he can hunt (empty in single player).
var players: Array[Node3D] = []
## Co-op client: the host runs him; here he only replays what it sends.
var net_puppet := false
var _snaps: Array = []
var _hold_snaps := 0.0
var waypoints: Array[Vector3] = []
var agent: NavigationAgent3D
var model: Node3D
var enabled := true:
	set(v):
		enabled = v and not net_puppet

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
## His face shows (NIGHTMARE, or he has taken the mask off).
var barefaced := false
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

## His body: the skeleton, a ragdoll (a flare hit drops him for real), and
## his head turning to whatever he is after.
const MASSES := {"hips": 22.0, "spine": 14.0, "chest": 18.0, "neck": 4.0, "head": 5.0,
	"upperarm.L": 5.0, "upperarm.R": 5.0, "forearm.L": 3.0, "forearm.R": 3.0, "hand.L": 1.2, "hand.R": 4.0,
	"thigh.L": 12.0, "thigh.R": 12.0, "shin.L": 6.0, "shin.R": 6.0, "foot.L": 1.6, "foot.R": 1.6}
## Seconds he lies where the flare dropped him before he drags himself up
## onto his knees (then the rest of the stun he is dazed there).
const LIMP_TIME := 2.8
const GET_UP_TIME := 1.9
var skeleton: Skeleton3D
var ragdoll: Ragdoll
var _look: LookAtModifier3D
var _look_at: Node3D
var _limp_t := 0.0
var _getting_up := 0.0
## Climbing through a sewer shaft (the climb drives him, not the AI).
var crossing := false
var _cross_id := 0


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
	if GameState.nightmare() and CamperModel.photo():
		# NIGHTMARE: he doesn't bother with the mask.
		show_face()
		drop_mask()
	var skels := model.find_children("*", "Skeleton3D", true, false)
	if not skels.is_empty():
		skeleton = skels[0] as Skeleton3D
		_setup_look()
		ragdoll = Ragdoll.attach(skeleton, MASSES)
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


func setup(p: Node3D, points: Array[Vector3]) -> void:
	player = p
	waypoints = points
	_enter(State.PATROL)


func reset_to(pos: Vector3) -> void:
	_cross_id += 1
	crossing = false
	_getting_up = 0.0
	_limp_t = 0.0
	if ragdoll:
		ragdoll.stop()
	global_position = pos
	velocity = Vector3.ZERO
	_since_seen = 99.0
	_saw_hide = false
	_ignore_sight_t = 3.0
	_roar_t = 0.0
	_lunge_t = 0.0
	model.rotation = Vector3.ZERO
	_enter(State.PATROL)


## A flare hit: he goes down hard (the ragdoll takes him the way the shot
## was going), lies there, struggles onto his knees, and in the end gets up.
func stun(push := Vector3.ZERO) -> void:
	if net_puppet:
		# The flare hit him on this screen: the real one is on the host.
		Net.send_to(1, "stun", [push])
		return
	if crossing:
		return
	_stun_t = GameState.by_difficulty(25.0, 20.0, 14.0, 7.0) * (1.0 - 0.15 * GameState.crowd())
	_getting_up = 0.0
	_enter(State.STUNNED)
	Sfx.play_3d("stun", global_position, 4.0)
	Sfx.play_3d("roar", global_position + Vector3.UP * 1.6, -2.0, 1.25, 40.0)
	GameState.say("Direct hit! He's down - RUN!")
	if ragdoll:
		var dir := push
		dir.y = 0.0
		if dir.length() < 0.01:
			dir = -model.global_basis.z
		ragdoll.go_limp(dir.normalized() * 3.2 + Vector3.UP * 0.6, "chest")
		_limp_t = LIMP_TIME


## Something burst right by him (a flare that missed): he flinches back.
func flinch() -> void:
	if net_puppet:
		Net.send_to(1, "flinch")
		return
	if crossing or state == State.STUNNED or _attacking > 0.0:
		return
	_lock_anim("hit_react", 0.6)
	Sfx.play_3d("growl", global_position + Vector3.UP * 1.6, 2.0, 1.15, 40.0)


# --- tuning ----------------------------------------------------------------

func _speed() -> float:
	# Three or four of you: he runs a little faster, and gets from one of
	# you to the next much faster.
	var crowd := GameState.crowd()
	var day_bonus := 0.15 * (GameState.day - 1)
	match state:
		State.CHASE:
			if _roar_t > 0.0:
				return 0.0
			var chase := GameState.by_difficulty(4.2, 4.8, 5.4, 6.2) + day_bonus + crowd * 0.1
			return chase * (1.25 if _lunge_t > 0.0 else 1.0)
		State.INVESTIGATE:
			return GameState.by_difficulty(2.8, 3.3, 3.8, 4.4) + day_bonus + crowd * 0.35
		State.SEARCH:
			return GameState.by_difficulty(2.6, 2.6, 2.6, 3.3) + day_bonus + crowd * 0.3
		State.STUNNED:
			return 0.0
	return GameState.by_difficulty(1.8, 2.1, 2.4, 2.8) + day_bonus + crowd * 0.3


func _vision_range() -> float:
	var r := lerpf(15.0, 11.0, GameState.darkness()) + GameState.crowd() * 1.5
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
	var radius := BASE_HEARING * loudness * GameState.by_difficulty(0.75, 1.0, 1.3, 1.6) * (1.0 + 0.15 * GameState.crowd())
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
	if net_puppet:
		_puppet(delta)
		return
	if not enabled or player == null:
		return
	if GameState.debug.freeze:
		velocity = Vector3.ZERO
		_play("idle")
		return
	_update_look(delta)
	if crossing:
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
			if ragdoll and ragdoll.is_limp:
				# Keep his feet (the capsule) under the body where it fell.
				var r := ragdoll.root_position()
				global_position.x = r.x
				global_position.z = r.z
				_limp_t -= delta
				if (_limp_t <= 0.0 or _stun_t < GET_UP_TIME + 1.2) and not ragdoll.is_recovering():
					_to_knees()
			if _getting_up > 0.0:
				_getting_up -= delta
				if _getting_up <= 0.0:
					_enter(State.SEARCH)
			elif _stun_t <= 0.0 and not (ragdoll and ragdoll.is_limp):
				GameState.say("You hear him get back up...")
				_getting_up = GET_UP_TIME
				_lock_anim("get_up", GET_UP_TIME)

	_move(delta)
	_animate(delta)


func _update_chase(delta: float) -> void:
	_repath_t -= delta
	var target: Vector3 = player.global_position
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


## Climbs through the shaft to the other end and carries on hunting there:
## down, he wrenches the cover off if it is shut, crouches at the hole,
## lowers himself in and climbs down the rungs to the tunnel floor; up, he
## climbs the rungs, shoves the cover off from below and hauls himself out.
func _cross(name: String, from_level: int) -> void:
	var island := _island()
	var e: SewerEntrance = island.shaft_exits.get(name)
	var s: Dictionary = island.underground.shafts[name]
	if e == null:
		return
	_cross_id += 1
	var id := _cross_id
	crossing = true
	velocity = Vector3.ZERO
	_follow = ""
	if from_level != 1:
		var mouth := e.global_position
		_face(mouth)
		if not e.opened:
			_lock_anim("grab", 1.0)
			if not await _hold(0.7, id):
				return
			e.open_up()
		var side := global_position - mouth
		side.y = 0.0
		var edge := mouth + (side.normalized() if side.length() > 0.1 else Vector3.BACK) * 0.5
		edge.y = mouth.y + 0.05
		_play_anim("walk", 0.8)
		if not await _slide(edge, 0.5, id):
			return
		_face(mouth)
		_play_anim("crouch_enter", 1.0)
		Sfx.play_3d("grunt", mouth + Vector3.UP, 0.0, 0.8, 30.0)
		if not await _hold(0.7, id):
			return
		# Into the hole and down the rungs under the rim, out of sight.
		_play_anim("climb", -1.1)
		Sfx.play_3d("cave_step", mouth, -2.0, 0.7, 30.0)
		if not await _slide(mouth + Vector3(0, -2.4, 0), 1.4, id):
			return
		# Down the shaft in the tunnels, rung by rung.
		global_position = s.high
		rotation.y = float(s.yaw) + PI
		var drop: float = (s.high as Vector3).distance_to(s.foot)
		if not await _slide(s.foot, drop / 1.5, id, true):
			return
	else:
		rotation.y = float(s.yaw) + PI
		_play_anim("walk", 0.8)
		if not await _slide(s.foot, 0.4, id):
			return
		_play_anim("climb", 1.1)
		var rise: float = (s.foot as Vector3).distance_to(s.high)
		if not await _slide(s.high, rise / 1.4, id, true):
			return
		var out := e.out_path()
		global_position = out[0]
		rotation.y = e.out_yaw()
		e.open_up()
		if not await _slide(out[1], 1.0, id):
			return
		_play_anim("walk", 0.9)
		if not await _slide(out[2], 0.7, id):
			return
	crossing = false
	_current_anim = ""
	_last_seen = player.global_position
	Sfx.play_3d("growl", global_position + Vector3.UP * 1.6, 6.0, 0.8, 50.0)
	_enter(State.SEARCH)


## Moves him straight to `to` over `seconds` of game time (a climb is not
## walking: no navmesh, no collisions). False if the climb was cancelled.
func _slide(to: Vector3, seconds: float, id: int, rungs := false) -> bool:
	var from := global_position
	var t := 0.0
	var clank := 0.0
	while t < seconds:
		await get_tree().physics_frame
		if id != _cross_id or not is_inside_tree():
			return false
		if get_tree().paused:
			continue
		var d := get_physics_process_delta_time()
		t = minf(seconds, t + d)
		global_position = from.lerp(to, t / seconds)
		if rungs:
			clank -= d
			if clank <= 0.0:
				clank = 0.55
				Sfx.play_3d("step_metal_%d" % (randi() % 4), global_position + Vector3.UP * 0.5, -4.0, 0.75, 25.0)
	return true


## Waits `seconds` of game time. False if the climb was cancelled.
func _hold(seconds: float, id: int) -> bool:
	var t := 0.0
	while t < seconds:
		await get_tree().physics_frame
		if id != _cross_id or not is_inside_tree():
			return false
		if not get_tree().paused:
			t += get_physics_process_delta_time()
	return true


func _face(p: Vector3) -> void:
	var d := p - global_position
	if Vector2(d.x, d.z).length() > 0.05:
		rotation.y = atan2(d.x, d.z)


## Plays an animation outright (negative speed: backwards, from its end).
func _play_anim(name: String, speed := 1.0) -> void:
	if anim == null or not anim.has_animation(name):
		return
	_current_anim = name
	_attacking = 0.0
	anim.speed_scale = 1.0
	anim.play(name, 0.25, speed, speed < 0.0)


## The ragdoll has settled: he drags himself up onto his knees, facing the
## way his head lay, and stays there dazed (the "stunned" pose).
func _to_knees() -> void:
	var r := ragdoll.root_position()
	var head := ragdoll.body("head")
	if head:
		var d := head.global_position - r
		d.y = 0.0
		if d.length() > 0.2:
			rotation.y = atan2(d.x, d.z)
	global_position.x = r.x
	global_position.z = r.z
	model.rotation = Vector3.ZERO
	_current_anim = ""
	_attacking = 0.0
	_play("stunned")
	Sfx.play_3d("monster_breath", r + Vector3.UP * 0.6, 0.0, 0.8, 25.0)
	ragdoll.recover(1.2)


## Co-op: which of the players he goes for. One he can see beats one he
## can't; the nearest of those; nobody who is down (he leaves them).
func _choose_target() -> bool:
	var best: Node3D = null
	var best_score := INF
	for p: Node3D in players:
		if not is_instance_valid(p) or p.get("downed"):
			continue
		var was := player
		player = p
		var seen := _can_see_player()
		player = was
		var score := global_position.distance_to(p.global_position) - (1000.0 if seen else 0.0)
		if p == player:
			score -= 3.0  # don't flip-flop between them
		if score < best_score:
			best_score = score
			best = p
	if best == null:
		# Everyone is down: nobody to hunt (he keeps patrolling).
		if state == State.CHASE:
			_enter(State.SEARCH)
		return false
	if best != player and state == State.CHASE:
		_last_seen = best.global_position
	player = best
	return true


## Co-op, host: his state for the client (20 times a second).
func net_snapshot() -> Dictionary:
	return {"p": global_position, "y": rotation.y, "my": model.rotation.y, "st": state,
		"a": anim.current_animation if anim else "", "sp": anim.get_playing_speed() if anim else 1.0,
		"limp": ragdoll != null and ragdoll.is_limp, "cr": crossing,
		"lk": _look.influence if _look else 0.0, "lt": _look_at.global_position if _look_at else Vector3.ZERO}


## Co-op, client: the host's snapshot (played back smoothly, 100 ms late).
func apply_net_snapshot(d: Dictionary) -> void:
	if _hold_snaps > 0.0:
		return
	_snaps.append([Time.get_ticks_msec() / 1000.0, d])
	while _snaps.size() > 10:
		_snaps.pop_front()
	var st: int = d.get("st", state)
	if st != state:
		state = st
		state_changed.emit(st)
	if ragdoll:
		var limp: bool = d.get("limp", false)
		if limp and not ragdoll.is_limp:
			ragdoll.go_limp(-model.global_basis.z * 3.0 + Vector3.UP * 0.6, "chest")
		elif not limp and ragdoll.is_limp and not ragdoll.is_recovering():
			_to_knees()
	crossing = d.get("cr", false)
	if _look:
		_look.influence = d.get("lk", 0.0)
		_look_at.global_position = d.get("lt", Vector3.ZERO)
	var a: String = d.get("a", "")
	var sp: float = d.get("sp", 1.0)
	if anim and a != "" and anim.has_animation(a) and (anim.current_animation != a or signf(anim.get_playing_speed()) != signf(sp)):
		anim.play(a, 0.2, signf(sp) if sp != 0.0 else 1.0, sp < 0.0)
	if anim:
		anim.speed_scale = absf(sp) if sp != 0.0 else 1.0


## Holds still for a moment on this screen (your own jumpscare moves him).
func hold_position(seconds: float) -> void:
	_hold_snaps = seconds


func _puppet(delta: float) -> void:
	_hold_snaps -= delta
	if _snaps.is_empty() or _hold_snaps > 0.0:
		return
	if ragdoll and ragdoll.is_limp:
		return
	var t := Time.get_ticks_msec() / 1000.0 - 0.1
	var a: Array = _snaps[0]
	var b: Array = _snaps[-1]
	for i in range(_snaps.size() - 1):
		if _snaps[i][0] <= t and _snaps[i + 1][0] >= t:
			a = _snaps[i]
			b = _snaps[i + 1]
			break
	var k := 1.0 if b[0] <= a[0] else clampf((t - a[0]) / (b[0] - a[0]), 0.0, 1.0)
	var da: Dictionary = a[1]
	var db: Dictionary = b[1]
	var prev := global_position
	global_position = (da.p as Vector3).lerp(db.p, k)
	rotation.y = lerp_angle(da.y, db.y, k)
	model.rotation.y = db.get("my", 0.0)
	velocity = (global_position - prev) / maxf(delta, 0.001)
	_sounds(delta)


## The head turns to the one he is after (the modifier blends in and out).
func _setup_look() -> void:
	var head := skeleton.find_bone("head")
	if head == -1:
		return
	_look_at = Node3D.new()
	_look_at.name = "LookTarget"
	_look_at.top_level = true
	add_child(_look_at)
	_look = LookAtModifier3D.new()
	_look.name = "HeadLook"
	_look.bone_name = "head"
	var rest := skeleton.get_bone_global_rest(head).basis
	_look.forward_axis = _bone_axis(rest, Vector3(0, 0, 1))
	var up_axis := 0
	var best := -1.0
	for a in 3:
		var w := absf(rest[a].normalized().dot(Vector3.UP))
		if w > best:
			best = w
			up_axis = a
	_look.primary_rotation_axis = up_axis
	_look.use_angle_limitation = true
	_look.symmetry_limitation = true
	_look.primary_limit_angle = deg_to_rad(140.0)
	_look.secondary_limit_angle = deg_to_rad(70.0)
	_look.duration = 0.3
	_look.influence = 0.0
	skeleton.add_child(_look)
	_look.target_node = _look.get_path_to(_look_at)


## The bone axis (in its rest space) that points most along `dir`.
func _bone_axis(rest: Basis, dir: Vector3) -> int:
	var best := -2.0
	var axis := 0
	for a in 3:
		for sgn in [1.0, -1.0]:
			var w: float = (rest[a].normalized() * sgn).dot(dir)
			if w > best:
				best = w
				axis = a * 2 + (0 if sgn > 0.0 else 1)
	return axis


func _update_look(delta: float) -> void:
	if _look == null:
		return
	var want := 0.0
	if player and not crossing and state != State.STUNNED and _attacking <= 0.0 \
			and (state == State.CHASE or _since_seen < 2.5):
		want = 0.9
		_look_at.global_position = player.camera.global_position
	_look.influence = move_toward(_look.influence, want, delta * 2.0)


func _catch() -> void:
	velocity = Vector3.ZERO
	play_attack()
	_saw_hide = false
	caught_player.emit()


func _sense() -> void:
	if state == State.STUNNED:
		return
	if not players.is_empty() and not _choose_target():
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
	var target: Vector3 = player.camera.global_position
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


## Plays an animation once and holds its last frame; returns its length.
func act_once(name: String) -> float:
	act(name)
	_look.influence = 0.0
	return anim.get_animation(name).length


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


## What is under the mask: the photo face if this copy of the game has it
## (CamperModel.photo), or no face at all. The mask itself is still there
## until the "unmask" animation pulls it off.
func show_face() -> void:
	barefaced = true
	var look := Look.HOST.duplicate()
	look["skin"] = Look.count("skin") - 1
	var face := model.find_child("face", true, false) as MeshInstance3D
	for i in face.mesh.get_surface_count():
		var slot := face.mesh.surface_get_material(i).resource_name.get_slice(".", 0)
		face.set_surface_override_material(i, CamperModel.paint(slot, look, CamperModel.photo()))
	face.visible = true
	(model.find_child("skull", true, false) as Node3D).visible = false


## The mask is off for good.
func drop_mask() -> void:
	(model.find_child("mask", true, false) as Node3D).visible = false


## The mask back on (the debug panel's rehearsal of the unmasking).
func put_on_mask() -> void:
	barefaced = false
	for part: Array in [["face", false], ["skull", true], ["mask", true]]:
		(model.find_child(part[0], true, false) as Node3D).visible = part[1]


## Where his head is now (the camera looks here).
func head_position() -> Vector3:
	return skeleton.global_transform * skeleton.get_bone_global_pose(skeleton.find_bone("head")) * Vector3(0, 0.12, 0)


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
