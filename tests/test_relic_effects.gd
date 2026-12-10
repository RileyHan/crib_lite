extends SceneTree

# REL-004 Royal Seal, REL-005 Collector's Case and REL-006 Please Play Again.

const DeckScript = preload("res://scripts/gameplay/deck.gd")

var failures := 0
var config: RunConfig = load("res://resources/run/run_default.tres")


func _check(actual: Variant, expected: Variant, label: String) -> void:
	if actual != expected:
		push_error("FAIL %s: expected %s, got %s" % [label, str(expected), str(actual)])
		failures += 1


func _relic(id: String) -> RelicData:
	for relic in RelicCatalog.all():
		if relic.id == id:
			return relic
	return null


func _run(relic_id: String) -> RunState:
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	var run := RunState.new(config, DeckScript.new("player"), DeckScript.new("opponent"), rng)
	if relic_id != "":
		run.loadout.add_relic(_relic(relic_id))
	return run


func _play_out(run: RunState, player_wins: bool) -> void:
	var encounter := run.current_encounter
	while not encounter.is_finished():
		var round_state := encounter.start_hand()
		round_state.scores = {"player": 2000, "opponent": 1} if player_wins else {"player": 1, "opponent": 2000}
		round_state.phase = CribbageRound.Phase.DONE
		encounter.finish_hand()


func _win_reward(relic_id: String) -> int:
	var run := _run(relic_id)
	run.select_encounter(run.available_encounters()[0])
	var before := run.currency
	_play_out(run, true)
	run.finish_encounter()
	return run.currency - before


func _shop_run(relic_id: String) -> RunState:
	var run := _run(relic_id)
	for i in range(2):
		run.select_encounter(run.available_encounters()[0] if i == 0 else run.boss_encounter)
		_play_out(run, true)
		run.finish_encounter()
	run.currency = 100
	return run


func _initialize() -> void:
	var base := _win_reward("")
	_check(base > 0, true, "a win pays something")
	_check(_win_reward("REL-004"), base * 2, "Royal Seal doubles match currency")

	var plain := _shop_run("")
	var case_run := _shop_run("REL-005")
	_check(case_run.upgrade_shop.offers.size(), plain.upgrade_shop.offers.size() + 1, "Collector's Case adds an offer")
	var coins := case_run.currency
	_check(case_run.upgrade_shop.reroll(), true, "first reroll works")
	_check(case_run.currency, coins, "first reroll is free")
	_check(case_run.upgrade_shop.reroll_count, 0, "free reroll does not raise the price")
	_check(case_run.upgrade_shop.reroll(), true, "second reroll works")
	_check(case_run.currency < coins, true, "second reroll costs currency")
	_check(plain.upgrade_shop.has_free_reroll(), false, "no free reroll without the relic")

	var replay := _run("REL-006")
	replay.select_encounter(replay.available_encounters()[0])
	_play_out(replay, false)
	replay.finish_encounter()
	_check(replay.current_encounter.attempts, 2, "first loss is replayed")
	_check(replay.current_encounter.is_finished(), false, "replayed match is back in progress")
	_play_out(replay, false)
	replay.finish_encounter()
	_check(replay.current_encounter == null or replay.current_encounter.attempts == 2, true, "second loss is not replayed")
	_check(replay.loadout.replay_used, true, "replay is single use")

	var none := _run("")
	none.select_encounter(none.available_encounters()[0])
	_play_out(none, false)
	none.finish_encounter()
	_check(none.current_encounter == null or none.current_encounter.attempts == 1, true, "no relic, no replay")

	var open := CribbageRound.new(DeckScript.new("player"), DeckScript.new("opponent"), "player")
	var open_loadout := ScoreLoadout.new()
	open_loadout.add_relic(_relic("REL-003"))
	open.loadout = open_loadout
	open.deal()
	_check(open.hands["player"].size(), 7, "extra card relic deals a 7th card")
	_check(open.discard_count("player"), 2, "only two cards go to the crib")
	var picks: Array[PlayingCard] = [open.hands["player"].cards[0], open.hands["player"].cards[1]]
	_check(open.discard("player", picks), true, "two-card discard accepted")
	_check(open.hands["player"].size(), 5, "extra card stays in the hand")
	open.cut()
	var peek := CribbageRound.new(DeckScript.new("player"), DeckScript.new("opponent"), "player")
	var peek_loadout := ScoreLoadout.new()
	peek_loadout.add_relic(_relic("REL-002"))
	peek.loadout = peek_loadout
	peek.deal()
	var peek_picks: Array[PlayingCard] = [peek.hands["player"].cards[0], peek.hands["player"].cards[1]]
	peek.discard("player", peek_picks)
	var opp_picks: Array[PlayingCard] = [peek.hands["opponent"].cards[0], peek.hands["opponent"].cards[1]]
	peek.discard("opponent", opp_picks)
	peek.cut()
	_check(peek.opponent_revealed, false, "opponent hidden before pegging")
	_check(peek.peek_before_pegging(), true, "Peek-a-boo triggers before pegging")
	_check(peek.opponent_revealed, true, "opponent hand revealed")

	print("test_relic_effects: ", "all passed" if failures == 0 else "%d FAILED" % failures)
	quit(1 if failures > 0 else 0)
