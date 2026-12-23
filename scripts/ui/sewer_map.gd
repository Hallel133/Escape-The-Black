class_name SewerMap
extends Control
## The map of the sewer (EASY and NORMAL, only while you are down there).
## It starts empty and shows nothing but the tiles somebody has walked
## through (SewerMarks), where you are and which way you face - and the
## chalk: not symbols, the very lines that are on the walls. A line on a
## wall is folded outwards from it, the way you see it standing in front of
## it; a line on the floor lies where it is.
##
## A small piece around you is always in the corner; M opens all of it that you know.

## Pixels per tile in the drawing; the small map is scaled down from it.
const PX := 40.0
const SMALL := Rect2(22, 160, 264, 164)
const SMALL_SCALE := 0.68
## The open map moves in on what you know so far, up to this close.
const BIG_SCALE := 2.4
## How far up the wall counts on the map (1 = as far as along it): below 1,
## so that lines on both faces of one wall don't run into each other.
const FOLD := 0.65
const FLOOR := Color(0.2, 0.23, 0.19)
const WALL := Color(0.56, 0.6, 0.48)
const CHALK := Color(0.97, 0.96, 0.9)

var underground: Underground
var marks: SewerMarks
var player: Player
var big := false

var _clip: Control
var _paper: Node2D
var _tiles: Tiles
var _lines := {}
var _you: Node2D
var _label: Label
## The tiles known so far, in map pixels.
var _known := Rect2()


func setup(ug: Underground, p: Player) -> SewerMap:
	underground = ug
	marks = ug.marks
	player = p
	name = "SewerMap"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false
	_clip = Control.new()
	_clip.clip_contents = true
	_clip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_clip)
	_paper = Node2D.new()
	_clip.add_child(_paper)
	_tiles = Tiles.new()
	_tiles.map = self
	_paper.add_child(_tiles)
	_you = You.new()
	_paper.add_child(_you)
	_label = Label.new()
	_label.add_theme_font_size_override("font_size", 13)
	_label.add_theme_color_override("font_color", Color(0.75, 0.78, 0.66))
	_label.position = Vector2(8, 3)
	add_child(_label)
	marks.explored_changed.connect(_on_explored)
	marks.stroke_changed.connect(_on_stroke)
	for id: String in marks.strokes:
		_on_stroke(id)
	_on_explored()
	_layout()
	return self


## A place in the sewer, in map pixels.
static func to_map(p: Vector3) -> Vector2:
	return Vector2((p.x - Underground.ORIGIN.x) / Underground.TILE + 1.0, (p.z - Underground.ORIGIN.z) / Underground.TILE + 1.0) * PX


func set_big(on: bool) -> void:
	big = on
	_layout()


func _process(_delta: float) -> void:
	var here := underground.contains(player.global_position)
	if here != visible:
		visible = here
		big = false
		_layout()
	if not here:
		return
	if Input.is_action_just_pressed("map") and not player.menu_open and not get_tree().paused:
		set_big(not big)
	var at := to_map(player.global_position)
	_you.position = at
	_you.rotation = -player.rotation.y
	if big:
		_layout()
	else:
		_paper.position = _clip.size * 0.5 - at * SMALL_SCALE


func _layout() -> void:
	var r := SMALL
	var k := SMALL_SCALE
	if big:
		var screen := get_viewport_rect().size if is_inside_tree() else Vector2(1280, 720)
		r = Rect2(Vector2(40, 40), screen - Vector2(80, 80))
		var show := _known.grow(PX * 1.2)
		k = clampf(minf(r.size.x / show.size.x, r.size.y / show.size.y), 0.5, BIG_SCALE)
		_paper.position = r.size * 0.5 - show.get_center() * k
	if r == Rect2(position, size) and _paper.scale.x == k:
		return
	position = r.position
	size = r.size
	_clip.size = r.size
	_paper.scale = Vector2.ONE * k
	_you.scale = Vector2.ONE * ((0.9 if big else 0.62) / k)
	# The pen is as thick on the small map as on the big one.
	for id: String in _lines:
		_lines[id].pen = 1.7 / k
		_lines[id].queue_redraw()
	# Over everything else on the HUD when it is open.
	z_index = 5 if big else 0
	_label.text = "SEWER" if GameState.touch_mode else ("SEWER   [M] close" if big else "SEWER   [M]")
	queue_redraw()


func _draw() -> void:
	var r := Rect2(Vector2.ZERO, size)
	draw_rect(r, Color(0.035, 0.042, 0.035, 0.93 if big else 0.75))
	draw_rect(r, Color(0.42, 0.45, 0.36, 0.8), false, 2.0)


func _on_explored() -> void:
	_known = Rect2()
	for i in marks.seen.size():
		if marks.seen[i] == 1:
			var t := Rect2(Vector2(i % Underground.W + 1, i / Underground.W + 1) * PX, Vector2(PX, PX))
			_known = t if _known.size == Vector2.ZERO else _known.merge(t)
	_tiles.queue_redraw()
	# Lines on tiles that were still hidden come out now.
	for id: String in _lines:
		if _lines[id].veiled:
			_lines[id].queue_redraw()


func _on_stroke(id: String) -> void:
	if not _lines.has(id):
		var l := ChalkLine.new()
		l.marks = marks
		l.id = id
		l.pen = 1.7 / _paper.scale.x
		_paper.add_child(l)
		_paper.move_child(_you, -1)
		_lines[id] = l
	_lines[id].queue_redraw()


## Where a chalk point lies on the map: [pixels, tile].
static func chalk_point(p: Vector3, n: Vector3) -> Array:
	var tile := SewerMarks.tile_of(p + n * 0.12)
	var at := to_map(p)
	if absf(n.x) > 0.5 or absf(n.z) > 0.5:
		var up := (p.y - Underground.Y) / Underground.TILE * FOLD * PX
		var corner := Vector2(tile.x + 1, tile.y + 1) * PX
		if absf(n.x) > absf(n.z):
			at.x = corner.x - up if n.x > 0.0 else corner.x + PX + up
		else:
			at.y = corner.y - up if n.z > 0.0 else corner.y + PX + up
	return [at, tile]


## The tunnels: floor and walls of the tiles you know. Where a tunnel goes
## on into a tile you haven't been in there is just a gap in the wall.
class Tiles extends Node2D:
	var map: SewerMap

	func _draw() -> void:
		var ug := map.underground
		for z in Underground.D:
			for x in Underground.W:
				if not map.marks.is_seen(x, z):
					continue
				var o := Vector2(x + 1, z + 1) * PX
				draw_rect(Rect2(o, Vector2(PX, PX)), FLOOR)
				for w: Array in [[0, -1, Vector2(0, 0), Vector2(1, 0)], [0, 1, Vector2(0, 1), Vector2(1, 1)], [-1, 0, Vector2(0, 0), Vector2(0, 1)], [1, 0, Vector2(1, 0), Vector2(1, 1)]]:
					if not ug.is_open(x + w[0], z + w[1]):
						draw_line(o + w[2] * PX, o + w[3] * PX, WALL, 3.0)
		# The rungs up, once you have been at them.
		for shaft: String in ug.shafts:
			var c: Vector3 = ug.shafts[shaft].center
			var t := SewerMarks.tile_of(c)
			if map.marks.is_seen(t.x, t.y):
				var m := SewerMap.to_map(c)
				for sx: float in [-6.0, 6.0]:
					draw_line(m + Vector2(sx, -11), m + Vector2(sx, 11), WALL, 2.0)
				for i in 4:
					draw_line(m + Vector2(-6, -7.5 + i * 5.0), m + Vector2(6, -7.5 + i * 5.0), WALL, 2.0)


class ChalkLine extends Node2D:
	var marks: SewerMarks
	var id := ""
	var pen := 1.7
	## Part of it lies on a tile nobody has walked yet: not shown.
	var veiled := false

	func _draw() -> void:
		veiled = false
		if not marks.strokes.has(id):
			return
		var s: Dictionary = marks.strokes[id]
		for run: PackedVector2Array in runs(s.p, s.n):
			if run.size() == 1:
				draw_circle(run[0], pen * 0.7, CHALK)
			else:
				draw_polyline(run, CHALK, pen, true)

	## The line in map pixels, cut where the map has to cut it (round an
	## outside corner, on unknown tiles).
	func runs(p: PackedVector3Array, n: PackedVector3Array) -> Array:
		var out := []
		var run := PackedVector2Array()
		for i in p.size():
			var c := SewerMap.chalk_point(p[i], n[i])
			var known := marks.is_seen(c[1].x, c[1].y)
			if not known:
				veiled = true
			var jump := not run.is_empty() and run[-1].distance_to(c[0]) > PX * 0.25 and p[i].distance_to(p[i - 1]) < 0.1
			if (not known or jump) and not run.is_empty():
				out.append(run)
				run = PackedVector2Array()
			if known:
				run.append(c[0])
		if not run.is_empty():
			out.append(run)
		return out


class You extends Node2D:
	func _draw() -> void:
		var arrow := PackedVector2Array([Vector2(0, -13), Vector2(9, 10), Vector2(0, 5), Vector2(-9, 10)])
		draw_colored_polygon(arrow, Color(0.85, 0.16, 0.1))
		arrow.append(arrow[0])
		draw_polyline(arrow, Color(0.05, 0.02, 0.02), 1.5, true)
