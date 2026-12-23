extends Node3D
## Two campers (the default looks) on a lit stage: checks every animation is there, then
## takes pictures of each pose from the front and three-quarters (needs a
## display for the pictures; headless it only runs the checks).
##   godot --path . res://tests/survivor_shots.tscn -- <out_dir>

const ANIMS := ["idle", "walk", "run", "crouch_idle", "crouch_walk", "jump", "fall", "land", "interact",
	"climb", "downed", "revive", "get_up", "relax"]

var out_dir := "user://survivors"
var failures := 0


func check(ok: bool, what: String) -> void:
	print(("  ok   " if ok else "  FAIL ") + what)
	if not ok:
		failures += 1


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		out_dir = args[0]
	DirAccess.make_dir_recursive_absolute(out_dir)
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.03, 0.035, 0.045)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.35, 0.38, 0.45)
	env.ambient_light_energy = 0.6
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)
	var key := DirectionalLight3D.new()
	key.rotation = Vector3(deg_to_rad(-35), deg_to_rad(30), 0)
	key.light_energy = 1.6
	key.shadow_enabled = true
	add_child(key)
	var rim := OmniLight3D.new()
	rim.position = Vector3(-2, 2.5, -2.5)
	rim.light_energy = 2.0
	rim.omni_range = 8.0
	rim.light_color = Color(0.7, 0.8, 1.0)
	add_child(rim)
	var floor := StaticBody3D.new()
	floor.collision_layer = GameState.L_WORLD
	var fcs := CollisionShape3D.new()
	var fbox := BoxShape3D.new()
	fbox.size = Vector3(20, 1, 20)
	fcs.shape = fbox
	fcs.position.y = -0.5
	floor.add_child(fcs)
	var fm := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(20, 20)
	fm.mesh = pm
	fm.material_override = Assets.surface("sand", Color(0.7, 0.7, 0.7), 0.9, 0.0, 1.0)
	floor.add_child(fm)
	add_child(floor)
	var cam := Camera3D.new()
	cam.fov = 40.0
	add_child(cam)
	cam.make_current()

	var bodies: Array[SurvivorBody] = []
	for v in [Look.HOST, Look.GUEST]:
		var b := SurvivorBody.new().setup(v)
		add_child(b)
		bodies.append(b)
	bodies[0].position = Vector3(-0.55, 0, 0)
	bodies[1].position = Vector3(0.55, 0, 0)
	await get_tree().process_frame
	for b in bodies:
		check(b.model != null and b.skeleton != null and b.skeleton.get_bone_count() == 17, "%s loads with its 17-bone rig" % ("host" if b.look == Look.HOST else "guest"))
		var missing := []
		for a in ANIMS:
			if not b.anim.has_animation(a):
				missing.append(a)
		check(missing.is_empty(), "%s has every animation %s" % [("host" if b.look == Look.HOST else "guest"), "" if missing.is_empty() else str(missing)])
		check(b.torch != null and b.ragdoll != null and b.ragdoll.bones.size() == 17, "%s has a torch beam and a ragdoll" % ("host" if b.look == Look.HOST else "guest"))
		var mats_ok := true
		for mi in b.model.find_children("*", "MeshInstance3D", true, false):
			for i in (mi as MeshInstance3D).mesh.get_surface_count():
				var m := (mi as MeshInstance3D).mesh.surface_get_material(i)
				if m and m.resource_name.begins_with("lib_") and (mi as MeshInstance3D).get_surface_override_material(i) == null:
					mats_ok = false
					print("    unmapped: ", m.resource_name)
		check(mats_ok, "%s: every lib_ material is mapped to a game material" % ("host" if b.look == Look.HOST else "guest"))
	var headless := DisplayServer.get_name() == "headless"
	# The walk moves them: animations play in place, so the pose shows.
	for a in ANIMS:
		for b in bodies:
			b.speed = {"walk": 3.0, "run": 5.8, "crouch_walk": 1.6}.get(a, 0.0)
			b.crouching = a.begins_with("crouch")
			b.climbing = a == "climb"
			b.downed = a == "downed"
			b.reviving = a == "revive"
			b.on_floor = not (a == "fall" or a == "jump")
			b.vertical_speed = -5.0 if a == "fall" else 0.0
			b._current = ""
			b._one_shot = 0.0
			if a in ["jump", "land", "interact", "get_up"]:
				b._play(a)
				b._one_shot = 10.0
			b.anim.seek(0.0)
		await get_tree().create_timer(0.45).timeout
		if headless:
			continue
		cam.position = Vector3(0, 1.0 if a != "downed" else 0.6, 3.6)
		cam.look_at(Vector3(0, 0.85 if a != "downed" else 0.3, 0))
		await _save(a + "_front")
		cam.position = Vector3(2.6, 1.3, 2.6)
		cam.look_at(Vector3(0, 0.8 if a != "downed" else 0.3, 0))
		await _save(a + "_side")
	# Going down: the ragdoll fall, then the downed loop.
	bodies[0].downed = false
	bodies[0].go_down(Vector3(0, 0, -2.0))
	await get_tree().create_timer(0.6).timeout
	check(bodies[0].ragdoll.is_limp, "going down, the body falls (ragdoll)")
	await get_tree().create_timer(2.5).timeout
	check(not bodies[0].ragdoll.is_limp and bodies[0].current_animation() == "downed", "then lies there, downed")
	bodies[0].get_up()
	check(bodies[0].current_animation() == "get_up" and not bodies[0].downed, "revived: he gets up")
	print("PASS" if failures == 0 else "FAIL (%d)" % failures)
	get_tree().quit()


func _save(name: String) -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(out_dir.path_join(name + ".png"))
