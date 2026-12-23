class_name SewerMarks
extends Node3D
## What the players have made of the sewer in this run (EASY and NORMAL
## only): the tiles they have walked through and every chalk line they
## drew. This is the one place both the world and the map read from, so
## they can't disagree: a stroke is drawn on the brick here and SewerMap
## draws the very same points.
##
## Co-op: walked tiles go through Net's state polling (both sides keep the
## union), chalk goes as events while it is being drawn. A stroke has an id
## made of its owner's tag and a number, so getting it twice changes nothing.
##
## Saved (co-op) in user://sewer.json, tied to the run's seed and
## difficulty: after a dropped connection the host can start again on the
## same island (see the lobby) and both get their map and chalk back.

signal explored_changed
## A stroke is new or has changed ("" = all of them).
signal stroke_changed(id: String)

## (A variable: the co-op test runs two games on one machine.)
static var path := "user://sewer.json"
## Width of a chalk line (m), and how far it stands off the wall.
const WIDTH := 0.034
const LIFT := 0.005
## Generous limits: they only keep the game and the connection healthy.
const MAX_STROKES := 3000
const MAX_POINTS := 40000
const STROKE_POINTS := 1200
## Points per mesh piece (small pieces are lit by the lamps near them).
const PIECE := 24
## Bytes per point when packed (position in 2 mm steps, normal).
const POINT_BYTES := 9
const PACK_FROM := Underground.ORIGIN - Vector3(3, 2, 3)
const PACK_STEP := 0.002

var underground: Underground
var player: Player
## One byte per tile: 1 = somebody has been there.
var seen := PackedByteArray()
## id -> {"p": points, "n": normals, "node": Node3D, "live": still drawn}.
var strokes := {}
var points := 0
## This player's tag in stroke ids, and the number of the next stroke.
var tag := ""
var _next := 1
var _device := ""

var _mat: ShaderMaterial
var _tile := Vector2i(-1, -1)
var _dirty := false
var _save_t := 0.0
var _over := false


func setup(ug: Underground) -> SewerMarks:
	underground = ug
	name = "SewerMarks"
	seen.resize(Underground.W * Underground.D)
	_mat = ShaderMaterial.new()
	_mat.shader = preload("res://assets/shaders/chalk.gdshader")
	_device = "%08x" % (randi() & 0xFFFFFFFF)
	_restore()
	# Host and guest never share a tag, even as two windows on one device.
	tag = _device + ("h" if Net.is_host or not Net.in_game else "g")
	return self


# --- where you have been -----------------------------------------------------------

func _process(delta: float) -> void:
	_explore()
	if _dirty:
		_save_t -= delta
		if _save_t <= 0.0:
			save()


## Marks the tile you are standing in (really standing: not flying through
## with the debug noclip, not hanging on the rungs above it).
func _explore() -> void:
	if player == null or GameState.debug.noclip:
		return
	var p := player.global_position
	if not underground.contains(p) or p.y > Underground.Y + 1.6:
		_tile = Vector2i(-1, -1)
		return
	var t := tile_of(p)
	if t == _tile:
		return
	_tile = t
	explore(t.x, t.y)


static func tile_of(p: Vector3) -> Vector2i:
	return Vector2i(floori((p.x - Underground.ORIGIN.x) / Underground.TILE), floori((p.z - Underground.ORIGIN.z) / Underground.TILE))


func explore(x: int, z: int) -> void:
	if not underground.is_open(x, z) or is_seen(x, z):
		return
	seen[z * Underground.W + x] = 1
	_touch()
	explored_changed.emit()


func is_seen(x: int, z: int) -> bool:
	return x >= 0 and z >= 0 and x < Underground.W and z < Underground.D and seen[z * Underground.W + x] == 1


func seen_count() -> int:
	return seen.count(1)


## Adds the tiles somebody else has walked (or the saved ones).
func _merge_seen(other: PackedByteArray) -> void:
	if other.size() != seen.size():
		return
	var changed := false
	for i in seen.size():
		if other[i] == 1 and seen[i] == 0 and underground.is_open(i % Underground.W, i / Underground.W):
			seen[i] = 1
			changed = true
	if changed:
		_touch()
		explored_changed.emit()


# --- chalk ---------------------------------------------------------------------------

## True while there is chalk left for another line.
func room() -> bool:
	return strokes.size() < MAX_STROKES and points < MAX_POINTS


## Starts a line of this player's. Returns its id.
func begin() -> String:
	var id := "%s-%d" % [tag, _next]
	_next += 1
	_new_stroke(id)
	return id


func _new_stroke(id: String) -> void:
	var node := Node3D.new()
	add_child(node)
	strokes[id] = {"p": PackedVector3Array(), "n": PackedVector3Array(), "node": node, "live": true}


## Adds points to a line that is being drawn.
func extend(id: String, p: PackedVector3Array, n: PackedVector3Array) -> void:
	var s: Dictionary = strokes[id]
	var from: int = s.p.size()
	s.p.append_array(p)
	s.n.append_array(n)
	points += p.size()
	_mesh(s, from)
	stroke_changed.emit(id)


## The line is done: drops the points it can do without and keeps it.
func finish(id: String) -> void:
	var s: Dictionary = strokes.get(id, {})
	if s.is_empty() or not s.live:
		return
	if s.p.is_empty():
		s.node.queue_free()
		strokes.erase(id)
		return
	var keep := _simplify(s.p, s.n)
	_set_points(s, keep[0], keep[1])
	s.live = false
	_touch()
	stroke_changed.emit(id)


func _set_points(s: Dictionary, p: PackedVector3Array, n: PackedVector3Array) -> void:
	points += p.size() - s.p.size()
	s.p = p
	s.n = n
	_mesh(s, 0)


## Puts a whole line there (from the partner or the save). The same line
## again just replaces itself.
func put(id: String, bytes: PackedByteArray) -> void:
	var pn := unpack(bytes)
	if pn.is_empty() or id.length() > 40:
		return
	if not strokes.has(id):
		if not room():
			return
		_new_stroke(id)
	var s: Dictionary = strokes[id]
	_set_points(s, pn[0], pn[1])
	s.live = false
	_touch()
	stroke_changed.emit(id)


func packed(id: String, from := 0) -> PackedByteArray:
	var s: Dictionary = strokes[id]
	return pack(s.p, s.n, from)


static func pack(p: PackedVector3Array, n: PackedVector3Array, from := 0) -> PackedByteArray:
	var out := PackedByteArray()
	out.resize((p.size() - from) * POINT_BYTES)
	var at := 0
	for i in range(from, p.size()):
		var q := (p[i] - PACK_FROM) / PACK_STEP
		for k in 3:
			out.encode_u16(at + k * 2, clampi(roundi(q[k]), 0, 65535))
			out.encode_s8(at + 6 + k, clampi(roundi(n[i][k] * 127.0), -127, 127))
		at += POINT_BYTES
	return out


## [points, normals], or [] if it isn't a valid line (it may come from
## another machine).
static func unpack(b: PackedByteArray) -> Array:
	if b.is_empty() or b.size() % POINT_BYTES != 0 or b.size() > STROKE_POINTS * POINT_BYTES:
		return []
	var p := PackedVector3Array()
	var n := PackedVector3Array()
	for at in range(0, b.size(), POINT_BYTES):
		p.append(PACK_FROM + Vector3(b.decode_u16(at), b.decode_u16(at + 2), b.decode_u16(at + 4)) * PACK_STEP)
		var v := Vector3(b.decode_s8(at + 6), b.decode_s8(at + 7), b.decode_s8(at + 8))
		n.append(v.normalized() if v != Vector3.ZERO else Vector3.UP)
	return [p, n]


## Drops points that lie on the straight line between their neighbours
## (within 2 mm): the shape stays, a long line gets much lighter.
static func _simplify(p: PackedVector3Array, n: PackedVector3Array) -> Array:
	var op := PackedVector3Array([p[0]])
	var on := PackedVector3Array([n[0]])
	var a := 0
	for i in range(1, p.size()):
		var last := i == p.size() - 1
		var ok := not last and n[i + 1].dot(n[a]) > 0.999 and n[i].dot(n[a]) > 0.999 and p[a].distance_to(p[i + 1]) < 0.5 and i - a < 40
		if ok:
			for k in range(a + 1, i + 1):
				if Geometry3D.get_closest_point_to_segment(p[k], p[a], p[i + 1]).distance_squared_to(p[k]) > 0.000004:
					ok = false
					break
		if not ok:
			op.append(p[i])
			on.append(n[i])
			a = i
	return [op, on]


## Builds the ribbon on the wall for the points from `from` on, in pieces.
func _mesh(s: Dictionary, from: int) -> void:
	var p: PackedVector3Array = s.p
	var n: PackedVector3Array = s.n
	var node: Node3D = s.node
	var pieces := maxi(1, ceili((p.size() - 1) / float(PIECE)))
	for k in range(maxi(0, (from - 1) / PIECE), pieces):
		var mi: MeshInstance3D
		if k < node.get_child_count():
			mi = node.get_child(k)
		else:
			mi = MeshInstance3D.new()
			mi.layers = Underground.LAYER
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			mi.material_override = _mat
			node.add_child(mi)
		mi.mesh = _ribbon(p, n, k * PIECE, mini((k + 1) * PIECE, p.size() - 1))
	for k in range(node.get_child_count() - 1, pieces - 1, -1):
		var old := node.get_child(k)
		node.remove_child(old)
		old.queue_free()


func _ribbon(p: PackedVector3Array, n: PackedVector3Array, a: int, b: int) -> ArrayMesh:
	var v := PackedVector3Array()
	var vn := PackedVector3Array()
	var uv := PackedVector2Array()
	var idx := PackedInt32Array()
	if p.size() == 1:
		# A dab: the chalk touched the wall and came off again.
		var t := n[0].cross(Vector3.UP if absf(n[0].y) < 0.9 else Vector3.RIGHT).normalized()
		_quad(p[0] - t * WIDTH * 0.2, p[0] + t * WIDTH * 0.2, n[0], n[0], v, vn, uv, idx)
	for i in range(a, b):
		# Round a corner the line goes on on the other wall, not through the air.
		if n[i].dot(n[i + 1]) > 0.5:
			_quad(p[i], p[i + 1], n[i], n[i + 1], v, vn, uv, idx)
	var mesh := ArrayMesh.new()
	if v.is_empty():
		return mesh
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = v
	arr[Mesh.ARRAY_NORMAL] = vn
	arr[Mesh.ARRAY_TEX_UV] = uv
	arr[Mesh.ARRAY_INDEX] = idx
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	return mesh


## One stretch of line: a little longer than it is, so stretches overlap
## and curves have no gaps.
func _quad(a: Vector3, b: Vector3, na: Vector3, nb: Vector3, v: PackedVector3Array, vn: PackedVector3Array, uv: PackedVector2Array, idx: PackedInt32Array) -> void:
	var d := b - a
	if d.length_squared() < 0.0000001:
		return
	var t := d.normalized() * WIDTH * 0.3
	var side := d.cross(na + nb).normalized() * WIDTH * 0.5
	var k := v.size()
	for c: Array in [[a - t, na, -1.0], [a - t, na, 1.0], [b + t, nb, -1.0], [b + t, nb, 1.0]]:
		v.append(c[0] + c[1] * LIFT + side * c[2])
		vn.append(c[1])
		uv.append(Vector2(c[2], 0.0))
	idx.append_array([k, k + 2, k + 1, k + 2, k + 3, k + 1])


# --- co-op ---------------------------------------------------------------------------

func net_state() -> Dictionary:
	return {"s": seen.duplicate()}


func apply_net_state(d: Dictionary) -> void:
	var s: Variant = d.get("s")
	if s is PackedByteArray:
		_merge_seen(s)


## Everything this machine knows (at the start of a game both send it: a
## restored game may differ on the two sides).
func send_all() -> void:
	Net.send("chalk_seen", [seen])
	var batch := {}
	var size := 0
	for id: String in strokes:
		if strokes[id].live:
			continue
		batch[id] = packed(id)
		size += batch[id].size()
		if size > 8000:
			Net.send("chalk_all", [batch])
			batch = {}
			size = 0
	if not batch.is_empty():
		Net.send("chalk_all", [batch])


## Chalk news from the partner's machine.
func net_event(event: String, args: Array) -> void:
	if args.is_empty() or (Portal.tame() and event != "chalk_seen"):
		return
	match event:
		"chalk_seen":
			if args[0] is PackedByteArray:
				_merge_seen(args[0])
		"chalk_all":
			if args[0] is Dictionary:
				for id: Variant in args[0]:
					if id is String and args[0][id] is PackedByteArray and not strokes.has(id):
						put(id, args[0][id])
						if not _theirs(id):
							# One of mine that my own save had missed.
							_next = maxi(_next, int(id.get_slice("-", 1)) + 1)
		"chalk":
			# A piece of a line they are drawing right now.
			if args.size() < 3 or not (args[0] is String and args[1] is int and args[2] is PackedByteArray) or not _theirs(args[0]):
				return
			var pn := unpack(args[2])
			if pn.is_empty():
				return
			if not strokes.has(args[0]):
				if not room() or args[0].length() > 40:
					return
				_new_stroke(args[0])
			var s: Dictionary = strokes[args[0]]
			if s.live and s.p.size() == args[1] and s.p.size() + pn[0].size() <= STROKE_POINTS:
				extend(args[0], pn[0], pn[1])
		"chalk_end":
			if args.size() >= 2 and args[0] is String and args[1] is PackedByteArray and _theirs(args[0]):
				put(args[0], args[1])


func _theirs(id: String) -> bool:
	return not id.begins_with(tag + "-")


## The partner is gone: a line they were in the middle of stays as it is.
func partner_gone() -> void:
	for id: String in strokes.keys():
		if strokes[id].live and _theirs(id):
			finish(id)
	save()


# --- the save file ----------------------------------------------------------------------

func _touch() -> void:
	if not _dirty:
		_dirty = true
		_save_t = 2.0


## The last co-op run on this device ({} if there is none to go back to).
static func saved() -> Dictionary:
	if not FileAccess.file_exists(path):
		return {}
	var d: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if not (d is Dictionary) or not d.has_all(["seed", "difficulty", "tag", "next", "seen", "strokes"]):
		return {}
	return d if d["strokes"] is Dictionary and str(d["seed"]).is_valid_int() else {}


func save() -> void:
	_dirty = false
	if not Net.in_game or _over:
		return
	var lines := {}
	for id: String in strokes:
		if not strokes[id].live:
			lines[id] = Marshalls.raw_to_base64(packed(id))
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f:
		# (The seed as text: JSON numbers would round it.)
		f.store_string(JSON.stringify({"seed": str(GameState.run_seed), "difficulty": GameState.difficulty,
			"tag": _device, "next": _next, "seen": Marshalls.raw_to_base64(seen), "strokes": lines}))


## Back on the island of the saved run? Then everything is where it was.
func _restore() -> void:
	if not Net.in_game:
		return
	var d := saved()
	if d.is_empty() or int(d["seed"]) != GameState.run_seed or int(d["difficulty"]) != GameState.difficulty:
		return
	_device = str(d["tag"]).left(8)
	_next = int(d["next"])
	_merge_seen(Marshalls.base64_to_raw(str(d["seen"])))
	for id: String in d["strokes"]:
		put(id, Marshalls.base64_to_raw(str(d["strokes"][id])))
	_dirty = false


## The run is over (escaped or lost): there is nothing to go back to.
func forget() -> void:
	_over = true
	if Net.in_game and FileAccess.file_exists(path):
		DirAccess.remove_absolute(path)


func _exit_tree() -> void:
	if _dirty:
		save()
