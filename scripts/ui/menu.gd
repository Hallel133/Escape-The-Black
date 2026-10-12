extends Control
## Main menu: play, difficulty, how to play, quit.

const HOW_TO_PLAY := """Your broken boat washes up on an island where time stopped long ago.
A caveman lives here. He eats anything that moves, breathes or lives - and he hears everything.

Escape before day 5 ends. Choose one of three ways out:
  BOAT - patch the hull (planks + hammer), add fuel, start the engine.
  RADIO - battery + copper wire, put the signal booster on the tower, call for help and survive until rescue arrives.
  RITUAL - put 3 strange crystals in the monolith and stay in the stone circle.

You can hold one item at a time. Dropping things, running, doors, cans and twigs all make noise.
Hide in beds, lockers, barrels and bushes - if he didn't see you get in, he won't find you.
A flare gun stuns him for a while. Each time he catches you, you lose a day.
Somewhere in the jungle stands a glowing tree. You may pluck ONE leaf - and live with what it decides.

PC: WASD move, mouse look, E / click use, G drop, F flashlight, Ctrl crouch, Shift run, Esc pause.
Phone: left side moves, right side looks, buttons on the right."""

var _difficulty_btn: Button
var _help: Label
var _title: Label
var _t := 0.0


func _ready() -> void:
	get_tree().paused = false
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	set_anchors_preset(Control.PRESET_FULL_RECT)

	var bg := ColorRect.new()
	bg.color = Color(0.02, 0.02, 0.03)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(bg)

	var box := VBoxContainer.new()
	box.set_anchors_preset(Control.PRESET_CENTER)
	box.grow_horizontal = Control.GROW_DIRECTION_BOTH
	box.grow_vertical = Control.GROW_DIRECTION_BOTH
	box.alignment = BoxContainer.ALIGNMENT_CENTER
	box.add_theme_constant_override("separation", 14)
	add_child(box)

	_title = Label.new()
	_title.text = "ESCAPE THE BLACK"
	_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_title.add_theme_font_size_override("font_size", 64)
	_title.add_theme_color_override("font_color", Color(0.75, 0.08, 0.06))
	box.add_child(_title)

	var sub := Label.new()
	sub.text = "alpha build - a low-poly island horror"
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	sub.add_theme_font_size_override("font_size", 18)
	sub.modulate = Color(0.7, 0.7, 0.7)
	box.add_child(sub)

	var spacer := Control.new()
	spacer.custom_minimum_size = Vector2(0, 20)
	box.add_child(spacer)

	_add_button(box, "Play", _on_play)
	_difficulty_btn = _add_button(box, "", _on_difficulty)
	_add_button(box, "How to Play", func(): _help.visible = not _help.visible)
	if not (OS.has_feature("web") or OS.has_feature("mobile")):
		_add_button(box, "Quit", func(): get_tree().quit())
	_update_difficulty()

	_help = Label.new()
	_help.text = HOW_TO_PLAY
	_help.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_help.custom_minimum_size = Vector2(760, 0)
	_help.add_theme_font_size_override("font_size", 15)
	_help.visible = false
	box.add_child(_help)


func _add_button(parent: Control, text: String, cb: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(300, 56)
	b.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	b.add_theme_font_size_override("font_size", 24)
	b.pressed.connect(cb)
	parent.add_child(b)
	return b


func _update_difficulty() -> void:
	_difficulty_btn.text = "Difficulty: %s" % GameState.DIFFICULTY_NAMES[GameState.difficulty]


func _on_difficulty() -> void:
	GameState.difficulty = (GameState.difficulty + 1) % 3
	_update_difficulty()


func _on_play() -> void:
	GameState.new_game()
	get_tree().change_scene_to_file("res://scenes/main.tscn")


func _process(delta: float) -> void:
	# Flickering title.
	_t += delta
	var flicker := 0.85 + 0.15 * sin(_t * 3.0)
	if randf() < 0.01:
		flicker = 0.3
	_title.modulate.a = flicker
