class_name RunSetup
extends RefCounted

# Pre-run configuration: deck first, then exactly one relic, then the run starts and both are locked.
# Serialisable so a saved run restores the same deck and relic without rerolling.

const STANDARD_RELIC := "REL-001"

var career: CareerProgression
var run_seed := 0
var deck_id := ""
var relic_id := ""
var started := false


func _init(profile: CareerProgression, seed_value: int) -> void:
	career = profile
	run_seed = seed_value


# Relics the player may pick from (unlocked, never locked ones).
func available_relics() -> Array[String]:
	return career.unlocked_ids("relic")


# Step 1. Picking a deck clears any earlier relic choice.
func select_deck(id: String) -> bool:
	if started or not career.is_deck_unlocked(id) or DeckCatalog.get_deck(id).is_empty():
		return false
	deck_id = id
	relic_id = ""
	return true


# Step 2. One relic; may be changed until the run starts.
func select_relic(id: String) -> bool:
	if started or deck_id == "" or not available_relics().has(id):
		return false
	relic_id = id
	return true


func can_start() -> bool:
	return not started and deck_id != "" and relic_id != ""


# Locks deck and relic for the whole run.
func start() -> bool:
	if not can_start():
		return false
	started = true
	return true


func starting_funds(standard_funds: int) -> int:
	return standard_funds


func build_player_deck(owner_id: String) -> CardDeck:
	return DeckCatalog.build(deck_id, owner_id, _rng("deck"))


# Applies the funds and the single relic to a (duplicated) RunConfig. The relic is looked up in config.relic_pool.
func apply_to(config: RunConfig) -> bool:
	if not started:
		return false
	config.starting_currency = starting_funds(config.starting_currency)
	for relic in config.relic_pool:
		if relic.id == relic_id:
			config.starting_relics = [relic] as Array[RelicData]
			return true
	return false


func to_dict() -> Dictionary:
	return {"seed": run_seed, "deck_id": deck_id, "relic_id": relic_id, "started": started}


func from_dict(data: Dictionary) -> void:
	run_seed = int(data.get("seed", run_seed))
	deck_id = str(data.get("deck_id", ""))
	relic_id = str(data.get("relic_id", ""))
	started = bool(data.get("started", false))


# Independent deterministic stream per purpose, so one use never shifts another.
func _rng(purpose: String) -> RandomNumberGenerator:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash("%d:%s" % [run_seed, purpose])
	return rng
