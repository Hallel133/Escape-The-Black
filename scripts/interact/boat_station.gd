class_name BoatStation
extends EscapeStation
## Escape #1: the wreck you washed up in. Patch the hole in the hull
## (planks, nails, hammer), fit a spark plug, fuel the old outboard, and
## pull the cord (loud; stay close while it catches).

var model: Node3D
var _patch: Node3D
var _nails: Node3D
var _rest := Vector3.ZERO
## At sea (the ending): the boat is moved by the ending, not held in place.
var sailing := false
## Where you sit: the stern thwart, by the motor (boat space, bow = +Z).
const SEAT := Vector3(0.0, 0.62, -0.75)


func setup() -> BoatStation:
	route = "boat"
	texts = {
		"boat_planks": ["Patch the hole with Planks", "Hull is holed - needs Wooden Planks", "Planks placed over the hole. They need nails."],
		"boat_nails": ["Set out the Nails", "No nails to fix the planks - needs a Box of Nails", "Nails ready. Now a hammer."],
		"boat_hull": ["Nail the planks with the Hammer", "Planks are loose - needs a Hammer", "BANG BANG BANG. The hull is sealed... and he heard that."],
		"boat_plug": ["Fit the Spark Plug", "The motor has no spark plug", "The spark plug threads in. It might start now."],
		"boat_fuel": ["Fill the motor with Fuel", "The motor is dry - needs a Fuel Can", "The tank is full. She could float again."],
	}
	model = _part("boat_wreck")
	_patch = _part("wreck_patch")
	_nails = _part("wreck_nails")
	LowPoly.add_box_collision(self, Vector3(2.2, 1.4, 5.4), Vector3(0, 0.6, 0))
	_refresh()
	return self


func _part(name: String) -> Node3D:
	var n := Assets.instance(name)
	if n == null:
		n = Node3D.new()
	add_child(n)
	return n


func _process(_delta: float) -> void:
	if sailing:
		return
	# The engine shakes the whole boat while it tries to start.
	if seq_active:
		var t := Time.get_ticks_msec() / 1000.0
		position = _rest + Vector3(sin(t * 60.0) * 0.015, absf(sin(t * 47.0)) * 0.01, 0)
	elif _rest != Vector3.ZERO and position != _rest:
		position = _rest


func start_sequence(label: String, duration: float, noise_every: float, loudness: float, radius: float, loop_sound: String) -> void:
	_rest = position
	super.start_sequence(label, duration, noise_every, loudness, radius, loop_sound)


## Where the hull is holed and where the motor hangs (boat space, bow = +Z).
const HOLE := Vector3(-0.65, 0.8, 0.2)
const MOTOR := Vector3(0.0, 1.0, -2.75)


## Rolls the beached hull upright as she floats (the model lies tilted on
## the sand). Returns the tween.
func float_upright(seconds: float) -> Tween:
	var tw := create_tween().set_parallel(true)
	for part in [model, _patch, _nails]:
		tw.tween_property(part, "rotation:z", 0.3, seconds).set_trans(Tween.TRANS_SINE)
	return tw


## Hides the patch layers (used by the intro, before anything is fixed).
func show_layers(on: bool) -> void:
	_patch.visible = on and GameState.progress.boat_planks
	_nails.visible = on
	for g in _nail_groups():
		g.visible = on and GameState.progress.boat_hull


## The nails in three groups: each hammer blow drives one group in.
func _nail_groups() -> Array[Node3D]:
	var out: Array[Node3D] = []
	for c in _nails.find_children("wreck_nails_*", "MeshInstance3D", true, false):
		out.append(c)
	return out


func action_point(st: Dictionary) -> Vector3:
	if st.flag in ["boat_plug", "boat_fuel"]:
		return global_transform * MOTOR
	return global_transform * HOLE


func on_action_hit(st: Dictionary, i: int) -> void:
	if st.flag == "boat_hull":
		var groups := _nail_groups()
		if i < groups.size():
			groups[i].visible = true


func _refresh() -> void:
	show_layers(true)


func get_prompt(player: Player) -> String:
	if seq_active:
		return "Starting engine... stay close"
	var p := step_prompt(player)
	return p if p != "" else "Pull the starter cord (LOUD)"


func interact(player: Player) -> void:
	if seq_active:
		return
	if not GameState.route_ready(route):
		try_step(player)
		return
	if player.acting:
		return
	# Grab the starter cord and pull; the engine then needs time to catch.
	if not await player.actions.run("pull", global_transform * MOTOR):
		return
	GameState.say("Come on... come on...")
	start_sequence("Engine starting", GameState.by_difficulty(8.0, 10.0, 12.0), 1.0, 2.2, 5.0, "engine")


func _leave_message() -> String:
	return "You let go of the cord. The engine died."


func _on_complete() -> void:
	position = _rest
	GameState.escaped.emit("boat")
