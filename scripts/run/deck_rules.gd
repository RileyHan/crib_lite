class_name DeckRules
extends RefCounted

# Scoring and economy effects of the decks (DeckCatalog). Pure functions; the round, pegging and run call them.

const DOUBLE_DOWN := "DECK-005"
const RUN_IT := "DECK-006"
const KNUCKLES := "DECK-007"
const PEG_LEG := "DECK-008"
const RICH := "DECK-009"
const HOUSE := "DECK-011"
const BOUNTY := "DECK-012"

const PRICE_MULTIPLIER := {RICH: 1.1}
const STARTING_DEBT := {HOUSE: 20}
const WIN_BONUS := {BOUNTY: 5}
const LOSS_PENALTY := {BOUNTY: 5}


# Rewrites hand/crib events in place and returns the total points added. The deck text is written in standard
# cribbage points (fifteen 2, pair 2, trio 6, run = length) while ScoreTable uses its own scale, so the
# effects are applied as the equivalent ratio: Double Down x2, Run It x(n+1)/n, Pair of Knuckles x1.5 / x7/6.
static func adjust_show(deck_id: String, events: Array) -> int:
	var delta := 0
	for event in events:
		var points := int(event["points"])
		if points <= 0:
			continue
		var target := points
		match deck_id:
			DOUBLE_DOWN:
				if event["type"] == "fifteen":
					target = points * 2
			RUN_IT:
				if event["type"] == "run":
					var length := maxi(_distinct_ranks(event["cards"]), 1)
					target = roundi(float(points) * float(length + 1) / float(length))
			KNUCKLES:
				match str(event.get("key", "")):
					"pair":
						target = roundi(float(points) * 1.5)
					"three_of_a_kind":
						target = roundi(float(points) * 7.0 / 6.0)
		delta += target - points
		event["points"] = target
	return delta


# Extra pegging points: +50% rounded down.
static func peg_bonus(deck_id: String, points: int) -> int:
	return points / 2 if deck_id == PEG_LEG and points > 0 else 0


static func price_multiplier(deck_id: String) -> float:
	return float(PRICE_MULTIPLIER.get(deck_id, 1.0))


static func starting_debt(deck_id: String) -> int:
	return int(STARTING_DEBT.get(deck_id, 0))


# Money change applied when an encounter resolves (win bonus or loss penalty).
static func encounter_money(deck_id: String, won: bool) -> int:
	return int(WIN_BONUS.get(deck_id, 0)) if won else -int(LOSS_PENALTY.get(deck_id, 0))


static func _distinct_ranks(cards: Array) -> int:
	var ranks := {}
	for card in cards:
		ranks[card.rank] = true
	return ranks.size()
