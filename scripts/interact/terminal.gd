class_name Terminal
extends Interactable
## The survivors' old rugged laptop inside the box on the tree. Its screen
## wakes up when the box is opened; using it shows their last log and then
## the credits (TerminalScreen), and the game carries on.

var awake := false
var used := false
var _screen: MeshInstance3D
var _light: OmniLight3D


func setup() -> Terminal:
	var body := LowPoly.mat(Color(0.18, 0.19, 0.17))
	LowPoly.mesh(self, LowPoly.box_mesh(Vector3(0.42, 0.03, 0.3)), Color.WHITE, Vector3(0, 0.015, 0), Vector3.ZERO, 0.0, body)
	var lid := Node3D.new()
	lid.position = Vector3(0, 0.03, -0.14)
	lid.rotation.x = 0.35
	add_child(lid)
	LowPoly.mesh(lid, LowPoly.box_mesh(Vector3(0.42, 0.28, 0.02)), Color.WHITE, Vector3(0, 0.14, 0), Vector3.ZERO, 0.0, body)
	_screen = LowPoly.mesh(lid, LowPoly.box_mesh(Vector3(0.36, 0.22, 0.005)), Color(0.02, 0.05, 0.02), Vector3(0, 0.14, 0.012))
	_light = OmniLight3D.new()
	_light.light_color = Color(0.4, 1.0, 0.45)
	_light.light_energy = 0.0
	_light.omni_range = 2.0
	_light.position = Vector3(0, 0.2, 0.25)
	add_child(_light)
	LowPoly.add_box_collision(self, Vector3(0.5, 0.35, 0.4), Vector3(0, 0.15, 0))
	collision_layer = 0
	return self


## The box is open: the screen flickers on.
func wake() -> void:
	awake = true
	collision_layer = 8
	_screen.material_override = LowPoly.mat(Color(0.25, 0.9, 0.3), 2.5)
	var tw := create_tween()
	tw.tween_property(_light, "light_energy", 0.8, 0.6)


func get_prompt(_player: Player) -> String:
	return "Use the laptop" if awake else ""


func interact(player: Player) -> void:
	if not awake or player.acting:
		return
	used = true
	Sfx.play("beep", -6.0)
	var screen := TerminalScreen.new()
	get_tree().current_scene.add_child(screen)
	await screen.run(player)


# --- co-op ----------------------------------------------------------------------

func net_state() -> Dictionary:
	return {"aw": awake}


func apply_net_state(d: Dictionary) -> void:
	if d.get("aw", false) and not awake:
		wake()
