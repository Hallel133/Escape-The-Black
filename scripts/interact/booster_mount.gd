class_name BoosterMount
extends Interactable
## Mount at the top of the antenna tower.

var _model: Node3D


func setup() -> BoosterMount:
	LowPoly.mesh(self, LowPoly.box_mesh(Vector3(0.5, 0.5, 0.3)), Color(0.3, 0.3, 0.32), Vector3(0, 0.25, 0))
	LowPoly.add_box_collision(self, Vector3(0.8, 0.9, 0.6), Vector3(0, 0.4, 0))
	_model = LowPoly.item_model("booster")
	_model.position = Vector3(0, 0.5, 0)
	_model.visible = GameState.progress.radio_booster
	add_child(_model)
	return self


func get_prompt(player: Player) -> String:
	if GameState.progress.radio_booster:
		return ""
	return "Install Signal Booster" if player.held == "booster" else "Empty mount - needs a Signal Booster"


func interact(player: Player) -> void:
	if GameState.progress.radio_booster or player.held != "booster":
		return
	player.consume_item()
	GameState.set_progress("radio_booster", true)
	_model.visible = true
	Sfx.play_3d("fix", global_position)
	GameState.mark_activity(global_position)
	GameState.say("Booster installed. The radio should reach someone now.")
