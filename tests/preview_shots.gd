extends Node
## Films one scene of the portals' preview video as numbered pictures.
## tools/portals/preview.sh runs all of them and joins them.
##   godot --path . --fixed-fps 30 res://tests/preview_shots.tscn -- <out_dir> <scene> <width> <height> [every nth frame]

var main: Node3D
var player: Player
var him: Caveman
var island: Island
var dir := ""
var every := 1
var _n := 0


func _ready() -> void:
	var a := OS.get_cmdline_user_args()
	dir = a[0].path_join(a[1])
	if a.size() > 4:
		every = int(a[4])
	DirAccess.make_dir_recursive_absolute(dir)
	RenderingServer.render_loop_enabled = false
	var win := get_window()
	win.size = Vector2i(160, 90)  # small while it warms up
	GameState.skip_intro = a[1] != "storm"
	GameState.difficulty = GameState.Difficulty.NORMAL
	GameState.new_game()
	GameState.run_seed = 4242
	seed(7)
	main = load("res://scenes/main.tscn").instantiate()
	add_child(main)
	var size := Vector2i(int(a[2]), int(a[3]))
	if a[1] == "storm":
		await _pass(5.2)
		win.size = size
		await _film(2.0)
		get_tree().quit()
		return
	await _pass(5.0)
	island = main.island
	player = main.player
	him = main.caveman
	him.enabled = false
	GameState.debug.god = true
	main.hud.visible = size.x > size.y  # no room for it in the tall one
	await call("_" + a[1], win, size)
	get_tree().quit()


func _process(_delta: float) -> void:
	if main and main.get("hud"):
		for bar: ColorRect in main.hud._letterbox:
			bar.visible = false
	if him and him.enabled:
		him._since_seen = 0.0  # (he overlooks a player in god mode)


func _pass(seconds: float) -> void:
	for i in int(seconds * 30.0):
		await get_tree().process_frame


## Nothing is drawn outside this, so getting ready is quick.
func _film(seconds: float) -> void:
	for i in int(seconds * 30.0):
		RenderingServer.render_loop_enabled = i % every == 0
		await get_tree().process_frame
		if i % every == 0:
			await RenderingServer.frame_post_draw
			get_viewport().get_texture().get_image().save_jpg(dir.path_join("%04d.jpg" % _n), 0.95)
			_n += 1


func _look(at: Vector3) -> void:
	var d := at - player.camera.global_position
	player.set_look(atan2(-d.x, -d.z), atan2(d.y, Vector2(d.x, d.z).length()))


func _place(at: Vector3, look: Vector3) -> void:
	player.teleport_to(at + Vector3(0, 0.1, 0))
	await _pass(0.6)
	_look(look)


## Running through the jungle by flashlight.
func _jungle(win: Window, size: Vector2i) -> void:
	var from := island.ground(-18, -4)
	await _place(from, island.ground(-18, -20) + Vector3(0, 1.2, 0))
	Input.action_press("move_forward")
	Input.action_press("sprint")
	win.size = size
	var tw := create_tween()
	var y := player.rotation.y
	tw.tween_method(func(k: float): player.set_look(y + sin(k * 2.2) * 0.25, -0.04), 0.0, 2.6, 2.6)
	await _film(1.9)


## Down in the sewer.
func _sewer(win: Window, size: Vector2i) -> void:
	var ug := island.underground
	var ex: Vector3 = ug.tile_center(Underground.W - 4, Underground.EXIT_ROW * 2 + 1)
	await _place(ex + Vector3(-8, 0, 0), ex + Vector3(6, 1.4, 0))
	Input.action_press("move_forward")
	win.size = size
	await _film(2.4)


func _face_off(gap: float) -> void:
	# On the open beach, he comes from the trees.
	var at := island.wreck_spawn
	var to := Vector3(-at.x, 0, -at.z).normalized()
	at += to * 2.0
	var there := at + to * gap
	him.reset_to(island.ground(there.x, there.z))
	him.rotation.y = atan2(-to.x, -to.z)
	at = island.ground(at.x, at.z)
	await _place(at, him.global_position + Vector3(0, 1.5, 0))


## He sees you, roars and comes.
func _chase(win: Window, size: Vector2i) -> void:
	await _face_off(8.5)
	him.enabled = true
	him._enter(Caveman.State.CHASE)
	win.size = size
	_track(3.0)
	await _film(2.5)


## The flare gun knocks him down.
func _flare(win: Window, size: Vector2i) -> void:
	player.set_held("flaregun")
	await _face_off(6.5)
	him.enabled = true
	him._enter(Caveman.State.CHASE)
	him._roar_t = 0.0
	win.size = size
	_track(0.55)
	_film(2.4)
	await _pass(0.55)
	player._fire_flare()
	await _pass(1.9)


func _track(seconds: float) -> void:
	for i in int(seconds * 30.0):
		_look(him.global_position + Vector3(0, 1.35, 0))
		await get_tree().process_frame


func _ending(what: String, at: Vector3, from: float, seconds: float, win: Window, size: Vector2i) -> void:
	player.input_locked = true
	player.global_position = island.ground(at.x, at.z) + Vector3(0, 0.1, 0)
	var cut := EndingCutscene.new()
	main.add_child(cut)
	cut.setup(main)
	cut.play(what)
	await _pass(from)
	win.size = size
	await _film(seconds)


func _aliens(win: Window, size: Vector2i) -> void:
	await _ending("aliens", island.ground_v(Island.CIRCLE + Vector2(4, 4)), 10.6, 2.4, win, size)


func _boat(win: Window, size: Vector2i) -> void:
	await _ending("boat", island.wreck_spawn, 5.8, 2.4, win, size)


## The last thing you see.
func _scare(win: Window, size: Vector2i) -> void:
	await _face_off(2.5)
	win.size = size
	main._on_caught()
	await _film(1.1)
