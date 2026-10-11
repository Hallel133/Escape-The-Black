extends Node
## Headless smoke test. Run:
##   godot --headless --path . res://tests/smoke_test.tscn
## Exits with code 0 when every check passes, 1 otherwise.

var _failures := 0
var _endings: Array[String] = []
var main: Node3D


func _ready() -> void:
	get_tree().create_timer(90.0).timeout.connect(func():
		print("TIMEOUT")
		get_tree().quit(2))
	await _run()
	print("\n%s (%d failure%s)" % ["PASS" if _failures == 0 else "FAIL", _failures, "" if _failures == 1 else "s"])
	get_tree().quit(0 if _failures == 0 else 1)


func check(cond: bool, what: String) -> void:
	print(("  ok   " if cond else "  FAIL ") + what)
	if not cond:
		_failures += 1


func frames(n: int) -> void:
	for i in n:
		await get_tree().physics_frame


func seconds(s: float) -> void:
	await get_tree().create_timer(s).timeout


func _run() -> void:
	GameState.difficulty = GameState.Difficulty.NORMAL
	GameState.new_game()
	var t0 := Time.get_ticks_msec()
	main = load("res://scenes/main.tscn").instantiate()
	add_child(main)
	print("world built in %d ms" % (Time.get_ticks_msec() - t0))
	await frames(5)

	var island: Island = main.island
	var player: Player = main.player
	var caveman: Caveman = main.caveman
	GameState.escaped.connect(func(e): _endings.append(e))

	print("World")
	check(island.nav.navigation_mesh.get_polygon_count() > 100, "navmesh baked (%d polygons)" % island.nav.navigation_mesh.get_polygon_count())
	check(island.height_at(0, 0) > 0.5, "hut stands above the sea")
	check(island.forest.trees_planted > 150, "forest planted (%d trees)" % island.forest.trees_planted)
	check(island.dock_start_z < -30.0, "dock found on the north shore (z=%.1f)" % island.dock_start_z)
	for id in ["planks", "hammer", "fuel", "battery", "wire", "booster", "key", "crowbar"]:
		check(island.count_items(id) == 1, "one %s on the island" % id)
	check(island.count_items("crystal") == 3, "three crystals on the island")
	check(island.count_items("flaregun") == 2, "two flare guns on the island")
	check(get_tree().get_nodes_in_group("stations").size() == 3, "three escape stations")

	# Let the intro finish.
	await seconds(4.6)
	check(not player.input_locked, "intro finished, player can move")

	print("Caveman AI")
	var far := island.waypoints[3]
	caveman.reset_to(far)
	caveman._ignore_sight_t = 0.0
	player.teleport_to(island.player_spawn)
	await frames(3)
	check(caveman.state == Caveman.State.PATROL, "starts in patrol")
	NoiseBus.emit_noise(far + Vector3(4, 0, 0), 1.0, "player")
	check(caveman.state == Caveman.State.INVESTIGATE, "noise nearby -> investigate")
	NoiseBus.emit_noise(far + Vector3(4, 0, 0), 1.0, "player")
	caveman.reset_to(far)
	NoiseBus.emit_noise(far + Vector3(60, 0, 0), 0.3, "player")
	check(caveman.state == Caveman.State.PATROL, "quiet far noise is ignored")

	# Put the player on the dock in front of him with the flashlight on.
	var dock_a := Vector3(0, 0.9, island.dock_start_z - 2.0)
	var dock_b := Vector3(0, 0.9, island.dock_start_z - 9.0)
	caveman.enabled = false
	caveman.reset_to(dock_a)
	caveman._ignore_sight_t = 0.0
	caveman.rotation.y = PI  # face -Z (along the dock)
	player.teleport_to(dock_b)
	player.set_flashlight(true)
	await frames(3)
	caveman._sense()
	check(caveman.state == Caveman.State.CHASE, "sees the player -> chase (state=%s)" % Caveman.STATE_NAMES[caveman.state])
	caveman.enabled = true

	print("Catch / day loop")
	var day_before := GameState.day
	await seconds(7.5)
	check(GameState.day == day_before + 1, "caught -> day %d -> %d" % [day_before, GameState.day])
	check(player.global_position.distance_to(island.player_spawn) < 1.0, "player woke up in the hut")
	check(not player.input_locked, "player can move again")

	print("Stun")
	caveman.stun()
	check(caveman.state == Caveman.State.STUNNED, "flare stuns him")
	caveman.enabled = false

	print("Escape routes")
	var boat: BoatStation = _station(BoatStation)
	var radio: RadioStation = _station(RadioStation)
	var mono: MonolithStation = _station(MonolithStation)
	var mount: BoosterMount = _find(island, BoosterMount)

	player.teleport_to(boat.global_position + Vector3(-2.3, 0.9, 0))
	player.set_held("planks")
	boat.interact(player)
	check(player.held == "", "planks are used up")
	player.set_held("hammer")
	boat.interact(player)
	check(player.held == "hammer", "hammer is kept as a tool")
	player.set_held("fuel")
	boat.interact(player)
	check(GameState.progress.boat_planks and GameState.progress.boat_hull and GameState.progress.boat_fuel, "boat repaired and fueled")
	boat.interact(player)
	check(boat.seq_active, "engine start sequence running")
	boat.seq_time = 0.2
	await seconds(0.5)
	check(_endings.has("boat"), "boat ending reached")

	for item in ["battery", "wire"]:
		player.set_held(item)
		radio.interact(player)
	player.set_held("booster")
	mount.interact(player)
	check(GameState.progress.radio_booster, "booster installed on the tower")
	radio.interact(player)
	check(radio.seq_active, "SOS transmitted, waiting for rescue")
	radio.seq_time = 0.2
	await seconds(0.5)
	check(_endings.has("radio"), "radio ending reached")

	player.teleport_to(mono.global_position + Vector3(3, 0.1, 0))
	for i in 3:
		player.set_held("crystal")
		mono.interact(player)
	check(GameState.progress.crystals == 3, "three crystals placed")
	mono.interact(player)
	check(mono.seq_active, "ritual started")
	mono.seq_time = 0.2
	await seconds(0.5)
	check(_endings.has("aliens"), "alien ending reached")

	print("Ritual needs you to stay")
	mono.start_sequence("Ritual", 5.0, 1.0, 1.0, 9.0, "")
	player.teleport_to(mono.global_position + Vector3(20, 0.1, 0))
	await frames(3)
	check(not mono.seq_active, "leaving the circle cancels the ritual")

	print("Items")
	player.set_held("")
	var p := island.spawn_pickup("key", player.global_position)
	p.interact(player)
	check(player.held == "key", "pick up an item")
	player.drop_item()
	check(player.held == "", "drop an item")


func _station(type) -> Node:
	for s in get_tree().get_nodes_in_group("stations"):
		if is_instance_of(s, type):
			return s
	return null


func _find(root: Node, type) -> Node:
	for c in root.find_children("*", "", true, false):
		if is_instance_of(c, type):
			return c
	return null
