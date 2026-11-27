class_name TokenEffects
extends RefCounted

# Activates single-use tokens. `context` keys (all optional, depending on the token):
#   card: PlayingCard  rank: int (1-13)  suit: PlayingCard.Suit  round: CribbageRound  run: RunState  shop: UpgradeShop
# Returns {"ok": bool, "message": String}. A token is consumed from the loadout only when `ok` is true.

const ENHANCEMENTS := ["reinforcement", "amplifier", "golden_edge", "lucky_charm", "marked"]


static func use(token: TokenData, loadout: ScoreLoadout, context: Dictionary) -> Dictionary:
	if not loadout.tokens.has(token):
		return _fail("You do not own that token.")
	var result := _activate(token, loadout, context)
	if result["ok"]:
		loadout.remove_token(token)
	return result


static func _activate(token: TokenData, loadout: ScoreLoadout, context: Dictionary) -> Dictionary:
	var card: PlayingCard = context.get("card", null)
	var round_state: CribbageRound = context.get("round", null)
	var run: RunState = context.get("run", null)
	var kind := token.kind
	if kind in ENHANCEMENTS or kind in ["inked", "chromatic", "heavyweight"]:
		if card == null or card.owner_id != loadout.owner_id:
			return _fail("Select one of your cards.")
	match kind:
		"reinforcement", "amplifier", "golden_edge", "lucky_charm", "marked":
			if card.enhancements.has(kind):
				return _fail("That card already has %s." % token.display_name)
			card.enhancements[kind] = true
			loadout.enhanced = true
			return _ok("%s applied to %s." % [token.display_name, _name(card)])
		"heavyweight":
			card.value_bonus += 2
			return _ok("%s now counts for %d." % [_name(card), card.cribbage_value()])
		"inked":
			var rank: int = context.get("rank", 0)
			if rank < 1 or rank > 13 or rank == card.rank:
				return _fail("Choose a different rank.")
			card.rank = rank
			return _ok("Card is now %s." % _name(card))
		"chromatic":
			var suit: int = context.get("suit", -1)
			if suit < 0 or suit == card.suit:
				return _fail("Choose a second suit different from the card's own.")
			card.second_suit = suit
			return _ok("%s counts as two suits for flushes." % _name(card))
		"mulligan":
			if round_state == null or not round_state.mulligan():
				return _fail("Needs the discard phase and enough cards in the draw pile.")
			return _ok("New hand drawn.")
		"second_chance":
			if round_state == null or card == null or round_state.swap_card(card) == null:
				return _fail("Pick a card in your hand during the discard phase.")
			return _ok("Card replaced.")
		"loaded_deck":
			var wanted: int = context.get("rank", 0)
			if round_state == null or card == null or wanted < 1 or round_state.load_rank(card, wanted) == null:
				return _fail("No card of that rank is left in your draw pile (token kept).")
			return _ok("Swapped for the next %s." % PlayingCard.RANK_LABELS[wanted - 1])
		"suit_swap":
			var new_suit: int = context.get("suit", -1)
			if round_state == null or card == null or new_suit < 0 or not round_state.temporary_change(card, 0, new_suit):
				return _fail("Pick a hand card and a suit.")
			return _ok("Suit changed for this hand.")
		"wild_card":
			var new_rank: int = context.get("rank", 0)
			if round_state == null or card == null or new_rank < 1 or not round_state.temporary_change(card, new_rank, -1):
				return _fail("Pick a hand card and a rank.")
			return _ok("Card counts as %s this hand." % PlayingCard.RANK_LABELS[new_rank - 1])
		"the_cut":
			if round_state == null or round_state.replace_cut() == null:
				return _fail("Only usable once per hand, after the starter is shown and before any play.")
			return _ok("Starter replaced.")
		"emergency_fund":
			if run == null:
				return _fail("Needs an active run.")
			run.grant(10)
			return _ok("+10 currency.")
		"insurance":
			if loadout.insurance_active:
				return _fail("Insurance is already active.")
			loadout.insurance_active = true
			return _ok("Insurance active for the next encounter.")
		"shop_voucher":
			if loadout.voucher_active:
				return _fail("A voucher is already active.")
			loadout.voucher_active = true
			return _ok("Your next purchase costs 25% less.")
		"scavenger":
			if loadout.scavenger_active:
				return _fail("Scavenger is already active.")
			loadout.scavenger_active = true
			return _ok("Win the next encounter to receive a token.")
		"lucky_break":
			var shop: UpgradeShop = context.get("shop", null)
			if shop == null or not shop.free_reroll():
				return _fail("Use while in the shop.")
			return _ok("Shop rerolled.")
		"clean_slate":
			return _fail("No negative status effect to remove (token kept).")
	return _activate_late(token, loadout, context)


# Tokens 021..050. Hand-end tokens are armed on the loadout and resolved by TokenRules.
static func _activate_late(token: TokenData, loadout: ScoreLoadout, context: Dictionary) -> Dictionary:
	var card: PlayingCard = context.get("card", null)
	var other: PlayingCard = context.get("other", null)
	var round_state: CribbageRound = context.get("round", null)
	var rng: RandomNumberGenerator = context.get("rng", null)
	if rng == null:
		rng = loadout.rng if loadout.rng != null else RandomNumberGenerator.new()
	var kind := token.kind
	if kind in TokenRules.ARMED:
		if loadout.armed.has(kind):
			return _fail("%s is already armed." % token.display_name)
		loadout.armed[kind] = {"armed_by": token.id}
		return _ok("%s armed for this hand." % token.display_name)
	match kind:
		"hand_spy":
			if round_state == null or round_state.reveal_opponent_hand().is_empty():
				return _fail("Use during the discard or pegging phase.")
			return _ok("Opponent's hand revealed.")
		"crib_picker":
			if round_state == null or card == null or round_state.swap_opponent_crib_card(card, rng) == null:
				return _fail("Pick one of the opponent's crib discards.")
			return _ok("Opponent's crib card swapped.")
		"pocket_change":
			if round_state == null or round_state.steal_from_opponent(5) <= 0:
				return _fail("The opponent has no points to take.")
			return _ok("Stole points from the opponent.")
		"extra_pocket", "deep_pocket":
			if loadout.next_extra > 0:
				return _fail("An extra-card token is already queued.")
			loadout.next_extra = 1 if kind == "extra_pocket" else 2
			return _ok("%d extra card(s) next hand." % loadout.next_extra)
		"hand_trimmer", "trade_secret":
			if round_state == null or card == null or round_state.swap_card(card) == null:
				return _fail("Pick a card in your hand during the discard phase.")
			return _ok("Card replaced.")
		"crib_saboteur":
			if round_state == null or card == null or round_state.swap_crib_with_pile(card, rng) == null:
				return _fail("Pick one of your crib discards.")
			return _ok("Crib card swapped with the draw pile.")
		"crib_forecast":
			if round_state == null or round_state.forecast_cut() == null:
				return _fail("Use during the discard phase.")
			return _ok("Cut card revealed.")
		"dealers_choice":
			if loadout.next_dealer != "":
				return _fail("The next dealer is already chosen.")
			loadout.next_dealer = loadout.owner_id
			return _ok("You deal next hand.")
		"discard_insurance":
			if round_state == null or card == null or other == null or not round_state.swap_crib_with_hand(card, other):
				return _fail("Pick a crib discard and a hand card.")
			return _ok("Cards exchanged.")
		"loaded_draw":
			var wanted: int = context.get("rank", 0)
			if round_state == null or wanted < 1 or wanted > 13:
				return _fail("Choose a rank.")
			round_state.loaded_rank = wanted
			return _ok("Your next draw prefers that rank.")
		"crib_swap":
			if round_state == null or card == null or other == null or not round_state.swap_crib_cards(card, other):
				return _fail("Pick one of your crib discards and one of the opponent's.")
			return _ok("Crib cards traded.")
		"pegging_preview":
			if round_state == null or round_state.reveal_pegging_cards().is_empty():
				return _fail("Use during pegging.")
			return _ok("Opponent's remaining pegging cards revealed.")
		"wild_discard":
			var rank: int = context.get("rank", 0)
			if round_state == null or card == null or not round_state.wild_discard(card, rank):
				return _fail("Pick one of your crib discards and a rank.")
			return _ok("Crib card is wild for this hand.")
		"score_audit":
			var index: int = context.get("index", -1)
			if round_state == null or round_state.audit(index) <= 0:
				return _fail("Use after scoring and pick a scoring combination.")
			return _ok("Audit bonus awarded.")
	return _fail("Unknown token.")


static func _name(card: PlayingCard) -> String:
	return "%s of %s" % [card.rank_label(), card.suit_label().capitalize()]


static func _ok(message: String) -> Dictionary:
	return {"ok": true, "message": message}


static func _fail(message: String) -> Dictionary:
	return {"ok": false, "message": message}
