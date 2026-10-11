class_name Ladder
extends Interactable
## Moves the player between two points (tower base <-> platform).

var label := "Climb"
var target := Vector3.ZERO


func setup(lbl: String, dest: Vector3, size: Vector3, offset: Vector3) -> Ladder:
	label = lbl
	target = dest
	LowPoly.add_box_collision(self, size, offset)
	return self


func get_prompt(_player: Player) -> String:
	return label


func interact(player: Player) -> void:
	Sfx.play_3d("step", global_position, 2.0)
	NoiseBus.emit_noise(global_position, 0.3, "player")
	player.teleport_to(target)
