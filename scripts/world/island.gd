class_name Island
extends Node3D
## Builds the whole island from code: terrain, landmarks, props, items,
## hiding spots, noise traps, and the navigation mesh the Caveman walks on.
##
## North is -Z. Layout (top view):
##               north beach (N)
##   bunker
##  stone circle   HUT (0,0)   radio hill + tower (E)
##     lighthouse          shed (SE)
##              wreck = the boat (S beach)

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
## Where the north beach meets the sea (on the line x = 0).
var north_shore_z := -55.0
## The wrecked boat on the south beach, where day 1 starts.
var wreck: Node3D
## The same wreck as an escape station (patch, nail, fuel, start).
var boat_station: BoatStation
## The Caveman's campfire by his hut.
var campfire_pos := Vector3.ZERO
var campfire: Campfire
## How far from the centre the player may walk: the island's barrier (the sea beyond).
const PLAY_RADIUS := 64.0
## Escape #4 (west beach) and where its bamboo grows.
var raft_station: RaftStation
var bamboo_stand: BambooStand
## Escape #5, inside the lighthouse ruin.
var beacon_station: BeaconStation
## The radio tower's ladder (bottom and top ends).
var ladder_up: Ladder
var ladder_down: Ladder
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
var _extra_waypoints: Array[Vector3] = []
var _gated_spots: Array = []
## The sewer maze under the island and the other island beyond it.
var underground: Underground
var far_island: FarIsland
## Ways up out of the sewer: shaft name -> SewerEntrance on the surface.
var shaft_exits := {}
var sewer_grate: SewerEntrance
var sewer_toilet: SewerEntrance
var _grate_spot := Vector2.ZERO
## Loading screen: when `staged`, build() hands back a frame between its
## steps (so the screen can draw) and bakes the navmeshes on a thread.
signal progress(label: String, fraction: float)
var staged := false


func _tick(label: String, fraction: float) -> void:
	progress.emit(label, fraction)
	if staged:
		await get_tree().process_frame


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

	await _tick("Raising the island", 0.02)
	_setup_flat_zones()
	_compute_heights()
	_build_terrain()
	_build_ocean()
	await _tick("Building the huts", 0.12)
	_build_hut()
	_build_north_beach()
	_build_radio_hill()
	_build_circle()
	_build_lighthouse()
	_build_shed()
	underground = Underground.new()
	underground.name = "Underground"
	add_child(underground)
	_build_bunker()
	await _tick("Washing up the wreck", 0.22)
	_build_crates()
	_build_wreck()
	_build_fate_tree()
	_build_raft_site()
	_build_bamboo_grove()
	_pick_grate_spot()
	await _tick("Growing the jungle", 0.3)
	_build_props()
	await _tick("Setting his traps", 0.52)
	_build_wild_hides()
	_build_traps()
	_build_waypoints()
	await _tick("Digging the sewer", 0.58)
	underground.build(self, run_seed)
	await _tick("Something waits across the water", 0.68)
	far_island = FarIsland.new()
	far_island.name = "FarIsland"
	add_child(far_island)
	far_island.build(self, run_seed)
	_build_sewer_grate()
	shaft_exits["exit"] = far_island.hatch
	await _tick("Hiding what you need", 0.76)
	_place_items()
	_build_locations()
	_dress()
	if GameState.nightmare() and not Portal.tame():
		_build_nightmare()
	await _tick("Teaching him the paths", 0.8)
	_bake_navigation()
	if staged:
		await nav.bake_finished
	underground.bake(staged)
	if staged:
		await underground.nav.bake_finished
	await _tick("Ripening the fruit", 0.96)
	spawn_food(run_seed)
	spawn_cells(run_seed)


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


## True where the player is allowed to stand: inside the island's barrier.
func in_bounds(p: Vector3) -> bool:
	return Vector2(p.x, p.z).length() <= PLAY_RADIUS


## What your feet are on at `p`: the tunnels' concrete, grating and
## water; decks and floors; sand by the sea, grass and leaf litter inland.
func surface_at(p: Vector3) -> String:
	match level_of(p):
		1:
			return underground.surface_at(p)
		2:
			var fh := far_island.height_at(p.x, p.z)
			return "wood" if p.y > fh + 0.3 else ("sand" if fh < 1.25 else "grass")
	var h := height_at(p.x, p.z)
	if p.y > h + 6.0 and Vector2(p.x, p.z).distance_to(TOWER) < 2.5:
		return "metal"
	if p.y > h + 0.3:
		return "wood"
	return "sand" if h < 1.25 else "grass"


## 0 = the main island, 1 = the sewer, 2 = the other island.
func level_of(p: Vector3) -> int:
	if underground and underground.contains(p):
		return 1
	if far_island and far_island.contains(p):
		return 2
	return 0


## The barrier for wherever you are: the island's edge and deep water up
## top, the far island's shore over there, and the tunnels down below
## (falling out of them sends you back).
func allowed(p: Vector3) -> bool:
	match level_of(p):
		1:
			return p.y > Underground.Y - 3.0
		2:
			return far_island.in_bounds(p) and not (far_island.height_at(p.x, p.z) < -0.6 and p.y < 0.3)
	if p.y < Underground.Y + 12.0 and p.y < height_at(p.x, p.z) - 6.0:
		return false
	return in_bounds(p) and not (height_at(p.x, p.z) < -0.6 and p.y < 0.3)


## The secret grate: a clear patch of jungle away from everything.
func _pick_grate_spot() -> void:
	for p: Vector2 in [Vector2(-8, -40), Vector2(28, -8), Vector2(-20, 40), Vector2(36, 26), Vector2(-46, 6)]:
		if near_landmark(p, 3.0) or height_at(p.x, p.y) < 1.2 or not in_bounds(ground_v(p)):
			continue
		_grate_spot = p
		_clear_zones.append([p, 2.5])
		return
	_grate_spot = Vector2(-8, -40)


func _build_sewer_grate() -> void:
	sewer_grate = SewerEntrance.new()
	dyn.add_child(sewer_grate)
	sewer_grate.position = ground_v(_grate_spot)
	sewer_grate.rotation.y = 0.6
	sewer_grate.setup("grate", "grate", underground, 0.6)
	shaft_exits["grate"] = sewer_grate


## Every place an item can spawn (for tests and debug).
func all_spots() -> Array:
	return _open_spots + _gated_spots


func _spot(pos: Vector3, tag := "open") -> void:
	var s := {"pos": pos, "tag": tag, "crate": null}
	if tag == "open":
		_open_spots.append(s)
	else:
		_gated_spots.append(s)


## A reflection probe for an interior (Forward+ only): metal and wet
## surfaces inside reflect the room and its lamp instead of the black sky.
func _probe(c: Vector3, size: Vector3) -> void:
	if not GameState.hq():
		return
	var p := ReflectionProbe.new()
	p.size = size
	p.position = c + Vector3(0, size.y * 0.5, 0)
	p.origin_offset = Vector3(0, 1.4 - size.y * 0.5, 0)
	p.interior = true
	p.box_projection = true
	p.update_mode = ReflectionProbe.UPDATE_ONCE
	p.ambient_mode = ReflectionProbe.AMBIENT_DISABLED
	p.cull_mask = 1
	nav.add_child(p)


func _light(pos: Vector3, color: Color, energy: float, rng: float) -> OmniLight3D:
	var l := OmniLight3D.new()
	l.light_color = color
	l.light_energy = energy
	l.omni_range = rng
	l.position = pos
	l.add_to_group("world_light")
	nav.add_child(l)
	return l


## Walls with a doorway: a Blender cabin model with invisible colliders,
## or plain code-built walls if the model is missing.
func _cabin(model: String, c: Vector3, w: float, d: float, h: float, door: String, wall_mat: Material, roof_mat: Material) -> void:
	var show := not Assets.has_model(model)
	LowPoly.room(nav, c, w, d, h, door, Color.WHITE, 1.6, Color.WHITE, wall_mat, roof_mat, show)
	if show:
		return
	_model(model, c - Vector3(0, 0.02, 0), 0.0)
	# Solid roofs matching tools/blender/buildings.py.
	if model == "cabin_hut":
		# Gable, ridge along X: rise 1.4, overhang 0.45.
		var rise := 1.4
		var ov := 0.45
		var hw := w / 2.0 + ov
		var hd := d / 2.0 + ov
		var eave := h - ov * rise / (d / 2.0)
		LowPoly.roof_volume(nav, c, [
			Vector3(-hw, eave, -hd), Vector3(hw, eave, -hd), Vector3(-hw, eave, hd), Vector3(hw, eave, hd),
			Vector3(-hw, h + rise + 0.05, 0), Vector3(hw, h + rise + 0.05, 0)])
	else:
		# Corrugated lean-to, high on the north side (-Z): from h + 0.15 to h + 0.7.
		var ox := w / 2.0 + 0.4
		var oz := d / 2.0 + 0.5
		LowPoly.roof_volume(nav, c, [
			Vector3(-ox, h, -oz), Vector3(ox, h, -oz), Vector3(-ox, h, oz), Vector3(ox, h, oz),
			Vector3(-ox, h + 0.73, -oz), Vector3(ox, h + 0.73, -oz), Vector3(-ox, h + 0.18, oz), Vector3(ox, h + 0.18, oz)])


func _build_hut() -> void:
	var c := ground_v(HUT)
	var wood := _tex("planks", 0.6)
	var dark_wood := _tex("planks", 0.6, Color(0.6, 0.55, 0.5))
	_cabin("cabin_hut", c, 7.0, 6.0, 2.6, "s", wood, _tex("thatch", 0.5))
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
	# Dim lantern inside, hanging from the ridge beam.
	if LowPoly.prop(nav, "wooden_lantern_01", c + Vector3(0, 1.75, 0), 0.4, 1.0) == null:
		LowPoly.mesh(nav, LowPoly.sphere(0.1, 10, 6), Color(1.0, 0.6, 0.2), c + Vector3(0, 2.2, 0), Vector3.ZERO, 1.2)
	else:
		LowPoly.mesh(nav, LowPoly.cylinder(0.006, 0.006, 0.55, 4), Color(0.2, 0.18, 0.15), c + Vector3(0, 2.55, 0))
	_light(c + Vector3(0, 2.0, 0), Color(1.0, 0.6, 0.3), 0.7, 6.0)
	# Campfire and the Caveman's leftovers.
	var fire := ground_v(HUT + Vector2(3.5, 8.0))
	campfire_pos = fire
	campfire = Campfire.new()
	nav.add_child(campfire)
	campfire.position = fire
	campfire.setup(1.0, true, GameState.nightmare())
	_solid(fire, Vector3(1.4, 0.5, 1.4))
	_model("bones", fire + Vector3(-1.8, 0, 1.0), 0.6)
	_model("bones", c + Vector3(-3.0, 0, 4.5), 2.1)
	for x: float in [-2.2, 2.2]:
		_model("skull_post", ground_v(HUT + Vector2(x, 6.0)), x * 0.3)
	_model("log", ground_v(HUT + Vector2(5.8, 6.8)), 1.2)
	_spot(ground_v(HUT + Vector2(1.5, 10.0)))

	player_spawn = c + Vector3(-0.6, 0.1, -0.8)
	player_spawn_yaw = PI


func _build_north_beach() -> void:
	# Walk north from the hut until the ground drops to the waterline.
	var z := -20.0
	while z > -90.0 and height_at(0.0, z) > 0.75:
		z -= 0.5
	north_shore_z = z
	# A washed-up barrel to hide in, and two places where things wash up.
	_spot(ground(-6.0, north_shore_z + 5.0))
	_spot(ground(7.0, north_shore_z + 7.0))
	_barrel(ground(4.0, north_shore_z + 4.0))


func _barrel(pos: Vector3) -> void:
	_model("barrel", pos, _rng.randf() * TAU)
	_solid(pos, Vector3(0.85, 1.15, 0.85))
	var toward_center := Vector3(-pos.x, 0, -pos.z).normalized()
	var exit_pt := pos + toward_center * 1.2
	exit_pt.y = height_at(exit_pt.x, exit_pt.z) + 0.05
	_hide("Hide in the barrel", pos, Vector3(1.0, 1.3, 1.0), exit_pt, 0.95)


func _build_radio_hill() -> void:
	var c := ground_v(RADIO)
	_cabin("cabin_shack", c, 5.0, 4.0, 2.4, "w", _tex("planks", 0.6, Color(0.7, 0.72, 0.7)), _tex("rust_metal", 0.5, Color.WHITE, 0.6, 0.4))
	_probe(c, Vector3(5.0, 2.4, 4.0))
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
	LowPoly.box(nav, Vector3(0.8, 2.0, 0.7), locker + Vector3(0, 1.0, 0), Color.WHITE, true, 0.0, 1, Assets.metal("lib_green_metal", true))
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
	LowPoly.box(nav, Vector3(3.2, 0.2, 3.2), Vector3(t.x, top, t.z), Color.WHITE, true, 0.0, 1, Assets.metal("lib_tread", true))
	# Railing: thin bars to look at, an invisible wall to stop falls.
	# The -Z side (above the ladder) has a gap in the middle to climb through.
	var rail := Color(0.45, 0.42, 0.38)
	var gap := 0.55
	var deck := Vector3(t.x, top, t.z)
	var runs := [
		[Vector3(0, 0, 1.55), Vector3(1, 0, 0), -1.6, 1.6],
		[Vector3(-1.55, 0, 0), Vector3(0, 0, 1), -1.6, 1.6],
		[Vector3(1.55, 0, 0), Vector3(0, 0, 1), -1.6, 1.6],
		[Vector3(0, 0, -1.55), Vector3(1, 0, 0), -1.6, -gap],
		[Vector3(0, 0, -1.55), Vector3(1, 0, 0), gap, 1.6],
	]
	for r: Array in runs:
		var along: Vector3 = r[1]
		var a: float = r[2]
		var b: float = r[3]
		var mid: Vector3 = deck + r[0] + along * (a + b) * 0.5
		var length := b - a
		var size := along * length + Vector3(0.1, 1.1, 0.1) - along * 0.1
		var wall := StaticBody3D.new()
		wall.collision_layer = 1
		wall.position = mid + Vector3(0, 0.65, 0)
		nav.add_child(wall)
		LowPoly.add_box_collision(wall, size)
		for y: float in [0.6, 1.15]:
			LowPoly.box(nav, Vector3(size.x, 0.06, size.z), mid + Vector3(0, y, 0), rail, false, 0.0, 1, Assets.metal("lib_steel_worn", true))
		for k: float in [a, (a + b) * 0.5, b]:
			LowPoly.box(nav, Vector3(0.06, 1.15, 0.06), deck + r[0] + along * k + Vector3(0, 0.58, 0), rail, false, 0.0, 1, metal)
	LowPoly.mesh(nav, LowPoly.cylinder(0.05, 0.1, 8.0, 8), Color.WHITE, Vector3(t.x + 1.0, top + 4.0, t.z + 1.0), Vector3.ZERO, 0.0, metal)
	LowPoly.mesh(nav, LowPoly.sphere(0.12, 5, 3), Color(1.0, 0.1, 0.05), Vector3(t.x + 1.0, top + 8.1, t.z + 1.0), Vector3.ZERO, 5.0)
	# Ladder on the -Z side: two stiles from concrete footings up past the deck
	# (hand holds), rungs every 0.3 m, and stand-off brackets bolted to the
	# tower's cross bars every 2 m so it doesn't just hang in the air.
	var lz := -1.78
	var stile_h := top - t.y + 1.15
	for x: float in [-0.3, 0.3]:
		LowPoly.box(nav, Vector3(0.07, stile_h, 0.07), t + Vector3(x, stile_h * 0.5, lz), Color.WHITE, false, 0.0, 1, metal)
		LowPoly.box(nav, Vector3(0.28, 0.25, 0.28), t + Vector3(x, 0.05, lz), Color(0.55, 0.55, 0.52), false, 0.0, 1, _tex("concrete", 0.6))
		for i in 4:
			var y := 2.0 + i * 2.0
			LowPoly.box(nav, Vector3(0.06, 0.06, absf(lz) - 1.2 + 0.06), t + Vector3(x, y, (lz - 1.2) * 0.5), Color.WHITE, false, 0.0, 1, metal)
		# Diagonal brace from the stile down to the tower leg's foot.
		var foot := t + Vector3(signf(x) * 1.2, 0.1, -1.2)
		var at := t + Vector3(x, 2.6, lz)
		var brace := LowPoly.box(nav, Vector3(0.05, 0.05, foot.distance_to(at)), (foot + at) * 0.5, Color.WHITE, false, 0.0, 1, metal)
		brace.basis = Basis.looking_at(at - foot)
	var rungs := int((top - t.y - 0.1) / 0.3)
	for i in rungs:
		LowPoly.box(nav, Vector3(0.6, 0.04, 0.04), t + Vector3(0, 0.3 + i * 0.3, lz), Color.WHITE, false, 0.0, 1, Assets.metal("lib_steel", true))
	# Climbing path (feet positions): stand at the foot, climb, step through
	# the gap in the railing onto the deck. Down is the same path reversed.
	var foot_pt := t + Vector3(0, 0.1, lz - 0.45)
	var base_pt := t + Vector3(0, 0.15, lz - 0.38)
	var high_pt := Vector3(t.x, top - 1.05, t.z + lz - 0.38)
	var lip_pt := Vector3(t.x, top + 0.15, t.z + lz - 0.3)
	var deck_pt := Vector3(t.x, top + 0.15, t.z - 0.7)
	var up := Ladder.new()
	dyn.add_child(up)
	up.position = t + Vector3(0, 0, lz - 0.1)
	up.setup("Climb up the tower", [base_pt, high_pt, lip_pt, deck_pt] as Array[Vector3], PI, Vector3(1.0, 2.2, 0.5), Vector3(0, 1.1, 0))
	var down := Ladder.new()
	dyn.add_child(down)
	down.position = Vector3(t.x, top + 0.1, t.z - 1.4)
	down.setup("Climb down", [lip_pt, high_pt, base_pt, foot_pt] as Array[Vector3], PI, Vector3(1.0, 1.4, 0.4), Vector3(0, 0.7, 0))
	ladder_up = up
	ladder_down = down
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
	_spot(c + Vector3(to_center.x, 0, to_center.y) * 6.0 + Vector3(0, 0.05, 0))
	_light(c + Vector3(0, 8.5, 0), Color(0.5, 0.6, 1.0), 0.6, 10.0)
	# The old lamp, fallen to the floor of the ruin: escape #5.
	beacon_station = BeaconStation.new()
	dyn.add_child(beacon_station)
	beacon_station.position = c
	beacon_station.setup()
	_solid(c, Vector3(1.7, 1.0, 1.7))


func _build_shed() -> void:
	var c := ground_v(SHED)
	_cabin("cabin_shed", c, 4.0, 4.0, 2.4, "n", _tex("planks", 0.6, Color(0.8, 0.75, 0.7)), _tex("rust_metal", 0.5, Color.WHITE, 0.6, 0.4))
	_probe(c, Vector3(4.0, 2.4, 4.0))
	_door(c + Vector3(-0.8, 0, -2.0), 0.0, "key")
	LowPoly.box(nav, Vector3(3.0, 0.08, 0.5), c + Vector3(0, 1.2, 1.6), Color.WHITE, false, 0.0, 1, _tex("planks", 0.7))
	_spot(c + Vector3(1.0, 0.05, 1.0), "shed")
	_spot(c + Vector3(-1.2, 0.05, 0.6), "shed")
	_barrel(c + Vector3(3.2, 0, -2.2))


func _build_bunker() -> void:
	var c := ground_v(BUNKER)
	var concrete := _tex("concrete", 0.4)
	LowPoly.room(nav, c, 6.0, 5.0, 2.5, "e", Color.WHITE, 1.6, Color.WHITE, concrete, concrete)
	_probe(c, Vector3(6.0, 2.5, 5.0))
	_door(c + Vector3(3.0, 0, -0.8), -PI / 2, "crowbar", false, Color(0.35, 0.35, 0.33))
	# Cot and locker.
	if LowPoly.prop(nav, "old_bed_frame", c + Vector3(-1.5, 0.0, -1.8), PI / 2, 1.0, true) == null:
		LowPoly.box(nav, Vector3(2.0, 0.4, 0.9), c + Vector3(-1.5, 0.2, -1.8), Color.WHITE, true, 0.0, 1, _tex("rust_metal", 1.0, Color(0.6, 0.7, 0.55), 0.7, 0.3))
	var locker := c + Vector3(-2.5, 0, 1.6)
	LowPoly.box(nav, Vector3(0.7, 2.0, 0.8), locker + Vector3(0, 1.0, 0), Color.WHITE, true, 0.0, 1, Assets.metal("lib_green_metal", true))
	_hide("Hide in the locker", locker, Vector3(0.85, 2.1, 0.95), c + Vector3(-1.4, 0, 1.6), 1.5)
	_spot(c + Vector3(1.5, 0.05, 1.5), "bunker")
	_spot(c + Vector3(-1.5, 0.55, -1.8), "bunker")
	LowPoly.prop(nav, "old_military_crate", c + Vector3(1.8, 0.0, 1.7), 0.3, 1.0, true)
	LowPoly.prop(nav, "ammo_box", c + Vector3(1.4, 0.3, 1.7), 1.1, 1.0)
	LowPoly.prop(nav, "medical_box", c + Vector3(-0.6, 0.0, 2.1), 0.2, 1.0)
	LowPoly.prop(nav, "old_gas_mask", c + Vector3(-2.75, 0.0, -0.3), 0.8, 0.5)
	# The latrine in the corner: loose on its base, over a shaft into the sewer.
	sewer_toilet = SewerEntrance.new()
	dyn.add_child(sewer_toilet)
	sewer_toilet.position = c + Vector3(0.5, 0.0, -1.9)
	sewer_toilet.setup("toilet", "toilet", underground, 0.0)
	shaft_exits["toilet"] = sewer_toilet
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
	for p: Vector2 in [Vector2(20, -40), Vector2(-44, -12), Vector2(8, 44), Vector2(-12, -22), Vector2(22, 6),
			Vector2(-8, 18), Vector2(34, -12), Vector2(-30, -44), Vector2(16, 30), Vector2(-50, 24), Vector2(44, 36)]:
		if near_landmark(p, 0.0, false) or height_at(p.x, p.y) < 0.5 or not in_bounds(ground_v(p)):
			continue
		_spot(ground_v(p) + Vector3(0, 0.05, 0))
		_clear_zones.append([p, 1.5])
	# Skull posts mark the Caveman's paths.
	for p: Vector2 in [Vector2(12, 4), Vector2(-14, 6), Vector2(4, -22), Vector2(22, 26), Vector2(-24, 24)]:
		_model("skull_post", ground_v(p), _rng.randf() * TAU)
	forest = Forest.new()
	forest.name = "Forest"
	add_child(forest)
	forest.plant(self, _rng, nav)


## Real (scanned) clutter that makes the places feel lived in and abandoned:
## junk washed up on the beaches, tools in the shed and the radio shack,
## dead branches and stumps in the jungle.
func _dress() -> void:
	var hut := ground_v(HUT)
	LowPoly.prop(nav, "wooden_bucket_01", hut + Vector3(1.4, 0.03, -2.3), 0.5)
	LowPoly.prop(nav, "hatchet", hut + Vector3(2.0, 0.86, -1.9), 1.2, 1.0, false, Vector3(0, 0, PI / 2))
	LowPoly.prop(nav, "dry_branches_medium_01", campfire_pos + Vector3(1.6, 0.0, 1.2), 0.7)
	# The beaches: what the sea brings in.
	var beach: Array = [[ground(-9.0, north_shore_z + 3.0), "lifebuoy", 0.0, Vector3(PI / 2 - 0.15, 0, 0)],
		[ground(10.0, north_shore_z + 3.5), "old_tyre", 0.0, Vector3(PI / 2, 0, 0)],
		[ground(-3.0, north_shore_z + 2.0), "barrel_03", 0.0, Vector3(PI / 2, 0, 0.3)],
		[ground(13.0, north_shore_z + 6.0), "wooden_crate_02", 0.4, Vector3.ZERO]]
	if wreck_spawn != Vector3.ZERO:
		beach.append([ground(wreck_spawn.x + 4.0, wreck_spawn.z - 2.0), "wooden_crate_02", 1.2, Vector3.ZERO])
		beach.append([ground(wreck_spawn.x - 3.5, wreck_spawn.z + 1.5), "old_tyre", 0.0, Vector3(PI / 2, 0, 0)])
		beach.append([ground(wreck_spawn.x + 2.0, wreck_spawn.z + 3.0), "can_rusted", 0.0, Vector3(PI / 2, 0, 0)])
	for b: Array in beach:
		var pos: Vector3 = b[0]
		if pos.y > -0.2:
			LowPoly.prop(nav, b[1], pos + Vector3(0, 0.02, 0), _rng.randf() * TAU + float(b[2]), 1.0, b[1] != "can_rusted", b[3])
	for i in 14:
		var a := _rng.randf() * TAU
		var r := _rng.randf_range(PLAY_RADIUS - 14.0, PLAY_RADIUS - 4.0)
		var p := ground(cos(a) * r, sin(a) * r)
		if p.y > 0.05 and p.y < 1.0:
			LowPoly.prop(nav, "lambis_shell", p + Vector3(0, 0.01, 0), _rng.randf() * TAU, _rng.randf_range(0.8, 1.3))
	# Radio shack: tools and a dead searchlight.
	var rc := ground_v(RADIO)
	LowPoly.prop(nav, "metal_tool_chest", rc + Vector3(1.6, 0.0, 1.45), PI, 1.0, true)
	LowPoly.prop(nav, "power_box_01", rc + Vector3(2.35, 1.1, -1.2), -PI / 2, 1.0)
	LowPoly.prop(nav, "propane_tank", rc + Vector3(-1.7, 0.0, 1.5), 0.3, 1.0, true)
	LowPoly.prop(nav, "portable_searchlight", rc + Vector3(1.9, 0.8, -0.6), -2.0, 1.0)
	# The shed: a ladder against the wall, a spade, a bucket.
	var sc := ground_v(SHED)
	LowPoly.prop(nav, "wooden_ladder", sc + Vector3(1.6, 0.0, 1.75), PI, 1.2, false, Vector3(-0.25, 0, 0))
	LowPoly.prop(nav, "rusted_spade_01", sc + Vector3(-1.75, 0.0, 1.7), 0.4, 1.0, false, Vector3(0.18, 0, 0))
	LowPoly.prop(nav, "wooden_bucket_01", sc + Vector3(-1.4, 0.0, -1.2), 0.0)
	# The jungle floor: fallen branches and old stumps.
	for i in 40:
		var p := Vector2(_rng.randf_range(-55, 55), _rng.randf_range(-55, 55))
		var h := height_at(p.x, p.y)
		if h < 1.4 or near_landmark(p, 2.0):
			continue
		var g := ground_v(p)
		match i % 4:
			0, 1:
				LowPoly.prop(nav, "dry_branches_medium_01", g, _rng.randf() * TAU, _rng.randf_range(0.8, 1.4))
			2:
				LowPoly.prop(nav, "tree_stump_02", g + Vector3(0, -0.06, 0), _rng.randf() * TAU, _rng.randf_range(0.6, 0.9), true)
			3:
				LowPoly.prop(nav, "nettle_plant", g, _rng.randf() * TAU, _rng.randf_range(3.0, 4.5))


## NIGHTMARE: what he leaves of the people who came before you. Bodies
## hanging from dead trees along his paths, more skulls on stakes, blood
## sprayed over the hut and the beach.
func _build_nightmare() -> void:
	var spots := [Vector2(10, -14), Vector2(-16, 12), Vector2(26, 18), Vector2(-26, -20), Vector2(4, 30),
			Vector2(-36, 30), Vector2(36, -20), Vector2(18, -32)]
	for p: Vector2 in spots:
		if height_at(p.x, p.y) < 0.6 or near_landmark(p, 1.0, false):
			continue
		var g := ground_v(p)
		var yaw := _rng.randf() * TAU
		var tree := _model("tree_dead_0", g, yaw, 0.9)
		if tree == null:
			continue
		_hanged(g + Vector3(cos(yaw) * 1.1, 3.6, -sin(yaw) * 1.1), yaw)
	for p: Vector2 in [Vector2(6, 10), Vector2(-8, -6), Vector2(14, -6), Vector2(-20, 4), Vector2(30, 0),
			Vector2(-34, -8), Vector2(0, -30), Vector2(20, 36), Vector2(-28, 38)]:
		if height_at(p.x, p.y) < 0.5 or near_landmark(p, 0.5, false):
			continue
		_model("skull_post", ground_v(p), _rng.randf() * TAU)
	# Blood sprayed on the walls (decals need Forward+).
	if GameState.hq():
		var hut := ground_v(HUT)
		for d: Array in [[hut + Vector3(2.2, 1.3, 3.1), 0.0], [hut + Vector3(-2.6, 1.2, -1.0), PI / 2],
				[wreck_spawn + Vector3(0.6, 0.4, 0.8), 0.6], [campfire_pos + Vector3(0, 0.1, 0), -1.0]]:
			_blood(d[0], d[1])


## A body hanging by the neck from a branch, turning slowly in the wind.
func _hanged(top: Vector3, yaw: float) -> void:
	var pivot := Node3D.new()
	pivot.position = top
	pivot.rotation.y = yaw
	nav.add_child(pivot)
	var rope := Assets.lib("lib_rope")
	var cloth := LowPoly.mat(Color(0.2, 0.17, 0.14))
	var skin := Assets.lib("lib_skin")
	LowPoly.mesh(pivot, LowPoly.cylinder(0.015, 0.015, 0.9, 5), Color.WHITE, Vector3(0, -0.45, 0), Vector3.ZERO, 0.0, rope)
	var head := LowPoly.mesh(pivot, LowPoly.sphere(0.12, 8, 6), Color.WHITE, Vector3(0, -1.0, 0.03), Vector3.ZERO, 0.0, skin)
	head.rotation.z = 0.5
	LowPoly.mesh(pivot, LowPoly.cylinder(0.17, 0.14, 0.65, 8), Color.WHITE, Vector3(0, -1.47, 0), Vector3.ZERO, 0.0, cloth)
	for sx: float in [-1.0, 1.0]:
		LowPoly.mesh(pivot, LowPoly.cylinder(0.05, 0.04, 0.6, 6), Color.WHITE, Vector3(sx * 0.21, -1.5, 0), Vector3(0, 0, sx * 0.08), 0.0, skin)
		LowPoly.mesh(pivot, LowPoly.cylinder(0.07, 0.05, 0.85, 6), Color.WHITE, Vector3(sx * 0.08, -2.2, 0), Vector3(0, 0, -sx * 0.03), 0.0, cloth)
	# Turning slowly.
	var tw := pivot.create_tween().set_loops()
	var t := _rng.randf_range(3.5, 5.5)
	tw.tween_property(pivot, "rotation:y", yaw + 0.5, t).set_trans(Tween.TRANS_SINE)
	tw.tween_property(pivot, "rotation:y", yaw - 0.5, t).set_trans(Tween.TRANS_SINE)


func _blood(at: Vector3, yaw: float) -> void:
	var d := Decal.new()
	d.texture_albedo = Assets.tex("blood_smear")
	d.size = Vector3(1.6, 1.6, 1.6)
	d.position = at
	d.rotation = Vector3(PI / 2 if yaw < 0.0 else 0.0, maxf(yaw, 0.0), 0)
	d.albedo_mix = 0.95
	nav.add_child(d)


## True near buildings, the campfire, and (with `paths`) the path to the north beach.
func near_landmark(p: Vector2, extra: float, paths := true) -> bool:
	for zone in _flat_zones:
		if p.distance_to(zone[0]) < zone[1] + extra:
			return true
	if paths and absf(p.x) < 6.0 and p.y < -8.0:
		return true  # keep the path to the north beach clear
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
	# The boat you washed up in is the one you repair (escape #1).
	boat_station = BoatStation.new()
	dyn.add_child(boat_station)
	boat_station.position = pos
	boat_station.rotation.y = yaw
	boat_station.setup()
	wreck = boat_station
	_solid(pos, Vector3(1.9, 1.0, 5.0), yaw)
	_clear_zones.append([Vector2(pos.x, pos.z), 7.0])
	# Stand beside the holed side of the hull, just ahead of the bow.
	var stand := Transform3D(Basis(Vector3.UP, yaw), pos) * Vector3(-2.3, 0, 2.8)
	wreck_spawn = ground(stand.x, stand.z) + Vector3(0, 0.1, 0)
	wreck_spawn_yaw = 0.15
	_spot(ground(x + 2.5, z - 2.0) + Vector3(0, 0.05, 0))


## World position of a point given in the wreck's own space (bow = +Z).
func wreck_point(local: Vector3) -> Vector3:
	return wreck.global_transform * local


# --- the raft (escape #4) and the bamboo grove ----------------------------------

func _build_raft_site() -> void:
	# West beach: walk out from the stone circle until the sand meets the sea.
	var dir := Vector2(-1.0, -0.35).normalized()
	var p := CIRCLE + Vector2(0, -14)
	while p.length() < PLAY_RADIUS - 2.0 and height_at(p.x, p.y) > 0.6:
		p += dir * 0.5
	p -= dir * 2.5
	var pos := ground_v(p)
	raft_station = RaftStation.new()
	dyn.add_child(raft_station)
	raft_station.position = pos
	raft_station.rotation.y = atan2(-dir.y, dir.x)  # poles point out to sea
	raft_station.setup()
	_clear_zones.append([p, 6.0])
	var side := Vector2(-dir.y, dir.x)
	_spot(ground_v(p - dir * 3.0 + side * 2.5) + Vector3(0, 0.05, 0))
	locations["Raft"] = ground_v(p - dir * 3.0) + Vector3(0, 0.1, 0)
	_extra_waypoints.append(locations["Raft"])


func _build_bamboo_grove() -> void:
	var c := Vector2(-20, -22)
	for cand: Vector2 in [Vector2(-20, -22), Vector2(-14, -30), Vector2(-24, -14), Vector2(18, -30)]:
		if height_at(cand.x, cand.y) > 1.2 and not near_landmark(cand, 3.0):
			c = cand
			break
	var pos := ground_v(c)
	for k in 4:
		var a := TAU * k / 4.0 + 0.4
		_model("bamboo_0", pos + Vector3(cos(a), 0, sin(a)) * 1.6 - Vector3(0, 0.1, 0), _rng.randf() * TAU, _rng.randf_range(0.9, 1.15))
	_model("bamboo_0", pos - Vector3(0, 0.1, 0), 0.0, 1.2)
	var body := StaticBody3D.new()
	body.collision_layer = 1
	body.position = pos + Vector3(0, 1.5, 0)
	nav.add_child(body)
	var cs := CollisionShape3D.new()
	var shape := CylinderShape3D.new()
	shape.radius = 1.2
	shape.height = 3.0
	cs.shape = shape
	body.add_child(cs)
	bamboo_stand = BambooStand.new()
	dyn.add_child(bamboo_stand)
	bamboo_stand.position = pos
	bamboo_stand.setup()
	_clear_zones.append([c, 5.0])
	locations["Bamboo grove"] = ground_v(c + Vector2(0, 3.0)) + Vector3(0, 0.1, 0)
	_extra_waypoints.append(locations["Bamboo grove"])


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
	var best := []
	var best_left := 1 << 30
	for route: String in GameState.ROUTES:
		var need := GameState.route_missing(route)
		if need.has("bamboo"):
			need = need.filter(func(id): return id != "bamboo") + ["machete"]
		if need.size() < best_left:
			best_left = need.size()
			best = need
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
	var targets := [RADIO, CIRCLE, LIGHTHOUSE, SHED, BUNKER, Vector2(0, north_shore_z + 6.0), Vector2(-20, -10), Vector2(25, -20)]
	for i in targets.size():
		var to: Vector2 = targets[i]
		var t := _rng.randf_range(0.4, 0.7)
		var p := HUT.lerp(to, t)
		var dir := (to - HUT).normalized()
		var perp := Vector2(-dir.y, dir.x)
		p += perp * _rng.randf_range(-2.5, 2.5)
		add_trap(Vector3(p.x, height_at(p.x, p.y), p.y), "cans" if i % 2 == 0 else "twigs", perp)
	# Three or four players: more of them, on the ways between the places
	# (their own dice: the island itself is the same for any party).
	var dice := RandomNumberGenerator.new()
	dice.seed = GameState.run_seed + 404
	for i in GameState.crowd() * 4:
		var from: Vector2 = targets[dice.randi_range(0, targets.size() - 1)]
		var to: Vector2 = targets[dice.randi_range(0, targets.size() - 1)]
		var p := from.lerp(to, dice.randf_range(0.3, 0.7))
		if from.distance_to(to) < 15.0 or p.distance_to(HUT) < 8.0:
			continue
		var dir := (to - from).normalized()
		add_trap(Vector3(p.x, height_at(p.x, p.y), p.y), "cans" if i % 2 == 0 else "twigs", Vector2(-dir.y, dir.x))


func add_trap(pos: Vector3, kind: String, across := Vector2.RIGHT, net_id := "") -> NoiseTrap:
	var trap := NoiseTrap.new()
	dyn.add_child(trap)
	trap.position = pos
	trap.rotation.y = atan2(-across.y, across.x)
	trap.setup(kind, _rng)
	if net_id != "":
		Net.track(trap, net_id)
	return trap


## After catching the player the Caveman sets a new trap near where they were busy.
func add_learned_trap(near: Vector3) -> void:
	var a := randf() * TAU
	var p := Vector2(near.x, near.z) + Vector2(cos(a), sin(a)) * randf_range(2.5, 4.0)
	var kind := "cans" if randf() < 0.5 else "twigs"
	var at := Vector3(p.x, height_at(p.x, p.y), p.y)
	var id := ""
	if Net.active and Net.main:
		# Co-op: the host decides where; the client gets the same trap.
		id = Net.next_id(false)
		Net.send("trap", [id, at, kind, a])
	add_trap(at, kind, Vector2(cos(a), sin(a)), id)


func _build_waypoints() -> void:
	var pts := [
		HUT + Vector2(0, 6), HUT + Vector2(-6, -5), HUT + Vector2(6, -5),
		Vector2(0, north_shore_z + 4.0), Vector2(1.0, north_shore_z + 12.0),
		RADIO + Vector2(-5, 0), TOWER + Vector2(0, -3.5),
		CIRCLE + Vector2(5, 0), CIRCLE + Vector2(0, -4),
		LIGHTHOUSE + Vector2(5, -4), SHED + Vector2(-2, -4), BUNKER + Vector2(5, 0),
		Vector2(20, -20), Vector2(-20, -12), Vector2(-15, 25), Vector2(15, 25), Vector2(45, -4), Vector2(-48, -10),
	]
	for p: Vector2 in pts:
		waypoints.append(ground_v(p) + Vector3(0, 0.1, 0))
	if wreck_spawn != Vector3.ZERO:
		waypoints.append(wreck_spawn)
	waypoints.append_array(_extra_waypoints)
	if beacon_station:
		waypoints.append(beacon_station.global_position + Vector3(3.0, 0.1, 0))
	caveman_spawn = ground_v(CIRCLE + Vector2(6, 0)) + Vector3(0, 0.2, 0)


func _build_locations() -> void:
	locations["Hut"] = player_spawn
	locations["Wreck"] = wreck_spawn
	locations["North beach"] = ground(0.0, north_shore_z + 4.0) + Vector3(0, 0.1, 0)
	locations["Radio shack"] = ground_v(RADIO + Vector2(-4, 0)) + Vector3(0, 0.1, 0)
	var t := ground_v(TOWER)
	locations["Tower top"] = Vector3(t.x, t.y + 9.25, t.z - 0.4)
	locations["Stone circle"] = ground_v(CIRCLE + Vector2(5, 0)) + Vector3(0, 0.1, 0)
	locations["Lighthouse"] = ground_v(LIGHTHOUSE + Vector2(4, -4)) + Vector3(0, 0.1, 0)
	locations["Shed"] = ground_v(SHED + Vector2(0, -4)) + Vector3(0, 0.1, 0)
	locations["Bunker"] = ground_v(BUNKER + Vector2(5, 0)) + Vector3(0, 0.1, 0)
	locations["Sewer grate"] = sewer_grate.global_position + Vector3(1.2, 0.1, 0.8)
	locations["Sewer (maze)"] = underground.shafts["grate"].foot
	locations["Sewer key"] = underground.key_pos + Vector3(0, 0.1, 1.0)
	locations["Far island"] = far_island.hatch.global_position + Vector3(1.5, 0.2, 0)
	locations["Skeleton tree"] = far_island.camp + Vector3(2.0, 0.2, 3.0)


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
	# A few things end up on the other island (it's worth the trip).
	for p: Vector3 in far_island.spots:
		rest.append({"pos": p, "tag": "far", "crate": null})
	_shuffle(rest)
	var items := []
	for route: String in GameState.ROUTES:
		items.append_array(GameState.route_missing(route).filter(func(id): return id != "bamboo"))
	items.append("machete")  # cuts the raft's bamboo
	items.append_array(["flaregun", "flaregun"])
	if GameState.nightmare():
		items.append_array(["cells", "cells"])  # (more turn up every day)
	items.reverse()  # pop_back below: route items first, flare guns last
	if rest.size() < items.size():
		push_warning("only %d item spots for %d items" % [rest.size(), items.size()])
	while not items.is_empty() and not rest.is_empty():
		_put(items.pop_back(), rest.pop_back())


func _put(id: String, spot: Dictionary) -> void:
	if spot.crate:
		(spot.crate as Crate).contents = id
	else:
		spawn_pickup(id, spot.pos)


func spawn_pickup(id: String, pos: Vector3, net_id := "") -> Pickup:
	var p := Pickup.new()
	dyn.add_child(p)
	p.position = pos
	p.rotation.y = randf() * TAU
	p.setup(id)
	if Net.active and Net.main:
		# Co-op: the same item on both machines. Daily spawns are made on
		# both (same seed); anything a player did is sent to the partner.
		if net_id == "":
			net_id = Net.next_id(_det_spawn)
			if not _det_spawn:
				Net.spawned_pickup(net_id, id, pos)
		Net.track(p, net_id)
	return p


## Co-op: true while both machines spawn the same things (daily food).
var _det_spawn := false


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


# --- food ----------------------------------------------------------------------

const FOOD_PER_DAY := {"banana": 8, "coconut": 7, "berries": 9}


## Co-op: more mouths, more food (a quarter more per extra player).
static func food_today(kind: String) -> int:
	return roundi(FOOD_PER_DAY[kind] * (1.0 + 0.25 * (GameState.party() - 1)))


## Grows a fresh batch of food (every new day; what you didn't eat rots).
func spawn_food(day_seed: int) -> void:
	_det_spawn = true
	_spawn_food(day_seed)
	_det_spawn = false


func _spawn_food(day_seed: int) -> void:
	for f in get_tree().get_nodes_in_group("food"):
		f.remove_from_group("food")
		f.queue_free()
	var rng := RandomNumberGenerator.new()
	rng.seed = day_seed
	for kind: String in FOOD_PER_DAY:
		var spots: Array = forest.food_spots[kind].duplicate()
		for i in range(spots.size() - 1, 0, -1):
			var j := rng.randi_range(0, i)
			var tmp = spots[i]
			spots[i] = spots[j]
			spots[j] = tmp
		var placed := 0
		for base: Vector3 in spots:
			if placed >= food_today(kind):
				break
			var a := rng.randf() * TAU
			var r := rng.randf_range(0.7, 1.1)
			var p := ground(base.x + cos(a) * r, base.z + sin(a) * r)
			if not in_bounds(p) or p.y < 0.3:
				continue
			_food(kind, p, rng.randf() * TAU)
			placed += 1
	# Meat roasting by his campfire: the most filling, right outside his hut.
	_food("meat", campfire_pos + Vector3(0.95, 0.0, -0.55), 0.4)


## NIGHTMARE: a few fresh Batteries turn up every day in the undergrowth
## (the ones nobody picked up rot away).
const CELLS_PER_DAY := 3


func spawn_cells(day_seed: int) -> void:
	_det_spawn = true
	_spawn_cells(day_seed)
	_det_spawn = false


func _spawn_cells(day_seed: int) -> void:
	for c in get_tree().get_nodes_in_group("daily_cells"):
		c.queue_free()
	if not GameState.nightmare():
		return
	var rng := RandomNumberGenerator.new()
	rng.seed = day_seed + 31
	var spots: Array = []
	for kind: String in forest.food_spots:
		spots.append_array(forest.food_spots[kind])
	var placed := 0
	var tries := 0
	while placed < CELLS_PER_DAY + GameState.party() - 1 and tries < 60 and not spots.is_empty():
		tries += 1
		var base: Vector3 = spots[rng.randi_range(0, spots.size() - 1)]
		var a := rng.randf() * TAU
		var p := ground(base.x + cos(a) * 1.6, base.z + sin(a) * 1.6)
		if not in_bounds(p) or p.y < 0.4:
			continue
		var pick := spawn_pickup("cells", p + Vector3(0, 0.03, 0))
		pick.add_to_group("daily_cells")
		placed += 1


func _food(kind: String, pos: Vector3, yaw: float) -> Food:
	var f := Food.new()
	dyn.add_child(f)
	f.position = pos
	f.rotation.y = yaw
	f.setup(kind)
	if Net.active and Net.main:
		Net.track(f, Net.next_id(true))
	return f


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
	nav.bake_navigation_mesh(staged)
