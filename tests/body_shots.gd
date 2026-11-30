extends Node
## Pictures of his body: the flare dropping him (ragdoll), on his knees,
## getting up, and climbing down into the sewer (needs a display):
##   godot --path . res://tests/body_shots.tscn -- <out_dir> [lit]

var out_dir := "user://body"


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
	var cm: Caveman = main.caveman
	GameState.debug.god = true
	# A clear patch of sand off the island (nothing in the way of the camera).
	var stage := Vector3(400, 0, 400)
	var floor := StaticBody3D.new()
	floor.collision_layer = GameState.L_WORLD
	var fcs := CollisionShape3D.new()
	var fbox := BoxShape3D.new()
	fbox.size = Vector3(30, 1, 30)
	fcs.shape = fbox
	floor.add_child(fcs)
	var fmesh := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(30, 30)
	fmesh.mesh = pm
	fmesh.position.y = 0.5
	fmesh.material_override = Assets.surface("sand", Color.WHITE, 0.9, 0.0, 1.0)
	floor.add_child(fmesh)
	main.add_child(floor)
	floor.global_position = stage - Vector3(0, 0.5, 0)
	var lamp := OmniLight3D.new()
	lamp.omni_range = 12.0
	lamp.light_energy = 2.0
	lamp.shadow_enabled = true
	main.add_child(lamp)
	lamp.global_position = stage + Vector3(2.0, 3.5, 1.0)
	var me := stage + Vector3(0, 0.05, 0)
	var him := stage + Vector3(0.3, 0, -3.4)
	player.teleport_to(me)
	player.set_physics_process(false)
	_look(player, him + Vector3(0, 0.6, 0.6))
	cm.reset_to(him)
	cm.rotation.y = 0.0
	cm.enabled = true
	cm.state = Caveman.State.INVESTIGATE
	await get_tree().create_timer(0.8).timeout
	await _save("01_standing")
	cm.stun(Vector3(-0.4, 0, -1))
	await get_tree().create_timer(0.25).timeout
	await _save("02_hit")
	await get_tree().create_timer(0.5).timeout
	await _save("03_falling")
	await get_tree().create_timer(1.6).timeout
	await _save("04_down")
	cm._stun_t = Caveman.GET_UP_TIME + 1.1
	await get_tree().create_timer(0.6).timeout
	await _save("05_to_knees")
	await get_tree().create_timer(1.2).timeout
	await _save("06_dazed")
	await get_tree().create_timer(1.4).timeout
	await _save("07_getting_up")
	await get_tree().create_timer(1.2).timeout
	await _save("08_up")
	# Down the grate after you.
	cm.enabled = false
	var g := island.sewer_grate
	g.open_up()
	await get_tree().create_timer(2.0).timeout
	var side := Vector3(0, 0, 3.4).rotated(Vector3.UP, g.rotation.y + 0.9)
	player.teleport_to(g.global_position + side)
	player.set_physics_process(false)
	_look(player, g.global_position + Vector3(0, 0.6, 0))
	cm.reset_to(g.global_position + Vector3(1.6, 0, -1.6))
	cm.enabled = true
	cm._cross("grate", 0)
	await get_tree().create_timer(0.9).timeout
	await _save("09_at_the_hole")
	await get_tree().create_timer(0.9).timeout
	await _save("10_crouching_in")
	await get_tree().create_timer(0.9).timeout
	await _save("11_lowering")
	# In the tunnel, looking up the shaft.
	var s: Dictionary = island.underground.shafts["grate"]
	var foot: Vector3 = s.foot
	var back := Vector3(sin(float(s.yaw)), 0, cos(float(s.yaw))) * 2.6
	player.teleport_to(foot + back)
	player.set_physics_process(false)
	_look(player, foot + Vector3(0, 2.4, 0) - back * 0.2)
	await get_tree().create_timer(1.6).timeout
	await _save("12_climbing_down")
	await get_tree().create_timer(2.0).timeout
	await _save("13_in_the_tunnel")
	get_tree().quit()


func _look(player: Player, at: Vector3) -> void:
	var d := at - (player.global_position + Vector3(0, Player.STAND_EYE, 0))
	player.set_look(atan2(-d.x, -d.z), atan2(d.y, Vector2(d.x, d.z).length()))


func _save(name: String) -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(out_dir.path_join(name + ".png"))
	print("saved ", name)
