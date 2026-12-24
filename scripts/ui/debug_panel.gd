class_name DebugPanel
extends CanvasLayer
## Debug tools, unlocked with the Konami code (up up down down left right
## left right B A, or the same as swipes + two taps on a phone).
## Toggle with F1 / ` or the DBG button.

var FATE_NAMES: Array = FateTree.FATES.map(func(f): return f[0])

var main: Node
var _panel: PanelContainer
var _info: Label
var _dbg_button: Button
var _item_pick: OptionButton
var _place_pick: OptionButton
var _fate_pick: OptionButton
var _info_t := 0.0


func setup(game: Node) -> void:
	main = game
	layer = 50
	process_mode = Node.PROCESS_MODE_ALWAYS
	_build()
	_panel.visible = false
	_dbg_button.visible = GameState.debug_enabled and GameState.touch_mode
	GameState.debug_unlocked.connect(_on_unlocked)


func _exit_tree() -> void:
	if GameState.debug_unlocked.is_connected(_on_unlocked):
		GameState.debug_unlocked.disconnect(_on_unlocked)
	GameState.debug_panel_open = false


func _on_unlocked() -> void:
	_dbg_button.visible = GameState.touch_mode


func is_open() -> bool:
	return _panel.visible


func toggle() -> void:
	set_open(not _panel.visible)


func set_open(open: bool) -> void:
	if not GameState.debug_enabled:
		return
	_panel.visible = open
	GameState.debug_panel_open = open
	if open:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		_refresh_places()
	elif not GameState.touch_mode and not main.hud.paused and not main.hud.ended:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _process(delta: float) -> void:
	if GameState.debug_enabled and Input.is_action_just_pressed("debug_toggle"):
		toggle()
	if not _panel.visible:
		return
	_info_t -= delta
	if _info_t > 0.0:
		return
	_info_t = 0.25
	var p: Player = main.player
	var c: Caveman = main.caveman
	var island: Island = main.island
	var tree := island.fate_tree
	_info.text = "FPS %d   Day %d/%d\nPos %.1f, %.1f, %.1f\nHolding: %s\nCaveman: %s, %.1f m\nFate leaf: %s\nTrees: %d  %s" % [
		Engine.get_frames_per_second(), GameState.day, GameState.MAX_DAYS,
		p.global_position.x, p.global_position.y, p.global_position.z,
		GameState.item_name(p.held) if p.held != "" else "-",
		Caveman.STATE_NAMES[c.state], c.global_position.distance_to(p.global_position),
		("used (" + tree.last_fate + ")") if tree and tree.used else "available",
		island.forest.trees_planted, _species_summary(island.forest.species_counts),
	]


func _species_summary(counts: Dictionary) -> String:
	var parts: Array[String] = []
	for k in counts:
		parts.append("%s:%d" % [k, counts[k]])
	return " ".join(parts)


# --- UI ------------------------------------------------------------------------

func _build() -> void:
	_dbg_button = Button.new()
	_dbg_button.text = "DBG"
	_dbg_button.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_dbg_button.offset_left = -40
	_dbg_button.offset_right = 40
	_dbg_button.offset_top = 8
	_dbg_button.offset_bottom = 48
	_dbg_button.pressed.connect(toggle)
	add_child(_dbg_button)

	_panel = PanelContainer.new()
	_panel.set_anchors_preset(Control.PRESET_LEFT_WIDE)
	_panel.offset_left = 8
	_panel.offset_right = 392
	_panel.offset_top = 8
	_panel.offset_bottom = -8
	var bg := StyleBoxFlat.new()
	bg.bg_color = Color(0.03, 0.03, 0.04, 0.88)
	bg.border_color = Color(0.7, 0.15, 0.1)
	bg.set_border_width_all(2)
	bg.set_content_margin_all(10)
	_panel.add_theme_stylebox_override("panel", bg)
	add_child(_panel)
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_panel.add_child(scroll)
	var box := VBoxContainer.new()
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	box.add_theme_constant_override("separation", 6)
	scroll.add_child(box)

	var title := Label.new()
	title.text = "DEBUG"
	title.add_theme_color_override("font_color", Color(0.9, 0.2, 0.15))
	title.add_theme_font_size_override("font_size", 22)
	box.add_child(title)
	_info = Label.new()
	_info.add_theme_font_size_override("font_size", 13)
	_info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(_info)

	_section(box, "Cheats")
	_toggle(box, "God mode (can't be caught)", "god")
	_toggle(box, "Freeze the caveman", "freeze")
	_toggle(box, "Noclip / fly (Shift up, Ctrl down)", "noclip")
	_toggle(box, "Speed x3", "fast")
	_toggle(box, "Fullbright", "fullbright", func(_on): main.apply_darkness())
	_toggle(box, "Show all items", "show_items", func(on):
		main.island.clear_item_markers()
		if on:
			main.island.reveal_items([], 0.0))
	var skip := CheckButton.new()
	skip.text = "Skip intro next time"
	skip.button_pressed = GameState.skip_intro
	skip.toggled.connect(func(on): GameState.skip_intro = on)
	box.add_child(skip)

	_section(box, "Items")
	_item_pick = OptionButton.new()
	for id in GameState.ITEMS:
		if id == "chalk":
			continue  # it has its own box (down in the sewer)
		_item_pick.add_item(GameState.ITEMS[id])
		_item_pick.set_item_metadata(_item_pick.item_count - 1, id)
	box.add_child(_row([_item_pick, _button("Give", _give)]))

	_section(box, "Teleport")
	_place_pick = OptionButton.new()
	box.add_child(_row([_place_pick, _button("Go", _teleport)]))

	_section(box, "Day & routes")
	box.add_child(_row([_button("Day -", func(): _set_day(-1)), _button("Day +", func(): _set_day(1))]))
	box.add_child(_row([_button("Boat ready", func(): _complete("boat")), _button("Radio ready", func(): _complete("radio")), _button("Ritual ready", func(): _complete("ritual"))]))
	box.add_child(_row([_button("Raft ready", func(): _complete("raft")), _button("Lighthouse ready", func(): _complete("beacon"))]))

	_section(box, "Health & hunger")
	box.add_child(_row([_button("Full heal", func():
		GameState.set_health(GameState.MAX_HEALTH)
		GameState.set_hunger(GameState.MAX_HUNGER)), _button("Hurt", func(): GameState.hurt(4, "debug")), _button("Starve", func(): GameState.set_hunger(0.0))]))
	box.add_child(_row([_button("Satchel (2 items)", func():
		GameState.two_hands = true
		main.player.pocket_changed.emit(main.player.pocket))]))

	_section(box, "Caveman")
	box.add_child(_row([_button("Summon", _summon), _button("Send away", _send_away), _button("Stun", func(): main.caveman.stun())]))
	box.add_child(_row([_button("Watch him take off the mask", func():
		set_open(false)
		main.rehearse_unmask())]))

	_section(box, "Fate tree")
	_fate_pick = OptionButton.new()
	for f in FATE_NAMES:
		_fate_pick.add_item(f)
	box.add_child(_fate_pick)
	box.add_child(_row([_button("Apply now", _fate_now), _button("Force next leaf", _fate_force)]))

	box.add_child(_button("Close", func(): set_open(false)))


func _section(box: Control, text: String) -> void:
	var l := Label.new()
	l.text = text.to_upper()
	l.add_theme_color_override("font_color", Color(0.95, 0.75, 0.4))
	l.add_theme_font_size_override("font_size", 14)
	box.add_child(l)


func _toggle(box: Control, text: String, key: String, cb: Callable = Callable()) -> void:
	var c := CheckButton.new()
	c.text = text
	c.button_pressed = GameState.debug[key]
	c.toggled.connect(func(on):
		GameState.debug[key] = on
		if cb.is_valid():
			cb.call(on))
	box.add_child(c)


func _button(text: String, cb: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(0, 34)
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.pressed.connect(cb)
	return b


func _row(children: Array) -> HBoxContainer:
	var row := HBoxContainer.new()
	for c in children:
		c.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(c)
	return row


func _refresh_places() -> void:
	var keep := _place_pick.selected
	_place_pick.clear()
	for name in main.island.locations:
		_place_pick.add_item(name)
	_place_pick.select(clampi(keep, 0, _place_pick.item_count - 1))


# --- actions -------------------------------------------------------------------

func _give() -> void:
	main.player.chalk.put_away()
	main.player.set_held(_item_pick.get_item_metadata(_item_pick.selected))


func _teleport() -> void:
	if _place_pick.item_count == 0:
		return
	var name := _place_pick.get_item_text(_place_pick.selected)
	main.player.force_unhide()
	main.player.teleport_to(main.island.locations[name])


func _set_day(delta: int) -> void:
	GameState.day = clampi(GameState.day + delta, 1, GameState.MAX_DAYS)
	main.apply_darkness()


func _complete(route: String) -> void:
	GameState.complete_route(route)
	for s in get_tree().get_nodes_in_group("stations"):
		s._refresh()
	for m in main.island.dyn.get_children():
		if m is BoosterMount:
			m._model.visible = GameState.progress.radio_booster


func _summon() -> void:
	var p: Player = main.player
	var at := p.global_position - p.global_basis.z * 6.0
	at.y = main.island.height_at(at.x, at.z) + 0.1
	main.caveman.reset_to(at)


func _send_away() -> void:
	main.caveman.reset_to(main.island.far_waypoint(main.player.global_position))


func _fate_now() -> void:
	var tree: FateTree = main.island.fate_tree
	tree.used = true
	GameState.leaf_taken = true
	set_open(false)
	tree.apply_fate(FATE_NAMES[_fate_pick.selected])


func _fate_force() -> void:
	var tree: FateTree = main.island.fate_tree
	tree.reset_leaf()
	tree.forced = FATE_NAMES[_fate_pick.selected]
	GameState.say("The next leaf you pluck will bring: %s" % tree.forced)
