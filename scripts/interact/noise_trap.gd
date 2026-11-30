class_name NoiseTrap
extends Area3D
## Hanging cans or dry twigs. Step into it and the Caveman hears you.

var kind := "twigs"
var armed := true
var _visual: Node3D


func setup(trap_kind: String, rng: RandomNumberGenerator) -> NoiseTrap:
	kind = trap_kind
	collision_layer = 0
	collision_mask = 2
	_visual = Node3D.new()
	add_child(_visual)
	var cs := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	if kind == "cans":
		shape.size = Vector3(3.0, 1.2, 0.8)
		for x: float in [-1.5, 1.5]:
			LowPoly.mesh(_visual, LowPoly.box_mesh(Vector3(0.06, 1.0, 0.06)), Color(0.35, 0.25, 0.15), Vector3(x, 0.5, 0))
		LowPoly.mesh(_visual, LowPoly.box_mesh(Vector3(3.0, 0.01, 0.01)), Color(0.6, 0.6, 0.55), Vector3(0, 0.45, 0))
		for i in 5:
			LowPoly.mesh(_visual, LowPoly.cylinder(0.05, 0.05, 0.14, 6), Color(0.55, 0.52, 0.48), Vector3(-1.0 + i * 0.5, 0.33, 0), Vector3.ZERO, 0.3)
	else:
		shape.size = Vector3(1.8, 1.0, 1.8)
		for i in 9:
			var b := LowPoly.mesh(_visual, LowPoly.box_mesh(Vector3(0.7, 0.04, 0.04)), Color(0.4, 0.3, 0.2), Vector3(rng.randf_range(-0.5, 0.5), 0.03, rng.randf_range(-0.5, 0.5)))
			b.rotation.y = rng.randf() * TAU
	cs.shape = shape
	cs.position = Vector3(0, shape.size.y / 2, 0)
	add_child(cs)
	body_entered.connect(_on_body_entered)
	return self


func _on_body_entered(body: Node3D) -> void:
	if not armed or not (body is Player):
		return
	armed = false
	var quiet := 0.6 if (body as Player).crouching else 1.0
	if kind == "cans":
		Sfx.play_3d("cans", global_position, 2.0)
		NoiseBus.emit_noise(global_position, 2.4 * quiet, "trap")
		GameState.say("*CLANG CLANG* ...that was loud.")
	else:
		Sfx.play_3d("twig", global_position, 4.0)
		NoiseBus.emit_noise(global_position, 1.5 * quiet, "trap")
		GameState.say("*crack*")
		_visual.scale = Vector3(1.4, 0.3, 1.4)
	await get_tree().create_timer(30.0).timeout
	if is_instance_valid(self):
		armed = true
		_visual.scale = Vector3.ONE


# --- co-op ----------------------------------------------------------------------

func net_state() -> Dictionary:
	return {"a": armed}


func apply_net_state(d: Dictionary) -> void:
	var a: bool = d.get("a", true)
	if a == armed:
		return
	armed = a
	if kind != "cans" and _visual:
		_visual.scale = Vector3.ONE if armed else Vector3(1.4, 0.3, 1.4)
	if not armed:
		Sfx.play_3d("cans" if kind == "cans" else "twig", global_position, 2.0 if kind == "cans" else 4.0)
