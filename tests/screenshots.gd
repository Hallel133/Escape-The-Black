extends Node
## Renders a few viewpoints to PNG (needs a real display/GL, not --headless).
##   godot --path . res://tests/screenshots.tscn -- <out_dir> [touch]

var out_dir := "user://shots"


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		out_dir = args[0]
	if args.has("touch"):
		GameState.touch_mode = true
	GameState.skip_intro = true
	DirAccess.make_dir_recursive_absolute(out_dir)
	GameState.new_game()
	var main: Node3D = load("res://scenes/main.tscn").instantiate()
	add_child(main)
	await get_tree().create_timer(5.0).timeout
	var island: Island = main.island
	var player: Player = main.player
	var caveman: Caveman = main.caveman
	caveman.enabled = false

	await _shot("01_hut", player, island.player_spawn, PI, -0.05)
	var c := island.ground_v(Island.HUT)
	await _shot("02_outside", player, c + Vector3(-6, 0, 12), deg_to_rad(-150), -0.1)
	caveman.global_position = island.ground(4, 12)
	caveman.rotation.y = atan2(-2.0, 3.0)
	await _shot("03_caveman", player, island.ground(2.0, 15.0), atan2(-2.0, 3.0), 0.12)
	await _shot("04_dock", player, Vector3(-2, 0.9, island.dock_start_z - 3), deg_to_rad(-10), -0.15)
	var t := island.ground_v(Island.TOWER)
	await _shot("05_tower_view", player, Vector3(t.x, t.y + 9.2, t.z), deg_to_rad(80), -0.3)
	await _shot("06_circle", player, island.ground_v(Island.CIRCLE + Vector2(11, 3)), deg_to_rad(80), -0.05)
	await _shot("07_lighthouse", player, island.ground_v(Island.LIGHTHOUSE + Vector2(8, -8)), deg_to_rad(135), 0.1)
	await _shot("08_radio_shack", player, island.ground_v(Island.RADIO + Vector2(-8, 1)), deg_to_rad(-90), 0.0)
	await _shot("09_forest", player, island.ground(-18, -8), deg_to_rad(30), 0.05)
	await _shot("10_forest_b", player, island.ground(20, -18), deg_to_rad(200), 0.1)
	caveman.global_position = island.ground(-16, -14)
	caveman.rotation.y = atan2(-2.0, 6.0)
	var ft := island.fate_tree.global_position
	await _shot("12_fate_tree", player, ft + Vector3(0, 0, 9.0), 0.0, 0.25)
	var w := island.wreck.global_position
	await _shot("13_wreck", player, island.wreck_spawn + Vector3(-3, 0, 2), atan2(-(w.x - island.wreck_spawn.x + 3), -(w.z - island.wreck_spawn.z - 2)), -0.15)
	await _shot("14_forest_kapok", player, island.ground(-30, -14), deg_to_rad(110), 0.3)
	await _shot("11_caveman_forest", player, island.ground(-18, -8), atan2(-2.0, 6.0), 0.08)
	get_tree().quit()


func _shot(name: String, player: Player, pos: Vector3, yaw: float, pitch: float) -> void:
	player.teleport_to(pos)
	player.set_look(yaw, pitch)
	for i in 8:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	img.save_png(out_dir.path_join(name + ".png"))
	print("saved ", name)
