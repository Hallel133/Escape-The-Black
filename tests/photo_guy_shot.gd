extends Node
## NIGHTMARE: finds every PhotoGuy in the jungle and takes his picture by torchlight.
##   godot --path . res://tests/photo_guy_shot.tscn -- <out.png>


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	GameState.skip_intro = true
	GameState.difficulty = GameState.Difficulty.NIGHTMARE
	GameState.new_game()
	var m: Node = load("res://scenes/main.tscn").instantiate()
	add_child(m)
	while m.player == null or m.caveman == null or m.player.input_locked:
		await get_tree().process_frame
	m.caveman.enabled = false
	GameState.debug.god = true
	var guys := m.find_children("*", "Node3D", true, false).filter(func(n): return n is PhotoGuy)
	print("photo guys: %d" % guys.size())
	for n in guys.size():
		var g: PhotoGuy = guys[n]
		# From whichever side nothing stands in the way.
		var p := g.global_position
		for i in 16:
			p = g.global_position + Vector3(sin(i * TAU / 16.0), 0, cos(i * TAU / 16.0)) * 2.4
			p.y = m.island.height_at(p.x, p.z) + 0.1
			var q := PhysicsRayQueryParameters3D.create(p + Vector3(0, 1.5, 0), g.global_position + Vector3(0, 1.2, 0))
			q.hit_from_inside = true
			if m.get_world_3d().direct_space_state.intersect_ray(q).is_empty():
				break
		m.player.teleport_to(p)
		var d := g.global_position - p
		m.player.set_look(atan2(-d.x, -d.z), -0.05)
		await get_tree().create_timer(1.5).timeout
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png((args[0] if args.size() > 0 else "user://photo_guy.png").replace(".png", "_%d.png" % n))
		print("guy %d at %s, camera at %s" % [n, g.global_position, m.player.global_position])
	print("PASS" if guys.size() == (3 if CamperModel.photo() else 0) else "FAIL")
	get_tree().quit()
