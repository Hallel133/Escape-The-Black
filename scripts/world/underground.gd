class_name Underground
extends Node3D
## The old sewer under the island: a maze of arched brick tunnels, 40 m
## down. Water runs along the channels, steel grating makes a walkway on
## one side, rusted pipes run along the walls and green fluorescent tubes
## buzz (some flicker, some are dead). Two shafts come down from the main
## island (the secret grate and the bunker latrine) and a long tunnel runs
## east to the shaft up onto the other island.
##
## The maze is a fresh random one every run (a depth-first maze on a grid
## of cells, with a few extra openings so there are loops to run round).
## It has its own navmesh, so he can hunt you down here.

const Y := -40.0
## Tiles are 3 m: a cell is one tile, the gap between two cells is one more.
const TILE := 3.0
const COLS := 9
const ROWS := 7
## The tunnel to the other island runs east from the maze's east side.
const TUNNEL := 9
const W := COLS * 2 + 1 + TUNNEL
const D := ROWS * 2 + 1
## North-west corner of tile (0, 0).
const ORIGIN := Vector3(118.0, Y, -22.5)
## Wall height up to where the arches spring, and the arch radius.
const SPRING := 2.3
const ARCH_R := 1.5
## Render layer for everything down here: the moon must not light it.
const LAYER := 1 << 2

## Cells where the shafts come down: two from the main island, one exit.
const GRATE_CELL := Vector2i(0, 1)
const TOILET_CELL := Vector2i(0, 5)
const EXIT_ROW := 3

var island: Island
var nav: NavigationRegion3D
## tiles[z][x] = true where you can walk.
var tiles: Array = []
## Shaft name -> {"foot": standing point at the bottom, "high": top of the
## ladder down here, "yaw": facing the ladder}.
var shafts := {}
var key_pos := Vector3.ZERO
## Points he patrols when he is down here.
var waypoints: Array[Vector3] = []
## Where the dead lie, notes are pinned... (for the tests).
var notes: Array[Node3D] = []
## The shaft the player last used, and when (he follows you down it).
var last_shaft := ""
var last_shaft_time := -100.0

## EASY and NORMAL: the walked tiles and the chalk on the walls (else null).
var marks: SewerMarks

var _rng := RandomNumberGenerator.new()
var _brick: Material
var _concrete: Material
var _grate: Material
var _pipe: Material
var _water: ShaderMaterial
var _flicker: Array = []


## Reflection probes at the lamps (Forward+), at most this many.
const MAX_PROBES := 10
var _probes := 0


func build(owner_island: Island, seed_value: int) -> void:
	island = owner_island
	_rng.seed = seed_value * 31 + 7
	nav = NavigationRegion3D.new()
	nav.name = "SewerNav"
	add_child(nav)
	_brick = Assets.surface("brick_wet", Color(0.85, 0.85, 0.85), 0.55, 0.0, 0.33)
	_concrete = Assets.surface("sewer_concrete", Color.WHITE, 0.75, 0.0, 0.3)
	_pipe = Assets.surface("pipe_rust", Color(0.45, 0.36, 0.3), 0.55, 0.5, 0.5)
	var g := StandardMaterial3D.new()
	g.albedo_texture = Assets.tex("grate")
	g.normal_enabled = true
	g.normal_texture = Assets.tex("grate_n")
	g.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
	g.alpha_scissor_threshold = 0.5
	g.cull_mode = BaseMaterial3D.CULL_DISABLED
	g.albedo_color = Color(0.62, 0.58, 0.54)
	g.metallic = 0.9
	g.roughness = 0.45
	g.uv1_triplanar = true
	g.uv1_world_triplanar = true
	g.uv1_scale = Vector3.ONE * 0.9
	_grate = g
	_water = ShaderMaterial.new()
	_water.shader = preload("res://assets/shaders/water.gdshader")
	_water.set_shader_parameter("wave_n", Assets.tex("sand_n"))
	_water.set_shader_parameter("deep", Color(0.03, 0.05, 0.025))
	_water.set_shader_parameter("shallow", Color(0.1, 0.14, 0.06))
	_water.set_shader_parameter("foam_color", Color(0.25, 0.3, 0.16))
	_water.set_shader_parameter("foam_width", 0.15)
	_water.set_shader_parameter("swell", 0.0)
	_water.set_shader_parameter("uv_scale", 0.35)
	_water.set_shader_parameter("flow", Vector2(0.05, 0.12))

	_carve()
	for z in D:
		for x in W:
			if tiles[z][x]:
				_build_tile(x, z)
	_build_shaft("grate", Vector2i(0, GRATE_CELL.y * 2 + 1), PI / 2)
	_build_shaft("toilet", Vector2i(0, TOILET_CELL.y * 2 + 1), PI / 2)
	_build_shaft("exit", Vector2i(W - 1, EXIT_ROW * 2 + 1), -PI / 2)
	_dress()
	for mi in find_children("*", "MeshInstance3D", true, false):
		(mi as MeshInstance3D).layers = LAYER
	for d in find_children("*", "Decal", true, false):
		(d as Decal).layers = LAYER
	if GameState.sewer_aids():
		marks = SewerMarks.new().setup(self)
		add_child(marks)


func _process(_delta: float) -> void:
	# Faulty tubes: buzzing on and off.
	for f: Array in _flicker:
		var light := f[0] as OmniLight3D
		var tube := f[1] as MeshInstance3D
		if not is_instance_valid(light) or not light.is_visible_in_tree() and not tube.visible:
			continue
		var on := _rng.randf() > (0.08 if light.light_energy > 0.0 else 0.25)
		light.light_energy = f[2] if on else 0.0
		tube.visible = on


## Bakes the navmesh for the tunnels (call once everything is built).
func bake(threaded := false) -> void:
	var nm := NavigationMesh.new()
	nm.geometry_parsed_geometry_type = NavigationMesh.PARSED_GEOMETRY_STATIC_COLLIDERS
	nm.geometry_collision_mask = 1
	nm.cell_size = 0.4
	nm.cell_height = 0.25
	nm.agent_height = 2.0
	nm.agent_radius = 0.4
	nm.agent_max_climb = 0.5
	nm.agent_max_slope = 40.0
	nm.filter_baking_aabb = AABB(ORIGIN + Vector3(-2, -1, -2), Vector3(W * TILE + 4, 6, D * TILE + 4))
	nav.navigation_mesh = nm
	nav.bake_navigation_mesh(threaded)


# --- layout ---------------------------------------------------------------------

func tile_center(x: int, z: int) -> Vector3:
	return ORIGIN + Vector3((x + 0.5) * TILE, 0.0, (z + 0.5) * TILE)


func cell_center(c: Vector2i) -> Vector3:
	return tile_center(c.x * 2 + 1, c.y * 2 + 1)


func is_open(x: int, z: int) -> bool:
	return x >= 0 and z >= 0 and x < W and z < D and tiles[z][x]


## Steel grating on the walkway, sloshing water in the channel, concrete
## elsewhere.
func surface_at(p: Vector3) -> String:
	if p.y > Y + 0.1:
		return "metal"
	var x := int((p.x - ORIGIN.x) / TILE)
	var z := int((p.z - ORIGIN.z) / TILE)
	if not is_open(x, z):
		return "concrete"
	var ns := is_open(x, z - 1) and is_open(x, z + 1) and not is_open(x - 1, z) and not is_open(x + 1, z)
	var ew := is_open(x - 1, z) and is_open(x + 1, z) and not is_open(x, z - 1) and not is_open(x, z + 1)
	if not (ns or ew):
		return "concrete"
	var c := tile_center(x, z)
	var side := 1.0 if (z / 2 + x / 2) % 2 == 0 else -1.0
	var off := (p.x - c.x) if ns else (p.z - c.z)
	return "water" if absf(off + side * 0.2) < 0.55 else "concrete"


## True if `p` is inside the tunnels' footprint (any depth below the surface).
func contains(p: Vector3) -> bool:
	return p.y < Y + 12.0 and p.y > Y - 6.0 and p.x > ORIGIN.x - 2.0 and p.x < ORIGIN.x + W * TILE + 2.0 \
		and p.z > ORIGIN.z - 2.0 and p.z < ORIGIN.z + D * TILE + 2.0


func _carve() -> void:
	tiles = []
	for z in D:
		var row := []
		row.resize(W)
		row.fill(false)
		tiles.append(row)
	# Depth-first maze on the cells.
	var seen := {}
	var stack: Array[Vector2i] = [Vector2i(0, 0)]
	seen[Vector2i(0, 0)] = true
	tiles[1][1] = true
	var dirs: Array[Vector2i] = [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]
	while not stack.is_empty():
		var c: Vector2i = stack[-1]
		var options: Array[Vector2i] = []
		for d in dirs:
			var n := c + d
			if n.x >= 0 and n.y >= 0 and n.x < COLS and n.y < ROWS and not seen.has(n):
				options.append(n)
		if options.is_empty():
			stack.pop_back()
			continue
		var n: Vector2i = options[_rng.randi_range(0, options.size() - 1)]
		seen[n] = true
		tiles[n.y * 2 + 1][n.x * 2 + 1] = true
		tiles[c.y + n.y + 1][c.x + n.x + 1] = true
		stack.append(n)
	# A few extra openings, so there are loops to run round.
	var extra := 0
	var tries := 0
	while extra < 8 and tries < 200:
		tries += 1
		var x := _rng.randi_range(1, COLS * 2 - 1)
		var z := _rng.randi_range(1, ROWS * 2 - 1)
		if (x + z) % 2 == 1 and not tiles[z][x]:
			tiles[z][x] = true
			extra += 1
	# The shafts' alcoves on the west side, and the long tunnel east.
	tiles[GRATE_CELL.y * 2 + 1][0] = true
	tiles[TOILET_CELL.y * 2 + 1][0] = true
	for x in range(COLS * 2 + 1, W):
		tiles[EXIT_ROW * 2 + 1][x] = true
	tiles[EXIT_ROW * 2 + 1][COLS * 2] = true
	# The key lies in the dead end farthest from the way in.
	var dist := _distances(Vector2i(1, GRATE_CELL.y * 2 + 1))
	var best := Vector2i(1, 1)
	var best_d := -1
	for z in range(1, D, 2):
		for x in range(1, COLS * 2, 2):
			var t := Vector2i(x, z)
			if _open_sides(x, z) == 1 and dist.get(t, -1) > best_d and t != Vector2i(1, GRATE_CELL.y * 2 + 1) and t != Vector2i(1, TOILET_CELL.y * 2 + 1):
				best_d = dist[t]
				best = t
	key_pos = tile_center(best.x, best.y)
	# Waypoints: every junction and dead end of the maze.
	for z in range(1, D, 2):
		for x in range(1, COLS * 2, 2):
			if _open_sides(x, z) != 2 or _rng.randf() < 0.15:
				waypoints.append(tile_center(x, z) + Vector3(0, 0.1, 0))


## Steps from `from` to every open tile (breadth-first).
func _distances(from: Vector2i) -> Dictionary:
	var dist := {from: 0}
	var queue: Array[Vector2i] = [from]
	while not queue.is_empty():
		var t: Vector2i = queue.pop_front()
		for d: Vector2i in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			var n: Vector2i = t + d
			if is_open(n.x, n.y) and not dist.has(n):
				dist[n] = dist[t] + 1
				queue.append(n)
	return dist


## True if every way in reaches the exit (used by the tests).
func connected() -> bool:
	var dist := _distances(Vector2i(0, GRATE_CELL.y * 2 + 1))
	return dist.has(Vector2i(0, TOILET_CELL.y * 2 + 1)) and dist.has(Vector2i(W - 1, EXIT_ROW * 2 + 1))


func _open_sides(x: int, z: int) -> int:
	var n := 0
	for d: Vector2i in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
		if is_open(x + d.x, z + d.y):
			n += 1
	return n


# --- geometry ---------------------------------------------------------------------

func _box(size: Vector3, pos: Vector3, mat: Material, collide := true, rot := Vector3.ZERO) -> void:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.material_override = mat
	mi.position = pos
	mi.rotation = rot
	nav.add_child(mi)
	if collide:
		var body := StaticBody3D.new()
		body.collision_layer = 1
		body.collision_mask = 0
		body.position = pos
		body.rotation = rot
		var cs := CollisionShape3D.new()
		var shape := BoxShape3D.new()
		shape.size = size
		cs.shape = shape
		body.add_child(cs)
		nav.add_child(body)


func _build_tile(x: int, z: int) -> void:
	var c := tile_center(x, z)
	var n := is_open(x, z - 1)
	var s := is_open(x, z + 1)
	var e := is_open(x + 1, z)
	var w := is_open(x - 1, z)
	var ns := n and s and not e and not w
	var ew := e and w and not n and not s
	var straight := ns or ew
	# Floor (and solid rock under it).
	_box(Vector3(TILE, 0.4, TILE), c + Vector3(0, -0.2, 0), _concrete)
	var top := SPRING if straight else SPRING + ARCH_R
	# Walls on every closed side.
	for side: Array in [[n, Vector3(0, 0, -1)], [s, Vector3(0, 0, 1)], [e, Vector3(1, 0, 0)], [w, Vector3(-1, 0, 0)]]:
		if side[0]:
			continue
		var dir: Vector3 = side[1]
		var size := Vector3(TILE + 0.6, top, 0.4) if dir.x == 0.0 else Vector3(0.4, top, TILE + 0.6)
		_box(size, c + dir * (TILE * 0.5 + 0.2) + Vector3(0, top * 0.5, 0), _brick)
	if straight:
		_arch(c, ns)
		_channel(c, ns, x, z)
	else:
		# Junctions and dead ends: a flat vault above the arches, and a
		# floor drain.
		_box(Vector3(TILE + 0.8, 0.4, TILE + 0.8), c + Vector3(0, top + 0.2, 0), _concrete)
		var drain := LowPoly.mesh(nav, LowPoly.cylinder(0.32, 0.32, 0.02, 12), Color(0.02, 0.02, 0.02), c + Vector3(0, 0.012, 0))
		drain.material_override = _grate


## A brick barrel vault over a straight run of tunnel.
func _arch(c: Vector3, along_z: bool) -> void:
	var segs := 6
	for i in segs:
		var a0 := PI * i / segs
		var a1 := PI * (i + 1) / segs
		var am := (a0 + a1) * 0.5
		var chord := 2.0 * (ARCH_R + 0.2) * sin((a1 - a0) * 0.5) + 0.05
		var off := Vector2(cos(am), sin(am)) * (ARCH_R + 0.2)
		var pos := c + Vector3(0, SPRING, 0)
		var rot := Vector3.ZERO
		var size := Vector3(chord, 0.4, TILE)
		if along_z:
			pos += Vector3(off.x, off.y, 0)
			rot.z = am - PI / 2
		else:
			pos += Vector3(0, off.y, off.x)
			rot.x = -(am - PI / 2)
			size = Vector3(TILE, 0.4, chord)
		_box(size, pos, _brick, true, rot)


## The water channel down the middle, the steel walkway along one side, a
## rusty pipe along the other wall and now and then a fluorescent tube.
func _channel(c: Vector3, along_z: bool, x: int, z: int) -> void:
	var side := 1.0 if (z / 2 + x / 2) % 2 == 0 else -1.0
	var across := Vector3(1, 0, 0) if along_z else Vector3(0, 0, 1)
	var water := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(1.1, TILE) if along_z else Vector2(TILE, 1.1)
	water.mesh = plane
	water.material_override = _water
	water.position = c + across * (-side * 0.2) + Vector3(0, 0.03, 0)
	nav.add_child(water)
	# Grating walkway: a raised steel floor on one side.
	var walk := Vector3(1.0, 0.12, TILE) if along_z else Vector3(TILE, 0.12, 1.0)
	_box(walk, c + across * side * 0.95 + Vector3(0, 0.06, 0), _grate)
	# Pipe along the other wall, with a flange.
	var pipe := LowPoly.cylinder(0.2, 0.2, TILE, 12)
	var prot := Vector3(PI / 2, 0, 0) if along_z else Vector3(0, 0, PI / 2)
	var pp := c + across * (-side * 1.2) + Vector3(0, 1.9, 0)
	LowPoly.mesh(nav, pipe, Color.WHITE, pp, prot, 0.0, _pipe)
	LowPoly.mesh(nav, LowPoly.cylinder(0.26, 0.26, 0.12, 12), Color.WHITE, pp, prot, 0.0, _pipe)
	if (x + z) % 2 == 0 and (x * 7 + z * 3) % 3 != 0:
		_tube(c + across * (side * 1.35) + Vector3(0, 2.05, 0), along_z)


## A caged fluorescent tube on the wall with its greenish light.
func _tube(at: Vector3, along_z: bool) -> void:
	var tube := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(0.09, 0.09, 1.1) if along_z else Vector3(1.1, 0.09, 0.09)
	tube.mesh = bm
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.75, 1.0, 0.7)
	m.emission_enabled = true
	m.emission = Color(0.6, 1.0, 0.55)
	m.emission_energy_multiplier = 3.0
	tube.material_override = m
	tube.position = at
	nav.add_child(tube)
	# The fitting around it (scanned).
	var fit := LowPoly.prop(nav, "mounted_fluorescent_lights", at + Vector3(0, 0.07, 0), 0.0 if not along_z else PI / 2, 1.2)
	if fit:
		fit.rotation.z = 0.0
	tube.add_to_group("world_glow")
	var dead := _rng.randf() < 0.2
	var light := OmniLight3D.new()
	light.light_color = Color(0.6, 0.95, 0.55)
	light.light_energy = 0.0 if dead else 2.2
	light.omni_range = 9.0
	light.omni_attenuation = 1.2
	light.light_volumetric_fog_energy = 0.4
	light.position = at + Vector3(0, -0.15, 0)
	light.add_to_group("world_light")
	nav.add_child(light)
	if dead:
		tube.visible = false
	elif _rng.randf() < 0.3:
		_flicker.append([light, tube, 2.2])
	if not dead and GameState.hq() and _probes < MAX_PROBES:
		# The lamp's green light on the wet brick, the water and the pipes.
		_probes += 1
		var probe := ReflectionProbe.new()
		probe.size = Vector3(TILE * 2.0, 3.8, TILE * 2.0)
		probe.position = at + Vector3(0, -1.6, 0)
		probe.interior = true
		probe.box_projection = true
		probe.update_mode = ReflectionProbe.UPDATE_ONCE
		probe.ambient_mode = ReflectionProbe.AMBIENT_DISABLED
		nav.add_child(probe)


## A brick shaft going up from tile `t` with iron rungs on its wall.
func _build_shaft(name: String, t: Vector2i, yaw: float) -> void:
	var c := tile_center(t.x, t.y)
	var high := 9.0
	# Shaft walls above the alcove (the tile's own walls stop at the arches).
	for dir: Vector3 in [Vector3(1, 0, 0), Vector3(-1, 0, 0), Vector3(0, 0, 1), Vector3(0, 0, -1)]:
		var size := Vector3(TILE + 0.6, high - SPRING, 0.4) if dir.x == 0.0 else Vector3(0.4, high - SPRING, TILE + 0.6)
		_box(size, c + dir * (TILE * 0.5 + 0.2) + Vector3(0, SPRING + (high - SPRING) * 0.5, 0), _brick, false)
	_box(Vector3(TILE, 0.4, TILE), c + Vector3(0, high, 0), _brick, false)
	# Rungs on the wall the ladder is on.
	var wall := Vector3(-sin(yaw), 0, -cos(yaw)) * -1.0
	# Round iron bars, grimy from the damp: they catch a thin line of light.
	var metal := Assets.metal("lib_iron_grimy", true)
	var bar := CylinderMesh.new()
	bar.top_radius = 0.019
	bar.bottom_radius = 0.019
	bar.height = 0.6
	bar.radial_segments = 10
	bar.rings = 1
	for i in int(high / 0.35):
		var rp := c - wall * (TILE * 0.5 - 0.15) + Vector3(0, 0.3 + i * 0.35, 0)
		var r := MeshInstance3D.new()
		r.mesh = bar
		r.material_override = metal
		r.position = rp
		r.rotation = Vector3(0, 0, PI / 2) if absf(wall.x) < 0.5 else Vector3(PI / 2, 0, 0)
		nav.add_child(r)
	var foot := c - wall * (TILE * 0.5 - 0.65) + Vector3(0, 0.1, 0)
	var top := c - wall * (TILE * 0.5 - 0.55) + Vector3(0, high - 1.9, 0)
	shafts[name] = {"foot": foot, "high": top, "yaw": yaw, "center": c}
	var ladder := SewerLadder.new()
	add_child(ladder)
	ladder.position = c - wall * (TILE * 0.5 - 0.3)
	ladder.setup(self, name)


# --- set dressing ------------------------------------------------------------

func _dress() -> void:
	# The key, in its dead end.
	island.spawn_pickup("sewer_key", key_pos + Vector3(0.3, 0.05, -0.2))
	# What is left of the people who came down here before you.
	var dead_ends: Array[Vector3] = []
	var straights: Array[Vector3] = []
	for z in D:
		for x in COLS * 2 + 1:
			if not tiles[z][x]:
				continue
			var sides := _open_sides(x, z)
			var p := tile_center(x, z)
			if sides == 1 and p.distance_to(key_pos) > 1.0 and x > 0:
				dead_ends.append(p)
			elif sides == 2 and x % 2 == 1:
				straights.append(p)
	_shuffle(dead_ends)
	_shuffle(straights)
	var texts := [
		["A NOTE, SOAKED", "Day 9. We found the old sewer under the bunker. He doesn't like it down here, the water hides our smell.\nThe tunnel east goes under the sea. Marta says there is another island at the end of it."],
		["A NOTE, TORN" if Portal.tame() else "A NOTE, BLOODY", "He came down after Jonas. I heard him in the pipes all night, sniffing.\nIf you hear breathing in the tunnel, it is not the water."],
		["A NOTE, SCRATCHED INTO THE BRICK", "KEY IN THE DEAD END\nOPENS THE BOX ON THE BIG TREE\nTHE RADIO IS IN THE BOX\nDON'T TURN THE LIGHT OFF"],
	]
	for i in mini(texts.size(), dead_ends.size()):
		var nt := Note.new()
		add_child(nt)
		nt.position = dead_ends[i] + Vector3(0, 0.05, 0)
		nt.setup(texts[i][0], texts[i][1])
		notes.append(nt)
	# A body face down in the water, crates and barrels.
	if not straights.is_empty() and not Portal.tame():
		_corpse(straights[0])
	for i in mini(6, dead_ends.size()):
		var p: Vector3 = dead_ends[(i + 3) % dead_ends.size()]
		var m := Assets.instance("crate" if i % 2 == 0 else "barrel")
		if m:
			nav.add_child(m)
			m.position = p + Vector3(_rng.randf_range(-0.6, 0.6), 0, _rng.randf_range(-0.6, 0.6))
			m.rotation.y = _rng.randf() * TAU
	# Rats that scurry away from your light.
	for i in mini(8, straights.size() - 1):
		var r := Rat.new()
		add_child(r)
		r.position = straights[i + 1] + Vector3(0, 0.05, 0)


## Someone who didn't make it: face down in the channel.
func _corpse(at: Vector3) -> void:
	var root := Node3D.new()
	root.position = at + Vector3(0, 0.08, 0)
	root.rotation.y = _rng.randf() * TAU
	nav.add_child(root)
	var cloth := LowPoly.mat(Color(0.16, 0.17, 0.14))
	var skin := Assets.lib("lib_skin")
	LowPoly.mesh(root, LowPoly.cylinder(0.17, 0.15, 0.65, 8), Color.WHITE, Vector3(0, 0.1, 0), Vector3(PI / 2, 0, 0), 0.0, cloth)
	LowPoly.mesh(root, LowPoly.sphere(0.12, 8, 6), Color.WHITE, Vector3(0, 0.12, -0.45), Vector3.ZERO, 0.0, skin)
	for sx: float in [-1.0, 1.0]:
		LowPoly.mesh(root, LowPoly.cylinder(0.07, 0.05, 0.85, 6), Color.WHITE, Vector3(sx * 0.1, 0.08, 0.72), Vector3(PI / 2, 0, sx * 0.1), 0.0, cloth)
		LowPoly.mesh(root, LowPoly.cylinder(0.05, 0.04, 0.6, 6), Color.WHITE, Vector3(sx * 0.32, 0.06, -0.3), Vector3(PI / 2, sx * 0.6, 0), 0.0, skin)


func _shuffle(arr: Array) -> void:
	for i in range(arr.size() - 1, 0, -1):
		var j := _rng.randi_range(0, i)
		var tmp = arr[i]
		arr[i] = arr[j]
		arr[j] = tmp


# --- travel --------------------------------------------------------------------

## Climbs down the shaft `name` from the surface: down into the hole, a
## moment of black, then on down the rungs to the tunnel floor.
func go_down(player: Player, name: String, top_path: Array[Vector3], yaw: float) -> void:
	if player.climbing:
		return
	var hud := get_tree().get_first_node_in_group("hud")
	_used(name)
	Sfx.play_3d("step", top_path[0], 0.0, 0.8)
	player.climb(top_path, yaw)
	var id := player.climb_id()
	if hud:
		await hud.fade(1.0, 0.9)
	await _climbed(player)
	if player.climb_id() != id or player.helpless or player.downed:
		return  # caught on the ladder
	var s: Dictionary = shafts[name]
	player.teleport_to(s.high)
	if hud:
		hud.fade(0.0, 0.8)
	if not await player.climb([s.foot] as Array[Vector3], s.yaw, s.foot):
		return
	GameState.say("You climb down into the dark. Water drips somewhere. It stinks of rot.")


## Climbs up the shaft `name` and out at `out_path` (on the island above).
func go_up(player: Player, name: String, out_path: Array[Vector3], yaw: float) -> void:
	if player.climbing:
		return
	var hud := get_tree().get_first_node_in_group("hud")
	var s: Dictionary = shafts[name]
	_used(name)
	player.climb([s.high] as Array[Vector3], s.yaw)
	var id := player.climb_id()
	if hud:
		await hud.fade(1.0, 1.4)
	await _climbed(player)
	if player.climb_id() != id or player.helpless or player.downed:
		return  # caught on the ladder
	player.teleport_to(out_path[0])
	if hud:
		hud.fade(0.0, 0.8)
	var rest: Array[Vector3] = []
	for i in range(1, out_path.size()):
		rest.append(out_path[i])
	if not rest.is_empty():
		await player.climb(rest, yaw, rest[-1])


func _climbed(player: Player) -> void:
	var t := 0.0
	while player.climbing and t < 10.0:
		await get_tree().physics_frame
		t += get_physics_process_delta_time()


func _used(name: String) -> void:
	last_shaft = name
	last_shaft_time = Time.get_ticks_msec() / 1000.0
	NoiseBus.emit_noise(get_tree().get_first_node_in_group("player").global_position, 0.6, "player")
