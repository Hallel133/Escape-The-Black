extends Node
## The portals' cover pictures: the Black in the jungle, by firelight.
##   godot --path . res://tests/cover_shots.tscn -- <out_dir> [title font.ttf | offer]

const SHOTS := [["crazygames_landscape", Vector2i(1920, 1080), true], ["crazygames_portrait", Vector2i(800, 1200), true],
	["crazygames_square", Vector2i(800, 800), true], ["poki_thumbnail", Vector2i(1024, 1024), false]]


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	GameState.skip_intro = true
	GameState.difficulty = GameState.Difficulty.NORMAL
	GameState.new_game()
	GameState.run_seed = 4242
	var m: Node = load("res://scenes/main.tscn").instantiate()
	add_child(m)
	await get_tree().create_timer(6.0).timeout
	var c: Caveman = m.caveman
	c.enabled = false
	if args.has("offer"):
		# The "one more day" offer of the portal builds instead.
		m.hud.offer_day()
		await get_tree().create_timer(1.0).timeout
		get_viewport().get_texture().get_image().save_png(args[0].path_join("offer.png"))
		get_tree().quit()
		return
	m.hud.visible = false
	m.player.input_locked = true
	m.player.flashlight.visible = false
	var at: Vector3 = m.island.ground(-18, -8)
	m.player.teleport_to(at + Vector3(0, 0, 14))
	c.global_position = at
	c.rotation.y = 0.18
	c.act("idle")
	for l: Array in [[Vector3(-1.5, 1.1, 1.9), Color(1.0, 0.5, 0.18), 5.0], [Vector3(1.7, 2.6, -1.3), Color(0.35, 0.55, 1.0), 9.0], [Vector3(-1.9, 2.3, -1.5), Color(1.0, 0.12, 0.05), 7.0], [Vector3(0.5, 2.5, -6.0), Color(0.25, 0.45, 0.6), 7.0]]:
		var o := OmniLight3D.new()
		o.light_color = l[1]
		o.light_energy = l[2]
		o.omni_range = 9.0
		add_child(o)
		o.global_position = at + l[0]
	var cam := Camera3D.new()
	add_child(cam)
	cam.make_current()
	var layer := CanvasLayer.new()
	add_child(layer)
	var title := Label.new()
	title.set_anchors_preset(Control.PRESET_FULL_RECT)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_color_override("font_color", Color(0.93, 0.12, 0.07))
	title.add_theme_color_override("font_outline_color", Color(0.02, 0, 0))
	if args.size() > 1:
		var f := FontFile.new()
		f.load_dynamic_font(args[1])
		title.add_theme_font_override("font", f)
	layer.add_child(title)
	get_window().content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	for s: Array in SHOTS:
		var size: Vector2i = s[1]
		var vp := get_window()
		vp.size = size
		var wide := size.x > size.y
		var tall := size.y > size.x
		cam.fov = 40.0 if not tall else 50.0
		var aim := at + Vector3(-0.5 if wide else 0.0, 1.72 if s[2] and not wide else 1.85, 0)
		if tall:
			aim.y = 1.62 + at.y
		cam.global_position = at + Vector3(-0.35 if wide else -0.1, 1.25, 2.15 if not wide else 2.0)
		cam.look_at(aim, Vector3.UP)
		title.visible = s[2]
		title.text = "ESCAPE\nTHE\nBLACK" if wide else "ESCAPE\nTHE BLACK"
		var px := int(size.y * 0.17) if wide else int(size.x * 0.165)
		title.add_theme_font_size_override("font_size", px)
		title.add_theme_constant_override("outline_size", px / 5)
		title.add_theme_constant_override("line_spacing", -px / 6)
		title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER if wide else VERTICAL_ALIGNMENT_BOTTOM
		title.anchor_right = 0.46 if wide else 1.0
		title.offset_bottom = 0.0 if wide else -size.y * 0.03
		for i in 12:
			await get_tree().process_frame
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png(args[0].path_join(s[0] + ".png"))
		print("saved ", s[0], " ", get_viewport().get_texture().get_size())
	get_tree().quit()
