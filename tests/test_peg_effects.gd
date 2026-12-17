extends SceneTree

# Peg effects that run through the ScoringEngine (PEG-002..026 except 025, plus 029 and 030), Payday (PEG-027) and the end-of-hand pegs.

var failures := 0


func _check(actual: Variant, expected: Variant, label: String) -> void:
	if actual != expected:
		push_error("FAIL %s: expected %s, got %s" % [label, str(expected), str(actual)])
		failures += 1


func _peg(id: String) -> PegData:
	for peg in PegCatalog.all():
		if peg.id == id:
			return peg
	return null


func _cards(ranks: Array) -> Array:
	var cards: Array = []
	for rank in ranks:
		cards.append(PlayingCard.new(rank, PlayingCard.Suit.HEARTS, "player"))
	return cards


func _event(type: String, ranks: Array, key := "") -> Dictionary:
	var k := key if key != "" else type
	return {"type": type, "points": ScoreTable.points(k), "cards": _cards(ranks), "description": k, "key": k}


# Total final score of the events with one peg equipped.
func _score(id: String, events: Array, state: ScoreState = null) -> int:
	var rng := RandomNumberGenerator.new()
	rng.seed = 1
	var result := ScoringEngine.score(events, [_peg(id)], [], {"scope": "hand", "state": state if state != null else ScoreState.new(), "rng": rng})
	return int(result["final_score"])


func _result(id: String, events: Array, scope: String, state: ScoreState, extra := {}) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = 1
	var context := {"scope": scope, "state": state, "rng": rng}
	context.merge(extra, true)
	return ScoringEngine.score(events, [_peg(id)], [], context)


func _phase(id: String, events: Array, scope: String, state: ScoreState, extra := {}) -> int:
	return int(_result(id, events, scope, state, extra)["final_score"])


func _suited(suits: Array) -> Array:
	var cards: Array = []
	for suit in suits:
		cards.append(PlayingCard.new(5, suit, "player"))
	return cards


func _initialize() -> void:
	var fifteen := _event("fifteen", [5, 10])
	var pair := _event("pair", [4, 4])
	var run3 := _event("run", [3, 4, 5], "run_3")
	var run5 := _event("run", [3, 4, 5, 6, 7], "run_5")
	var base_fifteen := ScoreTable.points("fifteen")
	var base_pair := ScoreTable.points("pair")

	_check(_score("PEG-002", [fifteen]), base_fifteen + 5, "Bronze 15")
	_check(_score("PEG-002", [pair]), base_pair, "Bronze 15 ignores pairs")
	_check(_score("PEG-003", [pair]), base_pair + 5, "Bronze Pair")
	_check(_score("PEG-004", [run3]), ScoreTable.points("run_3") + 7, "Bronze Run")
	_check(_score("PEG-005", [fifteen]), base_fifteen * 2, "Silver 15 adds +1 mult")
	_check(_score("PEG-006", [pair]), base_pair * 2, "Silver Pair")
	_check(_score("PEG-007", [run3]), ScoreTable.points("run_3") * 2, "Silver Run")

	var state := ScoreState.new()
	_score("PEG-008", [fifteen], state)
	state.end_hand()
	state.end_round()
	state.end_encounter()
	_check(_score("PEG-008", [fifteen], state), base_fifteen * 3, "Gold 15 mult persists across matches and stacks")
	_check(_score("PEG-009", [pair]), base_pair * 2, "Gold Pair")
	_check(_score("PEG-010", [run3]), ScoreTable.points("run_3") * 2, "Gold Run")

	_check(_score("PEG-011", [fifteen]), base_fifteen + 10, "Perfect 15 with two cards")
	_check(_score("PEG-011", [_event("fifteen", [5, 5, 5])]), base_fifteen, "Perfect 15 needs exactly two cards")
	_check(_score("PEG-012", [pair]), base_pair * 2, "Double Trouble")
	_check(_score("PEG-013", [fifteen, pair, run3]), (base_fifteen + base_pair + ScoreTable.points("run_3")) * 11, "Jackpot with three types")
	_check(_score("PEG-013", [fifteen, pair]), base_fifteen + base_pair, "Jackpot needs three types")
	_check(_score("PEG-014", [run3]), ScoreTable.points("run_3"), "Long Road: nothing for a run of 3")
	_check(_score("PEG-014", [run5]), ScoreTable.points("run_5") + 10, "Long Road: +5 per card beyond 3")
	_check(_score("PEG-015", [fifteen, pair]), base_fifteen * 3 + base_pair * 3, "Strong Start gives a permanent +2 mult starting with the first event")
	var go_event := {"type": "go", "points": ScoreTable.POINTS_GO, "cards": _cards([4]), "description": "go", "key": "go"}
	var last_event := {"type": "last_card", "points": ScoreTable.POINTS_LAST_CARD, "cards": _cards([4]), "description": "last_card", "key": "last_card"}
	_check(_score("PEG-015", [go_event, last_event, fifteen]), ScoreTable.POINTS_GO + ScoreTable.POINTS_LAST_CARD + base_fifteen * 3, "Strong Start skips Go and Last Card and waits for a scoring combination")
	var strong := ScoreState.new()
	_score("PEG-015", [fifteen], strong)
	_check(_score("PEG-015", [fifteen], strong), base_fifteen * 3, "Strong Start keeps its +2 but does not add again in the same encounter")
	strong.end_encounter()
	_check(_score("PEG-015", [fifteen], strong), base_fifteen * 5, "Strong Start adds another permanent +2 in the next encounter")
	_check(_score("PEG-016", [pair]), base_pair, "Three's Company ignores plain pairs")
	_check(_score("PEG-016", [_event("three_of_a_kind", [4, 4, 4])]), ScoreTable.points("three_of_a_kind") * 3, "Three's Company")
	_check(_score("PEG-018", [fifteen, pair]), base_fifteen + base_pair * 4, "Last Laugh only on the last event")
	_check(_score("PEG-022", [pair, fifteen]), base_pair + base_fifteen + 5, "Chain Reaction boosts the next item")
	_check(_score("PEG-023", [_event("fifteen", [7, 8])]), base_fifteen, "Five Alive: no five, no bonus")
	_check(_score("PEG-023", [fifteen]), base_fifteen + 10, "Five Alive with a 5 and a ten")
	_check(_score("PEG-024", [pair]), base_pair + 10, "Matching Set")
	_check(_score("PEG-029", [fifteen]), (base_fifteen * 2) / 2, "All Or Nothing doubles points, halves mult")
	_check(_score("PEG-030", [_event("four_of_a_kind", [4, 4, 4, 4])]), ScoreTable.points("four_of_a_kind") * 3, "Can You Share? +2 mult applies to the triggering event")

	var shared := ScoreState.new()
	_score("PEG-030", [_event("four_of_a_kind", [4, 4, 4, 4])], shared)
	_check(_score("PEG-030", [_event("four_of_a_kind", [4, 4, 4, 4])], shared), ScoreTable.points("four_of_a_kind") * 5, "Can You Share? mult is permanent")

	# Phase-aware pegs: 017 No Surprises, 019 Rise and Fall, 020 Neener Neener.
	var phases := ScoreState.new()
	_check(_phase("PEG-017", [fifteen], "pegging", phases), base_fifteen, "No Surprises: nothing before a previous phase")
	_check(_phase("PEG-017", [fifteen], "hand", phases), base_fifteen + 10, "No Surprises: same combination across phases")
	_check(_phase("PEG-017", [fifteen, fifteen], "hand", phases), base_fifteen * 2, "No Surprises: only once per phase")
	var mismatch := ScoreState.new()
	_phase("PEG-017", [fifteen], "pegging", mismatch)
	_check(_phase("PEG-017", [pair], "hand", mismatch), base_pair, "No Surprises: a different combination does not trigger")

	var rise := ScoreState.new()
	_check(_phase("PEG-019", [fifteen], "pegging", rise), base_fifteen * 7, "Rise and Fall starts at +6")
	_check(_phase("PEG-019", [fifteen], "hand", rise), base_fifteen * 12, "Rise and Fall adds again next phase (diminished)")
	var decayed := ScoreState.new()
	decayed.peg_matches["PEG-019"] = 3
	_check(_phase("PEG-019", [fifteen], "hand", decayed), base_fifteen * 4, "Rise and Fall loses 1 per match")
	decayed = ScoreState.new()
	decayed.peg_matches["PEG-019"] = 10
	_check(_phase("PEG-019", [fifteen], "hand", decayed), base_fifteen, "Rise and Fall bottoms out at 0")

	_check(_phase("PEG-020", [fifteen], "hand", ScoreState.new(), {"owns_crib": false}), base_fifteen * 3, "Neener Neener without the crib")
	_check(_phase("PEG-020", [fifteen], "hand", ScoreState.new(), {"owns_crib": true}), base_fifteen, "Neener Neener needs the opponent's crib")
	_check(_phase("PEG-020", [fifteen], "crib", ScoreState.new(), {"owns_crib": false}), base_fifteen, "Neener Neener only counts the hand")

	var flush4 := _event("flush", [2, 3, 4, 5], "four_flush")
	var flush3 := _event("flush", [2, 3, 4], "five_flush")
	flush3["cards"] = _cards([2, 3, 4])
	var plush := _result("PEG-021", [flush4], "hand", ScoreState.new())
	_check(int(plush["next_hand_cards"]), 1, "Plush Flush grants an extra card for a 4-card flush")
	_check(int(_result("PEG-021", [flush3], "hand", ScoreState.new())["next_hand_cards"]), 0, "Plush Flush ignores short flushes")

	var four_suits := _suited([PlayingCard.Suit.HEARTS, PlayingCard.Suit.SPADES, PlayingCard.Suit.CLUBS, PlayingCard.Suit.DIAMONDS])
	var three_suits := _suited([PlayingCard.Suit.HEARTS, PlayingCard.Suit.HEARTS, PlayingCard.Suit.CLUBS, PlayingCard.Suit.DIAMONDS])
	_check(_phase("PEG-026", [fifteen, pair], "hand", ScoreState.new(), {"held_cards": four_suits}), (base_fifteen + base_pair) * 2, "One of Each doubles the hand")
	_check(_phase("PEG-026", [fifteen, pair], "hand", ScoreState.new(), {"held_cards": three_suits}), base_fifteen + base_pair, "One of Each needs all four suits")
	_check(_phase("PEG-026", [fifteen], "hand", ScoreState.new(), {"held_cards": four_suits + [four_suits[0]]}), base_fifteen, "One of Each needs exactly four held cards")

	# End-of-hand pegs: 001 and 025.
	var ender := ScoreLoadout.new()
	ender.pegs.append(_peg("PEG-001"))
	ender.pegs.append(_peg("PEG-025"))
	var empty_hand := ender.end_of_hand_events(0, false)
	_check([empty_hand[0]["points"], empty_hand[1]["points"]], [100, -10], "0-100 pays on a scoreless hand, Runaway penalizes no run")
	var good_hand := ender.end_of_hand_events(12, true)
	_check(good_hand.size(), 1, "0-100 stays quiet after scoring")
	_check(good_hand[0]["points"], 100, "Runaway pays when a run scored")

	var rng := RandomNumberGenerator.new()
	rng.seed = 2
	var run := RunState.new(load("res://resources/run/run_default.tres"), preload("res://scripts/gameplay/deck.gd").new("player"), preload("res://scripts/gameplay/deck.gd").new("opponent"), rng)
	run.select_encounter(run.available_encounters()[0])
	run.loadout.add_peg(_peg("PEG-027"))
	_check(run.owns_payday(), true, "Payday: a fresh match counts as two hands or fewer")
	run.loadout.unequip_peg("PEG-027")
	_check(run.owns_payday(), false, "Payday: a stored peg pays nothing")
	run.loadout.equip_peg("PEG-027")
	_check(run.owns_payday(), true, "Payday: re-equipping restores the bonus")

	ender.unequip_peg("PEG-001")
	ender.unequip_peg("PEG-025")
	_check(ender.end_of_hand_events(0, false).size(), 0, "stored 0-100 and Runaway do nothing")
	ender.equip_peg("PEG-001")
	ender.equip_peg("PEG-025")
	_check(ender.end_of_hand_events(0, false).size(), 2, "re-equipped 0-100 and Runaway work again")

	print("test_peg_effects: ", "all passed" if failures == 0 else "%d FAILED" % failures)
	quit(1 if failures > 0 else 0)
