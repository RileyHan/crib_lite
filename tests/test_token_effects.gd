extends SceneTree

# Token rules (TokenEffects) and the token tray widget.

const DeckScript = preload("res://scripts/gameplay/deck.gd")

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


func _round(loadout: ScoreLoadout) -> CribbageRound:
	var round_state := CribbageRound.new(DeckScript.new(CribbageRound.PLAYER_ID), DeckScript.new(CribbageRound.OPPONENT_ID))
	round_state.loadout = loadout
	round_state.deal()
	return round_state


func _use(kind: String, loadout: ScoreLoadout, context: Dictionary) -> Dictionary:
	for owned in loadout.tokens:
		if owned.kind == kind:
			return TokenEffects.use(owned, loadout, context)
	return TokenEffects.use(_token(kind), loadout, context)


func _initialize() -> void:
	_test_capacity()
	_test_arming()
	_test_round_tokens()
	_test_between_hands()
	_test_tray()
	_test_pocket_change()
	if failures == 0:
		print("test_token_effects: all passed")
	quit(1 if failures > 0 else 0)


func _test_pocket_change() -> void:
	var loadout := ScoreLoadout.new()
	var paid := [0]
	loadout.currency_sink = func(amount: int) -> void: paid[0] += amount
	var card := PlayingCard.new(5, PlayingCard.Suit.HEARTS, "player")
	card.add_enhancement("pocket_change")
	loadout.note_play(card)
	_check(paid[0], 3, "Pocket Change pays $3 as soon as the card is played")
	_check(loadout.pocket_coins, 0, "nothing is deferred to the payout when paid immediately")


func _test_capacity() -> void:
	var loadout := ScoreLoadout.new()
	_check(loadout.add_token(_token("wall")), true, "first token fits")
	_check(loadout.add_token(_token("cheat")), true, "second token fits")
	_check(loadout.add_token(_token("reaper")), false, "third token refused")
	_check(loadout.tokens.size(), 2, "capacity is 2")


func _test_arming() -> void:
	var loadout := ScoreLoadout.new()
	loadout.add_token(_token("double_points"))
	_check(_use("double_points", loadout, {})["ok"], false, "doubler needs a hand")
	_check(loadout.tokens.size(), 1, "failed use keeps the token")
	var round_state := _round(loadout)
	_check(_use("double_points", loadout, {"round": round_state})["ok"], true, "doubler arms")
	_check(loadout.armed.has("double_points"), true, "doubler is armed")
	_check(loadout.tokens.size(), 0, "used token is removed")


func _test_round_tokens() -> void:
	var loadout := ScoreLoadout.new()
	for kind in ["cheat", "mine_now"]:
		loadout.add_token(_token(kind))
	var round_state := _round(loadout)
	var hand: Array[PlayingCard] = round_state.hands[CribbageRound.PLAYER_ID].cards
	var deck: CardDeck = round_state.decks[CribbageRound.PLAYER_ID]
	var given := hand[0]
	var taken := deck.cards[0]
	_check(_use("cheat", loadout, {"round": round_state, "card": given, "replacement": taken})["ok"], true, "cheat works while discarding")
	_check(round_state.hands[CribbageRound.PLAYER_ID].cards.has(taken), true, "cheat gives the deck card")
	_check(round_state.hands[CribbageRound.PLAYER_ID].cards.has(given), false, "cheat takes the hand card")
	_check(_use("mine_now", loadout, {"round": round_state})["ok"], false, "mine now refused before the show")

	var mine: Array[PlayingCard] = round_state.hands[CribbageRound.PLAYER_ID].cards.duplicate()
	loadout.add_token(_token("mine_now"))
	round_state.phase = CribbageRound.Phase.SHOW
	_check(_use("mine_now", loadout, {"round": round_state})["ok"], true, "mine now works in the show")
	_check(round_state.hands[CribbageRound.OPPONENT_ID].cards.has(mine[0]), true, "hands are swapped")
	round_state.cleanup()
	_check(decks_hold(round_state, mine[0]), true, "swapped cards return to their owner's deck")

	var pegging_loadout := ScoreLoadout.new()
	pegging_loadout.add_token(_token("time_reversal"))
	var pegging_round := _round(pegging_loadout)
	_check(_use("time_reversal", pegging_loadout, {"round": pegging_round})["ok"], false, "time reversal only while pegging")
	pegging_round.phase = CribbageRound.Phase.PEGGING
	pegging_round._start_pegging()
	_check(_use("time_reversal", pegging_loadout, {"round": pegging_round})["ok"], true, "time reversal works while pegging")


func decks_hold(round_state: CribbageRound, card: PlayingCard) -> bool:
	return round_state.decks[card.owner_id].cards.has(card)


func _test_between_hands() -> void:
	var loadout := ScoreLoadout.new()
	for kind in ["reaper", "powered_up"]:
		loadout.add_token(_token(kind))
	var deck: CardDeck = DeckScript.new(CribbageRound.PLAYER_ID)
	var before := deck.cards.size()
	_check(_use("reaper", loadout, {"deck": deck})["ok"], true, "reaper works between hands")
	_check(deck.cards.size(), before - TokenEffects.REAPER_CARDS, "reaper removes four cards")
	loadout.add_token(_token("reaper"))
	var small: CardDeck = DeckScript.new(CribbageRound.PLAYER_ID)
	small.cards.resize(TokenEffects.MIN_DECK_AFTER_REAPER + 3)
	_check(_use("reaper", loadout, {"deck": small})["ok"], false, "reaper keeps a 20 card minimum")
	var rng := RandomNumberGenerator.new()
	rng.seed = 3
	var result := _use("powered_up", loadout, {"rng": rng})
	_check(result["ok"], true, "powered up works")
	_check(int(loadout.powered.get(result["key"], 0)), 1, "powered up records the entry")


func _test_tray() -> void:
	var loadout := ScoreLoadout.new()
	loadout.add_token(_token("wall"))
	loadout.add_token(_token("reaper"))
	var tray := TokenTray.new()
	root.add_child(tray)
	tray.setup(loadout)
	_check(tray.get_child_count(), 2, "tray shows each token")
	var pressed: Array[TokenData] = []
	tray.token_pressed.connect(func(token: TokenData) -> void: pressed.append(token))
	(tray.get_child(0) as Button).pressed.emit()
	_check(pressed.size(), 1, "pressing emits the token")
	tray.set_blocked({"reaper": "Use between hands"})
	_check((tray.get_child(1) as Button).disabled, true, "blocked token is disabled")
	_check((tray.get_child(0) as Button).disabled, false, "other token stays enabled")
	loadout.remove_token(loadout.tokens[0])
	_check(tray.get_child_count(), 1, "tray follows the loadout")
