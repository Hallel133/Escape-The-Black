class_name IceConfig
extends Node
## The network servers a browser uses to reach its co-op partner:
## public STUN servers (always), plus TURN relays read from `turn.json`
## next to the game on the website. A relay carries the game when the two
## browsers can't connect directly (VPNs, strict networks).
##
## turn.json (edit it on the netlify.app branch; it never has to go through
## anyone else), any of:
##   {"metered": {"app": "yourname", "apiKey": "..."}}
##       a Metered.ca TURN app: fresh relay credentials are fetched from
##       https://yourname.metered.live/api/v1/turn/credentials?apiKey=...
##   {"iceServers": [{"urls": ["turn:host:443?transport=tcp"],
##                    "username": "...", "credential": "..."}]}
##       relay servers written out in full
##   "relayOnly": true   always go through the relay (for testing)
## The page parameter ?relay=1 forces relay-only too.

signal loaded(config: Dictionary)

const STUN := {"urls": ["stun:stun.l.google.com:19302", "stun:stun1.l.google.com:19302", "stun:stun.cloudflare.com:3478"]}
const FILE := "turn.json"
const TIMEOUT := 8.0

var config := {"iceServers": [STUN]}
var relays := 0
var relay_only := false
var done := false


## Loads the configuration (awaitable); safe to call once.
func fetch() -> Dictionary:
	if OS.has_feature("web"):
		var url := str(JavaScriptBridge.eval("new URL('%s', window.location.href).href" % FILE, true))
		var file = await _get_json(url)
		if typeof(file) == TYPE_DICTIONARY:
			await _apply(file)
		relay_only = relay_only or WebRtcLink.page_param("relay") == "1"
	if relay_only and relays > 0:
		config["iceTransportPolicy"] = "relay"
	print("coop: network servers ready (%d relay server%s%s)" % [relays, "" if relays == 1 else "s", ", relay only" if config.has("iceTransportPolicy") else ""])
	done = true
	loaded.emit(config)
	return config


func _apply(file: Dictionary) -> void:
	var list: Array = config["iceServers"]
	var extra = file.get("iceServers", [])
	if typeof(extra) == TYPE_ARRAY:
		for s in extra:
			if typeof(s) == TYPE_DICTIONARY and s.has("urls"):
				list.append(s)
				relays += 1
	var m = file.get("metered", {})
	if typeof(m) == TYPE_DICTIONARY and str(m.get("app", "")) != "" and str(m.get("apiKey", "")) != "":
		var url := "https://%s.metered.live/api/v1/turn/credentials?apiKey=%s" % [str(m.app).uri_encode(), str(m.apiKey).uri_encode()]
		var servers = await _get_json(url)
		if typeof(servers) == TYPE_ARRAY:
			for s in servers:
				if typeof(s) == TYPE_DICTIONARY and s.has("urls") and str(s.urls).begins_with("turn"):
					list.append(s)
					relays += 1
		else:
			print("coop: couldn't get relay credentials from Metered (check the app name and key in turn.json)")
	relay_only = bool(file.get("relayOnly", false))


## GET a JSON document; null if it isn't there or isn't JSON.
func _get_json(url: String) -> Variant:
	var http := HTTPRequest.new()
	http.timeout = TIMEOUT
	add_child(http)
	if http.request(url) != OK:
		http.queue_free()
		return null
	var res: Array = await http.request_completed
	http.queue_free()
	if int(res[1]) != 200:
		return null
	return JSON.parse_string((res[3] as PackedByteArray).get_string_from_utf8())
