class_name SurvivorBody
extends Node3D
## A survivor as the other player sees them (co-op): the camper model
## (tools/blender/survivor.py) dressed in their look (Look, CamperModel), its animation picked from how they move,
## the torso and head bending to where they look, a real beam from the
## torch in their right hand, and a ragdoll fall when they go down.
##
## The owner sets the state each frame (RemotePlayer, from the network):
##   speed, vertical_speed, on_floor, crouching, climbing, acting, downed,
##   reviving, pitch, flashlight_on
## and calls jumped() / landed() / interact() / go_down(push) for one-shots.

const MASSES := {"hips": 12.0, "spine": 8.0, "chest": 10.0, "neck": 2.0, "head": 4.5,
	"upperarm.L": 2.2, "upperarm.R": 2.2, "forearm.L": 1.4, "forearm.R": 1.4, "hand.L": 0.5, "hand.R": 0.7,
	"thigh.L": 7.0, "thigh.R": 7.0, "shin.L": 3.5, "shin.R": 3.5, "foot.L": 1.0, "foot.R": 1.0}
const SHAPES := {"head": [0.1, 0.22], "neck": [0.05, 0.09], "hips": [0.13, 0.16], "spine": [0.12, 0.19], "chest": [0.14, 0.18]}
## Where the torch's lens is in the rest pose (skeleton space, metres);
## at rest the torch hangs along the hand, pointing down.
const TORCH_REST := Vector3(-0.292, 0.745, 0.034)

const MODEL := "camper"

var look := Look.HOST
## NIGHTMARE: the head is the photo head.
var nightmare := false
## The standing animation ("relax" in the menu: the torch hangs).
var stand_anim := "idle"
var model: Node3D
var anim: AnimationPlayer
var skeleton: Skeleton3D
var ragdoll: Ragdoll
var torch: SpotLight3D
var _aim: AimModifier

var speed := 0.0
var vertical_speed := 0.0
var on_floor := true
var crouching := false
var climbing := false
var acting := false
var downed := false
var reviving := false
var pitch := 0.0
var flashlight_on := true

var _current := ""
var _one_shot := 0.0
var _limp_t := 0.0
var _held_id := ""
var _held_att: BoneAttachment3D


## Bends the spine, chest and neck to where the player looks (after the
## animation, before the ragdoll).
class AimModifier extends SkeletonModifier3D:
	var pitch := 0.0
	var bones: Array[int] = []
	var weights: Array[float] = []

	func _process_modification() -> void:
		var sk := get_skeleton()
		if sk == null:
			return
		for k in bones.size():
			var i := bones[k]
			var pose := sk.get_bone_global_pose(i)
			pose.basis = Basis(Vector3.RIGHT, -pitch * weights[k]) * pose.basis
			sk.set_bone_global_pose(i, pose)


func setup(l: Dictionary, photo_face := false) -> SurvivorBody:
	look = l
	nightmare = photo_face
	return self


## Changes the look on the spot (the dressing room).
func dress(l: Dictionary, photo_face := nightmare) -> void:
	look = l
	nightmare = photo_face
	if model:
		CamperModel.dress(model, look, nightmare)


func _ready() -> void:
	model = Assets.instance(MODEL)
	if model == null:
		push_warning("SurvivorBody: no model for '%s' (asset excluded from this export?)" % MODEL)
		print("coop: survivor body FAILED to load model '%s'" % MODEL)
		return
	print("coop: survivor body loaded '%s'" % MODEL)
	add_child(model)
	CamperModel.dress(model, look, nightmare)
	anim = model.find_child("AnimationPlayer", true, false) as AnimationPlayer
	var skels := model.find_children("*", "Skeleton3D", true, false)
	if skels.is_empty():
		return
	skeleton = skels[0] as Skeleton3D
	_aim = AimModifier.new()
	_aim.name = "Aim"
	for pair: Array in [["spine", 0.25], ["chest", 0.3], ["neck", 0.45]]:
		var i := skeleton.find_bone(pair[0])
		if i != -1:
			_aim.bones.append(i)
			_aim.weights.append(pair[1])
	skeleton.add_child(_aim)
	ragdoll = Ragdoll.attach(skeleton, MASSES, SHAPES)
	# The torch beam, held in the right hand.
	var hand := skeleton.find_bone("hand.R")
	if hand != -1:
		var att := BoneAttachment3D.new()
		att.bone_name = "hand.R"
		skeleton.add_child(att)
		torch = SpotLight3D.new()
		torch.light_color = Color(1.0, 0.92, 0.78)
		torch.light_energy = 2.6
		torch.spot_range = 22.0
		torch.spot_angle = 24.0
		torch.spot_angle_attenuation = 1.4
		torch.light_volumetric_fog_energy = 1.2
		torch.shadow_enabled = GameState.hq()
		att.add_child(torch)
		var light_rest := Transform3D(Basis(Vector3.RIGHT, -PI / 2), TORCH_REST)
		torch.transform = skeleton.get_bone_global_rest(hand).affine_inverse() * light_rest
	# Whatever is in their other hand (the tool/item they're holding), so
	# an item doesn't just vanish when your partner picks it up.
	var hand_l := skeleton.find_bone("hand.L")
	if hand_l != -1:
		_held_att = BoneAttachment3D.new()
		_held_att.bone_name = "hand.L"
		skeleton.add_child(_held_att)
	_play(stand_anim)


## Updates what's shown in their free hand (the item they're holding, or
## nothing). Safe to call every frame; it only rebuilds on a real change.
func set_held(id: String) -> void:
	if id == _held_id or _held_att == null:
		return
	_held_id = id
	for c in _held_att.get_children():
		c.queue_free()
	if id != "":
		var m := LowPoly.item_model(id)
		if m:
			m.name = "Held"
			m.scale = Vector3.ONE * 0.6
			m.rotation = Vector3(0, 0, -PI / 2)
			_held_att.add_child(m)


func _process(delta: float) -> void:
	if anim == null:
		return
	if _aim:
		_aim.pitch = lerpf(_aim.pitch, clampf(pitch, -1.2, 1.2) if not (downed or climbing) else 0.0, minf(1.0, delta * 12.0))
	if torch:
		torch.visible = flashlight_on
	if ragdoll and ragdoll.is_limp:
		_limp_t -= delta
		if _limp_t <= 0.0 and not ragdoll.is_recovering():
			_play("downed" if downed else "get_up")
			ragdoll.recover(0.9)
		return
	_one_shot -= delta
	if downed:
		_play("downed")
	elif reviving:
		_play("revive")
	elif climbing:
		_play("climb", 1.2)
	elif _one_shot > 0.0:
		return
	elif not on_floor and vertical_speed < -2.5:
		_play("fall")
	elif not on_floor:
		return  # still in the jump
	elif acting:
		_play("interact")
	elif crouching:
		_play("crouch_walk" if speed > 0.3 else "crouch_idle", maxf(0.6, speed / 1.5))
	elif speed > 4.3:
		_play("run", speed / 5.8)
	elif speed > 0.3:
		_play("walk", speed / 3.0)
	else:
		_play(stand_anim)


func jumped() -> void:
	_one_shot = 0.35
	_play("jump")


func landed(hard := false) -> void:
	_one_shot = 0.5 if hard else 0.3
	_play("land", 1.0 if hard else 1.6)


func interact() -> void:
	_one_shot = 0.9
	_play("interact")


## Knocked down (caught, a fatal fall): the body drops, then lies there
## (the "downed" loop) until revived.
func go_down(push := Vector3.ZERO) -> void:
	downed = true
	if ragdoll:
		ragdoll.go_limp(push, "chest")
		_limp_t = 1.6


## Revived: up off the ground.
func get_up() -> void:
	downed = false
	if ragdoll and ragdoll.is_limp:
		ragdoll.stop()
	_one_shot = 1.4
	_play("get_up")


func _play(name: String, rate := 1.0) -> void:
	if anim == null or not anim.has_animation(name):
		return
	anim.speed_scale = clampf(rate, 0.3, 2.5)
	if _current != name:
		_current = name
		anim.play(name, 0.2)


func current_animation() -> String:
	return _current
