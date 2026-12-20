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
var _conn: WebRTCPeerConnection
var _partner_id := ""
var _reply_via: SignalBackend
var _call_id := ""
var _answered := false
var _local := {}           # {"type", "sdp"}
var _cands: Array = []
var _gather_t := -1.0
var _sent_local := false
var _wait := 0.0
var _link_wait := 0.0
var _finished := false
var _announced := false
var _ice: IceConfig
var _late: Array = []
var _late_t := 0.0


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
	if peer.create_client(2) != OK:
		return "Couldn't start the connection."
	_my_id = ID_PREFIX + "guest-" + str(randi() % 100000000)
	_host_id = ID_PREFIX + code
	_call_id = str(randi())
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
		_conn = _new_connection(1)
		_conn.create_offer()
	_make_backends()


func _new_connection(peer_id: int) -> WebRTCPeerConnection:
	var c := WebRTCPeerConnection.new()
	c.initialize(_ice.config if _ice else {"iceServers": [IceConfig.STUN]})
	c.session_description_created.connect(_on_description.bind(c))
	c.ice_candidate_created.connect(_on_candidate)
	peer.add_peer(c, peer_id)
	return c


func _on_description(type: String, sdp: String, c: WebRTCPeerConnection) -> void:
	c.set_local_description(type, sdp)
	_local = {"type": type, "sdp": sdp}
	# Send it once the candidates are in (relays take a little longer).
	_gather_t = GATHER + (1.0 if _ice and _ice.relays > 0 else 0.0)


## A network candidate: bundled with the offer/answer, or, if that has gone
## already, sent on its own shortly after (in small batches).
func _on_candidate(media: String, index: int, cand: String) -> void:
	if _sent_local:
		_late.append([media, index, cand])
	else:
		_cands.append([media, index, cand])


func _flush_late() -> void:
	if _late.is_empty():
		return
	var msg := {"type": "CANDIDATE", "call": _call_id, "cands": _late.duplicate()}
	_late.clear()
	if is_host:
		if _reply_via:
			_reply_via.send(_partner_id, msg)
	else:
		for b in _ready_backends():
			b.send(_host_id, msg)


func _ready_backends() -> Array:
	return _backends.filter(func(b: SignalBackend): return b.is_ready)


func _on_backend_ready(b: SignalBackend) -> void:
	if is_host and not _announced:
		_announced = true
		status.emit("Room open. Waiting for your partner...")
	elif not is_host:
		status.emit("Looking for the room...")
		# A server that came up after the offer was ready gets it too.
		if _sent_local:
			b.send(_host_id, _offer_message())


func _on_backend_failed(_reason: String, _b: SignalBackend) -> void:
	for b in _backends:
		if not b.is_failed:
			return
	if _finished or _connected():
		return
	_finished = true
	var why := []
	for b in _backends:
		why.append(b.label)
	failed.emit("Can't reach the connection servers (%s). Your network or device may be blocking them - try another network." % ", ".join(why))


func _offer_message() -> Dictionary:
	return {"type": "OFFER", "call": _call_id, "sdp": _local.get("sdp", ""), "cands": _cands}


func _on_message(from: String, msg: Dictionary, via: SignalBackend) -> void:
	var type := str(msg.get("type", ""))
	if is_host and type == "OFFER":
		if _partner_id != "" and (from != _partner_id or str(msg.get("call", "")) != _call_id):
			return  # a second guest, or the same offer through another server
		if _partner_id == from:
			return
		_partner_id = from
		_call_id = str(msg.get("call", ""))
		_reply_via = via
		print("coop: call from %s via %s" % [from, via.label])
		status.emit("Your partner found the room. Connecting directly...")
		_conn = _new_connection(2)
		_conn.set_remote_description("offer", str(msg.get("sdp", "")))
		_add_cands(msg.get("cands", []))
		_link_wait = LINK_TIMEOUT
	elif type == "CANDIDATE":
		# A late network candidate (PeerJS sends them one by one).
		if _conn and str(msg.get("call", "")) == _call_id and (from == _partner_id or from == _host_id):
			_add_cands(msg.get("cands", []))
	elif not is_host and type == "ANSWER" and from == _host_id and str(msg.get("call", "")) == _call_id:
		if _answered:
			return
		_answered = true
		print("coop: answer via ", via.label)
		status.emit("Host found. Connecting directly...")
		_conn.set_remote_description("answer", str(msg.get("sdp", "")))
		_add_cands(msg.get("cands", []))
		_wait = 0.0
		_link_wait = LINK_TIMEOUT


func _add_cands(list) -> void:
	if typeof(list) != TYPE_ARRAY:
		return
	for c in list:
		if typeof(c) == TYPE_ARRAY and c.size() == 3:
			_conn.add_ice_candidate(str(c[0]), int(c[1]), str(c[2]))


func _connected() -> bool:
	return _conn != null and _conn.get_connection_state() == WebRTCPeerConnection.STATE_CONNECTED


func _process(delta: float) -> void:
	if _finished:
		return
	if _gather_t > 0.0:
		_gather_t -= delta
		if _gather_t <= 0.0 and not _sent_local:
			_sent_local = true
			if is_host:
				_reply_via.send(_partner_id, {"type": "ANSWER", "call": _call_id, "sdp": _local.get("sdp", ""), "cands": _cands})
			else:
				for b in _ready_backends():
					b.send(_host_id, _offer_message())
	if _sent_local and not _late.is_empty():
		_late_t -= delta
		if _late_t <= 0.0:
			_late_t = 1.0
			_flush_late()
	if _connected():
		return
	if _conn and _conn.get_connection_state() == WebRTCPeerConnection.STATE_FAILED:
		_finished = true
		failed.emit("Found each other, but couldn't connect directly. If either of you uses a VPN (or a browser VPN), turn it off and try again.")
		return
	if _wait > 0.0:
		_wait -= delta
		if _wait <= 0.0:
			_finished = true
			failed.emit("No room found with that code. Check the code, and that the host's room is still open.")
			return
	if _link_wait > 0.0:
		_link_wait -= delta
		if _link_wait <= 0.0:
			_finished = true
			failed.emit("Found each other, but couldn't connect directly. If either of you uses a VPN (or a browser VPN), turn it off and try again.")


## The direct link is up: the introduction servers aren't needed any more.
func done_signaling() -> void:
	_wait = 0.0
	_link_wait = 0.0
	for b in _backends:
		b.close()


func close() -> void:
	_finished = true
	for b in _backends:
		b.close()
	if peer:
		peer.close()
