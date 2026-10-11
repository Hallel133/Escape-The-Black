extends Node3D
## Game scene root: builds the island, player, Hermit and HUD, and runs the
## day loop (caught -> lose a day -> wake up in the hut).

var island: Island
var player: Player
var hermit: Hermit
var hud: Hud
var touch: TouchControls
var env: Environment
var moon: DirectionalLight3D
var _busy := false


func _ready() -> void:
	get_tree().paused = false
	_build_environment()

	island = Island.new()
	island.name = "Island"
	add_child(island)
	island.build(GameState.run_seed)

	player = Player.new()
	player.name = "Player"
	add_child(player)
	player.respawn(island.player_spawn, island.player_spawn_yaw)

	hermit = Hermit.new()
	hermit.name = "Hermit"
	add_child(hermit)
	hermit.global_position = island.hermit_spawn
	hermit.setup(player, island.waypoints)
	hermit.caught_player.connect(_on_caught)
	GameState.escaped.connect(_on_escaped)

	hud = Hud.new()
	add_child(hud)
	hud.setup(player, hermit)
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

	_apply_darkness()
	_intro()


func _exit_tree() -> void:
	if GameState.escaped.is_connected(_on_escaped):
		GameState.escaped.disconnect(_on_escaped)


func _build_environment() -> void:
	env = Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.015, 0.02, 0.035)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.32, 0.38, 0.55)
	env.fog_enabled = true
	env.fog_light_color = Color(0.02, 0.025, 0.04)
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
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


## The island gets darker every day.
func _apply_darkness() -> void:
	var d := GameState.darkness()
	env.fog_density = lerpf(0.022, 0.05, d)
	env.ambient_light_energy = lerpf(0.55, 0.22, d)
	moon.light_energy = lerpf(0.4, 0.12, d)
	player.flashlight.spot_range = lerpf(24.0, 15.0, d)


func _intro() -> void:
	_busy = true
	player.input_locked = true
	hermit.enabled = false
	hud.show_card("DAY 1", "You wake up in a stranger's hut. Something outside is humming.\nFind a way off this island.")
	await get_tree().create_timer(3.0).timeout
	hud.hide_card()
	await hud.fade(0.0, 1.2)
	player.input_locked = false
	hermit.enabled = true
	_busy = false


func _on_caught() -> void:
	if _busy:
		return
	_busy = true
	player.input_locked = true
	hermit.enabled = false
	if touch:
		touch.release_all()
	# Make the player face him.
	var to := hermit.global_position - player.global_position
	player.set_look(atan2(-to.x, -to.z), 0.15)
	Sfx.play("caught")
	for s: EscapeStation in get_tree().get_nodes_in_group("stations"):
		s.cancel_sequence()
	await hud.fade(1.0, 0.5)

	var where := player.hidden_in.exit_point if player.hidden_in else player.global_position
	if player.held != "":
		island.spawn_pickup(player.held, where + Vector3(0, 0.05, 0))
		player.set_held("")
	GameState.day += 1
	if GameState.day > GameState.MAX_DAYS:
		GameState.day = GameState.MAX_DAYS
		hud.show_end(false, "")
		return

	var activity := GameState.last_activity_pos if GameState.last_activity_pos != Vector3.ZERO else where
	island.add_learned_trap(activity)
	player.respawn(island.player_spawn, island.player_spawn_yaw)
	hermit.reset_to(island.far_waypoint(island.player_spawn))
	_apply_darkness()
	var days_left := GameState.MAX_DAYS - GameState.day + 1
	var text := "He dragged you back to the hut. The black grows deeper.\nHe has set new traps where you were busy."
	if days_left == 1:
		text = "This is your last chance."
	hud.show_card("DAY %d" % GameState.day, text)
	await get_tree().create_timer(2.8).timeout
	hud.hide_card()
	await hud.fade(0.0, 0.8)
	player.input_locked = false
	hermit.enabled = true
	_busy = false


func _on_escaped(ending: String) -> void:
	if _busy:
		return
	_busy = true
	player.input_locked = true
	hermit.enabled = false
	Sfx.play("win")
	await hud.fade(1.0, 1.5)
	hud.show_end(true, ending)


func _restart() -> void:
	get_tree().paused = false
	GameState.new_game()
	get_tree().reload_current_scene()


func _to_menu() -> void:
	get_tree().paused = false
	get_tree().change_scene_to_file("res://scenes/menu.tscn")
