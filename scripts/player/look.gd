class_name Look
extends RefCounted
## A player's character (co-op): which pieces and colours they picked in the
## dressing room. A look is a small dictionary of numbers, saved on this
## device (user://look.json) and sent to the others when they connect.
## CamperModel puts it on the model.

const PATH := "user://look.json"

## Six face shapes for men, then the same six for women: the face also says
## which of the two the camper is (woman()), body and all.
const FACES: Array[String] = ["Round", "Square", "Angular", "Oval", "Heart", "Long",
	"Round", "Square", "Angular", "Oval", "Heart", "Long"]
const SHAPES := 6

## The pieces: look key -> [label, mesh prefix, [option, ...], [name, ...]].
## An empty option shows nothing.
const PIECES := {
	"face": ["Face", "", [], FACES],
	"eyes": ["Eyes", "eyes_", ["round", "narrow", "almond", "angled"], ["Round", "Narrow", "Almond", "Angled"]],
	"brows": ["Eyebrows", "brows_", ["thin", "thick", "angry", "arched"], ["Thin", "Thick", "Angry", "Arched"]],
	"nose": ["Nose", "nose_", ["straight", "button", "hooked", "broad"], ["Straight", "Button", "Hooked", "Broad"]],
	"mouth": ["Mouth", "mouth_", ["neutral", "smile", "serious", "open"], ["Neutral", "Slight smile", "Serious", "Open"]],
	"hair": ["Hair", "hair_", ["", "buzz", "short", "side_part", "curly", "long", "ponytail", "bun", "braids"],
		["Bald", "Buzz cut", "Short", "Side part", "Curly", "Long", "Ponytail", "Bun", "Braids"]],
	"beard": ["Facial hair", "beard_", ["", "stubble", "thin_mustache", "thick_mustache", "handlebar", "chin_strap", "goatee",
		"short_beard", "full_beard", "bushy_beard", "braided_beard", "long_beard", "wild_beard"],
		["None", "Stubble", "Thin mustache", "Thick mustache", "Handlebar", "Chin strap", "Goatee", "Short beard", "Full beard",
		"Bushy beard", "Braided beard", "Long beard", "Wild survivor"]],
	"hat": ["Hat", "hat_", ["", "beanie", "cap", "boonie", "headlamp"], ["None", "Beanie", "Cap", "Bush hat", "Headlamp"]],
	"glasses": ["Glasses", "", ["", "glasses"], ["None", "Round"]],
	"build": ["Build", "", [], ["Average", "Slim", "Sturdy", "Curvy"]],
	"top": ["Top", "top_", ["vest", "jacket", "hoodie", "flannel", "tshirt"], ["Puffer vest", "Rain jacket", "Hoodie", "Flannel shirt", "T-shirt"]],
	"pants": ["Trousers", "pants_", ["cargo", "hiking", "shorts"], ["Cargo", "Hiking", "Shorts"]],
	"boots": ["Boots", "boots_", ["hiking", "rubber"], ["Hiking boots", "Rubber boots"]],
	"pack": ["Backpack", "pack_", ["", "expedition", "daypack"], ["None", "Expedition", "Daypack"]],
	"neck": ["Neck", "neck_", ["", "bandana", "scarf"], ["None", "Bandana", "Scarf"]],
}

## The colours: look key -> [label, [colour, ...]].
const COLORS := {
	"skin": ["Skin", ["f0cdb4", "e2b293", "cf9a76", "b67f5b", "966244", "744a33", "553526", "3b251b"]],
	"iris": ["Eye colour", ["4a2f1c", "7a5a2e", "4f6b3a", "4a6f8a", "6d7a80", "2a1c14"]],
	"hair_color": ["Hair colour", ["17110e", "33200f", "5a3820", "8a5a30", "b98a4e", "d9bd84", "8f3b1c", "8d8a86", "d8d5cf"]],
	"hat_color": ["Hat and scarf", ["33594d", "a8331f", "c98a1f", "2e4666", "6b4a2f", "3a3b3d", "8b8f63", "b8b0a0"]],
	"top_color": ["Top colour", ["c2571b", "a8331f", "c99a22", "4b6b34", "2f6a68", "2e4a75", "5a4632", "3c3e42", "9a968a"]],
	"shirt_color": ["Flannel", ["8f2a22", "2f4f7a", "3f6238", "a8741f", "5a5a5e", "6a3a62"]],
	"pants_color": ["Trousers colour", ["6d5e40", "4b5236", "39434f", "3a3632", "7f7259", "5a3f2a"]],
	"boots_color": ["Boots colour", ["5a3820", "2c2623", "7d5a34", "4c5a34", "a8741f"]],
	"pack_color": ["Backpack colour", ["47592f", "a8431f", "2e4a75", "6b5638", "3a3b3d", "8a2f2a"]],
}

const HOST := {"face": 3, "eyes": 2, "brows": 1, "nose": 0, "mouth": 0, "hair": 2, "beard": 7, "hat": 1, "glasses": 0, "build": 0,
	"top": 0, "pants": 0, "boots": 0, "pack": 1, "neck": 0, "skin": 1, "iris": 2, "hair_color": 2, "hat_color": 0, "top_color": 0,
	"shirt_color": 0, "pants_color": 0, "boots_color": 0, "pack_color": 0}
const GUEST := {"face": 9, "eyes": 0, "brows": 3, "nose": 1, "mouth": 1, "hair": 6, "beard": 0, "hat": 2, "glasses": 0, "build": 0,
	"top": 1, "pants": 1, "boots": 0, "pack": 2, "neck": 1, "skin": 4, "iris": 0, "hair_color": 0, "hat_color": 2, "top_color": 4,
	"shirt_color": 1, "pants_color": 2, "boots_color": 2, "pack_color": 1}

## A woman to start from (the dressing room's Man / Woman switch).
const WOMAN := {"face": 10, "eyes": 2, "brows": 3, "nose": 1, "mouth": 1, "hair": 5, "beard": 0, "hat": 0, "glasses": 0, "build": 0,
	"top": 3, "pants": 1, "boots": 0, "pack": 2, "neck": 0, "skin": 0, "iris": 2, "hair_color": 6, "hat_color": 1, "top_color": 1,
	"shirt_color": 1, "pants_color": 2, "boots_color": 0, "pack_color": 1}

## This player's own look.
static var _mine := {}


static func mine() -> Dictionary:
	if _mine.is_empty():
		_mine = HOST.duplicate()
		if FileAccess.file_exists(PATH):
			var d: Variant = JSON.parse_string(FileAccess.get_file_as_string(PATH))
			if d is Dictionary:
				_mine = clean(d)
	return _mine


static func save(look: Dictionary) -> void:
	_mine = clean(look)
	var f := FileAccess.open(PATH, FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify(_mine))


## How many choices a key has (pieces and colours alike).
static func count(key: String) -> int:
	return (PIECES[key][3] as Array).size() if PIECES.has(key) else (COLORS[key][1] as Array).size()


## A valid look out of anything (an old save, or another player's machine):
## every key there, every number in range, nothing else.
static func clean(d: Dictionary, fallback := HOST) -> Dictionary:
	var out := {}
	for key: String in HOST:
		var v: Variant = d.get(key)
		var ok := (v is int or v is float) and is_finite(float(v)) and int(v) >= 0 and int(v) < count(key)
		out[key] = int(v) if ok else int(fallback[key])
	return out


static func woman(look: Dictionary) -> bool:
	return int(look["face"]) >= SHAPES


static func random() -> Dictionary:
	var out := {}
	for key: String in HOST:
		out[key] = randi() % count(key)
	if woman(out):
		out["beard"] = 0
		if int(out["hair"]) < 2:
			out["hair"] = randi_range(2, count("hair") - 1)
	if randf() < 0.7:
		out["glasses"] = 0
	return out


static func option_name(key: String, i: int) -> String:
	return PIECES[key][3][i]


static func color(look: Dictionary, key: String) -> Color:
	return Color(COLORS[key][1][int(look[key])] as String)
