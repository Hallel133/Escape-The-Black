class_name TouchControls
extends Control
## On-screen controls for phones and tablets (also used by mobile browsers).
## Left half: virtual joystick. Right half: drag to look. Buttons on the right.

const LOOK_SENS := 0.006

var player: Player

var _joy_touch := -1
var _joy_origin := Vector2.ZERO
var _joy_pos := Vector2.ZERO
var _look_touch := -1
var _chalk_touch := -1
var _look_last := Vector2.ZERO
var _pressed := {}  # touch index -> button index
## (Nothing in the lowest 110 of the corner: the web page's badge is there.)
var _buttons := [
	{"label": "USE", "action": "interact", "anchor": Vector2(-110, -176), "r": 62.0},
	{"label": "DROP", "action": "drop", "anchor": Vector2(-235, -157), "r": 46.0},
	{"label": "CROUCH", "action": "crouch", "anchor": Vector2(-95, -304), "r": 46.0},
	{"label": "RUN", "action": "sprint", "anchor": Vector2(-235, -262), "r": 46.0},
	{"label": "JUMP", "action": "jump", "anchor": Vector2(-205, -368), "r": 44.0},
	{"label": "LIGHT", "action": "flashlight", "anchor": Vector2(-150, 160), "r": 38.0},
	{"label": "II", "action": "pause", "anchor": Vector2(-55, 160), "r": 34.0},
	{"label": "SWAP", "action": "swap", "anchor": Vector2(-250, 160), "r": 38.0, "needs": "two_hands"},
	{"label": "MAP", "action": "map", "anchor": Vector2(-55, 245), "r": 34.0, "needs": "sewer"},
	{"label": "CHALK", "action": "chalk", "anchor": Vector2(-150, 255), "r": 38.0, "needs": "sewer"},
	{"label": "LOOK", "action": "chalk_draw", "anchor": Vector2(-250, 255), "r": 38.0, "needs": "chalk"},
]


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _button_center(b: Dictionary) -> Vector2:
	var size := get_viewport_rect().size
	var a: Vector2 = b.anchor
	# Negative y anchors are measured from the bottom, positive from the top.
	return Vector2(size.x + a.x, size.y + a.y if a.y < 0 else a.y)


## Some buttons only show up once you can use them (SWAP needs the satchel).
func _shown(b: Dictionary) -> bool:
	match b.get("needs", ""):
		"":
			return true
		"sewer":
			return player != null and player.chalk.available()
		"chalk":
			return player != null and player.chalk.in_hand()
	return bool(GameState.get(b.needs))


## The buttons on show changed (you climbed down, took the chalk out).
var _was_shown := ""


func _process(_delta: float) -> void:
	var now := ""
	for b in _buttons:
		now += "1" if _shown(b) else "0"
	if player:
		now += str(player.chalk.touch_draw)
	if now != _was_shown:
		_was_shown = now
		queue_redraw()


## With the chalk out the picture is your wall: a finger anywhere but on the
## joystick's corner draws right where it touches.
func _on_wall(pos: Vector2) -> bool:
	var corner := pos.x < 300.0 and pos.y > get_viewport_rect().size.y - 300.0
	return player != null and player.chalk.finger_draws() and not corner


func _button_at(pos: Vector2) -> int:
	for i in _buttons.size():
		if _shown(_buttons[i]) and pos.distance_to(_button_center(_buttons[i])) <= _buttons[i].r:
			return i
	return -1


func _input(event: InputEvent) -> void:
	if not visible:
		return
	if event is InputEventScreenTouch:
		_on_touch(event)
	elif event is InputEventScreenDrag:
		_on_drag(event)


func _on_touch(e: InputEventScreenTouch) -> void:
	var half := get_viewport_rect().size.x * 0.5
	if e.pressed:
		var b := _button_at(e.position)
		if b >= 0:
			_pressed[e.index] = b
			Input.action_press(_buttons[b].action)
		elif _on_wall(e.position):
			if _chalk_touch == -1:
				_chalk_touch = e.index
				player.chalk.finger = e.position
		elif e.position.x < half and _joy_touch == -1:
			_joy_touch = e.index
			_joy_origin = e.position
			_joy_pos = e.position
		elif e.position.x >= half and _look_touch == -1:
			_look_touch = e.index
			_look_last = e.position
	else:
		if _pressed.has(e.index):
			Input.action_release(_buttons[_pressed[e.index]].action)
			_pressed.erase(e.index)
		if e.index == _joy_touch:
			_joy_touch = -1
			_set_move(Vector2.ZERO)
		if e.index == _look_touch:
			_look_touch = -1
		if e.index == _chalk_touch:
			_chalk_touch = -1
			player.chalk.finger = Vector2.INF
	queue_redraw()


func _on_drag(e: InputEventScreenDrag) -> void:
	if e.index == _joy_touch:
		_joy_pos = e.position
		var v := (_joy_pos - _joy_origin) / 80.0
		_set_move(v.limit_length(1.0))
		queue_redraw()
	elif e.index == _chalk_touch:
		player.chalk.finger = e.position
	elif e.index == _look_touch:
		var d := e.position - _look_last
		_look_last = e.position
		if player and not get_tree().paused:
			player.add_look(d * LOOK_SENS)


func _set_move(v: Vector2) -> void:
	if player:
		player.touch_move = v


func release_all() -> void:
	for idx in _pressed:
		Input.action_release(_buttons[_pressed[idx]].action)
	_pressed.clear()
	_joy_touch = -1
	_look_touch = -1
	_chalk_touch = -1
	if player:
		player.chalk.finger = Vector2.INF
	_set_move(Vector2.ZERO)
	queue_redraw()


func _draw() -> void:
	var font := ThemeDB.fallback_font
	if _joy_touch != -1:
		draw_circle(_joy_origin, 80.0, Color(1, 1, 1, 0.08))
		draw_arc(_joy_origin, 80.0, 0, TAU, 40, Color(1, 1, 1, 0.3), 2.0)
		draw_circle(_joy_origin + (_joy_pos - _joy_origin).limit_length(80.0), 32.0, Color(1, 1, 1, 0.3))
	else:
		var hint := Vector2(150, get_viewport_rect().size.y - 150)
		draw_arc(hint, 80.0, 0, TAU, 40, Color(1, 1, 1, 0.12), 2.0)
	for i in _buttons.size():
		var b: Dictionary = _buttons[i]
		if not _shown(b):
			continue
		var c := _button_center(b)
		var held := _pressed.values().has(i)
		draw_circle(c, b.r, Color(1, 1, 1, 0.22 if held else 0.1))
		draw_arc(c, b.r, 0, TAU, 32, Color(1, 1, 1, 0.35), 2.0)
		var fs := 18 if b.r > 40.0 else 14
		var label: String = b.label
		if b.action == "chalk_draw":
			label = "LOOK" if player.chalk.touch_draw else "DRAW"
		var w := font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		draw_string(font, c + Vector2(-w / 2.0, fs * 0.35), label, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(1, 1, 1, 0.8))
