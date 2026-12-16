class_name Scoring
extends RefCounted

# Each scorer is a separate function returning an Array of score events:
# { "type": String, "points": int, "cards": Array[PlayingCard], "description": String }
# score_hand() runs every scorer in scorers(), so new rules can be added to the list.

# Base points and rarities come from ScoreTable (scripts/scoring/score_table.gd).
# Each event also carries "key", its ScoreTable key.


# The order scorers run in is the deterministic order counting events are resolved in.
static func scorers() -> Array[Callable]:
	return [fifteens, pairs, runs, flush, nobs]


static func score_hand(hand: Array[PlayingCard], cut: PlayingCard, is_crib: bool = false) -> Dictionary:
	if not WildCards.jokers_in(_with_cut(hand, cut)).is_empty():
		return WildCards.score_hand(hand, cut, is_crib)
	return score_plain(hand, cut, is_crib)


# Scores the cards exactly as they currently read, without resolving jokers.
static func score_plain(hand: Array[PlayingCard], cut: PlayingCard, is_crib: bool = false) -> Dictionary:
	var events: Array[Dictionary] = []
	if _with_cut(hand, cut).size() > ScoreTable.MAX_SCORING_CARDS:
		push_warning("Cannot score more than %d cards." % ScoreTable.MAX_SCORING_CARDS)
		return {"total": 0, "events": events, "error": "too_many_cards"}
	for scorer in scorers():
		events.append_array(scorer.call(hand, cut, is_crib))
	var total := 0
	for event in events:
		total += event["points"]
	return {"total": total, "events": events}


static func his_heels(cut: PlayingCard) -> Array[Dictionary]:
	var events: Array[Dictionary] = []
	if cut != null and cut.rank == 11:
		events.append(_event("his_heels", ScoreTable.POINTS_HIS_HEELS, [cut], "His Heels"))
	return events


static func fifteens(hand: Array[PlayingCard], cut: PlayingCard, _is_crib: bool = false) -> Array[Dictionary]:
	var events: Array[Dictionary] = []
	for subset in _subsets(_with_cut(hand, cut)):
		var total := 0
		for card in subset:
			total += card.cribbage_value()
		if total == 15:
			events.append(_table_event("fifteen", "fifteen", subset))
	return events


static func pairs(hand: Array[PlayingCard], cut: PlayingCard, _is_crib: bool = false) -> Array[Dictionary]:
	var events: Array[Dictionary] = []
	var by_rank: Dictionary = {}
	for card in _with_cut(hand, cut):
		if not by_rank.has(card.rank):
			by_rank[card.rank] = []
		by_rank[card.rank].append(card)
	var ranks: Array = by_rank.keys()
	ranks.sort()
	var pair_groups: Array = []
	var triples: Array = []
	for rank in ranks:
		var group: Array = by_rank[rank]
		match group.size():
			2:
				pair_groups.append(group)
			3:
				triples.append(group)
			4:
				events.append(_table_event("four_of_a_kind", "four_of_a_kind", group))
	# Pairs are scored on their own, independently of any run the same cards also form.
	if not triples.is_empty() and triples.size() + pair_groups.size() > 1:
		var house: Array = (triples.pop_back() as Array).duplicate()
		house.append_array(pair_groups.pop_back() if not pair_groups.is_empty() else triples.pop_back())
		events.append(_table_event("full_house", "full_house", house))
	for group in triples:
		events.append(_table_event("three_of_a_kind", "three_of_a_kind", group))
	if pair_groups.size() == 1:
		events.append(_table_event("pair", "pair", pair_groups[0]))
	elif pair_groups.size() >= 2:
		var all_cards: Array = []
		for group in pair_groups:
			all_cards.append_array(group)
		var key := "three_pairs" if pair_groups.size() >= 3 else "two_pairs"
		events.append(_table_event(key, key, all_cards))
	return events


# Every maximal sequence of three or more consecutive ranks is one event. Its Points are the run length's table value
# times its multiplicity (the product of how many cards share each rank). "multiplicity" is kept separate from the
# base Mult; "base_points" is the table value before multiplicity.
static func runs(hand: Array[PlayingCard], cut: PlayingCard, _is_crib: bool = false) -> Array[Dictionary]:
	var events: Array[Dictionary] = []
	for info in run_groups(_with_cut(hand, cut)):
		var key := ScoreTable.run_key(info["length"])
		var multiplicity: int = info["multiplicity"]
		var event := _table_event("run", key, info["cards"])
		event["length"] = info["length"]
		event["multiplicity"] = multiplicity
		event["base_points"] = event["points"]
		event["points"] = int(event["points"]) * multiplicity
		if multiplicity > 1:
			event["description"] = "%s x%d" % [event["description"], multiplicity]
		if multiplicity > 4:
			event["high_multiplicity"] = true
			push_warning("Run multiplicity x%d is above the documented x4; review balance." % multiplicity)
		events.append(event)
	return events


# Counting flush: four or more held cards in one suit score; the cut joins the flush when it matches, and a
# mismatched cut does not spoil it. The crib is stricter: every crib card and the cut must share the suit.
static func flush(hand: Array[PlayingCard], cut: PlayingCard, is_crib: bool = false) -> Array[Dictionary]:
	var events: Array[Dictionary] = []
	if hand.size() < 4:
		return events
	var best: Array[PlayingCard] = []
	for suit in [PlayingCard.Suit.CLUBS, PlayingCard.Suit.DIAMONDS, PlayingCard.Suit.HEARTS, PlayingCard.Suit.SPADES]:
		var matching: Array[PlayingCard] = []
		for card in hand:
			if card.suits().has(suit):
				matching.append(card)
		if matching.size() < 4 or (is_crib and matching.size() != hand.size()):
			continue
		if cut != null and cut.suits().has(suit):
			matching.append(cut)
		elif is_crib:
			continue
		if matching.size() > best.size():
			best = matching
	if not best.is_empty():
		events.append(_table_event("flush", ScoreTable.flush_key(best.size()), best))
	return events


static func nobs(hand: Array[PlayingCard], cut: PlayingCard, _is_crib: bool = false) -> Array[Dictionary]:
	var events: Array[Dictionary] = []
	if cut == null:
		return events
	for card in hand:
		if card.rank == 11 and card.suit == cut.suit:
			events.append(_table_event("nobs", "nobs", [card]))
	return events


# Maximal runs among the cards, lowest first: [{length, ranks, multiplicity, cards}].
static func run_groups(cards: Array[PlayingCard]) -> Array[Dictionary]:
	var counts: Dictionary = {}
	for card in cards:
		counts[card.rank] = int(counts.get(card.rank, 0)) + 1
	var groups: Array[Dictionary] = []
	var ranks: Array = []
	for rank in range(1, 15):
		if counts.has(rank):
			ranks.append(rank)
			continue
		if ranks.size() >= ScoreTable.MIN_RUN:
			var multiplicity := 1
			var run_cards: Array[PlayingCard] = []
			for run_rank in ranks:
				multiplicity *= int(counts[run_rank])
			for card in cards:
				if ranks.has(card.rank):
					run_cards.append(card)
			groups.append({"length": ranks.size(), "ranks": ranks.duplicate(), "multiplicity": multiplicity, "cards": run_cards})
		ranks.clear()
	return groups


static func is_run(cards: Array[PlayingCard]) -> bool:
	if cards.size() < 3:
		return false
	var ranks: Array[int] = []
	for card in cards:
		ranks.append(card.rank)
	ranks.sort()
	for index in range(1, ranks.size()):
		if ranks[index] != ranks[index - 1] + 1:
			return false
	return true


static func card_text(card: PlayingCard) -> String:
	return "%s%s" % [card.rank_label(), card.suit_label().substr(0, 1)]


static func cards_text(cards: Array[PlayingCard]) -> String:
	var parts: Array[String] = []
	for card in cards:
		parts.append(card_text(card))
	return " ".join(parts)


static func _with_cut(hand: Array[PlayingCard], cut: PlayingCard) -> Array[PlayingCard]:
	var cards := hand.duplicate()
	if cut != null:
		cards.append(cut)
	return cards


static func _subsets(cards: Array[PlayingCard]) -> Array[Array]:
	var result: Array[Array] = []
	for mask in range(1, 1 << cards.size()):
		var subset: Array[PlayingCard] = []
		for index in range(cards.size()):
			if mask & (1 << index):
				subset.append(cards[index])
		result.append(subset)
	return result


static func _event(type: String, points: int, cards: Array, description: String, rarity: String = "Common", key: String = "") -> Dictionary:
	var typed_cards: Array[PlayingCard] = []
	for card in cards:
		typed_cards.append(card)
	return {"type": type, "points": points, "cards": typed_cards, "description": description, "rarity": rarity, "key": key if key != "" else type}


# An event whose points, name and rarity all come from the ScoreTable entry `key`; `type` is the effect category.
static func _table_event(type: String, key: String, cards: Array) -> Dictionary:
	return _event(type, ScoreTable.points(key), cards, ScoreTable.display_name(key), ScoreTable.rarity(key), key)


# Public so pegging (and tests) build table-backed events the same way.
static func table_event(type: String, key: String, cards: Array) -> Dictionary:
	return _table_event(type, key, cards)
