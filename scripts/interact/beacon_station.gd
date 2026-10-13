class_name BeaconStation
extends EscapeStation
## Escape #5: relight the ruined lighthouse. Fit the lens, fill the lamp
## with oil, light it. A passing ship sees the beam and turns, but the
## flame needs tending until it arrives, and the light draws him in too.

var _lens: Node3D
var _oil: Node3D
var _flame: MeshInstance3D
var _glow: OmniLight3D
var _beam: SpotLight3D
var _beam_mesh: MeshInstance3D
var _pivot: Node3D


func setup() -> BeaconStation:
	route = "beacon"
	texts = {
		"beacon_lens": ["Fit the Lighthouse Lens", "An empty lamp cage - needs the Lighthouse Lens", "The lens clicks into the cage."],
		"beacon_oil": ["Fill the lamp with Lamp Oil", "The lamp is dry - needs Lamp Oil", "The wick soaks up the oil."],
		"beacon_lit": ["Light the lamp with the Lighter", "Needs a flame - a Lighter", "The wick catches. The beam sweeps out over the sea."],
	}
	var stone := Assets.surface("stone_wall", Color(0.85, 0.83, 0.8), 0.9, 0.0, 0.45)
	var iron := Assets.lib("lib_rust_metal")
	LowPoly.mesh(self, LowPoly.cylinder(0.75, 0.85, 1.0, 10), Color.WHITE, Vector3(0, 0.5, 0), Vector3.ZERO, 0.0, stone)
	# Iron lamp cage: a ring of bars and a cap.
	for i in 6:
		var a := TAU * i / 6.0
		LowPoly.mesh(self, LowPoly.box_mesh(Vector3(0.05, 0.9, 0.05)), Color.WHITE, Vector3(cos(a) * 0.45, 1.45, sin(a) * 0.45), Vector3.ZERO, 0.0, iron)
	LowPoly.mesh(self, LowPoly.cylinder(0.08, 0.6, 0.35, 10), Color.WHITE, Vector3(0, 2.05, 0), Vector3.ZERO, 0.0, iron)
	LowPoly.mesh(self, LowPoly.cylinder(0.12, 0.12, 0.25, 10), Color.WHITE, Vector3(0, 1.12, 0), Vector3.ZERO, 0.0, iron)
	_lens = LowPoly.item_model("lens")
	_lens.position = Vector3(0, 1.0, 0)
	_lens.scale = Vector3.ONE * 1.4
	add_child(_lens)
	_oil = LowPoly.item_model("oil")
	_oil.position = Vector3(0.55, 1.0, 0.45)
	add_child(_oil)
	_flame = LowPoly.mesh(self, LowPoly.sphere(0.07, 8, 6), Color(1.0, 0.7, 0.3), Vector3(0, 1.35, 0), Vector3.ZERO, 6.0)
	_flame.scale = Vector3(1, 1.8, 1)
	_glow = OmniLight3D.new()
	_glow.light_color = Color(1.0, 0.75, 0.4)
	_glow.light_energy = 2.0
	_glow.omni_range = 9.0
	_glow.position = Vector3(0, 1.5, 0)
	add_child(_glow)
	# The beam turns on a pivot: a spot light and a faint visible shaft.
	_pivot = Node3D.new()
	_pivot.position = Vector3(0, 1.4, 0)
	_pivot.rotation.x = -0.06
	add_child(_pivot)
	_beam = SpotLight3D.new()
	_beam.light_color = Color(1.0, 0.92, 0.75)
	_beam.light_energy = 6.0
	_beam.spot_range = 80.0
	_beam.spot_angle = 9.0
	_pivot.add_child(_beam)
	_beam_mesh = MeshInstance3D.new()
	var cone := CylinderMesh.new()
	cone.top_radius = 0.25
	cone.bottom_radius = 5.0
	cone.height = 60.0
	cone.radial_segments = 12
	_beam_mesh.mesh = cone
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.albedo_color = Color(1.0, 0.85, 0.6, 0.05)
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.disable_fog = true
	_beam_mesh.material_override = m
	# Narrow end (+Y) at the lamp, wide end 60 m out along the beam (-Z).
	_beam_mesh.rotation.x = PI / 2
	_beam_mesh.position = Vector3(0, 0, -30.0)
	_pivot.add_child(_beam_mesh)
	LowPoly.add_box_collision(self, Vector3(1.8, 2.4, 1.8), Vector3(0, 1.2, 0))
	_refresh()
	return self


func _refresh() -> void:
	var p := GameState.progress
	_lens.visible = p.beacon_lens
	_oil.visible = p.beacon_oil
	var lit: bool = p.beacon_lit
	_flame.visible = lit
	_glow.visible = lit
	_beam.visible = lit
	_beam_mesh.visible = lit


func _process(delta: float) -> void:
	if _beam.visible:
		_pivot.rotation.y += delta * 0.9
		_flame.scale = Vector3(1, 1.6 + sin(Time.get_ticks_msec() * 0.02) * 0.25, 1)


func get_prompt(player: Player) -> String:
	if seq_active:
		return "Keep the flame alive - the ship is coming!"
	var p := step_prompt(player)
	return p if p != "" else "Tend the flame"


func interact(player: Player) -> void:
	if seq_active:
		return
	if not GameState.route_ready(route):
		try_step(player)
		return
	_signal_ship()


func action_point(_st: Dictionary) -> Vector3:
	return global_position + Vector3(0, 1.3, 0)


func _on_step_done(_st: Dictionary) -> void:
	if GameState.route_ready(route):
		_signal_ship()


func _signal_ship() -> void:
	GameState.say("Far out at sea, a ship's horn answers. Keep the flame alive until it gets here.")
	start_sequence("Ship arriving in", GameState.by_difficulty(40.0, 50.0, 62.0), 6.0, 1.2, 14.0, "")


func _on_cancel() -> void:
	GameState.say("The flame gutters out without you. The ship turns away... light it again.")
	GameState.set_progress("beacon_lit", false)
	_refresh()


func _leave_message() -> String:
	return "You left the lamp."


func _on_complete() -> void:
	GameState.escaped.emit("beacon")
