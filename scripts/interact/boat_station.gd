class_name BoatStation
extends EscapeStation
## Escape #1: patch the hull (planks + hammer), fuel it, pull the cord.

var _hole: Node3D
var _patch: Node3D
var _hull: Node3D


func setup() -> BoatStation:
	_hull = Node3D.new()
	add_child(_hull)
	var paint := Color(0.3, 0.36, 0.4)
	var wood := Assets.surface("planks", Color(0.65, 0.75, 0.85), 0.85, 0.0, 0.8, false)
	LowPoly.mesh(_hull, LowPoly.box_mesh(Vector3(1.5, 0.15, 3.6)), paint, Vector3(0, 0.1, 0), Vector3.ZERO, 0.0, wood)
	for x: float in [-0.72, 0.72]:
		LowPoly.mesh(_hull, LowPoly.box_mesh(Vector3(0.1, 0.6, 3.6)), paint, Vector3(x, 0.4, 0), Vector3.ZERO, 0.0, wood)
	LowPoly.mesh(_hull, LowPoly.prism(Vector3(1.5, 0.9, 0.6)), paint, Vector3(0, 0.4, -2.05), Vector3(-PI / 2, 0, 0), 0.0, wood)
	LowPoly.mesh(_hull, LowPoly.box_mesh(Vector3(1.5, 0.6, 0.1)), paint, Vector3(0, 0.4, 1.8), Vector3.ZERO, 0.0, wood)
	LowPoly.mesh(_hull, LowPoly.box_mesh(Vector3(1.4, 0.08, 0.3)), paint, Vector3(0, 0.45, 0.2), Vector3.ZERO, 0.0, wood)
	# Outboard motor.
	var metal := Assets.surface("rust_metal", Color(0.5, 0.5, 0.55), 0.5, 0.5, 2.0, false)
	LowPoly.mesh(_hull, LowPoly.box_mesh(Vector3(0.35, 0.45, 0.4)), Color(0.15, 0.15, 0.16), Vector3(0, 0.75, 2.0), Vector3.ZERO, 0.0, metal)
	LowPoly.mesh(_hull, LowPoly.box_mesh(Vector3(0.1, 0.8, 0.1)), Color(0.2, 0.2, 0.2), Vector3(0, 0.2, 2.05), Vector3.ZERO, 0.0, metal)
	_hole = LowPoly.mesh(_hull, LowPoly.box_mesh(Vector3(0.12, 0.35, 0.9)), Color(0.02, 0.02, 0.02), Vector3(-0.73, 0.38, -0.4))
	_patch = Node3D.new()
	_hull.add_child(_patch)
	for i in 3:
		LowPoly.mesh(_patch, LowPoly.box_mesh(Vector3(0.06, 0.12, 1.1)), Color(0.55, 0.38, 0.22), Vector3(-0.8, 0.26 + i * 0.13, -0.4), Vector3.ZERO, 0.0, Assets.surface("planks", Color.WHITE, 0.85, 0.0, 1.0, false))
	LowPoly.add_box_collision(self, Vector3(2.0, 1.4, 4.4), Vector3(0, 0.5, 0))
	_refresh()
	return self


func _process(delta: float) -> void:
	# Gentle bobbing.
	var t := Time.get_ticks_msec() / 1000.0
	_hull.position.y = sin(t * 1.3) * 0.06
	_hull.rotation.z = sin(t * 0.9) * 0.03
	if seq_active:
		_hull.position.x = sin(t * 60.0) * 0.015


func _refresh() -> void:
	var p := GameState.progress
	_patch.visible = p.boat_planks
	_hole.visible = not p.boat_planks


func get_prompt(player: Player) -> String:
	var p := GameState.progress
	if seq_active:
		return "Starting engine... stay close"
	if not p.boat_planks:
		return "Patch hull with Planks" if player.held == "planks" else "Hull is smashed - needs Wooden Planks"
	if not p.boat_hull:
		return "Nail planks with Hammer" if player.held == "hammer" else "Planks are loose - needs Hammer"
	if not p.boat_fuel:
		return "Pour Fuel" if player.held == "fuel" else "Tank is empty - needs Fuel Can"
	return "Pull the starter cord (LOUD)"


func interact(player: Player) -> void:
	var p := GameState.progress
	if seq_active:
		return
	if not p.boat_planks:
		if player.held == "planks":
			use_item(player, "boat_planks", "Planks placed over the hole. They need nailing.")
		return
	if not p.boat_hull:
		if player.held == "hammer":
			# The hammer is a tool; keep it.
			GameState.set_progress("boat_hull", true)
			Sfx.play_3d("fix", global_position, 3.0)
			NoiseBus.emit_noise(global_position, 1.4, "player")
			GameState.mark_activity(global_position)
			GameState.say("BANG BANG BANG. The hull is sealed... and he heard that.")
		return
	if not p.boat_fuel:
		if player.held == "fuel":
			use_item(player, "boat_fuel", "The tank is full.")
		return
	GameState.say("Come on... come on...")
	start_sequence("Engine starting", GameState.by_difficulty(6.0, 8.0, 10.0), 1.0, 2.2, 5.0, "engine")


func _leave_message() -> String:
	return "You let go of the cord. The engine died."


func _on_complete() -> void:
	GameState.escaped.emit("boat")
