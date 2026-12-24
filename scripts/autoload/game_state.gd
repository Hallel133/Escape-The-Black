extends Node
## Global game state: current day, difficulty, escape progress and input setup.

signal progress_changed
signal message(text: String)
signal escaped(ending: String)
signal debug_unlocked
signal health_changed(value: int, change: int)
signal hunger_changed(value: float)
signal fainted(reason: String)

const MAX_DAYS := 5
## Health is counted in quarter hearts: 20 = five full hearts.
const MAX_HEALTH := 20
const MAX_HUNGER := 100.0

# Physics layers (bit values).
const L_WORLD := 1
const L_PLAYER := 2
const L_HERMIT := 4
const L_INTERACT := 8
const L_DOOR := 16
## Roofs: solid for the player and the caveman, but left out of the navmesh
## bake (it only reads L_WORLD), so the rooms under them stay walkable.
const L_ROOF := 32
## Ragdoll bodies (collide with the world only, not each other).
const L_RAGDOLL := 64

enum Difficulty { EASY, NORMAL, HARD, NIGHTMARE }
const DIFFICULTY_NAMES := ["Easy", "Normal", "Hard", "NIGHTMARE"]

const ITEMS := {
	"planks": "Wooden Planks",
	"hammer": "Hammer",
	"fuel": "Fuel Can",
	"battery": "Car Battery",
	"wire": "Copper Wire",
	"booster": "Signal Booster",
	"crystal": "Strange Crystal",
	"key": "Rusty Key",
	"crowbar": "Crowbar",
	"flaregun": "Flare Gun",
	"nails": "Box of Nails",
	"sparkplug": "Spark Plug",
	"fuse": "Radio Fuse",
	"idol": "Bone Idol",
	"machete": "Machete",
	"rope": "Rope",
	"tarp": "Canvas Tarp",
	"lens": "Lighthouse Lens",
	"oil": "Lamp Oil",
	"lighter": "Lighter",
	"bamboo": "Bamboo Poles",
	"cells": "Batteries",
	"sewer_key": "Sewer Key",
	"chalk": "Chalk",
}

## The five ways off the island. Each step needs one item at the route's
## station (or at `at`, e.g. the booster goes on the antenna tower).
## `count` > 1: the same item several times. `keep`: the item is a tool.
## `act`: the animation the player does for it (see PlayerActions).
const ROUTES := {
	"boat": {"name": "BOAT", "steps": [
		{"flag": "boat_planks", "item": "planks", "label": "planks", "act": "place"},
		{"flag": "boat_nails", "item": "nails", "label": "nails", "act": "place"},
		{"flag": "boat_hull", "item": "hammer", "label": "nailed", "keep": true, "noise": 1.4, "act": "hammer"},
		{"flag": "boat_plug", "item": "sparkplug", "label": "spark plug", "act": "insert"},
		{"flag": "boat_fuel", "item": "fuel", "label": "fuel", "act": "pour"},
	]},
	"radio": {"name": "RADIO", "steps": [
		{"flag": "radio_battery", "item": "battery", "label": "battery", "act": "insert"},
		{"flag": "radio_wire", "item": "wire", "label": "wire", "act": "insert"},
		{"flag": "radio_fuse", "item": "fuse", "label": "fuse", "act": "insert"},
		{"flag": "radio_booster", "item": "booster", "label": "booster", "at": "tower", "act": "insert"},
	]},
	"ritual": {"name": "RITUAL", "steps": [
		{"flag": "crystals", "item": "crystal", "label": "crystals", "count": 3, "act": "place"},
		{"flag": "ritual_idol", "item": "idol", "label": "idol", "act": "place"},
	]},
	"raft": {"name": "RAFT", "steps": [
		{"flag": "raft_bamboo", "item": "bamboo", "label": "bamboo", "count": 4, "act": "place"},
		{"flag": "raft_rope", "item": "rope", "label": "rope", "act": "place"},
		{"flag": "raft_tarp", "item": "tarp", "label": "sail", "act": "place"},
	]},
	"beacon": {"name": "LIGHTHOUSE", "steps": [
		{"flag": "beacon_lens", "item": "lens", "label": "lens", "act": "place"},
		{"flag": "beacon_oil", "item": "oil", "label": "oil", "act": "pour"},
		{"flag": "beacon_lit", "item": "lighter", "label": "lit", "keep": true, "noise": 0.3, "act": "light"},
	]},
}

var difficulty: int = Difficulty.NORMAL
var day := 1
var run_seed := 0
var progress := {}
## Where the player last did something meaningful. The Caveman sets traps near it.
var last_activity_pos := Vector3.ZERO
var touch_mode := false
## Cleared by tests and the debug panel to skip the opening cutscene.
var skip_intro := false
## The fate tree gives one leaf per game.
var leaf_taken := false
## Day on which the fate tree's curse deepens the dark (0 = no curse).
var curse_day := 0
## The rarest fate leaf turns into a satchel: you can carry a second item.
var two_hands := false
## Quarter hearts left (0 = you faint).
var health := MAX_HEALTH
## 100 = full, 0 = starving (you start losing health).
var hunger := MAX_HUNGER

# --- debug (unlocked with the Konami code) ---------------------------------
const KONAMI := [KEY_UP, KEY_UP, KEY_DOWN, KEY_DOWN, KEY_LEFT, KEY_RIGHT, KEY_LEFT, KEY_RIGHT, KEY_B, KEY_A]
var debug_enabled := false
var debug_panel_open := false
var debug := {
	"god": false,
	"freeze": false,
	"noclip": false,
	"fast": false,
	"fullbright": false,
	"show_items": false,
}
var _konami_i := 0
var _touch_start := {}


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	touch_mode = DisplayServer.is_touchscreen_available() or OS.has_feature("mobile")
	touch_mode = Portal.touch(touch_mode)
	_setup_input()
	new_game()


func new_game() -> void:
	Portal.new_run()
	day = 1
	run_seed = randi()
	last_activity_pos = Vector3.ZERO
	leaf_taken = false
	curse_day = 0
	two_hands = false
	health = MAX_HEALTH
	hunger = MAX_HUNGER
	progress = {}
	for route: String in ROUTES:
		for st: Dictionary in ROUTES[route].steps:
			progress[st.flag] = 0 if st.get("count", 1) > 1 else false
	progress_changed.emit()


func set_progress(key: String, value) -> void:
	progress[key] = value
	progress_changed.emit()


## Takes `amount` quarter hearts. At 0 you faint (see main.gd).
## Non-lethal damage (falls) never takes the last quarter heart.
func hurt(amount: int, reason := "", lethal := true) -> void:
	if amount <= 0 or health <= 0 or debug.god:
		return
	var floor_hp := 0 if lethal else 1
	var new_health := maxi(floor_hp, health - amount)
	if new_health == health:
		return
	var change := new_health - health
	health = new_health
	health_changed.emit(health, change)
	if health == 0:
		fainted.emit(reason)


func heal(amount: int) -> void:
	if amount <= 0 or health >= MAX_HEALTH:
		return
	var before := health
	health = mini(MAX_HEALTH, health + amount)
	health_changed.emit(health, health - before)


func set_health(value: int) -> void:
	var before := health
	health = clampi(value, 0, MAX_HEALTH)
	health_changed.emit(health, health - before)


func set_hunger(value: float) -> void:
	hunger = clampf(value, 0.0, MAX_HUNGER)
	hunger_changed.emit(hunger)


func feed(amount: float) -> void:
	set_hunger(hunger + amount)


func step_done(st: Dictionary) -> bool:
	var v = progress.get(st.flag, false)
	return int(v) >= int(st.count) if st.get("count", 1) > 1 else bool(v)


## The first unfinished step of a route ({} when the route is ready).
func next_step(route: String) -> Dictionary:
	for st: Dictionary in ROUTES[route].steps:
		if not step_done(st):
			return st
	return {}


func route_ready(route: String) -> bool:
	return next_step(route).is_empty()


## [done, total] counting every item a route needs.
func route_count(route: String) -> Array:
	var done := 0
	var total := 0
	for st: Dictionary in ROUTES[route].steps:
		var n: int = st.get("count", 1)
		total += n
		done += mini(n, int(progress[st.flag])) if n > 1 else (1 if progress[st.flag] else 0)
	return [done, total]


## Items still needed for a route, in order (repeats for counted steps).
func route_missing(route: String) -> Array:
	var out := []
	for st: Dictionary in ROUTES[route].steps:
		if st.get("keep", false) and step_done(st):
			continue
		var n: int = st.get("count", 1)
		var have: int = (int(progress[st.flag]) if n > 1 else (1 if progress[st.flag] else 0))
		for i in n - have:
			out.append(st.item)
	return out


## Marks a whole route as ready (debug).
func complete_route(route: String) -> void:
	for st: Dictionary in ROUTES[route].steps:
		progress[st.flag] = st.count if st.get("count", 1) > 1 else true
	progress_changed.emit()


func item_name(id: String) -> String:
	return ITEMS.get(id, id.capitalize())


## True on the Forward+ renderer (desktop): volumetric fog, SSAO, SSR and
## the other heavy effects are only switched on then. The web and phone
## builds use the Compatibility renderer, which has none of them.
func hq() -> bool:
	return RenderingServer.get_current_rendering_method() == "forward_plus"


## Picks the value for the current difficulty. Nightmare uses `nightmare`
## when given, otherwise the Hard value.
func by_difficulty(easy: float, normal: float, hard: float, nightmare := NAN) -> float:
	match difficulty:
		Difficulty.EASY:
			return easy
		Difficulty.HARD:
			return hard
		Difficulty.NIGHTMARE:
			return hard if is_nan(nightmare) else nightmare
	return normal


## EASY and NORMAL: the sewer can be mapped and marked with chalk (SewerMap,
## Chalk). HARD and NIGHTMARE leave you to find your own way.
func sewer_aids() -> bool:
	return difficulty <= Difficulty.NORMAL


## How many started this run together (1 = alone, up to 4). A bigger party
## has more hands and more eyes, so the island pushes back harder: see
## Caveman (speed, hearing, sight, stun), Island (food, batteries, traps).
func party() -> int:
	return Net.party if Net.in_game else 1


## How far the party is over two (0, 1 or 2): two is what co-op was
## balanced for.
func crowd() -> int:
	return maxi(0, party() - 2)


## NIGHTMARE: pitch black (the flashlight is the only light and it eats
## batteries), merciless, and he is faster and shrugs off flares quicker.
func nightmare() -> bool:
	return difficulty == Difficulty.NIGHTMARE


## 0.0 on the first day, 1.0 on the last. The island gets darker every day.
func darkness() -> float:
	var d := clampf(float(day - 1) / float(MAX_DAYS - 1), 0.0, 1.0)
	if curse_day == day:
		d = minf(1.0, d + 0.4)
	return d


func say(text: String) -> void:
	if Net.applying_remote:
		return
	message.emit(text)


func mark_activity(pos: Vector3) -> void:
	last_activity_pos = pos


# --- Konami code: up up down down left right left right B A -------------------
# On touch screens: swipe up, up, down, down, left, right, left, right, then tap twice.

func _input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		_konami_step(event.physical_keycode)
	elif event is InputEventScreenTouch:
		if event.pressed:
			_touch_start[event.index] = event.position
		elif _touch_start.has(event.index):
			var d: Vector2 = event.position - _touch_start[event.index]
			_touch_start.erase(event.index)
			_konami_step(_touch_code(d))


func _touch_code(d: Vector2) -> int:
	if d.length() < 40.0:
		# A tap stands for B or A, whichever comes next.
		var expected: int = KONAMI[_konami_i]
		return expected if expected == KEY_B or expected == KEY_A else KEY_NONE
	if absf(d.x) > absf(d.y):
		return KEY_RIGHT if d.x > 0 else KEY_LEFT
	return KEY_DOWN if d.y > 0 else KEY_UP


func _konami_step(code: int) -> void:
	if code == KONAMI[_konami_i]:
		_konami_i += 1
		if _konami_i == KONAMI.size():
			_konami_i = 0
			unlock_debug()
	else:
		_konami_i = 1 if code == KONAMI[0] else 0


func unlock_debug() -> void:
	if debug_enabled or Portal.active():
		return
	debug_enabled = true
	Sfx.play("fix", -4.0, 1.5)
	say("DEBUG MODE UNLOCKED - press F1 (or DBG) to open it")
	debug_unlocked.emit()


func _setup_input() -> void:
	_add_keys("move_forward", [KEY_W, KEY_UP])
	_add_keys("move_back", [KEY_S, KEY_DOWN])
	_add_keys("move_left", [KEY_A, KEY_LEFT])
	_add_keys("move_right", [KEY_D, KEY_RIGHT])
	_add_keys("interact", [KEY_E])
	_add_keys("drop", [KEY_G, KEY_Q])
	_add_keys("swap", [KEY_TAB, KEY_X])
	_add_keys("jump", [KEY_SPACE])
	_add_keys("flashlight", [KEY_F])
	_add_keys("crouch", [KEY_CTRL, KEY_C])
	_add_keys("sprint", [KEY_SHIFT])
	_add_keys("pause", [KEY_ESCAPE, KEY_P])
	_add_keys("chalk", [KEY_1, KEY_R])
	_add_keys("chalk_draw", [])  # touch only: a finger draws or looks around
	_add_keys("map", [KEY_M])
	_add_keys("debug_toggle", [KEY_F1, KEY_QUOTELEFT])
	# Click to interact on desktop. On touch screens taps are emulated as
	# clicks, so there the on-screen USE button is used instead.
	if not touch_mode:
		var click := InputEventMouseButton.new()
		click.button_index = MOUSE_BUTTON_LEFT
		InputMap.action_add_event("interact", click)


func _add_keys(action: String, keys: Array) -> void:
	if not InputMap.has_action(action):
		InputMap.add_action(action)
	for k in keys:
		var ev := InputEventKey.new()
		ev.physical_keycode = k
		InputMap.action_add_event(action, ev)


# --- co-op: the shared part of the game (health and hunger stay yours) --------

func net_state() -> Dictionary:
	return {"pr": progress.duplicate(), "d": day, "lt": leaf_taken, "cd": curse_day}


func apply_net_state(d: Dictionary) -> void:
	var dark_changed: bool = int(d.get("cd", curse_day)) != curse_day
	progress = (d.get("pr", progress) as Dictionary).duplicate()
	day = int(d.get("d", day))
	leaf_taken = d.get("lt", leaf_taken)
	curse_day = int(d.get("cd", curse_day))
	progress_changed.emit()
	get_tree().call_group("stations", "_refresh")
	if dark_changed:
		var m := get_tree().get_first_node_in_group("main")
		if m:
			m.apply_darkness()
