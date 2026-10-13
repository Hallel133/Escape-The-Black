extends Node
## Captures frames of the first-person actions and the flare gun (needs a
## display / xvfb).   godot --path . res://tests/action_shots.tscn -- <out_dir>

var out_dir := "user://actions"
var main: Node3D


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		out_dir = args[0]
	DirAccess.make_dir_recursive_absolute(out_dir)
	GameState.skip_intro = true
	GameState.new_game()
	main = load("res://scenes/main.tscn").instantiate()
	add_child(main)
	await _wait(5.0)
	var island: Island = main.island
	var player: Player = main.player
	main.caveman.enabled = false
	main.caveman.reset_to(island.far_waypoint(player.global_position))
	var boat: BoatStation = island.boat_station
	player.teleport_to(island.wreck_spawn)
	await _wait(0.5)
	GameState.progress.boat_planks = true
	GameState.progress.boat_nails = true
	boat._refresh()
	player.set_held("hammer")
	boat.interact(player)
	for t in [0.45, 0.62, 1.3]:
		await _wait_until(t)
		await _save("hammer_%.2f" % t)
	await _wait(2.0)
	GameState.progress.boat_plug = true
	player.set_held("fuel")
	_start = _now
	boat.interact(player)
	for t in [0.2, 1.2, 1.9]:
		await _wait_until(t)
		await _save("pour_%.1f" % t)
	await _wait(2.5)
	# Flare at the trees.
	player.set_look(player.rotation.y + PI * 0.6, 0.05)
	await _wait(0.3)
	player.set_held("flaregun")
	await _save("flaregun_held")
	_start = _now
	player._fire_flare()
	for t in [0.03, 0.12, 0.4, 1.2]:
		await _wait_until(t)
		await _save("flare_%.2f" % t)
	get_tree().quit()


var _now := 0.0
var _start := 0.0


func _process(delta: float) -> void:
	_now += delta


func _wait(s: float) -> void:
	var end := _now + s
	while _now < end:
		await get_tree().process_frame
	_start = _now


func _wait_until(t: float) -> void:
	while _now - _start < t:
		await get_tree().process_frame


func _save(name: String) -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(out_dir.path_join(name + ".png"))
	print("saved ", name)
