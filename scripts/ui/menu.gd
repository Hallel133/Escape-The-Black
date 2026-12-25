extends Control
## Main menu: play, difficulty, how to play, quit, and your camper with the
## dressing room at the side.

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
Falls hurt by their height: a scratch from 3 m, hearts from a roof, and from the top of the tower they kill.
Hide in beds, lockers, barrels and bushes - if he didn't see you get in, he won't find you.
A flare gun stuns him for a while. Each time he catches you, or you collapse, you lose a day.
NIGHTMARE: total darkness. Your flashlight is the only light and its batteries run out - find more (E to change them).
Somewhere in the jungle stands a glowing tree. You may pluck ONE leaf - and live with what it decides.
The crowbar opens more than doors. Something runs under the island... and somewhere beyond it, another island.
EASY and NORMAL: down there a map fills in as you walk, and you have chalk - draw on the walls and floor, it shows on the map too.

CO-OP, two to four players: one hosts (Co-op on the menu), the others join with the code. The room closes at Start.
All on PCs, or all in browsers (the web version) - not a mix.
If he catches one of you, the others have 30 seconds to help them up. All down, or too late: everyone loses the day.
EASY and NORMAL: a mark leads you to whoever is down, until you are 10 m away. From there you search.
The more of you, the quicker he is and the better he hears - and the more traps, but also food, on the island.
Dressing room (on the menu): make your own camper, a man or a woman - the others see it.

PC: WASD move, mouse look, Space jump, E / click use, G drop, Tab swap, F flashlight, Ctrl crouch, Shift run, Esc pause.
In the sewer: 1 takes the chalk out (hold the left mouse button to draw), M opens the map.
Phone: left side moves, right side looks, buttons on the right."""

var _difficulty_btn: Button
var _help: Label
## Full-screen page with the help text (scrolls on small screens).
var _help_panel: Control
var _title: Control
var _t := 0.0
## The co-op lobby (host a room, or join one with a code).
var _lobby: Control
var _lobby_status: Label
var _lobby_codes: Label
## Shown when the last co-op run was cut off: go back to that island.
var _same_island: CheckButton
var _code_edit: LineEdit
var _start_btn: Button
var _host_btn: Button
var _join_btn: Button
## Your camper: on the menu, and with the others in the lobby.
var _camper: CamperView
var _dressing: DressingRoom
var _lobby_me: CamperView
## The others: peer id -> the box with their camper and name.
var _lobby_others := {}
var _lobby_sides: Array[HBoxContainer] = []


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
	sub.text = "an island horror"
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	sub.add_theme_font_size_override("font_size", 18)
	sub.modulate = Color(0.7, 0.7, 0.7)
	box.add_child(sub)

	var spacer := Control.new()
	spacer.custom_minimum_size = Vector2(0, 20)
	box.add_child(spacer)

	_add_button(box, "Play", _on_play)
	if Net.supported():
		_add_button(box, "Co-op (2-4 players)", func(): _lobby.visible = true)
	_difficulty_btn = _add_button(box, "", _on_difficulty)
	_add_button(box, "How to Play", func(): _help_panel.visible = true)
	if not (OS.has_feature("web") or OS.has_feature("mobile")):
		_add_button(box, "Quit", func(): get_tree().quit())
	_build_camper()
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
	if not Net.supported():
		# No co-op here: leave out what it says about it.
		var co := HOW_TO_PLAY.find("CO-OP:")
		_help.text = HOW_TO_PLAY.erase(co, HOW_TO_PLAY.find("PC: WASD") - co)
	_help.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_help.custom_minimum_size = Vector2(minf(860.0, get_viewport_rect().size.x - 80.0), 0)
	_help.add_theme_font_size_override("font_size", 17)
	center.add_child(_help)
	_add_button(col, "Back", func(): _help_panel.visible = false)
	_build_lobby()
	_dressing = DressingRoom.new()
	add_child(_dressing)
	_dressing.closed.connect(func():
		_camper.dress(Look.mine())
		_lobby_me.dress(Look.mine()))
	if Net.active:
		Net.leave()
	Net.run_page_hook()
	Portal.loaded()
	Portal.invited.connect(_on_invited)
	if Portal.invite != "":
		_on_invited(Portal.invite)
	elif Portal.instant_room:
		Portal.instant_room = false
		_lobby.visible = true
		_on_host()


## CrazyGames: a friend's invitation opens the lobby and joins their room.
func _on_invited(code: String) -> void:
	Portal.invite = ""
	if not Net.supported():
		return
	Net.leave()
	_lobby.visible = true
	_code_edit.text = code
	_join_btn.disabled = false
	_on_join()


## Your camper at the right, the dressing room under them.
func _build_camper() -> void:
	if not Net.supported():
		return
	var side := VBoxContainer.new()
	side.anchor_left = 1.0
	side.anchor_right = 1.0
	side.anchor_bottom = 1.0
	side.offset_left = -390
	side.offset_right = -50
	side.offset_top = 215
	PageBadge.avoid(side, 28)
	side.add_theme_constant_override("separation", 6)
	add_child(side)
	_camper = CamperView.new(Look.mine())
	_camper.size_flags_vertical = Control.SIZE_EXPAND_FILL
	side.add_child(_camper)
	var b := _add_button(side, "Dressing room", func(): _dressing.open())
	b.custom_minimum_size = Vector2(240, 52)


## Co-op: one player hosts (their computer is the server; the code to join
## appears here and in the pause menu), the others type the code in.
func _build_lobby() -> void:
	_lobby = ColorRect.new()
	(_lobby as ColorRect).color = Color(0.02, 0.02, 0.03, 1.0)
	_lobby.set_anchors_preset(Control.PRESET_FULL_RECT)
	_lobby.visible = false
	add_child(_lobby)
	var col := VBoxContainer.new()
	col.set_anchors_preset(Control.PRESET_CENTER)
	col.grow_horizontal = Control.GROW_DIRECTION_BOTH
	col.grow_vertical = Control.GROW_DIRECTION_BOTH
	col.alignment = BoxContainer.ALIGNMENT_CENTER
	col.add_theme_constant_override("separation", 14)
	_lobby.add_child(col)
	# All of you, either side of the room code: you (and the fourth) on the
	# left, the second and third on the right.
	for left: bool in [true, false]:
		var side := HBoxContainer.new()
		side.anchor_left = 0.0 if left else 1.0
		side.anchor_right = side.anchor_left
		side.anchor_bottom = 1.0
		side.offset_left = 12 if left else -292
		side.offset_right = 292 if left else -12
		side.offset_top = 230
		side.offset_bottom = -16
		if not left:
			PageBadge.avoid(side, 16)
		side.add_theme_constant_override("separation", 0)
		side.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_lobby.add_child(side)
		_lobby_sides.append(side)
	_lobby_me = _lobby_camper(_lobby_sides[0], Look.mine(), "You").get_child(0)
	var title := Label.new()
	title.text = "CO-OP  -  up to four survivors, one island"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 34)
	title.add_theme_color_override("font_color", Color(0.85, 0.15, 0.1))
	col.add_child(title)
	var how := Label.new()
	how.text = ("Host: open a room and give your friends the code (they play in their own browsers).\n" if Net.web() else "Host: your computer runs the game; give your friends the code.\n") \
		+ "Join: type the code the host sees. If he catches one of you, the others have 30 seconds to help you up."
	how.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	how.add_theme_font_size_override("font_size", 16)
	how.modulate = Color(0.7, 0.7, 0.7)
	col.add_child(how)
	_host_btn = _add_button(col, "Host a game", _on_host)
	_lobby_codes = Label.new()
	_lobby_codes.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_lobby_codes.add_theme_font_size_override("font_size", 26)
	col.add_child(_lobby_codes)
	_same_island = CheckButton.new()
	_same_island.text = "Same island as last time (your sewer map and chalk are still there)"
	_same_island.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_same_island.visible = false
	col.add_child(_same_island)
	_start_btn = _add_button(col, "Start", func():
		Net.same_island = _same_island.visible and _same_island.button_pressed
		Net.start_game())
	_start_btn.disabled = true
	_start_btn.visible = false
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 10)
	col.add_child(row)
	_code_edit = LineEdit.new()
	_code_edit.placeholder_text = "ABC-123" if Net.web() else "XXXXX-XXXXX"
	_code_edit.custom_minimum_size = Vector2(260, 52)
	_code_edit.add_theme_font_size_override("font_size", 24)
	_code_edit.alignment = HORIZONTAL_ALIGNMENT_CENTER
	# Any way you type it works (abc123, ABC-123, abc 123...): it's shown
	# in capitals, and Enter joins.
	_code_edit.text_changed.connect(func(t: String):
		var up := t.to_upper()
		if up != t:
			var caret := _code_edit.caret_column
			_code_edit.text = up
			_code_edit.caret_column = caret)
	_code_edit.text_submitted.connect(func(_t: String): _on_join())
	row.add_child(_code_edit)
	_join_btn = _add_button(row, "Join", _on_join)
	_join_btn.custom_minimum_size = Vector2(140, 52)
	_lobby_status = Label.new()
	_lobby_status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_lobby_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_lobby_status.custom_minimum_size = Vector2(700, 0)
	_lobby_status.add_theme_font_size_override("font_size", 17)
	col.add_child(_lobby_status)
	_add_button(col, "Back", _on_lobby_back)
	Net.status_changed.connect(_on_net_status)
	Net.partner_joined.connect(_on_partner)
	Net.partner_left.connect(_on_partner)
	Net.partner_look_changed.connect(_show_others)
	Net.join_failed.connect(func(why: String):
		_lobby_status.text = why
		_lobby_codes.text = ""
		_same_island.visible = false
		_start_btn.visible = false
		_host_btn.disabled = false
		_join_btn.disabled = false)


func _on_host() -> void:
	var err := Net.host()
	if err != "":
		_lobby_status.text = err
		return
	_host_btn.disabled = true
	_join_btn.disabled = true
	_start_btn.visible = true
	var last := SewerMarks.saved()
	_same_island.visible = not last.is_empty() and int(last["difficulty"]) == GameState.difficulty
	_same_island.button_pressed = true
	if not Net.web():
		_lobby_status.text = "Room open (%s). Waiting for the others..." % GameState.DIFFICULTY_NAMES[GameState.difficulty]
	_show_codes()


func _show_codes() -> void:
	if Net.web():
		_lobby_codes.text = "Room code:  %s" % Net.lan_code
		return
	var t := "Same network:  %s" % Net.lan_code
	if Net.internet_code != "":
		t += "\nInternet:  %s" % Net.internet_code
	_lobby_codes.text = t


func _on_join() -> void:
	if _join_btn.disabled:
		return
	var err := Net.join(_code_edit.text)
	_lobby_status.text = err if err != "" else "Connecting..."
	if err == "":
		_host_btn.disabled = true
		_join_btn.disabled = true


func _on_net_status(text: String) -> void:
	if Net.is_host:
		_show_codes()
	_lobby_status.text = text


## A camper with a name under them, in the lobby.
func _lobby_camper(side: HBoxContainer, look: Dictionary, title: String) -> VBoxContainer:
	var box := VBoxContainer.new()
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var v := CamperView.new(look)
	v.size_flags_vertical = Control.SIZE_EXPAND_FILL
	box.add_child(v)
	var l := Label.new()
	l.text = title
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.add_theme_font_size_override("font_size", 17)
	l.modulate = Color(0.75, 0.75, 0.75)
	box.add_child(l)
	side.add_child(box)
	return box


## Everyone who is in the room, in what they wear.
func _show_others() -> void:
	for id: int in _lobby_others.keys():
		if not Net.peers.has(id):
			_lobby_others[id].queue_free()
			_lobby_others[id].get_parent().remove_child(_lobby_others[id])
			_lobby_others.erase(id)
	var k := 0
	for id: int in Net.peers:
		var side := _lobby_sides[0 if k == 2 else 1]
		var title := "Host" if id == 1 else "Player %d" % (Net.slot_of(id) + 1)
		if not _lobby_others.has(id):
			_lobby_others[id] = _lobby_camper(side, Net.peers[id].look, title)
		elif _lobby_others[id].get_parent() != side:
			_lobby_others[id].reparent(side, false)
		_lobby_others[id].get_child(0).dress(Net.peers[id].look)
		_lobby_others[id].get_child(1).text = title
		k += 1


func _on_partner() -> void:
	_show_others()
	_start_btn.disabled = Net.peers.is_empty()
	if Net.is_host:
		_lobby_status.text = Net.room_text()


func _on_lobby_back() -> void:
	Net.leave()
	_show_others()
	_lobby.visible = false
	_host_btn.disabled = false
	_join_btn.disabled = false
	_same_island.visible = false
	_start_btn.visible = false
	_lobby_codes.text = ""
	_lobby_status.text = ""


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
