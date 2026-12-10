class_name UpgradeShop
extends RefCounted

# Between-stage shop for Chips x Mult runs. Sells pegs and relics (PegData / RelicData) into the player's
# ScoreLoadout. Gameplay only; no UI. Talks to the run through funds/spend/earn callables.

signal offers_changed
signal item_purchased(item: Resource, price: int)
signal item_sold(item: Resource, refund: int)
signal rerolled(cost: int)

var config: ShopConfig
var stage_number := 1
var offers: Array[Resource] = []
var reroll_count := 0
# False in a real run: the single starting relic can never be sold.
var relics_sellable := true
var price_multiplier := 1.0
var _free_reroll_used := false
var _pool: Array[Resource] = []
var _loadout: ScoreLoadout
var _funds: Callable
var _spend: Callable
var _earn: Callable
var _rng: RandomNumberGenerator


func _init(shop_config: ShopConfig, pegs: Array[PegData], relics: Array[RelicData], loadout: ScoreLoadout, stage: int, funds: Callable, spend: Callable, earn: Callable, rng: RandomNumberGenerator, tokens: Array[TokenData] = []) -> void:
	config = shop_config
	for peg in pegs:
		_pool.append(peg)
	for relic in relics:
		_pool.append(relic)
	for token in tokens:
		_pool.append(token)
	_loadout = loadout
	stage_number = stage
	_funds = funds
	_spend = spend
	_earn = earn
	_rng = rng
	_loadout.begin_shop()
	_generate()


static func kind_of(item: Resource) -> String:
	return "Peg" if item is PegData else ("Token" if item is TokenData else "Relic")


func owns(item: Resource) -> bool:
	if item is PegData:
		return _loadout.owns_peg(item.id)
	if item is TokenData:
		return false
	return _loadout.has_relic(item.id)


func price_of(item: Resource) -> int:
	return maxi(roundi(float(_loadout.discounted_price(_raw_price(item))) * price_multiplier), 1)


func _raw_price(item: Resource) -> int:
	# Tracker items carry an explicit shop price, so only stage growth applies.
	var scale := 1.0 + config.stage_price_growth * float(stage_number - 1)
	return maxi(roundi(float(item.base_price) * scale), 1)


func sell_price_of(item: Resource) -> int:
	return floori(float(_raw_price(item)) * config.sell_ratio)


func reroll_cost() -> int:
	return config.reroll_base_cost + config.reroll_cost_growth * reroll_count


func can_buy(item: Resource) -> bool:
	return offers.has(item) and not owns(item) and has_room_for(item) and int(_funds.call()) >= price_of(item)


# Pegs need a free equipment slot (sell one or unlock capacity); tokens need a free token slot.
func has_room_for(item: Resource) -> bool:
	if item is PegData:
		return _loadout.free_slots() > 0 or ScoreLoadout.is_capacity_peg(item.id)
	if item is TokenData:
		return _loadout.token_slots_free() > 0
	return true


func buy(item: Resource) -> bool:
	if not can_buy(item):
		return false
	var price := price_of(item)
	if not _spend.call(price):
		return false
	if item is PegData:
		_loadout.add_peg(item)
	elif item is TokenData:
		_loadout.add_token(item)
	else:
		_loadout.add_relic(item)
		var bonus: int = item.amount if item.hook == "start_currency" else 0
		if bonus > 0:
			_earn.call(bonus)
	if price < _raw_price(item):
		_loadout.use_discount()
	offers.erase(item)
	item_purchased.emit(item, price)
	offers_changed.emit()
	return true


func can_sell(item: Resource) -> bool:
	if item is RelicData and not relics_sellable:
		return false
	return config.sell_ratio > 0.0 and not item is TokenData and owns(item)


func sell(item: Resource) -> bool:
	if not can_sell(item):
		return false
	var refund := sell_price_of(item)
	if item is PegData:
		_loadout.remove_peg(item.id)
	else:
		_loadout.remove_relic(item.id)
	_earn.call(refund)
	item_sold.emit(item, refund)
	return true


# Lucky Break token: rerolls the stock without charging or counting toward the reroll price.
func free_reroll() -> bool:
	if _candidates().is_empty():
		return false
	_generate()
	return true


func can_reroll() -> bool:
	return int(_funds.call()) >= reroll_cost() and not _candidates().is_empty()


func has_free_reroll() -> bool:
	return not _free_reroll_used and _loadout.has_hook("collectors_case")


func reroll() -> bool:
	if has_free_reroll() and not _candidates().is_empty():
		_free_reroll_used = true
		_generate()
		rerolled.emit(0)
		return true
	if not can_reroll():
		return false
	var cost := reroll_cost()
	if not _spend.call(cost):
		return false
	reroll_count += 1
	_generate()
	rerolled.emit(cost)
	return true


func _candidates() -> Array[Resource]:
	var list: Array[Resource] = []
	for item in _pool:
		if not owns(item):
			list.append(item)
	return list


func _generate() -> void:
	var candidates := _candidates()
	var token_candidates: Array[Resource] = []
	var other_candidates: Array[Resource] = []
	for item in candidates:
		if item is TokenData:
			token_candidates.append(item)
		else:
			other_candidates.append(item)
	offers.clear()
	var count := config.offer_count + _loadout.hook_amount("collectors_case")
	while offers.size() < count and not other_candidates.is_empty():
		offers.append(_draw(other_candidates))
	# Every shop stocks its own token slots on top of the peg and relic offers.
	var token_offers := 0
	while token_offers < config.token_offer_count and not token_candidates.is_empty():
		offers.append(_draw(token_candidates))
		token_offers += 1
	offers_changed.emit()


# Picks a rarity by weight among rarities still available, then a random item of that rarity.
func _draw(candidates: Array[Resource]) -> Resource:
	var present: Array[int] = []
	var total := 0
	for rarity in range(PegData.Rarity.size()):
		for item in candidates:
			if int(item.rarity) == rarity:
				present.append(rarity)
				total += config.weight_for(rarity)
				break
	if total <= 0:
		return candidates.pop_at(_rng.randi_range(0, candidates.size() - 1))
	var roll := _rng.randi_range(1, total)
	var chosen_rarity: int = present[0]
	for rarity in present:
		roll -= config.weight_for(rarity)
		if roll <= 0:
			chosen_rarity = rarity
			break
	var of_rarity: Array[Resource] = []
	for item in candidates:
		if int(item.rarity) == chosen_rarity:
			of_rarity.append(item)
	var pick: Resource = of_rarity[_rng.randi_range(0, of_rarity.size() - 1)]
	candidates.erase(pick)
	return pick
