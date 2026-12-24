extends Node
## Pictures of a co-op game from both screens (two game windows on one
## machine; needs a display):
##   godot --path . res://tests/coop_shots.tscn -- host <out_dir>
##   godot --path . res://tests/coop_shots.tscn -- client <out_dir> <port>

func _ready() -> void:
	var d := Shots.new()
	var args := OS.get_cmdline_user_args()
	d.role = args[0] if args.size() > 0 else "host"
	d.out_dir = args[1] if args.size() > 1 else "user://coop"
	d.port = int(args[2]) if args.size() > 2 else 7777
	get_tree().root.add_child.call_deferred(d)


class Shots extends Node:
	var role := "host"
	var out_dir := ""
	var port := 7777
	var _events := {}

	func _ready() -> void:
		process_mode = Node.PROCESS_MODE_ALWAYS
		DirAccess.make_dir_recursive_absolute(out_dir)
		GameState.skip_intro = true
		Net.event_received.connect(func(n: String, a: Array): _events[n] = a)
		if role == "host":
			Net.host()
			print("PORT %d" % Net.port)
			await until(func(): return Net.partner_id != 0, 120.0)
			Net.start_game()
		else:
			await get_tree().create_timer(0.5).timeout
			Net.join("127.0.0.1:%d" % port)
		await until(func():
			var m := main()
			return m != null and m.partner != null and m.player != null and not m.player.input_locked and get_tree().current_scene == m, 400.0)
		var m := main()
		m.caveman.enabled = false
		GameState.debug.god = true
		# Face to face by the hut fire, a few metres apart.
		var c: Vector3 = m.island.player_spawn
		var me: Vector3 = c + (Vector3(1.6, 0.05, 0.8) if role == "host" else Vector3(-1.6, 0.05, -0.8))
		var them: Vector3 = c + (Vector3(-1.6, 0.05, -0.8) if role == "host" else Vector3(1.6, 0.05, 0.8))
		m.player.teleport_to(me)
		var d: Vector3 = them - me
		m.player.set_look(atan2(-d.x, -d.z), -0.05)
		await sync("placed")
		await get_tree().create_timer(2.0).timeout
		await save("01_%s_sees_partner" % role)
		# The host picks something up; the client should see it in their hand
		# (not just vanish from the world).
		if role == "host":
			var nearest: Pickup = null
			var best := INF
			for n in m.island.dyn.get_children():
				if n is Pickup:
					var dist: float = (n as Pickup).global_position.distance_to(me)
					if dist < best:
						best = dist
						nearest = n
			if nearest:
				m.player.take_item(nearest)
		await get_tree().create_timer(0.5).timeout
		await sync("took")
		await get_tree().create_timer(1.0).timeout
		await save("02_%s_sees_held_item" % role)
		# The host walks off; the client watches.
		if role == "host":
			for i in 40:
				Input.action_press("move_forward")
				await get_tree().physics_frame
			Input.action_release("move_forward")
		await get_tree().create_timer(0.6).timeout
		if role == "client":
			await save("03_client_sees_host_walk")
		await sync("walked")
		# Down: the host goes down, the client sees it and helps.
		if role == "host":
			m._go_down(false)
		await get_tree().create_timer(3.5).timeout
		if role == "client":
			# From far off: the mark that leads there.
			var far: Vector3 = m.partner.global_position + Vector3(9, 0.05, 14)
			far.y = m.island.height_at(far.x, far.z) + 0.1
			m.player.teleport_to(far)
			var df: Vector3 = m.partner.global_position - far
			m.player.set_look(atan2(-df.x, -df.z) + 0.2, 0.0)
			await get_tree().create_timer(1.0).timeout
			await save("04_client_sees_the_mark")
			var p: Vector3 = m.partner.global_position
			m.player.teleport_to(p + Vector3(1.8, 0.05, 1.2))
			var dd: Vector3 = p - m.player.global_position
			m.player.set_look(atan2(-dd.x, -dd.z), -0.45)
			await get_tree().create_timer(1.0).timeout
			await save("04_client_sees_host_down")
		else:
			await save("04_host_is_down")
		await sync("down")
		if role == "client":
			Net.send("revive")
		await get_tree().create_timer(2.5).timeout
		await save("05_%s_after_revive" % role)
		await sync("done")
		Net.leave()
		get_tree().quit()

	func main() -> Node:
		return get_tree().get_first_node_in_group("main")

	func until(cond: Callable, limit: float) -> void:
		var t := 0.0
		while not cond.call() and t < limit:
			await get_tree().process_frame
			t += get_process_delta_time()

	func sync(name: String) -> void:
		Net.send(name)
		await until(func(): return _events.has(name), 30.0)
		_events.erase(name)

	func save(name: String) -> void:
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png(out_dir.path_join(name + ".png"))
		print("saved ", name)
