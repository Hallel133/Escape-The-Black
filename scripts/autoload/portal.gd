extends Node
## The game portals (CrazyGames, Poki): their SDK (ads, "playing now"
## events, mute, friends) and the rules their builds follow. Every other
## build has kind "" and nothing here does anything.
##
## A portal build is made by tools/portals/build.sh: it sets the export
## feature `crazygames` or `poki` and puts tools/portals/bridge.js in the
## page, which turns both SDKs into one small object, window.etb.

## An ad (or the wait for one) is over; `shown`: the player saw it through.
signal ad_over(shown: bool)
## CrazyGames: the player accepted a friend's invitation to this room.
signal invited(code: String)

const CRAZY := "crazygames"
const POKI := "poki"
## No answer from the SDK within this many seconds: play on.
const AD_TIMEOUT := 20.0
## Smallest text on a portal: 11 px once a 1280x720 screen is shown at 800x450.
const MIN_FONT := 18

var kind := ""
## A room to join as soon as the menu opens (CrazyGames invitation).
var invite := ""
## CrazyGames "play with friends": open a room straight away.
var instant_room := false
## An ad is on (or asked for): the game holds still.
var in_ad := false

var _js: JavaScriptObject
var _cb: JavaScriptObject
var _ad_t := 0.0
var _ad_started := false
var _muted := false
var _playing := false
var _touched := false
var _offered := false
var _loaded := false
## An ad that came after we stopped waiting for it.
var _late := false
var _test_cb: JavaScriptObject
var _cover: CanvasLayer
var _cover_text: Label
var _clicked := false


func _enter_tree() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	for k: String in [CRAZY, POKI]:
		if OS.has_feature(k) or OS.get_cmdline_user_args().has("--portal=" + k):
			kind = k
	if kind == "":
		set_process(false)
		set_process_input(false)
		return
	get_tree().node_added.connect(_bigger_text)
	if OS.has_feature("web"):
		_js = JavaScriptBridge.get_interface("etb")
	if _js:
		_cb = JavaScriptBridge.create_callback(_from_page)
		_js.listen(_cb)
		_muted = str(_js.info("mute")) == "1"
		invite = str(_js.info("invite"))
		instant_room = str(_js.info("instant")) == "1"
		if OS.has_feature("portal_test"):
			# Only in the test build of tools/portals/build.sh (TEST=1).
			_test_cb = JavaScriptBridge.create_callback(_test)
			JavaScriptBridge.get_interface("window").etbTest = _test_cb


func active() -> bool:
	return kind != ""


## Poki's pages may only talk to servers Poki approved, so no co-op there.
func coop_allowed() -> bool:
	return kind != POKI


## Portals are for ages 12-13 and up: no blood, no bodies. Drawings aren't
## sent to the partner either (that would need moderation).
func tame() -> bool:
	return kind != ""


## A phone or tablet, as the portal sees it (a laptop with a touchscreen is
## not one). `fallback` when there is no portal to ask.
func touch(fallback: bool) -> bool:
	var device := str(_js.info("device")) if _js else ""
	return fallback if device == "" else device != "desktop"


## The menu is up: loading is over.
func loaded() -> void:
	if _js and not _loaded:
		_loaded = true
		print("%s: menu ready" % kind)
		_js.loaded()


func new_run() -> void:
	_offered = false


## The player got off the island.
func won() -> void:
	if _js:
		_js.won()


## The co-op room this player is in ("" = none), and whether a friend can join.
func room(code: String, open := false) -> void:
	if _js and kind == CRAZY:
		_js.room(code, open)


# --- ads ---------------------------------------------------------------------------

## A natural break (a day lost, a new run): the portal may show an ad.
## Await it; it comes back at once when there is none.
func ad_break() -> void:
	if kind == "" or in_ad:
		return
	await _ad("midgame")


## Resuming from the pause menu (Poki asks for its breaks there too).
func resume_break() -> void:
	if kind == POKI:
		await ad_break()


## Whether an ad for a reward can be offered: once a run, and only while
## the portal shows ads at all.
func can_offer() -> bool:
	return _js != null and not _offered and str(_js.info("reward")) == "1"


## The player chose to watch an ad for a reward. True: they earned it.
func reward() -> bool:
	return await _ad("rewarded")


## The offer was made (it isn't made twice in a run).
func offered() -> void:
	_offered = true


func was_offered() -> bool:
	return _offered


func _ad(what: String) -> bool:
	if _js == null:
		return false
	var tree := get_tree()
	var was_paused := tree.paused
	var mouse := Input.mouse_mode
	_set_playing(false)
	in_ad = true
	_ad_started = false
	_ad_t = 0.0
	tree.paused = true
	_show_cover("")
	_js.ad(what)
	var shown: bool = await ad_over
	if _ad_started and mouse == Input.MOUSE_MODE_CAPTURED:
		# The browser only gives the mouse back after a click.
		_show_cover("Click to continue")
		_clicked = false
		while not _clicked:
			await tree.process_frame
	if mouse == Input.MOUSE_MODE_CAPTURED:
		Input.mouse_mode = mouse
	in_ad = false
	_cover.visible = false
	tree.paused = was_paused
	_apply_mute()
	return shown


func _show_cover(text: String) -> void:
	if _cover == null:
		_cover = CanvasLayer.new()
		_cover.layer = 120
		add_child(_cover)
		var r := ColorRect.new()
		r.color = Color(0, 0, 0, 1)
		r.set_anchors_preset(Control.PRESET_FULL_RECT)
		_cover.add_child(r)
		_cover_text = Label.new()
		_cover_text.set_anchors_preset(Control.PRESET_FULL_RECT)
		_cover_text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_cover_text.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		_cover_text.add_theme_font_size_override("font_size", 28)
		r.add_child(_cover_text)
	_cover_text.text = text
	_cover.visible = true


## What the page says: [event, value].
func _from_page(args: Array) -> void:
	var value := str(args[1]) if args.size() > 1 else ""
	match str(args[0]):
		"mute":
			_muted = value == "1"
			_apply_mute()
		"ad_started":
			if in_ad:
				_ad_started = true
				Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
				_apply_mute()
			elif not get_tree().paused:
				_late = true
				get_tree().paused = true
				_apply_mute()
		"ad_over":
			if in_ad:
				ad_over.emit(value == "1")
			elif _late:
				_late = false
				get_tree().paused = false
				_apply_mute()
		"join":
			invite = value
			invited.emit(value)


## tools/portals/check.js loses days with this.
func _test(args: Array) -> void:
	var main := get_tree().get_first_node_in_group("main")
	if main == null:
		return
	if str(args[0]) == "last_day":
		GameState.day = GameState.MAX_DAYS
	main._on_caught()


func _apply_mute() -> void:
	AudioServer.set_bus_mute(0, _muted or (in_ad and _ad_started) or _late)


# --- playing or not ----------------------------------------------------------------

func _input(event: InputEvent) -> void:
	if event is InputEventKey or event is InputEventMouse or event is InputEventScreenTouch:
		_touched = true
	if event is InputEventMouseButton and event.pressed:
		_clicked = true
	if in_ad:
		get_viewport().set_input_as_handled()


func _process(delta: float) -> void:
	if in_ad and not _ad_started:
		_ad_t += delta
		if _ad_t > AD_TIMEOUT:
			ad_over.emit(false)
	var main := get_tree().get_first_node_in_group("main")
	var on: bool = main != null and not in_ad and main.in_play()
	if not on:
		_touched = _touched and _playing
		_set_playing(false)
	elif _playing or _touched:
		# It starts with the player's first move, not by itself.
		_set_playing(true)


func _set_playing(on: bool) -> void:
	if on == _playing:
		return
	_playing = on
	_touched = false
	if _js:
		_js.playing(on)


func _bigger_text(n: Node) -> void:
	if n is Label or n is Button or n is LineEdit:
		n.ready.connect(func():
			if n.get_theme_font_size("font_size") < MIN_FONT:
				n.add_theme_font_size_override("font_size", MIN_FONT), CONNECT_ONE_SHOT)
