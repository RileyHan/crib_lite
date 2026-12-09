class_name ItemDefinitions
extends RefCounted

# The canonical item definitions (relics, pegs, tokens, named hands) from docs/Skunked Item Tracker.xlsx.
# Names, effect text and any rarity/price the tracker has filled in come from here; effect code lives in the catalogs.

const PATH := "res://resources/progression/items.json"
const CATEGORY_KEYS := {"relic": "relics", "peg": "pegs", "token": "tokens", "named_hand": "named_hands"}

static var _by_id: Dictionary = {}
static var _by_category: Dictionary = {}


static func _load() -> void:
	if not _by_id.is_empty():
		return
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(PATH))
	if typeof(parsed) != TYPE_DICTIONARY:
		push_error("Could not read " + PATH)
		return
	for category in CATEGORY_KEYS:
		var list: Array = parsed[CATEGORY_KEYS[category]]
		var ids: Array[String] = []
		for entry in list:
			_by_id[entry["id"]] = entry
			ids.append(entry["id"])
		_by_category[category] = ids


# The definition dictionary for an item id ("PEG-001"), or an empty dictionary.
static func get_def(item_id: String) -> Dictionary:
	_load()
	return _by_id.get(item_id, {})


static func has(item_id: String) -> bool:
	_load()
	return _by_id.has(item_id)


# Every id of a category ("relic", "peg" or "token"), in tracker order.
static func ids(category: String) -> Array[String]:
	_load()
	var result: Array[String] = []
	result.assign(_by_category.get(category, []))
	return result
