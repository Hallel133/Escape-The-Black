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
## The world is handed to the player (the loading screen is gone).
var _started := false
## Co-op: the others (peer id -> RemotePlayer; up to three), the first of
## them (null when you are alone), and how long you can stay down.
var partners := {}
var partner: RemotePlayer:
	get:
		return partners.values()[0] if not partners.is_empty() else null
const DOWN_TIME := 30.0
var _down_t := 0.0


## Built under the loading screen: build in steps, then wait for start().
var staged := false
signal progress(label: String, fraction: float)
signal built


func _ready() -> void:
	add_to_group("main")
	Portal.invited.connect(_on_invited)
	get_tree().paused = false
	_build_environment()

	island = Island.new()
	island.name = "Island"
	island.staged = staged
	island.progress.connect(func(l: String, f: float): progress.emit(l, f * 0.9))
	add_child(island)
	await island.build(GameState.run_seed)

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
	if island.underground.marks:
		island.underground.marks.player = player
		player.chalk.marks = island.underground.marks
		hud.setup_sewer(island.underground)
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
	_amb["0"] = ambient

	debug_panel = DebugPanel.new()
	add_child(debug_panel)
	debug_panel.setup(self)

	if Net.active and Net.in_game:
		_setup_coop()

	apply_darkness()
	if staged:
		# Hold still until the loading screen is done.
		player.input_locked = true
		caveman.enabled = false
		built.emit()
		return
	start()


## Co-op: the others' bodies, the caveman on the host only, the sync.
func _setup_coop() -> void:
	var hunted: Array[Node3D] = [player]
	for id: int in Net.ids():
		if not Net.peers.has(id):
			continue
		var r := RemotePlayer.new().setup(Net.peers[id].look, id)
		r.name = "Partner%d" % id
		add_child(r)
		r.global_position = _beach_spot(Net.slot_of(id))
		Net.peers[id].remote = r
		partners[id] = r
		hunted.append(r)
	player.respawn(_beach_spot(Net.slot_of()), island.wreck_spawn_yaw)
	if hunted.size() > 1:
		caveman.players = hunted
	if not Net.is_host:
		caveman.net_puppet = true
		caveman.enabled = false
	Net.attach(self)
	hud.setup_coop()


## Co-op: everyone washes up side by side, a second pair behind the first.
func _beach_spot(slot: int) -> Vector3:
	var yaw := island.wreck_spawn_yaw
	var side := Vector3(cos(yaw), 0, -sin(yaw)) * 1.3
	var back := Vector3(sin(yaw), 0, cos(yaw)) * 1.4
	var p := island.wreck_spawn + side * (slot % 2) + back * (slot / 2)
	return island.wreck_spawn if slot == 0 else _clear_spot(Vector3(p.x, island.height_at(p.x, p.z) + 0.1, p.z), island.wreck_spawn)


## Co-op: everyone wakes in his hut, around the middle of it.
func _hut_spot(slot: int) -> Vector3:
	var a: float = island.player_spawn_yaw + [PI, 0.0, PI * 0.5, PI * 1.5][slot % 4]
	return _clear_spot(island.player_spawn + Vector3(cos(a), 0, -sin(a)) * 1.2, island.player_spawn)


## `want`, or closer to `middle` if something stands there.
func _clear_spot(want: Vector3, middle: Vector3) -> Vector3:
	var cap := CapsuleShape3D.new()
	cap.radius = 0.36
	cap.height = 1.6
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = cap
	q.collision_mask = GameState.L_WORLD | GameState.L_DOOR
	for k: float in [1.0, 0.75, 0.5, 0.25]:
		var p := middle.lerp(want, k)
		q.transform = Transform3D(Basis.IDENTITY, p + Vector3(0, 1.1, 0))
		if get_world_3d().direct_space_state.intersect_shape(q, 1).is_empty():
			return p
	return middle


## Starts the game (the intro, or straight to day 1).
func start() -> void:
	_started = true
	if partner and island.underground.marks:
		island.underground.marks.send_all()
	# Portals want you in the game one click after the page opens.
	if GameState.skip_intro or Portal.active():
		_intro()
	else:
		_cinematic_intro()


## Looks around the world for a few frames behind the loading screen, so the
## renderer compiles its shaders before you play (instead of hitching then).
func warm_up() -> void:
	var cam := Camera3D.new()
	cam.far = 300.0
	add_child(cam)
	cam.make_current()
	var spots: Array[Vector3] = [island.wreck_spawn, island.player_spawn]
	for k: String in ["Radio shack", "Stone circle", "Lighthouse", "Fate tree", "Sewer (maze)", "Skeleton tree"]:
		if island.locations.has(k):
			spots.append(island.locations[k])
	spots.append(caveman.global_position + Vector3(0, 0, 2.5))
	# Web and phones (Compatibility): a lighter look around.
	var yaws: Array = [0.0, PI * 0.5, PI, PI * 1.5] if GameState.hq() else [0.0, PI]
	if not GameState.hq():
		spots = spots.slice(0, 4)
	for p in spots:
		for yaw: float in yaws:
			cam.global_position = p + Vector3(0, 1.6, 0)
			cam.rotation = Vector3(-0.15, yaw, 0)
			await get_tree().process_frame
			progress.emit("Lighting the dark", 0.9 + 0.1 * float(spots.find(p)) / spots.size())
	cam.queue_free()
	player.camera.make_current()


func _exit_tree() -> void:
	if GameState.escaped.is_connected(_on_escaped):
		GameState.escaped.disconnect(_on_escaped)
	if GameState.fainted.is_connected(_on_fainted):
		GameState.fainted.disconnect(_on_fainted)


## Where the player is (0 island, 1 sewer, 2 the other island) and the
## settings apply_darkness() chose for up top.
var level := 0
var _base := {}
var _mood_tw: Tween
var _whisper_t := 30.0
## Ambience loops per place.
var _amb := {}
var _sky_mat: ProceduralSkyMaterial
var _moon_disc: MeshInstance3D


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
	_sky_mat = sky_mat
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
	if GameState.hq():
		# Forward+: real light in the mist (the flashlight beam shows), contact
		# shadows in every crevice, wet reflections, a cold desaturated grade.
		env.tonemap_mode = Environment.TONE_MAPPER_ACES
		env.tonemap_exposure = 1.45
		env.ssao_enabled = true
		env.ssao_radius = 1.4
		env.ssao_intensity = 2.0
		env.ssao_power = 1.6
		env.ssil_enabled = true
		env.ssil_intensity = 0.7
		env.ssr_enabled = true
		env.ssr_max_steps = 48
		env.ssr_fade_out = 1.6
		env.volumetric_fog_enabled = true
		env.volumetric_fog_albedo = Color(0.55, 0.6, 0.68)
		env.volumetric_fog_anisotropy = 0.55
		env.volumetric_fog_length = 48.0
		env.volumetric_fog_detail_spread = 1.5
		env.volumetric_fog_ambient_inject = 0.35
		env.volumetric_fog_sky_affect = 0.0
		env.adjustment_enabled = true
		env.adjustment_saturation = 0.78
		env.adjustment_contrast = 1.08
		env.glow_intensity = 0.55
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)

	moon = DirectionalLight3D.new()
	moon.light_color = Color(0.55, 0.62, 0.85)
	moon.rotation = Vector3(deg_to_rad(-40), deg_to_rad(35), 0)
	if GameState.hq():
		# Long moon shadows from the trees.
		moon.shadow_enabled = true
		moon.shadow_blur = 1.5
		moon.directional_shadow_max_distance = 70.0
		moon.light_volumetric_fog_energy = 0.6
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
	_moon_disc = mi


## The island gets darker every day (and the debug Fullbright switch undoes it).
func apply_darkness() -> void:
	if GameState.debug.fullbright:
		env.fog_enabled = false
		env.volumetric_fog_density = 0.0
		env.ambient_light_energy = 2.2
		moon.light_energy = 1.2
		player.flashlight.spot_range = 30.0
		return
	env.fog_enabled = true
	var d := GameState.darkness()
	env.fog_density = lerpf(0.022, 0.05, d)
	if GameState.hq():
		# The volumetric mist does most of the work; the flat depth fog only
		# swallows the distance.
		env.fog_density *= 0.45
		env.volumetric_fog_density = lerpf(0.01, 0.022, d)
	env.ambient_light_energy = lerpf(0.55, 0.22, d)
	moon.light_energy = lerpf(0.4, 0.12, d)
	player.flashlight.spot_range = lerpf(24.0, 15.0, d)
	# NIGHTMARE: no moon, no sky, no fires or lamps. Only your flashlight.
	var black := GameState.nightmare()
	_moon_disc.visible = not black
	_sky_mat.energy_multiplier = 0.12 if black else 1.0
	for l: Light3D in get_tree().get_nodes_in_group("world_light"):
		l.visible = not black
	if black:
		env.ambient_light_energy = 0.035
		moon.light_energy = 0.0
		env.fog_density = lerpf(0.05, 0.07, d) * (0.5 if GameState.hq() else 1.0)
		env.volumetric_fog_density = lerpf(0.025, 0.035, d)
		player.flashlight.spot_range = 19.0
	_base = {"ambient": env.ambient_light_energy, "fog": env.fog_density, "fog_color": env.fog_light_color,
		"vol": env.volumetric_fog_density, "vol_albedo": env.volumetric_fog_albedo, "moon": moon.light_energy}
	_apply_mood(level, 0.0)


## The mood of each place: the sewer is close, dank and green-black (and
## the moon can't reach it); the other island is colder and greyer.
func _apply_mood(where: int, seconds: float) -> void:
	if _base.is_empty():
		return
	var t := {"ambient": _base.ambient, "fog": _base.fog, "fog_color": _base.fog_color,
		"vol": _base.vol, "vol_albedo": _base.vol_albedo, "moon": _base.moon}
	match where:
		1:
			t.ambient = _base.ambient * 0.3
			t.fog = maxf(_base.fog, 0.012) * 1.1
			t.fog_color = Color(0.008, 0.016, 0.008)
			t.vol = maxf(_base.vol, 0.012)
			t.vol_albedo = Color(0.45, 0.6, 0.42)
			t.moon = 0.0
		2:
			t.ambient = _base.ambient * 0.7
			t.fog = _base.fog * 1.3
			t.fog_color = Color(0.025, 0.03, 0.04)
			t.vol_albedo = Color(0.6, 0.62, 0.68)
	if _mood_tw and _mood_tw.is_valid():
		_mood_tw.kill()
	if seconds <= 0.0:
		env.ambient_light_energy = t.ambient
		env.fog_density = t.fog
		env.fog_light_color = t.fog_color
		env.volumetric_fog_density = t.vol
		env.volumetric_fog_albedo = t.vol_albedo
		moon.light_energy = t.moon
		return
	_mood_tw = create_tween().set_parallel(true)
	_mood_tw.tween_property(env, "ambient_light_energy", t.ambient, seconds)
	_mood_tw.tween_property(env, "fog_density", t.fog, seconds)
	_mood_tw.tween_property(env, "fog_light_color", t.fog_color, seconds)
	_mood_tw.tween_property(env, "volumetric_fog_density", t.vol, seconds)
	_mood_tw.tween_property(env, "volumetric_fog_albedo", t.vol_albedo, seconds)
	_mood_tw.tween_property(moon, "light_energy", t.moon, seconds)


func _process(delta: float) -> void:
	if island == null or player == null:
		return
	if partner:
		_coop_tick(delta)
	# NIGHTMARE: whispers in the dark, close by, now and then.
	if GameState.nightmare() and not _busy and not player.input_locked:
		_whisper_t -= delta
		if _whisper_t <= 0.0:
			_whisper_t = randf_range(40.0, 80.0)
			var dir := Vector3(randf_range(-1, 1), 0, randf_range(-1, 1)).normalized()
			Sfx.play_3d("whisper", player.global_position + dir * 2.5 + Vector3(0, 1.6, 0), -2.0, randf_range(0.85, 1.05), 20.0)
	var now := island.level_of(player.global_position)
	if now == level:
		return
	level = now
	_apply_mood(level, 1.2)
	Sfx.set_underground(level == 1)
	# Swap the ambience: the island's wind and surf, dripping tunnels, the
	# silent island's cold wind.
	for k: String in _amb:
		var p: Node = _amb[k]
		var on := k == str(level)
		var tw := create_tween()
		tw.tween_property(p, "volume_db", (-8.0 if on else -60.0), 1.5)
	if not _amb.has(str(level)):
		var loop := Sfx.make_loop("sewer" if level == 1 else "wind", get_node("Ambience"), -60.0)
		if loop:
			loop.play()
			_amb[str(level)] = loop
			create_tween().tween_property(loop, "volume_db", -6.0, 1.5)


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
	if partner:
		# Co-op: he is suddenly behind you - you go down (your partner can
		# still save you).
		caveman.hold_position(2.0)
		_go_down(true)
		return
	_busy = true
	player.seize()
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
	_show_end(false, "fate_doom")


## Caught: he lunges into your face. The view is yanked round onto him and
## pulled in close to the skull mask, the eyes flare, the picture tears into
## static with a red flash, a scream - then black.
func _jumpscare() -> void:
	player.force_unhide()
	hud.fade(0.0, 0.05)  # (you may have been halfway down a dark shaft)
	var eye := player.camera.global_position
	var to := caveman.global_position - player.global_position
	to.y = 0.0
	if to.length() < 0.1:
		to = -player.global_basis.z
	to = to.normalized()
	# Right in your face.
	var at := player.global_position + to * 1.05
	at.y = minf(caveman.global_position.y, player.global_position.y + 0.2)
	caveman.global_position = at
	caveman.rotation.y = atan2(-to.x, -to.z)
	caveman.play_grab()
	var face := caveman.global_position + Vector3(0, 1.55, 0)
	var d := face - eye
	var yaw := atan2(-d.x, -d.z)
	var pitch := atan2(d.y, Vector2(d.x, d.z).length())
	var from_yaw := player.rotation.y
	var to_yaw := from_yaw + wrapf(yaw - from_yaw, -PI, PI)
	var from_pitch := player.head.rotation.x
	var tw := create_tween().set_parallel(true)
	tw.tween_method(func(k: float): player.set_look(lerpf(from_yaw, to_yaw, k), lerpf(from_pitch, pitch, k)), 0.0, 1.0, 0.12)
	tw.tween_property(player, "view_fov", 50.0, 0.35).set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_OUT)
	caveman.flare_eyes(1.2)
	if Sfx.play("jumpscare", 2.0) == null:
		Sfx.play("caught")
		Sfx.play("roar", 4.0)
		Sfx.play("stinger")
	hud.flash(Color(0.55, 0.0, 0.0, 0.8), 0.18)
	hud.shock(0.9, 0.45)
	# Shake (and a second burst of static as he pulls you in).
	var t := 0.0
	var second := false
	while t < 1.15:
		if t > 0.7 and not second:
			second = true
			hud.shock(0.7, 0.4)
			hud.flash(Color(0.4, 0.0, 0.0, 0.6), 0.1)
		var a := 0.09 * (1.0 - t / 1.3)
		player.camera.h_offset = randf_range(-a, a)
		player.camera.v_offset = randf_range(-a, a)
		await get_tree().process_frame
		t += get_process_delta_time()
	await hud.fade(1.0, 0.12)
	player.camera.h_offset = 0.0
	player.camera.v_offset = 0.0
	player.view_fov = 72.0


func _on_caught() -> void:
	if partner:
		# Co-op: whoever he caught goes down (the others on their machine).
		var other := caveman.player as RemotePlayer
		if other:
			Net.send_to(other.peer_id, "caught")
			caveman.reset_to(island.far_waypoint(other.global_position))
		else:
			_go_down(true)
		return
	_lose_day(false)


## Health ran out (starving, a fall, the fate tree's curse): you collapse.
func _on_fainted(_reason: String) -> void:
	if partner:
		_go_down(false)
		return
	_lose_day(true)


## Caught or fainted: lose a day and wake up in his hut (or lose the game).
func _lose_day(fainted: bool, shared := false) -> void:
	if _busy:
		return
	_busy = true
	_down_t = 0.0
	player.seize()
	player.input_locked = true
	caveman.enabled = false
	if touch:
		touch.release_all()
	for s: EscapeStation in get_tree().get_nodes_in_group("stations"):
		s.cancel_sequence()
	if shared:
		# Co-op: you were both down (or nobody came): the dark takes you both.
		Sfx.play("caught", -4.0)
		await hud.fade(1.0, 1.2)
	elif fainted:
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
		await _jumpscare()

	player.off_ladder()
	var where := player.hidden_in.exit_point if player.hidden_in else player.global_position
	player.chalk.put_away()
	if player.held != "":
		island.spawn_pickup(player.held, where + Vector3(0, 0.05, 0))
		player.set_held("")
	if player.pocket != "":
		island.spawn_pickup(player.pocket, where + Vector3(0.6, 0.05, 0.3))
		player.set_pocket("")
	GameState.day += 1
	var bought := false
	if GameState.day > GameState.MAX_DAYS:
		GameState.day = GameState.MAX_DAYS
		bought = await _one_more_day()
		if not bought:
			await _game_over(not fainted)
			return
	elif partner == null:
		await Portal.ad_break()

	var activity := GameState.last_activity_pos if GameState.last_activity_pos != Vector3.ZERO else where
	if partner == null or Net.is_host:
		# More hands, more traps.
		for i in maxi(1, GameState.party() - 1):
			island.add_learned_trap(activity)
	var spawn := island.player_spawn
	if partner:
		_stand_up()
		spawn = _hut_spot(Net.slot_of())
	player.respawn(spawn, island.player_spawn_yaw)
	caveman.reset_to(island.far_waypoint(island.player_spawn))
	island.spawn_food(GameState.run_seed + GameState.day * 7919)
	island.spawn_cells(GameState.run_seed + GameState.day * 7919)
	if fainted or shared:
		GameState.set_health(12)
		GameState.set_hunger(maxf(GameState.hunger, 60.0))
	elif GameState.health < 8:
		GameState.set_health(8)
	apply_darkness()
	var days_left := GameState.MAX_DAYS - GameState.day + 1
	var text := "He dragged you back to the hut. The black grows deeper.\nHe has set new traps where you were busy."
	if fainted:
		text = "You collapsed. He found you before dawn and dragged you back to his hut.\nHe has set new traps where you were busy."
	if shared:
		text = "Nobody came. He dragged you %s back to his hut.\nHe has set new traps where you were busy." % ("both" if GameState.party() == 2 else "all")
	if days_left == 1:
		text = "This is your last chance."
	if bought:
		text = "You wake up after all. One more day - make it count."
	hud.show_card("DAY %d" % GameState.day, text)
	await get_tree().create_timer(2.8).timeout
	hud.hide_card()
	await hud.fade(0.0, 0.8)
	player.input_locked = false
	caveman.enabled = true
	_busy = false


## Portals: once a run, an ad buys one more day (never in co-op).
func _one_more_day() -> bool:
	if partner or not Portal.can_offer():
		return false
	Portal.offered()
	return await hud.offer_day() and await Portal.reward()


## Whether the player is playing right now (not a menu, a cutscene, an end).
func in_play() -> bool:
	return _started and not _busy and hud != null and not hud.paused and not hud.ended


func _on_invited(_code: String) -> void:
	_to_menu()


## Out of days. If he caught you, the last thing you see is his face.
func _game_over(caught: bool) -> void:
	if play_endings:
		if caught and not caveman.barefaced:
			await play_ending("unmask")
		await play_ending("gameover")
	_show_end(false, "")


## Debug panel: the moment he takes off his mask (what you see if he
## catches you on the last day), then back to the game as it was.
func rehearse_unmask() -> void:
	if _busy or player.downed or player.helpless or player.riding:
		return
	_busy = true
	var bare := caveman.barefaced
	var yaw := player.rotation.y
	player.seize()
	player.input_locked = true
	player.force_unhide()
	player.off_ladder()
	if touch:
		touch.release_all()
	caveman.put_on_mask()
	await play_ending("unmask")
	if not bare:
		caveman.put_on_mask()
	caveman.hold_position(0.0)
	caveman.reset_to(island.far_waypoint(player.global_position))
	hud.set_cinematic(false)
	player.camera.make_current()
	player.respawn(player.global_position, yaw)
	player.input_locked = false
	caveman.enabled = true
	_busy = false
	await hud.fade(0.0, 0.6)


## The end screen. The run is over: nothing to come back to.
func _show_end(won: bool, ending: String) -> void:
	if island.underground.marks:
		island.underground.marks.forget()
	hud.show_end(won, ending)


## Runs an ending cutscene (scripts/intro/endings.gd) and waits for it.
func play_ending(ending: String) -> void:
	var cut := EndingCutscene.new()
	cut.name = "Ending"
	add_child(cut)
	cut.setup(self)
	cut.play(ending)
	await cut.finished


func _on_escaped(ending: String, from_partner := false) -> void:
	if partner and not from_partner:
		Net.send("escaped", [ending])
	if _busy:
		return
	_busy = true
	player.input_locked = true
	caveman.enabled = false
	if touch:
		touch.release_all()
	Sfx.play("win", -6.0)
	Portal.won()
	if play_endings:
		await play_ending(ending)
	else:
		await hud.fade(1.0, 1.5)
	_show_end(true, ending)


func _restart() -> void:
	get_tree().paused = false
	if partner:
		# Co-op: the host starts a new game for both.
		if Net.is_host:
			Net.start_game()
		else:
			GameState.say("Only the host can start a new game.")
		return
	if not Portal.was_offered():
		await Portal.ad_break()
	GameState.new_game()
	get_tree().change_scene_to_file("res://scenes/loading.tscn")


func _to_menu() -> void:
	get_tree().paused = false
	if Net.active:
		Net.leave()
	get_tree().change_scene_to_file("res://scenes/menu.tscn")


# --- co-op ---------------------------------------------------------------------------

## Caught or collapsed with others around: you go down instead of losing
## the day. They have DOWN_TIME seconds to haul you up; when everyone is
## down, or nobody came in time, the day is lost for all.
func _go_down(caught: bool) -> void:
	if player.downed or player.helpless or _busy:
		return
	if touch:
		touch.release_all()
	for s: EscapeStation in get_tree().get_nodes_in_group("stations"):
		if not s._remote_seq:
			s.cancel_sequence()
	# Whatever you were doing (climbing, falling, working) is over right now.
	player.seize()
	player.input_locked = true
	var spot := player.hidden_in
	if caught:
		caveman.hold_position(2.0)
		await _jumpscare()
		if Net.is_host:
			caveman.reset_to(island.far_waypoint(player.global_position))
	else:
		player.force_unhide()
		Sfx.play("drop", -6.0, 0.6)
	if _busy or not is_inside_tree():
		return  # the day was lost (or won) meanwhile
	player.off_ladder()
	if spot:
		player.global_position = spot.exit_point
	if partners.is_empty():
		_lose_day(false, true)  # they left just now
		return
	player.downed = true
	player.helpless = false
	_down_t = DOWN_TIME
	Net.send("downed")
	var tw := create_tween().set_parallel(true)
	tw.tween_property(player.head, "position:y", 0.3, 0.6)
	tw.tween_property(player.head, "rotation:z", 0.9, 0.6)
	await hud.fade(0.35, 0.4)
	if player.downed:
		GameState.say("You're down. Hold on - %s can still pull you up." % _friends())


func _friends() -> String:
	return "your partner" if GameState.party() == 2 else "the others"


## Somebody hauled you up.
func _revived(by: int) -> void:
	if not player.downed or _busy:
		return
	_stand_up()
	GameState.set_health(12)
	GameState.say("%s hauls you to your feet." % Net.name_of(by, true))
	Sfx.play("breath", -6.0, 1.0)


func _stand_up() -> void:
	player.downed = false
	player.helpless = false
	_down_t = 0.0
	_all_down_t = 0.0
	player.head.rotation.z = 0.0
	player.reset_view()
	player.input_locked = _busy
	hud.fade(0.0, 0.5)
	hud.set_banner("")


## Everyone who is down, except you.
func downed_partners() -> Array[RemotePlayer]:
	var out: Array[RemotePlayer] = []
	for r: RemotePlayer in partners.values():
		if r.downed:
			out.append(r)
	return out


var _all_down_t := 0.0


func _coop_tick(delta: float) -> void:
	var down := downed_partners()
	# EASY and NORMAL: a mark leads you to them, until you are close.
	var lost: Array[RemotePlayer] = []
	if GameState.sewer_aids() and not (_busy or player.downed or player.helpless):
		lost = down
	hud.rescue.show_for(lost)
	# Nobody left standing: the host calls it (after a moment, so somebody
	# who is just getting up counts).
	_all_down_t = _all_down_t + delta if player.downed and down.size() == partners.size() else 0.0
	if player.downed:
		_down_t -= delta
		hud.set_banner("YOU'RE DOWN  -  %s can help you up  %d" % [_friends(), ceili(maxf(_down_t, 0.0))])
		if not _busy and (_down_t <= 0.0 or (Net.is_host and _all_down_t > 0.7)):
			_down_t = 0.0
			_request_lose_day()
	elif down.size() == 1:
		hud.set_banner("%s IS DOWN - get to them and help them up!" % Net.name_of(down[0].peer_id).to_upper())
	elif down.size() > 1:
		var names := down.map(func(r: RemotePlayer): return Net.name_of(r.peer_id).to_upper())
		hud.set_banner("%s ARE DOWN - get to them and help them up!" % " AND ".join(names))
	else:
		hud.set_banner("")


## The day is lost for everyone (all down, or time ran out).
func _request_lose_day() -> void:
	if _busy:
		return
	if Net.is_host or partners.is_empty():
		Net.send("lose_day")
		_lose_day(false, true)
	elif _asked_t < Time.get_ticks_msec():
		_asked_t = Time.get_ticks_msec() + 1000
		Net.send_to(1, "need_lose_day")


var _asked_t := 0


## One of the others left: the rest carry on (alone, if they were the last).
func partner_left(id: int) -> void:
	var r: RemotePlayer = partners.get(id)
	if r == null:
		return
	var who := Net.name_of(id, true)
	partners.erase(id)
	if island.underground.marks:
		island.underground.marks.partner_gone()
	for s: EscapeStation in get_tree().get_nodes_in_group("stations"):
		s.remote_gone()
	caveman.players.erase(r)
	if caveman.player == r:
		caveman.player = player
	r.queue_free()
	if not partners.is_empty():
		GameState.say("%s left the island." % who)
		return
	hud.set_banner("")
	hud.rescue.show_for(downed_partners())
	if player.downed:
		# Nobody left to help you up.
		_stand_up()
		_lose_day(false, true)
	GameState.say("%s left the island. You're on your own now." % who)


## Something another player's machine (`from`) tells this one.
func net_event(event: String, args: Array, from: int) -> void:
	match event:
		"caught":
			_go_down(true)
		"revive":
			_revived(from)
		"downed":
			if partners.has(from):
				partners[from].downed = true
			Sfx.play("stinger", -6.0, 0.8)
		"lose_day":
			_lose_day(false, true)
		"need_lose_day":
			if Net.is_host:
				_request_lose_day()
		"escaped":
			_on_escaped(args[0], true)
		"stun":
			if Net.is_host:
				caveman.stun(args[0] if args.size() > 0 else Vector3.ZERO)
		"flinch":
			if Net.is_host:
				caveman.flinch()
		"chalk", "chalk_end", "chalk_all", "chalk_seen":
			if island and island.underground and island.underground.marks:
				island.underground.marks.net_event(event, args)
		"trap":
			if island:
				Net.applying_remote = true
				island.add_trap(args[1], args[2], Vector2(cos(args[3]), sin(args[3])), args[0])
				Net.applying_remote = false
