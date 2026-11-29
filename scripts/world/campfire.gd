class_name Campfire
extends Node3D
## A burning campfire: the charred-log model, crossed flame quads (fire
## shader), rising sparks, a column of smoke, a flickering light and a
## crackling sound. Used by the caveman's hut and the game-over scene.

const FIRE_SHADER := preload("res://assets/shaders/fire.gdshader")

var light: OmniLight3D
var base_energy := 1.8
var _t := randf() * 10.0


## `cold`: burnt out (NIGHTMARE): charred logs and a thread of smoke, no light.
func setup(size := 1.0, sound := true, cold := false) -> Campfire:
	var model := Assets.instance("campfire")
	if model:
		model.scale = Vector3.ONE * size
		add_child(model)
	if cold:
		add_child(_smoke(size * 0.6))
		return self
	# Flames: three crossed quads plus a small bright core.
	for i in 4:
		var core := i == 3
		var quad := QuadMesh.new()
		quad.size = Vector2(0.5, 0.75) * size if core else Vector2(0.95, 1.35) * size
		var mi := MeshInstance3D.new()
		mi.mesh = quad
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var m := ShaderMaterial.new()
		m.shader = FIRE_SHADER
		m.set_shader_parameter("noise_tex", Assets.tex("flame_noise"))
		m.set_shader_parameter("seed", i * 0.31)
		m.set_shader_parameter("intensity", 3.2 if core else 2.2)
		mi.material_override = m
		mi.position = Vector3(0, quad.size.y * 0.5 + 0.08 * size, 0)
		mi.rotation.y = i * PI / 3.0
		add_child(mi)
	add_child(_sparks(size))
	add_child(_smoke(size))
	light = OmniLight3D.new()
	light.light_color = Color(1.0, 0.45, 0.16)
	light.omni_range = 10.0 * size
	light.position = Vector3(0, 0.9 * size, 0)
	light.shadow_enabled = false
	add_child(light)
	if sound:
		var loop := Sfx.make_loop("fire", self, -4.0)
		loop.play()
	return self


func _process(delta: float) -> void:
	_t += delta
	if light:
		light.light_energy = base_energy * (0.8 + 0.12 * sin(_t * 13.0) + 0.08 * sin(_t * 31.0 + 1.3) + 0.05 * sin(_t * 4.7))


func _sparks(size: float) -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.amount = 26
	p.lifetime = 1.8
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	p.emission_sphere_radius = 0.25 * size
	p.position = Vector3(0, 0.35 * size, 0)
	p.direction = Vector3.UP
	p.spread = 22.0
	p.initial_velocity_min = 0.9
	p.initial_velocity_max = 2.4
	p.gravity = Vector3(0, 0.4, 0)
	p.damping_min = 0.3
	p.damping_max = 0.8
	p.scale_amount_min = 0.5
	p.scale_amount_max = 1.2
	var ramp := Gradient.new()
	ramp.set_color(0, Color(1.0, 0.8, 0.4, 1.0))
	ramp.set_color(1, Color(1.0, 0.25, 0.02, 0.0))
	p.color_ramp = ramp
	var mesh := QuadMesh.new()
	mesh.size = Vector2(0.035, 0.035)
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.vertex_color_use_as_albedo = true
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.albedo_color = Color(2.0, 1.6, 1.2)
	mesh.material = m
	p.mesh = mesh
	return p


func _smoke(size: float) -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.amount = 12
	p.lifetime = 4.5
	p.position = Vector3(0, 1.1 * size, 0)
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	p.emission_sphere_radius = 0.15 * size
	p.direction = Vector3.UP
	p.spread = 12.0
	p.initial_velocity_min = 0.5
	p.initial_velocity_max = 0.9
	p.gravity = Vector3(0.15, 0.1, 0.0)
	p.angle_min = 0.0
	p.angle_max = 360.0
	p.angular_velocity_min = -20.0
	p.angular_velocity_max = 20.0
	var curve := Curve.new()
	curve.add_point(Vector2(0.0, 0.35))
	curve.add_point(Vector2(1.0, 1.0))
	p.scale_amount_curve = curve
	var ramp := Gradient.new()
	ramp.set_color(0, Color(0.25, 0.23, 0.22, 0.0))
	ramp.add_point(0.2, Color(0.22, 0.2, 0.19, 0.28))
	ramp.set_color(ramp.get_point_count() - 1, Color(0.2, 0.2, 0.2, 0.0))
	p.color_ramp = ramp
	var mesh := QuadMesh.new()
	mesh.size = Vector2(1.1, 1.1) * size
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.vertex_color_use_as_albedo = true
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.albedo_texture = _soft_dot()
	m.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	mesh.material = m
	p.mesh = mesh
	return p


static func _soft_dot() -> Texture2D:
	var g := Gradient.new()
	g.set_color(0, Color(1, 1, 1, 1))
	g.set_color(1, Color(1, 1, 1, 0))
	var t := GradientTexture2D.new()
	t.gradient = g
	t.fill = GradientTexture2D.FILL_RADIAL
	t.fill_from = Vector2(0.5, 0.5)
	t.fill_to = Vector2(1.0, 0.5)
	t.width = 64
	t.height = 64
	return t
