class_name TokenEffects
extends RefCounted

# Rules for using a token (TOK-001..010). The UI later calls use() with the token and a context; nothing here draws anything.
# context keys: round (CribbageRound, in progress), encounter (Encounter), deck (the player's CardDeck), rng,
# card (the chosen card: Pocket Change target, or The Cheat's card to give up), replacement (The Cheat's chosen deck card).
# Returns {"ok": bool, "message": String}. A used token is removed from the loadout; a failed use changes nothing.

const MIN_DECK_AFTER_REAPER := 20
const REAPER_CARDS := 4


static func use(token: TokenData, loadout: ScoreLoadout, context: Dictionary) -> Dictionary:
	if not loadout.tokens.has(token):
		return _fail("You do not own that token")
	var result := _apply(token.kind, loadout, context)
	if result["ok"]:
		loadout.item_triggered.emit(token.id)
		loadout.remove_token(token)
	return result


static func _apply(kind: String, loadout: ScoreLoadout, context: Dictionary) -> Dictionary:
	var round_state: CribbageRound = context.get("round", null)
	var encounter: Encounter = context.get("encounter", null)
	var deck: CardDeck = context.get("deck", null)
	var rng: RandomNumberGenerator = context.get("rng", null)
	match kind:
		"double_points", "double_mult":
			if round_state == null or loadout.armed.has("double_points") or loadout.armed.has("double_mult"):
				return _fail("Only usable during a hand, one at a time")
			loadout.armed[kind] = {"scope": "", "won": false}
			return _ok("50/50 armed for the next phase scored")
		"wall":
			if round_state == null or loadout.armed.has("wall"):
				return _fail("The Wall needs a hand in progress and is not already up")
			loadout.armed["wall"] = {"scope": ""}
			return _ok("The opponent's next phase is blocked")
		"time_reversal":
			if round_state == null or not round_state.time_reverse():
				return _fail("Only usable during pegging")
			return _ok("Pegging restarted")
		"pocket_change":
			var card: PlayingCard = context.get("card", null)
			if card == null or card.enhancements.has("pocket_change"):
				return _fail("Pick a card without Pocket Change")
			card.enhancements["pocket_change"] = true
			return _ok("Pocket Change attached")
		"powered_up":
			var keys: Array = ScoreTable.TABLE.keys()
			if rng == null:
				rng = RandomNumberGenerator.new()
				rng.randomize()
			var key: String = keys[rng.randi_range(0, keys.size() - 1)]
			loadout.power_up(key)
			return _ok("%s gains +1 Mult" % ScoreTable.display_name(key), {"key": key})
		"ace_sleeve":
			if encounter == null or encounter.is_finished():
				return _fail("Only usable during a match")
			loadout.bonus_hands += 1
			return _ok("One more hand this match")
		"cheat":
			if round_state == null or not round_state.cheat(context.get("card", null), context.get("replacement", null)):
				return _fail("Only usable while discarding, with a card from your hand and one from your deck")
			return _ok("Card swapped")
		"mine_now":
			if round_state == null or not round_state.mine_now():
				return _fail("Only usable before the hands are scored")
			return _ok("Hands swapped until the hand ends")
		"reaper":
			if round_state != null and round_state.phase != CribbageRound.Phase.DONE or deck == null or deck.cards.size() - REAPER_CARDS < MIN_DECK_AFTER_REAPER:
				return _fail("Use between hands, and the deck must stay at %d cards or more" % MIN_DECK_AFTER_REAPER)
			if rng == null:
				rng = RandomNumberGenerator.new()
				rng.randomize()
			for _i in range(REAPER_CARDS):
				deck.cards.remove_at(rng.randi_range(0, deck.cards.size() - 1))
			loadout.cards_removed += REAPER_CARDS
			return _ok("Four cards removed from the deck")
	return _fail("This token has no effect")


static func _ok(message: String, extra: Dictionary = {}) -> Dictionary:
	var result := {"ok": true, "message": message}
	result.merge(extra)
	return result


static func _fail(message: String) -> Dictionary:
	return {"ok": false, "message": message}
