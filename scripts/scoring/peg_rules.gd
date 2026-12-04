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
static func mult_grants(loadout: ScoreLoadout, context: Dictionary) -> Dictionary:
	var ctx := _with_defaults(context)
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
	var prev: Dictionary = ctx.get("prev", {})
	if loadout.has_peg("PEG-130") and prev.get("kinds", []).size() >= 3:
		grants["PEG-130"] = 1.0
	if loadout.has_peg("PEG-132") and int(ctx["start_scores"]["opponent"]) > int(ctx["start_scores"]["player"]):
		grants["PEG-132"] = 2.0
	if loadout.has_peg("PEG-140") and int(ctx["removals"]) > 0:
		grants["PEG-140"] = 1.0
	return grants


# Grants made just before the player's crib is scored.
static func crib_mult_grants(loadout: ScoreLoadout, ctx: Dictionary) -> Dictionary:
	var grants := {}
	if loadout.has_peg("PEG-141") and not ctx["discards"].is_empty():
		grants["PEG-141"] = float(mini(ctx["discards"].size(), 3))
	return grants


static func _has_rank(cards: Array, rank: int) -> bool:
	for card in cards:
		if card.rank == rank:
			return true
	return false


static func _largest_suit_group(hand_cards: Array, cut_card) -> Array:
	var groups := {}
	for card in hand_cards:
		if not groups.has(card.suit):
			groups[card.suit] = []
		groups[card.suit].append(card)
	var best: Array = []
	for suit in groups:
		var group: Array = groups[suit].duplicate()
		if cut_card != null and cut_card.suit == suit:
			group.append(cut_card)
		if group.size() > best.size():
			best = group
	return best


static func _with_defaults(ctx: Dictionary) -> Dictionary:
	var base := {
		"opp_crib_events": [], "play_points": [], "cards_left": 0, "pegged": false, "forced_go": 0, "draws": 0,
		"prev": {}, "cut_card": null, "final_hand": false, "crib_manipulated": false,
		"start_scores": {"player": 0, "opponent": 0},
	}
	base.merge(ctx, true)
	return base


# Every point rule for the finished hand.
static func resolve(loadout: ScoreLoadout, context: Dictionary) -> Array[Dictionary]:
	var ctx := _with_defaults(context)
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
	if loadout.has_peg("PEG-039") or loadout.has_peg("PEG-040"):
		var suited := _largest_suit_group(ctx["hand_cards"], ctx["cut_card"])
		if suited.size() >= 3:
			if loadout.has_peg("PEG-039"):
				_add(out, "PEG-039", 5 * _ranks(suited).size())
			if loadout.has_peg("PEG-040"):
				var bonus := 0
				for card in suited:
					bonus += ScoreTable.rank_bonus(card.rank)
				_add(out, "PEG-040", bonus)
	if loadout.has_peg("PEG-065") and not own_hand.is_empty():
		var covered := {}
		for event in scoring_events(own_hand):
			for card in event["cards"]:
				covered[card] = true
		var all_covered: bool = not ctx["hand_cards"].is_empty()
		for card in ctx["hand_cards"]:
			if not covered.has(card):
				all_covered = false
		_add(out, "PEG-065", 20 if all_covered else -2)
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
		_add(out, "PEG-075", 12 if count_pairs(events) == 0 else -2)
	_resolve_082_104(loadout, ctx, out)
	_resolve_105_149(loadout, ctx, out)
	return out


static func base_points(events: Array) -> int:
	var total := 0
	for event in scoring_events(events):
		total += int(event["points"])
	return total


static func _shares_cards(events: Array) -> bool:
	var seen := {}
	for event in scoring_events(events):
		for card in event["cards"]:
			if seen.has(card):
				return true
			seen[card] = true
	return false


static func _covered(events: Array) -> Dictionary:
	var covered := {}
	for event in scoring_events(events):
		for card in event["cards"]:
			covered[card] = true
	return covered


# Pegs 105..149: combination mixes, cut card, score state, hand shape and one-off bonuses.
static func _resolve_105_149(loadout: ScoreLoadout, ctx: Dictionary, out: Array[Dictionary]) -> void:
	var events: Array = ctx["events"]
	var scoring := scoring_events(events)
	var hand_events: Array = ctx["hand_events"]
	var hand_cards: Array = ctx["hand_cards"]
	var is_dealer: bool = ctx["is_dealer"]
	var rng: RandomNumberGenerator = ctx["rng"]
	var prev: Dictionary = ctx.get("prev", {})
	var kinds := _kinds(events)
	var hand_kinds := _kinds(hand_events)
	var hand_base := base_points(hand_events)
	var ranks := _ranks(hand_cards)
	var fifteens := count_type(events, "fifteen")
	var runs := count_type(events, "run")
	var pairs := count_pairs(events)
	var cut: PlayingCard = ctx["cut_card"]
	if loadout.has_peg("PEG-105"):
		_add(out, "PEG-105", 3 * fifteens if fifteens > 0 else -5)
	if loadout.has_peg("PEG-106"):
		_add(out, "PEG-106", 5 * runs if runs > 0 else -2)
	if loadout.has_peg("PEG-107"):
		_add(out, "PEG-107", 2 * pairs if pairs > 0 else -3)
	if loadout.has_peg("PEG-108") and count_pairs(hand_events) > 0 and count_type(hand_events, "run") > 0:
		_add(out, "PEG-108", 7)
	if loadout.has_peg("PEG-109"):
		_add(out, "PEG-109", mini(2 * kinds.size(), 8))
	if loadout.has_peg("PEG-110") and fifteens == 0:
		_add(out, "PEG-110", 6)
	if loadout.has_peg("PEG-111") and is_dealer:
		_add(out, "PEG-111", 5 if base_points(ctx["crib_events"]) >= 10 else -2)
	if loadout.has_peg("PEG-112"):
		_add(out, "PEG-112", mini(_kinds(ctx["opp_events"]).size(), 4))
	if loadout.has_peg("PEG-113"):
		var opp_kinds := _kinds(ctx["opp_events"]).size()
		var gap := 2
		if kinds.size() > opp_kinds:
			gap = 1
		elif kinds.size() < opp_kinds:
			gap = 3
		_add(out, "PEG-113", 0, gap)
	if loadout.has_peg("PEG-114") and is_dealer:
		var matches := 0
		for card in ctx["crib_cards"]:
			if ranks.has(card.rank):
				matches += 1
		_add(out, "PEG-114", mini(2 * matches, 6))
	if cut != null:
		if loadout.has_peg("PEG-115") and ranks.has(cut.rank):
			_add(out, "PEG-115", 5)
		if loadout.has_peg("PEG-116") and ranks.has(cut.rank):
			_add(out, "PEG-116", 4)
		if loadout.has_peg("PEG-117"):
			var same_suit := 0
			for card in hand_cards:
				if card.suit == cut.suit:
					same_suit += 1
			_add(out, "PEG-117", mini(same_suit, 4))
	if loadout.has_peg("PEG-118") and hand_base >= 20:
		_add(out, "PEG-118", 5)
	if loadout.has_peg("PEG-119") and hand_base <= 10:
		_add(out, "PEG-119", 6)
	if loadout.has_peg("PEG-120"):
		if kinds.size() >= 2:
			_add(out, "PEG-120", 3)
		elif kinds.size() == 1:
			_add(out, "PEG-120", -2)
	if loadout.has_peg("PEG-121"):
		var repeats := 0
		var seen := {}
		for event in scoring:
			if seen.has(event["type"]):
				repeats += 1
			seen[event["type"]] = true
		_add(out, "PEG-121", mini(2 * repeats, 8))
	if loadout.has_peg("PEG-122") and not scoring.is_empty():
		_add(out, "PEG-122", 5)
	if loadout.has_peg("PEG-123") and not hand_events.is_empty() and not hand_cards.is_empty():
		var covered := _covered(hand_events)
		var all_in := true
		for card in hand_cards:
			if not covered.has(card):
				all_in = false
		if all_in:
			_add(out, "PEG-123", 15)
	if loadout.has_peg("PEG-124") and not hand_cards.is_empty():
		var covered := _covered(hand_events)
		var dead := 0
		for card in hand_cards:
			if not covered.has(card):
				dead += 1
		_add(out, "PEG-124", -mini(2 * dead, 6))
	if loadout.has_peg("PEG-125") and not is_dealer:
		for event in scoring_events(ctx["opp_crib_events"]):
			if event["type"] == "fifteen" or PAIR_TYPES.has(event["type"]):
				_add(out, "PEG-125", 2)
				break
	var opp_crib := base_points(ctx["opp_crib_events"])
	if loadout.has_peg("PEG-126") and not is_dealer and opp_crib > 0:
		_add(out, "PEG-126", 0, mini(3, opp_crib))
	if loadout.has_peg("PEG-127") and is_dealer:
		_add(out, "PEG-127", mini(_kinds(ctx["crib_events"]).size(), 5))
	if loadout.has_peg("PEG-128") and is_dealer and not prev.is_empty() and prev.get("dealer", "") != CribbageRound.PLAYER_ID:
		_add(out, "PEG-128", 4)
	if loadout.has_peg("PEG-129") and int(prev.get("base", 0)) >= 15:
		_add(out, "PEG-129", 3)
	var behind_at_start: int = int(ctx["start_scores"]["opponent"]) - int(ctx["start_scores"]["player"])
	if loadout.has_peg("PEG-133") and behind_at_start < 0:
		_add(out, "PEG-133", 5)
	if loadout.has_peg("PEG-134") and behind_at_start == 0:
		_add(out, "PEG-134", 8)
	if loadout.has_peg("PEG-135") and scoring_events(hand_events).size() >= 2 and _shares_cards(hand_events):
		_add(out, "PEG-135", 4)
	if loadout.has_peg("PEG-136") and scoring_events(hand_events).size() >= 2 and not _shares_cards(hand_events):
		_add(out, "PEG-136", 5)
	if loadout.has_peg("PEG-137") and not scoring.is_empty():
		_add(out, "PEG-137", 5)
	if loadout.has_peg("PEG-138") and not scoring.is_empty():
		_add(out, "PEG-138", 10 if rng.randf() < 0.5 else -4)
	if loadout.has_peg("PEG-139") and is_dealer and cut != null and rng.randf() < 0.2:
		_add(out, "PEG-139", 10)
	if loadout.has_peg("PEG-142") and bool(ctx["crib_manipulated"]):
		_add(out, "PEG-142", 4)
	var draws: int = ctx["draws"]
	if loadout.has_peg("PEG-143") and draws >= 3:
		_add(out, "PEG-143", -3)
	if loadout.has_peg("PEG-144") and draws >= 1:
		_add(out, "PEG-144", 6)
	if loadout.has_peg("PEG-145") and fifteens > 0:
		_add(out, "PEG-145", 3)
	if loadout.has_peg("PEG-146") and pairs > 0:
		_add(out, "PEG-146", 4)
	if loadout.has_peg("PEG-147") and runs > 0:
		_add(out, "PEG-147", 4)
	if loadout.has_peg("PEG-148") and hand_kinds.size() >= 3:
		_add(out, "PEG-148", 6)
	if loadout.has_peg("PEG-149") and bool(ctx["final_hand"]) and hand_base < 15:
		_add(out, "PEG-149", 10)


# Pegs 082..104: previous-hand memory, hand shape, dividends, dealer position, pegging events and draws.
static func _resolve_082_104(loadout: ScoreLoadout, ctx: Dictionary, out: Array[Dictionary]) -> void:
	var events: Array = ctx["events"]
	var hand_cards: Array = ctx["hand_cards"]
	var is_dealer: bool = ctx["is_dealer"]
	var removals: int = ctx["removals"]
	var prev: Dictionary = ctx.get("prev", {})
	var ranks := _ranks(hand_cards)
	if loadout.has_peg("PEG-082") and bool(prev.get("lost", false)):
		_add(out, "PEG-082", 8)
	if loadout.has_peg("PEG-083"):
		_add(out, "PEG-083", mini(ranks.size(), 5))
	if loadout.has_peg("PEG-084"):
		var suits := {}
		for card in hand_cards:
			suits[card.suit] = int(suits.get(card.suit, 0)) + 1
		for suit in suits:
			if int(suits[suit]) >= 3:
				_add(out, "PEG-084", 3)
				break
	if loadout.has_peg("PEG-085"):
		_add(out, "PEG-085", mini(2 * count_pairs(events), 8))
	if loadout.has_peg("PEG-086"):
		_add(out, "PEG-086", mini(2 * count_type(events, "run"), 8))
	if loadout.has_peg("PEG-087"):
		_add(out, "PEG-087", mini(count_type(events, "fifteen"), 6))
	if loadout.has_peg("PEG-088") and not hand_cards.is_empty() and ranks.size() == hand_cards.size():
		_add(out, "PEG-088", 6)
	if loadout.has_peg("PEG-089") and is_dealer and not scoring_events(ctx["crib_events"]).is_empty():
		_add(out, "PEG-089", 3)
	if loadout.has_peg("PEG-090") and not is_dealer and not scoring_events(ctx["opp_crib_events"]).is_empty():
		_add(out, "PEG-090", 2)
	if loadout.has_peg("PEG-091"):
		_add(out, "PEG-091", 2 * removals)
	if loadout.has_peg("PEG-092"):
		_add(out, "PEG-092", ctx["discards"].size())
	if loadout.has_peg("PEG-093") and is_dealer:
		_add(out, "PEG-093", 3)
	if loadout.has_peg("PEG-094") and not is_dealer:
		_add(out, "PEG-094", 4)
	if loadout.has_peg("PEG-095"):
		var streak := 0
		var total := 0
		for points in ctx["play_points"]:
			streak = mini(streak + 1, 5) if int(points) > 0 else 0
			total += streak
		_add(out, "PEG-095", total)
	if loadout.has_peg("PEG-096"):
		_add(out, "PEG-096", 2 * count_type(events, "go"))
	if loadout.has_peg("PEG-097") and int(ctx["cards_left"]) == 0 and int(ctx["last_play"]) > 0:
		_add(out, "PEG-097", 3)
	if loadout.has_peg("PEG-098") and bool(ctx["pegged"]):
		_add(out, "PEG-098", 2)
	if loadout.has_peg("PEG-099"):
		_add(out, "PEG-099", 5 * int(ctx["forced_go"]))
	var size := hand_cards.size()
	if loadout.has_peg("PEG-100"):
		_add(out, "PEG-100", size)
	if loadout.has_peg("PEG-101") and size <= 3:
		_add(out, "PEG-101", 8)
	if loadout.has_peg("PEG-102") and size >= 5:
		_add(out, "PEG-102", 12)
	if loadout.has_peg("PEG-103"):
		_add(out, "PEG-103", mini(int(ctx["draws"]), 4))
	if loadout.has_peg("PEG-104"):
		_add(out, "PEG-104", mini(2 * loadout.cards_removed, 10))


static func _add(out: Array[Dictionary], id: String, points: int, steal := 0) -> void:
	if points != 0 or steal != 0:
		out.append({"id": id, "points": points, "steal": steal})
