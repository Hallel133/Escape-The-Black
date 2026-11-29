class_name Forest
extends Node3D
## Scatters the jungle: trees, palms, dead trees, ferns, grass, bushes and
## rocks. Drawn with MultiMesh in square chunks so distant chunks are culled
## (cheap enough for phones and the web). Trees get trunk colliders, which the
## navmesh bakes around.

const CHUNK := 32.0

var island: Island
var _batches := {}  # "model|cx|cz" -> Array[Transform3D]
var _ranges := {}  # model -> visibility range
var _shadows := {}  # model -> casts shadow
var trees_planted := 0
## How many of each species were planted (for tests and the debug panel).
var species_counts := {}
## Where food grows: banana plants, palms (coconuts) and bushes (berries).
var food_spots := {"banana": [], "coconut": [], "berries": []}

# species: [model variants, trunk collider radius, collider height, visibility range]
const SPECIES := {
	"jungle": [["tree_jungle_0", "tree_jungle_1", "tree_jungle_2", "tree_jungle_3", "tree_jungle_4"], 0.45, 4.0, 150.0],
	"kapok": [["tree_kapok_0", "tree_kapok_1"], 0.65, 5.0, 170.0],
	"banyan": [["tree_banyan_0"], 1.0, 4.0, 160.0],
	"mangrove": [["tree_mangrove_0", "tree_mangrove_1"], 0.7, 2.5, 130.0],
	"palm": [["tree_palm_0", "tree_palm_1"], 0.25, 4.0, 150.0],
	"tree_fern": [["tree_fern_0", "tree_fern_1"], 0.18, 3.0, 90.0],
	"banana": [["banana_0", "banana_1"], 0.15, 2.0, 80.0],
	"bamboo": [["bamboo_0"], 0.9, 5.0, 130.0],
	"dead": [["tree_dead_0", "tree_dead_1"], 0.35, 4.0, 130.0],
}
# biome: [[species, weight], ...]
const BIOMES := {
	"coast": [["palm", 55], ["mangrove", 25], ["banana", 12], ["tree_fern", 8]],
	"jungle": [["jungle", 38], ["kapok", 12], ["banyan", 5], ["tree_fern", 15], ["banana", 12], ["bamboo", 6], ["dead", 4], ["palm", 8]],
	"hill": [["bamboo", 30], ["dead", 18], ["jungle", 30], ["tree_fern", 12], ["kapok", 10]],
}


func plant(isl: Island, rng: RandomNumberGenerator, colliders: Node3D) -> void:
	island = isl
	var density := FastNoiseLite.new()
	density.seed = 5
	density.frequency = 0.03

	var moisture := FastNoiseLite.new()
	moisture.seed = 9
	moisture.frequency = 0.045

	# Trees on a jittered grid. Each spot picks a species from its biome:
	# coast (sand), lowland jungle, or the radio hill / high ground.
	for gx in range(-64, 65, 4):
		for gz in range(-64, 65, 4):
			var p := Vector2(gx + rng.randf_range(-1.8, 1.8), gz + rng.randf_range(-1.8, 1.8))
			var h := island.height_at(p.x, p.y)
			if h < 0.35 or island.near_landmark(p, 3.5):
				continue
			var biome := "coast" if h < 1.4 else ("hill" if h > 5.0 else "jungle")
			var dense := density.get_noise_2d(p.x, p.y)
			if biome == "jungle" and (dense < -0.3 or rng.randf() < 0.28):
				continue
			if biome == "coast" and rng.randf() < 0.55:
				continue
			if biome == "hill" and rng.randf() < 0.45:
				continue
			var kind := _pick(biome, h, moisture.get_noise_2d(p.x, p.y), rng)
			_plant_tree(kind, p, h, rng, colliders)

	# Fallen logs, stumps and glowing mushrooms on the forest floor.
	for i in 45:
		var p := Vector2(rng.randf_range(-58, 58), rng.randf_range(-58, 58))
		var h := island.height_at(p.x, p.y)
		if h < 1.2 or island.near_landmark(p, 3.0):
			continue
		var yaw := rng.randf() * TAU
		_add("fallen_log_0", Vector3(p.x, h - 0.12, p.y), yaw, rng.randf_range(0.8, 1.2), 90.0, true)
		_box(colliders, Vector3(p.x, h, p.y), Vector3(5.0, 0.7, 0.8), yaw)
		_count("fallen_log")
	for i in 45:
		var p := Vector2(rng.randf_range(-58, 58), rng.randf_range(-58, 58))
		var h := island.height_at(p.x, p.y)
		if h < 1.0 or island.near_landmark(p, 2.0):
			continue
		_add("stump_0", Vector3(p.x, h - 0.05, p.y), rng.randf() * TAU, rng.randf_range(0.7, 1.2), 70.0, true)
		_trunk(colliders, Vector3(p.x, h, p.y), 0.45, 1.0)
		_count("stump")
	# (No glowing mushrooms in NIGHTMARE: nothing gives light but your torch.)
	for i in int(110 * _quality()) if not GameState.nightmare() else 0:
		var p := Vector2(rng.randf_range(-58, 58), rng.randf_range(-58, 58))
		var h := island.height_at(p.x, p.y)
		if h < 1.2 or island.near_landmark(p, 1.5, false) or density.get_noise_2d(p.x, p.y) < 0.0:
			continue
		_add("mushrooms_0", Vector3(p.x, h - 0.02, p.y), rng.randf() * TAU, rng.randf_range(0.7, 1.5), 45.0)
		_count("mushrooms")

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
			if not island.near_landmark(p, 2.0, false):
				food_spots.berries.append(Vector3(p.x, h, p.y))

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


func _pick(biome: String, h: float, wet: float, rng: RandomNumberGenerator) -> String:
	var table: Array = BIOMES[biome]
	var total := 0.0
	for entry in table:
		total += _weight(entry, h, wet)
	var roll := rng.randf() * total
	for entry in table:
		roll -= _weight(entry, h, wet)
		if roll <= 0.0:
			return entry[0]
	return table[0][0]


func _weight(entry: Array, h: float, wet: float) -> float:
	var w: float = entry[1]
	match entry[0]:
		"mangrove":
			w *= 2.0 if h < 0.9 else 0.4  # right at the waterline
		"bamboo":
			w *= 2.0 if wet > 0.2 else 0.5  # bamboo groves in damp patches
		"banyan":
			w *= 1.5 if wet > 0.0 else 0.6
	return w


func _plant_tree(kind: String, p: Vector2, h: float, rng: RandomNumberGenerator, colliders: Node3D) -> void:
	var spec: Array = SPECIES[kind]
	var models: Array = spec[0]
	var model: String = models[rng.randi() % models.size()]
	var s := rng.randf_range(0.85, 1.2)
	var yaw := rng.randf() * TAU
	if kind == "palm":
		yaw = atan2(p.x, p.y) + rng.randf_range(-0.6, 0.6) - PI / 2  # lean towards the sea
	_add(model, Vector3(p.x, h - 0.15, p.y), yaw, s, spec[3], true)
	_trunk(colliders, Vector3(p.x, h, p.y), spec[1] * s, spec[2])
	trees_planted += 1
	_count(kind)
	if kind == "banana":
		food_spots.banana.append(Vector3(p.x, h, p.y))
	elif kind == "palm":
		food_spots.coconut.append(Vector3(p.x, h, p.y))


func _count(kind: String) -> void:
	species_counts[kind] = species_counts.get(kind, 0) + 1


func _box(parent: Node3D, pos: Vector3, size: Vector3, yaw: float) -> void:
	var body := StaticBody3D.new()
	body.collision_layer = 1
	body.position = pos
	body.rotation.y = yaw
	parent.add_child(body)
	LowPoly.add_box_collision(body, size, Vector3(0, size.y / 2, 0))


func _quality() -> float:
	return 0.45 if GameState.touch_mode else 1.0


func _trunk(parent: Node3D, pos: Vector3, radius: float, height := 4.0) -> void:
	var body := StaticBody3D.new()
	body.collision_layer = 1
	body.position = pos + Vector3(0, height / 2.0, 0)
	parent.add_child(body)
	var cs := CollisionShape3D.new()
	var shape := CylinderShape3D.new()
	shape.radius = radius
	shape.height = height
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
