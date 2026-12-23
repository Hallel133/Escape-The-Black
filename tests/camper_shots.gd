extends Node3D
## Every piece of the character creator, dressed on campers side by side,
## and a check that each choice shows a real mesh.
##   godot --path . res://tests/camper_shots.tscn -- <out_dir> [sheet ...]
## Sheets: faces features beards hair hats clothes body nightmare (default: all).

var out_dir := "user://camper"
var failures := 0
var cam: Camera3D
var stage: Node3D


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		out_dir = args[0]
	DirAccess.make_dir_recursive_absolute(out_dir)
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.05, 0.06, 0.07)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.55, 0.6, 0.7)
	env.ambient_light_energy = 0.45
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)
	for l: Array in [[Vector3(-35, 35, 0), 1.15, Color(1, 0.95, 0.88)], [Vector3(-20, -120, 0), 0.7, Color(0.7, 0.8, 1)]]:
		var d := DirectionalLight3D.new()
		d.rotation_degrees = l[0]
		d.light_energy = l[1]
		d.light_color = l[2]
		add_child(d)
	cam = Camera3D.new()
	add_child(cam)
	cam.make_current()
	_check_pieces()
	var sheets := args.slice(1) if args.size() > 1 else PackedStringArray(["faces", "features", "beards", "hair", "hats", "clothes", "body", "nightmare"])
	if DisplayServer.get_name() != "headless":
		for s in sheets:
			await call("_sheet_" + s)
	print("PASS" if failures == 0 else "FAIL (%d)" % failures)
	get_tree().quit(1 if failures else 0)


func _check_pieces() -> void:
	var m := Assets.instance(SurvivorBody.MODEL)
	add_child(m)
	var bad := []
	for key: String in Look.HOST:
		for i in Look.count(key):
			var look := Look.HOST.duplicate()
			look[key] = i
			CamperModel.dress(m, look)
			var shown := {}
			for mi in m.find_children("*", "MeshInstance3D", true, false):
				if (mi as MeshInstance3D).visible:
					shown[String(mi.name)] = true
					for k in (mi as MeshInstance3D).mesh.get_surface_count():
						var mat := (mi as MeshInstance3D).get_surface_override_material(k) as StandardMaterial3D
						if mat == null or mat.albedo_color == Color.MAGENTA:
							bad.append("%s unpainted" % mi.name)
			if Look.PIECES.has(key) and not (Look.PIECES[key][2] as Array).is_empty():
				var want: String = Look.PIECES[key][1] + Look.PIECES[key][2][i]
				if key == "hair":
					want = "hathair_" + Look.PIECES[key][2][i]
				if Look.PIECES[key][2][i] != "" and not shown.has(want):
					bad.append("%s %d: no %s" % [key, i, want])
	m.free()
	print("  ok   every choice shows its piece, painted" if bad.is_empty() else "  FAIL pieces: %s" % str(bad.slice(0, 8)))
	failures += bad.size()


## Campers in a grid; each entry changes HOST's look. `zoom`: faces only.
func _grid(name: String, looks: Array, cols: int, zoom: bool, yaw := 25.0, nightmare := false) -> void:
	if stage:
		stage.queue_free()
	stage = Node3D.new()
	add_child(stage)
	var step := Vector2(0.36, 0.52) if zoom else Vector2(1.05, 2.1)
	var rows := ceili(looks.size() / float(cols))
	for i in looks.size():
		var look := Look.HOST.duplicate()
		look.merge({"hat": 0, "beard": 0, "hair": 0} if zoom else {}, true)
		look.merge(looks[i], true)
		var m := Assets.instance(SurvivorBody.MODEL)
		stage.add_child(m)
		CamperModel.dress(m, look, nightmare)
		m.position = Vector3((i % cols - (cols - 1) / 2.0) * step.x, -(i / cols) * step.y, 0)
		m.rotation_degrees.y = yaw
		if zoom:
			for mi in m.find_children("*", "MeshInstance3D", true, false):
				if not (CamperModel._on_head(mi.name) or mi.name == "photo_head"):
					(mi as MeshInstance3D).visible = false
		var ap := m.find_child("AnimationPlayer", true, false) as AnimationPlayer
		ap.play("relax" if ap.has_animation("relax") else "idle")
	var h := step.y * rows
	var mid := Vector3(0, (1.66 if zoom else 0.95) - (rows - 1) * step.y / 2.0, 0)
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	cam.size = maxf(h * 1.02, step.x * cols * 9.0 / 16.0)
	cam.position = mid + Vector3(0, 0, 6)
	cam.look_at(mid)
	await get_tree().create_timer(0.3).timeout
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(out_dir.path_join(name + ".png"))


func _each(key: String, extra := {}) -> Array:
	var out := []
	for i in Look.count(key):
		var d := extra.duplicate()
		d[key] = i
		out.append(d)
	return out


func _sheet_faces() -> void:
	await _grid("faces", _each("face"), 6, true)


func _sheet_features() -> void:
	await _grid("features", _each("eyes") + _each("brows") + _each("nose", {"face": 9}) + _each("mouth", {"face": 9}), 8, true)


func _sheet_beards() -> void:
	await _grid("beards", _each("beard") + [{"beard": 9, "face": 1}, {"beard": 8, "face": 5}, {"beard": 12, "face": 0}], 8, true)


func _sheet_hair() -> void:
	await _grid("hair", _each("hair") + _each("hair", {"face": 9}).slice(5), 7, true, 40.0)


func _sheet_hats() -> void:
	await _grid("hats", _each("hat", {"hair": 5}) + _each("hat", {"hair": 4}).slice(1) + _each("hat", {"hair": 2, "glasses": 1, "face": 9}).slice(1), 7, true, 30.0)


func _sheet_clothes() -> void:
	await _grid("clothes", [{}, {"top": 1, "pants": 1, "hat": 3, "neck": 2}, {"top": 2, "pants": 2, "pack": 2, "hat": 2}, {"top": 3, "hat": 0, "hair": 4, "pack": 0, "boots": 1}, {"top": 4, "pants": 2, "pack": 0, "neck": 1, "hat": 4},
		{"build": 2, "face": 0}], 6, false)
	await _grid("clothes_back", [{}, {"top": 1, "pants": 1, "hat": 3, "neck": 2, "pack": 0}, {"top": 2, "pants": 2, "pack": 2, "hat": 2, "hair": 5}, {"top": 3, "hat": 0, "hair": 6, "pack": 0, "boots": 1}, {"top": 4, "pants": 2, "pack": 2, "neck": 1, "hat": 4},
		{"build": 3, "face": 9}], 6, false, 205.0)


func _sheet_body() -> void:
	await _grid("builds", _each("build", {"pack": 0, "top": 3}) + [Look.GUEST], 5, false, 15.0)


func _sheet_nightmare() -> void:
	await _grid("nightmare", [{}], 1, true, 0.0, true)
	await _grid("nightmare_body", [{}, Look.GUEST], 2, false, 25.0, true)
