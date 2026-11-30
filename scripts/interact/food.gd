class_name Food
extends Interactable
## Something to eat. Eating fills the hunger bar (and sometimes heals) and
## doesn't take your hand. New food grows back every day.

## kind: [name, hunger filled, quarter hearts healed, model, noise, message]
const KINDS := {
	"banana": ["Bananas", 22.0, 0, "food_banana", 0.2, "Sweet. Your stomach stops twisting."],
	"coconut": ["Coconut", 30.0, 2, "food_coconut", 0.9, "You crack it on a rock. Loud... but it's worth it."],
	"berries": ["Berries", 14.0, 0, "food_berries", 0.15, "A handful of sour berries."],
	"meat": ["Roasted Meat", 55.0, 4, "food_meat", 0.3, "You eat it fast. You don't ask what it was."],
}

var kind := "banana"
var eaten := false


func setup(k: String) -> Food:
	kind = k
	add_to_group("food")
	var model := Assets.instance(KINDS[k][3])
	if model == null:
		model = LowPoly.mesh(self, LowPoly.sphere(0.12, 8, 6), Color(0.9, 0.8, 0.2), Vector3(0, 0.12, 0))
	else:
		add_child(model)
	LowPoly.add_box_collision(self, Vector3(0.55, 0.45, 0.55), Vector3(0, 0.22, 0))
	return self


func get_prompt(player: Player) -> String:
	return "" if player.acting or eaten else "Eat %s" % KINDS[kind][0]


func interact(player: Player) -> void:
	if player.acting or eaten:
		return
	# You pick it up and eat it, bite by bite; it only fills you when it's eaten.
	if not await player.actions.run("eat", global_position + Vector3(0, 0.2, 0), Callable(), self):
		visible = true
		return
	eaten = true
	var k: Array = KINDS[kind]
	GameState.feed(k[1])
	GameState.heal(k[2])
	NoiseBus.emit_noise(global_position, k[4], "player")
	GameState.say(k[5])
	queue_free()


# --- co-op ----------------------------------------------------------------------

func net_state() -> Dictionary:
	return {"e": eaten}


func apply_net_state(d: Dictionary) -> void:
	if d.get("e", false):
		eaten = true
		visible = false
