class_name Survival
extends Node
## Hunger and health over time. Hunger drains; an empty stomach growls (he
## can hear it) and then starts to hurt. A full stomach slowly heals.
## A hard landing costs a quarter heart (never more, and it can't kill you).
## At 0 health you faint (main.gd handles that). Health is in quarter hearts.

## Seconds from full to empty on Normal (sprinting burns it faster).
const DRAIN_TIME := 600.0
const GROWL_BELOW := 25.0
const STARVE_EVERY := 15.0
const REGEN_ABOVE := 70.0
const REGEN_EVERY := 40.0
## Landing speed (m/s) that hurts: the same hard landing that knocks you down.
const FALL_SAFE := Player.HARD_LANDING
## Damage for one hard landing: a quarter heart.
const FALL_DAMAGE := 1

var player: Player
var active := true
var _growl_t := 6.0
var _starve_t := STARVE_EVERY
var _regen_t := REGEN_EVERY
var _warned := false


func setup(p: Player) -> Survival:
	player = p
	player.landed.connect(_on_landed)
	return self


func _process(delta: float) -> void:
	if not active or player == null or player.input_locked or get_tree().paused:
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


## Player.landed fires once per landing, so one fall is one quarter heart.
func _on_landed(speed: float) -> void:
	if speed <= FALL_SAFE or not active:
		return
	NoiseBus.emit_noise(player.global_position, 0.8, "player")
	GameState.say("You land hard.")
	GameState.hurt(FALL_DAMAGE, "fell", false)
