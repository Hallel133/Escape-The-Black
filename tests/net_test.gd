extends Node
## Co-op end to end: two real game processes on this machine, a host and a
## client, connected over ENet on 127.0.0.1, play through the shared parts
## of the game. Each prints its checks and PASS / FAIL.
##
##   tools/run_net_test.sh            (starts both and checks both)
## or by hand:
##   godot --headless --path . res://tests/net_test.tscn -- host
##   godot --headless --path . res://tests/net_test.tscn -- client <port>

func _ready() -> void:
	# The driver lives on the root: the game's scene changes free this one.
	var d := Driver.new()
	d.name = "NetTestDriver"
	d.role = "host" if OS.get_cmdline_user_args().has("host") else "client"
	var args := OS.get_cmdline_user_args()
	if args.size() > 1:
		d.port = int(args[1])
	get_tree().root.add_child.call_deferred(d)


class Driver extends Node:
	var role := "host"
	var port := 7777
	var failures := 0
	var _events := {}

	func check(ok: bool, what: String) -> void:
		print(("  ok   " if ok else "  FAIL ") + "[%s] %s" % [role, what])
		if not ok:
			failures += 1

	func _ready() -> void:
		process_mode = Node.PROCESS_MODE_ALWAYS
		GameState.skip_intro = true
		Net.event_received.connect(func(n: String, a: Array): _events[n] = a)
		print("Codes")
		var c := Net.encode("192.168.1.23", 7781)
		var back := Net.decode(c)
		check(c.length() == 11 and c[5] == "-" and back == ["192.168.1.23", 7781], "a join code packs the address and port (%s)" % c)
		check(Net.decode("bad") == [] and Net.decode("10.0.0.5:7790") == ["10.0.0.5", 7790], "a typed IP works too, junk doesn't")
		check(Net.decode(c.to_lower().replace("0", "o")) == back, "typing it in lower case or with O for 0 still works")
		var plain := c.replace("-", "")
		check(Net.decode(plain) == back and Net.decode(plain.to_lower()) == back and Net.decode(" " + c.to_lower() + " ") == back, "with or without the dash, capitals or not, spaces around: all the same code")
		var web_forms := ["abc123", "ABC123", "abc-123", "ABC-123", " abc 123 ", "Abc-123"]
		var all_same := true
		for f in web_forms:
			all_same = all_same and Net.web_code(f) == "ABC123"
		check(all_same and Net.show_code("ABC123") == "ABC-123", "browser room codes: abc123 / ABC123 / abc-123 / ABC-123 all work")
		check(Net.web_code("abc12") == "" and Net.web_code("abc-12345") == "", "a code of the wrong length is refused")
		if role == "host":
			await _host()
		else:
			await _client()
		print("PASS" if failures == 0 else "FAIL (%d)" % failures)
		get_tree().quit(0 if failures == 0 else 1)

	func seconds(t: float) -> void:
		await get_tree().create_timer(t, true, false, true).timeout

	func until(cond: Callable, limit: float) -> bool:
		var t := 0.0
		while not cond.call() and t < limit:
			await get_tree().process_frame
			t += get_process_delta_time()
		return cond.call()

	## Waits for the partner's "step" message.
	func step(name: String, limit := 60.0) -> Array:
		await until(func(): return _events.has(name), limit)
		var a: Array = _events.get(name, [])
		_events.erase(name)
		return a

	## Each side wears something of its own (not saved to this device).
	func test_look(who: String) -> Dictionary:
		var l := {}
		for key: String in Look.HOST:
			l[key] = (5 if who == "client" else 1) % Look.count(key)
		return l

	func main() -> Node:
		return get_tree().get_first_node_in_group("main")

	func in_game() -> bool:
		var m := main()
		return m != null and m.player != null and m.island != null and m.partner != null \
			and not m.player.input_locked and get_tree().current_scene == m

	func world_signature() -> String:
		var m := main()
		var items := []
		for p in m.island.dyn.get_children():
			if p is Pickup:
				items.append("%s@%d,%d" % [p.item_id, roundi(p.position.x), roundi(p.position.z)])
		items.sort()
		var ids := Net._nodes.keys()
		ids.sort()
		return "%d items %d synced %s" % [items.size(), ids.size(), str(items.hash() + ids.hash())]

	# --- host -----------------------------------------------------------------

	func _host() -> void:
		print("Host")
		Look._mine = test_look("host")
		var junk := Look.clean({"face": 99, "hat": -1, "top": "x", "nose": NAN, "beard": 3.0, "evil": 1})
		check(junk.size() == Look.HOST.size() and junk["face"] == Look.HOST["face"] and junk["beard"] == 3, "a broken look from the network is repaired")
		var err := Net.host()
		check(err == "" and Net.active and Net.is_host and Net.lan_code != "", "a room opens on this computer (%s)" % Net.lan_code)
		print("PORT %d" % Net.port)
		check(await until(func(): return Net.partner_id != 0, 90.0), "the partner joins")
		Net.start_game()
		check(await until(in_game, 300.0), "both worlds built, the game starts together")
		var m := main()
		var sig := world_signature()
		Net.send("sig", [sig])
		var theirs: Array = await step("sig")
		check(theirs.size() == 1 and theirs[0] == sig, "the same island on both machines (%s)" % sig)

		print("Moving")
		var spot: Vector3 = m.island.wreck_spawn + Vector3(4, 0.1, 2)
		m.player.teleport_to(spot)
		Net.send("moved", [spot])
		var their_spot: Array = await step("moved")
		check(await until(func(): return m.partner.global_position.distance_to(their_spot[0]) < 0.6, 2.0), "the partner's moves show up here (%.2f m off)" % m.partner.global_position.distance_to(their_spot[0]))
		check(m.partner.body != null and m.partner.body.model != null, "as a survivor")
		check(m.partner.look == Look.clean(test_look("client")), "wearing the look they picked")

		print("Items")
		var take: Pickup = null
		for p in m.island.dyn.get_children():
			if p is Pickup:
				take = p
				break
		var take_id := Net.id_of(take)
		m.player.take_item(take)
		Net.send("took", [take_id])
		await step("took_seen")
		m.player.drop_item()
		var dropped := ""
		for p in m.island.dyn.get_children():
			if p is Pickup and str(Net.id_of(p)).begins_with("p"):
				dropped = Net.id_of(p)
		Net.send("dropped", [dropped])
		await step("dropped_seen")

		print("Doors and stations")
		var door_args: Array = await step("door")
		var door := Net.node(door_args[0]) as Door
		check(door != null and await until(func(): return door.is_open, 2.0), "a door the partner opens opens here")
		GameState.set_progress("boat_planks", true)
		Net.send("progress")
		await step("progress_seen")

		print("Caveman")
		var at: Vector3 = m.island.ground_v(Island.CIRCLE + Vector2(12, 3))
		m.caveman.enabled = false
		m.caveman.reset_to(at)
		Net.send("caveman", [at])
		await step("caveman_seen")
		m.caveman.enabled = true

		print("Downed and revived")
		GameState.debug.god = true
		m.caveman.enabled = false
		m._go_down(false)
		check(await until(func(): return m.player.downed, 3.0), "collapsing with a partner: you go down instead of losing the day")
		check(GameState.day == 1, "the day isn't lost yet")
		Net.send("im_down")
		check(await until(func(): return not m.player.downed, 20.0), "your partner helps you up")
		check(GameState.health == 12, "back on your feet with three hearts (%d)" % GameState.health)
		await step("revived_seen")

		print("Both down")
		Net.send("go_down_now")
		await step("partner_down")
		m._go_down(false)
		check(await until(func(): return GameState.day == 2, 20.0), "both down: the day is lost for both (day %d)" % GameState.day)
		check(await until(func(): return not m._busy and not m.player.downed and not m.player.input_locked, 15.0), "and you both wake at his hut, back on your feet")
		Net.send("day2")
		await step("day2_seen")

		print("Partner leaves")
		Net.send("leave_now")
		check(await until(func(): return m.partner == null, 10.0), "when the partner leaves you carry on alone")
		check(m.caveman.players.size() == 1 and m.caveman.player == m.player, "and he hunts only you")
		Net.leave()

	# --- client -----------------------------------------------------------------

	func _client() -> void:
		print("Client")
		Look._mine = test_look("client")
		await seconds(0.5)
		var err := Net.join("127.0.0.1:%d" % port)
		check(err == "", "joining by address starts")
		check(await until(func(): return Net.partner_id != 0, 30.0), "connected to the host")
		check(await until(in_game, 300.0), "the host started the game: same world built here")
		var m := main()
		check(m.caveman.net_puppet and not m.caveman.enabled, "the caveman runs on the host; here he follows its stream")
		var sig := world_signature()
		var theirs: Array = await step("sig")
		Net.send("sig", [sig])
		check(theirs.size() == 1 and theirs[0] == sig, "the same island on both machines")

		var host_spot: Array = await step("moved")
		var spot: Vector3 = m.island.wreck_spawn + Vector3(-4, 0.1, -2)
		m.player.teleport_to(spot)
		Net.send("moved", [spot])
		check(await until(func(): return m.partner.global_position.distance_to(host_spot[0]) < 0.6, 2.0), "the host's moves show up here")

		var took: Array = await step("took")
		check(await until(func(): return Net.node(took[0]) == null, 2.0), "an item the host picks up is gone here too")
		Net.send("took_seen")
		var dropped: Array = await step("dropped")
		check(dropped[0] != "" and await until(func(): return Net.node(dropped[0]) is Pickup, 2.0), "an item the host drops appears here")
		Net.send("dropped_seen")

		var door: Door = null
		for d in m.island.find_children("*", "Door", true, false):
			if (d as Door).locked_with == "" and not (d as Door).is_open:
				door = d
				break
		door.set_open(true)
		Net.send("door", [Net.id_of(door)])
		await step("progress")
		check(await until(func(): return GameState.progress.get("boat_planks", false) == true, 2.0), "escape progress the host makes counts here")
		Net.send("progress_seen")

		var cv: Array = await step("caveman")
		check(await until(func(): return m.caveman.global_position.distance_to(cv[0]) < 1.0, 3.0), "the caveman is where the host has him (%.2f m off)" % m.caveman.global_position.distance_to(cv[0]))
		Net.send("caveman_seen")

		await step("im_down")
		check(await until(func(): return m.partner.downed, 3.0), "you see your partner go down")
		await seconds(0.3)
		Net.send("revive")
		check(await until(func(): return not m.partner.downed, 5.0), "helping them up brings them back")
		Net.send("revived_seen")

		await step("go_down_now")
		m._go_down(false)
		check(await until(func(): return m.player.downed, 3.0), "you go down")
		Net.send("partner_down")
		check(await until(func(): return GameState.day == 2, 20.0), "the day is lost for you too (day %d)" % GameState.day)
		await step("day2")
		check(await until(func(): return not m._busy and not m.player.downed, 15.0), "you wake at the hut too")
		Net.send("day2_seen")

		await step("leave_now")
		Net.leave()
		await seconds(0.5)
