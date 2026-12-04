extends SceneTree

# PegRules: hand-level pegs 051-075 resolved against a hand context.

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


func _event(type: String, points: int, ranks: Array) -> Dictionary:
	var cards: Array = []
	for rank in ranks:
		cards.append(PlayingCard.new(rank, PlayingCard.Suit.CLUBS, "player"))
	return {"type": type, "points": points, "cards": cards}


func _ctx(events: Array) -> Dictionary:
	return {"events": events, "hand_events": events, "crib_events": [], "opp_events": [], "opp_peg_events": [],
		"hand_cards": [], "crib_cards": [], "discards": [], "removals": 0, "is_dealer": false, "last_play": -1,
		"rng": RandomNumberGenerator.new()}


func _points(results: Array, id: String) -> int:
	var total := 0
	for rule in results:
		if rule["id"] == id:
			total += int(rule["points"])
	return total


func _init() -> void:
	var run := _event("run", 3, [3, 4, 5])
	var fifteens := [_event("fifteen", 2, [5, 10]), _event("fifteen", 2, [5, 10]), _event("fifteen", 2, [6, 9])]
	var results := PegRules.resolve(_loadout(["PEG-051"]), _ctx([run]))
	check("run reward 3 cards", _points(results, "PEG-051") == 15)
	results = PegRules.resolve(_loadout(["PEG-054"]), _ctx([run, _event("run", 3, [6, 7, 8])]))
	check("run milestone every second run", _points(results, "PEG-054") == 5)
	results = PegRules.resolve(_loadout(["PEG-052"]), _ctx(fifteens))
	check("fifteen toll steals per fifteen", results.size() == 1 and results[0]["steal"] == 3)
	results = PegRules.resolve(_loadout(["PEG-061"]), _ctx(fifteens))
	check("runaway without a run loses 5", _points(results, "PEG-061") == -5)
	results = PegRules.resolve(_loadout(["PEG-075"]), _ctx(fifteens))
	check("misdeal with no pairs", _points(results, "PEG-075") == 12)
	results = PegRules.resolve(_loadout(["PEG-075"]), _ctx([_event("pair", 2, [4, 4])]))
	check("misdeal with a pair", _points(results, "PEG-075") == -2)
	results = PegRules.resolve(_loadout(["PEG-073"]), _ctx(fifteens))
	check("scorekeeper counts events after the first", _points(results, "PEG-073") == 4)
	results = PegRules.resolve(_loadout(["PEG-071"]), _ctx(fifteens))
	check("overdraw with no removals loses 3", _points(results, "PEG-071") == -3)
	var ctx := _ctx(fifteens)
	ctx["removals"] = 5
	results = PegRules.resolve(_loadout(["PEG-057"]), ctx)
	check("hand purge capped at 9", _points(results, "PEG-057") == 9)
	check("five alarm mult grants for fifteens with a five", PegRules.mult_grants(_loadout(["PEG-062"]), _ctx(fifteens))["PEG-062"] == 4.0)
	check("no rules without pegs", PegRules.resolve(_loadout([]), _ctx(fifteens)).is_empty())
	print("PEG_RULES: %s" % ("PASS" if failures == 0 else "FAILED (%d)" % failures))
	quit(1 if failures > 0 else 0)
