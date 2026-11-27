extends SceneTree

# Tokens 021..050: round manipulation, armed hand-end tokens and queued next-hand effects.

var failures := 0


func _check(actual: Variant, expected: Variant, label: String) -> void:
	if actual != expected:
		push_error("FAIL %s: expected %s, got %s" % [label, str(expected), str(actual)])
		failures += 1


func _token(kind: String) -> TokenData:
	for token in TokenCatalog.all():
		if token.kind == kind:
			return token
	return null


func _use(loadout: ScoreLoadout, kind: String, context: Dictionary) -> bool:
	loadout.add_token(_token(kind))
	return TokenEffects.use(loadout.tokens.back(), loadout, context)["ok"]


func _round(loadout: ScoreLoadout, dealer: String = "opponent") -> CribbageRound:
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	var r := CribbageRound.new(CardDeck.new("player"), CardDeck.new("opponent"), dealer)
	r.loadout = loadout
	r.deal(rng)
	return r


func _initialize() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 3
	var loadout := ScoreLoadout.new("player", rng)

	# Every kind is implemented (none falls through to "Unknown token").
	for token in TokenCatalog.all():
		if int(token.id.substr(4)) > 20:
			var result := TokenEffects._activate(token, loadout, {})
			loadout.armed.clear()
			loadout.next_extra = 0
			loadout.next_dealer = ""
			_check(result["message"] != "Unknown token.", true, "%s has an effect" % token.id)

	var r := _round(loadout)
	_check(_use(loadout, "hand_spy", {"round": r}), true, "Hand Spy")
	_check(r.opponent_revealed, true, "opponent revealed")
	var crib_card: PlayingCard = r.hands["player"].cards[0]
	var hand_card: PlayingCard = r.hands["player"].cards[1]
	var discards: Array[PlayingCard] = [crib_card, hand_card]
	_check(r.discard("player", discards), true, "discard")
	r.discard("opponent", [r.hands["opponent"].cards[0], r.hands["opponent"].cards[1]] as Array[PlayingCard])
	var kept: PlayingCard = r.hands["player"].cards[0]
	_check(_use(loadout, "discard_insurance", {"round": r, "card": crib_card, "other": kept}), true, "Discard Insurance")
	_check(r.crib.cards.has(kept) and r.hands["player"].cards.has(crib_card), true, "cards exchanged")
	_check(r.crib_manipulated, true, "crib flagged as manipulated")
	var theirs: PlayingCard = r.crib.cards.filter(func(c: PlayingCard) -> bool: return c.owner_id == "opponent")[0]
	_check(_use(loadout, "crib_picker", {"round": r, "card": theirs, "rng": rng}), true, "Crib Picker")
	_check(_use(loadout, "crib_forecast", {"round": r}), true, "Crib Forecast")
	_check(r.cut_forecast != null, true, "cut forecast stored")

	# Steal is limited by what the opponent holds.
	var r2 := _round(loadout)
	r2.scores["opponent"] = 3
	_check(r2.steal_from_opponent(5), 3, "Pocket Change capped at opponent score")
	_check(r2.scores["player"], 3, "points transferred")

	# Loaded Draw prefers the chosen rank.
	var r3 := _round(loadout)
	r3.loaded_rank = 7
	var drawn := r3.swap_card(r3.hands["player"].cards[0])
	_check(drawn.rank, 7, "Loaded Draw")

	# Extra Pocket keeps the extra card.
	loadout.next_extra = 2
	var r4 := _round(loadout)
	_check(r4.hands["player"].size(), 8, "Deep Pocket deal")
	_check(r4.discard_count("player"), 2, "Deep Pocket still discards two")
	_check(loadout.next_extra, 0, "extra consumed")

	# Armed tokens resolve at hand end.
	var ctx := {"hand_events": [], "events": [], "opp_events": [], "opp_peg_events": [], "opp_crib_events": [],
		"hand_cards": [PlayingCard.new(2, 0, "p"), PlayingCard.new(3, 0, "p"), PlayingCard.new(4, 1, "p"), PlayingCard.new(5, 2, "p")],
		"is_dealer": false, "scores": {"player": 4, "opponent": 9}, "rng": rng}
	loadout.armed = {"cold_read": {"armed_by": "TOK-043"}, "last_laugh": {"armed_by": "TOK-050"}, "backhand": {"armed_by": "TOK-047"}}
	var by_id := {}
	for result in TokenRules.resolve(loadout, ctx):
		by_id[result["id"]] = result["points"]
	_check(by_id.get("TOK-043"), 8, "Cold Read no repeats")
	_check(by_id.get("TOK-050"), 6, "Last Laugh when behind")
	_check(by_id.get("TOK-047"), 5, "Backhand when opponent pegs nothing")
	loadout.armed = {"double_agent": {"armed_by": "TOK-024"}, "late_fee": {"armed_by": "TOK-029"}}
	ctx["opp_events"] = [{"type": "pair", "points": 2, "cards": []}, {"type": "fifteen", "points": 2, "cards": []}]
	ctx["hand_events"] = [{"type": "run", "points": 3, "cards": []}]
	by_id.clear()
	for result in TokenRules.resolve(loadout, ctx):
		by_id[result["id"]] = result["steal"]
	_check(by_id.get("TOK-024"), 3, "Double Agent steals with a run")
	_check(by_id.get("TOK-029"), 2, "Late Fee one per distinct opponent type")

	# Armed tokens apply during a real round and are cleared afterwards; Point Guard blocks a loss.
	var r5 := _round(loadout)
	loadout.armed = {"cold_read": {"armed_by": "TOK-043"}, "point_guard": {"armed_by": "TOK-038"}}
	r5.scores["player"] = 5
	r5._apply_peg_rules()
	_check(r5.scores["player"] >= 5, true, "Point Guard never lowers the score")
	loadout.end_hand()
	_check(loadout.armed.is_empty(), true, "armed tokens cleared")

	# Dealer's Choice.
	_check(_use(loadout, "dealers_choice", {}), true, "Dealer's Choice")
	_check(loadout.next_dealer, "player", "dealer queued")

	if failures == 0:
		print("test_tokens_late: passed (0 failures)")
	quit(failures)
