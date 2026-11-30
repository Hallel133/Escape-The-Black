class_name Door
extends Interactable
## Hinged door. Place this node at the hinge with local +X along the wall.
## The Caveman opens unlocked doors when he walks up to them.

var locked_with := ""
var consume_key := true
var is_open := false
var width := 1.4
var _closed_yaw := 0.0
var _boards: Node3D
var _check_t := 0.0


func setup(w: float, h: float, color: Color, lock := "", consume := true) -> Door:
	width = w
	locked_with = lock
	consume_key = consume
	collision_layer = 8 | 16
	_closed_yaw = rotation.y
	LowPoly.add_box_collision(self, Vector3(w, h, 0.12), Vector3(w / 2, h / 2, 0))
	var wood := Assets.surface("planks", color.lightened(0.5), 0.85, 0.0, 0.7, false)
	# Rotated a quarter turn so the planks run vertically.
	LowPoly.mesh(self, LowPoly.box_mesh(Vector3(h, w, 0.1)), color, Vector3(w / 2, h / 2, 0), Vector3(0, 0, PI / 2), 0.0, wood)
	LowPoly.mesh(self, LowPoly.box_mesh(Vector3(0.08, 0.08, 0.16)), Color(0.3, 0.3, 0.3), Vector3(w - 0.15, h * 0.48, 0))
	if lock == "crowbar":
		_boards = Node3D.new()
		add_child(_boards)
		for i in 3:
			var b := LowPoly.mesh(_boards, LowPoly.box_mesh(Vector3(w + 0.4, 0.18, 0.06)), Color(0.45, 0.32, 0.2), Vector3(w / 2, 0.5 + i * 0.6, 0.1), Vector3.ZERO, 0.0, wood)
			b.rotation.z = 0.25 * (1 if i % 2 == 0 else -1)
	elif lock == "key":
		LowPoly.mesh(self, LowPoly.box_mesh(Vector3(0.14, 0.2, 0.2)), Color(0.6, 0.5, 0.2), Vector3(w - 0.15, h * 0.42, 0.06))
	return self


func get_prompt(player: Player) -> String:
	if locked_with != "":
		var item := GameState.item_name(locked_with)
		if player.held == locked_with:
			return ("Unlock with %s" if locked_with == "key" else "Pry boards off with %s") % item
		return ("Locked - needs %s" if locked_with == "key" else "Boarded up - needs %s") % item
	return "Close door" if is_open else "Open door"


func interact(player: Player) -> void:
	if locked_with != "":
		if player.held != locked_with:
			GameState.say("It won't budge.")
			return
		if consume_key:
			player.consume_item()
		if _boards:
			_boards.queue_free()
			_boards = null
		locked_with = ""
		Sfx.play_3d("fix", global_position)
		NoiseBus.emit_noise(global_position, 0.8, "player")
		GameState.mark_activity(global_position)
		set_open(true)
		return
	set_open(not is_open)


func set_open(open: bool, source := "player") -> void:
	if open == is_open:
		return
	is_open = open
	var tw := create_tween()
	tw.tween_property(self, "rotation:y", _closed_yaw + (1.75 if open else 0.0), 0.45)
	Sfx.play_3d("creak", global_position, -4.0, randf_range(0.85, 1.15))
	NoiseBus.emit_noise(global_position, 0.45, source)


func _physics_process(delta: float) -> void:
	_check_t -= delta
	if _check_t > 0.0 or is_open or locked_with != "":
		return
	_check_t = 0.25
	var mid := global_position + global_basis.x * (width / 2)
	for h: Node3D in get_tree().get_nodes_in_group("caveman"):
		if h.global_position.distance_to(mid) < 2.0:
			set_open(true, "caveman")


# --- co-op ----------------------------------------------------------------------

func net_state() -> Dictionary:
	return {"o": is_open, "l": locked_with}


func apply_net_state(d: Dictionary) -> void:
	if d.get("l", "") == "" and locked_with != "":
		locked_with = ""
		if _boards:
			_boards.queue_free()
			_boards = null
	set_open(d.get("o", false), "net")
