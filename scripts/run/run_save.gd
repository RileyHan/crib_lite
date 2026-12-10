class_name RunSave
extends RefCounted

# Serialises one run between encounters (encounter select or shop) and restores it. The run configuration (deck, relic,
# seed), loadout, Capacity Track and stage are stored by stable item IDs; the stage is rebuilt from the saved RNG state.
# The relic is restored from the saved ID and is never rerolled.

const VERSION := 1
const DEFAULT_PATH := "user://run.json"


static func can_save(run: RunState) -> bool:
	return run != null and (run.phase == RunState.Phase.SELECTING or run.phase == RunState.Phase.SHOP)


static func snapshot(run: RunState) -> Dictionary:
	if not can_save(run):
		return {}
	var loadout := run.loadout
	var cards: Array = []
	for card in run.player_deck.cards:
		cards.append({"rank": card.rank, "suit": int(card.suit), "enh": card.enhancements.duplicate(), "second": card.second_suit, "bonus": card.value_bonus})
	var data := {
		"version": VERSION,
		"setup": run.setup.to_dict() if run.setup != null else {},
		"phase": int(run.phase),
		"stage_index": run.stage_index,
		"currency": run.currency,
		"encounters_won": run.encounters_won,
		"stages_cleared": run.stages_cleared,
		"completed": run.completed_ids.duplicate(),
		"skips": run.skips_this_stage,
		"boss_defeated": run.boss_defeated,
		"rng_seed": run._rng.seed,
		"rng_state": run._rng.state,
		"stage_rng_state": run._stage_rng_state,
		"deck": cards,
	}
	if loadout != null:
		data["loadout"] = {
			"pegs": _ids(loadout.pegs),
			"stash": _ids(loadout.stash),
			"relics": _ids(loadout.relics),
			"tokens": _ids(loadout.tokens),
			"insurance": loadout.insurance_active,
			"voucher": loadout.voucher_active,
			"scavenger": loadout.scavenger_active,
			"protection_used": loadout.protection_used,
			"replay_used": loadout.replay_used,
			"peg_matches": loadout.state.peg_matches,
			"enhanced": loadout.enhanced,
			"powered": loadout.powered,
		}
	if run.capacity_track() != null:
		data["capacity"] = run.capacity_track().to_dict()
	return data


# Rebuilds a run from a snapshot. Returns null if the snapshot is unusable.
static func restore(data: Dictionary, config: RunConfig, career: CareerProgression) -> RunState:
	if int(data.get("version", 0)) != VERSION:
		return null
	var rng := RandomNumberGenerator.new()
	rng.seed = int(data.get("rng_seed", 0))
	var deck := CardDeck.new(CribbageRound.PLAYER_ID)
	var run := RunState.new(config, deck, CardDeck.new(CribbageRound.OPPONENT_ID), rng)
	run.career = career
	var setup_data: Dictionary = data.get("setup", {})
	if not setup_data.is_empty() and career != null:
		run.setup = RunSetup.new(career, int(setup_data.get("seed", 0)))
		run.setup.from_dict(setup_data)
	deck.cards.clear()
	for entry in data.get("deck", []):
		var card := deck.add_card(int(entry["rank"]), int(entry["suit"]) as PlayingCard.Suit)
		card.enhancements = entry.get("enh", {})
		card.second_suit = int(entry.get("second", -1))
		card.value_bonus = int(entry.get("bonus", 0))
	run.starter_offer.clear()
	run.starter_peg_offer.clear()
	run.starter_relic_offer.clear()
	run.stage_index = int(data.get("stage_index", 0))
	run.currency = int(data.get("currency", 0))
	run.encounters_won = int(data.get("encounters_won", 0))
	run.stages_cleared = int(data.get("stages_cleared", 0))
	run.skips_this_stage = int(data.get("skips", 0))
	run.boss_defeated = bool(data.get("boss_defeated", false))
	run.completed_ids.clear()
	for id in data.get("completed", []):
		run.completed_ids.append(str(id))
	var loadout := run.loadout
	if loadout != null and data.has("loadout"):
		var saved: Dictionary = data["loadout"]
		loadout.pegs.clear()
		loadout.stash.clear()
		loadout.relics.clear()
		loadout.tokens.clear()
		loadout.pegs.assign(_find(saved.get("pegs", []), config.peg_pool))
		loadout.stash.assign(_find(saved.get("stash", []), config.peg_pool))
		loadout.relics.assign(_find(saved.get("relics", []), config.relic_pool))
		loadout.tokens.assign(_find(saved.get("tokens", []), config.token_pool))
		loadout.insurance_active = bool(saved.get("insurance", false))
		loadout.voucher_active = bool(saved.get("voucher", false))
		loadout.scavenger_active = bool(saved.get("scavenger", false))
		loadout.protection_used = bool(saved.get("protection_used", false))
		loadout.replay_used = bool(saved.get("replay_used", false))
		loadout.state.peg_matches = (saved.get("peg_matches", {}) as Dictionary).duplicate()
		loadout.enhanced = bool(saved.get("enhanced", false))
		loadout.powered = {}
		for key in saved.get("powered", {}):
			loadout.powered[str(key)] = int(saved["powered"][key])
	if run.capacity_track() != null:
		run.capacity_track().from_dict(data.get("capacity", {}))
	# Rebuild this stage exactly as it was generated, then resume the RNG where it stopped.
	rng.state = int(data.get("stage_rng_state", rng.state))
	run._stage_rng_state = rng.state
	var stage := config.build_stage(run.stage_index, rng)
	run.regular_encounters.assign(stage["regular"])
	run.boss_encounter = stage["boss"]
	rng.state = int(data.get("rng_state", rng.state))
	run.phase = int(data.get("phase", RunState.Phase.SELECTING)) as RunState.Phase
	if run.phase == RunState.Phase.SHOP:
		run._open_shop()
	return run


static func write(run: RunState, path: String = DEFAULT_PATH) -> bool:
	var data := snapshot(run)
	if data.is_empty():
		return false
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		return false
	file.store_string(JSON.stringify(data))
	return true


static func read(path: String = DEFAULT_PATH) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {}
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	return parsed if parsed is Dictionary else {}


static func clear(path: String = DEFAULT_PATH) -> void:
	if FileAccess.file_exists(path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(path))


static func _ids(items: Array) -> Array:
	var ids: Array = []
	for item in items:
		ids.append(item.id)
	return ids


static func _find(ids: Array, pool: Array) -> Array:
	var found: Array = []
	for id in ids:
		for item in pool:
			if item.id == str(id):
				found.append(item)
				break
	return found
