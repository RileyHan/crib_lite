class_name RelicCatalog
extends RefCounted

# The 6 relics of docs/Skunked Item Tracker.xlsx (REL-001..006), written to resources/relics by tools/generate_items.gd.
# Names and effect text come from ItemDefinitions. Rarity and price are TBD in the tracker, so the defaults below apply.
# REL-001..003 reuse existing hooks; REL-004..006 are data only until their effects are built.

const PRICES := [5, 8, 12, 18]


static func all() -> Array[RelicData]:
	var relics: Array[RelicData] = []
	relics.append(_relic(1, "extra_hand", 1))
	relics.append(_relic(2, "peeping_tom", 1))
	relics.append(_relic(3, "extra_card", 1))
	for number in range(4, 7):
		relics.append(_relic(number))
	return relics


static func _relic(number: int, hook := "", amount := 0) -> RelicData:
	var relic := RelicData.new()
	relic.id = "REL-%03d" % number
	var definition := ItemDefinitions.get_def(relic.id)
	relic.display_name = definition.get("name", relic.id)
	relic.description = definition.get("effect", "")
	relic.rarity = int(definition.get("rarity", 0))
	relic.base_price = int(definition.get("price", PRICES[relic.rarity]))
	relic.hook = hook
	relic.amount = amount
	return relic