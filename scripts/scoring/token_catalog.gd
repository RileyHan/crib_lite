class_name TokenCatalog
extends RefCounted

# The 10 tokens of docs/Skunked Item Tracker.xlsx (TOK-001..010), written to resources/tokens by tools/generate_items.gd.
# Names and effect text come from ItemDefinitions. Token effects are not built yet (kind is empty, so using one does nothing).
# Rarity and price are TBD in the tracker, so the defaults apply.

const COUNT := 10
const DEFAULT_PRICE := 5


static func all() -> Array[TokenData]:
	var list: Array[TokenData] = []
	for number in range(1, COUNT + 1):
		list.append(_token(number))
	return list


static func _token(number: int) -> TokenData:
	var token := TokenData.new()
	token.id = "TOK-%03d" % number
	var definition := ItemDefinitions.get_def(token.id)
	token.display_name = definition.get("name", token.id)
	token.description = definition.get("effect", "")
	token.rarity = int(definition.get("rarity", 0)) as PegData.Rarity
	token.base_price = int(definition.get("price", DEFAULT_PRICE))
	return token