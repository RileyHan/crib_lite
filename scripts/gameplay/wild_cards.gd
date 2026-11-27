class_name WildCards
extends RefCounted

# Wild Deck (DECK-002) jokers. A joker takes whichever rank and suit scores the most; ties go to the lowest
# rank, then the lowest suit, so the substitution is deterministic. The chosen rank and suit are applied to the
# card itself (visible to the player) and undone by PlayingCard.restore().
# A substitution may never make a joker part of a run longer than MAX_RUN_WITH_JOKER cards.

const MAX_RUN_WITH_JOKER := 3


static func jokers_in(cards: Array) -> Array[PlayingCard]:
	var list: Array[PlayingCard] = []
	for card in cards:
		if card != null and card.is_joker and not list.has(card):
			list.append(card)
	return list


# Scores `hand` + `cut` with every joker substituted for its best rank and suit.
static func score_hand(hand: Array[PlayingCard], cut: PlayingCard, is_crib: bool) -> Dictionary:
	var jokers := jokers_in(hand)
	if cut != null and cut.is_joker and not jokers.has(cut):
		jokers.append(cut)
	var best := {"total": -1, "events": []}
	var best_choice: Array = []
	var choices: Array = [[]]
	for joker in jokers:
		var next: Array = []
		for prefix in choices:
			for rank in range(1, 14):
				for suit in 4:
					next.append(prefix + [[rank, suit]])
		choices = next
	for choice in choices:
		for index in jokers.size():
			_assign(jokers[index], choice[index][0], choice[index][1])
		var result := Scoring.score_plain(hand, cut, is_crib)
		if _run_too_long(result["events"]):
			continue
		if int(result["total"]) > int(best["total"]):
			best = result
			best_choice = choice
	if best_choice.is_empty():
		best_choice = choices[0]
		for index in jokers.size():
			_assign(jokers[index], best_choice[index][0], best_choice[index][1])
		return Scoring.score_plain(hand, cut, is_crib)
	for index in jokers.size():
		_assign(jokers[index], best_choice[index][0], best_choice[index][1])
	return best


# Picks the rank a joker takes when it is played on `pile` (the cards already on the table). Returns false when no
# rank fits under the 31 limit.
static func resolve_play(pile: Array[PlayingCard], count: int, joker: PlayingCard) -> bool:
	var best_rank := 0
	var best_points := -1
	for rank in range(1, 14):
		if count + mini(rank, 10) > Pegging.MAX_COUNT:
			continue
		_assign(joker, rank, joker.suit)
		var sequence := pile.duplicate()
		sequence.append(joker)
		var events := Pegging.score_play(sequence, count + joker.cribbage_value())
		if _run_too_long(events):
			continue
		var total := 0
		for event in events:
			total += int(event["points"])
		if total > best_points:
			best_points = total
			best_rank = rank
	if best_rank == 0:
		return false
	_assign(joker, best_rank, joker.suit)
	return true


static func _assign(joker: PlayingCard, rank: int, suit: int) -> void:
	joker.override_rank(rank)
	joker.override_suit(suit as PlayingCard.Suit)


static func _run_too_long(events: Array) -> bool:
	for event in events:
		if event["type"] != "run":
			continue
		var has_joker := false
		for card in event["cards"]:
			if card.is_joker:
				has_joker = true
		if has_joker and _distinct_ranks(event["cards"]) > MAX_RUN_WITH_JOKER:
			return true
	return false


static func _distinct_ranks(cards: Array) -> int:
	var seen := {}
	for card in cards:
		seen[card.rank] = true
	return seen.size()
