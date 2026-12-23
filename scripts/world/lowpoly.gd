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


static func mesh(parent: Node3D, m: Mesh, color: Color, pos := Vector3.ZERO, rot := Vector3.ZERO, emission := 0.0, material: Material = null) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = m
	mi.material_override = material if material else mat(color, emission)
	mi.position = pos
	mi.rotation = rot
	parent.add_child(mi)
	return mi


## Adds a box. With `collide` it becomes a StaticBody3D on the given layer.
static func box(parent: Node3D, size: Vector3, pos: Vector3, color: Color, collide := true, rot_y := 0.0, layer := 1, material: Material = null) -> Node3D:
	if not collide:
		return mesh(parent, box_mesh(size), color, pos, Vector3(0, rot_y, 0), 0.0, material)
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
	mesh(body, box_mesh(size), color, Vector3.ZERO, Vector3.ZERO, 0.0, material)
	return body


## Places a downloaded scan (Assets.scan) at `pos`. With `collide`, it gets
## a box collider fitted to its bounds (a separate static body, layer 1).
static func prop(parent: Node3D, id: String, pos: Vector3, yaw := 0.0, scale := 1.0, collide := false, tilt := Vector3.ZERO) -> Node3D:
	var m := Assets.scan(id)
	if m == null:
		return null
	parent.add_child(m)
	m.position = pos
	m.rotation = Vector3(tilt.x, yaw, tilt.z)
	m.scale = Vector3.ONE * scale
	if collide:
		var mi := m.find_children("*", "MeshInstance3D", true, false)
		if not mi.is_empty():
			var aabb := (mi[0] as MeshInstance3D).get_aabb()
			var body := StaticBody3D.new()
			body.collision_layer = 1
			body.collision_mask = 0
			parent.add_child(body)
			body.transform = m.transform
			add_box_collision(body, aabb.size, aabb.get_center())
	return m


static func add_box_collision(body: CollisionObject3D, size: Vector3, pos := Vector3.ZERO) -> void:
	var cs := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	cs.shape = shape
	cs.position = pos
	body.add_child(cs)


## Four walls with a doorway on one side ("n", "s", "e", "w").
## North is -Z. Returns the world position just outside the doorway.
## show = false builds only the colliders (a Blender cabin model is the visual).
static func room(parent: Node3D, center: Vector3, w: float, d: float, h: float, door_side: String, color: Color, door_w := 1.6, roof_color := Color(0.25, 0.18, 0.12), wall_mat: Material = null, roof_mat: Material = null, show := true) -> Vector3:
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
			_wall(parent, size, base, color, wall_mat, show)
			continue
		var seg := (length - door_w) / 2.0
		for sgn: float in [-1.0, 1.0]:
			var shift := sgn * (door_w / 2.0 + seg / 2.0)
			var p := base + (Vector3(0, 0, shift) if along_z else Vector3(shift, 0, 0))
			var size := Vector3(t, h, seg) if along_z else Vector3(seg, h, t)
			_wall(parent, size, p, color, wall_mat, show)
		var lintel_h := 0.5
		var lp := center + off + Vector3(0, h - lintel_h / 2, 0)
		if show:
			box(parent, Vector3(t, lintel_h, door_w) if along_z else Vector3(door_w, lintel_h, t), lp, color.darkened(0.1), false, 0.0, 1, wall_mat)
		outside = center + off * (1.0 + 1.6 / off.length())
	# Roof: a prism (ridge along Z) with a solid roof volume on L_ROOF.
	if show:
		mesh(parent, prism(Vector3(w + 0.8, 1.4, d + 0.8)), roof_color, center + Vector3(0, h + 0.7, 0), Vector3.ZERO, 0.0, roof_mat)
		var hw := (w + 0.8) / 2.0
		var hd := (d + 0.8) / 2.0
		roof_volume(parent, center, [
			Vector3(-hw, h, -hd), Vector3(hw, h, -hd), Vector3(-hw, h, hd), Vector3(hw, h, hd),
			Vector3(0, h + 1.4, -hd), Vector3(0, h + 1.4, hd)])
	return outside


## A solid roof: the convex hull of `points` (relative to `center`), from the
## top of the walls up to the roof surface, so nobody walks or falls through
## a roof or slips in under its edge. Standing on it is fine.
static func roof_volume(parent: Node3D, center: Vector3, points: Array) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.name = "Roof"
	body.collision_layer = GameState.L_ROOF
	body.collision_mask = 0
	body.position = center
	parent.add_child(body)
	var shape := ConvexPolygonShape3D.new()
	shape.points = PackedVector3Array(points)
	var cs := CollisionShape3D.new()
	cs.shape = shape
	body.add_child(cs)
	return body


static func _wall(parent: Node3D, size: Vector3, pos: Vector3, color: Color, material: Material, show: bool) -> void:
	if show:
		box(parent, size, pos, color, true, 0.0, 1, material)
		return
	var body := StaticBody3D.new()
	body.collision_layer = 1
	body.collision_mask = 0
	body.position = pos
	parent.add_child(body)
	add_box_collision(body, size)


## Model for an item: the Blender model if present, else a simple fallback.
static func item_model(id: String) -> Node3D:
	var model := Assets.instance("item_" + id)
	if model:
		return model
	return _fallback_item(id)


static func _fallback_item(id: String) -> Node3D:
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
		"sewer_key":
			# A heavy iron key on a ring with a brass tag.
			var iron := Color(0.32, 0.3, 0.28)
			mesh(root, box_mesh(Vector3(0.03, 0.03, 0.22)), iron, Vector3(0, 0.02, 0), Vector3.ZERO, glow)
			mesh(root, box_mesh(Vector3(0.08, 0.03, 0.04)), iron, Vector3(0.03, 0.02, 0.1), Vector3.ZERO, glow)
			var ring := TorusMesh.new()
			ring.inner_radius = 0.035
			ring.outer_radius = 0.05
			ring.rings = 10
			ring.ring_segments = 4
			mesh(root, ring, iron, Vector3(0, 0.02, -0.14), Vector3.ZERO, glow)
			mesh(root, box_mesh(Vector3(0.06, 0.01, 0.09)), Color(0.75, 0.6, 0.25), Vector3(0.06, 0.02, -0.19), Vector3(0, 0.4, 0), 0.6)
		"cells":
			# Two big D-cells, taped together.
			for i in 2:
				mesh(root, cylinder(0.034, 0.034, 0.12, 10), Color(0.12, 0.12, 0.12), Vector3(-0.035 + i * 0.07, 0.034, 0), Vector3(PI / 2, 0, 0), glow)
				mesh(root, cylinder(0.035, 0.035, 0.03, 10), Color(0.85, 0.6, 0.1), Vector3(-0.035 + i * 0.07, 0.034, -0.05), Vector3(PI / 2, 0, 0), glow)
				mesh(root, cylinder(0.01, 0.01, 0.012, 6), Color(0.7, 0.7, 0.7), Vector3(-0.035 + i * 0.07, 0.034, -0.068), Vector3(PI / 2, 0, 0))
			mesh(root, box_mesh(Vector3(0.15, 0.072, 0.025)), Color(0.55, 0.5, 0.35), Vector3(0, 0.034, 0.02))
		"chalk":
			# A thick stick, worn to a slant at the end you draw with.
			mesh(root, cylinder(0.022, 0.024, 0.15, 10), Color(0.93, 0.92, 0.86), Vector3(0, 0.024, 0.01), Vector3(PI / 2, 0, 0), glow)
			mesh(root, cylinder(0.01, 0.022, 0.03, 10), Color(0.97, 0.96, 0.92), Vector3(0, 0.024, -0.08), Vector3(-PI / 2, 0, 0), glow)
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
