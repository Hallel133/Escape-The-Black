class_name RemotePlayer
extends CharacterBody3D
## Another player in co-op, as they are in your world: the survivor body
## (SurvivorBody) moving where they move (their pose arrives ~20 times a
## second and is played back 100 ms late, smoothly in between), and what
## the caveman needs to hunt them (position, eyes, light, hiding place).
## When they are down, aim at them and hold Use to help them up.

## How far behind the newest pose the body is shown (seconds): enough to
## always have two poses to blend between.
const DELAY := 0.1

var peer_id := 0
var look := Look.GUEST
var body: SurvivorBody
## Eye point (the caveman's sight checks aim here).
var camera: Node3D
var crouching := false
var flashlight_on := true
var hidden_in: HideSpot = null
var downed := false
var held := ""
var climbing := false

var _buf: Array = []  # [time, position, yaw, pitch]
var _last_pose := {}
var _revive: Interactable
## Their name over their head (parties of three and four).
var tag: Label3D


func setup(l: Dictionary, peer: int) -> RemotePlayer:
	look = l
	peer_id = peer
	return self


func _ready() -> void:
	add_to_group("partner")
	collision_layer = GameState.L_PLAYER
	collision_mask = 0
	var cs := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.35
	cap.height = 1.75
	cs.shape = cap
	cs.position.y = 0.875
	add_child(cs)
	body = SurvivorBody.new().setup(look)
	add_child(body)
	camera = Node3D.new()
	camera.name = "Eyes"
	camera.position = Vector3(0, Player.STAND_EYE, 0)
	add_child(camera)
	if GameState.party() > 2:
		# Three or four of you: who is who, close up.
		tag = Label3D.new()
		tag.text = Net.name_of(peer_id, true)
		tag.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		tag.pixel_size = 0.0022
		tag.font_size = 44
		tag.outline_size = 10
		tag.modulate = Color(0.85, 0.85, 0.8, 0.75)
		tag.position.y = 2.05
		tag.visibility_range_end = 9.0
		add_child(tag)
	_revive = ReviveSpot.new()
	_revive.partner = self
	add_child(_revive)


## A pose from the network (see Player.net_pose).
func push_pose(d: Dictionary) -> void:
	var now := Time.get_ticks_msec() / 1000.0
	_buf.append([now, d.get("p", global_position), float(d.get("y", 0.0)), float(d.get("pi", 0.0))])
	while _buf.size() > 12:
		_buf.pop_front()
	crouching = d.get("c", false)
	flashlight_on = d.get("f", true)
	climbing = d.get("cl", false)
	downed = d.get("dn", false)
	held = d.get("h", "")
	var hid: String = d.get("hd", "")
	hidden_in = Net.node(hid) as HideSpot if hid != "" else null
	if tag:
		tag.visible = hidden_in == null
	if body:
		body.set_held(held)
		body.crouching = crouching
		body.climbing = climbing
		body.acting = d.get("a", false)
		body.reviving = d.get("rv", false)
		body.flashlight_on = flashlight_on
		body.on_floor = d.get("fl", true)
		body.vertical_speed = float(d.get("vy", 0.0))
		body.visible = hidden_in == null
		if downed and not body.downed:
			body.go_down(Vector3(randf_range(-1, 1), 0, randf_range(-1, 1)).normalized() * 1.5)
		elif body.downed and not downed:
			body.get_up()
		if d.get("j", 0) != _last_pose.get("j", 0):
			body.jumped()
		if d.get("l", 0) != _last_pose.get("l", 0):
			body.landed(d.get("lh", false))
		if d.get("i", 0) != _last_pose.get("i", 0):
			body.interact()
	_last_pose = d


func _physics_process(_delta: float) -> void:
	if _buf.is_empty():
		return
	var t := Time.get_ticks_msec() / 1000.0 - DELAY
	var a: Array = _buf[0]
	var b: Array = _buf[-1]
	for i in range(_buf.size() - 1):
		if _buf[i][0] <= t and _buf[i + 1][0] >= t:
			a = _buf[i]
			b = _buf[i + 1]
			break
	var k := 1.0
	if b[0] > a[0]:
		k = clampf((t - a[0]) / (b[0] - a[0]), 0.0, 1.0)
	if t > b[0]:
		a = b
		k = 1.0
	var prev := global_position
	global_position = (a[1] as Vector3).lerp(b[1], k)
	rotation.y = lerp_angle(a[2], b[2], k)
	var pitch := lerpf(a[3], b[3], k)
	camera.position.y = (Player.CROUCH_EYE if crouching else Player.STAND_EYE)
	if body:
		var dt := get_physics_process_delta_time()
		var v := (global_position - prev) / maxf(dt, 0.001)
		body.speed = lerpf(body.speed, Vector2(v.x, v.z).length(), 0.3)
		_steps(dt, body.speed)
		body.pitch = pitch
		# The model faces +Z; the player looks down -Z.
		body.rotation.y = PI


var _step_t := 0.0


## Their footsteps, on whatever they walk on (you hear them coming).
func _steps(dt: float, speed: float) -> void:
	if speed < 0.4 or not body.on_floor or climbing or hidden_in or downed:
		return
	var before := _step_t
	_step_t += dt * speed / 1.6
	if floor(before) == floor(_step_t):
		return
	var island := get_tree().get_first_node_in_group("island") as Island
	var surface := island.surface_at(global_position) if island else "grass"
	var n := "step_%s_%d" % [surface, randi() % 4]
	var vol := -16.0 if crouching else (-4.0 if speed > 4.3 else -10.0)
	Sfx.play_3d(n if Sfx.has(n) else "step", global_position, vol, randf_range(0.9, 1.1), 25.0)


## The caveman calls this on the player he catches; for the partner it
## happens on their machine.
func force_unhide() -> void:
	pass


## Aim at your partner while they are down and hold Use: you haul them up.
class ReviveSpot extends Interactable:
	var partner: RemotePlayer

	func _ready() -> void:
		var cs := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = Vector3(1.2, 0.8, 1.6)
		cs.shape = box
		cs.position.y = 0.35
		add_child(cs)

	func get_prompt(player: Player) -> String:
		if partner == null or not partner.downed or player.acting or player.downed:
			return ""
		return "Help %s up" % Net.name_of(partner.peer_id)

	func interact(player: Player) -> void:
		if partner == null or not partner.downed or player.acting or player.downed:
			return
		player.reviving = true
		var ok: bool = await player.actions.run("pull", partner.global_position + Vector3(0, 0.4, 0))
		player.reviving = false
		if ok and partner.downed:
			Net.send_to(partner.peer_id, "revive")
			GameState.say("You haul %s to their feet." % Net.name_of(partner.peer_id))
