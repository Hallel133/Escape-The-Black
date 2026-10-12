extends Node
## Global game state: current day, difficulty, escape progress and input setup.

signal progress_changed
signal message(text: String)
signal escaped(ending: String)
signal debug_unlocked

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
## Cleared by tests and the debug panel to skip the opening cutscene.
var skip_intro := false
## The fate tree gives one leaf per game.
var leaf_taken := false
## Day on which the fate tree's curse deepens the dark (0 = no curse).
var curse_day := 0

# --- debug (unlocked with the Konami code) ---------------------------------
const KONAMI := [KEY_UP, KEY_UP, KEY_DOWN, KEY_DOWN, KEY_LEFT, KEY_RIGHT, KEY_LEFT, KEY_RIGHT, KEY_B, KEY_A]
var debug_enabled := false
var debug_panel_open := false
var debug := {
	"god": false,
	"freeze": false,
	"noclip": false,
	"fast": false,
	"fullbright": false,
	"show_items": false,
}
var _konami_i := 0
var _touch_start := {}


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	touch_mode = DisplayServer.is_touchscreen_available() or OS.has_feature("mobile")
	_setup_input()
	new_game()


func new_game() -> void:
	day = 1
	run_seed = randi()
	last_activity_pos = Vector3.ZERO
	leaf_taken = false
	curse_day = 0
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
	var d := clampf(float(day - 1) / float(MAX_DAYS - 1), 0.0, 1.0)
	if curse_day == day:
		d = minf(1.0, d + 0.4)
	return d


func say(text: String) -> void:
	message.emit(text)


func mark_activity(pos: Vector3) -> void:
	last_activity_pos = pos


# --- Konami code: up up down down left right left right B A -------------------
# On touch screens: swipe up, up, down, down, left, right, left, right, then tap twice.

func _input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		_konami_step(event.physical_keycode)
	elif event is InputEventScreenTouch:
		if event.pressed:
			_touch_start[event.index] = event.position
		elif _touch_start.has(event.index):
			var d: Vector2 = event.position - _touch_start[event.index]
			_touch_start.erase(event.index)
			_konami_step(_touch_code(d))


func _touch_code(d: Vector2) -> int:
	if d.length() < 40.0:
		# A tap stands for B or A, whichever comes next.
		var expected: int = KONAMI[_konami_i]
		return expected if expected == KEY_B or expected == KEY_A else KEY_NONE
	if absf(d.x) > absf(d.y):
		return KEY_RIGHT if d.x > 0 else KEY_LEFT
	return KEY_DOWN if d.y > 0 else KEY_UP


func _konami_step(code: int) -> void:
	if code == KONAMI[_konami_i]:
		_konami_i += 1
		if _konami_i == KONAMI.size():
			_konami_i = 0
			unlock_debug()
	else:
		_konami_i = 1 if code == KONAMI[0] else 0


func unlock_debug() -> void:
	if debug_enabled:
		return
	debug_enabled = true
	Sfx.play("fix", -4.0, 1.5)
	say("DEBUG MODE UNLOCKED - press F1 (or DBG) to open it")
	debug_unlocked.emit()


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
	_add_keys("debug_toggle", [KEY_F1, KEY_QUOTELEFT])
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
