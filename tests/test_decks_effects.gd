extends SceneTree

# Deck effects (DeckRules) and gameplay deck-unlock challenges (DeckChallenges).

var failures := 0


func _check(actual: Variant, expected: Variant, label: String) -> void:
	if actual != expected:
		push_error("FAIL %s: expected %s, got %s" % [label, str(expected), str(actual)])
		failures += 1


func _ev(type: String, key: String, points: int, ranks: Array = []) -> Dictionary:
	var cards: Array[PlayingCard] = []
	for rank in ranks:
		cards.append(PlayingCard.new(rank, PlayingCard.Suit.CLUBS, "player"))
	return {"type": type, "key": key, "points": points, "cards": cards}


func _initialize() -> void:
	var fifteens := [_ev("fifteen", "fifteen", 10), _ev("fifteen", "fifteen", 10), _ev("pair", "pair", 15)]
	_check(DeckRules.adjust_show("DECK-005", fifteens), 20, "Double Down doubles fifteens")
	_check(fifteens[0]["points"], 20, "fifteen now 20")
	_check(fifteens[2]["points"], 15, "pair unchanged")
	_check(DeckRules.adjust_show("DECK-001", [_ev("fifteen", "fifteen", 10)]), 0, "standard deck unchanged")

	var runs := [_ev("run", "run_3", 20, [4, 5, 6]), _ev("run", "run_4", 40, [3, 4, 5, 6])]
	_check(DeckRules.adjust_show("DECK-006", runs), 17, "Run It scales by (n+1)/n")
	_check([runs[0]["points"], runs[1]["points"]], [27, 50], "run totals")
	var double_run := [_ev("run", "double_run_3", 25, [4, 4, 5, 6])]
	_check(DeckRules.adjust_show("DECK-006", double_run), 8, "double run counts distinct ranks")

	var pairs := [_ev("pair", "pair", 15), _ev("three_of_a_kind", "three_of_a_kind", 35), _ev("four_of_a_kind", "four_of_a_kind", 175)]
	DeckRules.adjust_show("DECK-007", pairs)
	_check([pairs[0]["points"], pairs[1]["points"], pairs[2]["points"]], [23, 41, 175], "Pair of Knuckles")

	_check([DeckRules.peg_bonus("DECK-008", 1), DeckRules.peg_bonus("DECK-008", 2), DeckRules.peg_bonus("DECK-008", 3), DeckRules.peg_bonus("DECK-008", 4)], [0, 1, 1, 2], "Peg Leg rounds down")
	_check(DeckRules.peg_bonus("DECK-001", 4), 0, "no bonus without Peg Leg")

	_check(DeckCatalog.starting_funds_delta("DECK-009"), 20, "Rich +20")
	_check(DeckCatalog.starting_funds_delta("DECK-011"), 15, "House +15")
	_check(DeckRules.starting_debt("DECK-011"), 20, "House debt")
	_check(DeckRules.price_multiplier("DECK-009"), 1.1, "Rich prices")
	_check([DeckRules.encounter_money("DECK-012", true), DeckRules.encounter_money("DECK-012", false)], [5, -5], "Bounty")

	var player := CardDeck.new("player")
	var opponent := CardDeck.new("opponent")
	var pegging := Pegging.new({"player": [PlayingCard.new(5, PlayingCard.Suit.CLUBS, "player")] as Array[PlayingCard], "opponent": [PlayingCard.new(10, PlayingCard.Suit.CLUBS, "opponent")] as Array[PlayingCard]}, "opponent")
	pegging.deck_id = "DECK-008"
	pegging.play("opponent", pegging.hands["opponent"][0])
	var res := pegging.play("player", pegging.hands["player"][0])
	var fifteen_points := 0
	for event in res["events"]:
		if event["type"] == "fifteen":
			fifteen_points = event["points"]
	_check(fifteen_points, 15, "Peg Leg boosts a pegged fifteen by half")

	var round := CribbageRound.new(player, opponent, "opponent")
	round.deck_id = "DECK-016"
	round.deal(RandomNumberGenerator.new())
	var card: PlayingCard = round.hands["player"].cards[0]
	var replacement := round.dealers_favor(card)
	_check(replacement != null and round.hands["player"].cards.has(replacement), true, "Dealer's Favor replaces")
	_check(round.dealers_favor(round.hands["player"].cards[0]), null, "Dealer's Favor once")
	_check(round.removed_from_pool.has(card) and not round.burned.has(card), true, "replaced card leaves the pool")
	var plain := CribbageRound.new(CardDeck.new("player"), CardDeck.new("opponent"), "opponent")
	plain.deal(RandomNumberGenerator.new())
	_check(plain.dealers_favor(plain.hands["player"].cards[0]), null, "other decks cannot use it")

	var career := CareerProgression.new()
	_check(DeckChallenges.on_hand(career, {"hand_points": 29}), [] as Array[String], "29 points is not enough")
	_check(DeckChallenges.on_hand(career, {"hand_points": 30, "hand_flush": true}), ["DECK-002", "DECK-013"] as Array[String], "30-point hand and flush")
	_check(DeckChallenges.on_hand(career, {"hand_points": 30}), [] as Array[String], "no duplicate unlock")
	_check(DeckChallenges.on_hand(career, {"encounter_fifteens": 10, "hand_runs": 3, "hand_four_kind": true}), ["DECK-005", "DECK-006", "DECK-007"] as Array[String], "fifteens, runs, four of a kind")

	var win := {"won": true, "attempts": 1, "encounter_runs": 1, "peg_points": 1, "show_points": 5}
	DeckChallenges.on_encounter(career, win)
	DeckChallenges.on_encounter(career, win)
	_check(career.is_deck_unlocked("DECK-003"), false, "two wins")
	DeckChallenges.on_encounter(career, win)
	_check(career.is_deck_unlocked("DECK-003"), true, "three wins")
	_check(career.is_deck_unlocked("DECK-004") or career.is_deck_unlocked("DECK-008"), false, "run won / not pegging")
	DeckChallenges.on_encounter(career, {"won": true, "attempts": 1, "encounter_runs": 0, "peg_points": 9, "show_points": 5})
	_check([career.is_deck_unlocked("DECK-004"), career.is_deck_unlocked("DECK-008")], [true, true], "no-run win and pegging win")
	_check(career.is_deck_unlocked("DECK-012"), false, "four-win streak")
	DeckChallenges.on_encounter(career, win)
	_check(career.is_deck_unlocked("DECK-012"), true, "five-win streak")
	DeckChallenges.on_encounter(career, {"won": false})
	_check(career.lifetime_count("win_streak"), 0, "loss resets the streak")
	_check(career.is_deck_unlocked("DECK-010"), false, "no retry yet")
	DeckChallenges.on_encounter(career, {"won": true, "attempts": 2})
	_check(career.is_deck_unlocked("DECK-010"), true, "lose then win a retry")
	DeckChallenges.on_encounter(career, {"won": true, "is_boss": true, "deck_size": 40, "manipulated": true})
	_check([career.is_deck_unlocked("DECK-015"), career.is_deck_unlocked("DECK-016")], [false, false], "boss conditions not met")
	DeckChallenges.on_encounter(career, {"won": true, "is_boss": true, "deck_size": 39, "manipulated": false})
	_check([career.is_deck_unlocked("DECK-015"), career.is_deck_unlocked("DECK-016")], [true, true], "boss conditions met")

	var shopper := CareerProgression.new()
	for i in 4:
		DeckChallenges.on_purchase(shopper)
	_check(shopper.is_deck_unlocked("DECK-011"), false, "four purchases")
	DeckChallenges.on_purchase(shopper)
	_check(shopper.is_deck_unlocked("DECK-011"), true, "five purchases")
	_check(DeckChallenges.on_funds(shopper, 49), [] as Array[String], "$49")
	_check(DeckChallenges.on_funds(shopper, 50), ["DECK-009"] as Array[String], "$50")

	if failures == 0:
		print("test_decks_effects: all passed")
	quit(failures)
