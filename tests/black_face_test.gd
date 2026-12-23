extends Node
## Whose face the photo is: the Black's (bare in NIGHTMARE, masked
## otherwise), never a camper's.
##   godot [--headless] --path . res://tests/black_face_test.tscn -- [out.png]

var failures := 0


func check(ok: bool, what: String) -> void:
	print(("  ok   " if ok else "  FAIL ") + what)
	failures += int(not ok)


func shows(root: Node, part: String) -> bool:
	var n := root.find_child(part, true, false) as Node3D
	return n != null and n.visible


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	var has_photo := CamperModel.photo() != null
	GameState.skip_intro = true
	for d: int in [GameState.Difficulty.EASY, GameState.Difficulty.NORMAL, GameState.Difficulty.HARD]:
		GameState.difficulty = d
		var c := Caveman.new()
		add_child(c)
		check(shows(c.model, "mask") and shows(c.model, "skull") and not shows(c.model, "face") and not c.barefaced, "%s: he wears the mask" % GameState.DIFFICULTY_NAMES[d])
		remove_child(c)
		c.queue_free()
	GameState.difficulty = GameState.Difficulty.NIGHTMARE
	GameState.new_game()
	var partner := RemotePlayer.new().setup(Look.GUEST, 2)
	add_child(partner)
	check(shows(partner.body.model, "head") and not shows(partner.body.model, "photo_head"), "NIGHTMARE: your partner keeps their own face")
	partner.queue_free()
	var m: Node = load("res://scenes/main.tscn").instantiate()
	add_child(m)
	await get_tree().create_timer(4.6).timeout
	var black: Caveman = m.caveman
	check(shows(black.model, "face") == has_photo and shows(black.model, "mask") != has_photo and black.barefaced == has_photo, "NIGHTMARE: the Black has the face" if has_photo else "no photo: he keeps the mask")
	check(m.find_children("photo_head", "", true, false).filter(func(n): return n.visible).is_empty(), "nobody else does")
	if args.size() > 0:
		black.enabled = false
		var p: Vector3 = m.island.wreck_spawn + Vector3(0, 0.1, 0)
		m.player.teleport_to(p)
		black.global_position = m.island.ground(p.x, p.z - 1.9)
		black.rotation.y = 0.0
		m.player.set_look(0.0, 0.03)
		await get_tree().create_timer(1.0).timeout
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png(args[0])
	print("PASS" if failures == 0 else "FAIL")
	get_tree().quit(failures)
