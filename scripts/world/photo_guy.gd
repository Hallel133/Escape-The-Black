class_name PhotoGuy
extends Node3D
## NIGHTMARE: someone with a flat, photographed face and a big smile stands
## in the jungle. They do nothing. They just keep facing you.

var _t := 0.0


static func place(parent: Node3D, at: Vector3, look: Dictionary) -> void:
	var g := PhotoGuy.new()
	parent.add_child(g)
	g.position = at
	var m := Assets.instance(SurvivorBody.MODEL)
	if m == null:
		return
	g.add_child(m)
	CamperModel.dress(m, look, true)
	(m.find_child("AnimationPlayer", true, false) as AnimationPlayer).play("relax")


func _process(delta: float) -> void:
	_t -= delta
	if _t > 0.0:
		return
	# A few stiff turns a second, not a smooth one.
	_t = 0.25
	var cam := get_viewport().get_camera_3d()
	if cam and cam.global_position.distance_to(global_position) < 40.0:
		var d := cam.global_position - global_position
		rotation.y = atan2(d.x, d.z)
