class_name BambooStand
extends Interactable
## A stand of tall bamboo. Chop it with the machete for raft poles. Chopping
## is loud, and taking the poles means putting the machete down.

const COOLDOWN := 2.5

var _cooldown := 0.0


func setup() -> BambooStand:
	LowPoly.add_box_collision(self, Vector3(2.4, 3.0, 2.4), Vector3(0, 1.5, 0))
	return self


func _process(delta: float) -> void:
	_cooldown = maxf(0.0, _cooldown - delta)


func get_prompt(player: Player) -> String:
	if _cooldown > 0.0:
		return ""
	if GameState.route_ready("raft") or GameState.progress.raft_bamboo >= 4:
		return ""
	return "Cut bamboo with the Machete (LOUD)" if player.held == "machete" else "Tall bamboo - you'd need a Machete"


func interact(player: Player) -> void:
	if _cooldown > 0.0 or player.held != "machete" or GameState.progress.raft_bamboo >= 4 or player.acting:
		return
	# Three chops with the machete (leaves fly), then the poles come down.
	var dir := player.global_position - global_position
	dir.y = 0
	var cut_at := global_position + dir.normalized() * 1.1 + Vector3(0, 1.1, 0)
	if not await player.actions.run("cut", cut_at):
		return
	_cooldown = COOLDOWN
	var island := get_tree().get_first_node_in_group("island") as Island
	var at := global_position + dir.normalized() * 1.9
	at.y = island.height_at(at.x, at.z) + 0.05
	island.spawn_pickup("bamboo", at)
	Sfx.play_3d("twig", global_position, 4.0, 0.7)
	NoiseBus.emit_noise(global_position, 1.3, "player")
	GameState.mark_activity(global_position)
	GameState.say("CRACK. A bundle of poles falls. Take it to the raft.")
