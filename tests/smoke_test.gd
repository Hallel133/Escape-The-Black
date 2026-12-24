extends Node
## Headless smoke test. Run:
##   godot --headless --path . res://tests/smoke_test.tscn
## Exits with code 0 when every check passes, 1 otherwise.

var _failures := 0
var _endings: Array[String] = []
var main: Node3D


func _ready() -> void:
	get_tree().create_timer(900.0).timeout.connect(func():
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
	main.play_endings = false  # cutscenes are checked on their own at the end
	PlayerActions.instant = true  # animated actions are timed on their own below
	GameState.escaped.connect(func(e): _endings.append(e))

	print("World")
	check(island.nav.navigation_mesh.get_polygon_count() > 100, "navmesh baked (%d polygons)" % island.nav.navigation_mesh.get_polygon_count())
	check(island.height_at(0, 0) > 0.5, "hut stands above the sea")
	check(island.forest.trees_planted > 150, "forest planted (%d trees)" % island.forest.trees_planted)
	check(island.north_shore_z < -30.0, "north shore found (z=%.1f)" % island.north_shore_z)
	check(island.find_child("*Dock*", true, false) == null and not island.locations.has("Dock") and not ("dock_start_z" in island), "the dock is gone")
	for id in ["planks", "nails", "hammer", "sparkplug", "fuel", "battery", "wire", "fuse", "booster", "idol",
			"machete", "rope", "tarp", "lens", "oil", "lighter", "key", "crowbar"]:
		check(island.count_items(id) == 1, "one %s on the island" % id)
	check(island.count_items("crystal") == 3, "three crystals on the island")
	check(island.count_items("flaregun") == 2, "two flare guns on the island")
	check(get_tree().get_nodes_in_group("stations").size() == 5, "five escape stations")
	check(get_tree().get_nodes_in_group("food").size() >= 15, "food grows on the island (%d)" % get_tree().get_nodes_in_group("food").size())
	var outside := island.all_spots().filter(func(sp): return not island.in_bounds(sp.pos))
	check(outside.is_empty(), "every item spot is inside the walkable area (%d outside)" % outside.size())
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

	print("Barrier")
	# Walk (and jump) north off the beach: the island's barrier stops you.
	var back_to := player.global_position
	player.teleport_to(island.ground(0.0, island.north_shore_z + 3.0) + Vector3(0, 0.1, 0))
	player.set_look(0.0)
	await frames(2)
	Input.action_press("move_forward")
	Input.action_press("sprint")
	for i in 6:
		Input.action_press("jump")
		await frames(2)
		Input.action_release("jump")
		await seconds(0.6)
	Input.action_release("sprint")
	Input.action_release("move_forward")
	await seconds(0.8)
	var r := Vector2(player.global_position.x, player.global_position.z).length()
	check(r <= Island.PLAY_RADIUS + 0.5 and island.height_at(player.global_position.x, player.global_position.z) >= -0.65 and player.is_on_floor(), "the barrier holds, even jumping (r=%.1f, y=%.2f, ground %.2f)" % [r, player.global_position.y, island.height_at(player.global_position.x, player.global_position.z)])
	player.teleport_to(back_to)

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

	# Put the player on the open beach in front of him with the flashlight on.
	var beach_a := island.ground(0.0, island.north_shore_z + 9.0) + Vector3(0, 0.1, 0)
	var beach_b := island.ground(0.0, island.north_shore_z + 3.0) + Vector3(0, 0.1, 0)
	caveman.enabled = false
	caveman.reset_to(beach_a)
	caveman._ignore_sight_t = 0.0
	caveman.rotation.y = PI  # face -Z (towards the sea, and the player)
	player.teleport_to(beach_b)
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
	GameState.debug.god = true
	caveman.enabled = true
	var head_i := caveman.skeleton.find_bone("head")
	var head_y0 := (caveman.skeleton.global_transform * caveman.skeleton.get_bone_global_pose(head_i)).origin.y
	caveman.stun(Vector3(1, 0, 0))
	check(caveman.state == Caveman.State.STUNNED, "flare stuns him")
	check(caveman.ragdoll != null and caveman.ragdoll.is_limp, "he goes limp: his body is a ragdoll now")
	await seconds(2.0)
	var head_b := caveman.ragdoll.body("head")
	check(head_b.global_position.y < head_y0 - 0.7, "he crumples to the ground (head %.2f m -> %.2f m)" % [head_y0, head_b.global_position.y])
	var lowest := INF
	for pb: PhysicalBone3D in caveman.ragdoll.bones.values():
		lowest = minf(lowest, pb.global_position.y)
	check(lowest > caveman.global_position.y - 0.4, "and lies on the ground, not through it (%.2f vs %.2f)" % [lowest, caveman.global_position.y])
	caveman._stun_t = Caveman.GET_UP_TIME + 1.0
	await seconds(1.8)
	check(not caveman.ragdoll.is_limp and caveman.state == Caveman.State.STUNNED, "he drags himself onto his knees, dazed")
	var up_t := await _until(func(): return caveman.state != Caveman.State.STUNNED, 6.0)
	check(caveman.state == Caveman.State.SEARCH and up_t > 1.0, "then he gets up (%.1f s) and hunts again" % up_t)
	caveman.reset_to(player.global_position + Vector3(4.0, 0, 0))
	caveman._last_seen = player.global_position
	caveman._since_seen = 0.0
	caveman._enter(Caveman.State.CHASE)
	await seconds(1.2)
	check(caveman._look.influence > 0.5, "chasing, his head turns to you (%.2f)" % caveman._look.influence)
	caveman.flinch()
	check(caveman._current_anim == "hit_react", "a burst right by him makes him flinch")
	GameState.debug.god = false
	caveman.reset_to(island.far_waypoint(player.global_position))
	caveman.enabled = false

	print("Tower ladder")
	var up := island.ladder_up
	var top_y := island.ladder_down.global_position.y
	player.teleport_to(up.global_position + Vector3(0, 0.1, -0.7))
	up.interact(player)
	check(player.climbing and player.input_locked, "climbing locks the controls")
	await frames(3)
	check(player.global_position.y < top_y - 3.0, "no teleport: still at the bottom after 3 frames")
	var climb_t := await _climb_time(player)
	check(climb_t > 2.0, "climbing up takes time (%.1f s)" % climb_t)
	check(player.global_position.distance_to(up.destination()) < 0.3, "reached the platform")
	await seconds(0.4)
	check(player.global_position.y > top_y - 0.3 and not player.input_locked, "standing on the platform")
	island.ladder_down.interact(player)
	climb_t = await _climb_time(player)
	check(climb_t > 2.0 and player.global_position.distance_to(island.ladder_down.destination()) < 0.3, "climbed back down (%.1f s)" % climb_t)
	up.interact(player)
	await frames(10)
	player.teleport_to(island.player_spawn)
	check(not player.climbing, "a teleport (caught) cancels a climb")
	player.input_locked = false

	print("Escape routes")
	var boat: BoatStation = _station(BoatStation)
	var mono: MonolithStation = _station(MonolithStation)
	var mount: BoosterMount = _find(island, BoosterMount)

	check(boat == island.boat_station and boat == island.wreck, "the boat you repair is the wreck you washed up in")
	check(boat.global_position.distance_to(island.wreck_spawn) < 6.0, "the wreck is next to the day 1 start")
	check(not boat._patch.visible and boat._nail_groups().all(func(g): return not g.visible), "the hull starts holed")
	player.teleport_to(island.wreck_spawn)
	player.set_held("hammer")
	boat.interact(player)
	check(not GameState.progress.boat_hull, "steps go in order: no hammering before planks and nails")
	player.set_held("planks")
	boat.interact(player)
	check(player.held == "", "planks are used up")
	check(boat._patch.visible and boat._nail_groups().all(func(g): return not g.visible), "the patch covers the hole")

	# Every route, step by step, with its own items.
	for route: String in GameState.ROUTES:
		var station := _route_station(route)
		check(station != null, "%s: station exists" % route)
		player.teleport_to(_near(island, station))
		var guard := 0
		while not GameState.route_ready(route) and guard < 20:
			guard += 1
			var st := GameState.next_step(route)
			if st.item == "bamboo":
				# Raft poles come from the bamboo grove (needs the machete).
				player.teleport_to(_near(island, island.bamboo_stand))
				player.set_held("machete")
				var before := island.count_items("bamboo")
				island.bamboo_stand._cooldown = 0.0
				island.bamboo_stand.interact(player)
				check(island.count_items("bamboo") == before + 1, "machete cuts a bundle of bamboo")
				var poles: Pickup = _nearest_pickup(island, "bamboo", player.global_position)
				poles.interact(player)
				check(player.held == "bamboo" and island.count_items("machete") >= 1, "taking the poles puts the machete down")
				player.teleport_to(_near(island, station))
			else:
				player.set_held(st.item)
			if st.get("at", "") == "tower":
				mount.interact(player)
			else:
				station.interact(player)
			check(GameState.step_done(st) or int(GameState.progress[st.flag]) > 0, "%s: %s" % [route, st.label])
			if st.get("keep", false):
				check(player.held == st.item, "%s: the %s is kept" % [route, st.item])
		check(GameState.route_ready(route), "%s: route ready (%d/%d)" % [route, GameState.route_count(route)[0], GameState.route_count(route)[1]])
	check(boat._nail_groups().size() == 3 and boat._nail_groups().all(func(g): return g.visible), "the patch is nailed")
	check(island.count_items("bamboo") == 0, "the raft used all the bamboo poles")

	print("Animated actions")
	PlayerActions.instant = false
	player.teleport_to(island.wreck_spawn)
	await frames(2)
	# Hammering: three real blows, a group of nails per blow, counted at the end.
	GameState.progress.boat_hull = false
	boat._refresh()
	player.set_held("hammer")
	var act_t0 := Time.get_ticks_msec()
	boat.interact(player)
	await seconds(0.25)
	check(player.acting and not GameState.progress.boat_hull, "hammering: it doesn't count straight away")
	var shown := [0]
	var seen_partial := false
	while player.acting and Time.get_ticks_msec() - act_t0 < 6000:
		await get_tree().process_frame
		var n := boat._nail_groups().filter(func(g): return g.visible).size()
		if n > 0 and n < 3:
			seen_partial = true
	var took := (Time.get_ticks_msec() - act_t0) / 1000.0
	check(GameState.progress.boat_hull and player.held == "hammer" and took > 1.5, "hammering takes real time and counts at the end (%.1f s)" % took)
	check(seen_partial, "each blow drives in another group of nails")
	# Pouring, cancelled by a catch: nothing counts and you keep the can.
	GameState.progress.boat_fuel = false
	player.set_held("fuel")
	boat.interact(player)
	await seconds(0.9)
	check(player.acting and player.hand.rotation.z < -0.5, "pouring: the can is tipped over the motor")
	player.teleport_to(island.wreck_spawn)
	await frames(2)
	check(not player.acting and not GameState.progress.boat_fuel and player.held == "fuel", "caught mid-pour: nothing counts, you keep the can")
	act_t0 = Time.get_ticks_msec()
	boat.interact(player)
	while player.acting and Time.get_ticks_msec() - act_t0 < 6000:
		await get_tree().process_frame
	took = (Time.get_ticks_msec() - act_t0) / 1000.0
	check(GameState.progress.boat_fuel and player.held == "" and took > 2.0, "pouring the fuel takes time, then the tank is full (%.1f s)" % took)
	check(player.hand.position.distance_to(PlayerActions.HAND_POS) < 0.01, "the hand is back in place afterwards")
	# Again, to make sure it works more than once.
	GameState.progress.boat_fuel = false
	player.set_held("fuel")
	boat.interact(player)
	await seconds(4.0)
	check(GameState.progress.boat_fuel and not player.acting, "and it works again the second time")
	PlayerActions.instant = true

	var expect := {"boat": "boat", "radio": "radio", "ritual": "aliens", "raft": "raft", "beacon": "beacon"}
	for route: String in expect:
		var station := _route_station(route)
		player.teleport_to(_near(island, station))
		player.set_held("")
		if not GameState.route_ready(route):
			# The lighthouse flame went out when we walked away: light it again.
			player.set_held(GameState.next_step(route).item)
		if not station.seq_active:
			station.interact(player)
		var wait_seq := 0.0
		while not station.seq_active and wait_seq < 8.0:
			await get_tree().process_frame
			wait_seq += get_process_delta_time()
		check(station.seq_active, "%s: final sequence running" % route)
		if route == "raft":
			# Pushing off: you are on the raft, and it really moves out.
			var raft_from := station.global_position
			await seconds(1.5)
			check(player.riding and player.ride_node == station and player.global_position.distance_to(player.ride_seat_world()) < 0.05, "raft: you are aboard while it clears the breakers")
			check(station.global_position.distance_to(raft_from) > 0.5, "raft: it moves out through the surf")
		station.seq_time = 0.2
		await seconds(0.5)
		check(_endings.has(expect[route]), "%s ending reached" % expect[route])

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
	# Without the satchel a second item swaps with the one in your hand.
	player.set_held("rope")
	island.spawn_pickup("lens", player.global_position).interact(player)
	check(player.held == "lens" and player.pocket == "" and island.count_items("rope") >= 1, "one hand: picking up swaps items")

	print("Satchel (rarest leaf)")
	tree.apply_fate("satchel")
	check(GameState.two_hands, "satchel: you can carry two items")
	player.set_held("oil")
	player.set_pocket("")
	island.spawn_pickup("lighter", player.global_position).interact(player)
	check(player.held == "lighter" and player.pocket == "oil", "the second item goes in the satchel")
	player.swap_items()
	check(player.held == "oil" and player.pocket == "lighter", "swap hand and satchel")

	print("Hunger and health")
	main._busy = false
	main.hud.ended = false
	player.input_locked = false
	player.helpless = false  # (that was the end of a run; this one goes on)
	GameState.day = 2
	GameState.set_health(GameState.MAX_HEALTH)
	GameState.set_hunger(GameState.MAX_HUNGER)
	await seconds(1.0)
	check(GameState.hunger < GameState.MAX_HUNGER, "hunger drains over time (%.2f)" % GameState.hunger)
	var food: Food = get_tree().get_nodes_in_group("food")[0]
	GameState.set_hunger(30.0)
	PlayerActions.instant = false
	player.teleport_to(food.global_position + Vector3(1.2, 0.1, 0))
	await frames(2)
	food.interact(player)
	await seconds(0.5)
	check(player.acting and GameState.hunger <= 30.0, "eating: bite by bite (not counted yet)")
	await seconds(2.0)
	PlayerActions.instant = true
	check(GameState.hunger > 30.0 and not player.acting, "eating fills the hunger bar (%.1f)" % GameState.hunger)
	main.survival._starve_t = 0.05
	GameState.set_hunger(0.0)
	await seconds(0.3)
	check(GameState.health < GameState.MAX_HEALTH, "starving hurts (%d)" % GameState.health)
	GameState.set_hunger(50.0)
	GameState.set_health(GameState.MAX_HEALTH)
	var ghosts_before: int = main.hud.survival._hearts_box.get_child_count()
	GameState.hurt(1, "test")
	check(main.hud.survival._hearts_box.get_child_count() > ghosts_before, "losing health: the lost piece of the heart breaks away")
	GameState.set_health(GameState.MAX_HEALTH)
	tree.apply_fate("curse")
	check(GameState.health == GameState.MAX_HEALTH - 8, "the curse burns 2 hearts (%d)" % GameState.health)
	caveman.enabled = false

	print("Jumping")
	var flat := island.ground_v(Island.CIRCLE + Vector2(6, 5)) + Vector3(0, 0.1, 0)
	player.teleport_to(flat)
	GameState.set_health(GameState.MAX_HEALTH)
	await seconds(0.5)
	var ground_y := player.global_position.y
	Input.action_press("jump")
	await frames(2)
	Input.action_release("jump")
	var peak := ground_y
	var t := 0.0
	var pressed_again := false
	while t < 1.5:
		await get_tree().physics_frame
		t += get_physics_process_delta_time()
		peak = maxf(peak, player.global_position.y)
		if not pressed_again and t > 0.2:
			pressed_again = true  # a second jump in the air does nothing
			Input.action_press("jump")
			await frames(2)
			Input.action_release("jump")
	check(peak - ground_y > 0.6 and peak - ground_y < 1.4, "jump: about a metre up, no double jump (%.2f m)" % (peak - ground_y))
	check(player.is_on_floor() and absf(player.global_position.y - ground_y) < 0.15, "lands back on the ground")
	check(GameState.health == GameState.MAX_HEALTH and not player.knocked_down, "a normal jump doesn't hurt")

	print("Falling")
	# Somewhere under open sky (no roof, branch or shelter over it).
	var drop_at := flat
	var space := player.get_world_3d().direct_space_state
	for k in 24:
		var c := island.ground_v(Island.CIRCLE + Vector2(6, 5) + Vector2(4.0 * (k % 6), 4.0 * (k / 6))) + Vector3(0, 0.1, 0)
		var clear := island.surface_at(c) != "water"
		for o in [Vector3.ZERO, Vector3(0.7, 0, 0), Vector3(-0.7, 0, 0), Vector3(0, 0, 0.7), Vector3(0, 0, -0.7)]:
			var q := PhysicsRayQueryParameters3D.create(c + o + Vector3(0, 14, 0), c + o + Vector3(0, -1, 0), player.collision_mask)
			var hit := space.intersect_ray(q)
			clear = clear and hit and absf(hit.position.y - c.y) < 0.5
		if clear:
			drop_at = c
			break
	var hits := [0]
	var count_hits := func(_v, c): if c < 0: hits[0] += 1
	GameState.health_changed.connect(count_hits)
	player.teleport_to(drop_at + Vector3(0, 7.0, 0))
	t = 0.0
	while not player.knocked_down and t < 3.0:
		await get_tree().physics_frame
		t += get_physics_process_delta_time()
	await seconds(0.4)
	check(player.knocked_down and player.input_locked and player.head.position.y < 0.8, "a hard landing knocks you down (head at %.2f m)" % player.head.position.y)
	var lost := GameState.MAX_HEALTH - GameState.health
	check(lost >= 9 and lost <= 13 and hits[0] == 1, "a 7 m fall costs about three hearts, once (%d quarters, %d hits)" % [lost, hits[0]])
	await seconds(1.0)
	check(player.knocked_down, "you stay down for a moment")
	t = 0.0
	while player.knocked_down and t < 7.0:
		await get_tree().physics_frame
		t += get_physics_process_delta_time()
	check(not player.knocked_down and not player.input_locked and absf(player.head.position.y - Player.STAND_EYE) < 0.05, "then you get up and can move again")
	GameState.set_health(GameState.MAX_HEALTH)
	hits[0] = 0
	player.teleport_to(drop_at + Vector3(0, 2.6, 0))
	await seconds(2.5)
	check(GameState.MAX_HEALTH - GameState.health <= 1 and hits[0] <= 1, "a 2.5 m drop is a scratch at most (%d)" % (GameState.MAX_HEALTH - GameState.health))
	check(Survival.fall_damage(2.0) == 0 and Survival.fall_damage(5.0) >= 4 and Survival.fall_damage(9.0) > Survival.fall_damage(7.0), "damage grows with the height")
	check(Survival.fall_damage(12.0) >= GameState.MAX_HEALTH and Survival.fall_damage(9.0, "tower") < GameState.MAX_HEALTH, "from above ~10 m a fall kills")
	check(Survival.fall_damage(7.0, "sand") < Survival.fall_damage(7.0) and Survival.fall_damage(7.0, "grass", true) < Survival.fall_damage(7.0) and Survival.fall_damage(20.0, "water") == 0, "sand and bent knees soften it; water catches you")
	GameState.set_health(GameState.MAX_HEALTH)
	GameState.health_changed.disconnect(count_hits)
	t = 0.0
	while player.knocked_down and t < 7.0:
		await get_tree().physics_frame
		t += get_physics_process_delta_time()
	player.teleport_to(drop_at + Vector3(0, 9.0, 0))
	await seconds(0.6)
	player.teleport_to(drop_at)
	check(not player.knocked_down and not player.input_locked, "being moved (caught) mid-fall cancels the fall animation")

	print("Roofs")
	var hut := island.ground_v(Island.HUT)
	var down_ray := PhysicsRayQueryParameters3D.create(hut + Vector3(0, 12, 0), hut + Vector3(0, 0.5, 0), GameState.L_ROOF)
	var roof_hit := player.get_world_3d().direct_space_state.intersect_ray(down_ray)
	check(not roof_hit.is_empty() and roof_hit.position.y > hut.y + 2.3, "the hut has a solid roof")
	player.teleport_to(hut + Vector3(1.0, 5.5, 0))
	await seconds(1.5)
	check(player.global_position.y > hut.y + 2.3, "you stand on the roof, not fall through it (y=%.1f)" % (player.global_position.y - hut.y))
	await seconds(3.0)
	var nav_map := player.get_world_3d().navigation_map
	var inside := NavigationServer3D.map_get_closest_point(nav_map, hut + Vector3(0, 0.3, 0))
	check(inside.distance_to(hut) < 0.8, "the room under the roof is still walkable for him")
	for room: Vector2 in [Island.RADIO, Island.SHED, Island.BUNKER]:
		var c3 := island.ground_v(room)
		var hit := player.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(c3 + Vector3(0, 12, 0), c3 + Vector3(0, 0.5, 0), GameState.L_ROOF))
		check(not hit.is_empty(), "roof over %s" % room)

	print("Fear")
	player.teleport_to(flat)
	main.hud.afraid = false
	caveman.reset_to(flat + Vector3(18, 0, 0))
	caveman._enter(Caveman.State.PATROL)
	await seconds(0.3)
	check(not main.hud.afraid, "at 18 m: not yet afraid")
	caveman.global_position = flat + Vector3(10, 0, 0)
	await seconds(0.3)
	check(main.hud.afraid, "at 10 m: afraid, heart pounding")
	caveman.global_position = flat + Vector3(18, 0, 0)
	await seconds(0.3)
	check(main.hud.afraid, "back at 18 m: still afraid (no flicker at the edge)")
	caveman.global_position = flat + Vector3(26, 0, 0)
	await seconds(0.3)
	check(not main.hud.afraid, "at 26 m: calm again")

	print("Flare gun")
	# On the open beach path, so nothing stands between you and him.
	caveman.enabled = false
	var shoot_from := island.ground(0.0, island.north_shore_z + 3.0) + Vector3(0, 0.1, 0)
	caveman.reset_to(island.ground(0.0, island.north_shore_z + 15.0))
	caveman._enter(Caveman.State.PATROL)
	player.teleport_to(shoot_from)
	await frames(4)
	var aim := caveman.global_position + Vector3(0, 1.2, 0) - (player.global_position + Vector3(0, Player.STAND_EYE, 0))
	player.set_look(atan2(-aim.x, -aim.z), atan2(aim.y, Vector2(aim.x, aim.z).length()))
	player.set_held("flaregun")
	var shot: FlareShot = player._fire_flare()
	var hit_count := [0]
	var hit_what := [null]
	shot.hit.connect(func(c, _p):
		hit_count[0] += 1
		hit_what[0] = c)
	await frames(2)
	check(not shot.done and caveman.state != Caveman.State.STUNNED and shot.global_position.distance_to(player.global_position) < 6.0, "the flare is flying through the world (not an instant hit)")
	t = 0.0
	while not shot.done and t < 3.0:
		await get_tree().physics_frame
		t += get_physics_process_delta_time()
	check(shot.done and t > 0.15, "it takes time to get there (%.2f s)" % t)
	check(caveman.state == Caveman.State.STUNNED and hit_count[0] == 1, "it hits him and stuns him, once (hit %s at %.1f m)" % [hit_what[0], shot.global_position.distance_to(caveman.global_position)])
	await frames(10)
	check(hit_count[0] == 1, "no second hit")
	caveman.reset_to(island.far_waypoint(player.global_position))
	player.set_look(0.0, -0.9)
	player.set_held("flaregun")
	var miss: FlareShot = player._fire_flare()
	t = 0.0
	while not miss.done and t < 3.0:
		await get_tree().physics_frame
		t += get_physics_process_delta_time()
	var ground_at := island.height_at(miss.global_position.x, miss.global_position.z)
	check(miss.done and absf(miss.global_position.y - ground_at) < 0.6, "a miss bursts where it hits the ground")
	await seconds(1.0)
	check(is_instance_valid(miss) and miss._light.light_energy > 0.2, "and keeps burning there")
	caveman.enabled = false
	print("Faint")
	var day_was := GameState.day
	player.teleport_to(island.wreck_spawn)
	GameState.hurt(GameState.health, "test")
	await seconds(8.5)
	check(GameState.day == day_was + 1, "fainting costs a day (%d -> %d)" % [day_was, GameState.day])
	check(player.global_position.distance_to(island.player_spawn) < 1.0, "you wake up in his hut")
	check(GameState.health == 12 and GameState.hunger >= 59.0, "you wake up weak and hungry (%d/20, %.0f food)" % [GameState.health, GameState.hunger])
	check(not player.input_locked, "and can move again")

	print("Voice")
	for id in Sfx.VOICE:
		check(ResourceLoader.exists(Sfx.VOICE_DIR + id + ".ogg"), "narration %s" % id)

	print("Riding out (first person)")
	main.play_endings = true
	for e: String in ["boat", "raft", "radio", "aliens", "beacon"]:
		main._busy = false
		player.end_ride()
		player.input_locked = true
		var near := {"boat": island.wreck_spawn, "raft": island.raft_station.global_position - Vector3(island.raft_station.global_position.x, 0, island.raft_station.global_position.z).normalized() * 3.0,
			"radio": island.ground_v((Island.RADIO + Island.TOWER) * 0.5 + Vector2(0, -4)), "aliens": island.ground_v(Island.CIRCLE + Vector2(4, 4)),
			"beacon": island.beacon_station.global_position + Vector3(2.0, 0, 2.0)}
		var start_at: Vector3 = near[e]
		player.global_position = island.ground(start_at.x, start_at.z) + Vector3(0, 0.1, 0)
		var ride := EndingCutscene.new()
		main.add_child(ride)
		ride.setup(main)
		ride.play(e)
		var waited := 0.0
		while not (player.riding and ride.vehicle and player.ride_node == ride.vehicle) and waited < 40.0 and not ride._done:
			await get_tree().process_frame
			waited += get_process_delta_time()
		check(player.riding and ride.vehicle != null and player.ride_node == ride.vehicle, "%s: you get on the vehicle (%.1f s)" % [e, waited])
		if player.riding and ride.vehicle:
			var v_from := ride.vehicle.global_position
			# Measure at the very end of each frame (what gets drawn).
			var probe := SeatProbe.new()
			probe.player = player
			main.add_child(probe)
			var tt := 0.0
			while tt < 12.0 and not ride._done:
				await get_tree().process_frame
				tt += get_process_delta_time()
			var worst := probe.worst
			probe.queue_free()
			var moved := ride.vehicle.global_position.distance_to(v_from)
			check(worst < 0.02 and moved > 12.0, "%s: you stay in your seat while it travels (%.0f m, off by %.3f m)" % [e, moved, worst])
		ride.skip()
		var w2 := 0.0
		while not ride._done and w2 < 10.0:
			await get_tree().process_frame
			w2 += get_process_delta_time()
		check(ride._done, "%s: the ride ends in the victory" % e)
		ride.queue_free()
		await frames(2)

	print("Ending cutscenes")
	for e: String in EndingCutscene.ENDINGS:
		var cut := EndingCutscene.new()
		main.add_child(cut)
		cut.setup(main)
		cut.play(e)
		await seconds(1.2)
		var first_person: bool = e in EndingCutscene.RIDES
		var showing: bool = (player.camera.current and not main.hud._root.visible) if first_person else (cut.cam.current and main.hud.cinematic)
		check(showing, "%s: the ending is playing (%s)" % [e, "first person" if first_person else "cutscene"])
		cut.skip()
		var waited := 0.0
		while not cut._done and waited < 6.0:
			await get_tree().process_frame
			waited += get_process_delta_time()
		check(cut._done and not main.hud.cinematic, "%s: skipping ends it (%.1f s)" % [e, waited])
		cut.queue_free()
		await frames(2)


	print("Sewer and the other island")
	await _sewer(island, player, caveman)

	print("Sounds")
	for n: String in ["ambient", "sewer", "wind", "drone", "chase", "jumpscare", "roar", "whisper", "cave_step", "step_metal_0", "step_water_3", "scrape", "beep"]:
		check(Sfx.get_stream(n) is AudioStreamOggVorbis, "rendered sound: %s" % n)
	check((Sfx.get_stream("sewer") as AudioStreamOggVorbis).loop and not (Sfx.get_stream("jumpscare") as AudioStreamOggVorbis).loop, "ambience loops, one-shots don't")
	for b: String in ["SFX", "Ambience", "Music", "Voice"]:
		check(AudioServer.get_bus_index(b) != -1, "audio bus %s" % b)
	check(island.surface_at(island.underground.shafts["grate"].foot) == "concrete" and island.surface_at(island.ground(0, island.north_shore_z + 1.0)) == "sand", "footsteps know the ground (concrete below, sand on the beach)")

	print("Metal")
	var steel := Assets.metal("lib_steel") as ORMMaterial3D
	check(steel != null and steel.metallic == 1.0 and steel.orm_texture != null, "steel is a real metal (textured ORM, metallic)")
	if steel and steel.orm_texture:
		var orm := steel.orm_texture.get_image()
		if orm.is_compressed():
			orm.decompress()
		var bsum := 0.0
		for k in 64:
			bsum += orm.get_pixel((k * 37) % orm.get_width(), (k * 53) % orm.get_height()).b
		check(bsum / 64.0 > 0.6, "its texture marks it as metal, but for the rust specks (%.2f)" % (bsum / 64.0))
	var brass := Assets.metal("lib_brass") as BaseMaterial3D
	check(brass.albedo_color.r > brass.albedo_color.b * 1.5, "brass is tinted gold")
	var plug := Assets.instance("item_sparkplug")
	var plug_metal := false
	for mi in plug.find_children("*", "MeshInstance3D", true, false):
		for i in (mi as MeshInstance3D).mesh.get_surface_count():
			var o := (mi as MeshInstance3D).get_surface_override_material(i) as BaseMaterial3D
			plug_metal = plug_metal or (o != null and o.metallic >= 0.99 and o is ORMMaterial3D)
	plug.free()
	check(plug_metal, "the spark plug's steel is swapped for the real metal finish")
	check(island.surface_at(Vector3(Island.TOWER.x, island.height_at(Island.TOWER.x, Island.TOWER.y) + 9.15, Island.TOWER.y)) == "metal", "the tower deck rings like metal underfoot")

	print("Nightmare")
	await _nightmare(island, player, caveman)


func _until(cond: Callable, limit: float) -> float:
	var t := 0.0
	while not cond.call() and t < limit:
		await get_tree().physics_frame
		t += get_physics_process_delta_time()
	return t


func _sewer(island: Island, player: Player, caveman: Caveman) -> void:
	var ug := island.underground
	var far := island.far_island
	player.input_locked = false
	caveman.enabled = false
	check(ug.connected(), "the maze joins both ways in to the tunnel east")
	check(island.count_items("sewer_key") == 1 and ug._open_sides(int((ug.key_pos.x - Underground.ORIGIN.x) / Underground.TILE), int((ug.key_pos.z - Underground.ORIGIN.z) / Underground.TILE)) == 1, "the sewer key lies in a dead end")
	check(ug.nav.navigation_mesh.get_polygon_count() > 20, "the tunnels have their own navmesh (%d polygons)" % ug.nav.navigation_mesh.get_polygon_count())
	# The grate: shut without the crowbar, pried open with it.
	var g := island.sewer_grate
	player.teleport_to(g.global_position + Vector3(0.0, 0.1, 1.2))
	player.set_held("")
	g.interact(player)
	check(not g.opened, "the grate won't budge without a crowbar")
	player.set_held("crowbar")
	await g.interact(player)
	check(g.opened, "the crowbar pries the grate open")
	await seconds(2.5)
	var lid := g.cover()
	var lid_off := Vector2(lid.global_position.x - g.global_position.x, lid.global_position.z - g.global_position.z).length()
	check(lid is RigidBody3D and lid_off > 0.6 and lid.global_position.y > g.global_position.y - 0.3, "the iron lid flips off and lands beside the hole (%.1f m away)" % lid_off)
	check((lid as RigidBody3D).sleeping or (lid as RigidBody3D).linear_velocity.length() < 0.3, "and settles there")
	# Down the shaft into the tunnels.
	GameState.set_health(GameState.MAX_HEALTH)
	g.interact(player)
	var t := await _until(func(): return island.level_of(player.global_position) == 1 and not player.climbing, 15.0)
	check(island.level_of(player.global_position) == 1 and not player.climbing, "climbing down the grate takes you into the sewer (%.1f s)" % t)
	await seconds(0.6)
	check(player.is_on_floor() and player.global_position.y > Underground.Y - 0.5 and island.allowed(player.global_position), "you stand on the tunnel floor, inside the barrier")
	check(main.level == 1, "the sewer's own mood and sound")
	check(GameState.health == GameState.MAX_HEALTH and not player.knocked_down, "climbing down a deep shaft isn't a fall (%d)" % GameState.health)
	# He heard the grate: he follows you down.
	caveman.reset_to(g.global_position + Vector3(4.0, 0.0, 4.0))
	caveman.state = Caveman.State.SEARCH
	caveman.enabled = true
	GameState.debug.god = true
	t = await _until(func(): return caveman.crossing, 30.0)
	check(caveman.crossing, "he goes to the hole to come after you (%.1f s)" % t)
	var climb_dt := await _until(func(): return not caveman.crossing, 20.0)
	check(island.level_of(caveman.global_position) == 1, "he follows you down the shaft")
	check(climb_dt > 3.0 and caveman.global_position.distance_to(ug_foot(island, "grate")) < 0.6, "crouching in and climbing down the rungs takes him time (%.1f s), it isn't a teleport" % climb_dt)
	# Out along the tunnel and up onto the other island.
	var ladder: SewerLadder = null
	for c in ug.get_children():
		if c is SewerLadder and c.shaft == "exit":
			ladder = c
	player.teleport_to(ug.shafts["exit"].foot)
	ladder.interact(player)
	t = await _until(func(): return island.level_of(player.global_position) == 2 and not player.climbing, 15.0)
	check(island.level_of(player.global_position) == 2, "the far shaft comes up on the other island (%.1f s)" % t)
	await seconds(0.8)
	check(player.is_on_floor() and island.allowed(player.global_position), "standing on the other island, inside its shore")
	await seconds(6.0)
	check(island.level_of(caveman.global_position) != 2, "he never comes up onto the other island")
	caveman.enabled = false
	GameState.debug.god = false
	# The box on the dead tree and the laptop inside.
	var lk := far.locker
	player.teleport_to(far.camp + Vector3(2.0, 0.2, 3.0))
	player.set_held("crowbar")
	lk.interact(player)
	check(not lk.opened and not far.terminal.awake, "the box on the tree stays locked without the sewer key")
	player.set_held("sewer_key")
	await lk.interact(player)
	check(lk.opened and far.terminal.awake and player.held == "", "the sewer key opens it: the laptop wakes up")
	far.terminal.interact(player)
	await frames(5)
	var screen: TerminalScreen = null
	for n in get_children() + main.get_tree().root.get_children():
		if n is TerminalScreen:
			screen = n
	check(screen != null and player.input_locked, "the laptop shows the survivors' log")
	if screen:
		screen._skip = true
		await seconds(0.5)
		screen._skip = true
		await seconds(0.5)
		screen._skip = true
		var gone: WeakRef = weakref(screen)
		t = await _until(func(): return gone.get_ref() == null, 10.0)
	check(not player.input_locked, "after the credits you play on")
	# Back down the hatch, along the tunnel, up through the bunker latrine.
	var toilet := island.sewer_toilet
	player.teleport_to(toilet.global_position + Vector3(0, 0.1, 1.0))
	player.set_held("crowbar")
	await toilet.interact(player)
	check(toilet.opened, "the crowbar levers the bunker toilet aside")
	player.set_held("")
	player.teleport_to(island.player_spawn)
	check(island.level_of(player.global_position) == 0, "back on the island")


func _nightmare(island: Island, player: Player, caveman: Caveman) -> void:
	var stun_normal := GameState.by_difficulty(25.0, 20.0, 14.0, 7.0)
	GameState.difficulty = GameState.Difficulty.NIGHTMARE
	check(GameState.nightmare() and GameState.DIFFICULTY_NAMES[GameState.difficulty] == "NIGHTMARE", "NIGHTMARE is the fourth difficulty")
	caveman.state = Caveman.State.CHASE
	var chase := caveman._speed()
	caveman.state = Caveman.State.PATROL
	check(chase > 6.0, "he runs faster (%.1f m/s)" % chase)
	check(GameState.by_difficulty(25.0, 20.0, 14.0, 7.0) < stun_normal * 0.5, "a flare stuns him for less than half as long")
	check(GameState.by_difficulty(1.0, 1.0, 1.0) == 1.0 and GameState.by_difficulty(1.0, 2.0, 3.0) == 3.0, "values without a nightmare setting fall back to Hard")
	main.apply_darkness()
	var lit := 0
	for l: Light3D in get_tree().get_nodes_in_group("world_light"):
		if l.visible:
			lit += 1
	check(get_tree().get_nodes_in_group("world_light").size() > 0 and lit == 0, "every lamp and fire light is out")
	check(main.moon.light_energy == 0.0 and not main._moon_disc.visible, "no moon")
	# The battery drains while the light is on, browns out, then dies.
	player.input_locked = false
	caveman.enabled = false
	player.teleport_to(island.player_spawn)
	player.set_flashlight(true)
	player.battery = 0.15
	await frames(3)
	check(player.flashlight.light_energy < Player.FLASH_ENERGY, "low batteries: the beam browns out")
	player.battery = 0.001
	await seconds(0.5)
	check(player.battery == 0.0 and not player.flashlight_on, "flat batteries: the flashlight dies")
	player.set_flashlight(true)
	check(not player.flashlight_on, "a dead flashlight won't switch on")
	# Fresh batteries bring it back.
	player.set_held("cells")
	await player.change_batteries()
	check(player.battery == 1.0 and player.flashlight_on and player.held == "", "new batteries: the light is back and the Batteries are used up")
	island.spawn_cells(GameState.run_seed + 99)
	check(get_tree().get_nodes_in_group("daily_cells").size() == Island.CELLS_PER_DAY, "fresh batteries turn up each day (%d)" % get_tree().get_nodes_in_group("daily_cells").size())
	GameState.difficulty = GameState.Difficulty.NORMAL
	main.apply_darkness()
	check(main._moon_disc.visible and player.flashlight.light_energy > 0.0, "back on Normal the moon is up again")


func _key(code: int) -> void:
	for pressed in [true, false]:
		var ev := InputEventKey.new()
		ev.physical_keycode = code
		ev.keycode = code
		ev.pressed = pressed
		Input.parse_input_event(ev)


func ug_foot(island: Island, shaft: String) -> Vector3:
	return island.underground.shafts[shaft].foot


## Game time until the player's current climb ends.
func _climb_time(player: Player) -> float:
	var t := 0.0
	while player.climbing and t < 20.0:
		await get_tree().physics_frame
		t += get_physics_process_delta_time()
	return t


func _route_station(route: String) -> EscapeStation:
	for s in get_tree().get_nodes_in_group("stations"):
		if s.route == route:
			return s
	return null


## A spot on the ground about 2 m from a station, on the side facing the island's centre.
func _near(island: Island, node: Node3D) -> Vector3:
	var p := node.global_position
	var to_c := Vector3(-p.x, 0, -p.z).normalized()
	var at := p + to_c * 2.2
	return island.ground(at.x, at.z) + Vector3(0, 0.1, 0)


func _nearest_pickup(island: Island, id: String, from: Vector3) -> Pickup:
	var best: Pickup = null
	for c in island.dyn.get_children():
		if c is Pickup and c.item_id == id and not c.is_queued_for_deletion():
			if best == null or c.global_position.distance_to(from) < best.global_position.distance_to(from):
				best = c
	return best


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



## Runs after everything else each frame and records how far you ever were
## from your seat on the vehicle.
class SeatProbe extends Node:
	var player: Player
	var worst := 0.0

	func _init() -> void:
		process_priority = 10000

	func _process(_delta: float) -> void:
		if player.riding and is_instance_valid(player.ride_node):
			worst = maxf(worst, player.global_position.distance_to(player.ride_seat_world()))
