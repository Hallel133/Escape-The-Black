class_name DressingRoom
extends ColorRect
## The dressing room: your camper on one side, everything you can change on
## the other. Every change shows at once and is saved when you leave.

signal closed

const TABS := {
	"Face": ["face", "skin", "eyes", "iris", "brows", "nose", "mouth"],
	"Hair": ["hair", "hair_color", "beard", "hat", "hat_color", "glasses"],
	"Clothes": ["build", "top", "top_color", "shirt_color", "pants", "pants_color", "boots", "boots_color"],
	"Gear": ["pack", "pack_color", "neck", "hat_color"],
}

var look := {}
var view: CamperView
var _tab := "Face"
var _tab_btns := {}
var _rows: VBoxContainer
## Man / Woman, always in view. Each keeps what you last had them in.
var _who_btns: Array[Button] = []
var _other := {}
var _note: Label


func _ready() -> void:
	color = Color(0.02, 0.02, 0.03)
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for side: String in ["left", "right"]:
		margin.add_theme_constant_override("margin_" + side, 40)
	for side: String in ["top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 24)
	add_child(margin)
	var cols := HBoxContainer.new()
	cols.add_theme_constant_override("separation", 30)
	margin.add_child(cols)

	var left := VBoxContainer.new()
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left.size_flags_stretch_ratio = 1.35
	left.add_theme_constant_override("separation", 12)
	cols.add_child(left)
	var title := Label.new()
	title.text = "DRESSING ROOM"
	title.add_theme_font_size_override("font_size", 34)
	title.add_theme_color_override("font_color", Color(0.85, 0.15, 0.1))
	left.add_child(title)
	var who := HBoxContainer.new()
	who.add_theme_constant_override("separation", 8)
	left.add_child(who)
	for i in 2:
		var b := _button(["Man", "Woman"][i], Vector2(0, 56), 24)
		b.toggle_mode = true
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.pressed.connect(set_woman.bind(i == 1))
		who.add_child(b)
		_who_btns.append(b)
	var tabs := HBoxContainer.new()
	tabs.add_theme_constant_override("separation", 8)
	left.add_child(tabs)
	for t: String in TABS:
		var b := _button(t, Vector2(0, 50), 20)
		b.toggle_mode = true
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.pressed.connect(show_tab.bind(t))
		tabs.add_child(b)
		_tab_btns[t] = b
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	left.add_child(scroll)
	_rows = VBoxContainer.new()
	_rows.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_rows.add_theme_constant_override("separation", 8)
	scroll.add_child(_rows)
	_note = Label.new()
	_note.add_theme_font_size_override("font_size", 15)
	_note.modulate = Color(0.65, 0.65, 0.65)
	left.add_child(_note)
	var foot := HBoxContainer.new()
	foot.add_theme_constant_override("separation", 10)
	left.add_child(foot)
	for a: Array in [["Random", _on_random], ["Reset", _on_reset], ["Done", close]]:
		var b := _button(a[0], Vector2(0, 54), 22)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.pressed.connect(a[1])
		foot.add_child(b)

	view = CamperView.new(Look.mine())
	view.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	view.size_flags_vertical = Control.SIZE_EXPAND_FILL
	cols.add_child(view)
	visible = false


func open() -> void:
	look = Look.mine().duplicate()
	_other = {}
	view.dress(look)
	visible = true
	_note.text = "Drag to turn."
	show_tab("Face")


func close() -> void:
	Look.save(look)
	visible = false
	closed.emit()


func _unhandled_input(event: InputEvent) -> void:
	if visible and event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		close()


## Switches to a woman or a man: a whole camper to start from (or the one
## you had before switching).
func set_woman(yes: bool) -> void:
	if Look.woman(look) != yes:
		var was := look
		look = _other if not _other.is_empty() else (Look.WOMAN if yes else Look.HOST).duplicate()
		_other = was
		view.dress(look)
	show_tab(_tab)


func show_tab(t: String) -> void:
	_tab = t
	for i in 2:
		_who_btns[i].set_pressed_no_signal(Look.woman(look) == (i == 1))
		_who_btns[i].modulate = Color(1.0, 0.45, 0.38) if _who_btns[i].button_pressed else Color.WHITE
	for k: String in _tab_btns:
		var b: Button = _tab_btns[k]
		b.set_pressed_no_signal(k == t)
		b.modulate = Color(1.0, 0.45, 0.38) if k == t else Color.WHITE
	view.focus("face" if t in ["Face", "Hair"] else "")
	for c in _rows.get_children():
		_rows.remove_child(c)
		c.queue_free()
	for key: String in TABS[t]:
		if key == "beard" and Look.woman(look):
			continue
		_rows.add_child(_piece_row(key) if Look.PIECES.has(key) else _color_row(key))


func pick(key: String, i: int) -> void:
	if key == "face":
		# Stays among the men's or the women's.
		var half := Look.SHAPES if Look.woman(look) else 0
		look[key] = half + posmod(i - half, Look.SHAPES)
	else:
		look[key] = posmod(i, Look.count(key))
	view.dress(look)


func _label(text: String) -> Label:
	var l := Label.new()
	l.text = text
	l.custom_minimum_size = Vector2(170, 0)
	l.add_theme_font_size_override("font_size", 19)
	l.modulate = Color(0.75, 0.75, 0.75)
	return l


## Label  <  option  >
func _piece_row(key: String) -> Control:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	row.add_child(_label(Look.PIECES[key][0]))
	var name_label := Label.new()
	name_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name_label.add_theme_font_size_override("font_size", 20)
	var update := func():
		var n := Look.SHAPES if key == "face" else Look.count(key)
		name_label.text = "%s   %d/%d" % [Look.option_name(key, look[key]), int(look[key]) % n + 1, n]
	for step: int in [-1, 1]:
		var b := _button("<" if step < 0 else ">", Vector2(60, 46), 22)
		b.pressed.connect(func():
			pick(key, int(look[key]) + step)
			update.call())
		row.add_child(b)
		if step < 0:
			row.add_child(name_label)
	update.call()
	return row


func _color_row(key: String) -> Control:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	row.add_child(_label(Look.COLORS[key][0]))
	var flow := HFlowContainer.new()
	flow.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	flow.add_theme_constant_override("h_separation", 6)
	row.add_child(flow)
	var swatches: Array[Button] = []
	var update := func():
		for i in swatches.size():
			_swatch_style(swatches[i], Color(Look.COLORS[key][1][i] as String), int(look[key]) == i)
	for i in Look.count(key):
		var b := Button.new()
		b.custom_minimum_size = Vector2(42, 42)
		b.tooltip_text = "%s %d" % [Look.COLORS[key][0], i + 1]
		b.pressed.connect(func():
			pick(key, i)
			update.call())
		swatches.append(b)
		flow.add_child(b)
	update.call()
	return row


static func _swatch_style(b: Button, c: Color, chosen: bool) -> void:
	for state: String in ["normal", "hover", "pressed", "focus"]:
		var sb := StyleBoxFlat.new()
		sb.bg_color = c
		sb.set_corner_radius_all(6)
		sb.set_border_width_all(4 if chosen else 2)
		sb.border_color = Color.WHITE if chosen else (Color(0.8, 0.8, 0.8) if state in ["hover", "focus"] else Color(0.2, 0.2, 0.22))
		b.add_theme_stylebox_override(state, sb)


func _button(text: String, size_: Vector2, font: int) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = size_
	b.add_theme_font_size_override("font_size", font)
	return b


func _on_random() -> void:
	# (Stays the woman or the man you chose.)
	var yes := Look.woman(look)
	look = Look.random()
	while Look.woman(look) != yes:
		look = Look.random()
	view.dress(look)
	show_tab(_tab)


func _on_reset() -> void:
	look = (Look.WOMAN if Look.woman(look) else Look.HOST).duplicate()
	view.dress(look)
	show_tab(_tab)
