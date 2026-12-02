class_name WebRtcLink
extends Node
## Co-op in the browser. Browsers can't host a server or speak UDP, so two
## browsers meet through a public "introduction" server (PeerJS signaling,
## wss://0.peerjs.com by default) and then talk directly over WebRTC.
##
## The signaling server only passes three kinds of short messages between
## the two players while they connect (OFFER, ANSWER, CANDIDATE); once the
## WebRTC link is up it is closed, and the game runs peer to peer. The
## result is a WebRTCMultiplayerPeer: Net sets it as the multiplayer peer
## and all its sync works exactly as over ENet.
##
## Another server speaking the same protocol (tools/signaling/server.py)
## can be used with the page parameter ?signal=wss://your.host/peerjs.

signal failed(reason: String)
signal status(text: String)

const DEFAULT_SIGNAL := "wss://0.peerjs.com/peerjs?key=peerjs"
const ID_PREFIX := "escape-the-black-"
const ICE := {"iceServers": [{"urls": ["stun:stun.l.google.com:19302", "stun:stun1.l.google.com:19302"]}]}
## Seconds a joining player waits for the host to answer.
const ANSWER_TIMEOUT := 20.0
const HEARTBEAT := 5.0

var peer: WebRTCMultiplayerPeer
var is_host := false
var code := ""
var _ws := WebSocketPeer.new()
var _my_id := ""
var _host_id := ""
var _partner_sig_id := ""
var _conn: WebRTCPeerConnection
var _open := false
var _closed := false
var _beat := 0.0
var _wait := 0.0
var _queue: Array = []  # messages waiting for the server's OPEN


## The signaling server to use (the default, or ?signal= on the page).
static func signal_url() -> String:
	var custom := page_param("signal")
	return custom if custom != "" else DEFAULT_SIGNAL


## A parameter from the page's address (?name=value), web only.
static func page_param(name: String) -> String:
	if not OS.has_feature("web"):
		return ""
	var v = JavaScriptBridge.eval("new URLSearchParams(window.location.search).get('%s') || ''" % name, true)
	return str(v) if v != null else ""


## Opens a room under `room_code`. Returns "" or what went wrong.
func host(room_code: String) -> String:
	is_host = true
	code = room_code
	peer = WebRTCMultiplayerPeer.new()
	var err := peer.create_server()
	if err != OK:
		return "Couldn't start the connection (%d)." % err
	_my_id = ID_PREFIX + code
	return _connect_signaling()


## Joins the room `room_code`.
func join(room_code: String) -> String:
	is_host = false
	code = room_code
	peer = WebRTCMultiplayerPeer.new()
	var err := peer.create_client(2)
	if err != OK:
		return "Couldn't start the connection (%d)." % err
	_my_id = ID_PREFIX + "guest-" + str(randi() % 100000000)
	_host_id = ID_PREFIX + code
	var e := _connect_signaling()
	if e != "":
		return e
	# Our side of the call: the offer goes to the host once the server
	# has said hello.
	_conn = _new_connection(1)
	_conn.create_offer()
	_wait = ANSWER_TIMEOUT
	return ""


func _connect_signaling() -> String:
	var sep := "&" if signal_url().contains("?") else "?"
	var url := signal_url() + "%sid=%s&token=%d" % [sep, _my_id.uri_encode(), randi()]
	var err := _ws.connect_to_url(url)
	if err != OK:
		return "Couldn't reach the connection server."
	print("coop: signaling ", url.get_slice("?", 0), " as ", _my_id)
	return ""


func _new_connection(peer_id: int) -> WebRTCPeerConnection:
	var c := WebRTCPeerConnection.new()
	c.initialize(ICE)
	c.session_description_created.connect(_on_description.bind(c))
	c.ice_candidate_created.connect(_on_candidate)
	peer.add_peer(c, peer_id)
	return c


func _on_description(type: String, sdp: String, c: WebRTCPeerConnection) -> void:
	c.set_local_description(type, sdp)
	var to := _host_id if not is_host else _partner_sig_id
	_send({"type": type.to_upper(), "dst": to, "payload": {"sdp": sdp}})


func _on_candidate(media: String, index: int, cand: String) -> void:
	var to := _host_id if not is_host else _partner_sig_id
	_send({"type": "CANDIDATE", "dst": to, "payload": {"media": media, "index": index, "candidate": cand}})


func _send(msg: Dictionary) -> void:
	if _closed:
		return
	if not _open:
		_queue.append(msg)
		return
	_ws.send_text(JSON.stringify(msg))


func _process(delta: float) -> void:
	if _closed:
		return
	_ws.poll()
	var state := _ws.get_ready_state()
	if state == WebSocketPeer.STATE_OPEN:
		while _ws.get_available_packet_count() > 0:
			_on_message(_ws.get_packet().get_string_from_utf8())
		_beat -= delta
		if _beat <= 0.0 and _open:
			_beat = HEARTBEAT
			_ws.send_text(JSON.stringify({"type": "HEARTBEAT"}))
	elif state == WebSocketPeer.STATE_CLOSED and not _open:
		_closed = true
		failed.emit("Couldn't reach the connection server. Check your internet connection.")
		return
	if _wait > 0.0:
		_wait -= delta
		if _wait <= 0.0 and not _connected():
			_closed = true
			failed.emit("No game with that code (or your networks can't reach each other).")


func _connected() -> bool:
	return _conn != null and _conn.get_connection_state() == WebRTCPeerConnection.STATE_CONNECTED


func _on_message(text: String) -> void:
	var msg = JSON.parse_string(text)
	if typeof(msg) != TYPE_DICTIONARY:
		return
	var type: String = str(msg.get("type", ""))
	var payload = msg.get("payload", {})
	match type:
		"OPEN":
			_open = true
			_beat = HEARTBEAT
			status.emit("Room open." if is_host else "Calling the host...")
			for m in _queue:
				_ws.send_text(JSON.stringify(m))
			_queue.clear()
		"ID-TAKEN":
			_closed = true
			failed.emit("That room code is already in use. Try again.")
		"ERROR":
			_closed = true
			failed.emit("The connection server refused: %s" % str(payload.get("msg", "")) if typeof(payload) == TYPE_DICTIONARY else "error")
		"OFFER":
			if not is_host:
				return
			if _conn != null and _partner_sig_id != str(msg.get("src", "")):
				return  # already have a partner (two players at most)
			_partner_sig_id = str(msg.get("src", ""))
			_conn = _new_connection(2)
			_conn.set_remote_description("offer", str(payload.get("sdp", "")))
			print("coop: offer from ", _partner_sig_id)
		"ANSWER":
			if _conn and not is_host:
				_conn.set_remote_description("answer", str(payload.get("sdp", "")))
				print("coop: answer from the host")
		"CANDIDATE":
			if _conn and typeof(payload) == TYPE_DICTIONARY:
				_conn.add_ice_candidate(str(payload.get("media", "")), int(payload.get("index", 0)), str(payload.get("candidate", "")))
		"EXPIRE":
			if not is_host and not _connected():
				_closed = true
				failed.emit("No game with that code.")


## The players found each other: the introduction server isn't needed any
## more (the game goes on even if it goes down).
func done_signaling() -> void:
	_wait = 0.0
	if not _closed:
		_closed = true
		_ws.close()


func close() -> void:
	_closed = true
	_ws.close()
	if peer:
		peer.close()
