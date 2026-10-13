extends Node
## Captures frames from the opening cutscene (needs a display / xvfb).
##   godot --path . res://tests/intro_shots.tscn -- <out_dir> [seconds ...]

## Storm, the bolt, sail on fire, mast falling, planks flying, drifting in,
## the beach, waking up, the flashlight, looking back at the boat.
const TIMES := [3.0, 5.25, 5.9, 6.9, 7.2, 12.0, 20.0, 23.2, 30.5, 36.8, 44.0]


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	var out_dir: String = args[0] if args.size() > 0 else "user://intro"
	var times: Array = TIMES
	if args.size() > 1:
		times = Array(args.slice(1)).map(func(a: String): return a.to_float())
	DirAccess.make_dir_recursive_absolute(out_dir)
	GameState.skip_intro = false
	GameState.new_game()
	add_child(load("res://scenes/main.tscn").instantiate())
	# Game time, so a slow renderer still captures the same moments.
	var t := 0.0
	for i in times.size():
		while t < times[i]:
			await get_tree().process_frame
			t += get_process_delta_time()
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png(out_dir.path_join("intro_%d.png" % i))
		print("saved intro_%d at %.1fs game time" % [i, t])
	get_tree().quit()
