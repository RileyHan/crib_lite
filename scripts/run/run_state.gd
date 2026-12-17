class_name RunState
extends RefCounted

# Tracks one roguelite run: stages, encounter selection, currency, and the run outcome.
# Gameplay only; no UI.

signal stage_started(stage_number: int)
signal encounter_started(encounter: Encounter)
signal currency_changed(amount: int)
signal stage_cleared(stage_number: int)
signal run_finished(won: bool)
signal perk_gained(perk: PerkData)
signal shop_opened(shop: Shop)
signal upgrade_shop_opened(shop: UpgradeShop)
signal deck_unlocked(deck_id: String)

enum Phase { SELECTING, IN_ENCOUNTER, SHOP, WON, LOST, STARTER_PERK, STARTER_PEG, STARTER_RELIC }

var config: RunConfig
var phase: Phase = Phase.SELECTING
var perks := PerkManager.new()
var loadout: ScoreLoadout
# Account profile that receives Career Points from every encounter of this run (null = not tracked).
var career: CareerProgression:
	set(value):
		career = value
		_capacity = null
		if career != null and loadout != null:
			loadout.slot_limit = func() -> int: return capacity_track().standard_capacity() + DeckCatalog.peg_slot_bonus(deck_id())
# True once this run's Stage 1 boss is beaten; pegs cannot be bought before that. Resets with every new run.
var boss_defeated := false
var _capacity: CapacityTrack
var shop: Shop
var upgrade_shop: UpgradeShop
var starter_offer: Array[PerkData] = []
var starter_peg_offer: Array[PegData] = []
var starter_relic_offer: Array[RelicData] = []
var stage_index := 0
var currency := 0
var encounters_won := 0
var stages_cleared := 0
var current_encounter: Encounter
var current_data: EncounterData
var regular_encounters: Array[EncounterData] = []
var boss_encounter: EncounterData
var completed_ids: Array[String] = []
var skips_this_stage := 0
var player_deck: CardDeck
var opponent_deck: CardDeck
var _rng: RandomNumberGenerator
var _stage_rng_state := 0
# The deck/relic configuration this run was started with; saved so Gambler's relic never rerolls.
var setup: RunSetup
var _loss_charged_attempt := 0


func _init(run_config: RunConfig, player: CardDeck, opponent: CardDeck, rng: RandomNumberGenerator = null) -> void:
	config = run_config
	player_deck = player
	opponent_deck = opponent
	_rng = rng
	if _rng == null:
		_rng = RandomNumberGenerator.new()
		_rng.randomize()
	currency = config.starting_currency
	if config.chips_mult:
		loadout = ScoreLoadout.new(CribbageRound.PLAYER_ID, _rng)
		loadout.coins_provider = func() -> int: return currency
		loadout.currency_sink = func(amount: int) -> void: _add_currency(amount)
		loadout.deck_card_provider = func() -> void: player_deck.add_card(_rng.randi_range(1, 13), _rng.randi_range(0, 3) as PlayingCard.Suit)
		for peg in config.starting_pegs:
			loadout.add_peg(peg)
		for relic in config.starting_relics:
			if not loadout.has_relic(relic.id):
				loadout.add_relic(relic)
		currency += loadout.start_currency_bonus()
	perks.perk_added.connect(func(perk: PerkData) -> void: perk_gained.emit(perk))
	starter_offer = config.starter_offer(_rng)
	starter_peg_offer = config.starter_peg_offer(_rng)
	starter_relic_offer = config.starter_relic_offer(_rng)
	if not starter_relic_offer.is_empty():
		starter_peg_offer.clear()
		phase = Phase.STARTER_RELIC
	elif not starter_peg_offer.is_empty():
		phase = Phase.STARTER_PEG
	elif starter_offer.is_empty():
		_begin_stage()
	else:
		phase = Phase.STARTER_PERK


# Chips x Mult mode: takes the one relic kept for the whole run and begins the first stage.
func choose_starter_relic(relic: RelicData) -> bool:
	if phase != Phase.STARTER_RELIC or not starter_relic_offer.has(relic):
		return false
	loadout.add_relic(relic)
	if relic.hook == "start_currency":
		currency += relic.amount
	starter_relic_offer.clear()
	_begin_stage()
	return true


# Chips x Mult mode: takes the chosen starting peg and begins the first stage.
func choose_starter_peg(peg: PegData) -> bool:
	if phase != Phase.STARTER_PEG or not starter_peg_offer.has(peg):
		return false
	loadout.add_peg(peg)
	starter_peg_offer.clear()
	_begin_stage()
	return true


# Takes the free starter perk and begins the first stage.
func choose_starter_perk(perk: PerkData) -> bool:
	if phase != Phase.STARTER_PERK or not starter_offer.has(perk):
		return false
	perks.add_perk(perk)
	starter_offer.clear()
	_begin_stage()
	return true


func stage_number() -> int:
	return stage_index + 1


func is_over() -> bool:
	return phase == Phase.WON or phase == Phase.LOST


func completed_in_stage() -> int:
	var count := 0
	for data in regular_encounters:
		if completed_ids.has(data.id):
			count += 1
	if boss_encounter != null and completed_ids.has(boss_encounter.id):
		count += 1
	return count


func is_boss(data: EncounterData) -> bool:
	return data == boss_encounter


# Regular encounters not yet beaten, plus the boss once enough encounters are complete to challenge it.
func available_encounters() -> Array[EncounterData]:
	var options: Array[EncounterData] = []
	if phase != Phase.SELECTING:
		return options
	for data in regular_encounters:
		if not completed_ids.has(data.id):
			options.append(data)
	if boss_encounter != null and boss_unlocked():
		options.append(boss_encounter)
	return options


func boss_unlocked() -> bool:
	return completed_in_stage() >= config.min_encounters_per_stage - 1


# Only regular encounters can be skipped, a limited number of times per stage, and never the last unplayed one.
func can_skip(data: EncounterData) -> bool:
	if phase != Phase.SELECTING or is_boss(data) or not available_encounters().has(data):
		return false
	return skips_this_stage < config.max_skips_per_stage and completed_in_stage() + 1 < regular_encounters.size()


func skip_encounter(data: EncounterData) -> bool:
	if not can_skip(data):
		return false
	completed_ids.append(data.id)
	skips_this_stage += 1
	_add_currency(config.skip_reward)
	return true


func select_encounter(data: EncounterData) -> Encounter:
	if phase != Phase.SELECTING or not available_encounters().has(data):
		return null
	current_data = data
	current_encounter = Encounter.new(data, player_deck, opponent_deck, CribbageRound.PLAYER_ID, _rng, perks)
	current_encounter.loadout = loadout
	current_encounter.career = career
	current_encounter.capacity = capacity_track()
	current_encounter.deck_id = deck_id()
	current_encounter.is_boss = is_boss(data)
	current_encounter.deck_unlocked.connect(func(id: String) -> void: deck_unlocked.emit(id))
	_loss_charged_attempt = 0
	if loadout != null:
		loadout.begin_encounter()
	phase = Phase.IN_ENCOUNTER
	encounter_started.emit(current_encounter)
	return current_encounter


# Resolves the current encounter. A win pays the reward and may clear the stage or the run.
# A loss leaves the encounter waiting for a paid retry, or ends the run if the player cannot afford one.
var scavenger_reward: TokenData


func finish_encounter() -> Phase:
	if phase != Phase.IN_ENCOUNTER or current_encounter == null or not current_encounter.is_finished():
		return phase
	if current_encounter.outcome == Encounter.Outcome.LOST and _loss_charged_attempt != current_encounter.attempts:
		_loss_charged_attempt = current_encounter.attempts
	if current_encounter.outcome == Encounter.Outcome.WON:
		var winnings := current_encounter.reward()
		if owns_payday():
			winnings += PAYDAY_BONUS
		if loadout != null:
			winnings += loadout.encounter_payout()
			if loadout.has_hook("double_rewards"):
				winnings *= 2
		_add_currency(winnings)
		if loadout != null:
			loadout.resolve_encounter_tokens()
			if loadout.scavenger_active:
				loadout.scavenger_active = false
				_grant_scavenger_token()
		completed_ids.append(current_data.id)
		encounters_won += 1
		var was_boss := is_boss(current_data)
		if was_boss:
			boss_defeated = true
		current_encounter = null
		current_data = null
		if was_boss:
			_clear_stage()
		else:
			phase = Phase.SELECTING
	elif loadout != null and current_encounter.can_retry() and loadout.consume_protection(is_boss(current_data)):
		_restart_encounter()
	elif not can_retry_with_item():
		_end_run(false)
	return phase


# Retries come only from items: Insurance, Replay or Safety Net (boss only). Money never buys a retry.
func can_retry_with_item() -> bool:
	return current_encounter != null and current_encounter.can_retry() and loadout != null \
		and loadout.protection_available(is_boss(current_data))


func retry_encounter() -> bool:
	if phase != Phase.IN_ENCOUNTER or not can_retry_with_item():
		return false
	if not loadout.consume_protection(is_boss(current_data)):
		return false
	return _restart_encounter()


# Resets the lost encounter and the loadout's per-encounter state so the retry starts clean.
func _restart_encounter() -> bool:
	if not current_encounter.retry():
		return false
	if loadout != null:
		loadout.begin_encounter()
	return true


# Spends currency (for example in the shop). Returns false without changing anything if the player cannot afford it.
# Adds currency from a source outside the encounter rewards (tokens).
func grant(amount: int) -> void:
	_add_currency(amount)


func spend(amount: int) -> bool:
	if amount < 0 or amount > currency:
		return false
	_add_currency(-amount)
	return true


func leave_shop() -> bool:
	if phase != Phase.SHOP:
		return false
	shop = null
	upgrade_shop = null
	stage_index += 1
	_begin_stage()
	return true


# Scavenger: a random Common or Uncommon token (never Scavenger itself).
func _grant_scavenger_token() -> void:
	var options: Array[TokenData] = []
	for token in config.token_pool:
		if token.kind != "scavenger" and int(token.rarity) <= int(PegData.Rarity.UNCOMMON) and (career == null or career.is_unlocked(token.id)):
			options.append(token)
	if not options.is_empty():
		var reward := options[_rng.randi_range(0, options.size() - 1)]
		loadout.add_token(reward)
		scavenger_reward = reward


func abandon_run() -> void:
	if not is_over():
		_end_run(false)


func _begin_stage() -> void:
	_stage_rng_state = _rng.state
	var stage := config.build_stage(stage_index, _rng)
	regular_encounters.assign(stage["regular"])
	boss_encounter = stage["boss"]
	skips_this_stage = 0
	phase = Phase.SELECTING
	stage_started.emit(stage_number())


func _clear_stage() -> void:
	stages_cleared += 1
	stage_cleared.emit(stages_cleared)
	if stages_cleared >= config.stage_count:
		_end_run(true)
	else:
		phase = Phase.SHOP
		_open_shop()


func capacity_track() -> CapacityTrack:
	if _capacity == null and career != null:
		_capacity = CapacityTrack.new(career, func() -> int: return loadout.pegs.size() if loadout != null else 0)
		_capacity.owns_peg = func(id: String) -> bool: return loadout != null and loadout.owns_peg(id)
	return _capacity


# Pegs the shop may stock: permanently unlocked, and only once this run's Stage 1 boss is beaten.
func shop_pegs() -> Array[PegData]:
	var pegs: Array[PegData] = []
	if not boss_defeated:
		return pegs
	for peg in config.peg_pool:
		if career == null or career.is_unlocked(peg.id):
			pegs.append(peg)
	return pegs


const PAYDAY_BONUS := 15


# Payday! (PEG-027): +$15 for winning a match in two hands or fewer. Counted before Royal Seal doubles winnings.
func owns_payday() -> bool:
	return loadout != null and loadout.has_peg("PEG-027") and current_encounter.hands_played <= 2


func deck_id() -> String:
	return setup.deck_id if setup != null else ""


func shop_tokens() -> Array[TokenData]:
	var tokens: Array[TokenData] = []
	if not DeckCatalog.tokens_allowed(deck_id()):
		return tokens
	for token in config.token_pool:
		if career == null or career.is_unlocked(token.id):
			tokens.append(token)
	return tokens


func _open_shop() -> void:
	var shop_config := config.shop_config if config.shop_config != null else ShopConfig.new()
	if config.chips_mult:
		var pegs: Array[PegData] = config.peg_pool
		var relics: Array[RelicData] = config.unlocked_relics()
		var tokens: Array[TokenData] = config.token_pool if DeckCatalog.tokens_allowed(deck_id()) else []
		if career != null:
			pegs = shop_pegs()
			tokens = shop_tokens()
			relics = []
		upgrade_shop = UpgradeShop.new(shop_config, pegs, relics, loadout, stage_number(), func() -> int: return currency, spend, func(amount: int) -> void: _add_currency(amount), _rng, tokens)
		upgrade_shop.relics_sellable = false
		upgrade_shop_opened.emit(upgrade_shop)
		return
	shop = Shop.new(shop_config, config.perk_pool, perks, stage_number(), func() -> int: return currency, spend, func(amount: int) -> void: _add_currency(amount), _rng)
	shop_opened.emit(shop)


func _end_run(won: bool) -> void:
	if won and career != null:
		career.record_run_win()
	phase = Phase.WON if won else Phase.LOST
	if loadout != null:
		loadout.end_run()
	current_encounter = null
	current_data = null
	run_finished.emit(won)


func _add_currency(amount: int) -> void:
	currency += amount
	currency_changed.emit(currency)


func _announce(ids: Array[String]) -> void:
	for id in ids:
		deck_unlocked.emit(id)
