class_name WildCards
extends RefCounted

# Wild Deck (DECK-002) jokers. A joker takes whichever rank and suit scores the most; ties go to the lowest
# rank, then the lowest suit, so the substitution is deterministic. The chosen rank and suit are applied to the
# card itself (visible to the player) and undone by PlayingCard.restore().
# A substitution may never make a joker part of a run longer than MAX_RUN_WITH_JOKER cards.

const MAX_RUN_WITH_JOKER := 3
const CACHE_LIMIT := 20000

# Best joker (rank, suit) choice per hand/cut, keyed by the non-joker cards. Jokers' overridden rank/suit are
# never part of the key.
static var _choice_cache := {}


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
	var key := _cache_key(hand, cut, is_crib)
	if _choice_cache.has(key):
		var cached: Array = _choice_cache[key]
		for index in jokers.size():
			_assign(jokers[index], cached[index][0], cached[index][1])
		return Scoring.score_plain(hand, cut, is_crib)
	var best := {"total": -1, "events": []}
	var best_choice: Array = []
	var options := _joker_options(hand, cut)
	var choices: Array = [[]]
	for joker in jokers:
		var next: Array = []
		for prefix in choices:
			for option in options:
				next.append(prefix + [option])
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
	if _choice_cache.size() >= CACHE_LIMIT:
		_choice_cache.clear()
	_choice_cache[key] = best_choice
	return best


# Suits only matter for flushes and nobs, so a joker only considers suits already on the table plus the lowest
# absent suit (all absent suits score identically). Iteration is rank-major, suit-minor so ties keep resolving to
# the lowest rank, then lowest suit.
static func _joker_options(hand: Array[PlayingCard], cut: PlayingCard) -> Array:
	var present := {}
	for card in hand:
		if not card.is_joker:
			present[int(card.suit)] = true
	if cut != null and not cut.is_joker:
		present[int(cut.suit)] = true
	var suits: Array = []
	var absent_added := false
	for suit in 4:
		if present.has(suit):
			suits.append(suit)
		elif not absent_added:
			suits.append(suit)
			absent_added = true
	var options: Array = []
	for rank in range(1, 14):
		for suit in suits:
			options.append([rank, suit])
	return options


static func _cache_key(hand: Array[PlayingCard], cut: PlayingCard, is_crib: bool) -> String:
	var parts: PackedStringArray = []
	for card in hand:
		parts.append("J" if card.is_joker else "%d.%d" % [card.rank, int(card.suit)])
	if cut == null:
		parts.append("-")
	else:
		parts.append("J" if cut.is_joker else "%d.%d" % [cut.rank, int(cut.suit)])
	parts.append("c" if is_crib else "h")
	return "|".join(parts)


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
