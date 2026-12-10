extends SceneTree

# The Skunked Item Tracker data set: item counts, the career timeline covering every item, and the scoring table.

var failures := 0


func _check(actual: Variant, expected: Variant, label: String) -> void:
	if actual != expected:
		push_error("FAIL %s: expected %s, got %s" % [label, str(expected), str(actual)])
		failures += 1


func _initialize() -> void:
	_check([RelicCatalog.all().size(), PegCatalog.all().size(), TokenCatalog.all().size(), DeckCatalog.all().size()], [6, 30, 10, 5], "item counts")
	_check(ItemDefinitions.ids("named_hand").size(), 6, "6 named hands")

	var career := CareerProgression.new()
	career.add_points(1000000)
	for category in ["relic", "peg", "token"]:
		var catalog_ids: Array[String] = []
		match category:
			"relic":
				for item in RelicCatalog.all():
					catalog_ids.append(item.id)
			"peg":
				for item in PegCatalog.all():
					catalog_ids.append(item.id)
			"token":
				for item in TokenCatalog.all():
					catalog_ids.append(item.id)
		var unlocked := career.unlocked_ids(category)
		catalog_ids.sort()
		unlocked.sort()
		_check(unlocked, catalog_ids, "timeline unlocks every %s" % category)
	_check(career.unlocked_decks.size(), 5, "timeline unlocks every deck")

	_check([ScoreTable.points("three_of_a_kind"), ScoreTable.points("run_4"), ScoreTable.points("double_run_4")], [45, 55, 60], "scoring table matches the tracker")
	_check(ScoreTable.mult("fifteen"), 1, "base mult is 1")

	print("test_item_data: %s" % ("PASS" if failures == 0 else "FAIL (%d)" % failures))
	quit(1 if failures > 0 else 0)
