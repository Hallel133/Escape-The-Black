class_name FlareShot
extends Node3D
## A fired flare. It flies through the world in a shallow arc (a little
## gravity) and checks every physics step with a ray from where it was to
## where it is going, so it can't skip through anything. Where it hits it
## bursts (light, sparks, smoke, a pop), and a hit on the caveman stuns him
## once. The spent flare keeps burning where it landed for a few seconds.

signal hit(collider: Object, at: Vector3)

const SPEED := 38.0
const GRAVITY := 7.0
const MAX_TIME := 2.2
const BURN_TIME := 6.0
const MASK := GameState.L_WORLD | GameState.L_HERMIT | GameState.L_DOOR | GameState.L_ROOF

var velocity := Vector3.ZERO
var exclude: Array[RID] = []
var done := false
var _t := 0.0
var _light: OmniLight3D
var _core: MeshInstance3D
var _trail: CPUParticles3D


func launch(from: Vector3, dir: Vector3, skip: Array[RID]) -> FlareShot:
	global_position = from
	velocity = dir.normalized() * SPEED
	exclude = skip
	_core = LowPoly.mesh(self, LowPoly.sphere(0.07, 8, 6), Color(1.0, 0.35, 0.1), Vector3.ZERO, Vector3.ZERO, 9.0)
	_light = OmniLight3D.new()
	_light.light_color = Color(1.0, 0.3, 0.12)
	_light.light_energy = 4.0
	_light.omni_range = 10.0
	add_child(_light)
	_trail = _sparks(40, 0.6, 0.5, Color(1.0, 0.6, 0.25), false)
	add_child(_trail)
	_trail.emitting = true
	return self


func _physics_process(delta: float) -> void:
	if done:
		return
	_t += delta
	var from := global_position
	velocity.y -= GRAVITY * delta
	var to := from + velocity * delta
	var q := PhysicsRayQueryParameters3D.create(from, to, MASK)
	q.exclude = exclude
	var res := get_world_3d().direct_space_state.intersect_ray(q)
	if not res.is_empty():
		global_position = res.position
		_impact(res.collider, res.position, res.normal)
		return
	global_position = to
	_light.light_energy = 3.5 + randf() * 1.5
	if _t > MAX_TIME:
		_impact(null, global_position, Vector3.UP)


func _impact(collider: Object, at: Vector3, normal: Vector3) -> void:
	done = true
	_trail.emitting = false
	_core.visible = false
	if collider is Caveman:
		(collider as Caveman).stun(velocity)
	else:
		GameState.say("Missed. The flare bursts against the %s." % ("ground" if normal.y > 0.6 else "trees"))
		# Close enough to sting: he flinches from the burst.
		var cm := get_tree().get_first_node_in_group("caveman") as Caveman
		if cm and cm.global_position.distance_to(at) < 3.5:
			cm.flinch()
	hit.emit(collider, at)
	Sfx.play_3d("flare_pop", at, 4.0, randf_range(0.9, 1.1), 90.0)
	NoiseBus.emit_noise(at, 1.0, "flare")
	# The burst: a flash of red light, a spray of sparks and a puff of smoke.
	var burst := Node3D.new()
	get_parent().add_child(burst)
	burst.global_position = at + normal * 0.15
	var flash := OmniLight3D.new()
	flash.light_color = Color(1.0, 0.4, 0.15)
	flash.light_energy = 14.0
	flash.omni_range = 16.0
	burst.add_child(flash)
	var sparks := _sparks(70, 1.1, 1.0, Color(1.0, 0.7, 0.3), true)
	burst.add_child(sparks)
	sparks.emitting = true
	var smoke := _smoke()
	burst.add_child(smoke)
	smoke.emitting = true
	var tw := burst.create_tween()
	tw.tween_property(flash, "light_energy", 0.0, 0.7).set_ease(Tween.EASE_OUT)
	tw.tween_interval(2.5)
	tw.tween_callback(burst.queue_free)
	# The spent flare lies there burning, then gutters out.
	if collider is Caveman:
		var fade := create_tween()
		fade.tween_property(_light, "light_energy", 0.0, 0.5)
		fade.tween_callback(queue_free)
		return
	_core.visible = true
	_core.scale = Vector3(0.8, 0.8, 2.2)
	_core.look_at_from_position(global_position, global_position + Vector3(velocity.x, 0, velocity.z) + Vector3(0.01, 0, 0), Vector3.UP)
	global_position = at + normal * 0.06
	_trail.amount = 16
	_trail.emitting = true
	var burn := create_tween()
	burn.tween_method(func(e: float): _light.light_energy = e * (0.85 + randf() * 0.3), 3.0, 0.0, BURN_TIME).set_ease(Tween.EASE_IN)
	burn.tween_callback(queue_free)


func _sparks(amount: int, life: float, speed: float, color: Color, one_shot: bool) -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.amount = amount
	p.lifetime = life
	p.one_shot = one_shot
	p.explosiveness = 0.95 if one_shot else 0.0
	p.local_coords = false
	p.emitting = false
	p.direction = Vector3.UP
	p.spread = 180.0 if one_shot else 35.0
	p.initial_velocity_min = 2.0 * speed
	p.initial_velocity_max = 7.0 * speed
	p.gravity = Vector3(0, -6.0, 0)
	p.damping_min = 1.0
	p.damping_max = 2.0
	var ramp := Gradient.new()
	ramp.set_color(0, Color(color.r, color.g, color.b, 1.0))
	ramp.set_color(1, Color(1.0, 0.15, 0.05, 0.0))
	p.color_ramp = ramp
	var mesh := QuadMesh.new()
	mesh.size = Vector2(0.06, 0.06)
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.vertex_color_use_as_albedo = true
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.albedo_texture = Campfire._soft_dot()
	m.albedo_color = Color(2.5, 1.8, 1.2)
	mesh.material = m
	p.mesh = mesh
	return p


func _smoke() -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.amount = 14
	p.lifetime = 2.2
	p.one_shot = true
	p.explosiveness = 0.8
	p.local_coords = false
	p.emitting = false
	p.direction = Vector3.UP
	p.spread = 70.0
	p.initial_velocity_min = 0.6
	p.initial_velocity_max = 1.6
	p.gravity = Vector3(0, 0.5, 0)
	var curve := Curve.new()
	curve.add_point(Vector2(0.0, 0.4))
	curve.add_point(Vector2(1.0, 1.0))
	p.scale_amount_curve = curve
	var ramp := Gradient.new()
	ramp.set_color(0, Color(0.6, 0.35, 0.3, 0.45))
	ramp.set_color(1, Color(0.3, 0.3, 0.3, 0.0))
	p.color_ramp = ramp
	var mesh := QuadMesh.new()
	mesh.size = Vector2(1.0, 1.0)
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.vertex_color_use_as_albedo = true
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.albedo_texture = Campfire._soft_dot()
	m.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	mesh.material = m
	p.mesh = mesh
	return p
