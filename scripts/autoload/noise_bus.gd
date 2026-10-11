extends Node
## Every sound the Caveman can hear goes through here.
## loudness 1.0 = sprinting footstep (heard ~14 m away on Normal).

signal noise_made(position: Vector3, loudness: float, source: String)


func emit_noise(pos: Vector3, loudness: float, source: String = "") -> void:
	noise_made.emit(pos, loudness, source)
