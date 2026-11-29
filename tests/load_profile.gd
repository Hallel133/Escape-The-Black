extends Node
## Measures loading: how long building the world takes and how long the
## first frames after it are (shader compilation). Needs a display.
##   godot --path . res://tests/load_profile.tscn [-- staged]

func _ready() -> void:
	GameState.skip_intro = true
	GameState.new_game()
	var args := OS.get_cmdline_user_args()
	var t0 := Time.get_ticks_msec()
	if args.has("staged"):
		var loading: Node = load("res://scenes/loading.tscn").instantiate()
		add_child(loading)
		await get_tree().create_timer(2.0).timeout
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png(args[args.find("staged") + 1] if args.size() > args.find("staged") + 1 else "user://loading.png")
		while is_instance_valid(loading):
			await get_tree().process_frame
		var worst := 0
		var last2 := Time.get_ticks_msec()
		for i in 60:
			await get_tree().process_frame
			var now2 := Time.get_ticks_msec()
			worst = maxi(worst, now2 - last2)
			last2 = now2
		print("LOAD staged: until playable %d ms; worst of the next 60 frames %d ms" % [last2 - t0, worst])
		get_tree().quit()
		return
	var main: Node3D = load("res://scenes/main.tscn").instantiate()
	add_child(main)
	var built := Time.get_ticks_msec() - t0
	var frames: Array[int] = []
	var last := Time.get_ticks_msec()
	for i in 90:
		await get_tree().process_frame
		var now := Time.get_ticks_msec()
		frames.append(now - last)
		last = now
	frames.sort()
	print("LOAD built in %d ms; first 90 frames total %d ms; worst %d ms, median %d ms" % [built, last - t0 - built, frames[-1], frames[45]])
	get_tree().quit()
