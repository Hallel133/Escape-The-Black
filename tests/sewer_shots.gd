extends Node
## Pictures of the sewer, the maze and the other island (needs a display).
##   godot --path . res://tests/sewer_shots.tscn -- <out_dir> [nightmare] [lit]

var out_dir := "user://sewer"


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		out_dir = args[0]
	DirAccess.make_dir_recursive_absolute(out_dir)
	if args.has("nightmare"):
		GameState.difficulty = GameState.Difficulty.NIGHTMARE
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
	var ug := island.underground
	var far := island.far_island
	# The grate, shut and open.
	var g := island.sewer_grate
	await _shot("01_grate", player, g.global_position + Vector3(0, 0, 2.6).rotated(Vector3.UP, g.rotation.y), g.global_position, 0.0)
	g.open_up()
	await get_tree().create_timer(1.0).timeout
	await _shot("02_grate_open", player, g.global_position + Vector3(0, 0, 2.2).rotated(Vector3.UP, g.rotation.y), g.global_position, 0.0)
	# The latrine in the bunker.
	var t := island.sewer_toilet
	await _shot("03_toilet", player, t.global_position + Vector3(0.2, 0, 2.2), t.global_position + Vector3(0, 0.5, 0), 0.0)
	# Down in the tunnels.
	var straight := Vector3.ZERO
	var dir := Vector3.ZERO
	for z in Underground.D:
		for x in Underground.COLS * 2:
			if ug.is_open(x, z) and ug.is_open(x + 1, z) and ug.is_open(x + 2, z) and ug.is_open(x + 3, z) and not ug.is_open(x + 1, z - 1) and not ug.is_open(x + 1, z + 1):
				straight = ug.tile_center(x, z)
				dir = Vector3(1, 0, 0)
				break
		if straight != Vector3.ZERO:
			break
	await _shot("04_tunnel", player, straight + Vector3(0, 0.1, 0), straight + dir * 9.0 + Vector3(0, 1.4, 0), 0.0)
	await _shot("05_shaft", player, ug.shafts["grate"].foot + Vector3(1.6, 0, 0), ug.shafts["grate"].foot + Vector3(-1.0, 2.5, 0), 0.0)
	await _shot("06_key", player, ug.key_pos + Vector3(2.2, 0.1, 0.4), ug.key_pos, 0.0)
	var ex: Vector3 = ug.tile_center(Underground.W - 4, Underground.EXIT_ROW * 2 + 1)
	await _shot("07_exit_tunnel", player, ex + Vector3(-8, 0.1, 0), ex + Vector3(6, 1.4, 0), 0.0)
	# The other island.
	await _shot("08_hatch", player, far.hatch.global_position + Vector3(4.0, 0.2, 1.5), far.hatch.global_position, 0.0)
	await _shot("09_camp", player, far.camp + Vector3(4.0, 0.2, 5.0), far.camp + Vector3(0, 0.6, 0), 0.0)
	await _shot("09b_tent_sign", player, far.camp + Vector3(5.5, 0.2, -6.0), far.camp + Vector3(-1.0, 0.8, -1.5), 0.0)
	await _shot("09c_tent", player, far.camp + Vector3(-3.0, 0.2, 2.5), far.camp + Vector3(-3.0, 0.5, -2.0), 0.0)
	await _shot("09d_sign", player, far.camp + Vector3(2.6, 0.2, -1.6) + Vector3(sin(-0.6), 0, cos(-0.6)) * 3.0, far.camp + Vector3(2.6, 1.2, -1.6), 0.0)
	await _shot("10_skeleton_tree", player, far.skeleton_tree + Vector3(-4.5, 0.2, -6.0), far.skeleton_tree + Vector3(0.5, 2.2, 0), 0.0)
	far.locker.open_up()
	await get_tree().create_timer(1.0).timeout
	await _shot("11_locker_open", player, far.locker.global_position + (far.camp - far.skeleton_tree).normalized() * 1.6 + Vector3(0, -0.4, 0), far.locker.global_position, 0.0)
	# The laptop's screen.
	far.terminal.interact(player)
	await get_tree().create_timer(4.0).timeout
	await _save("12_terminal")
	var ts := get_tree().current_scene.find_children("*", "TerminalScreen", true, false)
	await get_tree().create_timer(9.0).timeout
	await _save("13_terminal_log")
	for n in get_tree().root.find_children("*", "", true, false):
		if n is TerminalScreen:
			n._skip = true
	await get_tree().create_timer(9.0).timeout
	await _save("14_credits")
	get_tree().quit()


func _shot(name: String, player: Player, at: Vector3, look: Vector3, _unused: float) -> void:
	var island := get_tree().get_first_node_in_group("island") as Island
	var p := at
	if island.level_of(at) != 1:
		var h := island.far_island.height_at(at.x, at.z) if island.level_of(at) == 2 else island.height_at(at.x, at.z)
		if at.y < h + 0.05 or at.y > h + 1.0:
			p.y = h + 0.1
	player.teleport_to(p)
	var d := look - (p + Vector3(0, Player.STAND_EYE, 0))
	player.set_look(atan2(-d.x, -d.z), atan2(d.y, Vector2(d.x, d.z).length()))
	await get_tree().create_timer(1.6).timeout
	await _save(name)


func _save(name: String) -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(out_dir.path_join(name + ".png"))
	print("saved ", name)
