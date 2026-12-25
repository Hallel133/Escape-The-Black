extends Node
## Saves a picture of the main menu (needs a display / xvfb).
##   godot --path . res://tests/menu_shot.tscn -- <out.png> [badge] [help | lobby | nightmare | dress:<tab>[:man|:woman]]


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	var out: String = args[0] if args.size() > 0 else "user://menu.png"
	if args.has("badge"):
		PageBadge.pretend = 64.0  # the web page's, over the corner
	var menu: Node = load("res://scenes/menu.tscn").instantiate()
	add_child(menu)
	if args.has("help"):
		(menu.get("_help_panel") as Control).visible = true
	for a in args:
		if a == "nightmare":
			GameState.difficulty = GameState.Difficulty.NIGHTMARE
			menu.call("_update_difficulty")
		elif a == "lobby":
			(menu.get("_lobby") as Control).visible = true
			for k in 3:
				var l := Look.random()
				Net.peers[k + 2] = {"look": l, "ready": false, "remote": null}
				menu.call("_show_others")
		elif a.begins_with("dress:"):
			var room: DressingRoom = menu.get("_dressing")
			room.open()
			room.show_tab(a.get_slice(":", 1))
			if a.get_slice_count(":") > 2:
				room.set_woman(a.get_slice(":", 2) == "woman")
	await get_tree().create_timer(1.8).timeout
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(out)
	print("saved ", out)
	get_tree().quit()
