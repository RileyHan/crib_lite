extends SceneTree

# PegRules: hand-level pegs 082-149 resolved against a hand context.

var failures := 0


func check(label: String, ok: bool) -> void:
	if not ok:
		failures += 1
		print("FAIL %s" % label)


func _loadout(ids: Array) -> ScoreLoadout:
	var loadout := ScoreLoadout.new("player", RandomNumberGenerator.new())
	for id in ids:
		loadout.add_peg(load("res://resources/pegs/%s.tres" % id))
	return loadout


func _card(rank: int, suit := PlayingCard.Suit.CLUBS) -> PlayingCard:
	return PlayingCard.new(rank, suit, "player")


func _event(type: String, points: int, cards: Array) -> Dictionary:
	return {"type": type, "points": points, "cards": cards}


func _ctx(events: Array, extra := {}) -> Dictionary:
	var ctx := {"events": events, "hand_events": events, "crib_events": [], "opp_events": [], "opp_peg_events": [],
		"hand_cards": [], "crib_cards": [], "discards": [], "removals": 0, "is_dealer": false, "last_play": -1,
		"rng": RandomNumberGenerator.new()}
	ctx.merge(extra, true)
	return ctx


func _pts(results: Array, id: String) -> int:
	var total := 0
	for rule in results:
		if rule["id"] == id:
			total += int(rule["points"])
	return total


func _steal(results: Array, id: String) -> int:
	var total := 0
	for rule in results:
		if rule["id"] == id:
			total += int(rule["steal"])
	return total


func _run(id: String, ctx: Dictionary) -> Array[Dictionary]:
	return PegRules.resolve(_loadout([id]), ctx)


func _init() -> void:
	var five := _card(5)
	var ten := _card(10)
	var six := _card(6)
	var nine := _card(9)
	var f1 := _event("fifteen", 2, [five, ten])
	var f2 := _event("fifteen", 2, [six, nine])
	var pair := _event("pair", 2, [_card(4), _card(4)])
	var hand := [five, ten, six, nine]

	check("082 second wind after a lost hand", _pts(_run("PEG-082", _ctx([], {"prev": {"lost": true}})), "PEG-082") == 8)
	check("082 silent after a won hand", _run("PEG-082", _ctx([], {"prev": {"lost": false}})).is_empty())
	check("083 distinct ranks", _pts(_run("PEG-083", _ctx([], {"hand_cards": hand})), "PEG-083") == 4)
	check("084 three of a suit", _pts(_run("PEG-084", _ctx([], {"hand_cards": hand})), "PEG-084") == 3)
	check("085 pair dividend", _pts(_run("PEG-085", _ctx([pair, pair, pair, pair, pair])), "PEG-085") == 8)
	check("087 fifteen payout", _pts(_run("PEG-087", _ctx([f1, f2])), "PEG-087") == 2)
	check("088 no repeat", _pts(_run("PEG-088", _ctx([], {"hand_cards": hand})), "PEG-088") == 6)
	check("089 crib echo", _pts(_run("PEG-089", _ctx([], {"is_dealer": true, "crib_events": [f1]})), "PEG-089") == 3)
	check("090 opponent crib tax", _pts(_run("PEG-090", _ctx([], {"opp_crib_events": [f1]})), "PEG-090") == 2)
	check("092 discard reward", _pts(_run("PEG-092", _ctx([], {"discards": [five, ten]})), "PEG-092") == 2)
	check("093 dealer advantage", _pts(_run("PEG-093", _ctx([], {"is_dealer": true})), "PEG-093") == 3)
	check("094 nondealer edge", _pts(_run("PEG-094", _ctx([])), "PEG-094") == 4)
	check("095 streak 1+2+3", _pts(_run("PEG-095", _ctx([], {"play_points": [2, 2, 2, 0, 2]})), "PEG-095") == 7)
	check("097 last card scores", _pts(_run("PEG-097", _ctx([], {"cards_left": 0, "last_play": 2})), "PEG-097") == 3)
	check("099 forced go", _pts(_run("PEG-099", _ctx([], {"forced_go": 2})), "PEG-099") == 10)
	check("101 small hand", _pts(_run("PEG-101", _ctx([], {"hand_cards": [five, ten, six]})), "PEG-101") == 8)
	check("103 draws capped", _pts(_run("PEG-103", _ctx([], {"draws": 9})), "PEG-103") == 4)
	check("105 risky fifteen", _pts(_run("PEG-105", _ctx([f1, f2])), "PEG-105") == 6)
	check("105 risky fifteen penalty", _pts(_run("PEG-105", _ctx([pair])), "PEG-105") == -5)
	check("108 balanced hand", _pts(_run("PEG-108", _ctx([pair, _event("run", 3, [_card(1), _card(2), _card(3)])])), "PEG-108") == 7)
	check("110 no fifteen", _pts(_run("PEG-110", _ctx([pair])), "PEG-110") == 6)
	check("111 crib threshold", _pts(_run("PEG-111", _ctx([], {"is_dealer": true, "crib_events": [_event("run", 12, [five])]})), "PEG-111") == 5)
	check("113 snatcher steals 3 when behind on types", _steal(_run("PEG-113", _ctx([f1], {"opp_events": [pair, _event("run", 3, [five])]})), "PEG-113") == 3)
	check("115 cut matches hand", _pts(_run("PEG-115", _ctx([], {"hand_cards": hand, "cut_card": _card(5, PlayingCard.Suit.HEARTS)})), "PEG-115") == 5)
	check("117 suit match", _pts(_run("PEG-117", _ctx([], {"hand_cards": hand, "cut_card": _card(2)})), "PEG-117") == 4)
	check("118 hand lock", _pts(_run("PEG-118", _ctx([_event("fifteen", 22, [five])])), "PEG-118") == 5)
	check("119 low score", _pts(_run("PEG-119", _ctx([f1])), "PEG-119") == 6)
	check("120 two types", _pts(_run("PEG-120", _ctx([f1, pair])), "PEG-120") == 3)
	check("121 repeat offender", _pts(_run("PEG-121", _ctx([f1, f2, pair])), "PEG-121") == 2)
	var suited := [_card(1, PlayingCard.Suit.HEARTS), _card(5, PlayingCard.Suit.HEARTS), _card(9, PlayingCard.Suit.HEARTS), _card(12, PlayingCard.Suit.SPADES)]
	check("039 three suited cards", _pts(_run("PEG-039", _ctx([], {"hand_cards": suited})), "PEG-039") == 15)
	check("040 three suited cards", _pts(_run("PEG-040", _ctx([], {"hand_cards": suited})), "PEG-040") == 14)
	check("040 cut joins the suit", _pts(_run("PEG-040", _ctx([], {"hand_cards": suited, "cut_card": _card(10, PlayingCard.Suit.HEARTS)})), "PEG-040") == 20)
	check("039 needs three suited", _pts(_run("PEG-039", _ctx([], {"hand_cards": [suited[0], suited[1], suited[3], _card(3, PlayingCard.Suit.CLUBS)]})), "PEG-039") == 0)
	check("123 clean sweep", _pts(_run("PEG-123", _ctx([f1, f2], {"hand_cards": hand})), "PEG-123") == 15)
	check("124 dead weight", _pts(_run("PEG-124", _ctx([f1], {"hand_cards": hand})), "PEG-124") == -4)
	check("126 crib sabotage steals up to 3", _steal(_run("PEG-126", _ctx([], {"opp_crib_events": [f1]})), "PEG-126") == 2)
	check("128 dealer switch", _pts(_run("PEG-128", _ctx([], {"is_dealer": true, "prev": {"dealer": "opponent"}})), "PEG-128") == 4)
	check("129 hand momentum", _pts(_run("PEG-129", _ctx([], {"prev": {"base": 16}})), "PEG-129") == 3)
	check("133 lead tax", _pts(_run("PEG-133", _ctx([], {"start_scores": {"player": 10, "opponent": 4}})), "PEG-133") == 5)
	check("134 tied game", _pts(_run("PEG-134", _ctx([], {"start_scores": {"player": 4, "opponent": 4}})), "PEG-134") == 8)
	check("135 overlap", _pts(_run("PEG-135", _ctx([f1, _event("pair", 2, [five, _card(5)])])), "PEG-135") == 4)
	check("136 separate sets", _pts(_run("PEG-136", _ctx([f1, f2])), "PEG-136") == 5)
	check("143 and 144 on three draws", _pts(_run("PEG-143", _ctx([], {"draws": 3})), "PEG-143") == -3 and _pts(_run("PEG-144", _ctx([], {"draws": 3})), "PEG-144") == 6)
	check("145 first fifteen", _pts(_run("PEG-145", _ctx([f1, f2])), "PEG-145") == 3)
	check("148 score variety", _pts(_run("PEG-148", _ctx([f1, pair, _event("run", 3, [five])])), "PEG-148") == 6)
	check("149 last chance", _pts(_run("PEG-149", _ctx([f1], {"final_hand": true})), "PEG-149") == 10)
	check("149 only on the final hand", _run("PEG-149", _ctx([f1])).is_empty())

	var grants := PegRules.mult_grants(_loadout(["PEG-130", "PEG-132", "PEG-140"]), _ctx([], {
		"prev": {"kinds": ["fifteen", "pair", "run"]}, "start_scores": {"player": 0, "opponent": 5}, "removals": 1}))
	check("mult pegs 130 132 140", grants.get("PEG-130") == 1.0 and grants.get("PEG-132") == 2.0 and grants.get("PEG-140") == 1.0)
	check("141 crib mult capped", PegRules.crib_mult_grants(_loadout(["PEG-141"]), _ctx([], {"discards": [five, ten, six, nine]}))["PEG-141"] == 3.0)

	var ids: Array = []
	for number in range(82, 150):
		ids.append("PEG-%03d" % number)
	var everything := PegRules.resolve(_loadout(ids), _ctx([f1, f2, pair], {"hand_cards": hand, "cut_card": five}))
	check("every peg evaluates without error", everything.size() > 20)
	print("PEG_RULES_HAND: %s" % ("PASS" if failures == 0 else "FAILED (%d)" % failures))
	quit(1 if failures > 0 else 0)
