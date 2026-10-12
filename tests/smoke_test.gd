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
	GameState.skip_intro = false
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
	for kind in ["jungle", "kapok", "banyan", "mangrove", "palm", "tree_fern", "banana", "bamboo", "fallen_log", "mushrooms"]:
		check(island.forest.species_counts.get(kind, 0) > 0, "forest has %s (%d)" % [kind, island.forest.species_counts.get(kind, 0)])
	check(island.wreck != null and island.fate_tree != null, "wreck and fate tree placed")

	print("Intro")
	check(player.input_locked, "intro cutscene is playing")
	await seconds(3.0)
	_key(KEY_SPACE)
	await seconds(1.5)
	check(not player.input_locked, "any key skips the intro, player can move")
	check(player.global_position.distance_to(island.wreck_spawn) < 1.5, "day 1 starts by the wreck")
	check(player.flashlight_on, "flashlight is on after the intro")

	print("Debug (Konami code)")
	check(not GameState.debug_enabled, "debug starts locked")
	for k in GameState.KONAMI:
		_key(k)
		await frames(1)
	await frames(2)
	check(GameState.debug_enabled, "up up down down left right left right B A unlocks debug")
	main.debug_panel.set_open(true)
	check(main.debug_panel.is_open(), "debug panel opens")
	main.debug_panel.set_open(false)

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

	print("God mode")
	GameState.debug.god = true
	var day_now := GameState.day
	caveman.enabled = true
	caveman.reset_to(player.global_position + Vector3(0.8, 0, 0))
	caveman._last_seen = player.global_position
	caveman._since_seen = 0.0
	caveman._enter(Caveman.State.CHASE)
	await seconds(1.5)
	check(GameState.day == day_now, "god mode: he can't catch you")
	GameState.debug.god = false
	caveman.reset_to(island.far_waypoint(player.global_position))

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

	print("Fate tree")
	var tree: FateTree = island.fate_tree
	main._busy = false
	tree.apply_fate("vision")
	check(get_tree().get_nodes_in_group("item_marker").size() > 0, "vision: beams over items")
	island.clear_item_markers()
	var flares := island.count_items("flaregun")
	tree.apply_fate("gift")
	check(island.count_items("flaregun") + island.count_items("planks") + island.count_items("battery") + island.count_items("crystal") > flares, "gift: an item drops")
	GameState.day = 3
	tree.apply_fate("blessing")
	check(GameState.day == 2, "blessing: one more day")
	caveman.enabled = true
	caveman.reset_to(island.far_waypoint(tree.global_position))
	tree.apply_fate("curse")
	check(caveman.state == Caveman.State.INVESTIGATE and GameState.curse_day == GameState.day, "curse: he comes, the dark deepens")
	caveman.enabled = false
	tree.apply_fate("escape")
	await seconds(2.5)
	check(_endings.has("fate"), "escape: spared by fate ending")
	# One leaf only.
	tree.reset_leaf()
	tree.forced = "blessing"
	player.teleport_to(tree.global_position + Vector3(0, 0.1, 2.5))
	GameState.day = 4
	tree.interact(player)
	tree.interact(player)
	await seconds(2.2)
	check(tree.used and GameState.day == 3, "only one leaf: plucking twice changes nothing more")
	# Doom ends the game for good.
	main._busy = false
	main.hud.ended = false
	tree.apply_fate("doom")
	await seconds(2.0)
	check(main.hud.ended and main.hud._end_title.text == "EATEN", "doom: eaten, game over")

	print("Items")
	player.set_held("")
	var p := island.spawn_pickup("key", player.global_position)
	p.interact(player)
	check(player.held == "key", "pick up an item")
	player.drop_item()
	check(player.held == "", "drop an item")


func _key(code: int) -> void:
	for pressed in [true, false]:
		var ev := InputEventKey.new()
		ev.physical_keycode = code
		ev.keycode = code
		ev.pressed = pressed
		Input.parse_input_event(ev)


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
