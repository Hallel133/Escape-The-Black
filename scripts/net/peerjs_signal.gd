class_name PeerJsSignal
extends SignalBackend
## Signaling through a PeerJS server (the free public one at 0.peerjs.com,
## or our own: tools/signaling/server.py). A WebSocket that relays JSON
## messages between ids: {"type", "dst", "payload"} out, {"type", "src",
## "payload"} in.
##
## The public server checks what it relays: only messages exactly in the
## official PeerJS format get through (anything else and it disconnects
## you). So the game's messages are translated to that format here: an
## OFFER / ANSWER with the session description as {"sdp": {type, sdp}} and
## the PeerJS data-connection fields, then one CANDIDATE message per
## network candidate. The game's call id rides in "connectionId".

const PUBLIC_URL := "wss://0.peerjs.com/peerjs?key=peerjs"
const HEARTBEAT := 5.0
## How long the server may take to say hello.
const OPEN_TIMEOUT := 12.0

var url := PUBLIC_URL
var _ws := WebSocketPeer.new()
var _beat := 0.0
var _wait := 0.0
var _closed := false


func _init(server_url := PUBLIC_URL) -> void:
	url = server_url
	label = "PeerJS"


func open(my_id: String) -> void:
	var sep := "&" if url.contains("?") else "?"
	var full := url + "%sid=%s&token=%s&version=1.5.4" % [sep, my_id.uri_encode(), _token()]
	_wait = OPEN_TIMEOUT
	if _ws.connect_to_url(full) != OK:
		_set_failed("couldn't open a connection")
		return
	print("coop: PeerJS connecting ", url.get_slice("?", 0), " as ", my_id)


## A token like the official client's (lowercase letters and digits).
static func _token() -> String:
	var t := ""
	for i in 11:
		t += "abcdefghijklmnopqrstuvwxyz0123456789"[randi() % 36]
	return t


func send(to: String, msg: Dictionary) -> void:
	if not is_ready or _closed:
		return
	var type := str(msg.get("type", ""))
	var conn := "dc_" + str(msg.get("call", "0"))
	if type == "OFFER" or type == "ANSWER":
		var payload := {"sdp": {"type": type.to_lower(), "sdp": str(msg.get("sdp", ""))}, "type": "data", "connectionId": conn}
		if type == "OFFER":
			payload["label"] = conn
			payload["reliable"] = false
			payload["serialization"] = "binary"
		_raw(type, to, payload)
	var cands = msg.get("cands", [])
	if typeof(cands) == TYPE_ARRAY:
		for c in cands:
			if typeof(c) == TYPE_ARRAY and c.size() == 3 and str(c[2]) != "":
				_raw("CANDIDATE", to, {"candidate": {"candidate": str(c[2]), "sdpMid": str(c[0]), "sdpMLineIndex": int(c[1])}, "type": "data", "connectionId": conn})


func _raw(type: String, to: String, payload: Dictionary) -> void:
	_ws.send_text(JSON.stringify({"type": type, "payload": payload, "dst": to}))


func close() -> void:
	_closed = true
	_ws.close()


func _process(delta: float) -> void:
	if _closed or is_failed:
		return
	_ws.poll()
	match _ws.get_ready_state():
		WebSocketPeer.STATE_OPEN:
			while _ws.get_available_packet_count() > 0:
				_on_text(_ws.get_packet().get_string_from_utf8())
			_beat -= delta
			if _beat <= 0.0 and is_ready:
				_beat = HEARTBEAT
				_ws.send_text("{\"type\":\"HEARTBEAT\"}")
		WebSocketPeer.STATE_CLOSED:
			_set_failed("the server closed the connection" if is_ready else "unreachable (blocked or down)")
			return
	if not is_ready:
		_wait -= delta
		if _wait <= 0.0:
			_set_failed("no answer from the server")
			_ws.close()


func _on_text(text: String) -> void:
	var m = JSON.parse_string(text)
	if typeof(m) != TYPE_DICTIONARY:
		return
	match str(m.get("type", "")):
		"OPEN":
			_beat = HEARTBEAT
			_set_ready()
		"ID-TAKEN":
			_set_failed("that room code is already in use")
		"ERROR":
			var p = m.get("payload", {})
			_set_failed("refused: %s" % (str(p.get("msg", "")) if typeof(p) == TYPE_DICTIONARY else str(p)))
		"EXPIRE", "LEAVE", "HEARTBEAT":
			pass
		"OFFER", "ANSWER":
			var p = m.get("payload", {})
			if typeof(p) == TYPE_DICTIONARY and typeof(p.get("sdp")) == TYPE_DICTIONARY:
				message.emit(str(m.get("src", "")), {"type": str(m.type), "call": _call_of(p), "sdp": str(p.sdp.get("sdp", "")), "cands": []})
		"CANDIDATE":
			var p = m.get("payload", {})
			if typeof(p) == TYPE_DICTIONARY and typeof(p.get("candidate")) == TYPE_DICTIONARY:
				var c: Dictionary = p.candidate
				message.emit(str(m.get("src", "")), {"type": "CANDIDATE", "call": _call_of(p),
					"cands": [[str(c.get("sdpMid", "0")), int(c.get("sdpMLineIndex", 0)), str(c.get("candidate", ""))]]})


static func _call_of(p: Dictionary) -> String:
	return str(p.get("connectionId", "dc_0")).trim_prefix("dc_")
