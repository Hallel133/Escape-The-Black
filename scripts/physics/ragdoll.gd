class_name Ragdoll
extends Node
## A physical skeleton for any imported character: one rigid body per bone
## (capsules sized from the bones), joined by joints with human limits
## (knees and elbows hinge one way, shoulders, hips, neck and spine swing in
## a cone). While animated it does nothing; `go_limp()` hands the body to
## physics (it crumples, tumbles and lands on whatever is there, an impulse
## sends it the way it was hit), `recover()` blends the animation back in.
##
##   var rd := Ragdoll.attach(skeleton, {"hips": 18.0, "chest": 16.0, ...})
##   rd.go_limp(direction * 9.0, "chest")
##   ...
##   await rd.recover(0.8)
##
## The bodies collide with the world only (not with each other, the player
## or the owner's capsule), on their own layer (GameState.L_RAGDOLL).

signal recovered

## Joint limits per bone kind, degrees, about the bone body's own axes:
## X sideways (bending forward/back), Y (swinging out to the side), Z along
## the bone (twist). Knees and elbows bend one way only. Generic 6-DOF
## joints: with Godot Physics they stay steady on the ground where
## cone-twist joints shake themselves apart.
const LIMITS := {
	"spine": [-25.0, 25.0, -12.0, 12.0, -15.0, 15.0],
	"chest": [-20.0, 20.0, -10.0, 10.0, -12.0, 12.0],
	"neck": [-35.0, 35.0, -25.0, 25.0, -40.0, 40.0],
	"head": [-25.0, 25.0, -20.0, 20.0, -30.0, 30.0],
	"upperarm": [-85.0, 85.0, -70.0, 70.0, -40.0, 40.0],
	"forearm": [-135.0, 3.0, -4.0, 4.0, -35.0, 35.0],
	"hand": [-40.0, 40.0, -20.0, 20.0, -15.0, 15.0],
	"thigh": [-75.0, 60.0, -30.0, 30.0, -20.0, 20.0],
	"shin": [-3.0, 130.0, -4.0, 4.0, -10.0, 10.0],
	"foot": [-35.0, 30.0, -10.0, 10.0, -10.0, 10.0],
}
const DEFAULT_LIMITS := [-30.0, 30.0, -20.0, 20.0, -20.0, 20.0]

var skeleton: Skeleton3D
var simulator: PhysicalBoneSimulator3D
var bones := {}  # bone name -> PhysicalBone3D
var is_limp := false
var _blend: Tween


## Builds the physical bones under `skel`. `masses` (kg per bone name) is
## optional; everything else is worked out from the rest pose.
## `shapes` overrides a bone's capsule: name -> [radius, length] (the head,
## which has no child bone to measure, is the one that needs it most).
static func attach(skel: Skeleton3D, masses := {}, shapes := {}, thickness := 0.22) -> Ragdoll:
	var rd := Ragdoll.new()
	rd.name = "Ragdoll"
	rd.skeleton = skel
	skel.add_child(rd)
	rd._build(masses, shapes, thickness)
	return rd


func _build(masses: Dictionary, shapes: Dictionary, thickness: float) -> void:
	simulator = PhysicalBoneSimulator3D.new()
	simulator.name = "PhysicalBoneSimulator3D"
	skeleton.add_child(simulator)
	for i in skeleton.get_bone_count():
		var bone_name := skeleton.get_bone_name(i)
		var length := _bone_length(i)
		var dir := _bone_dir(i)
		var radius := clampf(length * thickness, 0.04, 0.2)
		if bone_name.begins_with("hips") or bone_name.begins_with("chest") or bone_name.begins_with("spine"):
			radius = clampf(length * 0.8, 0.12, 0.22)
		elif bone_name.begins_with("head"):
			radius = 0.11
			length = 0.26
		elif bone_name.begins_with("neck"):
			radius = 0.065
		if shapes.has(bone_name):
			radius = shapes[bone_name][0]
			length = shapes[bone_name][1]
		var pb := PhysicalBone3D.new()
		pb.name = "PB_" + bone_name.replace(".", "_")
		pb.bone_name = bone_name
		pb.collision_layer = GameState.L_RAGDOLL
		pb.collision_mask = GameState.L_WORLD | GameState.L_DOOR | GameState.L_ROOF
		pb.mass = float(masses.get(bone_name, 3.0))
		pb.friction = 0.9
		pb.bounce = 0.0
		pb.linear_damp = 0.15
		pb.angular_damp = 2.5
		# The body sits halfway along the bone, its -Z pointing down the bone
		# (like Godot's own "Create physical skeleton").
		var up := Vector3.UP if absf(dir.dot(Vector3.UP)) < 0.95 else Vector3.BACK
		var body := Transform3D(Basis.looking_at(dir, up), dir * length * 0.5)
		pb.body_offset = body
		pb.joint_offset = Transform3D(Basis.IDENTITY, Vector3(0, 0, length * 0.5))
		var cs := CollisionShape3D.new()
		var cap := CapsuleShape3D.new()
		cap.radius = radius
		cap.height = maxf(length, radius * 2.0 + 0.01)
		cs.shape = cap
		cs.rotation = Vector3(PI / 2, 0, 0)  # capsule along -Z
		pb.add_child(cs)
		_set_joint(pb, bone_name, i)
		# Placed on its bone (rest pose) before it enters the tree: the joints
		# take their anchors from where the bodies are at that moment.
		pb.transform = skeleton.get_bone_global_rest(i) * body
		simulator.add_child(pb)
		bones[bone_name] = pb
	simulator.active = false


## Joint per bone: none for the root, a limited 6-DOF joint for the rest.
func _set_joint(pb: PhysicalBone3D, bone_name: String, i: int) -> void:
	if skeleton.get_bone_parent(i) == -1:
		pb.joint_type = PhysicalBone3D.JOINT_TYPE_NONE
		return
	var kind := bone_name.get_slice(".", 0).get_slice("_", 0).to_lower()
	var lim: Array = LIMITS.get(kind, DEFAULT_LIMITS)
	pb.joint_type = PhysicalBone3D.JOINT_TYPE_6DOF
	for a in 3:
		var ax: String = ["x", "y", "z"][a]
		pb.set("joint_constraints/%s/linear_limit_enabled" % ax, true)
		pb.set("joint_constraints/%s/linear_limit_upper" % ax, 0.0)
		pb.set("joint_constraints/%s/linear_limit_lower" % ax, 0.0)
		pb.set("joint_constraints/%s/angular_limit_enabled" % ax, true)
		pb.set("joint_constraints/%s/angular_limit_lower" % ax, lim[a * 2])
		pb.set("joint_constraints/%s/angular_limit_upper" % ax, lim[a * 2 + 1])
		pb.set("joint_constraints/%s/angular_limit_softness" % ax, 0.5)
		pb.set("joint_constraints/%s/angular_restitution" % ax, 0.0)
		pb.set("joint_constraints/%s/angular_damping" % ax, 1.0)


func _bone_dir(i: int) -> Vector3:
	var rest := skeleton.get_bone_global_rest(i)
	var kids := skeleton.get_bone_children(i)
	var d := Vector3.ZERO
	if kids.size() > 0:
		# Toward the child (the average of them, for the hips and chest).
		for k in kids:
			d += skeleton.get_bone_global_rest(k).origin - rest.origin
	if d.length() < 0.001:
		d = rest.basis.y  # a leaf: along the bone's own axis
	return (rest.basis.inverse() * d).normalized()


func _bone_length(i: int) -> float:
	var rest := skeleton.get_bone_global_rest(i)
	var kids := skeleton.get_bone_children(i)
	if kids.size() == 1:
		return maxf(0.05, (skeleton.get_bone_global_rest(kids[0]).origin - rest.origin).length())
	if kids.size() > 1:
		var best := 0.0
		for k in kids:
			best = maxf(best, (skeleton.get_bone_global_rest(k).origin - rest.origin).length())
		return clampf(best * 0.8, 0.08, 0.5)
	var parent := skeleton.get_bone_parent(i)
	var pl := (rest.origin - skeleton.get_bone_global_rest(parent).origin).length() if parent != -1 else 0.2
	return clampf(pl * 0.6, 0.08, 0.3)


## The body goes limp from its current animated pose. `impulse` is the
## blow as a speed (m/s) given to the body, most of it at `at_bone`.
func go_limp(impulse := Vector3.ZERO, at_bone := "") -> void:
	if _blend:
		_blend.kill()
	is_limp = true
	simulator.active = true
	simulator.influence = 1.0
	simulator.physical_bones_start_simulation()
	if impulse != Vector3.ZERO:
		# The blow mostly moves the upper body (it topples), a little the
		# legs (they buckle); the bone that was hit takes the most.
		var root_y := root_position().y
		for pb: PhysicalBone3D in bones.values():
			var w := clampf((pb.global_position.y - root_y) / 0.8 + 0.25, 0.1, 1.0)
			if at_bone != "" and pb == bones.get(at_bone):
				w = 1.4
			pb.apply_central_impulse(impulse * w * pb.mass)


## Blends from wherever physics left the body back to the animation over
## `seconds`, then turns physics off. Awaitable.
func recover(seconds := 0.8) -> void:
	if not is_limp:
		return
	if _blend:
		_blend.kill()
	_blend = create_tween()
	_blend.tween_property(simulator, "influence", 0.0, seconds).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	await _blend.finished
	simulator.physical_bones_stop_simulation()
	simulator.active = false
	simulator.influence = 1.0
	is_limp = false
	recovered.emit()


func is_recovering() -> bool:
	return _blend != null and _blend.is_valid() and _blend.is_running()


## Snaps straight back to the animation (a reset, a teleport).
func stop() -> void:
	if _blend:
		_blend.kill()
	if is_limp:
		simulator.physical_bones_stop_simulation()
	simulator.active = false
	simulator.influence = 1.0
	is_limp = false


## Where the body is now (the root bone's body), in world space.
func root_position() -> Vector3:
	for i in skeleton.get_bone_count():
		if skeleton.get_bone_parent(i) == -1:
			return (bones[skeleton.get_bone_name(i)] as PhysicalBone3D).global_position
	return skeleton.global_position


## The world-space body of a bone.
func body(bone_name: String) -> PhysicalBone3D:
	return bones.get(bone_name)
