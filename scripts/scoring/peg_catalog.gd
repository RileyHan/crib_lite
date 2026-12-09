class_name PegCatalog
extends RefCounted

# The 30 pegs of docs/Skunked Item Tracker.xlsx (PEG-001..030), written to resources/pegs by tools/generate_items.gd.
# Names and effect text come from ItemDefinitions. Effects are not built yet, so pegs carry no effect data.
# Rarity and price are TBD in the tracker, so the defaults below apply.

const PRICES := [4, 7, 11, 16]
const COUNT := 30


static func all() -> Array[PegData]:
	var pegs: Array[PegData] = []
	for number in range(1, COUNT + 1):
		pegs.append(_peg(number))
	return pegs


static func _peg(number: int) -> PegData:
	var peg := PegData.new()
	peg.id = "PEG-%03d" % number
	var definition := ItemDefinitions.get_def(peg.id)
	peg.display_name = definition.get("name", peg.id)
	peg.description = definition.get("effect", "")
	peg.rarity = int(definition.get("rarity", 0))
	peg.base_price = int(definition.get("price", PRICES[peg.rarity]))
	peg.effects = [] as Array[ScoreEffectData]
	return peg