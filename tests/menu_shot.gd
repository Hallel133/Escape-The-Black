extends Node
## Saves a picture of the main menu (needs a display / xvfb).
##   godot --path . res://tests/menu_shot.tscn -- <out.png> [help]


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	var out: String = args[0] if args.size() > 0 else "user://menu.png"
	var menu: Node = load("res://scenes/menu.tscn").instantiate()
	add_child(menu)
	if args.has("help"):
		(menu.get("_help_panel") as Control).visible = true
	await get_tree().create_timer(1.0).timeout
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(out)
	print("saved ", out)
	get_tree().quit()
