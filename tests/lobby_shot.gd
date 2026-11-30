extends Node
## The co-op lobby with a room open (needs a display):
##   godot --path . res://tests/lobby_shot.tscn -- /tmp/lobby.png

func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	var out := args[0] if args.size() > 0 else "user://lobby.png"
	var menu: Control = load("res://scenes/menu.tscn").instantiate()
	add_child(menu)
	await get_tree().create_timer(0.5).timeout
	menu._lobby.visible = true
	menu._on_host()
	await get_tree().create_timer(4.0).timeout
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(out)
	print("saved ", out)
	Net.leave()
	get_tree().quit()
