class_name RescueMarker
extends Control
## Co-op on EASY and NORMAL: where the ones who are down lie. A mark on the
## screen with the distance leads you there; within NEAR metres it goes
## away and you have to look for them yourself. If they are down in the
## sewer (or up on the island while you are down there), it leads to the
## nearest way in or out.

const NEAR := 10.0
const EDGE := 70.0
const RED := Color(0.95, 0.27, 0.2)

var player: Player
var island: Island
var _who: Array[RemotePlayer] = []
## What is on the screen now: [position, pointing direction (zero = it is
## right there), text]. (Tests read it.)
var marks: Array = []


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func show_for(who: Array[RemotePlayer]) -> void:
	_who = who


func _process(_delta: float) -> void:
	var before := marks.size()
	marks.clear()
	if player and island:
		for r in _who:
			if is_instance_valid(r) and not r.is_queued_for_deletion():
				_mark(r)
	if before > 0 or not marks.is_empty():
		queue_redraw()


func _mark(r: RemotePlayer) -> void:
	var me := player.global_position
	var goal := r.global_position
	var text := ""
	var here := island.level_of(me)
	var there := island.level_of(goal)
	if here != there:
		goal = _way(me, here, there)
		text = "  -  " + ["up on the island", "down in the sewer", "on the other island"][there]
	var d := me.distance_to(goal)
	if d < NEAR:
		return
	if GameState.party() > 2:
		text = "%s  " % Net.name_of(r.peer_id, true) + "%d m" % roundi(d) + text
	else:
		text = "%d m" % roundi(d) + text
	_place(goal + Vector3(0, 0.7, 0), text)


## The way towards another level: the nearest shaft (the far island is
## reached through the sewer's own exit).
func _way(me: Vector3, here: int, there: int) -> Vector3:
	var ug := island.underground
	if here == 2 or (here == 1 and there == 2):
		return ug.shafts["exit"].foot if here == 1 else (island.shaft_exits["exit"] as Node3D).global_position
	var best := me
	var best_d := INF
	for k: String in ug.shafts:
		if k == "exit" or not island.shaft_exits.has(k):
			continue
		var p: Vector3 = ug.shafts[k].foot if here == 1 else (island.shaft_exits[k] as Node3D).global_position
		if me.distance_to(p) < best_d:
			best_d = me.distance_to(p)
			best = p
	return best


## On the screen, or at its edge if it is out of view.
func _place(at: Vector3, text: String) -> void:
	var cam := player.camera
	var local := cam.global_transform.affine_inverse() * at
	var middle := size * 0.5
	var box := Rect2(Vector2.ONE * EDGE, size - Vector2.ONE * EDGE * 2.0)
	if local.z < -0.1:
		var p := cam.unproject_position(at) * size / cam.get_viewport().get_visible_rect().size
		if box.has_point(p):
			marks.append([p, Vector2.ZERO, text])
			return
	var dir := Vector2(local.x, -local.y * (1.0 if local.z < 0.0 else 0.3))
	if dir.length() < 0.01:
		dir = Vector2.DOWN
	dir = dir.normalized()
	if local.z > 0.0 and absf(dir.x) < 0.3:
		dir = Vector2(0.3 if dir.x >= 0.0 else -0.3, 1.0).normalized()  # behind you
	var half := box.size * 0.5
	var k := minf(half.x / maxf(absf(dir.x), 0.001), half.y / maxf(absf(dir.y), 0.001))
	marks.append([middle + dir * k, dir, text])


func _draw() -> void:
	var font := get_theme_default_font()
	for m: Array in marks:
		var p: Vector2 = m[0]
		var dir: Vector2 = m[1]
		if dir == Vector2.ZERO:
			var s := 11.0
			var rhomb := PackedVector2Array([p + Vector2(0, -s), p + Vector2(s, 0), p + Vector2(0, s), p + Vector2(-s, 0)])
			draw_colored_polygon(rhomb, RED)
			rhomb.append(rhomb[0])
			draw_polyline(rhomb, Color.BLACK, 2.0, true)
		else:
			var side := dir.orthogonal()
			draw_colored_polygon(PackedVector2Array([p + dir * 18.0, p + side * 11.0 - dir * 6.0, p - side * 11.0 - dir * 6.0]), RED)
		var w := font.get_string_size(m[2], HORIZONTAL_ALIGNMENT_LEFT, -1, 18).x
		var at := Vector2(clampf(p.x - w * 0.5, 12.0, size.x - w - 12.0), p.y + (38.0 if p.y < size.y - 60.0 else -26.0))
		draw_string_outline(font, at, m[2], HORIZONTAL_ALIGNMENT_LEFT, -1, 18, 6, Color.BLACK)
		draw_string(font, at, m[2], HORIZONTAL_ALIGNMENT_LEFT, -1, 18, Color(1.0, 0.8, 0.75))
