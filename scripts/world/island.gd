class_name Island
extends Node3D
## Builds the whole island from code: terrain, landmarks, props, items,
## hiding spots, noise traps, and the navigation mesh the Caveman walks on.
##
## North is -Z. Layout (top view):
##        dock + boat (N)
##   bunker          .
##  stone circle   HUT (0,0)   radio hill + tower (E)
##     lighthouse          shed (SE)

const EXTENT := 100.0
const STEP := 2.0
const N := 100  # cells per side: 2 * EXTENT / STEP

const HUT := Vector2(0, 0)
const RADIO := Vector2(40, 15)
const TOWER := Vector2(46, 20)
const CIRCLE := Vector2(-42, 8)
const LIGHTHOUSE := Vector2(-28, 44)
const SHED := Vector2(30, 40)
const BUNKER := Vector2(-36, -32)

var nav: NavigationRegion3D
var dyn: Node3D

var player_spawn := Vector3.ZERO
var player_spawn_yaw := PI
var caveman_spawn := Vector3.ZERO
var waypoints: Array[Vector3] = []
var dock_start_z := -55.0
## The wrecked boat on the south beach, where day 1 starts.
var wreck: Node3D
var wreck_spawn := Vector3.ZERO
var wreck_spawn_yaw := 0.0
var fate_tree: FateTree
## Named places for the debug panel's teleport list.
var locations := {}
var _clear_zones: Array = []  # [Vector2 center, float radius] kept free of trees

var _noise := FastNoiseLite.new()
var _detail := FastNoiseLite.new()
var _forest_noise := FastNoiseLite.new()
var forest: Forest
var _heights := PackedFloat32Array()
var _flat_zones: Array = []  # [Vector2 center, float radius, float height]
var _rng := RandomNumberGenerator.new()  # layout (fixed)
var _item_rng := RandomNumberGenerator.new()  # item placement (per run)
var _open_spots: Array = []  # {pos, tag, crate}
var _gated_spots: Array = []


func build(run_seed: int) -> void:
	add_to_group("island")
	_rng.seed = 7
	_item_rng.seed = run_seed
	_noise.seed = 11
	_noise.frequency = 0.035
	_noise.fractal_octaves = 3
	_detail.seed = 3
	_detail.frequency = 0.12
	_forest_noise.seed = 5
	_forest_noise.frequency = 0.03

	nav = NavigationRegion3D.new()
	nav.name = "Static"
	add_child(nav)
	dyn = Node3D.new()
	dyn.name = "Dynamic"
	add_child(dyn)

	_setup_flat_zones()
	_compute_heights()
	_build_terrain()
	_build_ocean()
	_build_hut()
	_build_dock()
	_build_radio_hill()
	_build_circle()
	_build_lighthouse()
	_build_shed()
	_build_bunker()
	_build_crates()
	_build_wreck()
	_build_fate_tree()
	_build_props()
	_build_wild_hides()
	_build_traps()
	_build_waypoints()
	_place_items()
	_build_locations()
	_bake_navigation()


# --- terrain ---------------------------------------------------------------

func _raw_height(x: float, z: float) -> float:
	var d := Vector2(x, z).length()
	var n := _noise.get_noise_2d(x, z)
	var edge := 58.0 + _noise.get_noise_2d(x * 0.4 + 300.0, z * 0.4) * 10.0
	var m := (edge - d) / 16.0
	var h := 0.0
	if m > 0.0:
		h = minf(m, 1.0) * (2.2 + n * 1.4 + _detail.get_noise_2d(x, z) * 0.35) + 0.3
	else:
		h = m * 5.0 + 0.3
	h += 9.0 * exp(-(pow(x - RADIO.x - 3.0, 2) + pow(z - RADIO.y - 3.0, 2)) / (2.0 * 13.0 * 13.0))
	h += 3.0 * exp(-(pow(x - BUNKER.x, 2) + pow(z - BUNKER.y, 2)) / (2.0 * 10.0 * 10.0))
	return h


func _setup_flat_zones() -> void:
	var zones := [
		[HUT + Vector2(0, 3), 11.0],
		[(RADIO + TOWER) * 0.5, 8.5],
		[CIRCLE, 10.0],
		[LIGHTHOUSE, 6.0],
		[SHED, 5.0],
		[BUNKER, 6.5],
	]
	for z in zones:
		var c: Vector2 = z[0]
		_flat_zones.append([c, z[1], maxf(_raw_height(c.x, c.y), 1.2)])


func _shaped_height(x: float, z: float) -> float:
	var h := _raw_height(x, z)
	for zone in _flat_zones:
		var c: Vector2 = zone[0]
		var t := smoothstep(zone[1], zone[1] + 7.0, Vector2(x, z).distance_to(c))
		h = lerpf(zone[2], h, t)
	return h


func _compute_heights() -> void:
	_heights.resize((N + 1) * (N + 1))
	for j in N + 1:
		for i in N + 1:
			_heights[j * (N + 1) + i] = _shaped_height(-EXTENT + i * STEP, -EXTENT + j * STEP)


func _h(i: int, j: int) -> float:
	return _heights[clampi(j, 0, N) * (N + 1) + clampi(i, 0, N)]


## Exact height of the terrain mesh at (x, z).
func height_at(x: float, z: float) -> float:
	var fx := (x + EXTENT) / STEP
	var fz := (z + EXTENT) / STEP
	var i := clampi(int(floor(fx)), 0, N - 1)
	var j := clampi(int(floor(fz)), 0, N - 1)
	var u := clampf(fx - i, 0.0, 1.0)
	var v := clampf(fz - j, 0.0, 1.0)
	var h00 := _h(i, j)
	var h10 := _h(i + 1, j)
	var h01 := _h(i, j + 1)
	var h11 := _h(i + 1, j + 1)
	if u >= v:
		return h00 + u * (h10 - h00) + v * (h11 - h10)
	return h00 + v * (h01 - h00) + u * (h11 - h01)


func ground(x: float, z: float) -> Vector3:
	return Vector3(x, height_at(x, z), z)


func ground_v(p: Vector2) -> Vector3:
	return ground(p.x, p.y)


func _build_terrain() -> void:
	var count := (N + 1) * (N + 1)
	var verts := PackedVector3Array()
	var normals := PackedVector3Array()
	var tangents := PackedFloat32Array()
	var colors := PackedColorArray()
	verts.resize(count)
	normals.resize(count)
	colors.resize(count)
	for j in N + 1:
		for i in N + 1:
			var k := j * (N + 1) + i
			var x := -EXTENT + i * STEP
			var z := -EXTENT + j * STEP
			var h := _h(i, j)
			var n := Vector3(_h(i - 1, j) - _h(i + 1, j), 2.0 * STEP, _h(i, j - 1) - _h(i, j + 1)).normalized()
			verts[k] = Vector3(x, h, z)
			normals[k] = n
			var t := (Vector3.RIGHT - n * n.x).normalized()
			tangents.append_array([t.x, t.y, t.z, 1.0])
			colors[k] = _splat(x, z, h, n.y)
	var indices := PackedInt32Array()
	var faces := PackedVector3Array()
	for j in N:
		for i in N:
			var a := j * (N + 1) + i
			var b := a + 1
			var c := a + N + 2
			var d := a + N + 1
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
	nav.add_child(mi)

	var body := StaticBody3D.new()
	body.collision_layer = 1
	body.collision_mask = 0
	nav.add_child(body)
	var shape := ConcavePolygonShape3D.new()
	shape.set_faces(faces)
	var cs := CollisionShape3D.new()
	cs.shape = shape
	body.add_child(cs)


## Terrain blend weights: r = sand, g = grass, b = rock, a = forest floor.
func _splat(x: float, z: float, h: float, ny: float) -> Color:
	var sand := clampf((1.2 - h) / 0.6, 0.0, 1.0)
	var rock := clampf((0.86 - ny) / 0.12, 0.0, 1.0) * (1.0 - sand)
	var forest := clampf((_forest_noise.get_noise_2d(x, z) + 0.35) * 1.6, 0.0, 1.0) * (1.0 - sand) * (1.0 - rock)
	for zone in _flat_zones:
		var dist := Vector2(x, z).distance_to(zone[0])
		forest = maxf(forest, clampf(1.0 - dist / (zone[1] + 2.0), 0.0, 1.0) * 0.8 * (1.0 - sand))
	var grass := maxf(0.0, 1.0 - sand - rock - forest)
	return Color(sand, grass, rock, forest)


func _build_ocean() -> void:
	var plane := PlaneMesh.new()
	plane.size = Vector2(700, 700)
	plane.subdivide_width = 60
	plane.subdivide_depth = 60
	var m := ShaderMaterial.new()
	m.shader = preload("res://assets/shaders/water.gdshader")
	m.set_shader_parameter("wave_n", Assets.tex("sand_n"))
	var mi := MeshInstance3D.new()
	mi.mesh = plane
	mi.material_override = m
	mi.position.y = -0.05
	add_child(mi)


# --- landmarks ------------------------------------------------------------

## World-triplanar textured material (texture repeats every 1/tile metres).
func _tex(name: String, tile := 0.6, tint := Color.WHITE, rough := 0.9, metal := 0.0) -> Material:
	return Assets.surface(name, tint, rough, metal, tile)


func _model(name: String, pos: Vector3, yaw := 0.0, scale := 1.0, parent: Node3D = null) -> Node3D:
	var m := Assets.instance(name)
	if m == null:
		return null
	(parent if parent else nav).add_child(m)
	m.position = pos
	m.rotation.y = yaw
	m.scale = Vector3.ONE * scale
	return m


func _solid(pos: Vector3, size: Vector3, yaw := 0.0) -> void:
	var body := StaticBody3D.new()
	body.collision_layer = 1
	body.position = pos
	body.rotation.y = yaw
	nav.add_child(body)
	LowPoly.add_box_collision(body, size, Vector3(0, size.y / 2, 0))


class Flicker extends OmniLight3D:
	var base := 1.0
	var _t := randf() * 10.0

	func _process(delta: float) -> void:
		_t += delta
		light_energy = base * (0.8 + 0.12 * sin(_t * 13.0) + 0.08 * sin(_t * 31.0 + 1.3))

func _door(hinge: Vector3, yaw: float, lock := "", consume := true, color := Color(0.3, 0.21, 0.13)) -> Door:
	var d := Door.new()
	dyn.add_child(d)
	d.position = hinge
	d.rotation.y = yaw
	d.setup(1.6, 2.1, color, lock, consume)
	return d


func _hide(lbl: String, pos: Vector3, size: Vector3, exit_pt: Vector3, cam_h: float) -> HideSpot:
	var h := HideSpot.new()
	dyn.add_child(h)
	h.position = pos
	h.setup(lbl, size, Vector3(0, size.y / 2, 0), pos, exit_pt, cam_h)
	return h


func _spot(pos: Vector3, tag := "open") -> void:
	var s := {"pos": pos, "tag": tag, "crate": null}
	if tag == "open":
		_open_spots.append(s)
	else:
		_gated_spots.append(s)


func _light(pos: Vector3, color: Color, energy: float, rng: float) -> OmniLight3D:
	var l := OmniLight3D.new()
	l.light_color = color
	l.light_energy = energy
	l.omni_range = rng
	l.position = pos
	nav.add_child(l)
	return l


func _build_hut() -> void:
	var c := ground_v(HUT)
	var wood := _tex("planks", 0.6)
	var dark_wood := _tex("planks", 0.6, Color(0.6, 0.55, 0.5))
	LowPoly.room(nav, c, 7.0, 6.0, 2.6, "s", Color.WHITE, 1.6, Color.WHITE, wood, _tex("thatch", 0.5))
	_door(c + Vector3(-0.8, 0, 3.0), 0.0)
	# Floor boards (visual).
	LowPoly.box(nav, Vector3(6.8, 0.05, 5.8), c + Vector3(0, 0.02, 0), Color.WHITE, false, 0.0, 1, dark_wood)
	# Bed - you can hide under it.
	var bed := c + Vector3(-2.3, 0, -1.6)
	LowPoly.box(nav, Vector3(1.3, 0.12, 2.2), bed + Vector3(0, 0.55, 0), Color.WHITE, true, 0.0, 1, wood)
	LowPoly.box(nav, Vector3(1.1, 0.14, 2.0), bed + Vector3(0, 0.67, 0), Color.WHITE, false, 0.0, 1, _tex("fur", 1.5))
	for x: float in [-0.55, 0.55]:
		for z: float in [-1.0, 1.0]:
			LowPoly.box(nav, Vector3(0.1, 0.5, 0.1), bed + Vector3(x, 0.25, z), Color.WHITE, false, 0.0, 1, dark_wood)
	_hide("Hide under the bed", bed, Vector3(1.5, 0.8, 2.4), c + Vector3(-1.1, 0, -1.6), 0.3)
	# Table.
	var table := c + Vector3(2.3, 0, -1.8)
	LowPoly.box(nav, Vector3(1.4, 0.08, 0.9), table + Vector3(0, 0.82, 0), Color.WHITE, true, 0.0, 1, wood)
	for x: float in [-0.6, 0.6]:
		for z: float in [-0.35, 0.35]:
			LowPoly.box(nav, Vector3(0.08, 0.8, 0.08), table + Vector3(x, 0.4, z), Color.WHITE, false, 0.0, 1, dark_wood)
	LowPoly.mesh(nav, LowPoly.cylinder(0.15, 0.12, 0.25, 12), Color.WHITE, table + Vector3(0.3, 0.98, 0.1), Vector3.ZERO, 0.0, _tex("rust_metal", 2.0, Color.WHITE, 0.6, 0.4))
	_spot(table + Vector3(-0.2, 0.86, 0))
	_spot(c + Vector3(2.5, 0.05, 1.6))
	# Dim lantern inside.
	LowPoly.mesh(nav, LowPoly.sphere(0.1, 10, 6), Color(1.0, 0.6, 0.2), c + Vector3(0, 2.2, 0), Vector3.ZERO, 1.2)
	_light(c + Vector3(0, 2.0, 0), Color(1.0, 0.6, 0.3), 0.7, 6.0)
	# Campfire and the Caveman's leftovers.
	var fire := ground_v(HUT + Vector2(3.5, 8.0))
	_model("campfire", fire)
	var fl := Flicker.new()
	fl.light_color = Color(1.0, 0.42, 0.15)
	fl.base = 1.8
	fl.omni_range = 10.0
	fl.position = fire + Vector3(0, 0.9, 0)
	nav.add_child(fl)
	_model("bones", fire + Vector3(-1.8, 0, 1.0), 0.6)
	_model("bones", c + Vector3(-3.0, 0, 4.5), 2.1)
	for x: float in [-2.2, 2.2]:
		_model("skull_post", ground_v(HUT + Vector2(x, 6.0)), x * 0.3)
	_model("log", ground_v(HUT + Vector2(5.8, 6.8)), 1.2)
	_spot(ground_v(HUT + Vector2(1.5, 10.0)))

	player_spawn = c + Vector3(-0.6, 0.1, -0.8)
	player_spawn_yaw = PI


func _build_dock() -> void:
	# Walk north from the hut until the ground drops to dock height.
	var z := -20.0
	while z > -90.0 and height_at(0.0, z) > 0.75:
		z -= 0.5
	dock_start_z = z
	var deck_len := 16.0
	var mid := Vector3(0, 0.65, dock_start_z + 1.0 - deck_len / 2.0)
	var wood := _tex("planks", 0.7, Color(0.75, 0.72, 0.68))
	LowPoly.box(nav, Vector3(2.4, 0.3, deck_len), mid, Color.WHITE, true, 0.0, 1, wood)
	for i in 6:
		for x: float in [-1.1, 1.1]:
			LowPoly.mesh(nav, LowPoly.cylinder(0.13, 0.15, 2.6, 10), Color.WHITE, Vector3(x, -0.55, dock_start_z - i * 3.0), Vector3.ZERO, 0.0, _tex("bark", 0.8, Color(0.6, 0.55, 0.5)))
	var boat := BoatStation.new()
	dyn.add_child(boat)
	boat.position = Vector3(2.3, 0.05, dock_start_z - 11.0)
	boat.setup()
	_spot(Vector3(-0.4, 0.82, dock_start_z - 14.0))
	_spot(ground(-6.0, dock_start_z + 5.0))
	# Barrel on the beach.
	_barrel(ground(4.0, dock_start_z + 4.0))


func _barrel(pos: Vector3) -> void:
	_model("barrel", pos, _rng.randf() * TAU)
	_solid(pos, Vector3(0.85, 1.15, 0.85))
	var toward_center := Vector3(-pos.x, 0, -pos.z).normalized()
	var exit_pt := pos + toward_center * 1.2
	exit_pt.y = height_at(exit_pt.x, exit_pt.z) + 0.05
	_hide("Hide in the barrel", pos, Vector3(1.0, 1.3, 1.0), exit_pt, 0.95)


func _build_radio_hill() -> void:
	var c := ground_v(RADIO)
	LowPoly.room(nav, c, 5.0, 4.0, 2.4, "w", Color.WHITE, 1.6, Color.WHITE, _tex("planks", 0.6, Color(0.7, 0.72, 0.7)), _tex("rust_metal", 0.5, Color.WHITE, 0.6, 0.4))
	_door(c + Vector3(-2.5, 0, -0.8), -PI / 2)
	# Radio table.
	var table := c + Vector3(1.6, 0, 0)
	LowPoly.box(nav, Vector3(1.0, 0.8, 1.6), table + Vector3(0, 0.4, 0), Color.WHITE, true, 0.0, 1, _tex("planks", 0.7))
	var radio := RadioStation.new()
	dyn.add_child(radio)
	radio.position = table + Vector3(0, 0.8, 0)
	radio.rotation.y = -PI / 2
	radio.setup()
	# Locker to hide in.
	var locker := c + Vector3(1.9, 0, 1.45)
	LowPoly.box(nav, Vector3(0.8, 2.0, 0.7), locker + Vector3(0, 1.0, 0), Color.WHITE, true, 0.0, 1, _tex("rust_metal", 1.0, Color(0.7, 0.8, 0.75), 0.6, 0.4))
	_hide("Hide in the locker", locker, Vector3(0.95, 2.1, 0.85), c + Vector3(0.6, 0, 1.3), 1.5)
	_spot(c + Vector3(-1.2, 0.05, -1.3))
	_light(c + Vector3(0, 2.1, 0), Color(0.6, 0.8, 1.0), 0.3, 5.0)

	# Antenna tower with a platform 9 m up.
	var t := ground_v(TOWER)
	var top := t.y + 9.0
	var metal := _tex("rust_metal", 0.8, Color.WHITE, 0.6, 0.4)
	for x: float in [-1.2, 1.2]:
		for z: float in [-1.2, 1.2]:
			LowPoly.box(nav, Vector3(0.2, 9.0, 0.2), t + Vector3(x, 4.5, z), Color.WHITE, true, 0.0, 1, metal)
	for i in 4:
		LowPoly.box(nav, Vector3(2.6, 0.1, 0.1), t + Vector3(0, 2.0 + i * 2.0, -1.2), Color.WHITE, false, 0.0, 1, metal)
		LowPoly.box(nav, Vector3(2.6, 0.1, 0.1), t + Vector3(0, 2.0 + i * 2.0, 1.2), Color.WHITE, false, 0.0, 1, metal)
		LowPoly.box(nav, Vector3(0.1, 0.1, 2.6), t + Vector3(-1.2, 1.0 + i * 2.0, 0), Color.WHITE, false, 0.0, 1, metal)
		LowPoly.box(nav, Vector3(0.1, 0.1, 2.6), t + Vector3(1.2, 1.0 + i * 2.0, 0), Color.WHITE, false, 0.0, 1, metal)
	LowPoly.box(nav, Vector3(3.2, 0.2, 3.2), Vector3(t.x, top, t.z), Color.WHITE, true, 0.0, 1, _tex("planks", 0.7))
	# Railing: thin bars to look at, an invisible wall to stop falls.
	var rail := Color(0.45, 0.42, 0.38)
	for side: Vector3 in [Vector3(0, 0, -1.55), Vector3(0, 0, 1.55), Vector3(-1.55, 0, 0), Vector3(1.55, 0, 0)]:
		var along_x := side.x == 0.0
		var base := Vector3(t.x, top, t.z) + side
		var size := Vector3(3.2, 1.1, 0.1) if along_x else Vector3(0.1, 1.1, 3.2)
		var wall := StaticBody3D.new()
		wall.collision_layer = 1
		wall.position = base + Vector3(0, 0.65, 0)
		nav.add_child(wall)
		LowPoly.add_box_collision(wall, size)
		for y: float in [0.6, 1.15]:
			LowPoly.box(nav, Vector3(size.x, 0.06, size.z), base + Vector3(0, y, 0), rail, false)
		for k: float in [-1.5, 0.0, 1.5]:
			var post := base + (Vector3(k, 0.58, 0) if along_x else Vector3(0, 0.58, k))
			LowPoly.box(nav, Vector3(0.06, 1.15, 0.06), post, rail, false, 0.0, 1, metal)
	LowPoly.mesh(nav, LowPoly.cylinder(0.05, 0.1, 8.0, 8), Color.WHITE, Vector3(t.x + 1.0, top + 4.0, t.z + 1.0), Vector3.ZERO, 0.0, metal)
	LowPoly.mesh(nav, LowPoly.sphere(0.12, 5, 3), Color(1.0, 0.1, 0.05), Vector3(t.x + 1.0, top + 8.1, t.z + 1.0), Vector3.ZERO, 5.0)
	# Ladder rungs on the -Z side.
	for i in 18:
		LowPoly.box(nav, Vector3(0.8, 0.05, 0.05), t + Vector3(0, 0.4 + i * 0.5, -1.35), Color.WHITE, false, 0.0, 1, metal)
	var up := Ladder.new()
	dyn.add_child(up)
	up.position = t + Vector3(0, 0, -1.5)
	up.setup("Climb up the tower", Vector3(t.x, top + 0.15, t.z - 0.4), Vector3(1.0, 2.2, 0.4), Vector3(0, 1.1, 0))
	var down := Ladder.new()
	dyn.add_child(down)
	down.position = Vector3(t.x, top + 0.1, t.z - 1.25)
	down.setup("Climb down", t + Vector3(0, 0.1, -2.2), Vector3(1.0, 1.4, 0.4), Vector3(0, 0.7, 0))
	var mount := BoosterMount.new()
	dyn.add_child(mount)
	mount.position = Vector3(t.x + 0.6, top + 0.1, t.z + 1.0)
	mount.setup()
	_spot(t + Vector3(2.2, 0.05, -2.0))


func _build_circle() -> void:
	var c := ground_v(CIRCLE)
	for i in 9:
		var a := TAU * i / 9.0
		var p := c + Vector3(cos(a), 0, sin(a)) * 7.5
		var yaw := -(a + PI / 2)
		_model("standing_stone", p - Vector3(0, 0.15, 0), yaw, _rng.randf_range(0.9, 1.15))
		_solid(p, Vector3(1.0, 2.6, 0.6), yaw)
	var mono := MonolithStation.new()
	dyn.add_child(mono)
	mono.position = c
	mono.rotation.y = PI / 2
	mono.setup()
	_model("bones", c + Vector3(2.5, 0, -2.0), 1.0)
	_model("skull_post", c + Vector3(9.5, 0, 1.5), 0.4)
	_spot(c + Vector3(3.5, 0.05, 3.0))
	_spot(c + Vector3(-3.0, 0.05, -4.0))


func _build_lighthouse() -> void:
	var c := ground_v(LIGHTHOUSE)
	var to_center := Vector2(-LIGHTHOUSE.x, -LIGHTHOUSE.y).normalized()
	var gap := posmod(int(round(atan2(to_center.y, to_center.x) / (TAU / 8.0))), 8)
	var r := 3.2
	var seg_w := 2.0 * r * tan(PI / 8.0) + 0.15
	var heights := [9.0, 7.5, 5.0, 8.0, 3.5, 9.0, 6.0, 8.5]
	var stone := _tex("stone_wall", 0.45, Color(0.85, 0.83, 0.8))
	for i in 8:
		var a := TAU * i / 8.0
		var p := c + Vector3(cos(a), 0, sin(a)) * r
		if i == gap:
			LowPoly.box(nav, Vector3(seg_w, 1.0, 0.45), p + Vector3(0, heights[i] - 0.5, 0), Color.WHITE, false, -(a + PI / 2), 1, stone)
			continue
		var h: float = heights[i]
		LowPoly.box(nav, Vector3(seg_w, h, 0.45), p + Vector3(0, h / 2, 0), Color.WHITE, true, -(a + PI / 2), 1, stone)
	# Rubble.
	for i in 6:
		var rp := c + Vector3(_rng.randf_range(-6, 6), 0, _rng.randf_range(-6, 6))
		if Vector2(rp.x - c.x, rp.z - c.z).length() > 4.0:
			_model("rock_%d" % (i % 3), rp, _rng.randf() * TAU, _rng.randf_range(0.25, 0.45))
	var inside := c + Vector3(-to_center.x, 0, -to_center.y) * 1.4
	_barrel(inside + Vector3(to_center.y, 0, -to_center.x) * 1.2)
	_spot(c + Vector3(to_center.y, 0.05, -to_center.x) * 1.3)
	_spot(c + Vector3(0, 0.05, 0))
	_light(c + Vector3(0, 8.5, 0), Color(0.5, 0.6, 1.0), 0.6, 10.0)


func _build_shed() -> void:
	var c := ground_v(SHED)
	LowPoly.room(nav, c, 4.0, 4.0, 2.4, "n", Color.WHITE, 1.6, Color.WHITE, _tex("planks", 0.6, Color(0.8, 0.75, 0.7)), _tex("rust_metal", 0.5, Color.WHITE, 0.6, 0.4))
	_door(c + Vector3(-0.8, 0, -2.0), 0.0, "key")
	LowPoly.box(nav, Vector3(3.0, 0.08, 0.5), c + Vector3(0, 1.2, 1.6), Color.WHITE, false, 0.0, 1, _tex("planks", 0.7))
	_spot(c + Vector3(1.0, 0.05, 1.0), "shed")
	_spot(c + Vector3(-1.2, 0.05, 0.6), "shed")
	_barrel(c + Vector3(3.2, 0, -2.2))


func _build_bunker() -> void:
	var c := ground_v(BUNKER)
	var concrete := _tex("concrete", 0.4)
	LowPoly.room(nav, c, 6.0, 5.0, 2.5, "e", Color.WHITE, 1.6, Color.WHITE, concrete, concrete)
	_door(c + Vector3(3.0, 0, -0.8), -PI / 2, "crowbar", false, Color(0.35, 0.35, 0.33))
	# Cot and locker.
	LowPoly.box(nav, Vector3(2.0, 0.4, 0.9), c + Vector3(-1.5, 0.2, -1.8), Color.WHITE, true, 0.0, 1, _tex("rust_metal", 1.0, Color(0.6, 0.7, 0.55), 0.7, 0.3))
	var locker := c + Vector3(-2.5, 0, 1.6)
	LowPoly.box(nav, Vector3(0.7, 2.0, 0.8), locker + Vector3(0, 1.0, 0), Color.WHITE, true, 0.0, 1, _tex("rust_metal", 1.0, Color(0.7, 0.8, 0.75), 0.6, 0.4))
	_hide("Hide in the locker", locker, Vector3(0.85, 2.1, 0.95), c + Vector3(-1.4, 0, 1.6), 1.5)
	_spot(c + Vector3(1.5, 0.05, 1.5), "bunker")
	_spot(c + Vector3(-1.5, 0.45, -1.8), "bunker")
	_model("skull_post", c + Vector3(4.2, 0, 2.0), 0.3)


func _build_crates() -> void:
	for p: Vector2 in [Vector2(15, -25), Vector2(-15, 26), Vector2(48, -6)]:
		var crate := Crate.new()
		nav.add_child(crate)
		crate.position = ground_v(p)
		crate.rotation.y = _rng.randf() * TAU
		crate.setup()
		_gated_spots.append({"pos": crate.position, "tag": "crate", "crate": crate})


func _build_props() -> void:
	for p: Vector2 in [Vector2(20, -40), Vector2(-44, -12), Vector2(8, 44), Vector2(-12, -22), Vector2(22, 6)]:
		_spot(ground_v(p) + Vector3(0, 0.05, 0))
	# Skull posts mark the Caveman's paths.
	for p: Vector2 in [Vector2(12, 4), Vector2(-14, 6), Vector2(4, -22), Vector2(22, 26), Vector2(-24, 24)]:
		_model("skull_post", ground_v(p), _rng.randf() * TAU)
	forest = Forest.new()
	forest.name = "Forest"
	add_child(forest)
	forest.plant(self, _rng, nav)


## True near buildings, the campfire, and (with `paths`) the dock path.
func near_landmark(p: Vector2, extra: float, paths := true) -> bool:
	for zone in _flat_zones:
		if p.distance_to(zone[0]) < zone[1] + extra:
			return true
	if paths and absf(p.x) < 6.0 and p.y < -8.0:
		return true  # keep the path to the dock clear
	if p.distance_to(HUT + Vector2(3.5, 8.0)) < 5.0:
		return true
	for c: Vector2 in [Vector2(15, -25), Vector2(-15, 26), Vector2(48, -6)]:
		if p.distance_to(c) < 2.5:
			return true
	for zone in _clear_zones:
		if p.distance_to(zone[0]) < zone[1] + extra * 0.5:
			return true
	return false


# --- the wreck (day 1 start) -------------------------------------------------

func _build_wreck() -> void:
	# Walk south from the hut to the waterline.
	var x := 7.0
	var z := 20.0
	while z < 90.0 and height_at(x, z) > 0.45:
		z += 0.5
	var pos := Vector3(x, maxf(height_at(x, z), 0.0) - 0.1, z)
	var yaw := PI + 0.35  # bow up the beach, towards the jungle
	wreck = _model("boat_wreck", pos, yaw, 1.0, dyn)
	if wreck == null:
		wreck = Node3D.new()
		dyn.add_child(wreck)
		wreck.position = pos
	_solid(pos, Vector3(1.9, 1.0, 5.0), yaw)
	_clear_zones.append([Vector2(pos.x, pos.z), 7.0])
	var stand := Vector2(x - 2.3, z - 3.0)
	wreck_spawn = ground_v(stand) + Vector3(0, 0.1, 0)
	wreck_spawn_yaw = 0.15
	_spot(ground(x + 2.5, z - 2.0) + Vector3(0, 0.05, 0))


## World position of a point given in the wreck's own space (bow = +Z).
func wreck_point(local: Vector3) -> Vector3:
	return wreck.global_transform * local


# --- the fate tree -------------------------------------------------------------

func _build_fate_tree() -> void:
	var candidates: Array[Vector2] = []
	for c: Vector2 in [Vector2(-20, 30), Vector2(20, -36), Vector2(-46, -18), Vector2(14, 24), Vector2(-28, -6), Vector2(36, -26)]:
		if height_at(c.x, c.y) > 1.4 and not near_landmark(c, 4.0):
			candidates.append(c)
	if candidates.is_empty():
		candidates.append(Vector2(-20, 30))
	var c := candidates[_item_rng.randi() % candidates.size()]
	var pos := ground_v(c)
	_model("fate_tree", pos - Vector3(0, 0.2, 0), _item_rng.randf() * TAU)
	var trunk := StaticBody3D.new()
	trunk.collision_layer = 1
	trunk.position = pos + Vector3(0, 2.0, 0)
	nav.add_child(trunk)
	var cs := CollisionShape3D.new()
	var shape := CylinderShape3D.new()
	shape.radius = 0.9
	shape.height = 4.0
	cs.shape = shape
	trunk.add_child(cs)
	fate_tree = FateTree.new()
	dyn.add_child(fate_tree)
	fate_tree.position = pos
	fate_tree.setup()
	_clear_zones.append([c, 7.0])
	locations["Fate tree"] = pos + Vector3(0, 0.1, 3.0)


# --- item markers (fate vision, debug) -----------------------------------------

## Items still needed for the route the player is closest to finishing.
func missing_items() -> Array:
	var p := GameState.progress
	var routes := {
		"boat": [] as Array,
		"radio": [] as Array,
		"ritual": [] as Array,
	}
	if not p.boat_planks:
		routes.boat.append("planks")
	if not p.boat_hull:
		routes.boat.append("hammer")
	if not p.boat_fuel:
		routes.boat.append("fuel")
	if not p.radio_battery:
		routes.radio.append("battery")
	if not p.radio_wire:
		routes.radio.append("wire")
	if not p.radio_booster:
		routes.radio.append("booster")
	for i in 3 - int(p.crystals):
		routes.ritual.append("crystal")
	var best: Array = routes.boat
	for r in ["radio", "ritual"]:
		if routes[r].size() < best.size():
			best = routes[r]
	return best


## Beams of light over the given items (all items if `ids` is empty).
## seconds <= 0 keeps them until clear_item_markers().
func reveal_items(ids: Array, seconds: float) -> int:
	var count := 0
	for c in dyn.get_children():
		if c is Pickup and not c.is_queued_for_deletion() and (ids.is_empty() or c.item_id in ids):
			_marker(c.global_position, c.item_id, seconds)
			count += 1
	for c in nav.get_children():
		if c is Crate and c.contents != "" and (ids.is_empty() or c.contents in ids):
			_marker(c.global_position, c.contents + " (crate)", seconds)
			count += 1
	return count


func clear_item_markers() -> void:
	for m in get_tree().get_nodes_in_group("item_marker"):
		m.queue_free()


func _marker(pos: Vector3, label: String, seconds: float) -> void:
	var root := Node3D.new()
	root.add_to_group("item_marker")
	add_child(root)
	root.global_position = pos
	var beam := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = 0.08
	cyl.bottom_radius = 0.2
	cyl.height = 30.0
	beam.mesh = cyl
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = Color(1.0, 0.75, 0.3, 0.35)
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.disable_fog = true
	beam.material_override = m
	beam.position.y = 15.0
	root.add_child(beam)
	var text := Label3D.new()
	text.text = GameState.item_name(label.get_slice(" ", 0)) + ("" if label.find(" ") < 0 else " (crate)")
	text.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	text.no_depth_test = true
	text.fixed_size = true
	text.pixel_size = 0.0012
	text.modulate = Color(1.0, 0.85, 0.5)
	text.position.y = 1.6
	root.add_child(text)
	if seconds > 0.0:
		get_tree().create_timer(seconds).timeout.connect(root.queue_free)


func _build_wild_hides() -> void:
	var placed := 0
	var tries := 0
	while placed < 10 and tries < 500:
		tries += 1
		var p := Vector2(_rng.randf_range(-50, 50), _rng.randf_range(-50, 50))
		var h := height_at(p.x, p.y)
		if h < 0.8 or near_landmark(p, 2.0):
			continue
		var pos := Vector3(p.x, h, p.y)
		_model("bush_0", pos - Vector3(0, 0.05, 0), _rng.randf() * TAU, 1.25)
		var dir := Vector3(-p.x, 0, -p.y).normalized()
		var exit_pt := pos + dir * 1.8
		exit_pt.y = height_at(exit_pt.x, exit_pt.z) + 0.05
		_hide("Hide in the bushes", pos, Vector3(2.0, 1.4, 2.0), exit_pt, 0.75)
		placed += 1


func _build_traps() -> void:
	var targets := [RADIO, CIRCLE, LIGHTHOUSE, SHED, BUNKER, Vector2(0, dock_start_z), Vector2(-20, -10), Vector2(25, -20)]
	for i in targets.size():
		var to: Vector2 = targets[i]
		var t := _rng.randf_range(0.4, 0.7)
		var p := HUT.lerp(to, t)
		var dir := (to - HUT).normalized()
		var perp := Vector2(-dir.y, dir.x)
		p += perp * _rng.randf_range(-2.5, 2.5)
		add_trap(Vector3(p.x, height_at(p.x, p.y), p.y), "cans" if i % 2 == 0 else "twigs", perp)


func add_trap(pos: Vector3, kind: String, across := Vector2.RIGHT) -> void:
	var trap := NoiseTrap.new()
	dyn.add_child(trap)
	trap.position = pos
	trap.rotation.y = atan2(-across.y, across.x)
	trap.setup(kind, _rng)


## After catching the player the Caveman sets a new trap near where they were busy.
func add_learned_trap(near: Vector3) -> void:
	var a := randf() * TAU
	var p := Vector2(near.x, near.z) + Vector2(cos(a), sin(a)) * randf_range(2.5, 4.0)
	add_trap(Vector3(p.x, height_at(p.x, p.y), p.y), "cans" if randf() < 0.5 else "twigs", Vector2(cos(a), sin(a)))


func _build_waypoints() -> void:
	var pts := [
		HUT + Vector2(0, 6), HUT + Vector2(-6, -5), HUT + Vector2(6, -5),
		Vector2(0, dock_start_z + 4.0), Vector2(1.0, dock_start_z - 6.0),
		RADIO + Vector2(-5, 0), TOWER + Vector2(0, -3.5),
		CIRCLE + Vector2(5, 0), CIRCLE + Vector2(0, -4),
		LIGHTHOUSE + Vector2(5, -4), SHED + Vector2(-2, -4), BUNKER + Vector2(5, 0),
		Vector2(20, -20), Vector2(-20, -12), Vector2(-15, 25), Vector2(15, 25), Vector2(45, -4), Vector2(-48, -10),
	]
	for p: Vector2 in pts:
		waypoints.append(ground_v(p) + Vector3(0, 0.1, 0))
	caveman_spawn = ground_v(CIRCLE + Vector2(6, 0)) + Vector3(0, 0.2, 0)


func _build_locations() -> void:
	locations["Hut"] = player_spawn
	locations["Wreck"] = wreck_spawn
	locations["Dock"] = Vector3(0, 1.0, dock_start_z - 6.0)
	locations["Radio shack"] = ground_v(RADIO + Vector2(-4, 0)) + Vector3(0, 0.1, 0)
	var t := ground_v(TOWER)
	locations["Tower top"] = Vector3(t.x, t.y + 9.25, t.z - 0.4)
	locations["Stone circle"] = ground_v(CIRCLE + Vector2(5, 0)) + Vector3(0, 0.1, 0)
	locations["Lighthouse"] = ground_v(LIGHTHOUSE + Vector2(4, -4)) + Vector3(0, 0.1, 0)
	locations["Shed"] = ground_v(SHED + Vector2(0, -4)) + Vector3(0, 0.1, 0)
	locations["Bunker"] = ground_v(BUNKER + Vector2(5, 0)) + Vector3(0, 0.1, 0)


## A waypoint far from the player, used when a new day starts.
func far_waypoint(from: Vector3) -> Vector3:
	var far: Array[Vector3] = []
	for w in waypoints:
		if w.distance_to(from) > 35.0:
			far.append(w)
	if far.is_empty():
		return caveman_spawn
	return far[randi() % far.size()]


# --- items -------------------------------------------------------------------

func _shuffle(arr: Array) -> void:
	for i in range(arr.size() - 1, 0, -1):
		var j := _item_rng.randi_range(0, i)
		var tmp = arr[i]
		arr[i] = arr[j]
		arr[j] = tmp


func _place_items() -> void:
	var open := _open_spots.duplicate()
	_shuffle(open)
	# Key and crowbar always lie in the open, so every run can be finished.
	_put("key", open.pop_back())
	_put("crowbar", open.pop_back())
	var rest: Array = open + _gated_spots
	_shuffle(rest)
	var items := ["planks", "hammer", "fuel", "battery", "wire", "booster", "crystal", "crystal", "crystal", "flaregun", "flaregun"]
	for id in items:
		_put(id, rest.pop_back())


func _put(id: String, spot: Dictionary) -> void:
	if spot.crate:
		(spot.crate as Crate).contents = id
	else:
		spawn_pickup(id, spot.pos)


func spawn_pickup(id: String, pos: Vector3) -> Pickup:
	var p := Pickup.new()
	dyn.add_child(p)
	p.position = pos
	p.rotation.y = randf() * TAU
	p.setup(id)
	return p


## Counts items lying around plus items inside crates (used by tests).
func count_items(id: String) -> int:
	var n := 0
	for c in dyn.get_children():
		if c is Pickup and c.item_id == id and not c.is_queued_for_deletion():
			n += 1
	for c in nav.get_children():
		if c is Crate and c.contents == id:
			n += 1
	return n


# --- navigation ------------------------------------------------------------

func _bake_navigation() -> void:
	var nm := NavigationMesh.new()
	nm.geometry_parsed_geometry_type = NavigationMesh.PARSED_GEOMETRY_STATIC_COLLIDERS
	nm.geometry_collision_mask = 1
	nm.cell_size = 0.4
	nm.cell_height = 0.25
	nm.agent_height = 2.0
	nm.agent_radius = 0.4
	nm.agent_max_climb = 0.5
	nm.agent_max_slope = 40.0
	nm.filter_baking_aabb = AABB(Vector3(-72, -1.0, -72), Vector3(144, 30, 144))
	# Must match the map (also set in project.godot under [navigation]).
	var map := get_world_3d().navigation_map
	NavigationServer3D.map_set_cell_size(map, nm.cell_size)
	NavigationServer3D.map_set_cell_height(map, nm.cell_height)
	nav.navigation_mesh = nm
	nav.bake_navigation_mesh(false)
