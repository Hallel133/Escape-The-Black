extends Node
## Loads the Blender-made models (assets/models/*.glb) and the generated
## textures (assets/textures), and builds the shared materials.
##
## Blender materials named `lib_*` are swapped for the textured materials
## defined here, so every model shares one set of textures.
## Other materials (item paint, glowing eyes...) keep their imported colours.

const MODEL_DIR := "res://assets/models/"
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


func surface(name: String, tint := Color.WHITE, roughness := 0.9, metallic := 0.0, tri := 0.0, world := true) -> StandardMaterial3D:
	var black := GameState.nightmare() and NIGHTMARE_TEX.has(name)
	var key := "%s/%s/%s/%s/%s/%s/%s" % [name, tint.to_html(), roughness, metallic, tri, world, black]
	if _materials.has(key):
		return _materials[key]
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
	for layer in ["sand", "grass", "rock"]:
		m.set_shader_parameter(layer + "_tex", tex(layer))
		m.set_shader_parameter(layer + "_n", tex(layer + "_n"))
	m.set_shader_parameter("floor_tex", tex("forest_floor"))
	m.set_shader_parameter("floor_n", tex("forest_floor_n"))
	_materials["terrain"] = m
	return m


## Material used in place of a Blender `lib_*` material.
func lib(name: String) -> Material:
	match name:
		"lib_bark":
			return surface("bark")
		"lib_dead_bark":
			return surface("bark", Color(0.55, 0.52, 0.5))
		"lib_palm_bark":
			return surface("palm_bark")
		"lib_planks":
			return surface("planks", Color.WHITE, 0.85)
		"lib_planks_dark":
			return surface("planks", Color(0.6, 0.55, 0.5), 0.85)
		"lib_rust_metal":
			return surface("rust_metal", Color.WHITE, 0.6, 0.4)
		"lib_rock":
			return surface("rock")
		"lib_obsidian":
			return surface("rock", Color(0.16, 0.15, 0.19), 0.75)
		"lib_bone":
			return surface("bone", Color.WHITE, 0.7)
		"lib_skin":
			return surface("skin", Color(0.82, 0.8, 0.78), 0.75)
		"lib_fur":
			return surface("fur", Color(0.62, 0.44, 0.3), 1.0)
		"lib_hair":
			return surface("hair", Color(0.8, 0.58, 0.4), 0.8)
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
		"lib_tree_fern":
			return foliage("tree_fern_frond", 0.06, 4.0)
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
			return surface("bark", Color(1.6, 1.55, 1.45), 0.8)
		"lib_fate_leaves":
			return foliage("fate_leaves", 0.05, 8.0, Color.WHITE, 0.9)
		"lib_sail":
			if not _materials.has("lib_sail"):
				var sail := surface("sail", Color.WHITE, 0.95).duplicate() as StandardMaterial3D
				sail.cull_mode = BaseMaterial3D.CULL_DISABLED
				_materials["lib_sail"] = sail
			return _materials["lib_sail"]
		"lib_thatch":
			return surface("thatch", Color.WHITE, 0.95)
		"lib_planks_grey":
			return surface("planks", Color(0.78, 0.76, 0.72), 0.85)
		"lib_rope":
			return surface("rope", Color.WHITE, 0.95)
		"lib_planks_fresh":
			return surface("planks", Color(1.35, 1.2, 1.0), 0.8)
		"lib_charred":
			return surface("charred", Color.WHITE, 0.95)
		"lib_embers":
			if not _materials.has("lib_embers"):
				var e := surface("embers", Color.WHITE, 0.9).duplicate() as StandardMaterial3D
				e.emission_enabled = true
				e.emission_texture = tex("embers")
				e.emission = Color(1.0, 0.45, 0.15)
				e.emission_energy_multiplier = 2.2
				_materials["lib_embers"] = e
			return _materials["lib_embers"]
	return null


func has_model(name: String) -> bool:
	return ResourceLoader.exists(MODEL_DIR + name + ".glb")


func scene(name: String) -> PackedScene:
	if not _scenes.has(name):
		_scenes[name] = load(MODEL_DIR + name + ".glb") if has_model(name) else null
	return _scenes[name]


## A new instance of a model with the shared materials applied.
func instance(name: String) -> Node3D:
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
			var m := mi.mesh.surface_get_material(i)
			if m and m.resource_name.begins_with("lib_"):
				var replacement := lib(m.resource_name)
				if replacement:
					mi.set_surface_override_material(i, replacement)
	for c in node.get_children():
		_apply_lib(c)


## The first mesh of a model, with shared materials baked into its surfaces.
## Used for MultiMesh scattering (trees, ferns, grass, rocks).
func mesh(name: String) -> Mesh:
	if _meshes.has(name):
		return _meshes[name]
	var ps := scene(name)
	if ps == null:
		return null
	var root := ps.instantiate()
	var mi := _find_mesh(root)
	var result: Mesh = null
	if mi:
		result = mi.mesh.duplicate() as Mesh
		for i in result.get_surface_count():
			var m := result.surface_get_material(i)
			if m and m.resource_name.begins_with("lib_"):
				var replacement := lib(m.resource_name)
				if replacement:
					result.surface_set_material(i, replacement)
	root.free()
	_meshes[name] = result
	return result


func _find_mesh(node: Node) -> MeshInstance3D:
	if node is MeshInstance3D:
		return node
	for c in node.get_children():
		var r := _find_mesh(c)
		if r:
			return r
	return null
