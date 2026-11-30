class_name SewerEntrance
extends Interactable
## A way down into the sewer, shut until you lever it open with the
## crowbar (loud!):
##   "grate"  - a rusted round grate hidden under leaves in the jungle
##   "toilet" - the bunker latrine, loose on its base: shove it aside and
##              there's a hole with rungs going down
##   "hatch"  - the iron hatch on the other island (the far end; it opens
##              from below, so it is already open)
## Once open: Use to climb down.

var kind := "grate"
var shaft := ""
var opened := false
var underground: Underground
var _cover: Node3D
var _hole: Node3D
## Facing for the climb (towards the rungs).
var yaw := 0.0


func setup(k: String, shaft_name: String, ug: Underground, face_yaw: float) -> SewerEntrance:
	kind = k
	shaft = shaft_name
	underground = ug
	yaw = face_yaw
	var metal := Assets.surface("rust_metal", Color(0.75, 0.7, 0.65), 0.6, 0.5)
	# The hole (black, with a brick rim), hidden under the cover.
	_hole = Node3D.new()
	add_child(_hole)
	var dark := LowPoly.mat(Color(0, 0, 0))
	LowPoly.mesh(_hole, LowPoly.cylinder(0.55, 0.55, 0.02, 16), Color.WHITE, Vector3(0, 0.015, 0), Vector3.ZERO, 0.0, dark)
	var rim := TorusMesh.new()
	rim.inner_radius = 0.55
	rim.outer_radius = 0.72
	rim.rings = 16
	rim.ring_segments = 6
	LowPoly.mesh(_hole, rim, Color.WHITE, Vector3(0, 0.03, 0), Vector3.ZERO, 0.0, Assets.surface("brick_wet", Color(0.7, 0.7, 0.7), 0.6))
	for i in 3:
		LowPoly.mesh(_hole, LowPoly.box_mesh(Vector3(0.5, 0.03, 0.03)), Color.WHITE, Vector3(0, -0.1 - i * 0.3, -0.45), Vector3.ZERO, 0.0, metal)
	match kind:
		"grate":
			_cover = Node3D.new()
			add_child(_cover)
			# A real cast-iron manhole cover (scanned), rusted into its ring.
			if LowPoly.prop(_cover, "water_manhole_cover", Vector3(0, 0.01, 0), 0.0, 1.75) == null:
				LowPoly.mesh(_cover, LowPoly.cylinder(0.62, 0.62, 0.05, 16), Color.WHITE, Vector3(0, 0.04, 0), Vector3.ZERO, 0.0, _grate_mat())
			var ring := TorusMesh.new()
			ring.inner_radius = 0.56
			ring.outer_radius = 0.64
			ring.rings = 16
			ring.ring_segments = 5
			LowPoly.mesh(_cover, ring, Color.WHITE, Vector3(0, 0.05, 0), Vector3.ZERO, 0.0, metal)
			# Half buried in leaves.
			for i in 7:
				var leaf := LowPoly.mesh(_cover, LowPoly.box_mesh(Vector3(0.28, 0.01, 0.14)), Color(0.2, 0.17, 0.08), Vector3(randf_range(-0.5, 0.5), 0.075, randf_range(-0.5, 0.5)), Vector3(0, randf() * TAU, 0))
				leaf.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		"toilet":
			_cover = Node3D.new()
			add_child(_cover)
			var model := Assets.instance("toilet")
			if model:
				_cover.add_child(model)
			else:
				var porcelain := LowPoly.mat(Color(0.66, 0.64, 0.58))
				LowPoly.mesh(_cover, LowPoly.cylinder(0.22, 0.16, 0.42, 12), Color.WHITE, Vector3(0, 0.21, 0.05), Vector3.ZERO, 0.0, porcelain)
				LowPoly.mesh(_cover, LowPoly.box_mesh(Vector3(0.46, 0.4, 0.2)), Color.WHITE, Vector3(0, 0.62, -0.22), Vector3.ZERO, 0.0, porcelain)
			# A filthy tiled patch on the floor and the wall behind.
			var tiles := Assets.surface("tile_dirty", Color.WHITE, 0.4, 0.0, 1.2)
			LowPoly.mesh(self, LowPoly.box_mesh(Vector3(1.6, 0.02, 1.6)), Color.WHITE, Vector3(0.4, 0.005, 0.0), Vector3.ZERO, 0.0, tiles)
			LowPoly.mesh(self, LowPoly.box_mesh(Vector3(1.6, 1.4, 0.04)), Color.WHITE, Vector3(0.4, 0.7, -0.45), Vector3.ZERO, 0.0, tiles)
		"hatch":
			opened = true
			_cover = Node3D.new()
			add_child(_cover)
			var lid := LowPoly.mesh(_cover, LowPoly.cylinder(0.62, 0.62, 0.06, 16), Color.WHITE, Vector3(0.9, 0.05, 0), Vector3(0, 0, 0.15), 0.0, metal)
			lid.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	_hole.visible = opened
	LowPoly.add_box_collision(self, Vector3(1.4, 0.6, 1.4), Vector3(0, 0.3, 0))
	return self


func _grate_mat() -> Material:
	var g := StandardMaterial3D.new()
	g.albedo_texture = Assets.tex("grate")
	g.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
	g.alpha_scissor_threshold = 0.5
	g.albedo_color = Color(0.62, 0.58, 0.54)
	g.metallic = 0.9
	g.roughness = 0.45
	g.uv1_scale = Vector3(2.0, 2.0, 2.0)
	return g


func get_prompt(player: Player) -> String:
	if player.climbing:
		return ""
	if opened:
		return "Climb back down into the sewer" if kind == "hatch" else "Climb down into the sewer"
	if player.held == "crowbar":
		return "Lever the toilet aside with the Crowbar (LOUD)" if kind == "toilet" else "Pry the grate open with the Crowbar (LOUD)"
	return "The toilet rocks on its base... something underneath? (needs a Crowbar)" if kind == "toilet" else "A rusted grate. Air moves below it. (needs a Crowbar)"


func interact(player: Player) -> void:
	if player.climbing or player.acting:
		return
	if opened:
		underground.go_down(player, shaft, down_path(player), yaw)
		return
	if player.held != "crowbar":
		return
	if not await player.actions.run("pull", global_position + Vector3(0, 0.3, 0)):
		return
	open_up()


## Shoves the cover off (loud: he hears it).
func open_up() -> void:
	if opened:
		return
	opened = true
	_hole.visible = true
	if kind == "toilet":
		# Levered off its base: it slides away over the tiles (and may tip).
		var box := BoxShape3D.new()
		box.size = Vector3(0.48, 0.8, 0.66)
		_make_physical(Vector3(2.7, 0.2, 0.5), Vector3(0, 2.0, 0), 32.0, box, Vector3(0, 0.4, -0.05), 0.45)
		Sfx.play_3d("scrape", global_position, 4.0, 0.8)
		GameState.say("The toilet grinds aside. Beneath it: a hole, and rungs going down into the dark.")
	elif kind == "grate":
		# Wrenched up out of its ring: the heavy iron lid flips over and
		# clangs down beside the hole.
		# A 16-sided convex disc (steadier on the terrain than a cylinder).
		var disc := ConvexPolygonShape3D.new()
		var pts := PackedVector3Array()
		for k in 16:
			var a := TAU * k / 16.0
			pts.append(Vector3(cos(a) * 0.6, -0.035, sin(a) * 0.6))
			pts.append(Vector3(cos(a) * 0.6, 0.035, sin(a) * 0.6))
		disc.points = pts
		_make_physical(Vector3(3.2, 2.2, 0.3), Vector3(0, 0, -3.0), 45.0, disc, Vector3(0, 0.04, 0), 0.8)
		Sfx.play_3d("scrape", global_position, 4.0, 1.1)
		get_tree().create_timer(0.55).timeout.connect(func(): Sfx.play_3d("hammer_hit", global_position + Vector3(1.0, 0, 0), 6.0, 0.55, 40.0))
		GameState.say("The grate screeches aside. Cold, rotten air breathes up out of the shaft.")
	Sfx.play_3d("drop", global_position, 2.0, 0.6)
	NoiseBus.emit_noise(global_position, 1.6, "player")
	GameState.mark_activity(global_position)


## The cover becomes a real body: `push` (local, m/s) and `spin` (rad/s)
## send it off, then it falls, rolls, slides and settles by itself. You and
## he bump into it where it ends up.
func _make_physical(push: Vector3, spin: Vector3, mass: float, shape: Shape3D, shape_pos: Vector3, friction: float) -> void:
	var body := RigidBody3D.new()
	body.name = "Cover"
	body.mass = mass
	body.collision_layer = GameState.L_WORLD
	body.collision_mask = GameState.L_WORLD | GameState.L_ROOF
	body.continuous_cd = true
	var pm := PhysicsMaterial.new()
	pm.friction = friction
	pm.bounce = 0.08
	pm.rough = true
	body.physics_material_override = pm
	body.angular_damp = 1.0
	var cs := CollisionShape3D.new()
	cs.shape = shape
	cs.position = shape_pos
	body.add_child(cs)
	var xf := _cover.transform
	add_child(body)
	body.transform = xf.translated_local(Vector3(0, 0.05, 0))
	remove_child(_cover)
	body.add_child(_cover)
	_cover.transform = Transform3D.IDENTITY
	_cover = body
	body.linear_velocity = global_basis * push
	body.angular_velocity = global_basis * spin


## Where the cover is (it is a physics body once it has been opened).
func cover() -> Node3D:
	return _cover


## From where you stand, step to the edge and climb down into the hole.
func down_path(player: Player) -> Array[Vector3]:
	var edge := global_position + Vector3(sin(yaw), 0, cos(yaw)) * 0.2 + Vector3(0, 0.1, 0)
	return [edge, edge + Vector3(0, -1.5, 0)] as Array[Vector3]


## Where you come out when climbing up from below.
func out_path() -> Array[Vector3]:
	var under := global_position + Vector3(0, -1.6, 0)
	var edge := global_position + Vector3(0, 0.1, 0)
	var step := global_position + Vector3(sin(yaw), 0, cos(yaw)) * 0.9 + Vector3(0, 0.1, 0)
	return [under, edge, step] as Array[Vector3]


func out_yaw() -> float:
	return yaw


# --- co-op ----------------------------------------------------------------------

func net_state() -> Dictionary:
	return {"o": opened}


func apply_net_state(d: Dictionary) -> void:
	if d.get("o", false) and not opened:
		open_up()
