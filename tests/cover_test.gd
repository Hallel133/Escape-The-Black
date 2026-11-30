extends Node
## The sewer covers are physics bodies once opened (headless check).

func _ready() -> void:
	GameState.skip_intro = true
	GameState.new_game()
	var main: Node3D = load("res://scenes/main.tscn").instantiate()
	add_child(main)
	await get_tree().create_timer(4.0).timeout
	main.caveman.enabled = false
	var fails := 0
	for e: SewerEntrance in [main.island.sewer_grate, main.island.sewer_toilet]:
		var start := e.global_position
		e.open_up()
		for i in 8:
			await get_tree().create_timer(0.3).timeout
			var c := e.cover()
			print("%s t=%.1f off=%.2f y=%.2f v=%.2f" % [e.kind, i * 0.3, Vector2(c.global_position.x - start.x, c.global_position.z - start.z).length(), c.global_position.y - start.y, (c as RigidBody3D).linear_velocity.length()])
		var c := e.cover()
		var off := Vector2(c.global_position.x - start.x, c.global_position.z - start.z).length()
		if off < 0.6 or c.global_position.y < start.y - 0.3:
			fails += 1
	print("PASS" if fails == 0 else "FAIL (%d)" % fails)
	get_tree().quit()
