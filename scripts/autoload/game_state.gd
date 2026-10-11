extends Node
## Global game state: current day, difficulty, escape progress and input setup.

signal progress_changed
signal message(text: String)
signal escaped(ending: String)

const MAX_DAYS := 5

# Physics layers (bit values).
const L_WORLD := 1
const L_PLAYER := 2
const L_HERMIT := 4
const L_INTERACT := 8
const L_DOOR := 16

enum Difficulty { EASY, NORMAL, HARD }
const DIFFICULTY_NAMES := ["Easy", "Normal", "Hard"]

const ITEMS := {
	"planks": "Wooden Planks",
	"hammer": "Hammer",
	"fuel": "Fuel Can",
	"battery": "Car Battery",
	"wire": "Copper Wire",
	"booster": "Signal Booster",
	"crystal": "Strange Crystal",
	"key": "Rusty Key",
	"crowbar": "Crowbar",
	"flaregun": "Flare Gun",
}

var difficulty: int = Difficulty.NORMAL
var day := 1
var run_seed := 0
var progress := {}
## Where the player last did something meaningful. The Caveman sets traps near it.
var last_activity_pos := Vector3.ZERO
var touch_mode := false


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	touch_mode = DisplayServer.is_touchscreen_available() or OS.has_feature("mobile")
	_setup_input()
	new_game()


func new_game() -> void:
	day = 1
	run_seed = randi()
	last_activity_pos = Vector3.ZERO
	progress = {
		"boat_planks": false,
		"boat_hull": false,
		"boat_fuel": false,
		"radio_battery": false,
		"radio_wire": false,
		"radio_booster": false,
		"crystals": 0,
	}
	progress_changed.emit()


func set_progress(key: String, value) -> void:
	progress[key] = value
	progress_changed.emit()


func item_name(id: String) -> String:
	return ITEMS.get(id, id.capitalize())


func by_difficulty(easy: float, normal: float, hard: float) -> float:
	match difficulty:
		Difficulty.EASY:
			return easy
		Difficulty.HARD:
			return hard
	return normal


## 0.0 on the first day, 1.0 on the last. The island gets darker every day.
func darkness() -> float:
	return clampf(float(day - 1) / float(MAX_DAYS - 1), 0.0, 1.0)


func say(text: String) -> void:
	message.emit(text)


func mark_activity(pos: Vector3) -> void:
	last_activity_pos = pos


func _setup_input() -> void:
	_add_keys("move_forward", [KEY_W, KEY_UP])
	_add_keys("move_back", [KEY_S, KEY_DOWN])
	_add_keys("move_left", [KEY_A, KEY_LEFT])
	_add_keys("move_right", [KEY_D, KEY_RIGHT])
	_add_keys("interact", [KEY_E])
	_add_keys("drop", [KEY_G, KEY_Q])
	_add_keys("flashlight", [KEY_F])
	_add_keys("crouch", [KEY_CTRL, KEY_C])
	_add_keys("sprint", [KEY_SHIFT])
	_add_keys("pause", [KEY_ESCAPE, KEY_P])
	# Click to interact on desktop. On touch screens taps are emulated as
	# clicks, so there the on-screen USE button is used instead.
	if not touch_mode:
		var click := InputEventMouseButton.new()
		click.button_index = MOUSE_BUTTON_LEFT
		InputMap.action_add_event("interact", click)


func _add_keys(action: String, keys: Array) -> void:
	if not InputMap.has_action(action):
		InputMap.add_action(action)
	for k in keys:
		var ev := InputEventKey.new()
		ev.physical_keycode = k
		InputMap.action_add_event(action, ev)
