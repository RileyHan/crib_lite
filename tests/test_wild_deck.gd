extends SceneTree

# Wild Deck (DECK-002) jokers: composition, deterministic substitution, run cap, pegging.

var failures := 0


func _check(actual: Variant, expected: Variant, label: String) -> void:
	if actual != expected:
		push_error("FAIL %s: expected %s, got %s" % [label, str(expected), str(actual)])
		failures += 1


func _card(rank: int, suit: int = PlayingCard.Suit.CLUBS) -> PlayingCard:
	return PlayingCard.new(rank, suit as PlayingCard.Suit, "player")


func _joker() -> PlayingCard:
	var joker := _card(1)
	joker.is_joker = true
	return joker


func _hand(cards: Array) -> Array[PlayingCard]:
	var list: Array[PlayingCard] = []
	for card in cards:
		list.append(card)
	return list


func _initialize() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 1
	var deck := DeckCatalog.build("DECK-002", "player", rng)
	var jokers := 0
	for card in deck.cards:
		if card.is_joker:
			jokers += 1
	_check(deck.size(), 54, "Wild Deck has 54 cards")
	_check(jokers, 2, "two jokers")

	# A joker among 5 5 5 + cut: best use is a fourth five (four of a kind) or a flush; result must be deterministic.
	var hand := _hand([_card(5), _card(5, 1), _card(5, 2), _joker()])
	var cut := _card(10, 3)
	var first := Scoring.score_hand(hand, cut)
	hand[3].restore()
	var second := Scoring.score_hand(hand, cut)
	_check(first["total"], second["total"], "substitution deterministic")
	_check(first["total"] > Scoring.score_plain(_hand([_card(5), _card(5, 1), _card(5, 2), _card(1)]), cut)["total"], true, "joker beats a plain ace")
	_check(hand[3].rank, 5, "joker visibly took rank 5")

	# Flush: three clubs + joker + club cut becomes a flush through suit substitution.
	var flush_hand := _hand([_card(2), _card(4), _card(7), _joker()])
	flush_hand[3].override_suit(PlayingCard.Suit.HEARTS)
	var flush_cut := _card(9)
	var result := Scoring.score_hand(flush_hand, flush_cut)
	var has_flush := false
	for event in result["events"]:
		if event["type"] == "flush":
			has_flush = true
	_check(has_flush, true, "joker substitutes suit for a flush")

	# Run cap: 3 4 5 + joker could be a run of 4; the joker may not extend a run past 3.
	var run_hand := _hand([_card(3), _card(4), _card(5), _joker()])
	var run_result := Scoring.score_hand(run_hand, _card(13, 1))
	var longest := 0
	for event in run_result["events"]:
		if event["type"] == "run":
			longest = maxi(longest, WildCards._distinct_ranks(event["cards"]))
	_check(longest <= 3, true, "joker never creates a run longer than 3")

	# Pegging: joker chooses a rank that scores (fifteen) and counts that value.
	var pile: Array[PlayingCard] = [_card(10)]
	var peg_joker := _joker()
	_check(WildCards.resolve_play(pile, 10, peg_joker), true, "joker resolves in pegging")
	_check(peg_joker.rank, 10, "joker plays as a 10 for a pair (15 beats fifteen 10)")
	var full: Array[PlayingCard] = [_card(10)]
	_check(WildCards.resolve_play(full, 31, _joker()), false, "no rank fits over 31")

	print("test_wild_deck: ", "all passed" if failures == 0 else "%d FAILED" % failures)
	quit(1 if failures > 0 else 0)
