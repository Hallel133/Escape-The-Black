extends Node
## A party of four end to end: four real game processes on this machine
## (a host and three clients over ENet) go through what is different with
## more than two, and through being caught in the middle of something.
##
##   tools/run_party_test.sh          (starts all four and checks them)

func _ready() -> void:
	var d := Driver.new()
	d.name = "PartyTestDriver"
	var args := OS.get_cmdline_user_args()
	d.port = int(args[1]) if args.size() > 1 else 0
	get_tree().root.add_child.call_deferred(d)


class Driver extends Node:
	const N := 4
	var port := 0
	var failures := 0
	var me := 0
	var _counts := {}
	var _args := {}

	func check(ok: bool, what: String) -> void:
		print(("  ok   " if ok else "  FAIL ") + "[%d] %s" % [me, what])
		if not ok:
			failures += 1

	func _ready() -> void:
		process_mode = Node.PROCESS_MODE_ALWAYS
		GameState.skip_intro = true
		GameState.difficulty = GameState.Difficulty.NORMAL
		SewerMarks.path = "user://sewer_party_%d.json" % OS.get_process_id()
		Net.event_received.connect(func(n: String, a: Array):
			_counts[n] = int(_counts.get(n, 0)) + 1
			_args[n] = (_args.get(n, []) as Array) + [a])
		await _run()
		print("PASS" if failures == 0 else "FAIL (%d)" % failures)
		if FileAccess.file_exists(SewerMarks.path):
			DirAccess.remove_absolute(SewerMarks.path)
		get_tree().quit(0 if failures == 0 else 1)

	func seconds(t: float) -> void:
		await get_tree().create_timer(t, true, false, true).timeout

	func until(cond: Callable, limit: float) -> bool:
		var t := 0.0
		while not cond.call() and t < limit:
			await get_tree().process_frame
			t += get_process_delta_time()
		return cond.call()

	## Tells the others something, waits for the same from all of them, and
	## returns what they sent.
	func together(name: String, args: Array = []) -> Array:
		Net.send(name, args)
		if not await until(func(): return int(_counts.get(name, 0)) >= Net.peers.size(), 90.0):
			check(false, "waiting for the others at '%s' (%d of %d)" % [name, int(_counts.get(name, 0)), Net.peers.size()])
		return _args.get(name, [])

	func main() -> Node:
		return get_tree().get_first_node_in_group("main")

	func in_game() -> bool:
		var m := main()
		return m != null and m.player != null and m.partners.size() == N - 1 \
			and not m.player.input_locked and get_tree().current_scene == m

	func id_at(slot: int) -> int:
		return Net.ids()[slot]

	func signature(m: Node) -> String:
		var items := []
		for p in m.island.dyn.get_children():
			if p is Pickup or p is NoiseTrap or p is Food:
				items.append("%s@%d,%d" % [p.get_class(), roundi(p.position.x * 10), roundi(p.position.z * 10)])
		var ids := Net._nodes.keys()
		ids.sort()
		items.sort()
		return "%d things %d synced %d" % [items.size(), ids.size(), hash(items) + hash(ids)]

	## Pushes every control for `time` seconds; how far did that get you
	## (over the ground)? (Not counting the first `grace` seconds.)
	func struggle(m: Node, time: float) -> float:
		var from: Vector3 = m.player.global_position
		var most := 0.0
		var t := 0.0
		Input.action_press("move_forward")
		Input.action_press("sprint")
		while t < time:
			await get_tree().physics_frame
			t += get_physics_process_delta_time()
			if fmod(t, 0.5) < 0.02:
				Input.action_press("jump")
			else:
				Input.action_release("jump")
			var d: Vector3 = m.player.global_position - from
			most = maxf(most, Vector2(d.x, d.z).length())
		for a: String in ["move_forward", "sprint", "jump"]:
			Input.action_release(a)
		return most

	func _run() -> void:
		if port == 0:
			check(Net.host() == "", "a room opens")
			print("PORT %d" % Net.port)
			check(await until(func(): return Net.count() == N, 90.0), "all four are in the room")
			await seconds(0.5)
			Net.start_game()
		else:
			await seconds(0.3)
			Net.join("127.0.0.1:%d" % port)
		if not await until(in_game, 300.0):
			check(false, "in the game")
			return
		me = Net.slot_of()
		var m := main()
		var island: Island = m.island
		m.caveman.enabled = false
		check(GameState.party() == 4 and Net.name_of(id_at(2), true) == "Player 3", "a party of four, numbered the same for all")
		var sigs := await together("sig", [signature(m), me])
		var slots := [me]
		for s: Array in sigs:
			slots.append(s[1])
			check(s[0] == signature(m), "the same island as player %d (%s)" % [int(s[1]) + 1, s[0]])
		slots.sort()
		check(slots == [0, 1, 2, 3], "everyone has their own number")
		check(m.caveman.net_puppet == (me != 0) and (me != 0 or m.caveman.players.size() == 4), "he runs on the host and hunts all four")

		# Moves: also from client to client.
		var spot := func(k: int) -> Vector3: return island.ground(island.wreck_spawn.x - 3.0 + k * 1.6, island.wreck_spawn.z - 3.0) + Vector3(0, 0.1, 0)
		m.player.teleport_to(spot.call(me))
		await together("moved")
		await seconds(1.0)
		var off := 0.0
		for k in N:
			if k != me:
				off = maxf(off, (m.partners[id_at(k)].global_position as Vector3).distance_to(spot.call(k)))
		check(off < 0.8, "you see all three where they are (%.2f m off)" % off)

		# Things: player 2 takes one, player 3 opens a door, player 4 starts a countdown.
		var thing := ""
		for p in island.dyn.get_children():
			if p is Pickup and p.item_id != "":
				thing = Net.id_of(p)
				break
		var door: Door = null
		for d in island.find_children("*", "Door", true, false):
			if (d as Door).locked_with == "" and not (d as Door).is_open:
				door = d
				break
		await together("things")
		if me == 1:
			m.player.take_item(Net.node(thing))
		elif me == 2:
			door.set_open(true)
		check(await until(func(): return Net.node(thing) == null and door.is_open, 3.0), "what one takes or opens is taken and open for all")
		var station: EscapeStation = get_tree().get_nodes_in_group("stations")[0]
		await together("station")
		if me == 3:
			station.start_sequence("TEST", 60.0, 5.0, 0.1, 0.0, "")
		check(await until(func(): return station.seq_active, 3.0), "a countdown one starts runs for all")
		var steady := true
		for i in 40:
			await seconds(0.05)
			steady = steady and station.seq_active
		check(steady, "without breaking off")
		await together("counted")
		if me == 3:
			station.cancel_sequence()
		check(await until(func(): return not station.seq_active, 3.0), "and stops for all")

		# Player 2 falls from high up and dies of it: down, and down for good.
		await together("fall")
		if me == 1:
			var at: Vector3 = spot.call(1)
			m.player.teleport_to(at + Vector3(0, 26, 0))
			check(await until(func(): return m.player.downed, 8.0), "a deadly fall: you go down")
			check(m._down_t > 20.0, "the countdown starts (%d)" % m._down_t)
			var moved := await struggle(m, 7.0)
			check(moved < 0.2 and m.player.downed and not m.player.knocked_down, "and you can't move while it runs (%.2f m)" % moved)
		else:
			check(await until(func(): return m.partners[id_at(1)].downed, 12.0), "you see player 2 go down")
			m.player.teleport_to(island.player_spawn)
			await seconds(0.5)
			check(m.hud.rescue.marks.size() == 1 and str(m.hud.rescue.marks[0][2]).begins_with("Player 2"), "a mark shows where (%s)" % str(m.hud.rescue.marks))
			var there: Vector3 = m.partners[id_at(1)].global_position
			m.player.teleport_to(there + Vector3(-7, 0.3, 0) if me != 3 else there + Vector3(-13, 0.3, 0))
			await seconds(0.3)
			var near: float = m.player.global_position.distance_to(there)
			check(m.hud.rescue.marks.is_empty() == (near < 10.0), "at %.0f m it is %s" % [near, "gone" if near < 10.0 else "still there"])
		await together("fallen")
		if me == 0:
			check(GameState.day == 1, "one down: the day isn't lost")
			Net.send_to(id_at(1), "revive")
		if me == 1:
			check(await until(func(): return not m.player.downed, 3.0), "a hand up")
			check(await struggle(m, 1.0) > 0.5, "and you can walk again")

		# Player 4 is caught on a ladder: the tower's, then in a sewer shaft.
		await together("ladder")
		if me == 3:
			var ladder: Ladder = null
			for l in island.find_children("*", "Ladder", true, false):
				ladder = l
				break
			for k in 2:
				var foot: Vector3
				if k == 0:
					foot = ladder.path[0]
					m.player.teleport_to(foot)
					await seconds(0.3)
					foot = m.player.global_position
					ladder.interact(m.player)
					await seconds(1.2)
				else:
					var shaft: String = "grate"
					foot = island.underground.shafts[shaft].foot
					m.player.teleport_to(foot)
					await seconds(0.3)
					foot = m.player.global_position
					island.underground.go_up(m.player, shaft, [foot + Vector3(0, 40, 0), foot + Vector3(1, 41, 0)] as Array[Vector3], 0.0)
					await seconds(0.8)
				check(m.player.climbing, "on the %s" % ["tower's ladder", "rungs of a shaft"][k])
				m._go_down(true)
				check(not m.player.climbing, "caught: the climb stops at once")
				check(await until(func(): return m.player.downed, 6.0), "you go down")
				var moved := await struggle(m, 4.0)
				check(moved < 0.2 and m.player.downed and not m.player.climbing and m.player.global_position.distance_to(foot) < 1.0,
					"at its foot, and stay there (%.2f m)" % m.player.global_position.distance_to(foot))
				m._revived(id_at(0))
				await seconds(0.6)
		await together("climbed")

		# Three down: still not lost. All four: lost for all.
		m.player.teleport_to(spot.call(me))
		await together("back")
		if me != 0:
			m._go_down(false)
		check(await until(func(): return m.downed_partners().size() == (3 if me == 0 else 2), 6.0), "three of you are down")
		await seconds(1.5)
		check(GameState.day == 1, "the day isn't lost while one stands")
		await together("three")
		if me == 0:
			m._go_down(false)
		check(await until(func(): return GameState.day == 2, 15.0), "all down: the day is lost for all")
		check(await until(func(): return not m._busy and not m.player.downed and not m.player.input_locked, 15.0), "and you wake up, on your feet")
		var room := 9.0
		await seconds(0.5)
		for r: RemotePlayer in m.partners.values():
			room = minf(room, r.global_position.distance_to(m.player.global_position))
		check(room > 0.3 and m.player.global_position.distance_to(island.player_spawn) < 2.0, "in his hut, not inside each other (%.2f m, %.1f m from the middle)" % [room, m.player.global_position.distance_to(island.player_spawn)])
		await together("day2")

		# One leaves: the other three go on. The host leaves: it is over.
		if me == 3:
			Net.leave()
			return
		check(await until(func(): return m.partners.size() == 2, 8.0), "player 4 leaves, the rest go on")
		check(Net.name_of(id_at(2), true) == "Player 3" and not (me == 0 and m.caveman.players.size() != 3), "with the same numbers")
		await together("three_left")
		await seconds(0.5)
		if me == 0:
			Net.leave()
			await seconds(1.0)
			return
		check(await until(func(): return not Net.active, 15.0), "the host leaves: the game is over")
