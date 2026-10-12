extends Node
## Captures frames from the ending cutscenes (needs a display / xvfb).
##   godot --path . res://tests/ending_shots.tscn -- <out_dir> [ending ...]

const TIMES := [1.5, 5.0, 9.0]


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	var out_dir: String = args[0] if args.size() > 0 else "user://endings"
	var only: Array = args.slice(1)
	DirAccess.make_dir_recursive_absolute(out_dir)
	GameState.skip_intro = true
	GameState.new_game()
	var main: Node3D = load("res://scenes/main.tscn").instantiate()
	add_child(main)
	await get_tree().create_timer(5.0).timeout
	main.caveman.enabled = false
	for e: String in EndingCutscene.ENDINGS:
		if not only.is_empty() and not only.has(e):
			continue
		var cut := EndingCutscene.new()
		main.add_child(cut)
		cut.setup(main)
		cut.play(e)
		var t := 0.0
		for i in TIMES.size():
			while t < TIMES[i] and not cut._done:
				await get_tree().process_frame
				t += get_process_delta_time()
			await RenderingServer.frame_post_draw
			get_viewport().get_texture().get_image().save_png(out_dir.path_join("%s_%d.png" % [e, i]))
			print("saved %s_%d at %.1fs" % [e, i, t])
		cut.skipped = true
		while not cut._done:
			await get_tree().process_frame
		cut.queue_free()
		main.hud.fade(0.0, 0.1)
		await get_tree().create_timer(0.3).timeout
	get_tree().quit()
