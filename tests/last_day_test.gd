extends Node
## Caught on the last day: he takes his mask off, then the game is over.
##   godot --headless --path . res://tests/last_day_test.tscn

func _ready() -> void:
	GameState.skip_intro = true
	GameState.new_game()
	var main: Node3D = load("res://scenes/main.tscn").instantiate()
	add_child(main)
	await get_tree().create_timer(5.0).timeout
	GameState.day = GameState.MAX_DAYS
	Engine.time_scale = 4.0
	var seen: Array[String] = []
	main.child_entered_tree.connect(func(n: Node):
		if n is EndingCutscene:
			seen.append("cut"))
	main._on_caught()
	var t := 0.0
	while not main.hud.ended and t < 60.0:
		await get_tree().process_frame
		t += get_process_delta_time() / Engine.time_scale
	var ok: bool = main.hud.ended and seen.size() == 2 and main.caveman.barefaced and main.hud._end_panel.visible
	print("%s  caught on day 5: %d cutscenes (mask off, campfire), then GAME OVER (%.0f s)" % ["PASS" if ok else "FAIL", seen.size(), t])
	get_tree().quit(0 if ok else 1)
