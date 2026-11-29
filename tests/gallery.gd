extends Node3D
## Renders the Blender models and the caveman animations to PNGs.
##   godot --path . res://tests/gallery.tscn -- <out_dir> [caveman]

var out_dir := "user://gallery"
var cam: Camera3D


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		out_dir = args[0]
	DirAccess.make_dir_recursive_absolute(out_dir)
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.25, 0.27, 0.3)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.6, 0.6, 0.65)
	env.ambient_light_energy = 0.6
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation = Vector3(deg_to_rad(-45), deg_to_rad(-35), 0)
	sun.light_energy = 1.4
	add_child(sun)
	cam = Camera3D.new()
	add_child(cam)
	cam.make_current()

	if args.has("caveman"):
		await _caveman()
		get_tree().quit()
		return
	await _row("vegetation", ["tree_jungle_0", "tree_jungle_1", "tree_jungle_2", "tree_palm_0", "tree_palm_1", "tree_dead_0"], 7.0, Vector3(17, 6, 24), Vector3(17, 4, 0))
	await _row("forest_new", ["tree_jungle_3", "tree_kapok_0", "tree_banyan_0", "tree_mangrove_0", "tree_dead_1", "fate_tree"], 11.0, Vector3(27, 9, 34), Vector3(27, 5, 0))
	await _row("forest_small", ["tree_fern_0", "banana_0", "bamboo_0", "fallen_log_0", "stump_0", "mushrooms_0"], 4.5, Vector3(11, 3.5, 10), Vector3(11, 1.5, 0))
	await _row("small_plants", ["fern_0", "grass_0", "bush_0", "rock_0", "rock_1", "rock_2"], 3.0, Vector3(7.5, 2.2, 6), Vector3(7.5, 0.5, 0))
	await _row("wreck", ["boat_wreck", "flashlight"], 4.0, Vector3(2, 3.5, 7), Vector3(2, 0.5, 0))
	await _row("props", ["barrel", "crate", "skull_post", "bones", "campfire", "standing_stone", "monolith", "log"], 2.6, Vector3(9, 2.5, 7), Vector3(9, 1.0, 0))
	await _row("items", ["item_hammer", "item_planks", "item_fuel", "item_battery", "item_wire", "item_booster", "item_crystal", "item_key", "item_crowbar", "item_flaregun"], 0.9, Vector3(4, 0.8, 2.2), Vector3(4, 0.1, 0))
	await _caveman()
	get_tree().quit()


func _clear() -> void:
	for c in get_children():
		if c.has_meta("gallery"):
			c.queue_free()
	await get_tree().process_frame


func _row(shot: String, names: Array, spacing: float, cam_pos: Vector3, look: Vector3) -> void:
	await _clear()
	for i in names.size():
		var n := Assets.instance(names[i])
		if n == null:
			push_error("missing model " + names[i])
			continue
		n.set_meta("gallery", true)
		add_child(n)
		n.position = Vector3(i * spacing, 0, 0)
	cam.position = cam_pos
	cam.look_at(look)
	await _save(shot)


func _caveman() -> void:
	await _clear()
	var anims := ["idle", "walk", "run", "search", "stunned", "attack", "sniff", "roar", "lunge", "grab"]
	var players: Array = []
	for i in anims.size():
		var c := Assets.instance("caveman")
		c.set_meta("gallery", true)
		add_child(c)
		c.position = Vector3(i * 1.6, 0, 0)
		var ap := c.find_child("AnimationPlayer", true, false) as AnimationPlayer
		print("animations: ", ap.get_animation_list())
		players.append(ap)
	for frac in [0.0, 0.25, 0.5, 0.75]:
		for i in anims.size():
			var ap: AnimationPlayer = players[i]
			ap.play(anims[i])
			ap.seek(ap.current_animation_length * frac, true)
			ap.pause()
		cam.position = Vector3(7.2, 1.6, 7.0)
		cam.look_at(Vector3(7.2, 1.0, 0))
		await _save("caveman_front_%d" % int(frac * 100))
	cam.position = Vector3(-2.5, 1.3, 1.5)
	cam.look_at(Vector3(4, 1.0, 0))
	await _save("caveman_side")
	cam.position = Vector3(0, 1.75, 1.2)
	cam.look_at(Vector3(0, 1.65, 0))
	await _save("caveman_face")


func _save(name: String) -> void:
	for i in 4:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(out_dir.path_join(name + ".png"))
	print("saved ", name)
