extends Node3D
## Renders models from four sides (and from above) into one contact sheet per
## model. Handy after rebuilding a model in Blender.
##   godot --path . res://tests/model_views.tscn -- <out_dir> name1,name2,...

var out_dir := "user://views"
var cam: Camera3D


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		out_dir = args[0]
	var names: PackedStringArray = args[1].split(",") if args.size() > 1 else PackedStringArray(["boat_wreck"])
	DirAccess.make_dir_recursive_absolute(out_dir)
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.25, 0.27, 0.3)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.6, 0.6, 0.65)
	env.ambient_light_energy = 0.7
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation = Vector3(deg_to_rad(-50), deg_to_rad(-30), 0)
	sun.light_energy = 1.3
	add_child(sun)
	cam = Camera3D.new()
	cam.fov = 45.0
	add_child(cam)
	cam.make_current()
	for name in names:
		var n := Assets.instance(name)
		if n == null:
			push_error("missing model " + name)
			continue
		add_child(n)
		var box := _aabb(n)
		var c := box.get_center()
		var r := box.size.length() * 0.5 + 0.01
		var shots: Array[Image] = []
		for dir: Vector3 in [Vector3(0, 0.35, 1), Vector3(1, 0.35, 0), Vector3(0, 0.35, -1), Vector3(-1, 0.35, 0), Vector3(0.3, 1, 0.3)]:
			cam.position = c + dir.normalized() * r * 1.7
			cam.look_at(c, Vector3.UP if absf(dir.normalized().y) < 0.95 else Vector3.FORWARD)
			for i in 3:
				await get_tree().process_frame
			await RenderingServer.frame_post_draw
			shots.append(get_viewport().get_texture().get_image())
		n.queue_free()
		var w := shots[0].get_width() / 2
		var h := shots[0].get_height() / 2
		var sheet := Image.create(w * 3, h * 2, false, shots[0].get_format())
		sheet.fill(env.background_color)
		for i in shots.size():
			shots[i].resize(w, h)
			sheet.blit_rect(shots[i], Rect2i(0, 0, w, h), Vector2i((i % 3) * w, (i / 3) * h))
		sheet.save_png(out_dir.path_join(name + ".png"))
		print("saved ", name, " aabb ", box)
	get_tree().quit()


func _aabb(root: Node) -> AABB:
	var box := AABB()
	var first := true
	for mi in root.find_children("*", "MeshInstance3D", true, false):
		var b: AABB = (mi as MeshInstance3D).global_transform * (mi as MeshInstance3D).get_aabb()
		box = b if first else box.merge(b)
		first = false
	return box
