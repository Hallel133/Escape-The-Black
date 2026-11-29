extends Control
## Main menu: play, difficulty, how to play, quit.

const HOW_TO_PLAY := """Your broken boat washes up on an island where time stopped long ago.
A caveman lives here. He eats anything that moves, breathes or lives - and he hears everything.

Escape before day 5 ends. Five ways out, each a chain of items (the journal shows what's next):
  BOAT - the wreck you came in: planks, nails, hammer, spark plug, fuel. Then start the engine.
  RADIO - battery, wire and fuse; a booster on the tower. Call for help and survive until rescue comes.
  RITUAL - 3 crystals and a bone idol in the monolith. Stay in the stone circle.
  RAFT - cut 4 loads of bamboo with a machete, add rope and a tarp, push off.
  LIGHTHOUSE - lens, lamp oil, a lighter. Keep the flame alive until a ship comes.

You can hold one item at a time. Dropping things, running, doors, cans and twigs all make noise.
Watch your hearts and your hunger: eat bananas, coconuts, berries... or the meat by his fire.
A hard landing knocks you down and costs a quarter heart.
Hide in beds, lockers, barrels and bushes - if he didn't see you get in, he won't find you.
A flare gun stuns him for a while. Each time he catches you, or you collapse, you lose a day.
NIGHTMARE: total darkness. Your flashlight is the only light and its batteries run out - find more (E to change them).
Somewhere in the jungle stands a glowing tree. You may pluck ONE leaf - and live with what it decides.
The crowbar opens more than doors. Something runs under the island... and somewhere beyond it, another island.

PC: WASD move, mouse look, Space jump, E / click use, G drop, Tab swap, F flashlight, Ctrl crouch, Shift run, Esc pause.
Phone: left side moves, right side looks, buttons on the right."""

var _difficulty_btn: Button
var _help: Label
## Full-screen page with the help text (scrolls on small screens).
var _help_panel: Control
var _title: Control
var _t := 0.0


func _ready() -> void:
	get_tree().paused = false
	Sfx.stop_music()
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

	# The title lettering from the key art (falls back to text without it).
	var logo := Assets.logo()
	if logo:
		var tr := TextureRect.new()
		tr.texture = logo
		tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		tr.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		tr.custom_minimum_size = Vector2(760, 760.0 * logo.get_height() / logo.get_width())
		tr.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		box.add_child(tr)
		_title = tr
	else:
		var label := Label.new()
		label.text = "ESCAPE THE BLACK"
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		label.add_theme_font_size_override("font_size", 64)
		label.add_theme_color_override("font_color", Color(0.75, 0.08, 0.06))
		box.add_child(label)
		_title = label

	var sub := Label.new()
	sub.text = "v1.0 - a low-poly island horror"
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	sub.add_theme_font_size_override("font_size", 18)
	sub.modulate = Color(0.7, 0.7, 0.7)
	box.add_child(sub)

	var spacer := Control.new()
	spacer.custom_minimum_size = Vector2(0, 20)
	box.add_child(spacer)

	_add_button(box, "Play", _on_play)
	_difficulty_btn = _add_button(box, "", _on_difficulty)
	_add_button(box, "How to Play", func(): _help_panel.visible = true)
	if not (OS.has_feature("web") or OS.has_feature("mobile")):
		_add_button(box, "Quit", func(): get_tree().quit())
	_update_difficulty()

	# How to Play opens over the whole menu, with a Back button, so the
	# text never pushes the title or the buttons off the screen.
	_help_panel = ColorRect.new()
	(_help_panel as ColorRect).color = Color(0.02, 0.02, 0.03, 0.98)
	_help_panel.set_anchors_preset(Control.PRESET_FULL_RECT)
	_help_panel.visible = false
	add_child(_help_panel)
	var margin := MarginContainer.new()
	margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	for side: String in ["left", "right"]:
		margin.add_theme_constant_override("margin_" + side, 32)
	for side: String in ["top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 24)
	_help_panel.add_child(margin)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 14)
	margin.add_child(col)
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	col.add_child(scroll)
	var center := CenterContainer.new()
	center.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(center)
	_help = Label.new()
	_help.text = HOW_TO_PLAY
	_help.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_help.custom_minimum_size = Vector2(minf(860.0, get_viewport_rect().size.x - 80.0), 0)
	_help.add_theme_font_size_override("font_size", 17)
	center.add_child(_help)
	_add_button(col, "Back", func(): _help_panel.visible = false)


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
	var red := GameState.nightmare()
	_difficulty_btn.add_theme_color_override("font_color", Color(0.95, 0.12, 0.1) if red else Color(0.9, 0.9, 0.9))
	_difficulty_btn.add_theme_color_override("font_hover_color", Color(1.0, 0.25, 0.2) if red else Color(1, 1, 1))
	_difficulty_btn.tooltip_text = "Pitch black. Your flashlight is the only light, and it eats batteries.\nHe is faster, and a flare barely slows him." if red else ""


func _on_difficulty() -> void:
	GameState.difficulty = (GameState.difficulty + 1) % GameState.DIFFICULTY_NAMES.size()
	_update_difficulty()


func _on_play() -> void:
	GameState.new_game()
	get_tree().change_scene_to_file("res://scenes/loading.tscn")


func _process(delta: float) -> void:
	# Flickering title.
	_t += delta
	var flicker := 0.85 + 0.15 * sin(_t * 3.0)
	if randf() < 0.01:
		flicker = 0.3
	_title.modulate.a = flicker
