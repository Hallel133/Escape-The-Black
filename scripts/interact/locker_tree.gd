class_name LockerTree
extends Interactable
## A steel box nailed to the dead tree's trunk, padlocked. The Sewer Key
## opens it; inside is the survivors' old laptop (see Terminal).

var opened := false
var terminal: Terminal
var _door: Node3D


func setup() -> LockerTree:
	var metal := Assets.surface("rust_metal", Color(0.55, 0.6, 0.55), 0.55, 0.5)
	# The box (back and sides) and its door, hinged on the left.
	LowPoly.mesh(self, LowPoly.box_mesh(Vector3(0.7, 0.55, 0.06)), Color.WHITE, Vector3(0, 0, -0.2), Vector3.ZERO, 0.0, metal)
	for sx: float in [-1.0, 1.0]:
		LowPoly.mesh(self, LowPoly.box_mesh(Vector3(0.04, 0.55, 0.4)), Color.WHITE, Vector3(sx * 0.33, 0, 0), Vector3.ZERO, 0.0, metal)
	for sy: float in [-1.0, 1.0]:
		LowPoly.mesh(self, LowPoly.box_mesh(Vector3(0.7, 0.04, 0.4)), Color.WHITE, Vector3(0, sy * 0.26, 0), Vector3.ZERO, 0.0, metal)
	_door = Node3D.new()
	_door.position = Vector3(-0.35, 0, 0.21)
	add_child(_door)
	LowPoly.mesh(_door, LowPoly.box_mesh(Vector3(0.7, 0.55, 0.03)), Color.WHITE, Vector3(0.35, 0, 0), Vector3.ZERO, 0.0, metal)
	LowPoly.mesh(_door, LowPoly.box_mesh(Vector3(0.08, 0.1, 0.05)), Color(0.5, 0.45, 0.3), Vector3(0.62, 0, 0.03), Vector3.ZERO, 0.4)
	# Big rusty nails holding it to the trunk.
	for k in 4:
		LowPoly.mesh(self, LowPoly.cylinder(0.015, 0.015, 0.06, 5), Color(0.3, 0.25, 0.2), Vector3(-0.28 + (k % 2) * 0.56, -0.2 + (k / 2) * 0.4, -0.2), Vector3(PI / 2, 0, 0))
	terminal = Terminal.new()
	add_child(terminal)
	terminal.position = Vector3(0, -0.24, 0.0)
	terminal.setup()
	LowPoly.add_box_collision(self, Vector3(0.8, 0.65, 0.5), Vector3(0, 0, 0))
	return self


func get_prompt(player: Player) -> String:
	if opened:
		return ""
	if player.held == "sewer_key":
		return "Unlock the box with the Sewer Key"
	return "A steel box nailed to the tree. Padlocked. (the key must be somewhere)"


func interact(player: Player) -> void:
	if opened or player.held != "sewer_key" or player.acting:
		return
	if not await player.actions.run("insert", global_position):
		return
	open_up()
	player.set_held("")


func open_up() -> void:
	opened = true
	Sfx.play_3d("creak", global_position, 2.0, 1.3)
	Sfx.play_3d("click", global_position, 0.0, 0.8)
	var tw := create_tween()
	tw.tween_property(_door, "rotation:y", -1.9, 0.8).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	terminal.wake()
	# The box no longer blocks aiming at the laptop.
	collision_layer = 0
	GameState.say("The padlock gives. Inside: an old laptop, still blinking.")


# --- co-op ----------------------------------------------------------------------

func net_state() -> Dictionary:
	return {"o": opened}


func apply_net_state(d: Dictionary) -> void:
	if d.get("o", false) and not opened:
		open_up()
