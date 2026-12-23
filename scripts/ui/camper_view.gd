class_name CamperView
extends SubViewportContainer
## A camper on a small lit stage, for the menu, the dressing room and the
## lobby. Drag to turn them; focus("face") moves the camera in.

var look := {}
var nightmare := false
var draggable := true
var body: SurvivorBody

var _view: SubViewport
var _cam: Camera3D
var _yaw := 0.35
var _close := 0.0
var _close_goal := 0.0


func _init(l: Dictionary = {}, photo_face := false) -> void:
	look = l if not l.is_empty() else Look.HOST
	nightmare = photo_face
	stretch = true


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP if draggable else Control.MOUSE_FILTER_IGNORE
	_view = SubViewport.new()
	_view.own_world_3d = true
	_view.transparent_bg = true
	_view.msaa_3d = Viewport.MSAA_4X
	_view.handle_input_locally = false
	add_child(_view)
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0, 0, 0, 0)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.5, 0.58, 0.72)
	env.ambient_light_energy = 0.4
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	var we := WorldEnvironment.new()
	we.environment = env
	_view.add_child(we)
	# A campfire's warmth from one side, moonlight from behind.
	for l: Array in [[Vector3(-32, 38, 0), 1.05, Color(1.0, 0.86, 0.7)], [Vector3(-25, -140, 0), 0.8, Color(0.55, 0.7, 1.0)]]:
		var d := DirectionalLight3D.new()
		d.rotation_degrees = l[0]
		d.light_color = l[2]
		d.light_energy = l[1]
		_view.add_child(d)
	_cam = Camera3D.new()
	_cam.fov = 28.0
	_view.add_child(_cam)
	body = SurvivorBody.new().setup(look, nightmare)
	body.stand_anim = "relax"
	body.flashlight_on = false
	_view.add_child(body)
	_place_camera()


func dress(l: Dictionary, photo_face := false) -> void:
	look = l
	nightmare = photo_face
	if body:
		body.dress(l, photo_face)


## "face", or "" for the whole body.
func focus(on: String) -> void:
	_close_goal = 1.0 if on == "face" else 0.0


func _gui_input(event: InputEvent) -> void:
	if not draggable:
		return
	# (Touch arrives as mouse events here: emulate_mouse_from_touch.)
	var m := event as InputEventMouseMotion
	if m and m.button_mask & MOUSE_BUTTON_MASK_LEFT:
		_yaw += m.relative.x * 0.012
		accept_event()


func _process(delta: float) -> void:
	_view.render_target_update_mode = SubViewport.UPDATE_ALWAYS if is_visible_in_tree() else SubViewport.UPDATE_DISABLED
	if not is_visible_in_tree():
		return
	body.rotation.y = _yaw
	_close = lerpf(_close, _close_goal, minf(1.0, delta * 7.0))
	_place_camera()


func _place_camera() -> void:
	# The whole body with some air, whatever the shape of the frame.
	var aspect := size.x / maxf(size.y, 1.0)
	var far := 4.35 * maxf(1.0, 0.52 / maxf(aspect, 0.05))
	var near := 1.15 * maxf(1.0, 0.95 / maxf(aspect, 0.05))
	_cam.position = Vector3(0, lerpf(0.98, 1.64, _close), lerpf(far, near, _close))
	_cam.rotation = Vector3(-0.015, 0, 0)
