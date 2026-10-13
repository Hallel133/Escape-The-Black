extends Node3D
## Game scene root: builds the island, player, caveman and HUD, plays the
## intro, and runs the day loop (caught -> lose a day -> wake up in the hut).

var island: Island
var player: Player
var caveman: Caveman
var hud: Hud
var touch: TouchControls
var debug_panel: DebugPanel
var env: Environment
var moon: DirectionalLight3D
var survival: Survival
## Ending cutscenes (tests turn them off to run the routes quickly).
var play_endings := true
var _busy := false


func _ready() -> void:
	add_to_group("main")
	get_tree().paused = false
	_build_environment()

	island = Island.new()
	island.name = "Island"
	add_child(island)
	island.build(GameState.run_seed)

	player = Player.new()
	player.name = "Player"
	add_child(player)
	# Day 1 starts on the beach, by the wreck.
	player.respawn(island.wreck_spawn, island.wreck_spawn_yaw)

	caveman = Caveman.new()
	caveman.name = "Caveman"
	add_child(caveman)
	caveman.global_position = island.caveman_spawn
	caveman.setup(player, island.waypoints)
	caveman.caught_player.connect(_on_caught)
	GameState.escaped.connect(_on_escaped)
	GameState.fainted.connect(_on_fainted)

	survival = Survival.new()
	survival.name = "Survival"
	add_child(survival)
	survival.setup(player)

	hud = Hud.new()
	add_child(hud)
	hud.setup(player, caveman)
	hud.restart_requested.connect(_restart)
	hud.menu_requested.connect(_to_menu)
	if GameState.touch_mode:
		touch = TouchControls.new()
		touch.player = player
		hud.add_touch(touch)

	var audio := Node.new()
	audio.name = "Ambience"
	add_child(audio)
	var ambient := Sfx.make_loop("ambient", audio, -8.0)
	ambient.play()

	debug_panel = DebugPanel.new()
	add_child(debug_panel)
	debug_panel.setup(self)

	apply_darkness()
	if GameState.skip_intro:
		_intro()
	else:
		_cinematic_intro()


func _exit_tree() -> void:
	if GameState.escaped.is_connected(_on_escaped):
		GameState.escaped.disconnect(_on_escaped)
	if GameState.fainted.is_connected(_on_fainted):
		GameState.fainted.disconnect(_on_fainted)


func _build_environment() -> void:
	env = Environment.new()
	# Very dark night sky, slightly lighter at the horizon so treetops stand out.
	var sky_mat := ProceduralSkyMaterial.new()
	sky_mat.sky_top_color = Color(0.005, 0.008, 0.02)
	sky_mat.sky_horizon_color = Color(0.03, 0.04, 0.07)
	sky_mat.ground_horizon_color = Color(0.02, 0.025, 0.04)
	sky_mat.ground_bottom_color = Color(0.0, 0.0, 0.0)
	sky_mat.sun_angle_max = 0.0
	sky_mat.energy_multiplier = 1.0
	var sky := Sky.new()
	sky.sky_material = sky_mat
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.fog_sky_affect = 0.5
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.32, 0.38, 0.55)
	env.fog_enabled = true
	env.fog_light_color = Color(0.02, 0.025, 0.04)
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.glow_enabled = true
	env.glow_intensity = 0.7
	env.glow_bloom = 0.03
	env.glow_hdr_threshold = 0.9
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)

	moon = DirectionalLight3D.new()
	moon.light_color = Color(0.55, 0.62, 0.85)
	moon.rotation = Vector3(deg_to_rad(-40), deg_to_rad(35), 0)
	add_child(moon)
	# A moon in the sky, ignoring fog.
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.85, 0.88, 0.95)
	m.emission_enabled = true
	m.emission = Color(0.85, 0.88, 0.95)
	m.emission_energy_multiplier = 1.5
	m.disable_fog = true
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	var sphere := SphereMesh.new()
	sphere.radius = 7.0
	sphere.height = 14.0
	var mi := MeshInstance3D.new()
	mi.mesh = sphere
	mi.material_override = m
	mi.position = moon.global_basis.z * 230.0
	add_child(mi)


## The island gets darker every day (and the debug Fullbright switch undoes it).
func apply_darkness() -> void:
	if GameState.debug.fullbright:
		env.fog_enabled = false
		env.ambient_light_energy = 2.2
		moon.light_energy = 1.2
		player.flashlight.spot_range = 30.0
		return
	env.fog_enabled = true
	var d := GameState.darkness()
	env.fog_density = lerpf(0.022, 0.05, d)
	env.ambient_light_energy = lerpf(0.55, 0.22, d)
	moon.light_energy = lerpf(0.4, 0.12, d)
	player.flashlight.spot_range = lerpf(24.0, 15.0, d)


func _intro() -> void:
	_busy = true
	player.input_locked = true
	caveman.enabled = false
	hud.show_card("DAY 1", "You washed up on a strange island. Something in the trees is humming.\nFind a way off this island.")
	await get_tree().create_timer(3.0).timeout
	hud.hide_card()
	await hud.fade(0.0, 1.2)
	player.input_locked = false
	caveman.enabled = true
	_busy = false


func _cinematic_intro() -> void:
	_busy = true
	player.input_locked = true
	caveman.enabled = false
	var intro := IntroCutscene.new()
	intro.name = "Intro"
	add_child(intro)
	intro.setup(self)
	intro.play()
	await intro.finished
	intro.queue_free()
	GameState.say("Day 1. Find a way off this island before he finds you.")
	player.input_locked = false
	caveman.enabled = true
	_busy = false


## The fate tree's worst leaf: he is suddenly right behind you. No more days.
func fate_doom() -> void:
	if _busy:
		return
	_busy = true
	player.input_locked = true
	caveman.enabled = false
	if touch:
		touch.release_all()
	player.force_unhide()
	var behind := player.global_position + player.global_basis.z * 1.4
	behind.y = island.height_at(behind.x, behind.z)
	caveman.global_position = behind
	var to := player.global_position - behind
	caveman.rotation.y = atan2(to.x, to.z)
	caveman.play_attack()
	Sfx.play("roar", 4.0)
	Sfx.play("stinger")
	# Spin the player round to face him.
	var from_yaw := player.rotation.y
	var target := from_yaw + wrapf(atan2(to.x, to.z) - from_yaw, -PI, PI)
	var tw := create_tween()
	tw.tween_method(func(y: float): player.set_look(y, 0.25), from_yaw, target, 0.35)
	await get_tree().create_timer(0.9).timeout
	Sfx.play("caught")
	if play_endings:
		await play_ending("doom")
	else:
		await hud.fade(1.0, 0.4)
	hud.show_end(false, "fate_doom")


func _on_caught() -> void:
	_lose_day(false)


## Health ran out (starving, a fall, the fate tree's curse): you collapse.
func _on_fainted(_reason: String) -> void:
	_lose_day(true)


## Caught or fainted: lose a day and wake up in his hut (or lose the game).
func _lose_day(fainted: bool) -> void:
	if _busy:
		return
	_busy = true
	player.input_locked = true
	caveman.enabled = false
	if touch:
		touch.release_all()
	for s: EscapeStation in get_tree().get_nodes_in_group("stations"):
		s.cancel_sequence()
	if fainted:
		# The world tips over and goes dark.
		player.force_unhide()
		Sfx.play("drop", -6.0, 0.6)
		var tw := create_tween().set_parallel(true)
		tw.tween_property(player.head, "rotation:z", 1.2, 1.4).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
		tw.tween_property(player.head, "position:y", 0.35, 1.4).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
		var line := Sfx.voice("faint")
		hud.subtitle(Sfx.voice_text("faint"), maxf(line, 2.5))
		await hud.fade(1.0, 1.6)
		await get_tree().create_timer(maxf(0.0, line - 1.4)).timeout
		player.head.rotation.z = 0.0
	else:
		# Make the player face him.
		var to := caveman.global_position - player.global_position
		player.set_look(atan2(-to.x, -to.z), 0.15)
		Sfx.play("caught")
		await hud.fade(1.0, 0.5)

	var where := player.hidden_in.exit_point if player.hidden_in else player.global_position
	if player.held != "":
		island.spawn_pickup(player.held, where + Vector3(0, 0.05, 0))
		player.set_held("")
	if player.pocket != "":
		island.spawn_pickup(player.pocket, where + Vector3(0.6, 0.05, 0.3))
		player.set_pocket("")
	GameState.day += 1
	if GameState.day > GameState.MAX_DAYS:
		GameState.day = GameState.MAX_DAYS
		await _game_over()
		return

	var activity := GameState.last_activity_pos if GameState.last_activity_pos != Vector3.ZERO else where
	island.add_learned_trap(activity)
	player.respawn(island.player_spawn, island.player_spawn_yaw)
	caveman.reset_to(island.far_waypoint(island.player_spawn))
	island.spawn_food(GameState.run_seed + GameState.day * 7919)
	if fainted:
		GameState.set_health(12)
		GameState.set_hunger(60.0)
	elif GameState.health < 8:
		GameState.set_health(8)
	apply_darkness()
	var days_left := GameState.MAX_DAYS - GameState.day + 1
	var text := "He dragged you back to the hut. The black grows deeper.\nHe has set new traps where you were busy."
	if fainted:
		text = "You collapsed. He found you before dawn and dragged you back to his hut.\nHe has set new traps where you were busy."
	if days_left == 1:
		text = "This is your last chance."
	hud.show_card("DAY %d" % GameState.day, text)
	await get_tree().create_timer(2.8).timeout
	hud.hide_card()
	await hud.fade(0.0, 0.8)
	player.input_locked = false
	caveman.enabled = true
	_busy = false


## Out of days.
func _game_over() -> void:
	if play_endings:
		await play_ending("gameover")
	hud.show_end(false, "")


## Runs an ending cutscene (scripts/intro/endings.gd) and waits for it.
func play_ending(ending: String) -> void:
	var cut := EndingCutscene.new()
	cut.name = "Ending"
	add_child(cut)
	cut.setup(self)
	cut.play(ending)
	await cut.finished


func _on_escaped(ending: String) -> void:
	if _busy:
		return
	_busy = true
	player.input_locked = true
	caveman.enabled = false
	if touch:
		touch.release_all()
	Sfx.play("win", -6.0)
	if play_endings:
		await play_ending(ending)
	else:
		await hud.fade(1.0, 1.5)
	hud.show_end(true, ending)


func _restart() -> void:
	get_tree().paused = false
	GameState.new_game()
	get_tree().reload_current_scene()


func _to_menu() -> void:
	get_tree().paused = false
	get_tree().change_scene_to_file("res://scenes/menu.tscn")
