extends Node3D
## The unmasking, picture by picture: as you see it lying under him, and
## from the side (needs a display):
##   godot --path . --fixed-fps 30 res://tests/unmask_shots.tscn -- <out_dir> [photo]

func _ready() -> void:
	var out: String = OS.get_cmdline_user_args()[0]
	DirAccess.make_dir_recursive_absolute(out)
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.10, 0.11, 0.13)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.7, 0.75, 0.85)
	env.ambient_light_energy = 0.7
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)
	var d := DirectionalLight3D.new()
	d.rotation_degrees = Vector3(-30, 25, 0)
	add_child(d)
	var m := Assets.instance("caveman")
	add_child(m)
	(m.find_child("face", true, false) as Node3D).visible = false
	var anim := m.find_child("AnimationPlayer", true, false) as AnimationPlayer
	var skel := m.find_child("Skeleton3D", true, false) as Skeleton3D
	anim.play("unmask")
	anim.pause()
	var cam := Camera3D.new()
	add_child(cam)
	cam.make_current()
	var length := anim.current_animation_length
	for i in 16:
		var t := length * i / 15.0
		anim.seek(t, true)
		await get_tree().process_frame
		var head := skel.get_bone_global_pose(skel.find_bone("head")) * Vector3(0, 0.12, 0)
		for v: Array in [["you", Vector3(0, 0.55, 1.5), 60.0], ["side", head + Vector3(1.7, 0.1, 0.9), 50.0]]:
			cam.position = v[1]
			cam.fov = v[2]
			cam.look_at(head + Vector3(0, 0.0, 0), Vector3.UP)
			await RenderingServer.frame_post_draw
			await RenderingServer.frame_post_draw
			get_viewport().get_texture().get_image().save_png(out.path_join("%s_%02d.png" % [v[0], i]))
	print("length %.2f" % length)
	get_tree().quit()
