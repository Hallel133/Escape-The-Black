class_name FarIsland
extends Node3D
## The other island, at the far end of the sewer tunnel. Smaller, silent,
## dead. The last people who were here camped on it and he left them to
## die: a torn tent, a cold fire, graves dug by the ones who lived a bit
## longer, a skeleton draped over the branches of a huge dead tree, and on
## its trunk a steel box (the key is somewhere in the sewer) with their
## computer inside. He never comes here. Something else watches from the
## tree line.

const CENTER := Vector3(232.0, 0.0, 0.0)
const RADIUS := 34.0
const EXTENT := 48.0
const STEP := 2.0
const LIMIT := RADIUS + 6.0

var island: Island
var hatch: SewerEntrance
var locker: LockerTree
var terminal: Terminal
var skeleton_tree := Vector3.ZERO
var camp := Vector3.ZERO
## Places items can be put (Island._place_items uses some).
var spots: Array[Vector3] = []
var _noise := FastNoiseLite.new()
var _rng := RandomNumberGenerator.new()
var _watcher: Node3D
var _watch_t := 25.0
var _snap_t := 15.0


func build(owner_island: Island, seed_value: int) -> void:
	island = owner_island
	_rng.seed = seed_value * 13 + 5
	_noise.seed = seed_value + 404
	_noise.frequency = 0.05
	_build_terrain()
	_build_trees()
	_build_camp()
	_build_skeleton_tree()
	hatch = SewerEntrance.new()
	add_child(hatch)
	var hp := ground(-22.0, 6.0)
	hatch.position = hp
	hatch.rotation.y = -PI / 2
	hatch.setup("hatch", "exit", island.underground, -PI / 2)
	_build_watcher()


# --- ground -----------------------------------------------------------------------

## Height of the ground at world (x, z); deep sea away from the island.
func height_at(x: float, z: float) -> float:
	var p := Vector2(x - CENTER.x, z - CENTER.z)
	var r := p.length()
	var coast := RADIUS + _noise.get_noise_2d(p.x * 0.6, p.y * 0.6) * 5.0
	if r < coast:
		var k := r / coast
		return 0.35 + (1.0 - k * k) * 5.0 + _noise.get_noise_2d(p.x * 2.0, p.y * 2.0) * 0.6 * (1.0 - k)
	return maxf(-12.0, 0.35 - (r - coast) * 0.45)


func ground(lx: float, lz: float) -> Vector3:
	var x := CENTER.x + lx
	var z := CENTER.z + lz
	return Vector3(x, height_at(x, z), z)


## True inside the island's play area.
func contains(p: Vector3) -> bool:
	return Vector2(p.x - CENTER.x, p.z - CENTER.z).length() < LIMIT + 6.0 and p.y > -15.0


func in_bounds(p: Vector3) -> bool:
	return Vector2(p.x - CENTER.x, p.z - CENTER.z).length() <= LIMIT


func _build_terrain() -> void:
	var n := int(EXTENT * 2 / STEP)
	var verts := PackedVector3Array()
	var normals := PackedVector3Array()
	var tangents := PackedFloat32Array()
	var colors := PackedColorArray()
	for j in n + 1:
		for i in n + 1:
			var x := CENTER.x - EXTENT + i * STEP
			var z := CENTER.z - EXTENT + j * STEP
			var h := height_at(x, z)
			var nrm := Vector3(height_at(x - STEP, z) - height_at(x + STEP, z), 2.0 * STEP, height_at(x, z - STEP) - height_at(x, z + STEP)).normalized()
			verts.append(Vector3(x, h, z))
			normals.append(nrm)
			var t := (Vector3.RIGHT - nrm * nrm.x).normalized()
			tangents.append_array([t.x, t.y, t.z, 1.0])
			var sand := clampf((1.1 - h) / 0.6, 0.0, 1.0)
			var rock := clampf((0.9 - nrm.y) / 0.12, 0.0, 1.0) * (1.0 - sand)
			var forest := clampf(0.7 + _noise.get_noise_2d(x * 3.0, z * 3.0), 0.0, 1.0) * (1.0 - sand) * (1.0 - rock)
			colors.append(Color(sand, maxf(0.0, 1.0 - sand - rock - forest), rock, forest))
	var indices := PackedInt32Array()
	var faces := PackedVector3Array()
	for j in n:
		for i in n:
			var a := j * (n + 1) + i
			var b := a + 1
			var c := a + n + 2
			var d := a + n + 1
			indices.append_array([a, b, c, a, c, d])
			for idx in [a, b, c, a, c, d]:
				faces.append(verts[idx])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_TANGENT] = tangents
	arrays[Mesh.ARRAY_COLOR] = colors
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = Assets.terrain()
	add_child(mi)
	var body := StaticBody3D.new()
	body.collision_layer = 1
	body.collision_mask = 0
	add_child(body)
	var shape := ConcavePolygonShape3D.new()
	shape.set_faces(faces)
	var cs := CollisionShape3D.new()
	cs.shape = shape
	body.add_child(cs)


func _model(name: String, pos: Vector3, yaw := 0.0, scale := 1.0) -> Node3D:
	var m := Assets.instance(name)
	if m == null:
		return null
	add_child(m)
	m.position = pos
	m.rotation.y = yaw
	m.scale = Vector3.ONE * scale
	return m


func _trunk(pos: Vector3, r: float, h: float) -> void:
	var body := StaticBody3D.new()
	body.collision_layer = 1
	body.collision_mask = 0
	body.position = pos + Vector3(0, h * 0.5, 0)
	var cs := CollisionShape3D.new()
	var shape := CylinderShape3D.new()
	shape.radius = r
	shape.height = h
	cs.shape = shape
	body.add_child(cs)
	add_child(body)


## Mostly dead trees, a few palms on the beach, ferns and bushes.
func _build_trees() -> void:
	var dead := ["tree_dead_0", "tree_dead_1"]
	var living := ["tree_jungle_0", "tree_jungle_3", "tree_fern_0", "tree_kapok_1"]
	for i in 70:
		var a := _rng.randf() * TAU
		var r := sqrt(_rng.randf()) * (RADIUS - 3.0)
		var lx := cos(a) * r
		var lz := sin(a) * r
		if Vector2(lx + 22.0, lz - 6.0).length() < 5.0 or Vector2(lx + 6.0, lz + 10.0).length() < 8.0 or Vector2(lx - 8.0, lz - 6.0).length() < 7.0:
			continue
		var p := ground(lx, lz)
		if p.y < 0.8:
			continue
		var beach := p.y < 1.5
		var name: String = ["tree_palm_0", "tree_palm_1"][i % 2] if beach else (dead[i % 2] if _rng.randf() < 0.55 else living[i % living.size()])
		if _model(name, p, _rng.randf() * TAU, _rng.randf_range(0.8, 1.25)):
			_trunk(p, 0.35, 4.0)
	for i in 90:
		var a := _rng.randf() * TAU
		var r := sqrt(_rng.randf()) * (RADIUS - 2.0)
		var lx := cos(a) * r
		var lz := sin(a) * r
		if Vector2(lx + 22.0, lz - 6.0).length() < 4.0 or Vector2(lx + 6.0, lz + 10.0).length() < 7.0 or Vector2(lx - 8.0, lz - 6.0).length() < 6.0:
			continue
		var p := ground(lx, lz)
		if p.y < 0.6:
			continue
		_model(["fern_0", "bush_0", "grass_0"][i % 3], p, _rng.randf() * TAU, _rng.randf_range(0.7, 1.3))
	for i in 8:
		var a := _rng.randf() * TAU
		var p := ground(cos(a) * (RADIUS - 6.0), sin(a) * (RADIUS - 6.0))
		_model(["rock_0", "rock_1", "rock_2"][i % 3], p, _rng.randf() * TAU, _rng.randf_range(0.8, 1.6))


# --- the dead camp -----------------------------------------------------------

func _build_camp() -> void:
	camp = ground(-6.0, -10.0)
	_tent(camp + Vector3(-3.0, 0, -2.0), 0.4)
	# The cold fire, log seats, a rusted pot.
	var fire := Campfire.new()
	add_child(fire)
	fire.position = camp
	fire.setup(0.8, false, true)
	for k in 3:
		var a := k * TAU / 3.0 + 0.4
		_model("log", camp + Vector3(cos(a) * 1.6, 0, sin(a) * 1.6), a, 0.7)
	LowPoly.mesh(self, LowPoly.cylinder(0.18, 0.14, 0.22, 10), Color(0.25, 0.2, 0.16), camp + Vector3(0.9, 0.11, 0.5))
	# Their last message, daubed on a board nailed to a post (the post is
	# behind the board), facing the camp.
	var sign_at := camp + Vector3(2.6, 0, -1.6)
	sign_at.y = height_at(sign_at.x, sign_at.z)
	var sign := Node3D.new()
	sign.position = sign_at
	sign.rotation = Vector3(0, -0.6, 0.04)
	add_child(sign)
	LowPoly.mesh(sign, LowPoly.cylinder(0.055, 0.065, 1.9, 8), Color.WHITE, Vector3(0, 0.9, -0.09), Vector3.ZERO, 0.0, Assets.lib("lib_dead_bark"))
	for row in 2:
		LowPoly.mesh(sign, LowPoly.box_mesh(Vector3(1.7, 0.42, 0.05)), Color.WHITE, Vector3(0, 0.95 + row * 0.44, 0), Vector3(0, 0, (row - 0.5) * 0.03), 0.0,
			Assets.surface("planks", Color(0.85, 0.82, 0.78), 0.9, 0.0, 1.0, false))
	var words := Label3D.new()
	words.text = "HE SEES\nIN THE DARK"
	words.font_size = 64
	words.pixel_size = 0.0029
	words.line_spacing = -6.0
	words.modulate = Color(0.45, 0.03, 0.02)
	words.outline_size = 0
	words.shaded = true
	words.double_sided = false
	words.position = Vector3(0, 1.17, 0.03)
	sign.add_child(words)
	LowPoly.add_box_collision(_static(sign_at), Vector3(0.3, 1.9, 0.3), Vector3(0, 0.95, 0))
	# Graves: mounds with crooked crosses.
	for k in 4:
		var gp := camp + Vector3(-1.5 + k * 1.4, 0, 4.0 + (k % 2) * 0.4)
		gp.y = height_at(gp.x, gp.z)
		var mound := LowPoly.mesh(self, LowPoly.sphere(0.6, 8, 4), Color.WHITE, gp, Vector3.ZERO, 0.0, Assets.surface("forest_floor", Color(0.6, 0.5, 0.4)))
		mound.scale = Vector3(0.8, 0.3, 1.5)
		var cross := Node3D.new()
		cross.position = gp + Vector3(0, 0, -0.9)
		cross.rotation = Vector3(0.1 * (k - 1.5), 0, 0.15 * (k % 3 - 1))
		add_child(cross)
		LowPoly.mesh(cross, LowPoly.box_mesh(Vector3(0.07, 0.9, 0.06)), Color.WHITE, Vector3(0, 0.45, 0), Vector3.ZERO, 0.0, Assets.lib("lib_planks"))
		LowPoly.mesh(cross, LowPoly.box_mesh(Vector3(0.5, 0.07, 0.06)), Color.WHITE, Vector3(0, 0.65, 0), Vector3.ZERO, 0.0, Assets.lib("lib_planks"))
	# Their things, left where they dropped them.
	for d: Array in [["rubber_boots", Vector3(1.8, 0, 2.2), 0.3, 1.0], ["vintage_suitcase", Vector3(-4.6, 0, 0.2), 1.3, 1.0],
			["medical_box", Vector3(-1.6, 0, -0.6), 0.5, 1.0], ["fishermans_hat", Vector3(0.9, 0, 1.4), 2.0, 1.0],
			["binoculars", Vector3(-0.4, 0, 1.9), 0.9, 1.0], ["can_rusted", Vector3(1.1, 0, -0.4), 0.0, 1.0],
			["wooden_lantern_01", Vector3(-2.2, 0, 0.9), 0.0, 1.0], ["old_gas_mask", Vector3(-5.2, 0, -1.2), 1.0, 0.45]]:
		var p: Vector3 = camp + d[1]
		p.y = height_at(p.x, p.z)
		LowPoly.prop(self, d[0], p, d[2], d[3])
	var nt := Note.new()
	add_child(nt)
	nt.position = camp + Vector3(0.6, 0.05, -0.9)
	nt.setup("A DIARY PAGE", "We thought we were safe here. He can't follow us through the tunnel, it is too narrow for him at the end.\nBut nothing grows here. Nothing comes. Tomas buried Ana today. Tomorrow I will try the radio in the tree box again.")
	spots.append(camp + Vector3(-1.2, 0.05, 1.4))
	spots.append(ground(10.0, -16.0) + Vector3(0, 0.05, 0))
	spots.append(ground(-14.0, 14.0) + Vector3(0, 0.05, 0))


## A ridge tent of stiff old canvas on two poles, one corner come loose and
## sagging, guy ropes pegged into the sand.
func _tent(at: Vector3, yaw: float) -> void:
	at.y = height_at(at.x, at.z)
	var tent := Node3D.new()
	tent.position = at
	tent.rotation.y = yaw
	add_child(tent)
	var canvas := Assets.surface("canvas", Color(0.55, 0.52, 0.4), 0.95, 0.0, 1.0, false)
	if canvas is BaseMaterial3D:
		canvas = canvas.duplicate() as BaseMaterial3D
		(canvas as BaseMaterial3D).cull_mode = BaseMaterial3D.CULL_DISABLED
	var pole := Assets.lib("lib_dead_bark")
	var rope := Assets.lib("lib_rope")
	var w := 1.1
	var h := 1.25
	var length := 2.4
	# Two sloping canvas sheets meeting at the ridge (one sags at the back).
	for side: float in [-1.0, 1.0]:
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		var sag := 0.0 if side < 0 else 0.35
		var a := Vector3(0, h, -length / 2)
		var b := Vector3(0, h - sag * 0.6, length / 2)
		var c := Vector3(side * w, 0.02, length / 2 + 0.1)
		var d := Vector3(side * w * (1.0 - sag * 0.4), 0.02 + sag * 0.15, -length / 2 - 0.1)
		var steps := 6
		for i in steps:
			for j in steps:
				var quad: Array[Vector3] = []
				for k: Vector2 in [Vector2(i, j), Vector2(i + 1, j), Vector2(i + 1, j + 1), Vector2(i, j + 1)]:
					var u := k.x / steps
					var v := k.y / steps
					var top := a.lerp(b, u)
					var bottom := d.lerp(c, u)
					var p := top.lerp(bottom, v)
					# The canvas slumps between the poles.
					p.y -= sin(v * PI) * 0.08 + sin(u * PI) * sin(v * PI) * 0.06
					quad.append(p)
				for idx in [0, 1, 2, 0, 2, 3]:
					var q: Vector3 = quad[idx]
					st.set_uv(Vector2(q.z, q.distance_to(Vector3(0, h, q.z))))
					st.add_vertex(q)
		st.generate_normals()
		st.generate_tangents()
		var mi := MeshInstance3D.new()
		mi.mesh = st.commit()
		mi.material_override = canvas
		tent.add_child(mi)
	for z: float in [-length / 2, length / 2]:
		LowPoly.mesh(tent, LowPoly.cylinder(0.025, 0.03, h + 0.05, 6), Color.WHITE, Vector3(0, (h + 0.05) / 2, z), Vector3.ZERO, 0.0, pole)
		for side: float in [-1.0, 1.0]:
			var from := Vector3(0, h - 0.05, z)
			var to := Vector3(side * 0.7, 0.0, z + signf(z) * 1.1)
			var mid := (from + to) / 2
			var r := LowPoly.mesh(tent, LowPoly.cylinder(0.006, 0.006, from.distance_to(to), 4), Color.WHITE, mid, Vector3.ZERO, 0.0, rope)
			r.look_at_from_position(mid, to, Vector3.UP)
			r.rotate_object_local(Vector3.RIGHT, PI / 2)
			LowPoly.mesh(tent, LowPoly.cylinder(0.012, 0.004, 0.18, 4), Color(0.3, 0.25, 0.18), to + Vector3(0, 0.05, 0), Vector3(0.3, 0, 0))
	LowPoly.add_box_collision(_static(at), Vector3(2.2, 1.2, 2.6), Vector3(0, 0.6, 0))


func _static(pos: Vector3) -> StaticBody3D:
	var b := StaticBody3D.new()
	b.collision_layer = 1
	b.collision_mask = 0
	b.position = pos
	add_child(b)
	return b


## The biggest tree on the island, long dead. A skeleton is draped over its
## lowest branch; a steel box is nailed to the trunk.
func _build_skeleton_tree() -> void:
	skeleton_tree = ground(8.0, 6.0)
	var tree := _model("tree_dead_1", skeleton_tree, 0.8, 1.7)
	if tree == null:
		LowPoly.mesh(self, LowPoly.cylinder(0.35, 0.6, 7.0, 8), Color.WHITE, skeleton_tree + Vector3(0, 3.5, 0), Vector3.ZERO, 0.0, Assets.lib("lib_dead_bark"))
	_trunk(skeleton_tree, 0.55, 6.0)
	# A branch, and the bones hanging over it.
	var branch_at := skeleton_tree + Vector3(0.0, 2.6, 0.0)
	var branch := LowPoly.mesh(self, LowPoly.cylinder(0.12, 0.2, 3.0, 7), Color.WHITE, branch_at + Vector3(1.4, 0.2, 0.3), Vector3(0, 0.2, PI / 2 - 0.15), 0.0, Assets.lib("lib_dead_bark"))
	branch.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	_skeleton(branch_at + Vector3(1.6, 0.42, 0.35))
	# Pale cold light falls through the dead branches here.
	var shaft := SpotLight3D.new()
	shaft.light_color = Color(0.6, 0.68, 0.85)
	shaft.light_energy = 2.0
	shaft.spot_range = 14.0
	shaft.spot_angle = 22.0
	shaft.position = skeleton_tree + Vector3(1.5, 11.0, 0.5)
	shaft.rotation = Vector3(-PI / 2, 0, 0)
	shaft.light_volumetric_fog_energy = 2.0
	shaft.add_to_group("world_light")
	add_child(shaft)
	# The box on the trunk, facing the camp.
	locker = LockerTree.new()
	add_child(locker)
	var face := (camp - skeleton_tree)
	face.y = 0
	face = face.normalized()
	locker.position = skeleton_tree + face * 0.62 + Vector3(0, 1.15, 0)
	locker.rotation.y = atan2(face.x, face.z)
	locker.setup()
	terminal = locker.terminal


## A skeleton folded over a branch: legs one side, arms and skull the other.
func _skeleton(at: Vector3) -> void:
	var root := Node3D.new()
	root.position = at
	add_child(root)
	var bone := Assets.lib("lib_bone")
	var rags := LowPoly.mat(Color(0.22, 0.2, 0.16))
	# Ribcage and spine over the branch.
	LowPoly.mesh(root, LowPoly.cylinder(0.035, 0.035, 0.6, 6), Color.WHITE, Vector3(0, 0, 0), Vector3(0, 0, PI / 2), 0.0, bone)
	for i in 5:
		var rib := TorusMesh.new()
		rib.inner_radius = 0.1 - i * 0.008
		rib.outer_radius = 0.125 - i * 0.008
		rib.rings = 10
		rib.ring_segments = 4
		LowPoly.mesh(root, rib, Color.WHITE, Vector3(-0.15 + i * 0.07, -0.06, 0), Vector3(0, 0, PI / 2), 0.0, bone)
	LowPoly.mesh(root, LowPoly.box_mesh(Vector3(0.36, 0.25, 0.2)), Color.WHITE, Vector3(-0.02, -0.05, 0.0), Vector3.ZERO, 0.0, rags)
	# Skull and arms dangling on one side.
	var skull := LowPoly.mesh(root, LowPoly.sphere(0.11, 8, 6), Color.WHITE, Vector3(0.38, -0.2, 0.0), Vector3(0.3, 0, -0.4), 0.0, bone)
	skull.scale = Vector3(0.9, 1.05, 1.15)
	for sx: float in [-0.12, 0.12]:
		LowPoly.mesh(skull, LowPoly.sphere(0.03, 6, 4), Color(0.0, 0.0, 0.0), Vector3(0.05, 0.02, sx * 0.4 + 0.0), Vector3.ZERO)
	for sz: float in [-0.14, 0.14]:
		LowPoly.mesh(root, LowPoly.cylinder(0.02, 0.018, 0.55, 5), Color.WHITE, Vector3(0.3, -0.4, sz), Vector3(0, 0, 0.15), 0.0, bone)
		LowPoly.mesh(root, LowPoly.cylinder(0.018, 0.015, 0.5, 5), Color.WHITE, Vector3(0.32, -0.88, sz), Vector3(0, 0, -0.05), 0.0, bone)
	# Pelvis and legs on the other.
	LowPoly.mesh(root, LowPoly.box_mesh(Vector3(0.12, 0.14, 0.3)), Color.WHITE, Vector3(-0.32, -0.12, 0), Vector3.ZERO, 0.0, bone)
	for sz: float in [-0.09, 0.09]:
		LowPoly.mesh(root, LowPoly.cylinder(0.028, 0.024, 0.7, 5), Color.WHITE, Vector3(-0.36, -0.55, sz), Vector3(0, 0, -0.1), 0.0, bone)
		LowPoly.mesh(root, LowPoly.cylinder(0.024, 0.02, 0.65, 5), Color.WHITE, Vector3(-0.38, -1.2, sz), Vector3(0, 0, 0.06), 0.0, bone)
		LowPoly.mesh(root, LowPoly.box_mesh(Vector3(0.1, 0.06, 0.18)), Color(0.18, 0.12, 0.08), Vector3(-0.38, -1.55, sz + 0.03))


# --- scares ---------------------------------------------------------------------

## A tall dark figure that stands at the tree line, watching. Look at it
## (or walk towards it) and it's gone.
func _build_watcher() -> void:
	_watcher = Assets.instance("caveman")
	if _watcher == null:
		_watcher = Node3D.new()
	add_child(_watcher)
	for mi in _watcher.find_children("*", "MeshInstance3D", true, false):
		var m := StandardMaterial3D.new()
		m.albedo_color = Color(0.01, 0.01, 0.012)
		m.roughness = 1.0
		(mi as MeshInstance3D).material_override = m
	var eyes := OmniLight3D.new()
	eyes.light_color = Color(1.0, 0.1, 0.05)
	eyes.light_energy = 0.8
	eyes.omni_range = 1.5
	eyes.position = Vector3(0, 1.75, 0.4)
	_watcher.add_child(eyes)
	var ap := _watcher.find_child("AnimationPlayer", true, false) as AnimationPlayer
	if ap and ap.has_animation("idle"):
		ap.play("idle")
	_watcher.visible = false


func _process(delta: float) -> void:
	var player := get_tree().get_first_node_in_group("player") as Player
	if player == null or not contains(player.global_position) or player.global_position.y < -15.0:
		if _watcher:
			_watcher.visible = false
		return
	# A twig snapping somewhere behind you, now and then.
	_snap_t -= delta
	if _snap_t <= 0.0:
		_snap_t = _rng.randf_range(18.0, 45.0)
		var behind := player.global_position + player.global_basis.z * _rng.randf_range(6.0, 12.0)
		Sfx.play_3d("twig", behind, -2.0, _rng.randf_range(0.8, 1.1))
	if _watcher == null:
		return
	if _watcher.visible:
		var to := _watcher.global_position - player.camera.global_position
		var looking := (-player.camera.global_basis.z).dot(to.normalized()) > 0.96
		if (looking and to.length() < 40.0) or to.length() < 14.0:
			_watcher.visible = false
			Sfx.play("stinger", -10.0, 0.6)
			Sfx.play_3d("whisper", _watcher.global_position, -4.0)
			_watch_t = _rng.randf_range(35.0, 80.0)
		return
	_watch_t -= delta
	if _watch_t > 0.0:
		return
	# Appear somewhere behind you at the tree line, facing you.
	var back := player.global_basis.z
	back.y = 0.0
	back = back.normalized().rotated(Vector3.UP, _rng.randf_range(-0.8, 0.8))
	var p := player.global_position + back * _rng.randf_range(20.0, 28.0)
	var g := Vector3(p.x, height_at(p.x, p.z), p.z)
	if not in_bounds(g) or g.y < 0.8:
		_watch_t = 3.0
		return
	_watcher.global_position = g
	var face := player.global_position - g
	_watcher.rotation.y = atan2(face.x, face.z)
	_watcher.visible = true
