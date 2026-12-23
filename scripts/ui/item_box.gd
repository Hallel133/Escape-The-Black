class_name ItemBox
extends Control
## A fixed box on the HUD for an item that has its own place (the chalk):
## it is always there, with the key that takes it out; lit while it is in
## your hand.

const SIZE := Vector2(64, 64)

var selected := false:
	set(v):
		if v != selected:
			selected = v
			queue_redraw()
var _item := ""
var _key := ""


func setup(item: String, key: String) -> ItemBox:
	_item = item
	_key = key
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	custom_minimum_size = SIZE
	size = SIZE
	visible = false
	return self


func _draw() -> void:
	var font := ThemeDB.fallback_font
	var r := Rect2(Vector2.ZERO, SIZE)
	draw_rect(r, Color(0.03, 0.035, 0.03, 0.72))
	draw_rect(r, Color(0.95, 0.85, 0.5, 0.95) if selected else Color(0.5, 0.52, 0.46, 0.7), false, 3.0 if selected else 1.5)
	# The stick of chalk (it leaves the box while it is in your hand).
	var a := 0.22 if selected else 1.0
	draw_set_transform(SIZE * 0.5 + Vector2(2, -2), -0.7)
	draw_rect(Rect2(-20, -5, 36, 10), Color(0.92, 0.91, 0.85, a))
	draw_rect(Rect2(-20, 2, 36, 3), Color(0.7, 0.69, 0.63, a))
	draw_colored_polygon(PackedVector2Array([Vector2(16, -5), Vector2(22, -1), Vector2(16, 5)]), Color(0.98, 0.97, 0.93, a))
	draw_set_transform(Vector2.ZERO)
	if not GameState.touch_mode:
		draw_string(font, Vector2(6, 16), _key, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color(0.9, 0.88, 0.75))
	var label := GameState.item_name(_item)
	draw_string_outline(font, Vector2(SIZE.x + 8, 38), label, HORIZONTAL_ALIGNMENT_LEFT, -1, 15, 5, Color(0, 0, 0, 0.9))
	draw_string(font, Vector2(SIZE.x + 8, 38), label, HORIZONTAL_ALIGNMENT_LEFT, -1, 15, Color(0.95, 0.88, 0.65) if selected else Color(0.8, 0.8, 0.74))
