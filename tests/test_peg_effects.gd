extends SceneTree

# Peg effects that run through the ScoringEngine (PEG-002..016, 018, 022..024, 029, 030) plus Payday (PEG-027).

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
	_check(_score("PEG-015", [fifteen, pair]), base_fifteen * 3 + base_pair * 3, "Strong Start gives +2 mult to the first event and keeps it for the hand")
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

	var rng := RandomNumberGenerator.new()
	rng.seed = 2
	var run := RunState.new(load("res://resources/run/run_default.tres"), preload("res://scripts/gameplay/deck.gd").new("player"), preload("res://scripts/gameplay/deck.gd").new("opponent"), rng)
	run.select_encounter(run.available_encounters()[0])
	run.loadout.add_peg(_peg("PEG-027"))
	_check(run.owns_payday(), true, "Payday: a fresh match counts as two hands or fewer")

	print("test_peg_effects: ", "all passed" if failures == 0 else "%d FAILED" % failures)
	quit(1 if failures > 0 else 0)
