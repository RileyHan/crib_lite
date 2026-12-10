extends SceneTree

# RunFactory: deck -> relic -> run. Fresh state, one locked relic and the chosen deck applied.

const RunDefault = preload("res://resources/run/run_default.tres")

var failures := 0


func _check(actual: Variant, expected: Variant, label: String) -> void:
	if actual != expected:
		push_error("FAIL %s: expected %s, got %s" % [label, str(expected), str(actual)])
		failures += 1


func _initialize() -> void:
	var career := CareerProgression.new()
	var setup := RunSetup.new(career, 99)
	_check(RunFactory.create(setup, RunDefault, career), null, "unstarted setup makes no run")
	setup.select_deck("DECK-001")
	setup.select_relic("REL-001")
	setup.start()
	var run := RunFactory.create(setup, RunDefault, career)
	_check(run != null, true, "run created")
	_check(run.phase, RunState.Phase.SELECTING, "run starts at encounter selection")
	_check(run.loadout.relics.size(), 1, "exactly one relic")
	_check(run.loadout.relics[0].id, "REL-001", "REL-001 equipped")
	_check(run.loadout.pegs.size(), 0, "zero pegs equipped")
	_check(run.loadout.tokens.size(), 0, "zero tokens")
	_check(run.boss_defeated, false, "Stage 1 peg gate closed")
	_check(run.capacity_track().standard_capacity(), 5, "five base slots")
	_check(run.player_deck.size(), 52, "standard deck")
	_check(RunDefault.starting_relics.size() <= 1, true, "base config untouched")

	career.add_points(250000)
	var trade := RunSetup.new(career, 7)
	trade.select_deck("DECK-004")
	trade.select_relic("REL-001")
	trade.start()
	var trun := RunFactory.create(trade, RunDefault, career)
	_check(trun.loadout.slot_capacity(), 7, "Trade Off grants +2 peg slots")
	_check(run.loadout.slot_capacity(), 5, "other decks keep five slots")
	_check(trun.shop_tokens().size(), 0, "Trade Off cannot use tokens")
	_check(run.shop_tokens().size() > 0, true, "other decks can use tokens")

	var second := RunFactory.create(setup, RunDefault, career)
	_check(second.loadout.relics.size(), 1, "second run does not stack relics")
	_check(second.loadout != run.loadout, true, "separate loadouts")

	print("test_run_factory: ", "all passed" if failures == 0 else "%d FAILED" % failures)
	quit(1 if failures > 0 else 0)
