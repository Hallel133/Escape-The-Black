class_name Pickup
extends Interactable
## An item lying in the world.

var item_id := ""


func setup(id: String) -> Pickup:
	item_id = id
	add_child(LowPoly.item_model(id))
	LowPoly.add_box_collision(self, Vector3(0.8, 0.5, 0.8), Vector3(0, 0.25, 0))
	return self


func get_prompt(_player: Player) -> String:
	return "Take %s" % GameState.item_name(item_id)


func interact(player: Player) -> void:
	player.take_item(self)


# --- co-op: it is there or it isn't (taking it frees it on both sides) ----

func net_state() -> Dictionary:
	return {}


func apply_net_state(_d: Dictionary) -> void:
	pass
