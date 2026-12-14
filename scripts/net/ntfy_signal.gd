class_name NtfySignal
extends SignalBackend
## Signaling through ntfy.sh, a free public publish/subscribe service on the
## ordinary HTTPS port (so it gets through where other servers are
## blocked). Every player listens on an inbox topic named after their id
## (a WebSocket); sending is an HTTPS POST to the other player's inbox.
## Only a couple of messages are needed per connection (WebRtcLink bundles
## the connection details into one message per side).

const BASE := "ntfy.sh"
const TOPIC_PREFIX := "etb1-"
const OPEN_TIMEOUT := 12.0
## A busy (rate-limited) server: retry this many times, a few seconds apart.
const RETRIES := 6

var _ws := WebSocketPeer.new()
var _my_id := ""
var _wait := 0.0
var _closed := false
var _queue: Array = []  # [topic, body, tries]
var _http: HTTPRequest
var _busy := false
var _retry_t := 0.0
var _seen := {}


func _init() -> void:
	label = "ntfy"


static func topic_for(id: String) -> String:
	var t := TOPIC_PREFIX + id
	var clean := ""
	for ch in t:
		clean += ch if (ch >= "a" and ch <= "z") or (ch >= "A" and ch <= "Z") or (ch >= "0" and ch <= "9") or ch == "-" or ch == "_" else "-"
	return clean.substr(0, 64)


func open(my_id: String) -> void:
	_my_id = my_id
	_http = HTTPRequest.new()
	_http.timeout = 15.0
	add_child(_http)
	_http.request_completed.connect(_on_posted)
	_wait = OPEN_TIMEOUT
	if _ws.connect_to_url("wss://%s/%s/ws" % [BASE, topic_for(my_id)]) != OK:
		_set_failed("couldn't open a connection")
		return
	print("coop: ntfy listening on ", topic_for(my_id))


func send(to: String, msg: Dictionary) -> void:
	if _closed:
		return
	var body := JSON.stringify({"from": _my_id, "msg": msg})
	_queue.append([topic_for(to), body, 0])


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
		WebSocketPeer.STATE_CLOSED:
			_set_failed("the server closed the connection" if is_ready else "unreachable (blocked or down)")
			return
	if not is_ready:
		_wait -= delta
		if _wait <= 0.0:
			_set_failed("no answer from the server")
			_ws.close()
			return
	_retry_t -= delta
	if is_ready and not _busy and not _queue.is_empty() and _retry_t <= 0.0:
		var q: Array = _queue[0]
		_busy = true
		var err := _http.request("https://%s/%s" % [BASE, q[0]], ["Content-Type: text/plain"], HTTPClient.METHOD_POST, q[1])
		if err != OK:
			_busy = false
			_retry_t = 2.0


func _on_posted(_result: int, code: int, _headers: PackedStringArray, _body: PackedByteArray) -> void:
	_busy = false
	if code == 200:
		_queue.pop_front()
		return
	var q: Array = _queue[0]
	q[2] = int(q[2]) + 1
	print("coop: ntfy send got %d (try %d)" % [code, q[2]])
	if int(q[2]) >= RETRIES:
		_queue.pop_front()
	_retry_t = 3.0 + float(q[2]) * 2.0


func _on_text(text: String) -> void:
	var m = JSON.parse_string(text)
	if typeof(m) != TYPE_DICTIONARY:
		return
	match str(m.get("event", "")):
		"open":
			_set_ready()
		"message":
			var mid := str(m.get("id", ""))
			if _seen.has(mid):
				return
			_seen[mid] = true
			var inner = JSON.parse_string(str(m.get("message", "")))
			if typeof(inner) == TYPE_DICTIONARY and typeof(inner.get("msg")) == TYPE_DICTIONARY:
				message.emit(str(inner.get("from", "")), inner.get("msg"))
