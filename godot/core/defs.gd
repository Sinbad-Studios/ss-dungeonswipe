class_name Defs
## Game data tables, generated from the web build by tools/extract_data.mjs (never hand-edit data/game_data.json).
## Whole numbers are loaded as int; `null` attack countdowns (non-attacking enemies) become INF.

static var _d: Dictionary = {}

static func d() -> Dictionary:
	if _d.is_empty():
		var txt := FileAccess.get_file_as_string("res://data/game_data.json")
		_d = _norm(JSON.parse_string(txt))
	return _d

static func _norm(v: Variant) -> Variant:
	match typeof(v):
		TYPE_FLOAT:
			return int(v) if v == floorf(v) and absf(v) < 9.0e15 else v
		TYPE_ARRAY:
			var a: Array = []
			for x in v: a.append(_norm(x))
			return a
		TYPE_DICTIONARY:
			var o: Dictionary = {}
			for k in v: o[k] = _norm(v[k])
			return o
	return v

static func norm(v: Variant) -> Variant:
	return _norm(v)

# shortcuts
static func type(t: String) -> Dictionary: return d().TYPE.get(t, {})
static func is_atk(t: Variant) -> bool: return t is String and type(t).get("cat", "") == "attack"
static func el_of(t: String) -> Variant: return type(t).get("el", null)
static func is_def(t: String) -> bool: return type(t).get("def", false)
static func kind(k: String) -> Dictionary: return d().TILE_KINDS[k]
static func worlds() -> Array: return d().WORLDS
static func gear(id: String) -> Dictionary: return d().GEAR[id]

## JS Math.round: halves round up (toward +infinity), unlike Godot's round()
static func jround(x: float) -> int:
	return int(floor(x + 0.5))
