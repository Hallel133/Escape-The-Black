class_name EscapeStation
extends Interactable
## Base for the three escape routes. Handles the final timed sequence
## (engine start, waiting for rescue, the ritual): it pulses noise and can
## require the player to stay close.

## Which route in GameState.ROUTES this station advances.
var route := ""
## Per step flag: [prompt when holding the item, prompt without it, message when done].
var texts := {}
var seq_active := false
var seq_label := ""
var seq_time := 0.0
var seq_total := 0.0
var seq_noise_every := 0.0
var seq_loudness := 0.0
var seq_radius := 0.0
var _seq_loop: Node
var _noise_t := 0.0
var _loop_name := ""
## Co-op: the partner is running this sequence (here it only counts down).
var _remote_seq := false
var _remote_state := {}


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
	_remote_seq = false
	_loop_name = loop_sound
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
	if _remote_seq:
		seq_time = maxf(0.0, seq_time - delta)
		_on_tick(1.0 - seq_time / maxf(seq_total, 0.01))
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


## Prompt for the route's next step at this station ("" when it is ready).
func step_prompt(player: Player) -> String:
	var st := GameState.next_step(route)
	if st.is_empty():
		return ""
	var t: Array = texts.get(st.flag, ["Use " + GameState.item_name(st.item), "Needs " + GameState.item_name(st.item), ""])
	var count := ""
	if st.get("count", 1) > 1:
		count = " (%d/%d)" % [int(GameState.progress[st.flag]), st.count]
	if st.get("at", "") != "":
		return t[1]
	return (t[0] if player.held == st.item else t[1]) + count


## Uses the held item on the route's next step: the player does it with an
## animation (see PlayerActions) and the step only counts when that is done.
## Returns true if the item fits this step (the work has started).
func try_step(player: Player) -> bool:
	var st := GameState.next_step(route)
	if st.is_empty() or st.get("at", "") != "" or player.held != st.item or player.acting:
		return false
	_do_step(player, st)
	return true


func _do_step(player: Player, st: Dictionary) -> void:
	var done: bool = await player.actions.run(st.get("act", "place"), action_point(st), func(i: int): on_action_hit(st, i))
	if not done or player.held != st.item:
		_refresh()  # cancelled (caught): nothing counts, the item stays in your hand
		return
	if not st.get("keep", false):
		player.consume_item()
	var value = int(GameState.progress[st.flag]) + 1 if st.get("count", 1) > 1 else true
	GameState.set_progress(st.flag, value)
	var t: Array = texts.get(st.flag, ["", "", ""])
	NoiseBus.emit_noise(global_position, st.get("noise", 0.7), "player")
	GameState.mark_activity(global_position)
	var msg: String = t[2]
	if st.get("count", 1) > 1:
		msg += " (%d/%d)" % [value, st.count]
	GameState.say(msg)
	_refresh()
	_on_step_done(st)


## Where on this station the player works for a step (world space).
func action_point(_st: Dictionary) -> Vector3:
	return global_position + Vector3(0, 0.8, 0)


## Called on every blow while hammering or cutting for a step.
func on_action_hit(_st: Dictionary, _i: int) -> void:
	pass


func _on_step_done(_st: Dictionary) -> void:
	pass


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


## Co-op: a player left. If this was theirs it stops; if it is still going
## on another machine, that machine says so again within a second.
func remote_gone() -> void:
	if _remote_seq:
		apply_net_state({"sa": false})


# --- co-op: the sequence the partner started counts down here too ------------

func net_state() -> Dictionary:
	if _remote_seq:
		return _remote_state  # (not ours: nothing new to tell anyone)
	return {"sa": seq_active, "sl": seq_label, "st": ceili(seq_time), "tt": seq_total, "ls": _loop_name}


func apply_net_state(d: Dictionary) -> void:
	var on: bool = d.get("sa", false)
	_remote_state = d
	if on and not seq_active:
		seq_active = true
		_remote_seq = true
		seq_label = d.get("sl", "")
		seq_total = d.get("tt", 1.0)
		_loop_name = d.get("ls", "")
		if _loop_name != "":
			_seq_loop = Sfx.make_loop(_loop_name, self, 4.0)
			_seq_loop.play()
	if on and _remote_seq:
		seq_time = float(d.get("st", seq_time))
	elif not on and seq_active and _remote_seq:
		seq_active = false
		_remote_seq = false
		_stop_loop()
		_on_cancel()
	_refresh()
