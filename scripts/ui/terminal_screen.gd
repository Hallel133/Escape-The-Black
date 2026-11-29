class_name TerminalScreen
extends CanvasLayer
## The laptop in the box on the dead tree: an old green-screen terminal
## types out the last log of the people who were here before you, then the
## credits roll. Use / Esc / a tap skips ahead (first the typing, then the
## log, then the credits). When it closes the game carries on.

signal closed

const LOG := [
	"KESTREL SURVEY TEAM - FIELD TERMINAL 02",
	"BATTERY 3%   SIGNAL: NONE",
	"",
	"> open log.txt",
	"",
	"DAY 1.  Boat wrecked on the reef. Six of us made it ashore.",
	"DAY 3.  Found the hut. Found what was cooking over the fire.",
	"        We are not alone on the island.",
	"DAY 6.  He hums when he walks. When the humming stops, run.",
	"DAY 9.  Marta found the old sewer under the bunker. The tunnel",
	"        runs east, under the sea, to this island. He won't follow.",
	"DAY 14. Nothing grows here. Ana is gone. Tomas is gone.",
	"DAY 21. The dark is getting thicker every night. It isn't fog.",
	"        It's him. He is the black. The island is his larder.",
	"DAY 30. If anyone reads this: don't wait for help.",
	"        Get off the island. Any way you can.",
	"",
	"> _",
]

const CREDITS := """ESCAPE THE BLACK

version 1.1



CREATED BY
Hallel133


GAME DESIGN & STORY
Hallel133


PROGRAMMING, MODELS, TEXTURES & SOUND
built in code with Claude (Anthropic)


ENGINE
Godot Engine 4.4


3D MODELS
Blender (scripted)


NARRATION
Kokoro TTS


SCANNED TEXTURES & MODELS
Poly Haven, ambientCG (CC0)


RECORDED SOUNDS
OpenGameArt.org contributors (CC0):
jasinski, qubodup, Fantozzi,
independent.nu, and many more


INSPIRED BY
Granny - DVloper



Thanks for playing.

Now get off the island."""

var _bg: ColorRect
var _text: RichTextLabel
var _credits: Label
var _skip := false
var _stage := 0


func _ready() -> void:
	layer = 50
	process_mode = Node.PROCESS_MODE_ALWAYS
	_bg = ColorRect.new()
	_bg.color = Color(0.0, 0.025, 0.0)
	_bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(_bg)
	var crt := Shader.new()
	crt.code = """
shader_type canvas_item;
void fragment() {
	float scan = 0.85 + 0.15 * sin(UV.y * 900.0);
	float d = distance(UV, vec2(0.5));
	COLOR = vec4(0.0, 0.0, 0.0, clamp(smoothstep(0.35, 0.75, d) * 0.9 + (1.0 - scan) * 0.6, 0.0, 1.0));
}
"""
	_text = RichTextLabel.new()
	_text.set_anchors_preset(Control.PRESET_FULL_RECT)
	_text.offset_left = 80
	_text.offset_top = 60
	_text.offset_right = -80
	_text.offset_bottom = -60
	_text.bbcode_enabled = false
	_text.scroll_active = false
	_text.add_theme_color_override("default_color", Color(0.35, 1.0, 0.4))
	_text.add_theme_font_size_override("normal_font_size", 22)
	add_child(_text)
	_credits = Label.new()
	_credits.text = CREDITS
	_credits.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_credits.add_theme_font_size_override("font_size", 28)
	_credits.add_theme_color_override("font_color", Color(0.85, 0.85, 0.8))
	_credits.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_credits.offset_left = -400
	_credits.offset_right = 400
	_credits.visible = false
	add_child(_credits)
	var overlay := ColorRect.new()
	overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var m := ShaderMaterial.new()
	m.shader = crt
	overlay.material = m
	add_child(overlay)


func _input(event: InputEvent) -> void:
	var pressed: bool = (event is InputEventKey or event is InputEventMouseButton or event is InputEventScreenTouch) and event.is_pressed()
	if pressed and not (event is InputEventKey and event.echo):
		_skip = true
		get_viewport().set_input_as_handled()


## Shows the log and the credits; returns when the screen has closed.
func run(player: Player) -> void:
	var caveman := get_tree().get_first_node_in_group("caveman")
	var was_enabled: bool = caveman.enabled if caveman else false
	if caveman:
		caveman.enabled = false
	player.input_locked = true
	if not GameState.touch_mode:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	await _type_log()
	await _roll_credits()
	queue_free()
	player.input_locked = false
	if not GameState.touch_mode:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	if caveman:
		caveman.enabled = was_enabled
	closed.emit()


func _wait(seconds: float) -> void:
	var t := 0.0
	while t < seconds and not _skip:
		await get_tree().process_frame
		t += get_process_delta_time()


func _type_log() -> void:
	_skip = false
	# Typed at a steady 55 characters a second, however fast the frames come.
	var full := "\n".join(LOG)
	var shown := 0.0
	while shown < full.length() and not _skip:
		await get_tree().process_frame
		var before := int(shown)
		var ch := full[mini(before, full.length() - 1)]
		shown += get_process_delta_time() * (8.0 if ch == "\n" else 55.0)
		_text.text = full.substr(0, int(shown))
		if int(shown) != before and randf() < 0.5:
			Sfx.play("click", -22.0, randf_range(1.6, 2.2))
	_text.text = "\n".join(LOG)
	_skip = false
	await _wait(6.0)
	_skip = false


func _roll_credits() -> void:
	_text.visible = false
	_bg.color = Color(0.0, 0.0, 0.0)
	_credits.visible = true
	var h := get_viewport().get_visible_rect().size.y
	_credits.position.y = h
	var t := 0.0
	var length := 26.0
	var travel := h + _credits.get_combined_minimum_size().y + 40.0
	while t < length and not _skip:
		await get_tree().process_frame
		t += get_process_delta_time()
		_credits.position.y = h - travel * (t / length)
	_skip = false
