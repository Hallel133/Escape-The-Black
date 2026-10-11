class_name RadioStation
extends EscapeStation
## Escape #2: power and repair the radio, install a booster on the tower,
## transmit SOS, then survive until rescue arrives.

var _light: MeshInstance3D


func setup() -> RadioStation:
	LowPoly.mesh(self, LowPoly.box_mesh(Vector3(0.7, 0.4, 0.4)), Color(0.28, 0.3, 0.26), Vector3(0, 0.2, 0), Vector3.ZERO, 0.0, Assets.surface("rust_metal", Color(0.55, 0.65, 0.5), 0.6, 0.4, 2.5, false))
	LowPoly.mesh(self, LowPoly.box_mesh(Vector3(0.5, 0.18, 0.02)), Color(0.12, 0.12, 0.1), Vector3(0, 0.24, 0.21))
	for i in 3:
		LowPoly.mesh(self, LowPoly.cylinder(0.035, 0.035, 0.04, 6), Color(0.7, 0.7, 0.7), Vector3(-0.2 + i * 0.12, 0.08, 0.22), Vector3(PI / 2, 0, 0))
	_light = LowPoly.mesh(self, LowPoly.sphere(0.03, 5, 3), Color(0.2, 0.2, 0.2), Vector3(0.28, 0.33, 0.21))
	LowPoly.mesh(self, LowPoly.cylinder(0.01, 0.015, 0.7, 4), Color(0.5, 0.5, 0.5), Vector3(0.28, 0.75, -0.1))
	LowPoly.add_box_collision(self, Vector3(0.9, 0.7, 0.7), Vector3(0, 0.3, 0))
	_refresh()
	return self


func _refresh() -> void:
	var on: bool = GameState.progress.radio_battery
	_light.material_override = LowPoly.mat(Color(0.2, 1.0, 0.3) if on else Color(0.2, 0.2, 0.2), 4.0 if on else 0.0)


func get_prompt(player: Player) -> String:
	var p := GameState.progress
	if seq_active:
		return "Rescue is coming... survive!"
	if not p.radio_battery:
		return "Connect Car Battery" if player.held == "battery" else "Radio is dead - needs Car Battery"
	if not p.radio_wire:
		return "Repair wiring with Copper Wire" if player.held == "wire" else "Wiring is torn - needs Copper Wire"
	if not p.radio_booster:
		return "Only static - signal too weak. Boost the antenna tower."
	return "Transmit SOS"


func interact(player: Player) -> void:
	var p := GameState.progress
	if seq_active:
		return
	if not p.radio_battery:
		if player.held == "battery":
			use_item(player, "radio_battery", "The radio hums to life. A light blinks.")
		return
	if not p.radio_wire:
		if player.held == "wire":
			use_item(player, "radio_wire", "Wiring repaired. Only static... the signal is too weak.")
		return
	if not p.radio_booster:
		Sfx.play_3d("radio", global_position, -6.0)
		GameState.say("Static. The antenna on the tower needs a booster.")
		return
	GameState.say("\"...we hear you. Hold on. ETA one minute.\"")
	start_sequence("Rescue arriving in", GameState.by_difficulty(45.0, 60.0, 75.0), 7.0, 1.5, 0.0, "radio")


func _on_cancel() -> void:
	GameState.say("The transmission was cut. You have to call again.")


func _on_complete() -> void:
	GameState.escaped.emit("radio")
