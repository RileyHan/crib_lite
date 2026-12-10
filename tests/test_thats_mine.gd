extends SceneTree

# PEG-028 That's Mine!: once per hand after pegging, trade one of your cards for a random opponent card.

const DeckScript = preload("res://scripts/gameplay/deck.gd")

var failures := 0


func _check(actual: Variant, expected: Variant, label: String) -> void:
	if actual != expected:
		push_error("FAIL %s: expected %s, got %s" % [label, str(expected), str(actual)])
		failures += 1


func _round(with_peg: bool) -> CribbageRound:
	var loadout := ScoreLoadout.new()
	if with_peg:
		for peg in PegCatalog.all():
			if peg.id == "PEG-028":
				loadout.pegs.append(peg)
	var round_state := CribbageRound.new(DeckScript.new(CribbageRound.PLAYER_ID), DeckScript.new(CribbageRound.OPPONENT_ID))
	round_state.loadout = loadout
	round_state.deal()
	round_state.phase = CribbageRound.Phase.SHOW
	return round_state


func _initialize() -> void:
	var without := _round(false)
	_check(without.thats_mine_offer(), null, "no peg, no offer")

	var round_state := _round(true)
	var offered := round_state.thats_mine_offer()
	_check(offered != null, true, "offer exists")
	_check(round_state.hands[CribbageRound.OPPONENT_ID].cards.has(offered), true, "offer is an opponent card")

	var mine: PlayingCard = round_state.hands[CribbageRound.PLAYER_ID].cards[0]
	_check(round_state.thats_mine(mine, offered), true, "trade succeeds")
	_check(round_state.hands[CribbageRound.PLAYER_ID].cards.has(offered), true, "player holds the opponent card")
	_check(round_state.hands[CribbageRound.OPPONENT_ID].cards.has(mine), true, "opponent holds the player card")
	_check(round_state.thats_mine_offer(), null, "only once per hand")

	var player_deck: CardDeck = round_state.decks[CribbageRound.PLAYER_ID]
	var opponent_deck: CardDeck = round_state.decks[CribbageRound.OPPONENT_ID]
	var total: int = player_deck.cards.size() + opponent_deck.cards.size() + round_state.hands[CribbageRound.PLAYER_ID].cards.size() + round_state.hands[CribbageRound.OPPONENT_ID].cards.size() + round_state.crib.cards.size()
	round_state.cleanup()
	_check(player_deck.cards.has(mine), true, "cleanup returns the card to its owner's deck")
	_check(opponent_deck.cards.has(offered), true, "cleanup returns the other card to its owner's deck")
	_check(player_deck.cards.size() + opponent_deck.cards.size() >= total - 1, true, "no cards lost")

	if failures == 0:
		print("test_thats_mine: all passed")
	quit(1 if failures > 0 else 0)
