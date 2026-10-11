class_name LowPoly
extends RefCounted
## Helpers for building flat-shaded low-poly geometry from code.
## Everything visible in the alpha is made here, so swapping in real models
## later only means replacing these functions.

static var _materials := {}
static var _meshes := {}


static func mat(color: Color, emission := 0.0) -> StandardMaterial3D:
	var key := "%s/%s" % [color.to_html(), emission]
	if _materials.has(key):
		return _materials[key]
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = 0.95
	if emission > 0.0:
		m.emission_enabled = true
		m.emission = color
		m.emission_energy_multiplier = emission
	_materials[key] = m
	return m


static func vertex_color_mat() -> StandardMaterial3D:
	if _materials.has("__vc"):
		return _materials["__vc"]
	var m := StandardMaterial3D.new()
	m.vertex_color_use_as_albedo = true
	m.roughness = 1.0
	_materials["__vc"] = m
	return m


## Re-builds a primitive mesh with one normal per face (the low-poly look).
static func flat(src: Mesh) -> ArrayMesh:
	var arr := src.surface_get_arrays(0)
	var verts: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	var idx = arr[Mesh.ARRAY_INDEX]
	var order := PackedInt32Array()
	if idx == null or idx.is_empty():
		for i in verts.size():
			order.append(i)
	else:
		order = idx
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for t in range(0, order.size() - 2, 3):
		var a := verts[order[t]]
		var b := verts[order[t + 1]]
		var c := verts[order[t + 2]]
		var n := (c - a).cross(b - a)
		if n.length_squared() < 0.0000001:
			continue
		st.set_normal(n.normalized())
		st.add_vertex(a)
		st.add_vertex(b)
		st.add_vertex(c)
	return st.commit()


static func cylinder(top: float, bottom: float, height: float, sides := 6) -> Mesh:
	var key := "cyl/%s/%s/%s/%s" % [top, bottom, height, sides]
	if not _meshes.has(key):
		var m := CylinderMesh.new()
		m.top_radius = top
		m.bottom_radius = bottom
		m.height = height
		m.radial_segments = sides
		m.rings = 1
		_meshes[key] = flat(m)
	return _meshes[key]


static func sphere(radius: float, segments := 6, rings := 4) -> Mesh:
	var key := "sph/%s/%s/%s" % [radius, segments, rings]
	if not _meshes.has(key):
		var m := SphereMesh.new()
		m.radius = radius
		m.height = radius * 2.0
		m.radial_segments = segments
		m.rings = rings
		_meshes[key] = flat(m)
	return _meshes[key]


static func prism(size: Vector3) -> Mesh:
	var key := "prism/%s" % size
	if not _meshes.has(key):
		var m := PrismMesh.new()
		m.size = size
		_meshes[key] = m
	return _meshes[key]


static func box_mesh(size: Vector3) -> Mesh:
	var key := "box/%s" % size
	if not _meshes.has(key):
		var m := BoxMesh.new()
		m.size = size
		_meshes[key] = m
	return _meshes[key]


static func mesh(parent: Node3D, m: Mesh, color: Color, pos := Vector3.ZERO, rot := Vector3.ZERO, emission := 0.0) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = m
	mi.material_override = mat(color, emission)
	mi.position = pos
	mi.rotation = rot
	parent.add_child(mi)
	return mi


## Adds a box. With `collide` it becomes a StaticBody3D on the given layer.
static func box(parent: Node3D, size: Vector3, pos: Vector3, color: Color, collide := true, rot_y := 0.0, layer := 1) -> Node3D:
	if not collide:
		return mesh(parent, box_mesh(size), color, pos, Vector3(0, rot_y, 0))
	var body := StaticBody3D.new()
	body.collision_layer = layer
	body.collision_mask = 0
	body.position = pos
	body.rotation.y = rot_y
	parent.add_child(body)
	var cs := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	cs.shape = shape
	body.add_child(cs)
	mesh(body, box_mesh(size), color)
	return body


static func add_box_collision(body: CollisionObject3D, size: Vector3, pos := Vector3.ZERO) -> void:
	var cs := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	cs.shape = shape
	cs.position = pos
	body.add_child(cs)


## Four walls with a doorway on one side ("n", "s", "e", "w").
## North is -Z. Returns the world position just outside the doorway.
static func room(parent: Node3D, center: Vector3, w: float, d: float, h: float, door_side: String, color: Color, door_w := 1.6, roof_color := Color(0.25, 0.18, 0.12)) -> Vector3:
	var t := 0.25
	var sides := {
		"n": [Vector3(0, 0, -d / 2), w, false],
		"s": [Vector3(0, 0, d / 2), w, false],
		"w": [Vector3(-w / 2, 0, 0), d, true],
		"e": [Vector3(w / 2, 0, 0), d, true],
	}
	var outside := center
	for side: String in sides:
		var info: Array = sides[side]
		var off: Vector3 = info[0]
		var length: float = info[1]
		var along_z: bool = info[2]
		var base := center + off + Vector3(0, h / 2, 0)
		if side != door_side:
			var size := Vector3(t, h, length + t) if along_z else Vector3(length + t, h, t)
			box(parent, size, base, color)
			continue
		var seg := (length - door_w) / 2.0
		for sgn: float in [-1.0, 1.0]:
			var shift := sgn * (door_w / 2.0 + seg / 2.0)
			var p := base + (Vector3(0, 0, shift) if along_z else Vector3(shift, 0, 0))
			var size := Vector3(t, h, seg) if along_z else Vector3(seg, h, t)
			box(parent, size, p, color)
		var lintel_h := 0.5
		var lp := center + off + Vector3(0, h - lintel_h / 2, 0)
		box(parent, Vector3(t, lintel_h, door_w) if along_z else Vector3(door_w, lintel_h, t), lp, color.darkened(0.1), false)
		outside = center + off * (1.0 + 1.6 / off.length())
	# Roof (visual only so the navmesh stays walkable inside).
	var roof := mesh(parent, prism(Vector3(w + 0.8, 1.4, d + 0.8)), roof_color, center + Vector3(0, h + 0.7, 0))
	roof.rotation.y = 0.0
	return outside


static func palm(parent: Node3D, pos: Vector3, rng: RandomNumberGenerator) -> void:
	var root := Node3D.new()
	root.position = pos
	root.rotation.y = rng.randf() * TAU
	parent.add_child(root)
	var lean := rng.randf_range(0.05, 0.25)
	var top := Vector3.ZERO
	var trunk_color := Color(0.33, 0.24, 0.16)
	var seg_h := 1.5
	for i in 4:
		var dx := lean * (i + 1) * 0.5
		var center := top + Vector3(dx * 0.5, seg_h * 0.5, 0)
		mesh(root, cylinder(0.16 - i * 0.02, 0.2 - i * 0.02, seg_h + 0.1, 5), trunk_color, center, Vector3(0, 0, -atan2(dx, seg_h)))
		top += Vector3(dx, seg_h, 0)
	var leaf_color := Color(0.12, 0.26, 0.11)
	for i in 6:
		var a := TAU * i / 6.0
		var leaf := mesh(root, box_mesh(Vector3(2.6, 0.06, 0.6)), leaf_color, top + Vector3(cos(a), -0.2, sin(a)) * 1.1)
		leaf.rotation = Vector3(0, -a, -0.45)
	# Trunk collider.
	var body := StaticBody3D.new()
	body.collision_layer = 1
	body.collision_mask = 0
	body.position = pos + Vector3(0, 1.5, 0)
	parent.add_child(body)
	var cs := CollisionShape3D.new()
	var shape := CylinderShape3D.new()
	shape.radius = 0.25
	shape.height = 3.0
	cs.shape = shape
	body.add_child(cs)


static func rock(parent: Node3D, pos: Vector3, size: float, rng: RandomNumberGenerator, collide := true) -> void:
	var color := Color(0.3, 0.29, 0.27).lerp(Color(0.22, 0.22, 0.24), rng.randf())
	var scale := Vector3(rng.randf_range(0.8, 1.4), rng.randf_range(0.5, 0.9), rng.randf_range(0.8, 1.3)) * size
	if collide:
		var body := StaticBody3D.new()
		body.collision_layer = 1
		body.collision_mask = 0
		body.position = pos
		parent.add_child(body)
		var mi := mesh(body, sphere(1.0, 6, 3), color, Vector3.ZERO, Vector3(0, rng.randf() * TAU, 0))
		mi.scale = scale
		add_box_collision(body, scale * 1.3, Vector3(0, scale.y * 0.1, 0))
	else:
		var mi := mesh(parent, sphere(1.0, 6, 3), color, pos, Vector3(0, rng.randf() * TAU, 0))
		mi.scale = scale


static func bush(parent: Node3D, pos: Vector3, rng: RandomNumberGenerator) -> Node3D:
	var root := Node3D.new()
	root.position = pos
	parent.add_child(root)
	for i in 3:
		var s := rng.randf_range(0.7, 1.0)
		var mi := mesh(root, sphere(1.0, 6, 3), Color(0.1, 0.2, 0.09), Vector3(rng.randf_range(-0.5, 0.5), 0.6, rng.randf_range(-0.5, 0.5)))
		mi.scale = Vector3(1.1, 0.8, 1.1) * s
	return root


static func skull_post(parent: Node3D, pos: Vector3) -> void:
	mesh(parent, box_mesh(Vector3(0.08, 1.6, 0.08)), Color(0.3, 0.22, 0.15), pos + Vector3(0, 0.8, 0))
	mesh(parent, sphere(0.16, 6, 4), Color(0.82, 0.78, 0.68), pos + Vector3(0, 1.72, 0))
	mesh(parent, box_mesh(Vector3(0.05, 0.04, 0.02)), Color(0.05, 0.05, 0.05), pos + Vector3(-0.06, 1.74, 0.15))
	mesh(parent, box_mesh(Vector3(0.05, 0.04, 0.02)), Color(0.05, 0.05, 0.05), pos + Vector3(0.06, 1.74, 0.15))


static func bones(parent: Node3D, pos: Vector3, rng: RandomNumberGenerator) -> void:
	for i in 5:
		var b := mesh(parent, box_mesh(Vector3(0.45, 0.05, 0.05)), Color(0.8, 0.76, 0.66), pos + Vector3(rng.randf_range(-0.5, 0.5), 0.03, rng.randf_range(-0.5, 0.5)))
		b.rotation.y = rng.randf() * TAU


## The Hermit: gaunt, pale, matted grey hair, bone mask, rusty machete.
## Named pivots (LegL, LegR, ArmL, ArmR, Body) are animated by hermit.gd.
static func hermit_model() -> Node3D:
	var root := Node3D.new()
	var rags := Color(0.24, 0.19, 0.14)
	var skin := Color(0.62, 0.57, 0.52)
	var body := Node3D.new()
	body.name = "Body"
	root.add_child(body)
	for side: float in [-1.0, 1.0]:
		var leg := Node3D.new()
		leg.name = "LegL" if side < 0 else "LegR"
		leg.position = Vector3(0.15 * side, 0.95, 0)
		root.add_child(leg)
		mesh(leg, box_mesh(Vector3(0.16, 0.95, 0.16)), skin.darkened(0.2), Vector3(0, -0.47, 0))
		mesh(leg, box_mesh(Vector3(0.2, 0.4, 0.22)), rags, Vector3(0, -0.15, 0))
	mesh(body, cylinder(0.22, 0.3, 0.8, 6), rags, Vector3(0, 1.35, 0))
	mesh(body, cylinder(0.1, 0.12, 0.15, 5), skin, Vector3(0, 1.82, 0))
	# Head bent slightly forward.
	var head := Node3D.new()
	head.name = "Head"
	head.position = Vector3(0, 1.98, 0.04)
	head.rotation.x = 0.25
	body.add_child(head)
	mesh(head, sphere(0.2, 6, 4), skin, Vector3.ZERO)
	for i in 7:
		var a := lerpf(-1.4, 1.4, i / 6.0)
		var hair := mesh(head, box_mesh(Vector3(0.05, 0.55, 0.05)), Color(0.32, 0.32, 0.3), Vector3(sin(a) * 0.17, -0.12, -cos(a) * 0.12 - 0.04))
		hair.rotation.x = -0.15
	var mask := mesh(head, prism(Vector3(0.34, 0.42, 0.1)), Color(0.86, 0.83, 0.74), Vector3(0, -0.02, 0.17))
	mask.rotation.x = PI
	for side: float in [-1.0, 1.0]:
		mesh(head, sphere(0.035, 5, 3), Color(1.0, 0.12, 0.05), Vector3(0.07 * side, 0.03, 0.22), Vector3.ZERO, 6.0)
	for side: float in [-1.0, 1.0]:
		var arm := Node3D.new()
		arm.name = "ArmL" if side < 0 else "ArmR"
		arm.position = Vector3(0.32 * side, 1.7, 0)
		body.add_child(arm)
		mesh(arm, box_mesh(Vector3(0.12, 0.85, 0.12)), skin, Vector3(0, -0.42, 0))
		if side > 0:
			mesh(arm, box_mesh(Vector3(0.05, 0.14, 0.05)), Color(0.2, 0.13, 0.08), Vector3(0, -0.9, 0.05))
			mesh(arm, box_mesh(Vector3(0.03, 0.12, 0.7)), Color(0.48, 0.34, 0.28), Vector3(0, -0.92, 0.42))
	return root


## Small models for every item (used for pickups and the held item).
static func item_model(id: String) -> Node3D:
	var root := Node3D.new()
	var glow := 0.25
	match id:
		"planks":
			for i in 3:
				mesh(root, box_mesh(Vector3(1.0, 0.05, 0.18)), Color(0.55, 0.38, 0.22), Vector3(0, 0.03 + i * 0.055, (i - 1) * 0.04), Vector3(0, i * 0.1, 0), glow)
		"hammer":
			mesh(root, box_mesh(Vector3(0.05, 0.05, 0.4)), Color(0.45, 0.3, 0.16), Vector3(0, 0.03, 0), Vector3.ZERO, glow)
			mesh(root, box_mesh(Vector3(0.22, 0.08, 0.08)), Color(0.5, 0.5, 0.52), Vector3(0, 0.04, -0.2), Vector3.ZERO, glow)
		"fuel":
			mesh(root, box_mesh(Vector3(0.3, 0.42, 0.16)), Color(0.75, 0.1, 0.08), Vector3(0, 0.21, 0), Vector3.ZERO, glow)
			mesh(root, cylinder(0.04, 0.04, 0.1, 5), Color(0.2, 0.2, 0.2), Vector3(0.1, 0.46, 0))
		"battery":
			mesh(root, box_mesh(Vector3(0.36, 0.24, 0.2)), Color(0.12, 0.12, 0.13), Vector3(0, 0.12, 0), Vector3.ZERO, glow)
			mesh(root, cylinder(0.03, 0.03, 0.05, 5), Color(0.8, 0.1, 0.1), Vector3(0.11, 0.26, 0), Vector3.ZERO, 1.0)
			mesh(root, cylinder(0.03, 0.03, 0.05, 5), Color(0.1, 0.2, 0.8), Vector3(-0.11, 0.26, 0), Vector3.ZERO, 1.0)
		"wire":
			var torus := TorusMesh.new()
			torus.inner_radius = 0.1
			torus.outer_radius = 0.16
			torus.rings = 8
			torus.ring_segments = 4
			mesh(root, torus, Color(0.8, 0.45, 0.2), Vector3(0, 0.04, 0), Vector3.ZERO, glow)
		"booster":
			mesh(root, box_mesh(Vector3(0.26, 0.16, 0.2)), Color(0.42, 0.44, 0.45), Vector3(0, 0.08, 0), Vector3.ZERO, glow)
			mesh(root, cylinder(0.01, 0.015, 0.4, 4), Color(0.6, 0.6, 0.6), Vector3(0.08, 0.36, 0))
			mesh(root, sphere(0.025, 5, 3), Color(0.2, 1.0, 0.3), Vector3(-0.07, 0.17, 0.08), Vector3.ZERO, 4.0)
		"crystal":
			var c := mesh(root, sphere(0.12, 4, 2), Color(0.55, 0.25, 1.0), Vector3(0, 0.16, 0), Vector3.ZERO, 2.5)
			c.scale = Vector3(1, 1.8, 1)
		"key":
			mesh(root, box_mesh(Vector3(0.04, 0.02, 0.18)), Color(0.8, 0.62, 0.2), Vector3(0, 0.02, 0), Vector3.ZERO, 0.8)
			mesh(root, cylinder(0.05, 0.05, 0.02, 6), Color(0.8, 0.62, 0.2), Vector3(0, 0.02, -0.11), Vector3.ZERO, 0.8)
		"crowbar":
			mesh(root, box_mesh(Vector3(0.04, 0.04, 0.7)), Color(0.7, 0.12, 0.1), Vector3(0, 0.03, 0), Vector3.ZERO, glow)
			mesh(root, box_mesh(Vector3(0.04, 0.04, 0.12)), Color(0.7, 0.12, 0.1), Vector3(0, 0.07, -0.37), Vector3(0.9, 0, 0), glow)
		"flaregun":
			mesh(root, box_mesh(Vector3(0.07, 0.08, 0.3)), Color(0.95, 0.45, 0.05), Vector3(0, 0.1, -0.05), Vector3.ZERO, 0.6)
			mesh(root, box_mesh(Vector3(0.06, 0.16, 0.07)), Color(0.95, 0.45, 0.05), Vector3(0, 0.03, 0.08), Vector3(-0.3, 0, 0), 0.6)
		_:
			mesh(root, box_mesh(Vector3(0.2, 0.2, 0.2)), Color.MAGENTA, Vector3(0, 0.1, 0))
	return root
