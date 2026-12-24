class_name Chalk
extends Node
## The stick of chalk (EASY and NORMAL, only down in the sewer). It lives in
## its own fixed box on the HUD, not on the ground: taking it out puts what
## you were holding aside, putting it away gives that back, and leaving the
## sewer puts it away by itself.
##
## Drawing is freehand: hold the left mouse button and the line follows the
## crosshair, or draw with a finger straight on the wall. Every frame the
## pointer's path since the last one is smoothed and cast onto the brick, so
## the line is as round as the hand that drew it. Nothing is snapped or
## joined up: past an edge or out of reach the line just ends.

const REACH := 3.2
## Rays along the pointer's path: one every this many radians, at most.
const STEP := 0.01
const MAX_RAYS := 32
const SEND_EVERY := 0.08
## Over a crack this wide (the walkway's edge along the wall) a line goes on.
const SAME_LINE := 0.12

var player: Player
var marks: SewerMarks
## Touch: the finger on the wall (INF = none), and whether a finger draws
## or looks around.
var finger := Vector2.INF
var touch_draw := true
var drawing := false

## What you held before you took the chalk out.
var _aside := ""
var _id := ""
var _sent := 0
var _send_t := 0.0
## The last two pointer rays ([origin, direction]) and the last hit.
var _rays: Array = []
var _last := {}
var _blocked := false
var _hint_t := 0.0
var _told := false
var _sound: AudioStreamPlayer
var _rub := 0.0


func setup(p: Player) -> void:
	player = p


## You have chalk here: down in the sewer, on EASY or NORMAL.
func available() -> bool:
	return marks != null and GameState.sewer_aids() and marks.underground.contains(player.global_position)


func in_hand() -> bool:
	return player.held == "chalk"


func take_out() -> void:
	if in_hand() or not available() or player.acting or player.hidden_in or player.downed or player.helpless:
		return
	_aside = player.held
	player.set_held("chalk")
	Sfx.play("pickup", -8.0, 1.3)
	if not _told:
		_told = true
		GameState.say("Chalk. Drag your finger over the wall or the floor to draw." if GameState.touch_mode else "Chalk. Hold the left mouse button and draw on the wall or the floor.")


## Back in its box; your hand holds what it held before.
func put_away() -> void:
	_stop()
	if not in_hand():
		return
	var back := _aside
	_aside = ""
	player.set_held(back)


## The left mouse button belongs to the chalk while it is in your hand (E
## still uses things).
func takes_click() -> bool:
	return in_hand() and not GameState.touch_mode and Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT) and not Input.is_physical_key_pressed(KEY_E)


## Touch: a finger on the picture draws (instead of looking around).
func finger_draws() -> bool:
	return in_hand() and touch_draw


func _process(delta: float) -> void:
	_hint_t -= delta
	if in_hand() and not available():
		put_away()
	var free := not (player.input_locked or player.menu_open or player.acting or player.downed or player.climbing \
		or player.riding or player.hidden_in or GameState.debug_panel_open)
	if free and Input.is_action_just_pressed("chalk"):
		if in_hand():
			put_away()
			Sfx.play("pickup", -10.0, 1.1)
		else:
			take_out()
	if in_hand() and Input.is_action_just_pressed("chalk_draw"):
		touch_draw = not touch_draw
	var down := free and in_hand() and _pointer_down()
	if down:
		_draw_to(_ray())
	elif drawing:
		_stop()
	_rubbing(delta)
	if _id != "":
		_send_t -= delta
		if _send_t <= 0.0:
			_send_t = SEND_EVERY
			_send()


func _pointer_down() -> bool:
	if GameState.touch_mode:
		return finger != Vector2.INF
	if not Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT):
		_blocked = false
		return false
	# The click that gives the game the mouse (back) isn't a dab of chalk.
	if not drawing and Input.mouse_mode != Input.MOUSE_MODE_CAPTURED and DisplayServer.get_name() != "headless":
		_blocked = true
	return not _blocked


func _ray() -> Array:
	var cam := player.camera
	if GameState.touch_mode:
		return [cam.project_ray_origin(finger), cam.project_ray_normal(finger)]
	return [cam.global_position, -cam.global_basis.z]


# --- the line -----------------------------------------------------------------------------

## The pointer has moved to `ray`. The path between frames is a smooth curve
## through the middles of the last positions, not a straight jump.
func _draw_to(ray: Array) -> void:
	if not drawing:
		drawing = true
		_rays = [ray, ray]
		_last = {}
		_touch_wall(ray)
		return
	var a := _mid(_rays[0], _rays[1])
	var b: Array = _rays[1]
	var c := _mid(b, ray)
	_rays = [b, ray]
	_curve(a, b, c)


func _curve(a: Array, b: Array, c: Array) -> void:
	var way: float = (a[1] as Vector3).angle_to(b[1]) + (b[1] as Vector3).angle_to(c[1]) \
		+ ((a[0] as Vector3).distance_to(b[0]) + (b[0] as Vector3).distance_to(c[0])) * 0.5
	if way < 0.0005:
		return
	var n := clampi(ceili(way / STEP), 1, MAX_RAYS)
	for i in range(1, n + 1):
		var t := float(i) / n
		_touch_wall(_between(_between(a, b, t), _between(b, c, t), t))


static func _between(a: Array, b: Array, t: float) -> Array:
	return [(a[0] as Vector3).lerp(b[0], t), (a[1] as Vector3).lerp(b[1], t).normalized()]


static func _mid(a: Array, b: Array) -> Array:
	return _between(a, b, 0.5)


func _stop() -> void:
	if not drawing:
		return
	if _rays.size() == 2 and not _last.is_empty():
		# The last half step, right up to where the pointer was let go.
		_touch_wall(_rays[1])
	drawing = false
	_rays = []
	_end_line()


## Where `ray` meets brick or concrete chalk will stick to ({} = nowhere).
func _hit(ray: Array) -> Dictionary:
	var from: Vector3 = ray[0]
	var q := PhysicsRayQueryParameters3D.create(from, from + (ray[1] as Vector3) * REACH, GameState.L_WORLD)
	var h := player.get_world_3d().direct_space_state.intersect_ray(q)
	if h.is_empty() or not marks.underground.nav.is_ancestor_of(h.collider) or h.normal.y < -0.6:
		return {}
	if h.normal.y > 0.7 and marks.underground.surface_at(h.position) == "water":
		_hint("Chalk won't hold under water. Try the wall, or the dry floor.")
		return {}
	return {"p": h.position, "n": h.normal, "ray": ray}


func _touch_wall(ray: Array) -> void:
	var h := _hit(ray)
	if h.is_empty():
		_end_line()
		return
	if _last.is_empty() or _id == "":
		_start_line(h)
	elif _same_plane(_last, h):
		_push(h)
	else:
		_round_corner(_last, h)
	_last = h


static func _same_plane(a: Dictionary, b: Dictionary) -> bool:
	return (a.n as Vector3).dot(b.n) > 0.999 and absf((b.p - a.p).dot(a.n)) < 0.01


## The pointer went from one surface to another: find the edge between them.
## Where they meet the line goes on round it; if there is only air between
## (the far wall of a side tunnel) it ends and a new one starts over there.
func _round_corner(a: Dictionary, b: Dictionary) -> void:
	for i in 7:
		var m := _hit(_mid(a.ray, b.ray))
		if m.is_empty():
			break
		if _same_plane(a, m):
			a = m
		else:
			b = m
	if a != _last:
		_push(a)
	if (a.p as Vector3).distance_to(b.p) < SAME_LINE:
		_push(b, true)
	else:
		_end_line()
		_start_line(b)


func _start_line(h: Dictionary) -> void:
	if not marks.room():
		_hint("The chalk is worn down to nothing.")
		return
	_id = marks.begin()
	_sent = 0
	_push(h, true)


func _push(h: Dictionary, always := false) -> void:
	if _id == "":
		return
	var p: PackedVector3Array = marks.strokes[_id].p
	var d: float = p[-1].distance_to(h.p) if not p.is_empty() else 0.0
	if d < 0.008 and not always:
		return
	_rub += d
	marks.extend(_id, PackedVector3Array([h.p]), PackedVector3Array([h.n]))
	if p.size() + 1 >= SewerMarks.STROKE_POINTS - 1:
		# A very long line goes on as the next one, from the same point.
		_end_line()
		_start_line(h)


func _end_line() -> void:
	_last = {}
	if _id == "":
		return
	_send()
	marks.finish(_id)
	if marks.strokes.has(_id):
		Net.send("chalk_end", [_id, marks.packed(_id)])
	_id = ""


## Co-op: the partner watches the line grow.
func _send() -> void:
	if not Net.active or _id == "":
		return
	var n: int = marks.strokes[_id].p.size()
	if n > _sent:
		Net.send("chalk", [_id, _sent, marks.packed(_id, _sent)])
		_sent = n


func _hint(text: String) -> void:
	if _hint_t <= 0.0:
		_hint_t = 6.0
		GameState.say(text)


## The dry scrape of it, louder the faster you draw.
func _rubbing(delta: float) -> void:
	var speed := _rub / maxf(delta, 0.001)
	_rub = 0.0
	if _sound == null:
		if speed <= 0.0:
			return
		_sound = Sfx.make_loop("chalk", self, -60.0) as AudioStreamPlayer
		if _sound == null:
			return
		_sound.play()
	var want := linear_to_db(clampf(speed * 0.12, 0.0001, 0.2))
	_sound.volume_db = lerpf(_sound.volume_db, maxf(want, -60.0), minf(1.0, delta * 14.0))
