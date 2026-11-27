extends SceneTree

# RunFactory: deck -> relic -> run. Fresh state, one locked relic, deck funds and composition applied.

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
	setup.select_relic("REL-011")
	setup.start()
	var run := RunFactory.create(setup, RunDefault, career)
	_check(run != null, true, "run created")
	_check(run.phase, RunState.Phase.SELECTING, "run starts at encounter selection")
	_check(run.loadout.relics.size(), 1, "exactly one relic")
	_check(run.loadout.relics[0].id, "REL-011", "REL-011 equipped")
	_check(run.loadout.pegs.size(), 0, "zero pegs equipped")
	_check(run.loadout.tokens.size(), 0, "zero tokens")
	_check(run.boss_defeated, false, "Stage 1 peg gate closed")
	_check(run.capacity_track().standard_capacity(), 5, "five base slots")
	_check(run.player_deck.size(), 52, "standard deck")
	_check(RunDefault.starting_relics.size() <= 1, true, "base config untouched")

	career.unlock_deck("DECK-010")
	var gambler := RunSetup.new(career, 5)
	gambler.select_deck("DECK-010")
	gambler.start()
	var base_funds: int = RunDefault.starting_currency
	var grun := RunFactory.create(gambler, RunDefault, career)
	_check(grun.loadout.relics[0].id, gambler.relic_id, "gambler relic applied")
	_check(grun.currency <= maxi(0, base_funds - 5) + 20, true, "gambler funds reduced")

	var second := RunFactory.create(setup, RunDefault, career)
	_check(second.loadout.relics.size(), 1, "second run does not stack relics")
	_check(second.loadout != run.loadout, true, "separate loadouts")

	print("test_run_factory: ", "all passed" if failures == 0 else "%d FAILED" % failures)
	quit(1 if failures > 0 else 0)
