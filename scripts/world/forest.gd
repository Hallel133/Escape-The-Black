class_name Forest
extends Node3D
## Scatters the jungle: trees, palms, dead trees, ferns, grass, bushes and
## rocks. Drawn with MultiMesh in square chunks so distant chunks are culled
## (cheap enough for phones and the web). Trees get trunk colliders, which the
## navmesh bakes around.

const CHUNK := 24.0

var island: Island
var _batches := {}  # "model|cx|cz" -> Array[Transform3D]
var _ranges := {}  # model -> visibility range
var _shadows := {}  # model -> casts shadow
var trees_planted := 0


func plant(isl: Island, rng: RandomNumberGenerator, colliders: Node3D) -> void:
	island = isl
	var density := FastNoiseLite.new()
	density.seed = 5
	density.frequency = 0.03

	# Jungle trees on a jittered grid, where the forest-density noise is high.
	var jungle := ["tree_jungle_0", "tree_jungle_1", "tree_jungle_2"]
	for gx in range(-64, 65, 4):
		for gz in range(-64, 65, 4):
			var p := Vector2(gx + rng.randf_range(-2.0, 2.0), gz + rng.randf_range(-2.0, 2.0))
			var h := island.height_at(p.x, p.y)
			if h < 1.5 or island.near_landmark(p, 3.5):
				continue
			if density.get_noise_2d(p.x, p.y) < -0.3 or rng.randf() < 0.3:
				continue
			var s := rng.randf_range(0.8, 1.25)
			_add(jungle[rng.randi() % jungle.size()], Vector3(p.x, h - 0.15, p.y), rng.randf() * TAU, s, 140.0, true)
			_trunk(colliders, Vector3(p.x, h, p.y), 0.45 * s)
			trees_planted += 1

	# Palms along the beach.
	for i in 900:
		var a := rng.randf() * TAU
		var r := rng.randf_range(35.0, 66.0)
		var p := Vector2(cos(a), sin(a)) * r
		var h := island.height_at(p.x, p.y)
		if h < 0.35 or h > 1.8 or island.near_landmark(p, 3.0) or rng.randf() < 0.7:
			continue
		var model := "tree_palm_%d" % (rng.randi() % 2)
		var yaw := atan2(p.x, p.y) + rng.randf_range(-0.6, 0.6)  # lean towards the sea
		_add(model, Vector3(p.x, h - 0.1, p.y), yaw - PI / 2, rng.randf_range(0.85, 1.15), 140.0, true)
		_trunk(colliders, Vector3(p.x, h, p.y), 0.25)
		trees_planted += 1

	# A few dead trees, mostly near the Caveman's places.
	for i in 30:
		var p := Vector2(rng.randf_range(-55, 55), rng.randf_range(-55, 55))
		var h := island.height_at(p.x, p.y)
		if h < 1.0 or island.near_landmark(p, 3.0):
			continue
		_add("tree_dead_0", Vector3(p.x, h - 0.1, p.y), rng.randf() * TAU, rng.randf_range(0.9, 1.3), 120.0, true)
		_trunk(colliders, Vector3(p.x, h, p.y), 0.35)

	# Undergrowth (thinner on phones: alpha-cut foliage is the costliest thing to draw).
	for i in int(5200 * _quality()):
		var p := Vector2(rng.randf_range(-64, 64), rng.randf_range(-64, 64))
		var h := island.height_at(p.x, p.y)
		if h < 0.6 or island.near_landmark(p, 1.0, false):
			continue
		var d := density.get_noise_2d(p.x, p.y)
		var roll := rng.randf()
		if d > -0.1 and roll < 0.28:
			_add("fern_0", Vector3(p.x, h - 0.02, p.y), rng.randf() * TAU, rng.randf_range(0.7, 1.4), 55.0)
		elif roll < 0.5 and h > 0.9:
			_add("grass_0", Vector3(p.x, h - 0.02, p.y), rng.randf() * TAU, rng.randf_range(0.8, 1.4), 40.0)
		elif roll < 0.53 and h > 1.0:
			_add("bush_0", Vector3(p.x, h - 0.05, p.y), rng.randf() * TAU, rng.randf_range(0.7, 1.1), 70.0)

	# Rocks (with simple box colliders for the big ones).
	for i in 70:
		var p := Vector2(rng.randf_range(-66, 66), rng.randf_range(-66, 66))
		var h := island.height_at(p.x, p.y)
		if h < -0.5 or island.near_landmark(p, 2.5):
			continue
		var s := rng.randf_range(0.35, 1.3)
		var yaw := rng.randf() * TAU
		_add("rock_%d" % (rng.randi() % 3), Vector3(p.x, h - 0.15 * s, p.y), yaw, s, 110.0, true)
		if s > 0.6:
			var body := StaticBody3D.new()
			body.collision_layer = 1
			body.position = Vector3(p.x, h, p.y)
			body.rotation.y = yaw
			colliders.add_child(body)
			LowPoly.add_box_collision(body, Vector3(2.2, 1.4, 1.8) * s, Vector3(0, 0.4 * s, 0))

	_build()


func _add(model: String, pos: Vector3, yaw: float, scale: float, vis_range: float, shadow := false) -> void:
	var key := "%s|%d|%d" % [model, floori(pos.x / CHUNK), floori(pos.z / CHUNK)]
	if not _batches.has(key):
		_batches[key] = []
	var basis := Basis(Vector3.UP, yaw).scaled(Vector3.ONE * scale)
	_batches[key].append(Transform3D(basis, pos))
	_ranges[model] = vis_range * (0.7 if GameState.touch_mode else 1.0)
	_shadows[model] = shadow


func _quality() -> float:
	return 0.45 if GameState.touch_mode else 1.0


func _trunk(parent: Node3D, pos: Vector3, radius: float) -> void:
	var body := StaticBody3D.new()
	body.collision_layer = 1
	body.position = pos + Vector3(0, 2.0, 0)
	parent.add_child(body)
	var cs := CollisionShape3D.new()
	var shape := CylinderShape3D.new()
	shape.radius = radius
	shape.height = 4.0
	cs.shape = shape
	body.add_child(cs)


func _build() -> void:
	for key: String in _batches:
		var model := key.get_slice("|", 0)
		var mesh := Assets.mesh(model)
		if mesh == null:
			continue
		var list: Array = _batches[key]
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = mesh
		mm.instance_count = list.size()
		for i in list.size():
			mm.set_instance_transform(i, list[i])
		var mmi := MultiMeshInstance3D.new()
		mmi.multimesh = mm
		mmi.visibility_range_end = _ranges[model]
		mmi.visibility_range_end_margin = 8.0
		mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if _shadows[model] else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(mmi)
	_batches.clear()
