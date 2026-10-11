class_name MonolithStation
extends EscapeStation
## Escape #3: place three crystals in the monolith and survive the ritual
## inside the stone circle. The ritual is very loud.

var _slots: Array[Node3D] = []
var _light: OmniLight3D
var _beam: MeshInstance3D


func setup() -> MonolithStation:
	var model := Assets.instance("monolith")
	if model:
		add_child(model)
	else:
		LowPoly.mesh(self, LowPoly.box_mesh(Vector3(1.3, 4.2, 0.7)), Color(0.08, 0.08, 0.1), Vector3(0, 2.1, 0))
	for i in 3:
		var slot := LowPoly.item_model("crystal")
		slot.position = Vector3(-0.38 + i * 0.38, 1.82, 0.36)
		slot.scale = Vector3.ONE * 0.8
		slot.visible = false
		add_child(slot)
		_slots.append(slot)
	_light = OmniLight3D.new()
	_light.light_color = Color(0.6, 0.3, 1.0)
	_light.omni_range = 10.0
	_light.light_energy = 0.0
	_light.position = Vector3(0, 3.0, 1.0)
	add_child(_light)
	_beam = LowPoly.mesh(self, LowPoly.cylinder(1.6, 1.6, 120.0, 8), Color(0.6, 0.4, 1.0), Vector3(0, 60.0, 0), Vector3.ZERO, 3.0)
	_beam.visible = false
	LowPoly.add_box_collision(self, Vector3(1.6, 4.4, 1.0), Vector3(0, 2.1, 0))
	_refresh()
	return self


func _refresh() -> void:
	var n: int = GameState.progress.crystals
	for i in _slots.size():
		_slots[i].visible = i < n
	_light.light_energy = 0.4 * n


func get_prompt(player: Player) -> String:
	var n: int = GameState.progress.crystals
	if seq_active:
		return "The ritual... stay inside the circle!"
	if n < 3:
		return ("Place Crystal (%d/3)" % (n + 1)) if player.held == "crystal" else "Three hollows in the stone (%d/3 crystals)" % n
	return "Begin the ritual (VERY LOUD)"


func interact(player: Player) -> void:
	var n: int = GameState.progress.crystals
	if seq_active:
		return
	if n < 3:
		if player.held == "crystal":
			player.consume_item()
			GameState.set_progress("crystals", n + 1)
			Sfx.play_3d("fix", global_position)
			GameState.mark_activity(global_position)
			GameState.say("The crystal slides in and starts to glow. (%d/3)" % (n + 1))
			_refresh()
		return
	GameState.say("The stones begin to sing. Something is listening...")
	start_sequence("Ritual", GameState.by_difficulty(22.0, 30.0, 38.0), 2.5, 4.0, 9.0, "ritual")


func _on_tick(t: float) -> void:
	_light.light_energy = 1.2 + t * 6.0
	_beam.visible = t > 0.75
	if _beam.visible:
		_beam.scale = Vector3(t, 1, t)


func _on_cancel() -> void:
	_beam.visible = false
	_refresh()


func _leave_message() -> String:
	return "You broke the circle. The stones fall silent."


func _on_complete() -> void:
	GameState.escaped.emit("aliens")
