class_name RelicCatalog
extends RefCounted

# The 6 relics of docs/Skunked Item Tracker.xlsx (REL-001..006), written to resources/relics by tools/generate_items.gd.
# Names and effect text come from ItemDefinitions. Rarity comes from the tracker; it has no relic price yet, so PRICES (by rarity) applies.
# Hooks: extra_hand, peeping_tom, extra_card, double_rewards (RunState), collectors_case (UpgradeShop), replay (ScoreLoadout).

const PRICES := [5, 7, 10, 14, 18]


static func all() -> Array[RelicData]:
	var relics: Array[RelicData] = []
	relics.append(_relic(1, "extra_hand", 1))
	relics.append(_relic(2, "peeping_tom", 1))
	relics.append(_relic(3, "extra_card", 1))
	relics.append(_relic(4, "double_rewards", 2))
	relics.append(_relic(5, "collectors_case", 1))
	relics.append(_relic(6, "replay", 1))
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