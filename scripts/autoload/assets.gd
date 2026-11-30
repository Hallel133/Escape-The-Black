extends Node
## Loads the Blender-made models (assets/models/*.glb) and the generated
## textures (assets/textures), and builds the shared materials.
##
## Blender materials named `lib_*` are swapped for the textured materials
## defined here, so every model shares one set of textures.
## Other materials (item paint, glowing eyes...) keep their imported colours.

const MODEL_DIR := "res://assets/models/"
## Real-world (scanned, CC0) PBR texture sets: <name>/diff.jpg, nor.jpg,
## arm.jpg (ambient occlusion, roughness, metal) - tools/assets/fetch_assets.py.
const PBR_DIR := "res://assets/pbr/"
## How many metres one repeat of a scanned set covers (world triplanar).
const PBR_METRES := {"planks": 2.0, "planks_dark": 2.0, "brick_wet": 2.0, "stone_wall": 2.5, "concrete": 2.5,
	"sewer_concrete": 2.5, "tile_dirty": 1.5, "corrugated": 1.5, "thatch": 2.0, "logs": 1.5, "canvas": 1.0,
	"steel_brushed": 0.6, "steel_scratched": 1.2, "steel_worn": 2.0, "painted_metal": 1.5, "green_metal": 1.2,
	"metal_grate": 1.0}
## Metal finishes: the scanned/generated set, a tint (the specular colour of
## the metal: brass is yellow, copper red, blackened steel dark) and how big
## one repeat is. Each has a real metal channel (arm.jpg blue), so the
## flashlight catches every scratch.
const METALS := {
	"lib_steel": ["steel_brushed", Color(1, 1, 1)],
	"lib_steel_dark": ["steel_brushed", Color(0.2, 0.2, 0.21)],
	"lib_brass": ["steel_brushed", Color(1.0, 0.76, 0.4)],
	"lib_copper": ["steel_brushed", Color(0.97, 0.6, 0.44)],
	"lib_steel_worn": ["steel_worn", Color(1, 1, 1)],
	"lib_steel_worn_dark": ["steel_worn", Color(0.45, 0.45, 0.47)],
	"lib_tread": ["steel_scratched", Color(1, 1, 1)],
	"lib_painted_metal": ["painted_metal", Color(1, 1, 1)],
	"lib_green_metal": ["green_metal", Color(1, 1, 1)],
	"lib_iron_rusty": ["rust_metal", Color(1, 1, 1)],
	"lib_iron_grimy": ["rust_metal", Color(0.42, 0.37, 0.32)],
	"lib_grate": ["metal_grate", Color(1, 1, 1)],
}
## Flat metal colours in the Blender models (items, vehicles) and the finish
## that replaces them in the game.
const METAL_FOR := {"steel": "lib_steel", "nail": "lib_steel", "machete_blade": "lib_steel",
	"brass": "lib_brass", "copper": "lib_copper", "torch_metal": "lib_steel_dark",
	"oil_tin": "lib_green_metal", "rusty_iron": "lib_iron_rusty", "crowbar_red": "lib_painted_metal",
	"booster_grey": "lib_steel_worn", "motor_grey": "lib_steel_worn_dark", "heli_dark": "lib_steel_worn_dark",
	"ufo_hull": "lib_steel", "ufo_seam": "lib_steel_dark"}
## Downloaded photo models (Poly Haven, CC0): assets/models/scan/<id>/<id>.gltf,
## one mesh each, standing on its origin (tools/assets/process_models.py).
const SCAN_DIR := "res://assets/models/scan/"
## Game models replaced by scans: name -> [scan id, scale, rotation in
## degrees, how far to sink it into the ground (m)].
const SCAN_FOR := {
	"barrel": ["Barrel_01", 1.25, Vector3.ZERO, 0.0],
	"rock_0": ["boulder_01", 1.45, Vector3.ZERO, 0.25],
	"rock_1": ["rock_moss_set_02", 1.15, Vector3.ZERO, 0.3],
	"rock_2": ["rock_moss_set_01", 1.0, Vector3(0, 90, 0), 0.25],
	"stump_0": ["tree_stump_01", 1.05, Vector3.ZERO, 0.08],
	"fallen_log_0": ["dead_tree_trunk_02", 1.2, Vector3(0, 90, 0), 0.15],
	"log": ["dead_tree_trunk", 0.85, Vector3(0, 90, 0), 0.03],
	"fern_0": ["fern_02", 2.0, Vector3.ZERO, 0.0],
	"flashlight": ["vintage_flashlight", 0.85, Vector3.ZERO, 0.0],
	"campfire": ["stone_fire_pit", 1.15, Vector3.ZERO, 0.0],
	"item_fuel": ["metal_jerrycan", 1.1, Vector3.ZERO, 0.0],
	"item_crowbar": ["crowbar_01", 1.35, Vector3(-90, 0, 0), -0.03],
	"item_hammer": ["cross_pein_hammer", 1.35, Vector3(-90, 0, 0), -0.02],
	"item_machete": ["machete", 0.95, Vector3(0, 0, 90), -0.03],
	"item_lighter": ["vintage_lighter", 1.0, Vector3.ZERO, 0.0],
	"item_oil": ["small_oil_can_01", 1.2, Vector3.ZERO, 0.0],
	"food_banana": ["bananas", 0.5, Vector3.ZERO, 0.0],
}
const TEX_DIR := "res://assets/textures/"
const FOLIAGE_SHADER := preload("res://assets/shaders/foliage.gdshader")
const TERRAIN_SHADER := preload("res://assets/shaders/terrain.gdshader")

var _materials := {}
var _scenes := {}
var _meshes := {}


## The game's title lettering (assets/ui/logo.png, cut out of the key art by
## tools/ui/extract_logo.py), or null if it hasn't been made yet.
func logo() -> Texture2D:
	var path := "res://assets/ui/logo.png"
	return load(path) if ResourceLoader.exists(path) else null


func tex(name: String) -> Texture2D:
	var path := TEX_DIR + name + ".png"
	return load(path) if ResourceLoader.exists(path) else null


## Textured PBR material. `tri` = world triplanar (for code-built walls).
## NIGHTMARE: wood and stone come smeared with old blood.
const NIGHTMARE_TEX := {"planks": "blood_planks", "stone_wall": "blood_stone"}


## A scanned PBR set's map (`diff`, `nor`, `arm`, or `diff_blood`), or null.
func pbr(name: String, map: String) -> Texture2D:
	for ext in [".jpg", ".png"]:
		var path: String = PBR_DIR + name + "/" + map + ext
		if ResourceLoader.exists(path):
			return load(path)
	return null


func has_pbr(name: String) -> bool:
	return pbr(name, "diff") != null


func surface(name: String, tint := Color.WHITE, roughness := 0.9, metallic := 0.0, tri := 0.0, world := true) -> BaseMaterial3D:
	var black := GameState.nightmare() and NIGHTMARE_TEX.has(name)
	var key := "%s/%s/%s/%s/%s/%s/%s" % [name, tint.to_html(), roughness, metallic, tri, world, black]
	if _materials.has(key):
		return _materials[key]
	if has_pbr(name):
		var o := _scanned(name, tint, metallic, tri, world, black)
		_materials[key] = o
		return o
	var m := StandardMaterial3D.new()
	m.albedo_texture = tex(NIGHTMARE_TEX[name] if black else name)
	m.albedo_color = tint
	m.roughness = roughness
	m.metallic = metallic
	var n := tex(name + "_n")
	if n:
		m.normal_enabled = true
		m.normal_texture = n
		m.normal_scale = 1.0
	if tri > 0.0:
		m.uv1_triplanar = true
		m.uv1_world_triplanar = world
		m.uv1_scale = Vector3.ONE * tri
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	_materials[key] = m
	return m


## Material from a scanned set: colour, normal map, and the packed
## occlusion / roughness / metal map (Godot's ORM material reads it as is).
func _scanned(name: String, tint: Color, metallic: float, tri: float, world: bool, black: bool) -> ORMMaterial3D:
	var m := ORMMaterial3D.new()
	var blood := pbr(name, "diff_blood") if black else null
	m.albedo_texture = blood if blood else pbr(name, "diff")
	m.albedo_color = tint
	m.orm_texture = pbr(name, "arm")
	m.roughness = 1.0
	m.metallic = 1.0 if metallic > 0.0 else 0.0
	var n := pbr(name, "nor")
	if n:
		m.normal_enabled = true
		m.normal_texture = n
		m.normal_scale = 1.0
	if tri > 0.0:
		m.uv1_triplanar = true
		m.uv1_world_triplanar = world
		m.uv1_scale = Vector3.ONE / PBR_METRES.get(name, 2.0)
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	return m


func foliage(name: String, sway := 0.06, sway_height := 4.0, tint := Color.WHITE, glow := 0.0) -> ShaderMaterial:
	var key := "foliage/%s/%s/%s" % [name, tint.to_html(), glow]
	if _materials.has(key):
		return _materials[key]
	var m := ShaderMaterial.new()
	m.shader = FOLIAGE_SHADER
	m.set_shader_parameter("albedo_tex", tex(name))
	m.set_shader_parameter("tint", tint)
	m.set_shader_parameter("sway", sway)
	m.set_shader_parameter("sway_height", sway_height)
	m.set_shader_parameter("glow", glow)
	_materials[key] = m
	return m


func terrain() -> ShaderMaterial:
	if _materials.has("terrain"):
		return _materials["terrain"]
	var m := ShaderMaterial.new()
	m.shader = TERRAIN_SHADER
	for pair: Array in [["sand", "sand"], ["grass", "grass"], ["rock", "rock"], ["floor", "forest_floor"]]:
		var layer: String = pair[0]
		var src: String = pair[1]
		if has_pbr(src):
			m.set_shader_parameter(layer + "_tex", pbr(src, "diff"))
			m.set_shader_parameter(layer + "_n", pbr(src, "nor"))
			m.set_shader_parameter(layer + "_arm", pbr(src, "arm"))
		else:
			m.set_shader_parameter(layer + "_tex", tex(src))
			m.set_shader_parameter(layer + "_n", tex(src + "_n"))
	_materials["terrain"] = m
	return m


## Human skin: a tone, faint blotches and pores (generated noise), dirt,
## and light scattering under it (Forward+) so it doesn't look like plastic.
func human_skin(key: String, tone: Color) -> Material:
	var k := "skin/" + key
	if _materials.has(k):
		return _materials[k]
	var m := StandardMaterial3D.new()
	m.albedo_color = tone
	var blotch := NoiseTexture2D.new()
	blotch.width = 256
	blotch.height = 256
	blotch.seamless = true
	var fn := FastNoiseLite.new()
	fn.frequency = 0.03
	fn.fractal_octaves = 4
	blotch.noise = fn
	var ramp := Gradient.new()
	ramp.set_color(0, Color(0.82, 0.76, 0.72))
	ramp.set_color(1, Color(1.0, 0.98, 0.96))
	blotch.color_ramp = ramp
	m.albedo_texture = blotch
	var pores := NoiseTexture2D.new()
	pores.width = 256
	pores.height = 256
	pores.seamless = true
	pores.as_normal_map = true
	pores.bump_strength = 1.5
	var pn := FastNoiseLite.new()
	pn.frequency = 0.25
	pores.noise = pn
	m.normal_enabled = true
	m.normal_texture = pores
	m.normal_scale = 0.25
	m.roughness = 0.62
	m.uv1_scale = Vector3(4, 4, 4)
	if GameState.hq():
		m.subsurf_scatter_enabled = true
		m.subsurf_scatter_strength = 0.35
		m.subsurf_scatter_skin_mode = true
	_materials[k] = m
	return m


## A metal finish (see METALS). `world` false: the texture follows the
## object (items you carry); true: it stays put in the world (structures).
func metal(name: String, world := false) -> Material:
	var e: Array = METALS[name]
	var set_name: String = e[0]
	if has_pbr(set_name):
		return surface(set_name, e[1], 0.4, 1.0, 1.0, world)
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.56, 0.57, 0.58) * e[1]
	m.metallic = 1.0
	m.roughness = 0.4
	return m


## What replaces an imported model material in the game: the shared
## `lib_*` textures, and the real metal finishes for flat metal colours.
func _replacement(m: Material) -> Material:
	if m == null:
		return null
	var n := m.resource_name
	if n.begins_with("lib_"):
		return lib(n)
	var base := n.get_slice(".", 0)
	if METAL_FOR.has(base):
		return metal(METAL_FOR[base])
	return null


## Material used in place of a Blender `lib_*` material.
func lib(name: String) -> Material:
	if METALS.has(name):
		return metal(name)
	match name:
		"lib_bark":
			return surface("bark")
		"lib_dead_bark":
			return surface("dead_bark", Color(0.75, 0.72, 0.7)) if has_pbr("dead_bark") else surface("bark", Color(0.55, 0.52, 0.5))
		"lib_palm_bark":
			return surface("palm_bark", Color(0.62, 0.6, 0.56) if has_pbr("palm_bark") else Color.WHITE)
		"lib_planks":
			return surface("planks", Color.WHITE, 0.85)
		"lib_planks_dark":
			return surface("planks_dark", Color.WHITE, 0.85) if has_pbr("planks_dark") else surface("planks", Color(0.6, 0.55, 0.5), 0.85)
		"lib_rust_metal":
			return surface("rust_metal", Color.WHITE, 0.6, 0.4)
		"lib_rock":
			return surface("rock")
		"lib_obsidian":
			return surface("lichen_rock", Color(0.35, 0.34, 0.38), 0.75) if has_pbr("lichen_rock") else surface("rock", Color(0.16, 0.15, 0.19), 0.75)
		"lib_bone":
			return surface("bone", Color.WHITE, 0.7)
		"lib_skin":
			# Soot, ash and tar: he is nearly as black as the dark he hunts in.
			return surface("ash_skin", Color.WHITE, 0.82) if tex("ash_skin") else surface("skin", Color(0.82, 0.8, 0.78), 0.75)
		"lib_fur":
			return surface("fur", Color(0.26, 0.2, 0.16), 1.0)
		"lib_hair":
			return surface("hair", Color(0.22, 0.18, 0.15), 0.85)
		"lib_club":
			return surface("bark", Color(0.9, 0.64, 0.44), 0.8)
		"lib_leaves":
			return foliage("leaves", 0.08, 9.0)
		"lib_bush_leaves":
			return foliage("bush_leaves", 0.05, 1.5)
		"lib_palm_frond":
			return foliage("palm_frond", 0.12, 9.0)
		"lib_fern":
			return foliage("fern_frond", 0.04, 1.0)
		"lib_grass":
			return foliage("grass_blades", 0.05, 0.7)
		"lib_vines":
			return foliage("vines", 0.1, 3.0)
		"lib_kapok_bark":
			return surface("bark", Color(0.8, 0.78, 0.72))
		"lib_kapok_leaves":
			return foliage("kapok_leaves", 0.06, 14.0)
		"lib_fern_trunk":
			return surface("palm_bark", Color(0.45, 0.35, 0.28))
		"lib_banana_stem":
			return surface("bamboo", Color(0.6, 0.85, 0.5))
		"lib_banana_leaf":
			return foliage("banana_leaf", 0.08, 2.0)
		"lib_bamboo":
			return surface("bamboo", Color.WHITE, 0.6)
		"lib_bamboo_leaves":
			return foliage("leaves", 0.1, 8.0, Color(1.15, 1.2, 0.8))
		"lib_moss":
			return surface("moss", Color.WHITE, 1.0)
		"lib_pale_bark":
			return surface("bark", Color(1.15, 1.12, 1.05) if has_pbr("bark") else Color(1.6, 1.55, 1.45), 0.8)
		"lib_fate_leaves":
			return foliage("fate_leaves", 0.05, 8.0, Color.WHITE, 0.9)
		"lib_sail":
			if not _materials.has("lib_sail"):
				var sail := surface("canvas" if has_pbr("canvas") else "sail", Color.WHITE, 0.95).duplicate() as BaseMaterial3D
				sail.cull_mode = BaseMaterial3D.CULL_DISABLED
				_materials["lib_sail"] = sail
			return _materials["lib_sail"]
		"lib_corrugated":
			return surface("corrugated", Color(0.85, 0.8, 0.75), 0.6, 0.5) if has_pbr("corrugated") else surface("rust_metal", Color.WHITE, 0.6, 0.4)
		"lib_tree_fern":
			return foliage("tree_fern_frond", 0.06, 4.0, Color(0.7, 0.85, 0.55))
		"lib_porcelain":
			# Old glazed porcelain: off-white, glossy, grimy in the hollows.
			if not _materials.has("lib_porcelain"):
				var pm := StandardMaterial3D.new()
				pm.albedo_color = Color(0.8, 0.78, 0.7)
				pm.roughness = 0.18
				pm.clearcoat_enabled = true
				pm.clearcoat = 0.6
				pm.detail_enabled = true
				pm.detail_mask = null
				pm.detail_albedo = pbr("tile_dirty", "diff") if has_pbr("tile_dirty") else null
				pm.detail_blend_mode = BaseMaterial3D.BLEND_MODE_MUL
				pm.uv1_triplanar = true
				pm.uv1_scale = Vector3.ONE * 2.0
				_materials["lib_porcelain"] = pm
			return _materials["lib_porcelain"]
		"lib_thatch":
			return surface("thatch", Color.WHITE, 0.95)
		"lib_planks_grey":
			return surface("planks", Color(0.78, 0.76, 0.72), 0.85)
		"lib_rope":
			return surface("rope", Color.WHITE, 0.95)
		# The survivors' clothes and skin (tools/blender/survivor.py).
		"lib_jacket_leather":
			return surface("leather", Color(0.5, 0.38, 0.3), 0.7)
		"lib_jacket_olive":
			return surface("canvas", Color(0.42, 0.47, 0.28), 0.95)
		"lib_cargo":
			return surface("canvas", Color(0.52, 0.47, 0.37), 0.95)
		"lib_canvas_patch":
			return surface("canvas", Color(0.32, 0.3, 0.26), 0.95)
		"lib_canvas":
			return surface("canvas", Color(0.48, 0.45, 0.36), 0.95)
		"lib_boot":
			return surface("leather", Color(0.26, 0.2, 0.16), 0.6)
		"lib_wool":
			return surface("canvas", Color(0.17, 0.17, 0.16), 1.0)
		"lib_scarf":
			return surface("canvas", Color(0.46, 0.16, 0.12), 1.0)
		"lib_bandage":
			return surface("canvas", Color(0.82, 0.77, 0.65), 1.0)
		"lib_human_skin_a":
			return human_skin("a", Color(0.8, 0.62, 0.52))
		"lib_human_skin_b":
			return human_skin("b", Color(0.43, 0.29, 0.21))
		"lib_planks_fresh":
			return surface("planks", Color(1.35, 1.2, 1.0), 0.8)
		"lib_charred":
			return surface("charred", Color(0.6, 0.6, 0.6), 0.95)
		"lib_embers":
			if not _materials.has("lib_embers"):
				var e := surface("embers", Color.WHITE, 0.9).duplicate() as BaseMaterial3D
				e.emission_enabled = true
				e.emission_texture = tex("embers")
				e.emission = Color(1.0, 0.45, 0.15)
				e.emission_energy_multiplier = 2.2
				_materials["lib_embers"] = e
			return _materials["lib_embers"]
	return null


func has_model(name: String) -> bool:
	return ResourceLoader.exists(MODEL_DIR + name + ".glb") or _scan_of(name) != ""


## The scanned model standing in for `name`, if it was downloaded.
func _scan_of(name: String) -> String:
	if not SCAN_FOR.has(name):
		return ""
	var id: String = SCAN_FOR[name][0]
	return id if ResourceLoader.exists(SCAN_DIR + id + "/" + id + ".gltf") else ""


## A scan by its Poly Haven id (props placed by code).
func scan(id: String) -> Node3D:
	var path := SCAN_DIR + id + "/" + id + ".gltf"
	if not ResourceLoader.exists(path):
		return null
	if not _scenes.has(path):
		_scenes[path] = load(path)
	return (_scenes[path] as PackedScene).instantiate() as Node3D


func scene(name: String) -> PackedScene:
	if not _scenes.has(name):
		_scenes[name] = load(MODEL_DIR + name + ".glb") if ResourceLoader.exists(MODEL_DIR + name + ".glb") else null
	return _scenes[name]


## How a scan is fitted in place of a game model.
func _scan_xform(name: String) -> Transform3D:
	var e: Array = SCAN_FOR[name]
	var r: Vector3 = e[2]
	var b := Basis.from_euler(Vector3(deg_to_rad(r.x), deg_to_rad(r.y), deg_to_rad(r.z))).scaled(Vector3.ONE * float(e[1]))
	return Transform3D(b, Vector3(0, -float(e[3]), 0))


## A new instance of a model with the shared materials applied (or the
## scanned model that replaces it).
func instance(name: String) -> Node3D:
	var id := _scan_of(name)
	if id != "":
		var root := Node3D.new()
		root.name = name
		var m := scan(id)
		m.transform = _scan_xform(name)
		root.add_child(m)
		return root
	var ps := scene(name)
	if ps == null:
		return null
	var root := ps.instantiate() as Node3D
	_apply_lib(root)
	return root


func _apply_lib(node: Node) -> void:
	if node is MeshInstance3D:
		var mi := node as MeshInstance3D
		for i in mi.mesh.get_surface_count():
			var replacement := _replacement(mi.mesh.surface_get_material(i))
			if replacement:
				mi.set_surface_override_material(i, replacement)
	for c in node.get_children():
		_apply_lib(c)


## The first mesh of a model, with shared materials baked into its surfaces.
## Used for MultiMesh scattering (trees, ferns, grass, rocks).
func mesh(name: String) -> Mesh:
	if _meshes.has(name):
		return _meshes[name]
	var id := _scan_of(name)
	if id != "":
		var node := scan(id)
		var smi := _find_mesh(node)
		var baked: Mesh = _baked(smi.mesh, _scan_xform(name) * smi.transform) if smi else null
		node.free()
		_meshes[name] = baked
		return baked
	var ps := scene(name)
	if ps == null:
		return null
	var root := ps.instantiate()
	var mi := _find_mesh(root)
	var result: Mesh = null
	if mi:
		result = mi.mesh.duplicate() as Mesh
		for i in result.get_surface_count():
			var replacement := _replacement(result.surface_get_material(i))
			if replacement:
				result.surface_set_material(i, replacement)
	root.free()
	_meshes[name] = result
	return result


## A copy of `src` with `xf` baked into its vertices (for MultiMesh).
func _baked(src: Mesh, xf: Transform3D) -> ArrayMesh:
	var out := ArrayMesh.new()
	var nb := xf.basis.inverse().transposed()
	for i in src.get_surface_count():
		var arrays := src.surface_get_arrays(i)
		var v: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		for k in v.size():
			v[k] = xf * v[k]
		arrays[Mesh.ARRAY_VERTEX] = v
		if arrays[Mesh.ARRAY_NORMAL] != null:
			var n: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
			for k in n.size():
				n[k] = (nb * n[k]).normalized()
			arrays[Mesh.ARRAY_NORMAL] = n
		if arrays[Mesh.ARRAY_TANGENT] != null:
			var tg: PackedFloat32Array = arrays[Mesh.ARRAY_TANGENT]
			for k in range(0, tg.size(), 4):
				var t := (xf.basis * Vector3(tg[k], tg[k + 1], tg[k + 2])).normalized()
				tg[k] = t.x
				tg[k + 1] = t.y
				tg[k + 2] = t.z
			arrays[Mesh.ARRAY_TANGENT] = tg
		out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		out.surface_set_material(i, src.surface_get_material(i))
	return out


func _find_mesh(node: Node) -> MeshInstance3D:
	if node is MeshInstance3D:
		return node
	for c in node.get_children():
		var r := _find_mesh(c)
		if r:
			return r
	return null
