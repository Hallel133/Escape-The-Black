class_name WebRtcLink
extends Node
## Co-op in the browser. Browsers can't host a server or speak UDP, so two
## browsers find each other through public "introduction" servers and then
## talk directly over WebRTC. The result is a WebRTCMultiplayerPeer: Net
## sets it as the multiplayer peer and all its sync works as over ENet.
##
## Introductions go through several servers at once (SignalBackend): the
## PeerJS cloud and ntfy.sh. The room opens as soon as one of them is
## reachable, the guest calls on every one, and the host answers on the
## one the call arrived through - so one server being down or blocked on
## your network doesn't stop co-op. Each side sends a single message: its
## connection offer (or answer) with all its network candidates bundled.
## Once the direct link is up the servers aren't needed any more.
##
## A room holds up to four: the host has one direct link to each guest (a
## Call each), and Godot relays what guests say to each other. A guest
## picks its own peer id and sends it along as the call's number, so both
## ends give the link the same id. The host keeps listening until the game
## starts.
##
## Page parameters (web): ?signal=peerjs or ?signal=ntfy uses only that
## one; ?signal=ws(s)://host/peerjs uses your own PeerJS-compatible server
## (tools/signaling/server.py).

signal failed(reason: String)
signal status(text: String)

const ID_PREFIX := "escape-the-black-"
## How long candidates are collected before the offer/answer is sent.
const GATHER := 1.5
## A joining player waits this long for the host.
const ANSWER_TIMEOUT := 30.0
## And this long for the direct link once the host has answered.
const LINK_TIMEOUT := 25.0

var peer: WebRTCMultiplayerPeer
var is_host := false
var code := ""
var _my_id := ""
var _host_id := ""
var _backends: Array[SignalBackend] = []
## The links being made or up: the host has one per guest (by their id at
## the introduction servers), a guest just the one to the host.
var _calls := {}
var _wait := 0.0
var _finished := false
var _announced := false
## Host: no more guests (the game has started).
var _closed := false
var _ice: IceConfig


## One link: what has been said so far to set it up.
class Call:
	var conn: WebRTCPeerConnection
	var other := ""            # who, at the introduction servers
	var peer_id := 0           # the guest's peer id; also the call's number
	var via: SignalBackend     # host: the server their call came through
	var sdp := ""
	var cands: Array = []
	var late: Array = []
	var late_t := 0.0
	var gather_t := -1.0
	var sent := false
	var answered := false
	var link_wait := 0.0
	var up := false

	func id() -> String:
		return str(peer_id)

	func connected() -> bool:
		return conn != null and conn.get_connection_state() == WebRTCPeerConnection.STATE_CONNECTED


## A parameter from the page's address (?name=value), web only.
static func page_param(name: String) -> String:
	if not OS.has_feature("web"):
		return ""
	var v = JavaScriptBridge.eval("new URLSearchParams(window.location.search).get('%s') || ''" % name, true)
	return str(v) if v != null else ""


func _make_backends() -> void:
	var choice := page_param("signal")
	if choice == "" or choice == "peerjs":
		_backends.append(PeerJsSignal.new())
	if choice == "" or choice == "ntfy":
		_backends.append(NtfySignal.new())
	if choice.begins_with("ws://") or choice.begins_with("wss://"):
		_backends.append(PeerJsSignal.new(choice))
	for b in _backends:
		add_child(b)
		b.opened.connect(_on_backend_ready.bind(b))
		b.failed.connect(_on_backend_failed.bind(b))
		b.message.connect(_on_message.bind(b))
		b.open(_my_id)


## Opens the room `room_code`. Returns "" or what went wrong.
func host(room_code: String) -> String:
	is_host = true
	code = room_code
	peer = WebRTCMultiplayerPeer.new()
	if peer.create_server() != OK:
		return "Couldn't start the connection."
	_my_id = ID_PREFIX + code
	status.emit("Connecting to the introduction servers...")
	_start()
	return ""


## Joins the room `room_code`.
func join(room_code: String) -> String:
	is_host = false
	code = room_code
	peer = WebRTCMultiplayerPeer.new()
	var my_peer := randi_range(2, 0x7FFFFFFF)
	if peer.create_client(my_peer) != OK:
		return "Couldn't start the connection."
	_my_id = ID_PREFIX + "guest-" + str(randi() % 100000000)
	_host_id = ID_PREFIX + code
	var c := Call.new()
	c.other = _host_id
	c.peer_id = my_peer
	_calls[_host_id] = c
	_wait = ANSWER_TIMEOUT
	status.emit("Connecting to the introduction servers...")
	_start()
	return ""


## Loads the relay servers (turn.json), then starts calling / listening.
func _start() -> void:
	_ice = IceConfig.new()
	add_child(_ice)
	await _ice.fetch()
	if _finished:
		return
	if not is_host:
		_connect_call(_calls[_host_id], 1)
		_calls[_host_id].conn.create_offer()
	_make_backends()


func _connect_call(c: Call, remote_id: int) -> bool:
	c.conn = WebRTCPeerConnection.new()
	c.conn.initialize(_ice.config if _ice else {"iceServers": [IceConfig.STUN]})
	c.conn.session_description_created.connect(_on_description.bind(c))
	c.conn.ice_candidate_created.connect(_on_candidate.bind(c))
	return peer.add_peer(c.conn, remote_id) == OK


func _on_description(type: String, sdp: String, c: Call) -> void:
	c.conn.set_local_description(type, sdp)
	c.sdp = sdp
	# Send it once the candidates are in (relays take a little longer).
	c.gather_t = GATHER + (1.0 if _ice and _ice.relays > 0 else 0.0)


## A network candidate: bundled with the offer/answer, or, if that has gone
## already, sent on its own shortly after (in small batches).
func _on_candidate(media: String, index: int, cand: String, c: Call) -> void:
	(c.late if c.sent else c.cands).append([media, index, cand])


## To the other end of a call (a guest calls on every server).
func _say(c: Call, msg: Dictionary) -> void:
	if is_host:
		c.via.send(c.other, msg)
	else:
		for b: SignalBackend in _backends:
			if b.is_ready:
				b.send(c.other, msg)


func _on_backend_ready(b: SignalBackend) -> void:
	if is_host and not _announced:
		_announced = true
		status.emit("Room open. Waiting for the others...")
	elif not is_host:
		status.emit("Looking for the room...")
		# A server that came up after the offer was ready gets it too.
		var c: Call = _calls[_host_id]
		if c.sent and not c.answered:
			b.send(_host_id, _description(c, "OFFER"))


func _on_backend_failed(_reason: String, _b: SignalBackend) -> void:
	for b in _backends:
		if not b.is_failed:
			return
	if _finished or _closed or _calls.values().any(func(c: Call): return c.connected()):
		return
	_finished = true
	var why := []
	for b in _backends:
		why.append(b.label)
	failed.emit("Can't reach the connection servers (%s). Your network or device may be blocking them - try another network." % ", ".join(why))


func _description(c: Call, type: String) -> Dictionary:
	return {"type": type, "call": c.id(), "sdp": c.sdp, "cands": c.cands}


func _on_message(from: String, msg: Dictionary, via: SignalBackend) -> void:
	var type := str(msg.get("type", ""))
	var call_id := str(msg.get("call", ""))
	if is_host and type == "OFFER":
		_on_offer(from, call_id, msg, via)
		return
	var c: Call = _calls.get(from)
	if c == null or c.id() != call_id:
		return
	if type == "CANDIDATE":
		# A late network candidate (PeerJS sends them one by one).
		_add_cands(c, msg.get("cands", []))
	elif not is_host and type == "ANSWER" and not c.answered:
		c.answered = true
		print("coop: answer via ", via.label)
		status.emit("Host found. Connecting directly...")
		c.conn.set_remote_description("answer", str(msg.get("sdp", "")))
		_add_cands(c, msg.get("cands", []))
		_wait = 0.0
		c.link_wait = LINK_TIMEOUT


## Host: a guest calls. (The same call also comes in through the other
## servers: the first one counts.)
func _on_offer(from: String, call_id: String, msg: Dictionary, via: SignalBackend) -> void:
	var id := call_id.to_int()
	if _closed or _calls.has(from) or _calls.size() >= Net.MAX_PLAYERS - 1 or id < 2 or id > 0x7FFFFFFF or peer.has_peer(id):
		return
	var c := Call.new()
	c.other = from
	c.peer_id = id
	c.via = via
	print("coop: call from %s via %s" % [from, via.label])
	if not _connect_call(c, id):
		return
	_calls[from] = c
	status.emit("Somebody found the room. Connecting directly...")
	c.conn.set_remote_description("offer", str(msg.get("sdp", "")))
	_add_cands(c, msg.get("cands", []))
	c.link_wait = LINK_TIMEOUT


func _add_cands(c: Call, list: Variant) -> void:
	if typeof(list) != TYPE_ARRAY:
		return
	for k: Variant in list:
		if typeof(k) == TYPE_ARRAY and k.size() == 3:
			c.conn.add_ice_candidate(str(k[0]), int(k[1]), str(k[2]))


func _process(delta: float) -> void:
	if _finished:
		return
	for c: Call in _calls.values():
		_run(c, delta)
		if _finished:
			return
	if _wait > 0.0:
		_wait -= delta
		if _wait <= 0.0:
			_finished = true
			failed.emit("No room found with that code. Check the code, and that the room is still open (it holds four, and closes when the game starts).")


func _run(c: Call, delta: float) -> void:
	if c.gather_t > 0.0:
		c.gather_t -= delta
		if c.gather_t <= 0.0 and not c.sent:
			c.sent = true
			_say(c, _description(c, "ANSWER" if is_host else "OFFER"))
	if c.sent and not c.late.is_empty():
		c.late_t -= delta
		if c.late_t <= 0.0:
			c.late_t = 1.0
			_say(c, {"type": "CANDIDATE", "call": c.id(), "cands": c.late.duplicate()})
			c.late.clear()
	if c.connected():
		c.up = true
		c.link_wait = 0.0
		return
	if c.up:
		# They left (or the link broke): their place is free again. The
		# multiplayer peer notices by itself.
		if is_host and not peer.has_peer(c.peer_id):
			_calls.erase(c.other)
		return
	var lost := c.conn != null and c.conn.get_connection_state() == WebRTCPeerConnection.STATE_FAILED
	if c.link_wait > 0.0:
		c.link_wait -= delta
		lost = lost or c.link_wait <= 0.0
	if not lost:
		return
	if is_host:
		# Only this guest: the room stays open for the others.
		_calls.erase(c.other)
		if peer.has_peer(c.peer_id):
			peer.remove_peer(c.peer_id)
		status.emit("Somebody found the room, but couldn't connect directly. If either of you uses a VPN, turn it off and try again.")
		return
	_finished = true
	failed.emit("Found each other, but couldn't connect directly. If either of you uses a VPN (or a browser VPN), turn it off and try again.")


## A guest is in, or the host starts the game: the introduction servers
## aren't needed any more.
func done_signaling() -> void:
	_wait = 0.0
	_closed = true
	for b in _backends:
		b.close()


func close() -> void:
	_finished = true
	for b in _backends:
		b.close()
	if peer:
		peer.close()
	for c: Call in _calls.values():
		c.conn = null  # (its signals hold the call, the call holds it)
	_calls.clear()
