extends Control
## The loading screen between the menu and the game. Builds the world in
## steps underneath it (so the screen keeps drawing: a progress bar, what is
## being built, a tip), then looks around the world for a moment so the
## renderer compiles its shaders now instead of stuttering later, then fades
## into the game.

const TIPS := [
	"He hunts by sound. Walk, don't run - and never drop things near him.",
	"Crouch in the dark with your light off and he may walk right past you.",
	"If he didn't see you climb in, a hiding place keeps you safe.",
	"The journal (top right) tells you what each way off the island still needs.",
	"A flare stuns him, but only one shot per gun.",
	"Eat before your stomach growls: he can hear that too.",
	"The crowbar opens more than doors.",
	"When the humming stops, run.",
	"NIGHTMARE: carry spare batteries. The dark is total.",
]

var _bar: ProgressBar
var _status: Label
var _tip: Label
var _fade: ColorRect
var _main: Node3D
var _shown := 0.0
var _target := 0.0
var _tip_t := 0.0


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	Sfx.stop_music()
	var layer := CanvasLayer.new()
	layer.layer = 100
	add_child(layer)
	var bg := ColorRect.new()
	bg.color = Color(0.01, 0.01, 0.015)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	layer.add_child(bg)
	var box := VBoxContainer.new()
	box.set_anchors_preset(Control.PRESET_CENTER)
	box.grow_horizontal = Control.GROW_DIRECTION_BOTH
	box.grow_vertical = Control.GROW_DIRECTION_BOTH
	box.alignment = BoxContainer.ALIGNMENT_CENTER
	box.add_theme_constant_override("separation", 18)
	layer.add_child(box)
	var logo := Assets.logo()
	if logo:
		var tr := TextureRect.new()
		tr.texture = logo
		tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		tr.custom_minimum_size = Vector2(560, 560.0 * logo.get_height() / logo.get_width())
		box.add_child(tr)
	else:
		var title := Label.new()
		title.text = "ESCAPE THE BLACK"
		title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		title.add_theme_font_size_override("font_size", 54)
		title.add_theme_color_override("font_color", Color(0.75, 0.08, 0.06))
		box.add_child(title)
	_bar = ProgressBar.new()
	_bar.custom_minimum_size = Vector2(520, 10)
	_bar.show_percentage = false
	var fill := StyleBoxFlat.new()
	fill.bg_color = Color(0.7, 0.08, 0.05)
	var back := StyleBoxFlat.new()
	back.bg_color = Color(0.12, 0.12, 0.12)
	_bar.add_theme_stylebox_override("fill", fill)
	_bar.add_theme_stylebox_override("background", back)
	_bar.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	box.add_child(_bar)
	_status = Label.new()
	_status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_status.add_theme_font_size_override("font_size", 18)
	_status.modulate = Color(0.75, 0.75, 0.75)
	box.add_child(_status)
	_tip = Label.new()
	_tip.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_tip.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_tip.custom_minimum_size = Vector2(minf(760.0, get_viewport_rect().size.x - 60.0), 0)
	_tip.add_theme_font_size_override("font_size", 17)
	_tip.modulate = Color(0.55, 0.55, 0.55)
	box.add_child(_tip)
	_fade = ColorRect.new()
	_fade.color = Color(0, 0, 0, 0)
	_fade.set_anchors_preset(Control.PRESET_FULL_RECT)
	_fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(_fade)
	_tip.text = TIPS[randi() % TIPS.size()]
	_status.text = "Washing ashore..."
	# Let the screen draw before the heavy work starts.
	await get_tree().process_frame
	await get_tree().process_frame
	_load()


func _process(delta: float) -> void:
	_shown = move_toward(_shown, _target, delta * 0.8)
	_bar.value = _shown * 100.0
	_tip_t += delta
	if _tip_t > 6.0:
		_tip_t = 0.0
		_tip.text = TIPS[randi() % TIPS.size()]


func _on_progress(label: String, fraction: float) -> void:
	_status.text = label + "..."
	_target = maxf(_target, fraction)
	_shown = maxf(_shown, _target - 0.15)


func _load() -> void:
	var t0 := Time.get_ticks_msec()
	var packed := load("res://scenes/main.tscn") as PackedScene
	_main = packed.instantiate()
	_main.staged = true
	_main.progress.connect(_on_progress)
	get_tree().root.add_child(_main)
	await _main.built
	print("world built in %d ms" % (Time.get_ticks_msec() - t0))
	await _main.warm_up()
	_target = 1.0
	_shown = 1.0
	_status.text = "Ready"
	print("loading done in %d ms" % (Time.get_ticks_msec() - t0))
	if Net.in_game:
		# Co-op: wait until everyone's world is built too.
		_status.text = "Waiting for your partner..." if Net.party <= 2 else "Waiting for the others..."
		await Net.ready_to_play()
	# Hand over: the game becomes the current scene, the screen fades away.
	get_tree().current_scene = _main
	var tw := create_tween()
	tw.tween_property(_fade, "color:a", 1.0, 0.25)
	await tw.finished
	_main.start()
	queue_free()
