extends Node
## Captures frames from the endings (needs a display / xvfb).
##   godot --path . res://tests/ending_shots.tscn -- <out_dir> [ending ...]

## Seconds into each ending to take a picture.
const TIMES := {
	"boat": [3.0, 7.0, 12.0, 16.0],
	"raft": [3.0, 8.0, 13.0, 16.0],
	"radio": [6.0, 13.0, 18.0, 26.0],
	"aliens": [5.0, 9.0, 12.0, 15.0],
	"beacon": [8.0, 16.0, 21.0, 28.0],
	"fate": [2.0, 8.0, 18.0, 26.0],
	"doom": [1.5, 5.0],
	"unmask": [0.8, 1.9, 2.5, 3.0, 4.0, 7.0],
	"gameover": [1.5, 6.0],
}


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
	var island: Island = main.island
	var player: Player = main.player
	player.input_locked = true
	for e: String in EndingCutscene.ENDINGS:
		if not only.is_empty() and not only.has(e):
			continue
		# Start each ride near its vehicle.
		player.end_ride()
		var near := {"boat": island.wreck_spawn, "raft": island.raft_station.global_position,
			"radio": island.ground_v((Island.RADIO + Island.TOWER) * 0.5 + Vector2(0, -4)),
			"aliens": island.ground_v(Island.CIRCLE + Vector2(4, 4)),
			"beacon": island.beacon_station.global_position + Vector3(2.5, 0, 2.5)}
		if near.has(e):
			var at: Vector3 = near[e]
			player.global_position = island.ground(at.x, at.z) + Vector3(0, 0.1, 0)
		var cut := EndingCutscene.new()
		main.add_child(cut)
		cut.setup(main)
		cut.play(e)
		var t := 0.0
		var times: Array = TIMES[e]
		for i in times.size():
			while t < times[i] and not cut._done:
				await get_tree().process_frame
				t += get_process_delta_time()
			await RenderingServer.frame_post_draw
			get_viewport().get_texture().get_image().save_png(out_dir.path_join("%s_%d.png" % [e, i]))
			print("saved %s_%d at %.1fs" % [e, i, t])
		cut.skip()
		while not cut._done:
			await get_tree().process_frame
		cut.queue_free()
		main.hud.fade(0.0, 0.1)
		await get_tree().create_timer(0.3).timeout
	get_tree().quit()
