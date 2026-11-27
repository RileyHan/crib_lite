class_name PegRules
extends RefCounted

# Hand-level peg rules that look at a whole hand (pegging, show and crib together), the crib discards or
# the opponent. They are keyed by stable peg ID and run beside the effect DSL in ScoringEngine.
#
# Context (built by CribbageRound):
#   events        - the player's positive scoring events this hand in play order (pegging, hand, crib)
#   hand_events   - the player's hand-scoring events
#   crib_events   - the player's crib-scoring events (empty unless the player is the dealer)
#   opp_events    - the opponent's positive scoring events this hand
#   opp_peg_events- the opponent's pegging events this hand
#   hand_cards    - the retained four-card hand
#   crib_cards    - cards in the crib
#   discards      - the cards the player put in the crib
#   removals      - cards removed from the hand outside crib selection
#   is_dealer     - whether the player owns the crib
#   last_play     - points of the player's final pegging play, or -1 when no card was played
#   rng           - random source
#
# A result is {"id", "points", "steal"}: points may be negative (the score drops but Career Points never do),
# steal moves points from the opponent to the player and is limited by what the opponent has.

const EXCLUDED := ["chips_mult", "peg_rule", "go_said"]
const PAIR_TYPES := ["pair", "three_of_a_kind", "four_of_a_kind", "two_pairs", "full_house"]
const COMBO_TYPES := ["fifteen", "pair", "run", "flush", "nobs"]


static func scoring_events(events: Array) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for event in events:
		if int(event["points"]) > 0 and not EXCLUDED.has(event["type"]):
			out.append(event)
	return out


static func count_type(events: Array, type: String) -> int:
	var n := 0
	for event in scoring_events(events):
		if event["type"] == type:
			n += 1
	return n


static func count_pairs(events: Array) -> int:
	var n := 0
	for event in scoring_events(events):
		if PAIR_TYPES.has(event["type"]):
			n += 1
	return n


static func _kinds(events: Array) -> Dictionary:
	var kinds := {}
	for event in scoring_events(events):
		kinds[event["type"]] = true
	return kinds


static func _ranks(cards: Array) -> Dictionary:
	var ranks := {}
	for card in cards:
		ranks[card.rank] = int(ranks.get(card.rank, 0)) + 1
	return ranks


# Mult grants that must be in place before the hand is scored. Returns {peg_id: mult}.
static func mult_grants(loadout: ScoreLoadout, ctx: Dictionary) -> Dictionary:
	var grants := {}
	var events: Array = ctx["events"]
	if loadout.has_peg("PEG-058") and int(ctx["removals"]) > 0:
		grants["PEG-058"] = float(ctx["removals"])
	if loadout.has_peg("PEG-061") and count_type(events, "run") > 0:
		grants["PEG-061"] = 2.0
	if loadout.has_peg("PEG-062"):
		var fives := 0
		for event in scoring_events(events):
			if event["type"] == "fifteen" and _has_rank(event["cards"], 5):
				fives += 1
		if fives > 0:
			grants["PEG-062"] = 2.0 * fives
	return grants


static func _has_rank(cards: Array, rank: int) -> bool:
	for card in cards:
		if card.rank == rank:
			return true
	return false


# Every point rule for the finished hand.
static func resolve(loadout: ScoreLoadout, ctx: Dictionary) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var events: Array = ctx["events"]
	var scoring := scoring_events(events)
	var own_hand: Array = ctx["hand_events"]
	var removals: int = ctx["removals"]
	var discards: Array = ctx["discards"]
	var is_dealer: bool = ctx["is_dealer"]

	if loadout.has_peg("PEG-051"):
		for event in scoring:
			if event["type"] == "run":
				_add(out, "PEG-051", 5 * event["cards"].size())
				break
	if loadout.has_peg("PEG-052"):
		_add(out, "PEG-052", 0, mini(count_type(events, "fifteen"), 5))
	if loadout.has_peg("PEG-053"):
		_add(out, "PEG-053", 5 * (count_pairs(events) / 2))
	if loadout.has_peg("PEG-054"):
		_add(out, "PEG-054", 5 * (count_type(events, "run") / 2))
	if loadout.has_peg("PEG-055") and is_dealer:
		var ranks := _ranks(ctx["crib_cards"])
		var hits := 0
		for card in discards:
			if int(ranks.get(card.rank, 0)) >= 2:
				hits += 1
		_add(out, "PEG-055", 5 * hits)
	if loadout.has_peg("PEG-056") and is_dealer:
		_add(out, "PEG-056", 10 if count_pairs(ctx["crib_events"]) > 0 else -5)
	if loadout.has_peg("PEG-057"):
		_add(out, "PEG-057", mini(3 * removals, 9))
	if loadout.has_peg("PEG-059"):
		if count_type(events, "run") > 0:
			_add(out, "PEG-059", 5)
		if count_type(ctx["opp_events"], "run") > 0:
			_add(out, "PEG-059", -3)
	if loadout.has_peg("PEG-060"):
		_add(out, "PEG-060", 0, 2 * count_pairs(events))
	if loadout.has_peg("PEG-061") and count_type(events, "run") == 0:
		_add(out, "PEG-061", -5)
	if loadout.has_peg("PEG-062"):
		var any_five := false
		for event in scoring:
			if event["type"] == "fifteen" and _has_rank(event["cards"], 5):
				any_five = true
		if not any_five:
			_add(out, "PEG-062", -3)
	if loadout.has_peg("PEG-063"):
		var seen := {}
		for event in scoring:
			for card in event["cards"]:
				seen[card.rank] = true
		_add(out, "PEG-063", 4 * seen.size())
	if loadout.has_peg("PEG-064"):
		var pick: String = COMBO_TYPES[ctx["rng"].randi_range(0, COMBO_TYPES.size() - 1)]
		if count_type(events, pick) > 0:
			_add(out, "PEG-064", 10)
	if loadout.has_peg("PEG-065") and not own_hand.is_empty():
		var covered := {}
		for event in scoring_events(own_hand):
			for card in event["cards"]:
				covered[card] = true
		var all_covered: bool = not ctx["hand_cards"].is_empty()
		for card in ctx["hand_cards"]:
			if not covered.has(card):
				all_covered = false
		_add(out, "PEG-065", 10 if all_covered else -3)
	if loadout.has_peg("PEG-066"):
		if count_type(events, "flush") > 0:
			_add(out, "PEG-066", 0, 3)
		else:
			_add(out, "PEG-066", -2)
	if loadout.has_peg("PEG-067"):
		var kinds := _kinds(events).size()
		_add(out, "PEG-067", 3 * kinds + (5 if kinds >= 4 else 0))
	if loadout.has_peg("PEG-068") and int(ctx["last_play"]) >= 0:
		_add(out, "PEG-068", 5 if int(ctx["last_play"]) > 0 else -2)
	if loadout.has_peg("PEG-069"):
		_add(out, "PEG-069", mini(scoring_events(ctx["opp_peg_events"]).size(), 5))
	if loadout.has_peg("PEG-070") and not own_hand.is_empty():
		var base := 0
		for event in scoring_events(own_hand):
			base += int(event["points"])
		_add(out, "PEG-070", 10 if base >= 25 else -5)
	if loadout.has_peg("PEG-071"):
		_add(out, "PEG-071", 2 * removals if removals > 0 else -3)
	if loadout.has_peg("PEG-072") and not scoring.is_empty() and ctx["rng"].randf() < 0.2:
		_add(out, "PEG-072", 15)
	if loadout.has_peg("PEG-073"):
		_add(out, "PEG-073", mini(2 * maxi(scoring.size() - 1, 0), 10))
	if loadout.has_peg("PEG-074"):
		var kept := _ranks(ctx["hand_cards"])
		var matched := 0
		for card in discards:
			if kept.has(card.rank):
				matched += 1
		_add(out, "PEG-074", matched)
	if loadout.has_peg("PEG-075"):
		_add(out, "PEG-075", 8 if count_pairs(events) == 0 else -4)
	return out


static func _add(out: Array[Dictionary], id: String, points: int, steal := 0) -> void:
	if points != 0 or steal != 0:
		out.append({"id": id, "points": points, "steal": steal})
