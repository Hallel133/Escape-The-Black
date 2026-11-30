extends Node3D
## The caveman's ragdoll alone on a floor: it goes limp, falls the way it
## was pushed, lands and settles (no jitter, nothing through the floor),
## then blends back to the animation. Prints PASS / FAIL.
##   godot --headless --path . res://tests/ragdoll_test.tscn

var failures := 0


func check(ok: bool, what: String) -> void:
	print(("  ok   " if ok else "  FAIL ") + what)
	if not ok:
		failures += 1


func _ready() -> void:
	var floor := StaticBody3D.new()
	floor.collision_layer = GameState.L_WORLD
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(40, 1, 40)
	cs.shape = box
	cs.position.y = -0.5
	floor.add_child(cs)
	add_child(floor)
	var model := Assets.instance("caveman")
	add_child(model)
	var skel := model.find_children("*", "Skeleton3D", true, false)[0] as Skeleton3D
	var rd := Ragdoll.attach(skel, Caveman.MASSES)
	check(rd.bones.size() == skel.get_bone_count(), "a body for every bone (%d)" % rd.bones.size())
	await get_tree().physics_frame
	rd.go_limp(Vector3(0, 0, 3.0), "chest")
	var lowest := INF
	var highest := -INF
	for i in 40:
		await get_tree().create_timer(0.1).timeout
		for pb: PhysicalBone3D in rd.bones.values():
			lowest = minf(lowest, pb.global_position.y)
			if i > 10:
				highest = maxf(highest, pb.global_position.y)
	var r := rd.root_position()
	check(r.z > 0.3, "pushed forward (+Z), he falls that way (%.2f m)" % r.z)
	check(lowest > -0.05, "nothing goes through the floor (lowest %.2f m)" % lowest)
	check(highest < 0.7, "he ends up lying down (highest body %.2f m)" % highest)
	var speed := 0.0
	for pb: PhysicalBone3D in rd.bones.values():
		speed = maxf(speed, pb.linear_velocity.length())
	check(speed < 0.25, "and lies still, no jitter (%.2f m/s)" % speed)
	await rd.recover(0.5)
	check(not rd.is_limp and not rd.simulator.active, "recover() hands him back to the animation")
	print("PASS" if failures == 0 else "FAIL (%d)" % failures)
	get_tree().quit()
