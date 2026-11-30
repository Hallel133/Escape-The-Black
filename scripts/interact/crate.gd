class_name Crate
extends Interactable
## Nailed-shut crate. Needs the crowbar. May hold an item.

var contents := ""
var opened := false
var _lid: Node3D


func setup(item := "") -> Crate:
	contents = item
	# Layer 1 too, so the navmesh routes around it.
	collision_layer = 1 | 8
	LowPoly.add_box_collision(self, Vector3(1.0, 0.9, 0.8), Vector3(0, 0.45, 0))
	var model := Assets.instance("crate")
	if model:
		add_child(model)
		_lid = model.find_child("crate_lid", true, false)
		if _lid:
			return self
	LowPoly.mesh(self, LowPoly.box_mesh(Vector3(1.0, 0.8, 0.8)), Color(0.42, 0.3, 0.18), Vector3(0, 0.4, 0))
	_lid = Node3D.new()
	add_child(_lid)
	LowPoly.mesh(_lid, LowPoly.box_mesh(Vector3(1.04, 0.08, 0.84)), Color(0.36, 0.25, 0.15), Vector3(0, 0.84, 0))
	for x: float in [-0.35, 0.35]:
		LowPoly.mesh(_lid, LowPoly.box_mesh(Vector3(0.1, 0.1, 0.9)), Color(0.3, 0.2, 0.12), Vector3(x, 0.89, 0))
	return self


func get_prompt(player: Player) -> String:
	if opened:
		return ""
	return "Pry open crate" if player.held == "crowbar" else "Nailed shut - needs Crowbar"


func interact(player: Player) -> void:
	if opened:
		return
	if player.held != "crowbar":
		GameState.say("The lid is nailed shut.")
		return
	opened = true
	_lid.queue_free()
	collision_layer = 1
	Sfx.play_3d("fix", global_position)
	NoiseBus.emit_noise(global_position, 0.9, "player")
	GameState.mark_activity(global_position)
	if contents == "":
		GameState.say("Empty.")
		return
	var island := get_tree().get_first_node_in_group("island") as Island
	island.spawn_pickup(contents, global_position + Vector3(0, 0.3, 0))
	contents = ""


# --- co-op ----------------------------------------------------------------------

func net_state() -> Dictionary:
	return {"o": opened}


func apply_net_state(d: Dictionary) -> void:
	if d.get("o", false) and not opened:
		opened = true
		contents = ""  # what was inside came out on the partner's side
		if is_instance_valid(_lid):
			_lid.queue_free()
		_lid = null
		collision_layer = 1
		Sfx.play_3d("fix", global_position)
