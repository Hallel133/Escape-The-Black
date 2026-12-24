class_name Hud
extends CanvasLayer
## In-game overlay: prompts, day counter, escape journal, danger vignette,
## heartbeat, messages, pause menu and end screen.

signal restart_requested
signal menu_requested

## The lens over everything: a vignette (red when he is close), film grain,
## a touch of colour fringing at the edges, and "shock" - the picture tearing
## into static and doubled colours (the jumpscare, a hard landing).
const VIGNETTE_SHADER := """
shader_type canvas_item;
uniform sampler2D screen_tex : hint_screen_texture, filter_linear_mipmap;
uniform float intensity = 0.4;
uniform vec4 tint : source_color = vec4(0.0, 0.0, 0.0, 1.0);
uniform float grain = 0.045;
uniform float fringe = 0.0018;
uniform float shock = 0.0;
float hash(vec2 p) { return fract(sin(dot(p, vec2(12.9898, 78.233))) * 43758.5453); }
void fragment() {
	vec2 uv = SCREEN_UV;
	float d = distance(UV, vec2(0.5));
	// Torn scanlines while in shock.
	float line = floor(uv.y * 90.0);
	float tear = (hash(vec2(line, floor(TIME * 24.0))) - 0.5) * 0.06 * shock * step(0.55, hash(vec2(line * 1.7, floor(TIME * 12.0))));
	uv.x += tear;
	float ab = fringe * (0.4 + d * 2.0) + shock * 0.011;
	vec3 col;
	col.r = texture(screen_tex, uv + vec2(ab, 0.0)).r;
	col.g = texture(screen_tex, uv).g;
	col.b = texture(screen_tex, uv - vec2(ab, 0.0)).b;
	float n = hash(uv * vec2(1931.0, 977.0) + fract(TIME * 7.13));
	col += (n - 0.5) * (grain + shock * 0.22);
	col = mix(col, vec3(0.5, 0.0, 0.0) * n, shock * 0.25);
	col = mix(col, tint.rgb, smoothstep(0.3, 0.8, d) * intensity);
	COLOR = vec4(col, 1.0);
}
"""

## Compatibility renderer (web, phones): the same vignette, grain and shock
## as an overlay, without reading the screen back.
const VIGNETTE_SHADER_LITE := """
shader_type canvas_item;
uniform float intensity = 0.4;
uniform vec4 tint : source_color = vec4(0.0, 0.0, 0.0, 1.0);
uniform float grain = 0.045;
uniform float fringe = 0.0;
uniform float shock = 0.0;
float hash(vec2 p) { return fract(sin(dot(p, vec2(12.9898, 78.233))) * 43758.5453); }
void fragment() {
	float d = distance(UV, vec2(0.5));
	float n = hash(UV * vec2(1931.0, 977.0) + fract(TIME * 7.13));
	float v = smoothstep(0.3, 0.8, d) * intensity;
	float s = (grain * 0.6 + shock * 0.4) * n;
	vec3 col = mix(vec3(n), tint.rgb, v / max(v + s, 0.001));
	col = mix(col, vec3(0.6, 0.0, 0.0) * n, shock * 0.3);
	COLOR = vec4(col, clamp(v + s, 0.0, 1.0));
}
"""

const ENDINGS := {
	"boat": ["YOU ESCAPED BY SEA", "The engine coughs, catches, roars. You don't look back.\nBehind you, across the water, someone is humming."],
	"radio": ["RESCUED", "Searchlights cut through the black. Hands pull you aboard.\nOn the beach a figure in a bone mask watches you leave."],
	"aliens": ["TAKEN", "The circle fills with light and the stones begin to sing.\nYou rise into the sky. Whatever answered your call... it was not human."],
	"raft": ["ADRIFT, BUT FREE", "The breakers let you go and the tarp fills with wind.\nOn the beach a shape wades into the surf after you... and stops."],
	"beacon": ["THE LIGHT WAS SEEN", "A ship's boat grinds onto the sand. Blankets, voices, a hand on your shoulder.\nBehind you the lamp gutters out, and the humming starts again."],
	"fate": ["SPARED BY FATE", "The leaf burns gold. A fishing boat's lamp sweeps the beach and finds you.\nYou never learn why the island let you go."],
}

var player: Player
var caveman: Caveman
var touch: TouchControls
var paused := false
var ended := false

var _root: Control
var _prompt: Label
var _day: Label
var _journal: Label
var _held: Label
var _msg: Label
var _seq: Label
var _stamina: ColorRect
## NIGHTMARE: the flashlight's battery, under the hunger bar.
var _battery: Control
var _battery_fill: ColorRect
var _battery_label: Label
var _crosshair: ColorRect
var _vignette: ColorRect
var _vignette_mat: ShaderMaterial
## 0..1: the picture tearing into static (see VIGNETTE_SHADER).
var _shock := 0.0
var _fade: ColorRect
var _card_title: Label
var _card_text: Label
var _card_logo: TextureRect
var _pause_panel: Control
var _pause_title: Label
var _coop_box: VBoxContainer
var _coop_info: Label
var _coop_copy: Button
var _coop_t := 0.0
var _banner: Label
var _end_panel: Control
var _end_title: Label
var _end_text: Label
var _letterbox: Array[ColorRect] = []
var _subtitle: Label
var _sub_t := 0.0
var cinematic := false
var _msg_t := 0.0
var _heart_t := 0.0
var survival: SurvivalBar
var _ride_box: VBoxContainer
var _ride_label: Label
var _ride_bar: ProgressBar
var _hurt_flash: ColorRect
## Down in the sewer on EASY and NORMAL: the map and the chalk's box.
var sewer_map: SewerMap
var chalk_box: ItemBox


func _ready() -> void:
	add_to_group("hud")
	process_mode = Node.PROCESS_MODE_ALWAYS
	_root = Control.new()
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_root)

	_vignette = ColorRect.new()
	_vignette.set_anchors_preset(Control.PRESET_FULL_RECT)
	_vignette.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var shader := Shader.new()
	shader.code = VIGNETTE_SHADER if GameState.hq() else VIGNETTE_SHADER_LITE
	_vignette_mat = ShaderMaterial.new()
	_vignette_mat.shader = shader
	_vignette.material = _vignette_mat
	_root.add_child(_vignette)

	_crosshair = ColorRect.new()
	_crosshair.color = Color(1, 1, 1, 0.6)
	_crosshair.size = Vector2(4, 4)
	_crosshair.set_anchors_preset(Control.PRESET_CENTER)
	_crosshair.position -= Vector2(2, 2)
	_crosshair.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(_crosshair)

	_prompt = _label(22, HORIZONTAL_ALIGNMENT_CENTER)
	_prompt.set_anchors_preset(Control.PRESET_CENTER)
	_prompt.offset_left = -400
	_prompt.offset_right = 400
	_prompt.offset_top = 28
	_prompt.offset_bottom = 60

	_day = _label(26, HORIZONTAL_ALIGNMENT_LEFT)
	_day.position = Vector2(24, 16)
	_day.add_theme_color_override("font_color", Color(0.85, 0.15, 0.1))

	# Hearts and hunger under the day counter.
	survival = SurvivalBar.new()
	survival.position = Vector2(22, 54)
	_root.add_child(survival)
	_hurt_flash = ColorRect.new()
	_hurt_flash.set_anchors_preset(Control.PRESET_FULL_RECT)
	_hurt_flash.color = Color(0.7, 0.0, 0.0, 0.0)
	_hurt_flash.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(_hurt_flash)
	GameState.health_changed.connect(_on_health_changed)

	_journal = _label(15, HORIZONTAL_ALIGNMENT_RIGHT)
	_journal.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	_journal.offset_left = -420
	_journal.offset_right = -20
	_journal.offset_top = 16
	_journal.offset_bottom = 140
	_journal.modulate.a = 0.85

	_held = _label(20, HORIZONTAL_ALIGNMENT_CENTER)
	_held.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_held.offset_left = -300
	_held.offset_right = 300
	_held.offset_top = -64
	_held.offset_bottom = -36

	_stamina = ColorRect.new()
	_stamina.color = Color(0.8, 0.8, 0.75, 0.6)
	_stamina.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_stamina.offset_left = -80
	_stamina.offset_right = 80
	_stamina.offset_top = -26
	_stamina.offset_bottom = -22
	_stamina.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(_stamina)

	_battery = Control.new()
	_battery.position = Vector2(26, 150)
	_battery.visible = GameState.nightmare()
	_battery.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(_battery)
	var shell := ColorRect.new()
	shell.color = Color(0.1, 0.1, 0.1, 0.8)
	shell.size = Vector2(110, 16)
	_battery.add_child(shell)
	var nub := ColorRect.new()
	nub.color = Color(0.3, 0.3, 0.3, 0.9)
	nub.position = Vector2(110, 4)
	nub.size = Vector2(5, 8)
	_battery.add_child(nub)
	_battery_fill = ColorRect.new()
	_battery_fill.position = Vector2(2, 2)
	_battery_fill.size = Vector2(106, 12)
	_battery.add_child(_battery_fill)
	_battery_label = _label(13, HORIZONTAL_ALIGNMENT_LEFT, _battery)
	_battery_label.position = Vector2(122, -2)

	_msg = _label(20, HORIZONTAL_ALIGNMENT_CENTER)
	_msg.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_msg.offset_left = -500
	_msg.offset_right = 500
	_msg.offset_top = 70
	_msg.offset_bottom = 130
	_msg.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART

	_seq = _label(30, HORIZONTAL_ALIGNMENT_CENTER)
	_seq.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_seq.offset_left = -400
	_seq.offset_right = 400
	_seq.offset_top = 130
	_seq.offset_bottom = 175
	_seq.add_theme_color_override("font_color", Color(1.0, 0.75, 0.3))

	_fade = ColorRect.new()
	_fade.color = Color(0, 0, 0, 1)
	_fade.set_anchors_preset(Control.PRESET_FULL_RECT)
	_fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_fade)

	_card_title = _label(64, HORIZONTAL_ALIGNMENT_CENTER, self)
	_card_title.set_anchors_preset(Control.PRESET_CENTER)
	_card_title.offset_left = -500
	_card_title.offset_right = 500
	_card_title.offset_top = -90
	_card_title.offset_bottom = -10
	_card_title.add_theme_color_override("font_color", Color(0.8, 0.1, 0.08))
	_card_logo = TextureRect.new()
	_card_logo.set_anchors_preset(Control.PRESET_CENTER)
	_card_logo.offset_left = -420
	_card_logo.offset_right = 420
	_card_logo.offset_top = -230
	_card_logo.offset_bottom = -5
	_card_logo.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_card_logo.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_card_logo.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_card_logo.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_card_logo.visible = false
	add_child(_card_logo)
	_card_text = _label(20, HORIZONTAL_ALIGNMENT_CENTER, self)
	_card_text.set_anchors_preset(Control.PRESET_CENTER)
	_card_text.offset_left = -500
	_card_text.offset_right = 500
	_card_text.offset_top = 0
	_card_text.offset_bottom = 120
	_card_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_card_text.visible = false

	for top: bool in [true, false]:
		var bar := ColorRect.new()
		bar.color = Color.BLACK
		bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
		bar.set_anchors_preset(Control.PRESET_TOP_WIDE if top else Control.PRESET_BOTTOM_WIDE)
		bar.offset_top = 0 if top else -90
		bar.offset_bottom = 90 if top else 0
		bar.visible = false
		add_child(bar)
		_letterbox.append(bar)
	_subtitle = _label(24, HORIZONTAL_ALIGNMENT_CENTER, self)
	_subtitle.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_subtitle.offset_left = -560
	_subtitle.offset_right = 560
	_subtitle.offset_top = -86
	_subtitle.offset_bottom = -40
	_subtitle.add_theme_color_override("font_color", Color(0.9, 0.88, 0.8))
	_subtitle.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_build_pause()
	_build_end()
	GameState.message.connect(_on_message)
	GameState.progress_changed.connect(_refresh_journal)


func _on_health_changed(_value: int, change: int) -> void:
	if change < 0:
		_hurt_flash.color.a = 0.35
		create_tween().tween_property(_hurt_flash, "color:a", 0.0, 0.6)


func _exit_tree() -> void:
	if GameState.health_changed.is_connected(_on_health_changed):
		GameState.health_changed.disconnect(_on_health_changed)
	if GameState.message.is_connected(_on_message):
		GameState.message.disconnect(_on_message)
	if GameState.progress_changed.is_connected(_refresh_journal):
		GameState.progress_changed.disconnect(_refresh_journal)


func setup(p: Player, h: Caveman) -> void:
	player = p
	caveman = h
	rescue = RescueMarker.new()
	rescue.player = p
	_root.add_child(rescue)
	_root.move_child(rescue, 0)
	player.held_changed.connect(func(_id): _refresh_held())
	player.pocket_changed.connect(func(_id): _refresh_held())
	_refresh_journal()
	_refresh_held()


func setup_sewer(ug: Underground) -> void:
	sewer_map = SewerMap.new().setup(ug, player)
	_root.add_child(sewer_map)
	chalk_box = ItemBox.new().setup("chalk", "1")
	chalk_box.position = Vector2(22, 334)
	_root.add_child(chalk_box)


func add_touch(t: TouchControls) -> void:
	touch = t
	if Portal.active():
		# The portals' bigger text would run under the buttons in that corner.
		_journal.offset_left -= 290
		_journal.offset_right -= 290
	t.process_mode = Node.PROCESS_MODE_ALWAYS
	_root.add_child(t)
	_held.offset_top = -110
	_held.offset_bottom = -82


func _label(font_size: int, align: HorizontalAlignment, parent: Node = null) -> Label:
	var l := Label.new()
	l.horizontal_alignment = align
	l.add_theme_font_size_override("font_size", font_size)
	l.add_theme_constant_override("outline_size", 6)
	l.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.9))
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	(parent if parent else _root).add_child(l)
	return l


func _button(text: String, parent: Control, cb: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(260, 54)
	b.add_theme_font_size_override("font_size", 22)
	b.pressed.connect(cb)
	parent.add_child(b)
	return b


func _panel() -> VBoxContainer:
	var bg := ColorRect.new()
	bg.color = Color(0, 0, 0, 0.75)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(bg)
	var box := VBoxContainer.new()
	box.set_anchors_preset(Control.PRESET_CENTER)
	box.grow_horizontal = Control.GROW_DIRECTION_BOTH
	box.grow_vertical = Control.GROW_DIRECTION_BOTH
	box.alignment = BoxContainer.ALIGNMENT_CENTER
	box.add_theme_constant_override("separation", 14)
	bg.add_child(box)
	bg.visible = false
	return box


func _build_pause() -> void:
	var box := _panel()
	_pause_panel = box.get_parent()
	var title := _label(48, HORIZONTAL_ALIGNMENT_CENTER, box)
	title.text = "PAUSED"
	_pause_title = title
	# Co-op: the room's join codes (shown only in a co-op game).
	_coop_box = VBoxContainer.new()
	_coop_box.visible = false
	_coop_box.add_theme_constant_override("separation", 6)
	box.add_child(_coop_box)
	_coop_info = _label(20, HORIZONTAL_ALIGNMENT_CENTER, _coop_box)
	_coop_info.custom_minimum_size = Vector2(640, 0)
	_coop_info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_coop_copy = _button("Copy join code", _coop_box, func():
		var code := Net.internet_code if Net.internet_code != "" else Net.lan_code
		DisplayServer.clipboard_set(code)
		_coop_copy.text = "Copied: " + code)
	if Portal.active():
		_label(18, HORIZONTAL_ALIGNMENT_CENTER, box).text = "Leaving ends this run: it isn't saved."
	_button("Resume", box, _resume)
	_button("Restart", box, func(): restart_requested.emit())
	_button("Main Menu", box, func(): menu_requested.emit())


func _build_end() -> void:
	var box := _panel()
	_end_panel = box.get_parent()
	_end_title = _label(56, HORIZONTAL_ALIGNMENT_CENTER, box)
	_end_text = _label(20, HORIZONTAL_ALIGNMENT_CENTER, box)
	_end_text.custom_minimum_size = Vector2(700, 0)
	_end_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_button("Play Again", box, func(): restart_requested.emit())
	_button("Main Menu", box, func(): menu_requested.emit())


# --- public ----------------------------------------------------------------

func fade(to_alpha: float, duration: float) -> Signal:
	# The newest fade wins; an older one just runs out (someone may be
	# waiting for it).
	_fade_id += 1
	var id := _fade_id
	var from := _fade.color.a
	var tw := create_tween()
	tw.tween_method(func(k: float):
		if id == _fade_id:
			_fade.color.a = lerpf(from, to_alpha, k), 0.0, 1.0, duration)
	return tw.finished


var _fade_id := 0


## Big centred title with a line of text. `logo` shows the game's title
## lettering instead of the title text (when the logo image exists).
func show_card(title: String, text: String, logo := false) -> void:
	_card_title.text = title
	_card_text.text = text
	var tex := Assets.logo() if logo else null
	_card_logo.texture = tex
	_card_logo.visible = tex != null
	_card_title.visible = tex == null
	_card_text.visible = true


func hide_card() -> void:
	_card_title.visible = false
	_card_text.visible = false
	_card_logo.visible = false


## Letterbox bars and no gameplay HUD, for the intro.
func set_cinematic(on: bool) -> void:
	cinematic = on
	_root.visible = not on
	for bar in _letterbox:
		bar.visible = on
	if touch:
		touch.visible = not on
	if not on:
		_subtitle.text = ""


## First person on a vehicle: the gameplay HUD steps aside; a small bar
## (when `label` is given) shows how far you have got, e.g. to the open sea.
func set_ride(on: bool, label := "") -> void:
	_root.visible = not on
	if touch:
		touch.visible = not on
	if _ride_box == null:
		_ride_box = VBoxContainer.new()
		_ride_box.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
		_ride_box.offset_left = -170
		_ride_box.offset_right = 170
		_ride_box.offset_top = -150
		_ride_box.offset_bottom = -104
		_ride_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(_ride_box)
		_ride_label = _label(16, HORIZONTAL_ALIGNMENT_CENTER, _ride_box)
		_ride_bar = ProgressBar.new()
		_ride_bar.custom_minimum_size = Vector2(340, 10)
		_ride_bar.show_percentage = false
		_ride_bar.max_value = 1.0
		_ride_bar.step = 0.001
		var bg := StyleBoxFlat.new()
		bg.bg_color = Color(0, 0, 0, 0.5)
		bg.set_corner_radius_all(4)
		var fill := StyleBoxFlat.new()
		fill.bg_color = Color(0.85, 0.75, 0.45, 0.9)
		fill.set_corner_radius_all(4)
		_ride_bar.add_theme_stylebox_override("background", bg)
		_ride_bar.add_theme_stylebox_override("fill", fill)
		_ride_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_ride_box.add_child(_ride_bar)
	_ride_box.visible = on and label != ""
	_ride_label.text = label
	_ride_bar.value = 0.0


## A full-screen flash of `color` that fades away over `seconds`.
func flash(color: Color, seconds: float) -> void:
	var r := ColorRect.new()
	r.set_anchors_preset(Control.PRESET_FULL_RECT)
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	r.color = color
	add_child(r)
	var tw := create_tween()
	tw.tween_property(r, "color:a", 0.0, seconds)
	tw.tween_callback(r.queue_free)
	await tw.finished


func set_ride_progress(f: float) -> void:
	if _ride_bar:
		_ride_bar.value = clampf(f, 0.0, 1.0)


## Co-op: a line of status across the top (you're down, your partner is).
func set_banner(text: String) -> void:
	if _banner == null:
		_banner = _label(26, HORIZONTAL_ALIGNMENT_CENTER, _root)
		_banner.set_anchors_preset(Control.PRESET_CENTER_TOP)
		_banner.offset_top = 70
		_banner.offset_left = -500
		_banner.offset_right = 500
		_banner.add_theme_color_override("font_color", Color(0.95, 0.25, 0.2))
		_banner.add_theme_color_override("font_outline_color", Color(0, 0, 0))
		_banner.add_theme_constant_override("outline_size", 6)
	_banner.text = text
	_banner.visible = text != ""


## Co-op: the mark that leads to whoever is down (EASY and NORMAL).
var rescue: RescueMarker


## Co-op game: the pause menu shows the join codes and doesn't stop time.
func setup_coop() -> void:
	rescue.island = get_tree().get_first_node_in_group("island") as Island
	_pause_title.text = "MENU  (the game goes on)"
	_coop_box.visible = true
	_refresh_coop()


func _refresh_coop() -> void:
	if _coop_info == null or not Net.in_game:
		return
	var lines := []
	if Net.is_host and Net.web():
		lines.append("ROOM CODE:  %s" % Net.lan_code)
	elif Net.is_host:
		lines.append("JOIN CODE (same network):  %s" % Net.lan_code)
		if Net.internet_code != "":
			lines.append("JOIN CODE (internet):  %s" % Net.internet_code)
		elif Net.upnp_status != "":
			lines.append(Net.upnp_status)
	else:
		lines.append("Connected to the host (code %s)" % Net.lan_code)
	for id: int in Net.peers:
		var ms := Net.ping(id)
		var who := "Partner" if Net.party <= 2 else Net.name_of(id, true) + (" (host)" if id == 1 else "")
		lines.append("%s connected%s" % [who, "  -  ping %d ms" % ms if ms >= 0 else ""])
	if Net.peers.is_empty():
		lines.append("The others have left. You're on your own.")
	_coop_info.text = "\n".join(lines)


func subtitle(text: String, seconds := 3.5) -> void:
	_subtitle.text = text
	_sub_t = seconds


func _resume() -> void:
	if not Net.in_game:
		await Portal.resume_break()
	set_paused(false)


## Out of days, on a portal: give up, or watch an ad for one more day.
## Both choices look the same.
func offer_day() -> bool:
	var box := _panel()
	_label(44, HORIZONTAL_ALIGNMENT_CENTER, box).text = "THAT WAS YOUR LAST DAY"
	_label(20, HORIZONTAL_ALIGNMENT_CENTER, box).text = "You can end it here, or watch a video ad and wake up for one more day."
	var choice := [-1]
	for i in 2:
		var b := _button(["End it here", "Watch an ad: one more day"][i], box, func(): choice[0] = i)
		b.custom_minimum_size = Vector2(420, 60)
		b.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		if i == 1:
			b.icon = _video_icon()
	box.get_parent().visible = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	while choice[0] < 0:
		await get_tree().process_frame
	if not GameState.touch_mode:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	box.get_parent().queue_free()
	return choice[0] == 1


## A little screen with a play sign.
func _video_icon() -> ImageTexture:
	var img := Image.create(34, 24, false, Image.FORMAT_RGBA8)
	img.fill_rect(Rect2i(0, 0, 34, 24), Color.WHITE)
	img.fill_rect(Rect2i(3, 3, 28, 18), Color(0, 0, 0, 0))
	for x in 12:
		var half := roundi((12 - x) * 0.5)
		img.fill_rect(Rect2i(12 + x, 12 - half, 1, half * 2), Color.WHITE)
	return ImageTexture.create_from_image(img)


func set_paused(p: bool) -> void:
	if ended:
		return
	paused = p
	if Net.in_game:
		# Co-op: the game goes on (the others are still out there): the
		# menu just takes your hands off the controls.
		player.menu_open = p
		_refresh_coop()
	else:
		get_tree().paused = p
	_pause_panel.visible = p
	if touch:
		touch.release_all()
		touch.visible = not p
	if p:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	elif not GameState.touch_mode:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func show_end(won: bool, ending: String) -> void:
	Sfx.stop_music()
	ended = true
	hide_card()
	if touch:
		touch.release_all()
		touch.visible = false
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	if won:
		var info: Array = ENDINGS.get(ending, ["ESCAPED", ""])
		_end_title.text = info[0]
		_end_title.add_theme_color_override("font_color", Color(0.9, 0.85, 0.6))
		_end_text.text = "%s\n\nSurvived until day %d of %d (%s)." % [info[1], GameState.day, GameState.MAX_DAYS, GameState.DIFFICULTY_NAMES[GameState.difficulty]]
	elif ending == "fate_doom":
		_end_title.text = "EATEN"
		_end_title.add_theme_color_override("font_color", Color(0.85, 0.1, 0.08))
		_end_text.text = "The leaf turned black in your hand. You never heard him coming.\nHe eats anything that moves, breathes or lives. Tonight, that was you.\n\nGAME OVER"
	else:
		_end_title.text = "THE BLACK TAKES YOU"
		_end_title.add_theme_color_override("font_color", Color(0.85, 0.1, 0.08))
		_end_text.text = "Five days. Five chances. The fire is lit, and the Caveman is humming.\n\nGAME OVER"
	_end_panel.visible = true
	_fade.color.a = 0.0


# --- per frame -------------------------------------------------------------

func _process(delta: float) -> void:
	_sub_t -= delta
	_subtitle.modulate.a = clampf(_sub_t * 2.0, 0.0, 1.0)
	if Input.is_action_just_pressed("pause") and not ended and player and (not player.input_locked or (Net.in_game and not paused)) and not Portal.in_ad:
		if paused:
			_resume()
		else:
			set_paused(true)
	if paused and _coop_box and _coop_box.visible:
		_coop_t -= delta
		if _coop_t <= 0.0:
			_coop_t = 1.0
			_refresh_coop()
	if player == null or paused:
		return

	_day.text = "DAY %d / %d" % [GameState.day, GameState.MAX_DAYS]
	var f := player.focus
	# No prompt while a card (a note you're reading, the day card) is up:
	# it would print over the card's text.
	var prompt := f.get_prompt(player) if f and not player.acting and not player.downed and not _card_text.visible else ""
	if prompt == "" and player.held == "flaregun" and not player.hidden_in:
		prompt = "Fire flare at him"
	if prompt == "" and player.held == "cells" and not player.hidden_in and not player.acting:
		prompt = "Put the batteries in the flashlight"
	if prompt != "" and not GameState.touch_mode:
		prompt = "[E]  " + prompt
	_prompt.text = prompt
	_crosshair.color = Color(1, 0.85, 0.4, 0.9) if f else Color(1, 1, 1, 0.45)
	_stamina.visible = player.stamina < 0.99
	if chalk_box:
		chalk_box.visible = player.chalk.available()
		chalk_box.selected = player.chalk.in_hand()
	_stamina.scale.x = player.stamina
	_stamina.pivot_offset = Vector2(_stamina.size.x / 2.0, 0)
	if _battery.visible:
		var b := player.battery
		_battery_fill.size.x = 106.0 * b
		_battery_fill.color = Color(0.85, 0.15, 0.1) if b < 0.2 else (Color(0.9, 0.75, 0.2) if b < 0.5 else Color(0.55, 0.85, 0.35))
		_battery_fill.modulate.a = 1.0 if b >= 0.2 or fmod(Time.get_ticks_msec() / 400.0, 2.0) < 1.4 else 0.3
		_battery_label.text = "LIGHT %d%%" % roundi(b * 100.0) if b > 0.0 else "DEAD"

	_msg_t -= delta
	_msg.modulate.a = clampf(_msg_t, 0.0, 1.0)

	var seq_text := ""
	for s: EscapeStation in get_tree().get_nodes_in_group("stations"):
		if s.seq_active:
			seq_text = s.sequence_text()
	_seq.text = seq_text

	_update_danger(delta)


## Fear when he is near: a red vignette and a heartbeat that speeds up as he
## gets closer, and the hearts thump with it. It switches on under FEAR_ON
## metres and only off again past FEAR_OFF, so standing at the edge doesn't
## make it flicker; the strength itself is smoothed too.
const FEAR_ON := 16.0
const FEAR_OFF := 21.0
var afraid := false
var _danger := 0.0


## The picture tears into static for `seconds`, fading out from `amount`.
func shock(amount: float, seconds: float) -> void:
	_shock = maxf(_shock, amount)
	var tw := create_tween()
	tw.tween_property(self, "_shock", 0.0, seconds).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)


func _update_danger(delta: float) -> void:
	_vignette_mat.set_shader_parameter("shock", clampf(_shock + _danger * 0.06, 0.0, 1.0))
	if caveman == null or player.input_locked and not player.knocked_down:
		_vignette_mat.set_shader_parameter("intensity", 0.45)
		Sfx.set_tension(0.0, false)
		return
	var d := caveman.global_position.distance_to(player.global_position)
	var chasing := caveman.state == Caveman.State.CHASE
	if not afraid and (d < FEAR_ON or chasing):
		afraid = true
	elif afraid and d > FEAR_OFF and not chasing:
		afraid = false
		if survival:
			survival.calm()
	var target := 0.0
	if afraid:
		target = clampf(1.0 - (d - 3.0) / (FEAR_OFF - 3.0), 0.15, 1.0)
		if chasing:
			target = maxf(target, 0.75)
		if caveman.state == Caveman.State.STUNNED:
			target *= 0.3
	_danger = move_toward(_danger, target, delta * 0.8)
	Sfx.set_tension(_danger, chasing and caveman.enabled)
	_vignette_mat.set_shader_parameter("intensity", 0.45 + _danger * 0.45)
	_vignette_mat.set_shader_parameter("tint", Color(0, 0, 0).lerp(Color(0.45, 0.0, 0.0), _danger))
	if afraid:
		_heart_t -= delta
		if _heart_t <= 0.0:
			_heart_t = lerpf(1.2, 0.4, _danger)
			Sfx.play("heartbeat", lerpf(-14.0, -1.0, _danger))
			if survival:
				survival.beat(_danger)
	else:
		_heart_t = 0.0


func _on_message(text: String) -> void:
	_msg.text = text
	_msg_t = 3.5


func _refresh_held() -> void:
	var lines := []
	if player.held != "":
		var hint := "" if GameState.touch_mode else ("   [1] put away" if player.held == "chalk" else "   [G] drop")
		lines.append("Holding: %s%s" % [GameState.item_name(player.held), hint])
	if GameState.two_hands:
		var swap := "" if GameState.touch_mode else "   [Tab] swap"
		lines.append("Satchel: %s%s" % [GameState.item_name(player.pocket) if player.pocket != "" else "empty", swap])
	_held.text = "\n".join(lines)


func _refresh_journal() -> void:
	var lines := []
	for route: String in GameState.ROUTES:
		var c := GameState.route_count(route)
		var st := GameState.next_step(route)
		var tail := "READY"
		if not st.is_empty():
			tail = "next: " + GameState.item_name(st.item) + (" (on the %s)" % st.at if st.has("at") else "")
		lines.append("%s  %d/%d   %s" % [GameState.ROUTES[route].name, c[0], c[1], tail])
	_journal.text = "\n".join(lines)
