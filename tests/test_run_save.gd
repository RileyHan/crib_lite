extends SceneTree

# Run save/load: configuration, loadout, capacity, stage progress and the RNG stream survive a round trip.

const DeckScript = preload("res://scripts/gameplay/deck.gd")

var failures := 0
var config: RunConfig = load("res://resources/run/run_default.tres")


func _check(actual: Variant, expected: Variant, label: String) -> void:
	if actual != expected:
		push_error("FAIL %s: expected %s, got %s" % [label, str(expected), str(actual)])
		failures += 1


func _win(run: RunState, data: EncounterData) -> void:
	run.select_encounter(data)
	var encounter := run.current_encounter
	while not encounter.is_finished():
		var round_state := encounter.start_hand()
		round_state.scores = {"player": 2000, "opponent": 1}
		round_state.phase = CribbageRound.Phase.DONE
		encounter.finish_hand()
	run.finish_encounter()


func _initialize() -> void:
	var career := CareerProgression.new()
	career.add_points(60000)
	career.unlock_deck("DECK-010")
	var setup := RunSetup.new(career, 4242)
	setup.select_deck("DECK-010")
	setup.start()
	var relic := setup.relic_id
	_check(relic != "", true, "gambler relic assigned")

	var rng := RandomNumberGenerator.new()
	rng.seed = 4242
	var cfg: RunConfig = config.duplicate()
	setup.apply_to(cfg)
	var run := RunState.new(cfg, setup.build_player_deck("player"), CardDeck.new("opponent"), rng)
	run.career = career
	run.setup = setup
	run.player_deck.cards[0].enhancements = {"marked": true}
	_win(run, run.available_encounters()[0])
	run.loadout.add_peg(cfg.peg_pool[0])
	run.loadout.add_peg(cfg.peg_pool[1])
	run.loadout.add_token(cfg.token_pool[0])
	run.loadout.add_peg(_capacity_peg(cfg))
	run.capacity_track().equip("CAP-01", "PEG-076")
	run.boss_defeated = true
	run.currency = 37
	_check(RunSave.can_save(run), true, "saveable between encounters")

	var path := "user://test_run_save.json"
	_check(RunSave.write(run, path), true, "written")
	# The profile changes after the save; the run must not reroll or change.
	career.add_points(100000)
	var loaded := RunSave.restore(RunSave.read(path), cfg, career)
	RunSave.clear(path)
	_check(loaded != null, true, "restored")
	_check(loaded.setup.relic_id, relic, "Gambler relic not rerolled")
	_check(loaded.setup.deck_id, "DECK-010", "deck restored")
	_check(loaded.loadout.relics.size(), 1, "exactly one relic")
	_check(loaded.loadout.relics[0].id, relic, "same relic equipped")
	_check(loaded.currency, 37, "currency")
	_check(loaded.encounters_won, run.encounters_won, "encounters won")
	_check(loaded.completed_ids, run.completed_ids, "completed encounters")
	_check(loaded.boss_defeated, true, "gate state")
	_check(loaded.loadout.pegs.size(), 2, "equipped pegs")
	_check(loaded.loadout.stash.size(), 1, "owned capacity peg")
	_check(loaded.loadout.tokens.size(), 1, "tokens")
	_check(loaded.capacity_track().equipped, {"CAP-01": "PEG-076"}, "capacity equipped")
	_check(loaded.loadout.slot_capacity(), 6, "capacity bonus active")
	_check(loaded.player_deck.cards.size(), run.player_deck.cards.size(), "deck size")
	var enhanced_a := 0
	var enhanced_b := 0
	for card in run.player_deck.cards:
		enhanced_a += 1 if card.enhancements.has("marked") else 0
	for card in loaded.player_deck.cards:
		enhanced_b += 1 if card.enhancements.has("marked") else 0
	_check([enhanced_a, enhanced_b], [1, 1], "card enhancement kept")
	var a: Array = []
	var b: Array = []
	for data in run.available_encounters():
		a.append(data.id)
	for data in loaded.available_encounters():
		b.append(data.id)
	_check(b, a, "same stage encounters")
	_check(loaded.available_encounters()[0].target_score, run.available_encounters()[0].target_score, "same targets")
	_check(loaded._rng.randi(), run._rng.randi(), "RNG stream continues identically")
	_check(RunSave.can_save(null), false, "null not saveable")
	print("test_run_save: %s" % ("PASS" if failures == 0 else "FAIL (%d)" % failures))
	quit(1 if failures > 0 else 0)


func _capacity_peg(cfg: RunConfig) -> PegData:
	for peg in cfg.peg_pool:
		if peg.id == "PEG-076":
			return peg
	var made := PegData.new()
	made.id = "PEG-076"
	cfg.peg_pool.append(made)
	return made
