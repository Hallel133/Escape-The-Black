extends Node
## Co-op for two to four players over the network (no server needed: one
## player hosts, the others join with a code).
##
##  * Hosting opens an ENet server on this computer (UDP port 7777, or the
##    next free one) and asks the router to forward it (UPnP, in the
##    background). The join code packs an IPv4 address and port into ten
##    letters, XXXXX-XXXXX: the LAN code works on the same network, the
##    internet code (when UPnP worked) from anywhere.
##  * Lobby: the host starts the game; both get the same seed and
##    difficulty, build the same world behind the loading screen and start
##    together.
##  * In the game every player moves and acts on their own machine. What
##    they change in the world is sent to the others: each synced object
##    (group "net_sync") has net_state() / apply_net_state(), and anything
##    whose state changed is sent (see _poll). The host runs the caveman and
##    streams him to the clients. Health and hunger stay with each player.
##  * Clients talk to each other through the host (Godot relays it), so
##    every RPC here can go to everyone or to any one of them.
##
## Single player never touches any of this (`active` is false).

signal status_changed(text: String)
## Someone came into the room / left it / changed their clothes.
signal partner_joined
signal partner_left
signal partner_look_changed
signal join_failed(reason: String)
signal game_starting
signal everyone_ready
signal event_received(name: String, args: Array)

const PORT := 7777
const PORT_TRIES := 10
const MAX_PLAYERS := 4
const ALPHABET := "0123456789ABCDEFGHJKMNPQRSTVWXYZ"
## Partner and caveman updates per second.
const POSE_RATE := 20.0
## How often synced objects are checked for changes (seconds).
const POLL := 0.15

var active := false
var is_host := false
var port := PORT
var lan_code := ""
var internet_code := ""
var upnp_status := ""
## The others in the room: peer id -> {"look": what they wear (they send it
## when you connect; see Look), "ready": their world is built, "remote":
## their RemotePlayer in the game}.
var peers := {}
## Any one of them (0 = nobody else here).
var partner_id: int:
	get:
		return peers.keys()[0] if not peers.is_empty() else 0
## How many started the game together (the balance goes by it), and who was
## who: peer ids in order, the host first.
var party := 1
var _order: Array = []
var local_ready := false
var in_game := false
## True while a change from another player is being applied (no echo, no
## second noise for the caveman, no messages).
var applying_remote := false

var main: Node
## ENet and UPnP are not compiled into the browser build: they are only
## touched through ClassDB / untyped variables, so this script still loads
## there (and co-op just isn't offered).
var _peer: MultiplayerPeer
var _upnp: Object
var _upnp_thread: Thread
var _nodes := {}
var _last := {}
var _poll_t := 0.0
var _pose_t := 0.0
var _det_id := 0
var _run_id := 0
var _closing := false
var _link: WebRtcLink


func supported() -> bool:
	if not Portal.coop_allowed():
		return false
	if web():
		return ClassDB.class_exists("WebRTCMultiplayerPeer")
	return ClassDB.class_exists("ENetMultiplayerPeer")


## In the browser co-op goes over WebRTC (two browsers, see WebRtcLink);
## on PC over ENet. The game sync on top is the same.
func web() -> bool:
	return OS.has_feature("web")


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	multiplayer.peer_connected.connect(_on_peer_connected)
	multiplayer.peer_disconnected.connect(_on_peer_disconnected)
	multiplayer.connected_to_server.connect(_on_connected)
	multiplayer.connection_failed.connect(func(): _fail("Couldn't reach the host."))
	multiplayer.server_disconnected.connect(_on_server_gone)


# --- who is here ----------------------------------------------------------------

## Players in the room, you included.
func count() -> int:
	return peers.size() + 1


## Everyone's peer id, the host first. During a game: as it started.
func ids() -> Array:
	if in_game and not _order.is_empty():
		return _order
	var out := peers.keys()
	out.append(my_id())
	out.sort()
	return out


func my_id() -> int:
	return multiplayer.get_unique_id() if active else 1


## A player's place in the party: 0 = the host, then 1, 2, 3 (default: yours).
func slot_of(id := 0) -> int:
	return maxi(0, ids().find(id if id != 0 else my_id()))


## What to call a player: with two of you there is only "your partner".
func name_of(id: int, capital := false) -> String:
	if ids().size() <= 2:
		return "Your partner" if capital else "your partner"
	return "Player %d" % (slot_of(id) + 1)


# --- codes -----------------------------------------------------------------

## Ten letters for an IPv4 address and a port.
static func encode(ip: String, p: int) -> String:
	var parts := ip.split(".")
	if parts.size() != 4:
		return ""
	var n := 0
	for s in parts:
		n = (n << 8) | (int(s) & 255)
	n = (n << 16) | (p & 0xffff)
	var out := ""
	for i in 10:
		out = ALPHABET[n & 31] + out
		n >>= 5
	return out.substr(0, 5) + "-" + out.substr(5)


## Back from a code (or a typed "ip" / "ip:port") to [ip, port]; [] if it
## isn't one.
static func decode(code: String) -> Array:
	var c := code.strip_edges().to_upper()
	if c.count(".") == 3:
		var ip_port := c.split(":")
		return [ip_port[0], int(ip_port[1]) if ip_port.size() > 1 else PORT]
	c = c.replace("-", "").replace(" ", "").replace("O", "0").replace("I", "1").replace("L", "1")
	if c.length() != 10:
		return []
	var n := 0
	for ch in c:
		var v := ALPHABET.find(ch)
		if v == -1:
			return []
		n = (n << 5) | v
	var p := n & 0xffff
	n >>= 16
	var ip := "%d.%d.%d.%d" % [(n >> 24) & 255, (n >> 16) & 255, (n >> 8) & 255, n & 255]
	return [ip, p]


## This computer's address on the local network.
static func lan_ip() -> String:
	var best := ""
	for a in IP.get_local_addresses():
		if a.count(".") != 3 or a.begins_with("127.") or a.begins_with("169.254."):
			continue
		if a.begins_with("192.168.") or a.begins_with("10."):
			return a
		if a.begins_with("172."):
			var second := int(a.split(".")[1])
			if second >= 16 and second <= 31:
				return a
		if best == "":
			best = a
	return best if best != "" else "127.0.0.1"


# --- hosting / joining ---------------------------------------------------------

## Opens a room. Returns "" or what went wrong.
func host(room_code := "") -> String:
	if not supported():
		return "Multiplayer isn't available here."
	leave()
	if web():
		return _web_host(room_code if room_code != "" else _new_room_code())
	_peer = ClassDB.instantiate("ENetMultiplayerPeer")
	var err := ERR_CANT_CREATE
	for i in PORT_TRIES:
		port = PORT + i
		err = _peer.call("create_server", port, MAX_PLAYERS - 1)
		if err == OK:
			break
	if err != OK:
		_peer = null
		return "Couldn't open a port (7777-7786 are all busy)."
	multiplayer.multiplayer_peer = _peer
	active = true
	is_host = true
	lan_code = encode(lan_ip(), port)
	internet_code = ""
	upnp_status = "Opening the router for internet play..."
	status_changed.emit(upnp_status)
	_upnp_thread = Thread.new()
	_upnp_thread.start(_upnp_open.bind(port))
	return ""


func _upnp_open(p: int) -> void:
	var u: Object = ClassDB.instantiate("UPNP") if ClassDB.class_exists("UPNP") else null
	var ext := ""
	var why := ""
	if u == null:
		_upnp_done.call_deferred(null, "", "no UPnP support")
		return
	var ok := 0  # UPNP.UPNP_RESULT_SUCCESS
	var result: int = u.discover(2000, 2, "InternetGatewayDevice")
	if result != ok or u.get_gateway() == null or not u.get_gateway().is_valid_gateway():
		why = "no UPnP router found"
	elif u.add_port_mapping(p, p, "Escape The Black", "UDP", 0) != ok:
		why = "the router refused to forward the port"
	else:
		ext = u.query_external_address()
		if ext == "":
			why = "the router has no public address"
	_upnp_done.call_deferred(u if ext != "" else null, ext, why)


func _upnp_done(u: Object, ext: String, why: String) -> void:
	if _upnp_thread:
		_upnp_thread.wait_to_finish()
		_upnp_thread = null
	if not active or not is_host:
		if u:
			u.delete_port_mapping(port, "UDP")
		return
	_upnp = u
	if ext != "":
		internet_code = encode(ext, port)
		upnp_status = "Internet play is open."
	else:
		upnp_status = "Same network only (%s). For internet play forward UDP port %d to this computer, or use a VPN like ZeroTier / Tailscale." % [why, port]
	status_changed.emit(upnp_status)


## Joins a room by its code (or an IP address). Returns "" or what is wrong.
func join(code: String) -> String:
	if not supported():
		return "Multiplayer isn't available here."
	if web():
		var c := web_code(code)
		if c == "":
			return "That isn't a valid code (6 letters, like ABC-123)."
		leave()
		return _web_join(c)
	var where := decode(code)
	if where.is_empty():
		return "That isn't a valid code."
	leave()
	_peer = ClassDB.instantiate("ENetMultiplayerPeer")
	var err: int = _peer.call("create_client", where[0], where[1])
	if err != OK:
		_peer = null
		return "Couldn't start the connection."
	multiplayer.multiplayer_peer = _peer
	active = true
	is_host = false
	lan_code = code.strip_edges().to_upper()
	status_changed.emit("Connecting to %s..." % lan_code)
	return ""


## Leaves the room (and closes the router port).
func leave() -> void:
	if active:
		Portal.room("")
	_closing = true
	if _link:
		_link.close()
		_link.queue_free()
		_link = null
	if _peer:
		_peer.close()
	multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()
	_peer = null
	if _upnp:
		_upnp.delete_port_mapping(port, "UDP")
		_upnp = null
	active = false
	is_host = false
	peers.clear()
	party = 1
	_order = []
	local_ready = false
	in_game = false
	main = null
	_nodes.clear()
	_last.clear()
	_closing = false


func _exit_tree() -> void:
	if _upnp_thread and _upnp_thread.is_started():
		_upnp_thread.wait_to_finish()
	leave()


func _on_peer_connected(id: int) -> void:
	if peers.has(id):
		return
	print("coop: partner connected (peer %d)" % id)
	peers[id] = {"look": Look.HOST if id == 1 else Look.GUEST, "ready": false, "remote": null}
	Portal.room(lan_code, is_host and count() < MAX_PLAYERS and not in_game)
	_rpc_look.rpc_id(id, Look.mine())
	partner_joined.emit()
	status_changed.emit(room_text())


## The lobby's line about who is here.
func room_text() -> String:
	if not is_host:
		return "Connected (%d of %d players). Waiting for the host to press Start..." % [count(), MAX_PLAYERS]
	if peers.is_empty():
		return "Room open. Waiting for the others..."
	if count() == MAX_PLAYERS:
		return "All %d of you are here. Press Start." % MAX_PLAYERS
	return "%d of up to %d players are here. Press Start, or wait for more." % [count(), MAX_PLAYERS]


## A player's look. It comes from another machine: only known choices get
## through (Look.clean).
@rpc("any_peer", "call_remote", "reliable")
func _rpc_look(d: Dictionary) -> void:
	var from := multiplayer.get_remote_sender_id()
	if peers.has(from):
		peers[from].look = Look.clean(d, peers[from].look)
		partner_look_changed.emit()


func _on_peer_disconnected(id: int) -> void:
	if not peers.has(id):
		return
	print("coop: peer %d left" % id)
	peers.erase(id)
	partner_left.emit()
	# (The host leaving ends the game for everyone: _on_server_gone.)
	if not is_host and id == 1:
		return
	if in_game and main:
		main.call("partner_left", id)
	elif not in_game:
		Portal.room(lan_code, is_host)
		status_changed.emit(room_text())


func _on_connected() -> void:
	if _link:
		_link.done_signaling()
	status_changed.emit(room_text())


func _on_server_gone() -> void:
	var was_playing := in_game
	leave()
	partner_left.emit()
	if was_playing:
		GameState.say("The host left the game.")
		get_tree().paused = false
		get_tree().change_scene_to_file("res://scenes/menu.tscn")


func _fail(reason: String) -> void:
	print("coop: failed: ", reason)
	leave()
	join_failed.emit(reason)


## The ping to another player (ms), or -1 if this machine can't tell (the
## others are reached through the host).
func ping(id := 0) -> int:
	if id == 0:
		id = 1 if not is_host else partner_id
	if _peer == null or not peers.has(id) or web() or (not is_host and id != 1):
		return -1
	var p: Object = _peer.call("get_peer", id)
	var rtt := ClassDB.class_get_integer_constant("ENetPacketPeer", "PEER_ROUND_TRIP_TIME")
	return int(p.call("get_statistic", rtt)) if p else -1


# --- the browser: WebRTC rooms ----------------------------------------------------

## A new room code for the web: six characters, shown as ABC-DEF.
func _new_room_code() -> String:
	var c := ""
	for i in 6:
		c += ALPHABET[randi() % ALPHABET.length()]
	return c


## A typed web code back to its six characters ("" if it isn't one).
static func web_code(typed: String) -> String:
	var c := typed.strip_edges().to_upper().replace("-", "").replace(" ", "").replace("O", "0").replace("I", "1").replace("L", "1")
	if c.length() != 6:
		return ""
	for ch in c:
		if ALPHABET.find(ch) == -1:
			return ""
	return c


static func show_code(c: String) -> String:
	return c.substr(0, 3) + "-" + c.substr(3) if c.length() == 6 else c


func _web_host(code: String) -> String:
	_link = WebRtcLink.new()
	add_child(_link)
	_link.failed.connect(_fail)
	_link.status.connect(func(t: String): status_changed.emit(t))
	var err := _link.host(code)
	if err != "":
		_link.queue_free()
		_link = null
		return err
	_peer = _link.peer
	multiplayer.multiplayer_peer = _peer
	active = true
	is_host = true
	lan_code = show_code(code)
	internet_code = ""
	upnp_status = "Works from anywhere: your friends open the game in their browser and type the code."
	print("coop: hosting room ", lan_code)
	Portal.room(lan_code, true)
	return ""


func _web_join(code: String) -> String:
	_link = WebRtcLink.new()
	add_child(_link)
	_link.failed.connect(_fail)
	_link.status.connect(func(t: String): status_changed.emit(t))
	var err := _link.join(code)
	if err != "":
		_link.queue_free()
		_link = null
		return err
	_peer = _link.peer
	multiplayer.multiplayer_peer = _peer
	active = true
	is_host = false
	lan_code = show_code(code)
	status_changed.emit("Looking for room %s..." % lan_code)
	print("coop: joining room ", lan_code)
	Portal.room(lan_code)
	return ""


## Test hook (web): ?coop=host&code=XXXXXX opens that room and starts the
## game as soon as the others are in (&party=3: two more); ?coop=join&code=
## XXXXXX joins it.
var _hook_done := false


func run_page_hook() -> void:
	if not web() or _hook_done:
		return
	_hook_done = true
	var mode := WebRtcLink.page_param("coop")
	var c := web_code(WebRtcLink.page_param("code"))
	if mode == "" or c == "":
		return
	print("coop: page hook ", mode, " ", c)
	if mode == "host":
		var err := host(c)
		if err != "":
			print("coop: ", err)
			return
		var want := clampi(int(WebRtcLink.page_param("party")), 2, MAX_PLAYERS)
		partner_joined.connect(func():
			if count() == want:
				await get_tree().create_timer(1.0).timeout
				start_game())
	else:
		var err := join(c)
		if err != "":
			print("coop: ", err)


# --- lobby -----------------------------------------------------------------------

## The host wants the last run's island again (the lobby's switch).
var same_island := false


## Host: start the game for everyone (same world, same difficulty). The
## room closes: nobody can come in half way.
func start_game() -> void:
	if not is_host or peers.is_empty():
		return
	GameState.new_game()
	if same_island:
		# Back to the island of the run that was cut off (its sewer map and
		# chalk are still in the save, see SewerMarks); once.
		var d := SewerMarks.saved()
		if not d.is_empty() and int(d["difficulty"]) == GameState.difficulty:
			GameState.run_seed = int(d["seed"])
		same_island = false
	in_game = false
	var order := ids()
	if _peer:
		_peer.refuse_new_connections = true
	Portal.room(lan_code)
	_rpc_start.rpc(GameState.run_seed, GameState.difficulty, order)
	_begin(GameState.run_seed, GameState.difficulty, order)


@rpc("authority", "call_remote", "reliable")
func _rpc_start(seed_value: int, diff: int, order: Array) -> void:
	_begin(seed_value, diff, order)


func _begin(seed_value: int, diff: int, order: Array) -> void:
	_order = order
	party = order.size()
	GameState.difficulty = diff
	GameState.new_game()
	GameState.run_seed = seed_value
	GameState.skip_intro = true
	local_ready = false
	main = null
	for id: int in peers:
		peers[id].ready = false
		peers[id].remote = null
	in_game = true
	if _link:
		_link.done_signaling()
	print("coop: game starting (seed %d, %d players)" % [seed_value, party])
	_det_id = 0
	_run_id = 0
	game_starting.emit()
	get_tree().paused = false
	get_tree().change_scene_to_file("res://scenes/loading.tscn")


## Behind the loading screen: the world is built here. Waits (awaitable)
## until everyone else's is too.
func ready_to_play() -> void:
	local_ready = true
	_rpc_ready.rpc()
	while active and peers.values().any(func(p: Dictionary): return not p.ready):
		await get_tree().process_frame
	everyone_ready.emit()


@rpc("any_peer", "call_remote", "reliable")
func _rpc_ready() -> void:
	var from := multiplayer.get_remote_sender_id()
	if peers.has(from):
		peers[from].ready = true


# --- the game: objects ---------------------------------------------------------------

## Called by main once the world is built: numbers every synced object in
## tree order (the same on both machines: the world comes from the seed).
func attach(game: Node) -> void:
	main = game
	_nodes.clear()
	_last.clear()
	var k := 0
	for n in game.find_children("*", "", true, false):
		if n.has_method("net_state") and not n.has_meta("net_id"):
			_track(n, "s%d" % k)
			k += 1
	_track(GameState, "gs")


## An id for a new synced object: deterministic spawns (daily food, both
## machines do the same) or runtime ones (made by this player only).
func next_id(deterministic: bool) -> String:
	if deterministic:
		_det_id += 1
		return "d%d" % _det_id
	_run_id += 1
	return "p%d_%d" % [multiplayer.get_unique_id(), _run_id]


## Starts syncing a node created after attach().
func track(n: Node, id: String) -> void:
	if active and main:
		_track(n, id)


func _track(n: Node, id: String) -> void:
	n.set_meta("net_id", id)
	_nodes[id] = n
	_last[id] = n.net_state() if n.has_method("net_state") else {}
	if n != GameState:
		n.tree_exiting.connect(_on_node_gone.bind(id, n), CONNECT_ONE_SHOT)


func node(id: String) -> Node:
	var n: Node = _nodes.get(id)
	return n if is_instance_valid(n) else null


func id_of(n: Node) -> String:
	return str(n.get_meta("net_id", "")) if n else ""


func _on_node_gone(id: String, n: Node) -> void:
	_nodes.erase(id)
	_last.erase(id)
	if not in_game or applying_remote or _closing or peers.is_empty():
		return
	if is_instance_valid(n) and n.is_queued_for_deletion():
		_rpc_gone.rpc(id)


@rpc("any_peer", "call_remote", "reliable")
func _rpc_gone(id: String) -> void:
	var n := node(id)
	_nodes.erase(id)
	_last.erase(id)
	if n:
		applying_remote = true
		n.queue_free()
		applying_remote = false


## A pickup made by this player (dropped, out of a crate): the others get
## the same one.
func spawned_pickup(id: String, item: String, pos: Vector3) -> void:
	if active and in_game and not peers.is_empty():
		_rpc_spawn.rpc(id, item, pos)


@rpc("any_peer", "call_remote", "reliable")
func _rpc_spawn(id: String, item: String, pos: Vector3) -> void:
	if main == null or node(id):
		return
	applying_remote = true
	main.island.spawn_pickup(item, pos, id)
	applying_remote = false


@rpc("any_peer", "call_remote", "reliable")
func _rpc_state(id: String, st: Dictionary) -> void:
	var n := node(id)
	if n == null:
		return
	_last[id] = st
	applying_remote = true
	n.apply_net_state(st)
	applying_remote = false


## Sends what changed.
func _poll() -> void:
	for id: String in _nodes.keys():
		var n := node(id)
		if n == null:
			continue
		var st: Dictionary = n.net_state()
		if st.hash() != (_last.get(id, {}) as Dictionary).hash():
			_last[id] = st
			_rpc_state.rpc(id, st)


# --- the game: players, caveman, events ---------------------------------------------------

func _process(delta: float) -> void:
	if not active or not in_game or main == null or peers.is_empty():
		return
	_poll_t -= delta
	if _poll_t <= 0.0:
		_poll_t = POLL
		_poll()
	_pose_t -= delta
	if _pose_t <= 0.0:
		_pose_t = 1.0 / POSE_RATE
		if main.player:
			_rpc_pose.rpc(main.player.net_pose())
		if is_host and main.caveman:
			_rpc_caveman.rpc(main.caveman.net_snapshot())


@rpc("any_peer", "call_remote", "unreliable_ordered")
func _rpc_pose(d: Dictionary) -> void:
	var from := multiplayer.get_remote_sender_id()
	var remote: Node3D = peers[from].remote if peers.has(from) else null
	if is_instance_valid(remote):
		remote.push_pose(d)
		_poses += 1
		if _poses == 1 or _poses % 200 == 0:
			print("coop: partner pose %d at %s" % [_poses, str(d.get("p", Vector3.ZERO))])


var _poses := 0
var _snapshots := 0


@rpc("authority", "call_remote", "unreliable_ordered")
func _rpc_caveman(d: Dictionary) -> void:
	if main and main.caveman:
		main.caveman.apply_net_snapshot(d)
		_snapshots += 1
		if _snapshots == 1 or _snapshots % 200 == 0:
			print("coop: caveman snapshot %d" % _snapshots)


## A noise the client made: the caveman lives on the host.
func noise(pos: Vector3, loudness: float, source: String) -> void:
	if active and in_game and not is_host and not applying_remote:
		_rpc_noise.rpc_id(1, pos, loudness, source)


@rpc("any_peer", "call_remote", "reliable")
func _rpc_noise(pos: Vector3, loudness: float, source: String) -> void:
	applying_remote = false
	NoiseBus.noise_made.emit(pos, loudness, source)


## Something happened that the others have to act on (downed, a day lost,
## escaped, chalk...).
func send(event: String, args: Array = []) -> void:
	if Portal.tame() and event in ["chalk", "chalk_end", "chalk_all"]:
		return
	if active and in_game and not peers.is_empty():
		_rpc_event.rpc(event, args)


## The same for one player only (caught, revived), or for the host (1).
func send_to(id: int, event: String, args: Array = []) -> void:
	if active and in_game and peers.has(id):
		_rpc_event.rpc_id(id, event, args)


@rpc("any_peer", "call_remote", "reliable")
func _rpc_event(event: String, args: Array) -> void:
	event_received.emit(event, args)
	if main:
		main.call("net_event", event, args, multiplayer.get_remote_sender_id())
