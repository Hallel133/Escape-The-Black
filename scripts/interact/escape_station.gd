class_name EscapeStation
extends Interactable
## Base for the three escape routes. Handles the final timed sequence
## (engine start, waiting for rescue, the ritual): it pulses noise and can
## require the player to stay close.

var seq_active := false
var seq_label := ""
var seq_time := 0.0
var seq_total := 0.0
var seq_noise_every := 0.0
var seq_loudness := 0.0
var seq_radius := 0.0
var _seq_loop: Node
var _noise_t := 0.0


func _ready() -> void:
	add_to_group("stations")


func start_sequence(label: String, duration: float, noise_every: float, loudness: float, radius: float, loop_sound: String) -> void:
	seq_active = true
	seq_label = label
	seq_time = duration
	seq_total = duration
	seq_noise_every = noise_every
	seq_loudness = loudness
	seq_radius = radius
	_noise_t = 0.0
	GameState.mark_activity(global_position)
	if loop_sound != "":
		_seq_loop = Sfx.make_loop(loop_sound, self, 4.0)
		_seq_loop.play()


func cancel_sequence(msg := "") -> void:
	if not seq_active:
		return
	seq_active = false
	_stop_loop()
	_on_cancel()
	if msg != "":
		GameState.say(msg)


func sequence_text() -> String:
	return "%s  %d" % [seq_label, ceili(seq_time)]


func _physics_process(delta: float) -> void:
	if not seq_active:
		return
	seq_time -= delta
	_noise_t -= delta
	if _noise_t <= 0.0:
		_noise_t = seq_noise_every
		NoiseBus.emit_noise(global_position, seq_loudness, "station")
	if seq_radius > 0.0:
		var p := get_tree().get_first_node_in_group("player") as Player
		if p and (p.global_position.distance_to(global_position) > seq_radius or p.hidden_in != null):
			cancel_sequence(_leave_message())
			return
	_on_tick(1.0 - seq_time / seq_total)
	if seq_time <= 0.0:
		seq_active = false
		_stop_loop()
		_on_complete()


func _stop_loop() -> void:
	if _seq_loop:
		_seq_loop.queue_free()
		_seq_loop = null


## Consumes the held item and stores progress.
func use_item(player: Player, flag: String, msg: String) -> void:
	player.consume_item()
	if flag != "":
		GameState.set_progress(flag, true)
	Sfx.play_3d("fix", global_position)
	NoiseBus.emit_noise(global_position, 0.7, "player")
	GameState.mark_activity(global_position)
	GameState.say(msg)
	_refresh()


func _refresh() -> void:
	pass


func _on_tick(_t: float) -> void:
	pass


func _on_cancel() -> void:
	pass


func _on_complete() -> void:
	pass


func _leave_message() -> String:
	return "You stepped away. It stopped."
