class_name Rat
extends Node3D
## A sewer rat: noses about, squeaks and bolts along the tunnel when your
## light or your footsteps come near, then goes still again.

var _flee := Vector3.ZERO
var _flee_t := 0.0
var _body: Node3D


func _ready() -> void:
	_body = Node3D.new()
	add_child(_body)
	rotation.y = randf() * TAU
	# A real (scanned) rat, scaled up to a sewer rat; the old stand-in if missing.
	if LowPoly.prop(_body, "street_rat", Vector3.ZERO, PI, 1.7) != null:
		return
	var fur := LowPoly.mat(Color(0.16, 0.13, 0.11))
	LowPoly.mesh(_body, LowPoly.sphere(0.07, 6, 4), Color.WHITE, Vector3(0, 0.06, 0), Vector3.ZERO, 0.0, fur).scale = Vector3(1, 0.8, 1.8)
	LowPoly.mesh(_body, LowPoly.sphere(0.04, 6, 4), Color.WHITE, Vector3(0, 0.07, -0.13), Vector3.ZERO, 0.0, fur)
	LowPoly.mesh(_body, LowPoly.cylinder(0.008, 0.004, 0.22, 4), Color(0.45, 0.32, 0.3), Vector3(0, 0.04, 0.2), Vector3(PI / 2 + 0.2, 0, 0))
	for sx: float in [-1.0, 1.0]:
		LowPoly.mesh(_body, LowPoly.sphere(0.008, 4, 3), Color(0.9, 0.1, 0.05), Vector3(sx * 0.02, 0.09, -0.16), Vector3.ZERO, 2.0)
	rotation.y = randf() * TAU


func _process(delta: float) -> void:
	var player := get_tree().get_first_node_in_group("player") as Node3D
	if player == null:
		return
	if _flee_t > 0.0:
		_flee_t -= delta
		global_position += _flee * delta
		_body.position.y = absf(sin(_flee_t * 40.0)) * 0.02
		if _flee_t <= 0.0:
			queue_free()  # into a crack in the brick
		return
	var to := global_position - player.global_position
	if to.length() < 4.0:
		to.y = 0.0
		_flee = to.normalized() * randf_range(2.5, 3.2)
		_flee_t = randf_range(0.35, 0.5)
		rotation.y = atan2(-_flee.x, -_flee.z)
		Sfx.play_3d("squeak", global_position, -8.0, randf_range(1.1, 1.5), 12.0)
	elif randf() < delta * 0.5:
		rotation.y += randf_range(-0.8, 0.8)
