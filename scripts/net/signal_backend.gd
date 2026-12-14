class_name SignalBackend
extends Node
## One way for two browsers to find each other before their direct WebRTC
## link exists ("signaling"): a public server that passes short messages
## between two ids. WebRtcLink uses several at once (PeerJsSignal,
## NtfySignal), so one being down or blocked doesn't stop co-op.

## Connected: messages can be sent and received.
signal opened
## Can't be used (unreachable, refused, closed).
signal failed(reason: String)
## A message for us: who sent it (their id) and what.
signal message(from: String, msg: Dictionary)

## Shown in the lobby ("PeerJS", "ntfy").
var label := ""
var is_ready := false
var is_failed := false


## Starts connecting as `my_id`.
func open(_my_id: String) -> void:
	pass


## Sends `msg` to the player with the id `to`.
func send(_to: String, _msg: Dictionary) -> void:
	pass


func close() -> void:
	pass


func _set_ready() -> void:
	if is_ready or is_failed:
		return
	is_ready = true
	print("coop: %s ready" % label)
	opened.emit()


func _set_failed(reason: String) -> void:
	if is_failed:
		return
	is_failed = true
	is_ready = false
	print("coop: %s failed: %s" % [label, reason])
	failed.emit(reason)
