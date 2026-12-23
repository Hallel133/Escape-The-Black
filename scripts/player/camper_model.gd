class_name CamperModel
extends RefCounted
## Dresses the camper model (assets/models/camper.glb, made by
## tools/blender/camper_parts.py) in a Look: shows its pieces, bends the
## neutral head and everything on it into the chosen face shape, the trunk
## into the chosen build, and paints the material slots.

## Where the neutral head's chin is in the model.
const HEAD_AT := Vector3(0, 1.548, 0.005)
const HEAD_SCALE := 1.13
const EYE_LINE := 0.1165
const HEAD_PARTS := ["head", "eyes_", "brows_", "nose_", "mouth_", "beard_", "hair_", "hathair_", "hat_", "glasses"]
const PHOTO := "res://assets/textures/photo_face.png"

## Face shapes: width at the chin, jaw, cheeks, temples and crown (1 = the
## neutral head), length below and above the eyes, then metres: chin and
## brow forward, cheekbones out, hollow under them, and the neck's width.
const SHAPES := [
	[1.06, 1.15, 1.12, 1.04, 1.02, 0.92, 0.97, 0.000, 0.000, 0.002, 0.000, 1.06],
	[1.32, 1.24, 1.07, 1.04, 1.05, 0.97, 0.96, 0.003, 0.003, 0.000, 0.000, 1.12],
	[0.94, 1.05, 1.06, 1.00, 0.98, 1.03, 1.00, 0.005, 0.004, 0.005, 0.006, 1.02],
	[1.00, 0.99, 1.00, 1.00, 1.00, 1.00, 1.02, 0.000, 0.000, 0.000, 0.000, 1.00],
	[0.78, 0.88, 1.04, 1.07, 1.07, 1.00, 1.03, 0.002, 0.000, 0.003, 0.001, 0.98],
	[1.00, 0.95, 0.94, 0.95, 0.97, 1.15, 1.08, 0.002, 0.002, 0.000, 0.003, 0.96],
	[0.88, 1.04, 1.07, 1.00, 0.99, 0.88, 0.97, -0.002, -0.005, 0.002, 0.000, 0.84],
	[1.08, 1.10, 1.00, 0.98, 0.99, 0.92, 0.96, 0.000, -0.003, 0.000, 0.000, 0.88],
	[0.80, 0.93, 1.02, 0.95, 0.94, 0.98, 0.99, 0.002, -0.002, 0.005, 0.005, 0.84],
	[0.84, 0.90, 0.96, 0.96, 0.96, 0.95, 1.00, -0.001, -0.005, 0.001, 0.000, 0.83],
	[0.66, 0.81, 1.00, 1.02, 1.02, 0.95, 1.02, 0.000, -0.005, 0.003, 0.001, 0.83],
	[0.84, 0.87, 0.91, 0.92, 0.94, 1.07, 1.05, 0.000, -0.004, 0.001, 0.002, 0.82],
]
const SHAPE_Z := [0.0, 0.045, 0.1, 0.15, 0.21]

## Builds: width and depth at the hips, waist and chest.
const BUILD_Z := [0.93, 1.09, 1.36]
const BUILDS := [
	[1.0, 1.0, 1.0, 1.0, 1.0, 1.0],
	[1.0, 0.89, 0.94, 0.98, 0.90, 0.93],
	[1.07, 1.20, 1.07, 1.12, 1.30, 1.06],
	[1.08, 0.88, 0.95, 1.06, 0.92, 1.03],
]

static var _materials := {}


## The nightmare photo, if it is in this copy of the game.
static func photo() -> Texture2D:
	return load(PHOTO) if ResourceLoader.exists(PHOTO) else null


## Puts `look` on the model. `nightmare`: the head becomes the photo head.
static func dress(model: Node3D, look: Dictionary, nightmare := false) -> void:
	var face_photo := photo() if nightmare else null
	var show := _visible_parts(look, face_photo != null)
	var hat := option(look, "hat")
	for n in model.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		var part := String(mi.name)
		mi.visible = show.has(part)
		if not mi.visible:
			continue
		if not mi.has_meta("src"):
			mi.set_meta("src", mi.mesh)
		var shape := "f%d/%s" % [look["face"], hat] if _on_head(part) else ("b%d" % look["build"])
		if str(mi.get_meta("shape", "")) != shape:
			mi.set_meta("shape", shape)
			mi.mesh = _bent(mi.get_meta("src"), part, look)
		for i in mi.mesh.get_surface_count():
			var slot := (mi.get_meta("src") as Mesh).surface_get_material(i).resource_name.get_slice(".", 0)
			mi.set_surface_override_material(i, _paint(slot, look, face_photo))


static func option(look: Dictionary, key: String) -> String:
	return Look.PIECES[key][2][int(look[key])]


static func _on_head(part: String) -> bool:
	for p: String in HEAD_PARTS:
		if part.begins_with(p):
			return true
	return false


static func _visible_parts(look: Dictionary, photo_head: bool) -> Dictionary:
	var out := {"hands": true, "torch": true}
	for key: String in ["top", "pants", "boots", "pack", "neck"]:
		out[Look.PIECES[key][1] + option(look, key)] = true
	if photo_head:
		out["photo_head"] = true
		return out
	out["head"] = true
	for key: String in ["eyes", "brows", "nose", "mouth", "beard", "hat", "glasses"]:
		out[Look.PIECES[key][1] + option(look, key)] = true
	# A hat sits on hair cut to fit under it (a headlamp is just a strap).
	var under := option(look, "hat") not in ["", "headlamp"]
	out[("hathair_" if under else "hair_") + option(look, "hair")] = true
	return out


# --- shapes ---------------------------------------------------------------------

static func _table(xs: Array, ys: Array, x: float) -> float:
	if x <= xs[0]:
		return ys[0]
	for i in range(1, xs.size()):
		if x <= xs[i]:
			return lerpf(ys[i - 1], ys[i], (x - xs[i - 1]) / (xs[i] - xs[i - 1]))
	return ys[-1]


static func _bump(x: float, mid: float, width: float) -> float:
	var k := (x - mid) / width
	return exp(-k * k)


## A point of the neutral head (model space) in face shape `s`.
static func bend_face(p: Vector3, s: Array, neck: bool) -> Vector3:
	p = (p - HEAD_AT) / HEAD_SCALE
	var q := p
	var h := q.y
	var kx := _table(SHAPE_Z, s.slice(0, 5), h)
	var front := smoothstep(0.02, 0.085, q.z)
	var side := clampf(absf(q.x) / 0.07, 0.0, 1.0)
	q.x *= kx
	q.x += signf(q.x) * side * (float(s[9]) * _bump(h, 0.100, 0.018) - float(s[10]) * _bump(h, 0.058, 0.020) * front)
	q.z += front * (float(s[7]) * _bump(h, 0.012, 0.025) + float(s[8]) * _bump(h, 0.142, 0.014))
	q.y = EYE_LINE + (h - EYE_LINE) * (float(s[5]) if h < EYE_LINE else float(s[6]))
	if h < 0.0:
		# Below the chin: hair and beards keep their length and hang from
		# it; the neck goes down to the collar, which stays put.
		var chin := EYE_LINE * (1.0 - float(s[5]))
		if neck:
			var k := clampf(-h / 0.055, 0.0, 1.0)
			q = Vector3(p.x * float(s[11]), h + chin * (1.0 - k), p.z * lerpf(float(s[11]), 1.0, 0.4))
		else:
			q.y = h + chin
	return HEAD_AT + q * HEAD_SCALE


static func _bend_body(p: Vector3, b: Array) -> Vector3:
	var kx := _table(BUILD_Z, b.slice(0, 3), p.y)
	var kz := _table(BUILD_Z, b.slice(3, 6), p.y)
	return Vector3(p.x * kx, p.y, p.z * (kz if p.z > 0.0 else 1.0 + (kz - 1.0) * 0.3))


## A copy of a piece's mesh in this look's shape, flat shaded.
static func _bent(src: Mesh, part: String, look: Dictionary) -> ArrayMesh:
	var head := _on_head(part)
	var s: Array = SHAPES[int(look["face"])]
	var b: Array = BUILDS[int(look["build"])]
	var lamp_out := part == "hat_headlamp" and option(look, "hair") == "curly"
	var out := ArrayMesh.new()
	for i in src.get_surface_count():
		var arrays := src.surface_get_arrays(i)
		var v: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var bones: PackedInt32Array = arrays[Mesh.ARRAY_BONES]
		var weights: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS]
		var per := bones.size() / maxi(1, v.size())
		for k in v.size():
			if head:
				if lamp_out:
					var o := (v[k] - HEAD_AT) * Vector3(1, 0, 1)
					v[k] += o.normalized() * 0.024
				v[k] = bend_face(v[k], s, part == "head")
			elif part != "photo_head":
				# Only the trunk changes; arms and legs hang from it.
				var trunk := 0.0
				for w in per:
					if bones[k * per + w] < 3:
						trunk += weights[k * per + w]
				if trunk > 0.0:
					v[k] = v[k].lerp(_bend_body(v[k], b), trunk)
		arrays[Mesh.ARRAY_VERTEX] = v
		arrays[Mesh.ARRAY_NORMAL] = _flat_normals(v, arrays[Mesh.ARRAY_INDEX])
		arrays[Mesh.ARRAY_TANGENT] = null
		out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return out


## Low poly: each face has its own vertices, so each vertex just takes its
## face's normal.
static func _flat_normals(v: PackedVector3Array, idx: PackedInt32Array) -> PackedVector3Array:
	var n := PackedVector3Array()
	n.resize(v.size())
	for t in range(0, idx.size(), 3):
		var c := (v[idx[t + 2]] - v[idx[t]]).cross(v[idx[t + 1]] - v[idx[t]])
		for k in 3:
			n[idx[t + k]] += c
	for k in n.size():
		n[k] = n[k].normalized() if n[k].length_squared() > 1e-18 else Vector3.UP
	return n


# --- colours --------------------------------------------------------------------------

static func _paint(slot: String, look: Dictionary, face_photo: Texture2D) -> Material:
	var skin := Look.color(look, "skin")
	var hair := Look.color(look, "hair_color")
	if face_photo:
		# The photo's own skin and hair, so neck and hands match it.
		skin = Color("c98b62")
		hair = Color("2a1a12")
	match slot:
		"c_photo":
			return _photo_mat(face_photo) if face_photo else _mat(skin)
		"c_skin":
			return _mat(skin, 0.7)
		"c_lip":
			return _mat(skin.lerp(Color("8f3f38"), 0.42).darkened(0.08), 0.6)
		"c_mouth":
			return _mat(Color("1d0a09"), 0.8)
		"c_hair":
			return _mat(hair, 0.85, true)
		"c_stubble":
			return _mat(skin.lerp(hair, 0.42), 0.95, true)
		"c_white":
			return _mat(Color("dcd8cd"), 0.35)
		"c_iris":
			return _mat(Look.color(look, "iris"), 0.3)
		"c_pupil":
			return _mat(Color("050505"), 0.2)
		"c_top":
			return _mat(Look.color(look, "top_color"))
		"c_top_dark":
			return _mat(Look.color(look, "top_color").darkened(0.38))
		"c_shirt":
			return _plaid(Look.color(look, "shirt_color"))
		"c_pants":
			return _mat(Look.color(look, "pants_color"))
		"c_pants_dark":
			return _mat(Look.color(look, "pants_color").darkened(0.28))
		"c_hat":
			return _mat(Look.color(look, "hat_color"), 0.9, true)
		"c_hat_dark":
			return _mat(Look.color(look, "hat_color").darkened(0.35), 0.9, true)
		"c_pack":
			return _mat(Look.color(look, "pack_color"))
		"c_pack_dark":
			return _mat(Look.color(look, "pack_color").darkened(0.3))
		"c_boot":
			return _mat(Look.color(look, "boots_color"), 0.7)
		"c_sole":
			return _mat(Color("15130f"))
		"c_strap":
			return _mat(Color("1c1916"))
		"c_roll":
			return _mat(Color("9c7440"))
		"c_sock":
			return _mat(Color("a89c80"))
		"c_metal":
			return _mat(Color("a4a7ab"), 0.35, false, 0.9)
		"c_dark":
			return _mat(Color("17171a"), 0.5)
		"c_lens":
			return _mat(Color("fff2cc"), 0.1, false, 0.0, 2.0)
	return _mat(Color.MAGENTA)


static func _mat(c: Color, rough := 0.88, both_sides := false, metal := 0.0, glow := 0.0) -> StandardMaterial3D:
	var key := "%s/%s/%s/%s/%s" % [c.to_html(), rough, both_sides, metal, glow]
	if not _materials.has(key):
		var m := StandardMaterial3D.new()
		m.albedo_color = c
		m.roughness = rough
		m.metallic = metal
		m.metallic_specular = 0.3
		if both_sides:
			m.cull_mode = BaseMaterial3D.CULL_DISABLED
		if glow > 0.0:
			m.emission_enabled = true
			m.emission = c
			m.emission_energy_multiplier = glow
		_materials[key] = m
	return _materials[key]


## Flannel: a woven check in the shirt's colour.
static func _plaid(c: Color) -> StandardMaterial3D:
	var key := "plaid/" + c.to_html()
	if not _materials.has(key):
		var img := Image.create(32, 32, false, Image.FORMAT_RGB8)
		var dark := c.darkened(0.72)
		for y in 32:
			for x in 32:
				var k := (0.5 if x < 13 else 0.0) + (0.5 if y < 13 else 0.0)
				var p := c.lerp(dark, k * 0.9)
				if x == 22 or y == 22:
					p = p.lerp(Color("d8c9a8"), 0.45)
				img.set_pixel(x, y, p)
		img.generate_mipmaps()
		var m := StandardMaterial3D.new()
		m.albedo_texture = ImageTexture.create_from_image(img)
		m.uv1_scale = Vector3.ONE * 11.0
		m.roughness = 0.95
		m.metallic_specular = 0.2
		_materials[key] = m
	return _materials[key]


## The photo, in big crunchy pixels.
static func _photo_mat(t: Texture2D) -> StandardMaterial3D:
	if not _materials.has("photo"):
		var m := StandardMaterial3D.new()
		m.albedo_texture = t
		m.albedo_color = Color(0.8, 0.78, 0.76)
		m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
		m.texture_repeat = false
		m.roughness = 1.0
		m.metallic_specular = 0.1
		_materials["photo"] = m
	return _materials["photo"]
