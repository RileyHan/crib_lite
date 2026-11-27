extends SceneTree

# Item definitions: the 220 tracker items agree with the unlock timeline and the implemented catalogs.

var _failures := 0


func _check(actual: Variant, expected: Variant, label: String) -> void:
	if actual != expected:
		_failures += 1
		push_error("FAIL %s: expected %s, got %s" % [label, str(expected), str(actual)])


func _init() -> void:
	_check(ItemDefinitions.ids("relic").size(), 20, "20 relics")
	_check(ItemDefinitions.ids("peg").size(), 150, "150 pegs")
	_check(ItemDefinitions.ids("token").size(), 50, "50 tokens")

	var timeline: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://resources/progression/unlock_timeline.json"))
	var timeline_ids := {}
	for milestone in timeline["milestones"]:
		for category in ["relics", "pegs", "tokens"]:
			for item in milestone.get(category, []):
				timeline_ids[item["id"] if item is Dictionary else item] = true
	for category in ["relic", "peg", "token"]:
		for id in ItemDefinitions.ids(category):
			_check(timeline_ids.has(id), true, "%s is in the unlock timeline" % id)

	var implemented := 0
	for relic in RelicCatalog.all():
		implemented += 1
		_check(ItemDefinitions.has(relic.id), true, "%s has a definition" % relic.id)
		_check(relic.display_name, ItemDefinitions.get_def(relic.id)["name"], "%s name" % relic.id)
	for peg in PegCatalog.all():
		implemented += 1
		_check(ItemDefinitions.has(peg.id), true, "%s has a definition" % peg.id)
		_check(peg.rarity, ItemDefinitions.get_def(peg.id)["rarity"], "%s rarity" % peg.id)
	for token in TokenCatalog.all():
		implemented += 1
		_check(token.base_price, ItemDefinitions.get_def(token.id)["price"], "%s price" % token.id)
	print("implemented catalog items: %d of 220" % implemented)

	if _failures == 0:
		print("test_item_definitions: passed (0 failures)")
	quit(_failures)
