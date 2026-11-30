class_name HideSpot
extends Interactable
## Bed, locker, barrel or bush. If the Caveman did not see you get in,
## he cannot find you.

var label := "Hide"
var hide_point := Vector3.ZERO
var exit_point := Vector3.ZERO
var cam_height := 0.5


func setup(lbl: String, size: Vector3, offset: Vector3, hide_pt: Vector3, exit_pt: Vector3, cam_h := 0.5) -> HideSpot:
	label = lbl
	hide_point = hide_pt
	exit_point = exit_pt
	cam_height = cam_h
	LowPoly.add_box_collision(self, size, offset)
	return self


func get_prompt(player: Player) -> String:
	return "Get out" if player.hidden_in == self else label


func interact(player: Player) -> void:
	if player.hidden_in == self:
		player.exit_hide()
	else:
		player.enter_hide(self)


# --- co-op: numbered so the partner's hiding place can be named ----------

func net_state() -> Dictionary:
	return {}


func apply_net_state(_d: Dictionary) -> void:
	pass
