extends Node
## The debug panel's "Watch him take off the mask": plays, then the game
## goes on as it was - twice.  With a display and a path: pictures of it.
##   godot --headless --path . res://tests/unmask_debug_test.tscn [-- <out_dir>]

func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	GameState.skip_intro = true
	GameState.new_game()
	var main: Node3D = load("res://scenes/main.tscn").instantiate()
	add_child(main)
	await get_tree().create_timer(5.0).timeout
	main.caveman.enabled = false
	var ok := true
	GameState.debug_enabled = true
	main.debug_panel.set_open(true)
	for round_ in 2:
		var button: Button = null
		for b in main.debug_panel.find_children("*", "Button", true, false):
			if (b as Button).text.contains("take off the mask"):
				button = b
		button.pressed.emit()
		await get_tree().process_frame
		var t := 0.0
		var shown := false
		var k := 0
		while main._busy and t < 30.0:
			await get_tree().process_frame
			t += get_process_delta_time()
			shown = shown or main.caveman.barefaced
			if args.size() > 0 and round_ == 0 and t > k * 0.9:
				await RenderingServer.frame_post_draw
				get_viewport().get_texture().get_image().save_png(args[0].path_join("dbg_%02d.png" % k))
				k += 1
		var mask: Node3D = main.caveman.model.find_child("mask", true, false)
		ok = ok and shown and t > 4.0 and not main._busy and not main.caveman.barefaced and mask.visible \
			and not main.player.input_locked and not main.player.helpless and main.player.camera.current and GameState.day == 1 and not main.hud.ended
		print("round %d: %.1f s, face shown %s, back in the game %s" % [round_ + 1, t, shown, ok])
	print("PASS" if ok else "FAIL")
	get_tree().quit(0 if ok else 1)
