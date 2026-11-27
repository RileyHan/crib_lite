class_name DeckChallenges
extends RefCounted

# Gameplay-based deck unlock challenges (never Career Points). Each call returns the deck IDs newly unlocked.
# Counters that span encounters live in CareerProgression.lifetime so they persist with the profile.

const HAND_POINTS := 30
const FIFTEENS_IN_ENCOUNTER := 10
const RUNS_IN_HAND := 3
const ENCOUNTER_WINS := 3
const WIN_STREAK := 5
const PURCHASES := 5
const FUNDS := 50
const STRIPPED_LIMIT := 40


# stats: hand_points, hand_runs, hand_four_kind, hand_flush, encounter_fifteens
static func on_hand(career: CareerProgression, stats: Dictionary) -> Array[String]:
	var out: Array[String] = []
	_unlock(career, out, "DECK-002", int(stats.get("hand_points", 0)) >= HAND_POINTS)
	_unlock(career, out, "DECK-005", int(stats.get("encounter_fifteens", 0)) >= FIFTEENS_IN_ENCOUNTER)
	_unlock(career, out, "DECK-006", int(stats.get("hand_runs", 0)) >= RUNS_IN_HAND)
	_unlock(career, out, "DECK-007", bool(stats.get("hand_four_kind", false)))
	_unlock(career, out, "DECK-013", bool(stats.get("hand_flush", false)))
	return out


# stats: won, attempts, is_boss, deck_size, manipulated, encounter_runs, peg_points, show_points
static func on_encounter(career: CareerProgression, stats: Dictionary) -> Array[String]:
	var out: Array[String] = []
	var won := bool(stats.get("won", false))
	if not won:
		career.lifetime["win_streak"] = 0
		return out
	career.lifetime["encounter_wins"] = career.lifetime_count("encounter_wins") + 1
	career.lifetime["win_streak"] = career.lifetime_count("win_streak") + 1
	_unlock(career, out, "DECK-003", career.lifetime_count("encounter_wins") >= ENCOUNTER_WINS)
	_unlock(career, out, "DECK-004", int(stats.get("encounter_runs", 0)) == 0)
	_unlock(career, out, "DECK-008", int(stats.get("peg_points", 0)) > int(stats.get("show_points", 0)))
	_unlock(career, out, "DECK-010", int(stats.get("attempts", 1)) > 1)
	_unlock(career, out, "DECK-012", career.lifetime_count("win_streak") >= WIN_STREAK)
	if bool(stats.get("is_boss", false)):
		_unlock(career, out, "DECK-015", int(stats.get("deck_size", 52)) < STRIPPED_LIMIT)
		_unlock(career, out, "DECK-016", not bool(stats.get("manipulated", false)))
	return out


static func on_purchase(career: CareerProgression) -> Array[String]:
	var out: Array[String] = []
	career.lifetime["shop_purchases"] = career.lifetime_count("shop_purchases") + 1
	_unlock(career, out, "DECK-011", career.lifetime_count("shop_purchases") >= PURCHASES)
	return out


static func on_funds(career: CareerProgression, currency: int) -> Array[String]:
	var out: Array[String] = []
	_unlock(career, out, "DECK-009", currency >= FUNDS)
	return out


static func _unlock(career: CareerProgression, out: Array[String], deck_id: String, met: bool) -> void:
	if met and career.unlock_deck(deck_id):
		out.append(deck_id)
		if career.is_deck_unlocked(DeckCatalog.CHAOS) and not out.has(DeckCatalog.CHAOS) and career.just_unlocked_chaos:
			out.append(DeckCatalog.CHAOS)
			career.just_unlocked_chaos = false
