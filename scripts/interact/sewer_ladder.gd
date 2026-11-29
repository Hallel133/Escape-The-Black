class_name SewerLadder
extends Interactable
## The iron rungs at the bottom of a sewer shaft: climb back up (to the
## grate, the bunker latrine, or the hatch on the other island).

var underground: Underground
var shaft := ""


func setup(ug: Underground, name: String) -> SewerLadder:
	underground = ug
	shaft = name
	LowPoly.add_box_collision(self, Vector3(1.0, 2.2, 0.5), Vector3(0, 1.1, 0))
	return self


func get_prompt(player: Player) -> String:
	if player.climbing:
		return ""
	match shaft:
		"exit":
			return "Climb up the shaft (east)"
		"toilet":
			return "Climb up to the bunker"
	return "Climb up to the grate"


func interact(player: Player) -> void:
	if player.climbing:
		return
	var island := underground.island
	var e: SewerEntrance = island.shaft_exits.get(shaft)
	if e == null:
		return
	# Shut from above? Shove it open from below (just as loud).
	e.open_up()
	underground.go_up(player, shaft, e.out_path(), e.out_yaw())
