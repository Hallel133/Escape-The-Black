extends Node
## The sewer map and the chalk, played through in the real game scene.
##   godot --headless --path . res://tests/chalk_test.tscn
##   godot --headless --path . res://tests/chalk_test.tscn -- hard   (HARD and
##       NIGHTMARE: none of it is there)
## With a display and `-- shots <dir>` it also takes pictures.

var _failures := 0
var main: Node3D
var player: Player
var ug: Underground
var marks: SewerMarks
var shots := ""


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 1 and args[0] == "shots":
		shots = args[1]
		DirAccess.make_dir_recursive_absolute(shots)
	if args.has("hard"):
		await _without(GameState.Difficulty.HARD)
		await _without(GameState.Difficulty.NIGHTMARE)
	else:
		await _with()
	print("%s (%d failures)" % ["PASS" if _failures == 0 else "FAIL", _failures])
	get_tree().quit(0 if _failures == 0 else 1)


func check(ok: bool, what: String) -> void:
	print(("  ok   " if ok else "  FAIL ") + what)
	if not ok:
		_failures += 1


func frames(n: int) -> void:
	for i in n:
		await get_tree().physics_frame
		await get_tree().process_frame


func _start(difficulty: int) -> void:
	GameState.difficulty = difficulty
	GameState.skip_intro = true
	GameState.new_game()
	main = load("res://scenes/main.tscn").instantiate()
	add_child(main)
	await get_tree().create_timer(4.6).timeout
	player = main.player
	ug = main.island.underground
	marks = ug.marks
	main.caveman.enabled = false


func press(action: String) -> void:
	await get_tree().process_frame
	Input.action_press(action)
	await get_tree().process_frame
	await get_tree().physics_frame
	await get_tree().process_frame
	Input.action_release(action)
	await frames(2)


func mouse(down: bool) -> void:
	var e := InputEventMouseButton.new()
	e.button_index = MOUSE_BUTTON_LEFT
	e.pressed = down
	Input.parse_input_event(e)
	Input.flush_buffered_events()


func look_at_point(p: Vector3) -> Vector2:
	var d := p - player.camera.global_position
	return Vector2(atan2(-d.x, -d.z), atan2(d.y, Vector2(d.x, d.z).length()))


## Draws with the mouse: holds the button while the view follows `path`
## (points in the world), like a hand moving the mouse.
func draw(path: PackedVector3Array) -> void:
	var a := look_at_point(path[0])
	player.set_look(a.x, a.y)
	await get_tree().process_frame
	mouse(true)
	for i in path.size():
		if shots != "" and i % 4 != 0 and i != path.size() - 1:
			continue  # software rendering is slow: a faster hand
		var p := path[i]
		var l := look_at_point(p)
		player.set_look(l.x, l.y)
		await get_tree().process_frame
	mouse(false)
	await frames(2)


## A straight piece of tunnel: [tile centre, wall's direction].
func _wall() -> Array:
	for z in Underground.D:
		for x in range(2, Underground.COLS * 2):
			if ug.is_open(x, z) and ug.is_open(x - 1, z) and ug.is_open(x + 1, z) and not ug.is_open(x, z - 1) and not ug.is_open(x, z + 1) and x % 2 == 1:
				return [ug.tile_center(x, z), Vector3(0, 0, -1), Vector2i(x, z)]
	return []


func _last() -> Dictionary:
	return marks.strokes[marks.strokes.keys()[-1]] if not marks.strokes.is_empty() else {}


## How far the line turns altogether (radians, signed).
func _turning(p: PackedVector3Array, n: Vector3) -> float:
	var total := 0.0
	for i in range(1, p.size() - 1):
		total += (p[i] - p[i - 1]).signed_angle_to(p[i + 1] - p[i], n)
	return total


func shot(name: String) -> void:
	if shots == "":
		return
	await get_tree().create_timer(0.4).timeout
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(shots.path_join(name + ".png"))


func _with() -> void:
	await _start(GameState.Difficulty.NORMAL)
	var hud: Hud = main.hud
	print("Above ground")
	player.set_held("crowbar")
	await press("chalk")
	check(player.held == "crowbar" and not hud.sewer_map.visible and not hud.chalk_box.visible, "no chalk and no map outside the sewer")
	check(marks.seen_count() == 0, "the map is empty before you go down")

	print("Map")
	var w := _wall()
	var c: Vector3 = w[0]
	var t: Vector2i = w[2]
	player.teleport_to(c + Vector3(0, 0.15, 0))
	await frames(6)
	check(marks.seen_count() == 1 and marks.is_seen(t.x, t.y), "standing in one tile shows that tile and nothing else")
	check(hud.sewer_map.visible and hud.chalk_box.visible, "the map and the chalk's box come up in the sewer")
	player.set_look(-PI / 2, 0.0)
	Input.action_press("move_forward")
	await get_tree().create_timer(1.0).timeout
	Input.action_release("move_forward")
	var walked := SewerMarks.tile_of(player.global_position)
	var n := marks.seen_count()
	check(walked.x > t.x and marks.is_seen(t.x + 1, t.y) and n == walked.x - t.x + 1, "walking on adds the tiles you walk through (%d)" % n)
	player.set_look(0.0, 0.0)
	player.add_look(Vector2(3.0, 0.4))
	await frames(5)
	check(marks.seen_count() == n, "looking around adds nothing")
	var open := 0
	for z in Underground.D:
		for x in Underground.W:
			open += int(ug.is_open(x, z))
	check(n < open / 10, "the rest stays dark (%d of %d tiles known)" % [n, open])
	check(absf(hud.sewer_map._you.position.distance_to(SewerMap.to_map(player.global_position))) < 0.5 and is_equal_approx(hud.sewer_map._you.rotation, -player.rotation.y), "the arrow is where you are and points where you look")

	print("Chalk")
	player.teleport_to(c + Vector3(0, 0.15, 0.3))
	await frames(4)
	await press("chalk")
	check(player.held == "chalk" and player.held_model() != null, "the chalk comes out of its box into your hand")
	var wall := c + Vector3(0, 1.5, -Underground.TILE * 0.5)
	var ring := PackedVector3Array()
	for i in 61:
		var a := TAU * i / 60.0
		ring.append(wall + Vector3(cos(a) * 0.4, sin(a) * 0.4, 0))
	await draw(ring)
	var s := _last()
	check(marks.strokes.size() == 1 and s.p.size() > 20, "one stroke of the mouse is one line (%d points)" % s.get("p", []).size())
	if s.is_empty():
		return
	var off := 0.0
	var plane := 0.0
	for p: Vector3 in s.p:
		off = maxf(off, absf(Vector2(p.x - wall.x, p.y - wall.y).length() - 0.4))
		plane = maxf(plane, absf(p.z - wall.z))
	check(off < 0.03 and plane < 0.005, "it follows the hand: a circle is a circle (%.1f cm off at most), flat on the brick" % (off * 100.0))
	check(absf(absf(_turning(s.p, s.n[0])) - TAU) < 0.8, "it turns all the way round")
	var verts := 0
	for mi: MeshInstance3D in s.node.get_children():
		verts += mi.mesh.surface_get_array_len(0) if mi.mesh.get_surface_count() > 0 else 0
	check(verts > 80, "it is really there on the wall (%d vertices)" % verts)
	# A free scribble: loops, curves, sharp turns; then two separate lines.
	var scribble := PackedVector3Array()
	for i in 90:
		var k := i / 89.0
		scribble.append(wall + Vector3(-1.3 + k * 1.0 + sin(k * 25.0) * 0.12, -0.7 + cos(k * 19.0) * 0.18, 0))
	await draw(scribble)
	await draw(PackedVector3Array([wall + Vector3(0.7, 0.3, 0), wall + Vector3(0.9, 0.0, 0), wall + Vector3(1.1, -0.3, 0)]))
	await draw(PackedVector3Array([wall + Vector3(1.1, 0.3, 0), wall + Vector3(0.9, 0.0, 0), wall + Vector3(0.7, -0.3, 0)]))
	check(marks.strokes.size() == 4, "lifting the chalk starts a new line; nothing joins up by itself")
	# From the wall down onto the floor in one line.
	var x := c.x + 0.4
	var down := PackedVector3Array()
	for i in 31:
		down.append(Vector3(x, c.y + 0.6 - i * 0.02, c.z - 1.5))
	for i in 25:
		down.append(Vector3(x, c.y, c.z - 1.5 + i * 0.012))
	var before := marks.strokes.size()
	await draw(down)
	for id: String in marks.strokes.keys().slice(before):
		var q: Dictionary = marks.strokes[id]
		print("       piece from %s (%s) to %s (%s)" % [q.p[0] - c, q.n[0], q.p[-1] - c, q.n[-1]])
	var on_wall := false
	var on_floor := false
	for id: String in marks.strokes.keys().slice(before):
		for v: Vector3 in marks.strokes[id].n:
			on_wall = on_wall or absf(v.z) > 0.9
			on_floor = on_floor or v.y > 0.9
	check(on_wall and on_floor and marks.strokes.size() == before + 1, "one line runs from the wall on over the floor")
	await shot("wall")
	player.set_look(0.3, 0.0)
	await shot("wall_far")

	print("The same on the map")
	var line: SewerMap.ChalkLine = hud.sewer_map._lines[marks.strokes.keys()[0]]
	var runs := line.runs(s.p, s.n)
	var box := Rect2(runs[0][0], Vector2.ZERO)
	for p in runs[0]:
		box = box.expand(p)
	var want := 0.8 / Underground.TILE * SewerMap.PX
	check(hud.sewer_map._lines.size() == marks.strokes.size() and runs.size() == 1 and runs[0].size() == s.p.size(), "every line is on the map, point for point")
	check(absf(box.size.x - want) < 1.0 and absf(box.size.y - want * SewerMap.FOLD) < 1.0 and absf(box.get_center().x - SewerMap.to_map(wall).x) < 1.0, "in the right place and shape")
	await press("map")
	check(hud.sewer_map.big, "M opens the whole map")
	await shot("map")
	await press("map")
	if shots != "":
		# A wander through the maze, to see a map with something on it.
		for z in range(0, 9):
			for mx in range(0, 12):
				marks.explore(mx, z)
		await press("map")
		await shot("map_more")
		return
	# A line on a tile nobody has walked: not on the map until somebody does.
	var hidden_at := Vector2i(-1, -1)
	for z in Underground.D:
		for hx in Underground.COLS * 2:
			if ug.is_open(hx, z) and not ug.is_open(hx, z - 1) and not marks.is_seen(hx, z):
				hidden_at = Vector2i(hx, z)
	var hp := ug.tile_center(hidden_at.x, hidden_at.y) + Vector3(0, 1.4, -1.5)
	marks.put("other-1", SewerMarks.pack(PackedVector3Array([hp, hp + Vector3(0.5, 0.2, 0)]), PackedVector3Array([Vector3.BACK, Vector3.BACK])))
	var hl: SewerMap.ChalkLine = hud.sewer_map._lines["other-1"]
	var hs: Dictionary = marks.strokes["other-1"]
	check(hl.runs(hs.p, hs.n).is_empty(), "chalk on an unknown tile gives nothing away")
	marks.explore(hidden_at.x, hidden_at.y)
	check(hl.runs(hs.p, hs.n).size() == 1, "and shows once somebody has been there")
	marks.put("other-1", marks.packed("other-1"))
	check(marks.strokes.size() == before + 2, "the same line twice is still one line")
	check(SewerMarks.unpack(PackedByteArray([1, 2, 3])).is_empty(), "broken data from the network is thrown away")

	print("Items")
	await press("drop")
	check(player.held == "crowbar" and main.island.count_items("chalk") == 0, "dropping the chalk puts it back in its box, your crowbar is back in your hand")
	await press("chalk")
	var bars: int = main.island.count_items("crowbar")
	var pick: Pickup = main.island.spawn_pickup("rope", player.global_position)
	player.take_item(pick)
	await frames(2)
	check(player.held == "rope" and main.island.count_items("crowbar") == bars + 1, "taking something with the chalk out swaps as always")
	await press("chalk")
	var count := marks.strokes.size()
	var known := marks.seen_count()

	print("Leaving and coming back")
	player.teleport_to(main.island.wreck_spawn + Vector3(0, 0.1, 0))
	await frames(6)
	check(player.held == "rope" and not hud.sewer_map.visible and not hud.chalk_box.visible, "leaving the sewer puts the chalk away")
	mouse(true)
	await frames(4)
	mouse(false)
	check(marks.strokes.size() == count, "nothing can be drawn up here")
	player.teleport_to(c + Vector3(0, 0.15, 0.3))
	await frames(6)
	check(marks.strokes.size() == count and marks.seen_count() == known and hud.sewer_map._lines.size() == count and is_instance_valid(s.node) and s.node.is_visible_in_tree(), "back down: every line and the whole map are still there")
	check(hud.chalk_box.visible, "and the chalk is in its box")
	await press("chalk")
	main.play_endings = false
	await main._lose_day(true)
	check(GameState.day == 2 and marks.strokes.size() == count and marks.seen_count() == known and player.held == "" and main.island.count_items("chalk") == 0 and main.island.count_items("rope") >= 1, "losing a day keeps the map and the chalk; what you held lies where you fell")

	print("Touch")
	GameState.touch_mode = true
	var touch := TouchControls.new()
	touch.player = player
	hud.add_touch(touch)
	player.teleport_to(c + Vector3(0, 0.15, 0.3))
	player.set_look(0.0, 0.0)
	await frames(6)
	await press("chalk")
	var size := get_viewport().get_visible_rect().size
	var yaw := player.rotation.y
	_finger(true, size * Vector2(0.45, 0.4))
	for i in 20:
		var e := InputEventScreenDrag.new()
		e.index = 0
		e.position = size * Vector2(0.45 + i * 0.008, 0.4 + sin(i * 0.5) * 0.05)
		touch._on_drag(e)
		await get_tree().process_frame
	_finger(false, size * 0.5)
	await frames(2)
	check(marks.strokes.size() == count + 1 and _last().p.size() > 8 and is_equal_approx(player.rotation.y, yaw), "a finger draws right where it touches, the view stays still")
	await press("chalk_draw")
	_finger(true, size * Vector2(0.7, 0.4))
	var e2 := InputEventScreenDrag.new()
	e2.index = 0
	e2.position = size * Vector2(0.75, 0.4)
	touch._on_drag(e2)
	_finger(false, size * 0.5)
	await frames(2)
	check(marks.strokes.size() == count + 1 and not is_equal_approx(player.rotation.y, yaw), "LOOK: the same finger looks around instead")
	await shot("touch")
	GameState.touch_mode = false


func _finger(down: bool, at: Vector2) -> void:
	var e := InputEventScreenTouch.new()
	e.index = 0
	e.pressed = down
	e.position = at
	main.hud.touch._on_touch(e)


func _without(difficulty: int) -> void:
	print(GameState.DIFFICULTY_NAMES[difficulty])
	await _start(difficulty)
	player.set_held("crowbar")
	player.teleport_to(ug.tile_center(1, 3) + Vector3(0, 0.15, 0))
	await frames(6)
	await press("chalk")
	await press("map")
	check(marks == null and main.hud.sewer_map == null and main.hud.chalk_box == null, "no map, no chalk, no box")
	mouse(true)
	await frames(3)
	mouse(false)
	check(player.held == "crowbar" and ug.find_children("*", "SewerMarks", true, false).is_empty(), "the keys do nothing: the sewer is as hard as it was")
	main.queue_free()
	await frames(3)
