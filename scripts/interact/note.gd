class_name Note
extends Interactable
## A scrap of paper left by someone who came before you. Read it with Use.

var title := ""
var text := ""
var read := false


func setup(t: String, body: String) -> Note:
	title = t
	text = body
	var paper := LowPoly.mesh(self, LowPoly.box_mesh(Vector3(0.24, 0.01, 0.3)), Color(0.75, 0.72, 0.6), Vector3(0, 0.01, 0), Vector3(0, randf() * TAU, 0), 0.6)
	paper.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	LowPoly.add_box_collision(self, Vector3(0.6, 0.3, 0.6), Vector3(0, 0.15, 0))
	return self


func get_prompt(_player: Player) -> String:
	return "Read the note"


func interact(_player: Player) -> void:
	read = true
	Sfx.play("pickup", -8.0, 0.7)
	var hud := get_tree().get_first_node_in_group("hud")
	if hud:
		hud.show_card(title, text)
		get_tree().create_timer(7.0).timeout.connect(func(): if is_instance_valid(hud): hud.hide_card())
