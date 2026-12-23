extends Node
## Saves a picture of the main menu (needs a display / xvfb).
##   godot --path . res://tests/menu_shot.tscn -- <out.png> [help | lobby | nightmare | dress:<tab>]


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	var out: String = args[0] if args.size() > 0 else "user://menu.png"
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
			Net.partner_id = 2
			menu.call("_show_partner")
		elif a.begins_with("dress:"):
			var room: DressingRoom = menu.get("_dressing")
			room.open()
			room.show_tab(a.get_slice(":", 1))
	await get_tree().create_timer(1.8).timeout
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(out)
	print("saved ", out)
	get_tree().quit()
