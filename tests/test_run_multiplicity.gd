extends SceneTree

# Run length and multiplicity, 5-7 card scoring collections and 4-7 card flushes.

var failures := 0
var _suit_cycle := 0


func _check(actual: Variant, expected: Variant, label: String) -> void:
	if actual != expected:
		push_error("FAIL %s: expected %s, got %s" % [label, str(expected), str(actual)])
		failures += 1


# Builds cards from ranks with mixed suits; the last rank is the cut.
func _score(ranks: Array, suited := false) -> Dictionary:
	var hand: Array[PlayingCard] = []
	for index in range(ranks.size() - 1):
		hand.append(_card(ranks[index], suited))
	return Scoring.score_plain(hand, _card(ranks.back(), suited))


func _card(rank: int, suited: bool) -> PlayingCard:
	_suit_cycle += 1
	var suits := [PlayingCard.Suit.CLUBS, PlayingCard.Suit.DIAMONDS, PlayingCard.Suit.HEARTS, PlayingCard.Suit.SPADES]
	var suit: int = PlayingCard.Suit.HEARTS if suited else suits[_suit_cycle % 4]
	return PlayingCard.new(rank, suit, "p")


func _events(result: Dictionary, type: String) -> Array:
	return result["events"].filter(func(event): return event["type"] == type)


func _run(ranks: Array, length: int, multiplicity: int) -> void:
	var runs := _events(_score(ranks), "run")
	var label := "run of %s" % str(ranks)
	_check(runs.size(), 1, "%s: one run event" % label)
	if runs.size() != 1:
		return
	_check(runs[0]["length"], length, "%s: length" % label)
	_check(runs[0]["multiplicity"], multiplicity, "%s: multiplicity" % label)
	_check(runs[0]["key"], "run_%d" % length, "%s: key" % label)
	_check(runs[0]["base_points"], ScoreTable.points("run_%d" % length), "%s: base points" % label)
	_check(runs[0]["points"], ScoreTable.points("run_%d" % length) * multiplicity, "%s: points" % label)


func _initialize() -> void:
	_run([3, 4, 5], 3, 1)
	_run([3, 3, 4, 5], 3, 2)
	_run([3, 3, 3, 4, 5], 3, 3)
	_run([3, 3, 3, 3, 4, 5], 3, 4)
	_run([3, 4, 5, 6], 4, 1)
	_run([3, 3, 4, 5, 6], 4, 2)
	_run([3, 4, 5, 6, 7], 5, 1)
	_run([3, 3, 4, 5, 6, 7], 5, 2)
	_run([3, 4, 5, 6, 7, 8], 6, 1)
	_run([3, 4, 5, 6, 7, 8, 9], 7, 1)
	_run([3, 3, 4, 4, 5], 3, 4)
	_run([3, 3, 4, 4, 5, 5, 6], 4, 8)
	_test_no_duplicate_runs()
	_test_pairs_independent()
	_test_flushes()
	_test_collection_limit()
	_test_multiplicity_stays_out_of_base_mult()
	print("test_run_multiplicity: %s (%d failures)" % ["passed" if failures == 0 else "FAILED", failures])
	quit(1 if failures > 0 else 0)


func _test_no_duplicate_runs() -> void:
	_check(_events(_score([3, 4, 5, 6, 7]), "run").size(), 1, "five-card run has no smaller runs")
	# Two separate sequences each score on their own.
	var split := _events(_score([1, 2, 3, 5, 6, 7, 13]), "run")
	_check(split.size(), 2, "separate sequences are separate events")


func _test_pairs_independent() -> void:
	var result := _score([3, 3, 4, 5, 13])
	_check(_events(result, "run")[0]["points"], 40, "double run of 3")
	var pairs := _events(result, "pair")
	_check(pairs.size(), 1, "the pair still scores alongside the run")
	_check(pairs[0]["points"], 15, "pair points")
	_check(_events(_score([5, 5, 5, 9, 13]), "three_of_a_kind").size(), 1, "three of a kind")
	_check(_events(_score([5, 5, 5, 5, 13]), "four_of_a_kind").size(), 1, "four of a kind")
	_check(_events(_score([5, 5, 5, 9, 9, 13]), "full_house").size(), 1, "full house with six cards")
	_check(_events(_score([2, 2, 2, 9, 9, 13, 13]), "full_house").size(), 1, "full house with seven cards")
	_check(_events(_score([2, 2, 7, 7, 9, 9, 13]), "three_pairs").size(), 1, "three pairs have their own combination")
	_check(_events(_score([2, 2, 7, 7, 9, 9, 13]), "two_pairs").size(), 0, "three pairs are not also two pairs")


func _test_flushes() -> void:
	for count in range(5, 8):
		var ranks: Array = [2, 4, 6, 8, 10, 12, 13].slice(0, count)
		var hand: Array[PlayingCard] = []
		for rank in ranks.slice(0, count - 1):
			hand.append(PlayingCard.new(rank, PlayingCard.Suit.HEARTS, "p"))
		var flush := _events(Scoring.score_plain(hand, PlayingCard.new(ranks.back(), PlayingCard.Suit.HEARTS, "p")), "flush")
		_check(flush.size(), 1, "%d-card flush found" % count)
		if not flush.is_empty():
			_check(flush[0]["key"], ScoreTable.flush_key(count), "%d-card flush key" % count)
			_check(flush[0]["cards"].size(), count, "%d-card flush size" % count)
	var four: Array[PlayingCard] = []
	for rank in [2, 4, 6, 8]:
		four.append(PlayingCard.new(rank, PlayingCard.Suit.HEARTS, "p"))
	_check(_events(Scoring.score_plain(four, PlayingCard.new(13, PlayingCard.Suit.CLUBS, "p")), "flush")[0]["key"], "four_flush", "four-card flush without the cut")
	_check(_events(Scoring.score_plain(four, PlayingCard.new(13, PlayingCard.Suit.CLUBS, "p"), true), "flush").size(), 0, "crib needs the cut")
	# Four suited held cards still flush when one held card or the cut is an outlier.
	var outlier: Array[PlayingCard] = four.duplicate()
	outlier.append(PlayingCard.new(9, PlayingCard.Suit.SPADES, "p"))
	_check(_events(Scoring.score_plain(outlier, PlayingCard.new(13, PlayingCard.Suit.CLUBS, "p")), "flush")[0]["key"], "four_flush", "4 of 5 held cards flush")
	_check(_events(Scoring.score_plain(outlier, PlayingCard.new(13, PlayingCard.Suit.HEARTS, "p")), "flush")[0]["key"], "five_flush", "matching cut joins the flush")
	var three: Array[PlayingCard] = four.slice(0, 3)
	three.append(PlayingCard.new(9, PlayingCard.Suit.SPADES, "p"))
	_check(_events(Scoring.score_plain(three, PlayingCard.new(13, PlayingCard.Suit.HEARTS, "p")), "flush").size(), 0, "three held plus the cut is not a flush")


func _test_collection_limit() -> void:
	var seven := Scoring.score_plain(_hand([2, 4, 6, 8, 10, 12]), _card(13, false))
	_check(seven.has("error"), false, "seven cards are scored")
	var eight := Scoring.score_plain(_hand([2, 4, 6, 8, 10, 12, 13]), _card(1, false))
	_check(eight["total"], 0, "eight cards score nothing")
	_check(eight["events"].size(), 0, "eight cards produce no events")
	_check(eight.get("error", ""), "too_many_cards", "eight cards are rejected")


func _hand(ranks: Array) -> Array[PlayingCard]:
	var hand: Array[PlayingCard] = []
	for rank in ranks:
		hand.append(_card(rank, false))
	return hand


func _test_multiplicity_stays_out_of_base_mult() -> void:
	var events: Array[Dictionary] = []
	events.assign(_events(_score([3, 3, 4, 5, 13]), "run"))
	var rng := RandomNumberGenerator.new()
	var result := ScoringEngine.score(events, [], [], {"rng": rng})
	_check(result["events"][0]["mult_before"], 1.0, "base Mult stays 1")
	_check(result["events"][0]["final_score"], 40, "engine scores 20 x multiplicity 2")
	_check(result["events"][0]["multiplicity"], 2, "log carries the multiplicity")
	_check(result["events"][0]["run_base_points"], 20, "log carries base points")
