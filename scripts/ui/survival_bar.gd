class_name SurvivalBar
extends Control
## Five hearts and the hunger bar, drawn with the HUD art in assets/ui
## (cut out of the reference image by tools/ui/slice_ui.py).
## Everything is laid out in source-image pixels and scaled down as a whole.

const UI := "res://assets/ui/"
## From assets/ui/ui_layout.json.
const HEART_SIZE := Vector2(150, 194)
const FRAME_SIZE := Vector2(931, 262)
const FILL_OFFSET := Vector2(249, 124)
const FILL_SIZE := Vector2(617, 42)
const HEART_GAP := 14.0
const SCALE := 0.24

var _hearts: Array[TextureRect] = []
var _hearts_box: Control
var _hunger: TextureProgressBar
var _frame: TextureRect
var _tex := {}
var _flash := 0.0
var _shake := 0.0
## Fear: each heartbeat (from the HUD) kicks the hearts; it decays between beats.
var _pulse := 0.0
var _fear := 0.0
var _shown := []
var _t := 0.0


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	scale = Vector2.ONE * SCALE
	for k in ["heart_full", "heart_q3", "heart_half", "heart_q1", "heart_empty", "hunger_frame", "hunger_fill"]:
		_tex[k] = load(UI + k + ".png")
	_hearts_box = Control.new()
	_hearts_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_hearts_box)
	for i in GameState.MAX_HEALTH / 2:
		var h := TextureRect.new()
		h.texture = _tex.heart_full
		h.size = HEART_SIZE
		h.position = Vector2(i * (HEART_SIZE.x + HEART_GAP), 0)
		h.pivot_offset = HEART_SIZE / 2.0
		h.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_hearts_box.add_child(h)
		_hearts.append(h)
	# The frame's channel is solid dark wood; the red fill is drawn over it.
	var y := HEART_SIZE.y + 6.0
	_frame = TextureRect.new()
	_frame.texture = _tex.hunger_frame
	_frame.size = FRAME_SIZE
	_frame.position = Vector2(0, y)
	_frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_frame)
	_hunger = TextureProgressBar.new()
	_hunger.texture_progress = _tex.hunger_fill
	_hunger.fill_mode = TextureProgressBar.FILL_LEFT_TO_RIGHT
	_hunger.max_value = GameState.MAX_HUNGER
	_hunger.step = 0.1
	_hunger.position = Vector2(0, y) + FILL_OFFSET
	_hunger.size = FILL_SIZE
	_hunger.nine_patch_stretch = true
	_hunger.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_hunger)
	custom_minimum_size = Vector2(FRAME_SIZE.x, y + FRAME_SIZE.y) * SCALE
	GameState.health_changed.connect(_on_health)
	refresh()


func _exit_tree() -> void:
	if GameState.health_changed.is_connected(_on_health):
		GameState.health_changed.disconnect(_on_health)


## Health is in quarter hearts: four per heart.
func _heart_tex(i: int, health: int) -> Texture2D:
	var v := health - i * 4
	if v >= 4:
		return _tex.heart_full
	return [_tex.heart_empty, _tex.heart_q1, _tex.heart_half, _tex.heart_q3][maxi(v, 0)]


func refresh() -> void:
	for i in _hearts.size():
		_hearts[i].texture = _heart_tex(i, GameState.health)
	_hunger.value = GameState.hunger


func _on_health(value: int, change: int) -> void:
	if change < 0:
		# The lost part of each heart breaks away: the old heart drops, swells and fades.
		var before := value - change
		for i in _hearts.size():
			var old := _heart_tex(i, before)
			if old != _heart_tex(i, value):
				_drain(i, old)
		_flash = 1.0
		_shake = 0.35
		Sfx.play("hurt", -5.0, randf_range(0.95, 1.08))
	elif change > 0:
		_flash = -0.6
	refresh()


func _drain(i: int, old: Texture2D) -> void:
	var ghost := TextureRect.new()
	ghost.texture = old
	ghost.size = HEART_SIZE
	ghost.position = _hearts[i].position
	ghost.pivot_offset = HEART_SIZE / 2.0
	ghost.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ghost.modulate = Color(1.6, 0.5, 0.5, 1.0)
	_hearts_box.add_child(ghost)
	var tw := ghost.create_tween().set_parallel(true)
	tw.tween_property(ghost, "position:y", ghost.position.y + 70.0, 0.7).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tw.tween_property(ghost, "scale", Vector2.ONE * 1.3, 0.7)
	tw.tween_property(ghost, "modulate:a", 0.0, 0.7)
	tw.chain().tween_callback(ghost.queue_free)


## One heartbeat of fear (the HUD calls this in time with the heartbeat
## sound). `strength` 0..1 grows as he gets closer.
func beat(strength: float) -> void:
	_pulse = 1.0
	_fear = strength


func calm() -> void:
	_fear = 0.0


func _process(delta: float) -> void:
	_t += delta
	_hunger.value = GameState.hunger
	# Hunger bar pulses when you are starving.
	var low := GameState.hunger < 25.0
	_frame.modulate = Color(1, 1, 1) if not low else Color(1, 0.75 + 0.25 * sin(_t * 6.0), 0.75 + 0.25 * sin(_t * 6.0))
	# Fear: the hearts thump with each heartbeat and blush red.
	_pulse = maxf(0.0, _pulse - delta * 5.0)
	var thump := _pulse * _pulse * (0.06 + 0.12 * _fear)
	# Damage: hearts flash white-red and shake; healing: a soft green pulse.
	if _flash > 0.0:
		_flash = maxf(0.0, _flash - delta * 2.5)
		_hearts_box.modulate = Color(1.0 + _flash * 2.0, 1.0 - _flash * 0.4, 1.0 - _flash * 0.4)
	elif _flash < 0.0:
		_flash = minf(0.0, _flash + delta * 1.5)
		_hearts_box.modulate = Color(1.0 + _flash * 0.4, 1.0, 1.0 + _flash * 0.4)
	else:
		_hearts_box.modulate = Color(1.0, 1.0 - _fear * 0.25 * _pulse, 1.0 - _fear * 0.25 * _pulse)
	if _shake > 0.0:
		_shake = maxf(0.0, _shake - delta)
		_hearts_box.position = Vector2(randf_range(-1, 1), randf_range(-1, 1)) * _shake * 60.0
	else:
		_hearts_box.position = Vector2.ZERO
	# The last heart beats when you are close to fainting.
	for i in _hearts.size():
		var weak := GameState.health <= 4 and i == 0
		_hearts[i].scale = Vector2.ONE * (1.0 + thump + (0.08 * maxf(0.0, sin(_t * 7.0)) if weak else 0.0))
