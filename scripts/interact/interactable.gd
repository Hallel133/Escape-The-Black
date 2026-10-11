class_name Interactable
extends StaticBody3D
## Base for anything the player can aim at and use (layer "interactable").
## Subclasses override get_prompt() and interact().


func _init() -> void:
	collision_layer = 8
	collision_mask = 0


## Text shown under the crosshair. Empty string = nothing to do here.
func get_prompt(_player: Player) -> String:
	return ""


func interact(_player: Player) -> void:
	pass
