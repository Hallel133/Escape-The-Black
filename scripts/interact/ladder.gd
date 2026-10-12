class_name Ladder
extends Interactable
## A ladder the player climbs (tower base <-> platform). The climb follows
## `path` (feet positions) and takes a few seconds; see Player.climb().

var label := "Climb"
var path: Array[Vector3] = []
var face_yaw := 0.0


func setup(lbl: String, points: Array[Vector3], yaw: float, size: Vector3, offset: Vector3) -> Ladder:
	label = lbl
	path = points
	face_yaw = yaw
	LowPoly.add_box_collision(self, size, offset)
	return self


## Where the climb ends.
func destination() -> Vector3:
	return path[-1] if not path.is_empty() else global_position


func get_prompt(player: Player) -> String:
	return "" if player.climbing else label


func interact(player: Player) -> void:
	if player.climbing or path.is_empty():
		return
	Sfx.play_3d("step", global_position, 2.0)
	NoiseBus.emit_noise(global_position, 0.3, "player")
	player.climb(path, face_yaw)
