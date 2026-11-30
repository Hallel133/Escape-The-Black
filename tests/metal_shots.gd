extends Node
## Close-ups of the metals at night, by flashlight (needs a display):
##   godot --path . res://tests/metal_shots.tscn -- <out_dir> [lit]

var out_dir := "user://metal"


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		out_dir = args[0]
	DirAccess.make_dir_recursive_absolute(out_dir)
	if args.has("lit"):
		GameState.debug.fullbright = true
	GameState.skip_intro = true
	GameState.new_game()
	var main: Node3D = load("res://scenes/main.tscn").instantiate()
	add_child(main)
	await get_tree().create_timer(5.0).timeout
	var island: Island = main.island
	var player: Player = main.player
	main.caveman.enabled = false
	player.set_flashlight(true)
	# The tools and parts laid out on the shack floor.
	var c := island.ground_v(Island.RADIO)
	var spot := c + Vector3(-0.2, 0.02, -0.2)
	var row := ["item_crowbar", "item_hammer", "item_machete", "item_key", "item_sparkplug", "item_fuse",
		"item_wire", "item_nails", "item_lighter", "item_lens", "item_flaregun", "item_oil"]
	for i in row.size():
		var m := Assets.instance(row[i])
		if m == null:
			continue
		island.add_child(m)
		var col := i % 4
		var r := i / 4
		m.global_position = spot + Vector3(-0.75 + col * 0.5, 0.0, -0.55 + r * 0.55)
		m.rotation.y = 0.3 * col
	await _shot("01_tools_by_flashlight", player, spot + Vector3(0.0, -0.3, 1.2), spot + Vector3(0, -0.1, -0.1))
	await _shot("02a_tools_close", player, spot + Vector3(-0.5, -0.95, 0.35), spot + Vector3(-0.5, 0.0, -0.55))
	await _shot("02b_parts_close", player, spot + Vector3(-0.5, -0.95, 0.9), spot + Vector3(-0.5, 0.0, 0.0))
	await _shot("02c_more_close", player, spot + Vector3(-0.5, -0.95, 1.45), spot + Vector3(-0.5, 0.0, 0.55))
	# The locker in the shack (chipped green paint over steel).
	await _shot("03_locker", player, c + Vector3(0.3, 0, 0.9), c + Vector3(1.9, 1.0, 1.45))
	# Up the radio tower: the ladder, the tread-plate deck and the rails.
	var t := island.ground_v(Island.TOWER)
	await _shot("04_tower_ladder", player, t + Vector3(0.9, 0.1, -3.4), t + Vector3(0, 2.5, -1.78))
	await _shot("05_tower_deck", player, Vector3(t.x + 0.9, t.y + 9.12, t.z + 0.9), Vector3(t.x - 0.6, t.y + 9.0, t.z - 1.2))
	# The sewer: rungs in the shaft, the pipes, the grate.
	var ug := island.underground
	await _shot("06_shaft_rungs", player, ug.shafts["grate"].foot + Vector3(1.3, 0, 0.3), ug.shafts["grate"].foot + Vector3(-1.0, 1.8, 0))
	var g := island.sewer_grate
	await _shot("07_grate", player, g.global_position + Vector3(0, 0, 1.6).rotated(Vector3.UP, g.rotation.y), g.global_position)
	get_tree().quit()


func _shot(name: String, player: Player, at: Vector3, look: Vector3) -> void:
	player.teleport_to(at)
	player.set_physics_process(false)
	var d := look - (at + Vector3(0, Player.STAND_EYE, 0))
	player.set_look(atan2(-d.x, -d.z), atan2(d.y, Vector2(d.x, d.z).length()))
	await get_tree().create_timer(1.6).timeout
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(out_dir.path_join(name + ".png"))
	print("saved ", name)
	player.set_physics_process(true)
