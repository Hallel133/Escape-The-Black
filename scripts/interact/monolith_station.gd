class_name MonolithStation
extends EscapeStation
## Escape #3: place three crystals and the bone idol in the monolith, then
## survive the ritual inside the stone circle. The ritual is very loud, and
## lights appear in the sky as something comes closer.

var _slots: Array[Node3D] = []
var _light: OmniLight3D
var _beam: MeshInstance3D


var _idol: Node3D
var _sky: Node3D


func setup() -> MonolithStation:
	route = "ritual"
	texts = {
		"crystals": ["Place Crystal", "Three hollows in the stone - needs Strange Crystals", "The crystal slides in and starts to glow."],
		"ritual_idol": ["Set the Bone Idol on the altar", "A carved niche below the crystals - needs a Bone Idol", "The idol's eyes light up. The stones are waiting."],
	}
	var model := Assets.instance("monolith")
	if model:
		add_child(model)
	else:
		LowPoly.mesh(self, LowPoly.box_mesh(Vector3(1.3, 4.2, 0.7)), Color(0.08, 0.08, 0.1), Vector3(0, 2.1, 0))
	for i in 3:
		var slot := LowPoly.item_model("crystal")
		slot.position = Vector3(-0.38 + i * 0.38, 1.82, 0.36)
		slot.scale = Vector3.ONE * 0.8
		slot.visible = false
		add_child(slot)
		_slots.append(slot)
	_idol = LowPoly.item_model("idol")
	_idol.position = Vector3(0, 1.15, 0.42)
	_idol.visible = false
	add_child(_idol)
	_light = OmniLight3D.new()
	_light.light_color = Color(0.6, 0.3, 1.0)
	_light.omni_range = 10.0
	_light.light_energy = 0.0
	_light.position = Vector3(0, 3.0, 1.0)
	add_child(_light)
	_beam = LowPoly.mesh(self, LowPoly.cylinder(1.6, 1.6, 120.0, 8), Color(0.6, 0.4, 1.0), Vector3(0, 60.0, 0), Vector3.ZERO, 3.0)
	_beam.visible = false
	LowPoly.add_box_collision(self, Vector3(1.6, 4.4, 1.0), Vector3(0, 2.1, 0))
	_refresh()
	return self


func _refresh() -> void:
	var n: int = GameState.progress.crystals
	for i in _slots.size():
		_slots[i].visible = i < n
	_idol.visible = GameState.progress.ritual_idol
	_light.light_energy = 0.4 * n + (0.6 if _idol.visible else 0.0)


func get_prompt(player: Player) -> String:
	if seq_active:
		return "The ritual... stay inside the circle!"
	var p := step_prompt(player)
	return p if p != "" else "Begin the ritual (VERY LOUD)"


func interact(player: Player) -> void:
	if seq_active:
		return
	if not GameState.route_ready(route):
		try_step(player)
		return
	GameState.say("The stones begin to sing. Something is listening...")
	start_sequence("Ritual", GameState.by_difficulty(22.0, 30.0, 38.0), 2.5, 4.0, 9.0, "ritual")


func action_point(st: Dictionary) -> Vector3:
	if st.flag == "crystals":
		var n: int = mini(GameState.progress.crystals, _slots.size() - 1)
		return _slots[n].global_position
	return _idol.global_position + Vector3(0, 0.1, 0)


func start_sequence(label: String, duration: float, noise_every: float, loudness: float, radius: float, loop_sound: String) -> void:
	super.start_sequence(label, duration, noise_every, loudness, radius, loop_sound)
	_sky_lights(true)


## Lights in the sky that come closer while the ritual runs.
func _sky_lights(on: bool) -> void:
	if _sky:
		_sky.queue_free()
		_sky = null
	if not on:
		return
	_sky = Node3D.new()
	add_child(_sky)
	for i in 3:
		var orb := LowPoly.mesh(_sky, LowPoly.sphere(1.2, 10, 6), Color(0.55, 1.0, 0.75), Vector3.ZERO, Vector3.ZERO, 8.0)
		var l := OmniLight3D.new()
		l.light_color = Color(0.5, 1.0, 0.7)
		l.light_energy = 0.0
		l.omni_range = 30.0
		orb.add_child(l)


func _on_tick(t: float) -> void:
	_light.light_energy = 1.2 + t * 6.0
	if _sky:
		var time := Time.get_ticks_msec() / 1000.0
		for i in _sky.get_child_count():
			var orb := _sky.get_child(i) as Node3D
			var a := i * TAU / 3.0 + time * (0.15 + t * 0.6)
			var dist := lerpf(170.0, 22.0, t * t)
			orb.position = Vector3(cos(a) * dist, lerpf(80.0, 30.0, t) + sin(time * 2.0 + i) * 3.0, sin(a) * dist)
			(orb.get_child(0) as OmniLight3D).light_energy = t * 3.0
	_beam.visible = t > 0.75
	if _beam.visible:
		_beam.scale = Vector3(t, 1, t)


func _on_cancel() -> void:
	_beam.visible = false
	_sky_lights(false)
	_refresh()


func _leave_message() -> String:
	return "You broke the circle. The stones fall silent."


func _on_complete() -> void:
	_sky_lights(false)
	GameState.escaped.emit("aliens")
