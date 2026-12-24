class_name Survival
extends Node
## Hunger and health over time. Hunger drains; an empty stomach growls (he
## can hear it) and then starts to hurt. A full stomach slowly heals.
## Falls hurt by how far you fell: a scratch from a few metres, hearts from
## a roof or a ledge, and from the top of the tower it kills you (see
## fall_damage). At 0 health you faint (main.gd handles that). Health is in
## quarter hearts.

## Seconds from full to empty on Normal (sprinting burns it faster).
const DRAIN_TIME := 600.0
const GROWL_BELOW := 25.0
const STARVE_EVERY := 15.0
const REGEN_ABOVE := 70.0
const REGEN_EVERY := 40.0
## Fall height (m) -> damage (quarter hearts), linear in between. Below the
## first point nothing; beyond the last it is certain death.
const FALL_CURVE := [Vector2(2.0, 0.0), Vector2(3.0, 1.0), Vector2(5.0, 5.0), Vector2(7.0, 11.0),
	Vector2(9.0, 17.0), Vector2(10.5, 21.0)]
## Landing on sand gives a little; landing crouched (bent knees) too.
const SAND_FACTOR := 0.75
const CROUCH_FACTOR := 0.85

var player: Player
var active := true
var _growl_t := 6.0
var _starve_t := STARVE_EVERY
var _regen_t := REGEN_EVERY
var _warned := false


func setup(p: Player) -> Survival:
	player = p
	player.fell.connect(_on_fell)
	return self


func _process(delta: float) -> void:
	if not active or player == null or player.input_locked or player.helpless or player.downed or get_tree().paused:
		return
	var rate := GameState.MAX_HUNGER / DRAIN_TIME * GameState.by_difficulty(0.8, 1.0, 1.25, 1.4)
	if player.sprinting:
		rate *= 1.6
	GameState.hunger = maxf(0.0, GameState.hunger - rate * delta)
	var hunger := GameState.hunger

	if hunger < GROWL_BELOW:
		_growl_t -= delta
		if _growl_t <= 0.0:
			_growl_t = randf_range(16.0, 28.0)
			Sfx.play("growl", -3.0, randf_range(0.85, 1.1))
			NoiseBus.emit_noise(player.global_position, 0.45, "player")
			if not _warned:
				_warned = true
				GameState.say("Your stomach growls. Find something to eat... he can hear it.")
	elif hunger > 40.0:
		_warned = false

	if hunger <= 0.0:
		_starve_t -= delta
		if _starve_t <= 0.0:
			_starve_t = STARVE_EVERY
			GameState.say("You are starving.")
			GameState.hurt(2, "starved")
	else:
		_starve_t = STARVE_EVERY

	if hunger >= REGEN_ABOVE and GameState.health < GameState.MAX_HEALTH:
		_regen_t -= delta
		if _regen_t <= 0.0:
			_regen_t = REGEN_EVERY
			GameState.heal(2)
	else:
		_regen_t = REGEN_EVERY


## Damage (quarter hearts) for a fall of `height` metres onto `surface`.
static func fall_damage(height: float, surface := "grass", crouched := false) -> int:
	if surface == "water":
		return 0
	var d := 0.0
	if height >= FALL_CURVE[-1].x:
		d = 40.0
	elif height > FALL_CURVE[0].x:
		for i in range(1, FALL_CURVE.size()):
			var a: Vector2 = FALL_CURVE[i - 1]
			var b: Vector2 = FALL_CURVE[i]
			if height <= b.x:
				d = lerpf(a.y, b.y, (height - a.x) / (b.x - a.x))
				break
	if surface == "sand":
		d *= SAND_FACTOR
	if crouched:
		d *= CROUCH_FACTOR
	return int(round(d)) if d < 40.0 else 40


## Player.fell fires once per landing: one fall, one hit, by its height.
func _on_fell(height: float, _speed: float) -> void:
	if not active:
		return
	var island := get_tree().get_first_node_in_group("island") as Island
	var surface := island.surface_at(player.global_position) if island else "grass"
	var dmg := fall_damage(height, surface, player.crouching)
	if dmg <= 0:
		return
	NoiseBus.emit_noise(player.global_position, clampf(0.6 + height * 0.1, 0.6, 1.6), "player")
	var hud := get_tree().get_first_node_in_group("hud")
	if dmg >= GameState.health:
		GameState.say("You hit the ground. Something breaks.")
	elif dmg >= 8:
		GameState.say("You smash into the ground. Pain shoots through you.")
		if hud:
			hud.shock(0.5, 0.5)
		Sfx.play("stinger", -8.0, 0.7)
	elif dmg >= 3:
		GameState.say("You land badly.")
	else:
		GameState.say("You land hard.")
	if hud and dmg >= 3:
		hud.flash(Color(0.55, 0.0, 0.0, clampf(dmg / 20.0, 0.2, 0.6)), 0.4)
	GameState.hurt(dmg, "fell", true)
