class_name FateTree
extends Interactable
## The one ancient tree with glowing leaves. You may pluck a single leaf per
## game, and whatever it decides happens:
##   escape   - the island lets you go (special ending)
##   doom     - the caveman is suddenly behind you. Final.
##   vision   - you see where the items you still need are
##   gift     - a needed item drops from the branches
##   blessing - the island forgets you: he wanders off, +1 day
##   curse    - the tree screams; he comes, the dark deepens today, and it
##              burns you (-2 hearts)
##   satchel  - the rarest leaf: it weaves itself into a satchel, so you can
##              carry a second item

## [fate, weight]. Tune freely.
const FATES := [
	["escape", 8],
	["doom", 15],
	["vision", 25],
	["gift", 22],
	["blessing", 15],
	["curse", 10],
	["satchel", 5],
]

var used := false
## Debug: next pluck gives this fate instead of a random one.
var forced := ""
var last_fate := ""
var _light: OmniLight3D


func setup() -> FateTree:
	LowPoly.add_box_collision(self, Vector3(2.8, 3.0, 2.8), Vector3(0, 1.5, 0))
	_light = OmniLight3D.new()
	_light.light_color = Color(1.0, 0.55, 0.2)
	_light.light_energy = 1.4
	_light.omni_range = 11.0
	_light.position = Vector3(0, 5.0, 0)
	_light.add_to_group("world_light")
	add_child(_light)
	add_child(_fireflies())
	return self


func _fireflies() -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.amount = 28
	p.lifetime = 6.0
	p.preprocess = 6.0
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	p.emission_sphere_radius = 5.0
	p.position = Vector3(0, 3.5, 0)
	p.gravity = Vector3(0, 0.05, 0)
	p.initial_velocity_min = 0.1
	p.initial_velocity_max = 0.4
	p.direction = Vector3(0, 1, 0)
	p.spread = 180.0
	var quad := QuadMesh.new()
	quad.size = Vector2(0.07, 0.07)
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	m.albedo_color = Color(1.0, 0.8, 0.35)
	m.disable_fog = true
	quad.material = m
	p.mesh = quad
	return p


func get_prompt(_player: Player) -> String:
	if used:
		return "The tree has nothing more for you."
	return "Pluck a glowing leaf (you only get one)"


func interact(_player: Player) -> void:
	if used:
		return
	used = true
	GameState.leaf_taken = true
	GameState.mark_activity(global_position)
	Sfx.play("leaf", 2.0)
	GameState.say("You pluck a single glowing leaf. It is warm, like skin...")
	_light.light_energy = 0.5
	var fate := forced if forced != "" else roll()
	forced = ""
	await get_tree().create_timer(1.6).timeout
	apply_fate(fate)


func roll() -> String:
	var total := 0
	for f in FATES:
		total += int(f[1])
	var r := randi() % total
	for f in FATES:
		r -= int(f[1])
		if r < 0:
			return f[0]
	return "vision"


## Lets the debug panel take another leaf.
func reset_leaf() -> void:
	used = false
	GameState.leaf_taken = false
	_light.light_energy = 1.4


func apply_fate(fate: String) -> void:
	last_fate = fate
	var island := get_tree().get_first_node_in_group("island") as Island
	var player := get_tree().get_first_node_in_group("player") as Player
	var caveman := get_tree().get_first_node_in_group("caveman") as Caveman
	var main := get_tree().get_first_node_in_group("main")
	match fate:
		"escape":
			GameState.say("The leaf flares gold. Far out at sea, a ship's horn answers.")
			Sfx.play("win", -4.0)
			await get_tree().create_timer(2.0).timeout
			GameState.escaped.emit("fate")
		"doom":
			GameState.say("The leaf turns black in your hand...")
			if main:
				main.fate_doom()
		"vision":
			var ids := island.missing_items()
			var n := island.reveal_items(ids, 75.0)
			GameState.say("Visions burn behind your eyes. Follow the light (%d)." % n)
		"gift":
			var ids := island.missing_items()
			var id: String = ids[0] if not ids.is_empty() else "flaregun"
			var dir := (player.global_position - global_position) if player else Vector3.FORWARD
			dir.y = 0
			var at := global_position + dir.normalized() * 2.2
			at.y = island.height_at(at.x, at.z) + 0.05
			island.spawn_pickup(id, at)
			Sfx.play_3d("drop", at)
			GameState.say("Something falls from the branches: %s." % GameState.item_name(id))
		"blessing":
			if caveman and player:
				caveman.reset_to(island.far_waypoint(player.global_position))
			GameState.day = maxi(1, GameState.day - 1)
			if main:
				main.apply_darkness()
			GameState.say("The island forgets you for a while. You feel you have more time. (+1 day)")
		"curse":
			GameState.curse_day = GameState.day
			NoiseBus.emit_noise(global_position, 20.0, "fate")
			Sfx.play("roar", 2.0, 0.7)
			if main:
				main.apply_darkness()
			GameState.say("The tree SCREAMS. Everything on the island heard it - and the dark closes in.")
			GameState.hurt(8, "cursed")
		"satchel":
			GameState.two_hands = true
			Sfx.play("win", -8.0, 1.3)
			var how := "SWAP" if GameState.touch_mode else "Tab"
			GameState.say("The leaf weaves itself into a satchel. You can carry two things now (%s swaps)." % how)
			if player:
				player.pocket_changed.emit(player.pocket)


# --- co-op: one leaf per game, for the two of you -----------------------------

func net_state() -> Dictionary:
	return {"u": used}


func apply_net_state(d: Dictionary) -> void:
	if d.get("u", false) and not used:
		used = true
		_light.light_energy = 0.5
		Sfx.play_3d("leaf", global_position, 0.0)
