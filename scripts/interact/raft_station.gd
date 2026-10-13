class_name RaftStation
extends EscapeStation
## Escape #4: build a raft on the west beach. Four loads of bamboo (cut in
## the bamboo grove with a machete), rope to lash them, a tarp for a sail.
## Then drag it into the surf and hold on while it clears the breakers.

var _bundles: Array[Node3D] = []
var _lashing: Node3D
var _sail: Node3D
var _rest := Vector3.ZERO


func setup() -> RaftStation:
	route = "raft"
	texts = {
		"raft_bamboo": ["Lay down the Bamboo Poles", "A raft frame - needs bamboo (cut it with a machete)", "Bamboo laid down."],
		"raft_rope": ["Lash it together with Rope", "Loose poles - needs Rope to lash them", "Lashed tight. It floats... it needs a sail."],
		"raft_tarp": ["Rig the Canvas Tarp as a sail", "No sail - needs a Canvas Tarp", "The tarp snaps in the wind. Ready to push off."],
	}
	var wood := Assets.lib("lib_bark")
	# Two rollers on the sand and a paddle leaning on them.
	for x: float in [-0.9, 0.9]:
		LowPoly.mesh(self, LowPoly.cylinder(0.12, 0.12, 1.8, 10), Color.WHITE, Vector3(x, 0.12, 0), Vector3(PI / 2, 0, 0), 0.0, wood)
	LowPoly.mesh(self, LowPoly.box_mesh(Vector3(0.06, 0.04, 1.5)), Color.WHITE, Vector3(1.3, 0.3, 0.6), Vector3(0.3, 0.4, 0.2), 0.0, Assets.lib("lib_planks"))
	LowPoly.mesh(self, LowPoly.box_mesh(Vector3(0.2, 0.03, 0.35)), Color.WHITE, Vector3(1.4, 0.55, 1.3), Vector3(0.3, 0.4, 0.2), 0.0, Assets.lib("lib_planks"))
	for i in 4:
		var b := LowPoly.item_model("bamboo")
		b.position = Vector3(0, 0.24, -0.45 + i * 0.3)
		b.visible = false
		add_child(b)
		_bundles.append(b)
	_lashing = Node3D.new()
	add_child(_lashing)
	for x: float in [-0.8, 0.0, 0.8]:
		LowPoly.mesh(_lashing, LowPoly.box_mesh(Vector3(0.05, 0.05, 1.3)), Color.WHITE, Vector3(x, 0.42, 0), Vector3.ZERO, 0.0, Assets.lib("lib_rope"))
	_sail = Node3D.new()
	add_child(_sail)
	LowPoly.mesh(_sail, LowPoly.cylinder(0.04, 0.05, 2.6, 8), Color.WHITE, Vector3(0, 1.6, 0), Vector3.ZERO, 0.0, Assets.lib("lib_bamboo"))
	var sail := MeshInstance3D.new()
	var quad := QuadMesh.new()
	quad.size = Vector2(1.3, 1.6)
	sail.mesh = quad
	sail.material_override = Assets.lib("lib_sail")
	sail.position = Vector3(0, 1.85, 0.05)
	sail.rotation = Vector3(0, PI / 2, 0.05)
	_sail.add_child(sail)
	LowPoly.add_box_collision(self, Vector3(2.6, 1.0, 1.8), Vector3(0, 0.4, 0))
	_refresh()
	return self


func action_point(st: Dictionary) -> Vector3:
	if st.flag == "raft_bamboo":
		var n: int = mini(GameState.progress.raft_bamboo, _bundles.size() - 1)
		return _bundles[n].global_position + Vector3(0, 0.2, 0)
	if st.flag == "raft_tarp":
		return global_position + Vector3(0, 1.4, 0)
	return global_position + Vector3(0, 0.45, 0)


func _refresh() -> void:
	var n: int = GameState.progress.raft_bamboo
	for i in _bundles.size():
		_bundles[i].visible = i < n
	_lashing.visible = GameState.progress.raft_rope
	_sail.visible = GameState.progress.raft_tarp


func get_prompt(player: Player) -> String:
	if seq_active:
		return "Paddle! Hold on to the raft!"
	var p := step_prompt(player)
	return p if p != "" else "Push off into the surf (LOUD)"


func interact(player: Player) -> void:
	if seq_active:
		return
	if not GameState.route_ready(route):
		try_step(player)
		return
	_rest = position
	Sfx.play_3d("splash", global_position, 2.0)
	GameState.say("You drag it into the surf. The breakers fight you every metre...")
	start_sequence("Clearing the breakers", GameState.by_difficulty(16.0, 20.0, 26.0), 2.0, 1.6, 4.5, "")


func _on_tick(t: float) -> void:
	# The raft creeps towards the water while you fight the waves.
	var seaward := -Vector3(position.x, 0, position.z).normalized()
	position = _rest + seaward * t * 2.0 + Vector3(0, sin(t * 40.0) * 0.04, 0)


func _on_cancel() -> void:
	position = _rest
	GameState.say("You let go. The waves throw the raft back onto the sand.")


func _leave_message() -> String:
	return "You let go of the raft."


func _on_complete() -> void:
	position = _rest
	GameState.escaped.emit("raft")
