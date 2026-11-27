class_name Encounter
extends RefCounted

# Runs a series of cribbage hands against one opponent and decides the outcome.
# Win: be first to reach the target score (checked at the end of each hand); the opponent
# reaching it first loses the encounter. Gameplay only; no UI.

signal hand_started(hand_number: int, dealer_id: String)
signal hand_finished(hand_number: int, scores: Dictionary)
signal sudden_death_started
signal finished(outcome: Outcome)

enum Outcome { IN_PROGRESS, WON, LOST }

var data: EncounterData
var player_deck: CardDeck
var opponent_deck: CardDeck
var outcome: Outcome = Outcome.IN_PROGRESS
var totals: Dictionary = {CribbageRound.PLAYER_ID: 0, CribbageRound.OPPONENT_ID: 0}
var hands_played := 0
var attempts := 1
var in_sudden_death := false
var current_round: CribbageRound
var perks: PerkManager
# Chips x Mult mode: when set, only the player can win by reaching the target and the hand limit is final.
var loadout: ScoreLoadout
# Optional account profile; every positive player score in this encounter's rounds is awarded as Career Points.
var career: CareerProgression
# Capacity Track: Open Slot and Peg Capacity Catalyst each trigger once per hand played while equipped there.
var capacity: CapacityTrack
# Deck effect/challenge id of the player's deck (DeckCatalog); set by the run.
var deck_id := ""
var is_boss := false
# Cards the Dealer's Favor removed from this encounter's pool; returned to the deck when the encounter ends.
var removed_pool: Array[PlayingCard] = []
var favor_spent := false
# Challenge statistics (see DeckChallenges).
var manipulated := false
var encounter_fifteens := 0
var encounter_runs := 0
var peg_points := 0
var show_points := 0
var _hand_points := 0
var _hand_runs := 0
var _hand_four_kind := false
var _hand_flush := false
signal deck_unlocked(deck_id: String)
var _first_dealer_id: String
var _rng: RandomNumberGenerator


func _init(encounter_data: EncounterData, player: CardDeck, opponent: CardDeck, first_dealer: String = CribbageRound.PLAYER_ID, rng: RandomNumberGenerator = null, perk_manager: PerkManager = null) -> void:
	data = encounter_data
	player_deck = player
	opponent_deck = opponent
	_first_dealer_id = first_dealer
	_rng = rng
	perks = perk_manager
	totals = _starting_totals()


func _starting_totals() -> Dictionary:
	return {CribbageRound.PLAYER_ID: data.player_head_start, CribbageRound.OPPONENT_ID: 0}


# Target and hand limit after perk modifiers.
func target_score() -> int:
	return maxi(1, data.target_score + (perks.target_delta() if perks != null else 0))


func hand_limit() -> int:
	var relic_hands := loadout.hook_amount("extra_hand") if loadout != null else 0
	return maxi(1, data.hand_limit + (perks.hand_limit_delta() if perks != null else 0) + relic_hands)


func is_finished() -> bool:
	return outcome != Outcome.IN_PROGRESS


func hands_remaining() -> int:
	return maxi(0, hand_limit() - hands_played)


func dealer_for_hand(hand_index: int) -> String:
	if hand_index % 2 == 0:
		return _first_dealer_id
	return CribbageRound.PLAYER_ID if _first_dealer_id == CribbageRound.OPPONENT_ID else CribbageRound.OPPONENT_ID


# Deals the next hand. Returns null once the encounter is over or a hand is already underway.
func start_hand() -> CribbageRound:
	if is_finished() or current_round != null:
		return null
	var dealer := dealer_for_hand(hands_played)
	if loadout != null and loadout.next_dealer != "":
		dealer = loadout.next_dealer
		loadout.next_dealer = ""
	current_round = CribbageRound.new(player_deck, opponent_deck, dealer)
	current_round.perks = perks
	current_round.loadout = loadout
	current_round.deck_id = deck_id
	current_round.favor_used = favor_spent
	_hand_points = 0
	_hand_runs = 0
	_hand_four_kind = false
	_hand_flush = false
	current_round.points_earned.connect(_on_points_earned)
	current_round.events_scored.connect(_on_events_scored)
	current_round.target = target_score()
	current_round.final_hand = hands_played + 1 >= hand_limit()
	current_round.carried = totals.duplicate()
	if perks != null:
		perks.begin_hand()
	current_round.deal(_rng)
	hand_started.emit(hands_played + 1, dealer)
	return current_round


func _on_points_earned(owner_id: String, points: int) -> void:
	if owner_id == CribbageRound.PLAYER_ID:
		_hand_points += points
		if current_round != null and current_round.event_scope == "pegging":
			peg_points += points
		else:
			show_points += points
	if career != null and owner_id == CribbageRound.PLAYER_ID:
		career.add_points(points)


func _on_events_scored(owner_id: String, events: Array) -> void:
	if owner_id == CribbageRound.PLAYER_ID:
		for event in events:
			if int(event.get("points", 0)) <= 0:
				continue
			match str(event.get("type", "")):
				"fifteen":
					encounter_fifteens += 1
				"run":
					_hand_runs += 1
					encounter_runs += 1
				"flush":
					_hand_flush = true
			if str(event.get("key", "")) == "four_of_a_kind":
				_hand_four_kind = true
	if career != null and owner_id == CribbageRound.PLAYER_ID:
		career.record_events(events)


# Dealer's Favor: once per encounter, replaces a card of the player's current hand (see CribbageRound.dealers_favor).
func use_dealers_favor(card: PlayingCard) -> PlayingCard:
	if current_round == null:
		return null
	var replacement := current_round.dealers_favor(card)
	if replacement != null:
		favor_spent = true
	return replacement


func _report_unlocks(ids: Array[String]) -> void:
	for id in ids:
		deck_unlocked.emit(id)


# Banks the finished hand's points, returns its cards, and judges the encounter.
func finish_hand() -> Outcome:
	if current_round == null or current_round.phase != CribbageRound.Phase.DONE:
		return outcome
	var carried := totals.duplicate()
	for id in totals:
		totals[id] += current_round.scores[id]
	hands_played += 1
	var hand_scores := current_round.scores.duplicate()
	var first_to_target := current_round.first_to_reach(target_score(), carried)
	favor_spent = favor_spent or current_round.favor_used
	removed_pool.append_array(current_round.removed_from_pool)
	manipulated = manipulated or current_round.manipulated or current_round.crib_manipulated
	current_round.cleanup()
	current_round = null
	if career != null:
		_report_unlocks(DeckChallenges.on_hand(career, {"hand_points": _hand_points, "hand_runs": _hand_runs, "hand_four_kind": _hand_four_kind, "hand_flush": _hand_flush, "encounter_fifteens": encounter_fifteens}))
	if loadout != null:
		loadout.end_hand()
	if capacity != null:
		for peg_id in ["PEG-081", "PEG-150"]:
			capacity.record_trigger(peg_id)
	if perks != null:
		perks.end_hand()
	hand_finished.emit(hands_played, hand_scores)
	_judge(first_to_target)
	return outcome


# First to reach the target wins, checked at the end of each hand. If both sides reach it in
# the same hand, whoever crossed first in scoring order wins. If the hand limit passes with
# nobody at the target, the encounter is lost (or goes to sudden death if enabled).
func _judge(first_to_target: String = "") -> void:
	var player_total: int = totals[CribbageRound.PLAYER_ID]
	var opponent_total: int = totals[CribbageRound.OPPONENT_ID]
	var player_hit := player_total >= target_score()
	var opponent_hit := opponent_total >= target_score() and loadout == null
	if loadout != null:
		if player_hit:
			_finish(Outcome.WON)
		elif hands_played >= hand_limit():
			_finish(Outcome.LOST)
		return
	if player_hit or opponent_hit:
		var winner := first_to_target
		if player_hit != opponent_hit:
			winner = CribbageRound.PLAYER_ID if player_hit else CribbageRound.OPPONENT_ID
		elif winner == "":
			winner = CribbageRound.PLAYER_ID if player_total >= opponent_total else CribbageRound.OPPONENT_ID
		_finish(Outcome.WON if winner == CribbageRound.PLAYER_ID else Outcome.LOST)
		return
	if hands_played < hand_limit():
		return
	if data.sudden_death_enabled:
		if not in_sudden_death:
			in_sudden_death = true
			sudden_death_started.emit()
	else:
		_finish(Outcome.LOST)


func _finish(result: Outcome) -> void:
	outcome = result
	player_deck.return_cards(removed_pool)
	removed_pool = [] as Array[PlayingCard]
	if career != null:
		_report_unlocks(DeckChallenges.on_encounter(career, {"won": result == Outcome.WON, "attempts": attempts, "is_boss": is_boss, "deck_size": player_deck.size(), "manipulated": manipulated, "encounter_runs": encounter_runs, "peg_points": peg_points, "show_points": show_points}))
	if loadout != null:
		loadout.end_encounter()
	if perks != null:
		perks.end_encounter()
	finished.emit(result)


func can_retry() -> bool:
	return outcome == Outcome.LOST


# Cost the player owes to retry; 0 when a retry is not available.
func retry_cost() -> int:
	if not can_retry():
		return 0
	return maxi(0, data.retry_cost - (perks.retry_discount() if perks != null else 0))


# Restarts a lost encounter from scratch with the original dealer order.
func retry() -> bool:
	if not can_retry():
		return false
	totals = _starting_totals()
	hands_played = 0
	in_sudden_death = false
	favor_spent = false
	manipulated = false
	encounter_fifteens = 0
	encounter_runs = 0
	peg_points = 0
	show_points = 0
	outcome = Outcome.IN_PROGRESS
	attempts += 1
	return true


# Reward granted for a win; 0 otherwise.
func reward() -> int:
	if outcome != Outcome.WON:
		return 0
	return data.reward + (perks.reward_bonus() if perks != null else 0)
