extends Node
## Captures frames from the opening cutscene (needs a display / xvfb).
##   godot --path . res://tests/intro_shots.tscn -- <out_dir>

const TIMES := [4.0, 11.5, 17.0, 22.5, 29.5, 35.8, 39.5, 46.0]


func _ready() -> void:
	var out_dir: String = OS.get_cmdline_user_args()[0] if OS.get_cmdline_user_args().size() > 0 else "user://intro"
	DirAccess.make_dir_recursive_absolute(out_dir)
	GameState.skip_intro = false
	GameState.new_game()
	add_child(load("res://scenes/main.tscn").instantiate())
	# Game time, so a slow renderer still captures the same moments.
	var t := 0.0
	for i in TIMES.size():
		while t < TIMES[i]:
			await get_tree().process_frame
			t += get_process_delta_time()
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png(out_dir.path_join("intro_%d.png" % i))
		print("saved intro_%d at %.1fs game time" % [i, t])
	get_tree().quit()
