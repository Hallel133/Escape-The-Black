extends Node
## Captures frames of the jumpscare (needs a display / xvfb).
##   godot --path . res://tests/jumpscare_shots.tscn -- <out_dir>

const TIMES := [0.05, 0.15, 0.3, 0.5, 0.8, 1.1]


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	var out_dir: String = args[0] if args.size() > 0 else "user://jumpscare"
	DirAccess.make_dir_recursive_absolute(out_dir)
	GameState.skip_intro = true
	GameState.new_game()
	var main: Node3D = load("res://scenes/main.tscn").instantiate()
	add_child(main)
	await get_tree().create_timer(5.0).timeout
	var island: Island = main.island
	var player: Player = main.player
	var caveman: Caveman = main.caveman
	caveman.enabled = false
	# He comes at you from the side, out of the trees.
	var at := island.ground(-18, -8)
	player.teleport_to(at + Vector3(0, 0.1, 0))
	player.set_look(0.0, 0.0)
	caveman.global_position = island.ground(-16.0, -9.0)
	await get_tree().create_timer(0.5).timeout
	main._on_caught()
	var t := 0.0
	for i in TIMES.size():
		while t < TIMES[i]:
			await get_tree().process_frame
			t += get_process_delta_time()
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png(out_dir.path_join("jumpscare_%d.png" % i))
		print("saved jumpscare_%d at %.2fs" % [i, t])
	get_tree().quit()
