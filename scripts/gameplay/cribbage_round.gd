class_name CribbageRound
extends RefCounted

# UI-independent state for one deal: deal, discard, crib, cut, pegging, and hand scoring.

const DEAL_SIZE := 6
const KEEP_SIZE := 4
const MAX_HAND_SIZE := 6
const PLAYER_ID := "player"
const OPPONENT_ID := "opponent"

enum Phase { DISCARD, PEGGING, SHOW, DONE }

# Emitted once per positive score change, from the single _bank choke point (feeds Career Points).
signal points_earned(owner_id: String, points: int)
# The scoring events (hand, crib or pegging) behind one banked score; used for lifetime counters.
signal events_scored(owner_id: String, events: Array)

var dealer_id: String
var decks: Dictionary = {}
var hands: Dictionary = {}
var crib: Crib
var cut_card: PlayingCard
var pegging: Pegging
var phase: Phase = Phase.DISCARD
var scores: Dictionary = {PLAYER_ID: 0, OPPONENT_ID: 0}
var show_results: Array[Dictionary] = []
# Perks of the player seat; null when the round is played without perks.
var perks: PerkManager
# Every score change in the order it happened, used to decide who reached a target first.
var score_log: Array[Dictionary] = []
# Set by the encounter: the round ends the moment someone's carried-in total plus this hand's score reaches the target.
var target := 0
var carried: Dictionary = {PLAYER_ID: 0, OPPONENT_ID: 0}
var winner_id := ""
# Chips x Mult upgrades of the player seat. When set, only that seat can win the hand by reaching the target.
var loadout: ScoreLoadout
# Cards discarded beyond the crib (Open Table, Second Deal); they return to their deck when the hand is cleaned up.
var burned: Array[PlayingCard] = []
var second_deal_used := false
# Scholar's Eye relic: one random card of the player's draw pile revealed at the start of the hand.
var revealed_card: PlayingCard
# Lucky Dealer relic: 0 keeps the top card as the starter, 1 takes the next one; the other goes to the bottom of the deck.
var lucky_pick := 0
# The player's crib discards, and the show events scored so far by each seat.
var rule_discards: Array[PlayingCard] = []
# True on the encounter's last hand; set by Encounter.
var final_hand := false
# True once a crib discard was exchanged or otherwise manipulated (e.g. by a relic or token).
var crib_manipulated := false
var show_events: Dictionary = {PLAYER_ID: {"hand": [], "crib": []}, OPPONENT_ID: {"hand": [], "crib": []}}
# The active deck's id; set by the encounter.
var deck_id := ""
# Which scoring pass the points/events being emitted belong to: "pegging", "hand", "crib" or "".
var event_scope := ""
# True once any card was replaced, swapped or altered this hand (counts for deck unlock challenges).
var manipulated := false
var favor_used := false
var removed_from_pool: Array[PlayingCard] = []

func _init(player_deck: CardDeck, opponent_deck: CardDeck, round_dealer_id: String = OPPONENT_ID) -> void:
	decks[PLAYER_ID] = player_deck
	decks[OPPONENT_ID] = opponent_deck
	dealer_id = round_dealer_id
	hands[PLAYER_ID] = CardHand.new(PLAYER_ID)
	hands[OPPONENT_ID] = CardHand.new(OPPONENT_ID)
	crib = Crib.new(dealer_id)


func nondealer_id() -> String:
	return PLAYER_ID if dealer_id == OPPONENT_ID else OPPONENT_ID


var retained_extra := 0


func deal(rng: RandomNumberGenerator = null) -> void:
	if loadout != null and loadout.next_extra > 0:
		retained_extra = loadout.next_extra
		loadout.next_extra = 0
	for id in decks:
		decks[id].shuffle(rng)
		decks[id].deal_to(hands[id], deal_size(id))
	revealed_card = null
	opponent_revealed = false
	if loadout != null and loadout.has_hook("scholars_eye"):
		var pile: Array[PlayingCard] = decks[PLAYER_ID].cards
		if not pile.is_empty():
			revealed_card = pile[(rng if rng != null else RandomNumberGenerator.new()).randi_range(0, pile.size() - 1)]
	if perks != null:
		for event in perks.dispatch(PerkData.Trigger.HAND_STARTED, {"owner_id": perks.owner_id, "scope": "deal"}):
			_bank(perks.owner_id, event["points"])
			show_results.append({"label": "Perk: %s" % event["description"], "owner_id": perks.owner_id, "result": {"total": event["points"], "events": [event]}})


# Cards dealt to a seat: 6, plus the Open Table relic's extra cards for the player.
func deal_size(id: String) -> int:
	return DEAL_SIZE + extra_cards(id)


# Only two cards ever go to the crib; cards gained from relics or tokens stay in the player's hand.
func discard_count(id: String) -> int:
	return hands[id].size() - KEEP_SIZE - (extra_cards(id))


# The kept hand never exceeds MAX_HAND_SIZE cards, so extras from relics and pegs are capped.
func extra_cards(id: String) -> int:
	if id != PLAYER_ID:
		return 0
	var extra := retained_extra
	if loadout != null:
		extra += loadout.hook_amount("extra_card")
	return clampi(extra, 0, MAX_HAND_SIZE - KEEP_SIZE)


# Peek-a-boo: shows the opponent's hand before pegging begins. Returns true when it triggered.
func peek_before_pegging() -> bool:
	if loadout == null or not loadout.has_hook("peeping_tom") or phase != Phase.PEGGING:
		return false
	opponent_revealed = true
	return true


# The first two discards form the crib contribution; any further discards are burned and return to the deck after the hand.
func discard(id: String, discards: Array[PlayingCard]) -> bool:
	if phase != Phase.DISCARD or discards.size() != discard_count(id) or discards.size() < DEAL_SIZE - KEEP_SIZE:
		return false
	var hand: CardHand = hands[id]
	for card in discards:
		if not hand.cards.has(card):
			return false
	for card in discards:
		hand.remove_card(card)
	crib.add_discards(discards.slice(0, DEAL_SIZE - KEEP_SIZE))
	if id == PLAYER_ID:
		rule_discards.assign(discards.slice(0, DEAL_SIZE - KEEP_SIZE))
	for card in discards.slice(DEAL_SIZE - KEEP_SIZE):
		burned.append(card)
	return true


# ---- Token support  ----------------------------------------------------------------------------
var temp_cards: Array[PlayingCard] = []
var cut_replaced := false


# Mulligan: swaps the whole player hand for new cards. Old cards return to the deck after the hand.
func mulligan() -> bool:
	var hand: CardHand = hands[PLAYER_ID]
	var count := hand.size()
	if phase != Phase.DISCARD or count == 0 or decks[PLAYER_ID].size() < count:
		return false
	var fresh: Array[PlayingCard] = decks[PLAYER_ID].draw(count)
	burned.append_array(hand.release_all())
	hand.add_cards(fresh)
	manipulated = true
	return true


# Second Chance: replaces one hand card with the next card of the draw pile.
func swap_card(card: PlayingCard) -> PlayingCard:
	var hand: CardHand = hands[PLAYER_ID]
	if phase != Phase.DISCARD or not hand.cards.has(card) or decks[PLAYER_ID].size() == 0:
		return null
	var replacement: PlayingCard = _draw_replacement()
	hand.remove_card(card)
	hand.add_cards([replacement] as Array[PlayingCard])
	burned.append(card)
	manipulated = true
	return replacement


# The next card drawn for the player: a loaded rank (Loaded Draw) when one is still in the pile.
func _draw_replacement() -> PlayingCard:
	var pile: Array[PlayingCard] = decks[PLAYER_ID].cards
	if loaded_rank > 0:
		var wanted := loaded_rank
		loaded_rank = 0
		for index in range(pile.size() - 1, -1, -1):
			if pile[index].rank == wanted:
				return pile.pop_at(index)
	return decks[PLAYER_ID].draw(1)[0]


# ---- Tokens 021..050  ------------------------------------------------------------
var loaded_rank := 0
var token_extra_cards := 0
var opponent_revealed := false
var cut_forecast: PlayingCard = null
var crib_swap_used := false
var pickpocket_used := false


# Hand Spy: the opponent's whole hand is shown from now on.
func reveal_opponent_hand() -> Array[PlayingCard]:
	if phase != Phase.DISCARD and phase != Phase.PEGGING:
		return []
	opponent_revealed = true
	return hands[OPPONENT_ID].cards.duplicate()


# Pegging Preview: the opponent's remaining pegging cards.
func reveal_pegging_cards() -> Array[PlayingCard]:
	if phase != Phase.PEGGING or pegging == null:
		return []
	var cards: Array[PlayingCard] = []
	cards.assign(pegging.hands[OPPONENT_ID])
	return cards


# Crib Forecast: shows the card the cut will turn.
func forecast_cut() -> PlayingCard:
	if phase != Phase.DISCARD or cut_card != null:
		return null
	var pile: Array[PlayingCard] = decks[dealer_id].cards
	if pile.is_empty():
		return null
	cut_forecast = pile.back()
	return cut_forecast


# Steals up to `amount` from the opponent's running total (this encounter) and banks it for the player.
func steal_from_opponent(amount: int) -> int:
	var available := maxi(0, int(carried.get(OPPONENT_ID, 0)) + int(scores[OPPONENT_ID]))
	var taken := mini(amount, available)
	if taken <= 0:
		return 0
	scores[OPPONENT_ID] -= taken
	_bank(PLAYER_ID, taken)
	return taken


func _crib_card(owner_id: String, card: PlayingCard) -> bool:
	return phase == Phase.DISCARD and crib.cards.has(card) and card.owner_id == owner_id


# Crib Picker: one of the opponent's two crib discards goes back to their hand for a random card from it.
func swap_opponent_crib_card(card: PlayingCard, rng: RandomNumberGenerator) -> PlayingCard:
	var hand: CardHand = hands[OPPONENT_ID]
	if not _crib_card(OPPONENT_ID, card) or hand.size() == 0:
		return null
	var picked: PlayingCard = hand.cards[rng.randi_range(0, hand.size() - 1)]
	_exchange(card, picked, hand)
	return picked


# Crib Saboteur: one of the player's crib discards is exchanged with a random card of the draw pile.
func swap_crib_with_pile(card: PlayingCard, rng: RandomNumberGenerator) -> PlayingCard:
	var pile: Array[PlayingCard] = decks[PLAYER_ID].cards
	if not _crib_card(PLAYER_ID, card) or pile.is_empty():
		return null
	var drawn: PlayingCard = pile.pop_at(rng.randi_range(0, pile.size() - 1))
	crib.cards[crib.cards.find(card)] = drawn
	pile.push_front(card)
	crib_manipulated = true
	rule_discards.assign(rule_discards.map(func(c: PlayingCard) -> PlayingCard: return drawn if c == card else c))
	return drawn


# Discard Insurance: a crib discard returns to the hand and a hand card goes to the crib instead.
func swap_crib_with_hand(crib_card: PlayingCard, hand_card: PlayingCard) -> bool:
	var hand: CardHand = hands[PLAYER_ID]
	if not _crib_card(PLAYER_ID, crib_card) or not hand.cards.has(hand_card):
		return false
	_exchange(crib_card, hand_card, hand)
	rule_discards.assign(rule_discards.map(func(c: PlayingCard) -> PlayingCard: return hand_card if c == crib_card else c))
	return true


# Crib Swap: one of the player's crib discards trades places with one of the opponent's.
func swap_crib_cards(own_card: PlayingCard, other_card: PlayingCard) -> bool:
	if not _crib_card(PLAYER_ID, own_card) or not _crib_card(OPPONENT_ID, other_card):
		return false
	var a := crib.cards.find(own_card)
	var b := crib.cards.find(other_card)
	crib.cards[a] = other_card
	crib.cards[b] = own_card
	crib_manipulated = true
	rule_discards.assign(rule_discards.map(func(c: PlayingCard) -> PlayingCard: return other_card if c == own_card else c))
	return true


func _exchange(crib_card: PlayingCard, hand_card: PlayingCard, hand: CardHand) -> void:
	crib.cards[crib.cards.find(crib_card)] = hand_card
	hand.remove_card(hand_card)
	hand.add_cards([crib_card] as Array[PlayingCard])
	if crib_card.owner_id == PLAYER_ID:
		crib_manipulated = true


# Wild Discard: a crib discard counts as any rank, but only for the crib.
func wild_discard(card: PlayingCard, rank: int) -> bool:
	if rank < 1 or rank > 13 or phase != Phase.DISCARD or not crib.cards.has(card) or card.owner_id != PLAYER_ID:
		return false
	card.override_rank(rank)
	if not temp_cards.has(card):
		temp_cards.append(card)
	manipulated = true
	return true


# Pickpocket relic: one of the opponent's crib discards returns to their draw pile for a random card from it.
func pickpocket(card: PlayingCard, rng: RandomNumberGenerator) -> PlayingCard:
	if loadout == null or not loadout.has_hook("pickpocket") or pickpocket_used:
		return null
	var pile: Array[PlayingCard] = decks[OPPONENT_ID].cards
	if not _crib_card(OPPONENT_ID, card) or pile.is_empty():
		return null
	var drawn: PlayingCard = pile.pop_at(rng.randi_range(0, pile.size() - 1))
	crib.cards[crib.cards.find(card)] = drawn
	pile.push_front(card)
	pickpocket_used = true
	crib_manipulated = true
	return drawn


# Score Audit: after scoring, +2 per card of one chosen scoring combination (index into audit_events), max 10.
func audit_events() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for scope in ["hand", "crib"]:
		for event in PegRules.scoring_events(show_events[PLAYER_ID][scope]):
			out.append(event)
	return out


func audit(index: int) -> int:
	var options := audit_events()
	if phase != Phase.DONE or index < 0 or index >= options.size():
		return 0
	var gained := mini(2 * options[index]["cards"].size(), 10)
	_bank(PLAYER_ID, gained)
	return gained


# Panic Button: rescored once with one random card of the hand replaced from the draw pile.
func panic_rescore(rng: RandomNumberGenerator) -> int:
	var hand: CardHand = hands[PLAYER_ID]
	var pile: Array[PlayingCard] = decks[PLAYER_ID].cards
	if hand.size() == 0 or pile.is_empty() or cut_card == null:
		return 0
	var cards: Array = hand.cards.duplicate()
	cards[rng.randi_range(0, cards.size() - 1)] = pile[pile.size() - 1]
	var result := Scoring.score_hand(cards, cut_card)
	return int(result["total"])


# Loaded Deck: replaces a hand card with the next card of `rank` in the draw pile; null when none is left.
func load_rank(card: PlayingCard, rank: int) -> PlayingCard:
	var hand: CardHand = hands[PLAYER_ID]
	if phase != Phase.DISCARD or not hand.cards.has(card):
		return null
	var pile: Array[PlayingCard] = decks[PLAYER_ID].cards
	for index in range(pile.size() - 1, -1, -1):
		if pile[index].rank == rank:
			var replacement: PlayingCard = pile.pop_at(index)
			hand.remove_card(card)
			hand.add_cards([replacement] as Array[PlayingCard])
			burned.append(card)
			manipulated = true
			return replacement
	return null


# The Cut: replaces the starter with the next card of the dealer's deck. Once per hand, before any card is played.
func replace_cut() -> PlayingCard:
	if cut_card == null or cut_replaced or phase != Phase.PEGGING or (pegging != null and not pegging.played_cards.is_empty()):
		return null
	var dealer_deck: CardDeck = decks[dealer_id]
	if dealer_deck.size() == 0:
		return null
	var old := cut_card
	cut_card = dealer_deck.draw(1)[0]
	dealer_deck.cards.push_front(old)
	cut_replaced = true
	manipulated = true
	return cut_card


# Suit Swap / Wild Card: changes a hand card for this hand only.
func temporary_change(card: PlayingCard, rank: int, suit: int) -> bool:
	if not hands[PLAYER_ID].cards.has(card):
		return false
	if rank > 0:
		card.override_rank(rank)
	if suit >= 0:
		card.override_suit(suit as PlayingCard.Suit)
	if not temp_cards.has(card):
		temp_cards.append(card)
	manipulated = true
	return true


# Second Deal relic: once per hand, swap one card of the player's hand for the next card of the draw pile.
func second_deal(card: PlayingCard) -> PlayingCard:
	if phase != Phase.DISCARD or second_deal_used or loadout == null or not loadout.has_hook("second_deal"):
		return null
	var hand: CardHand = hands[PLAYER_ID]
	if not hand.cards.has(card) or decks[PLAYER_ID].size() == 0:
		return null
	var replacement: PlayingCard = _draw_replacement()
	hand.remove_card(card)
	hand.add_cards([replacement] as Array[PlayingCard])
	burned.append(card)
	manipulated = true
	second_deal_used = true
	return replacement


# Marked Deck relic: the next cards of the player's draw pile (first element is drawn next).
func peek_top(count: int = 3) -> Array[PlayingCard]:
	var pile: Array[PlayingCard] = decks[PLAYER_ID].cards
	var top: Array[PlayingCard] = []
	for index in range(mini(count, pile.size())):
		top.append(pile[pile.size() - 1 - index])
	return top


# Reorders the revealed cards; `order` must be a permutation of peek_top().
func reorder_top(order: Array[PlayingCard]) -> bool:
	var current := peek_top(order.size())
	if loadout == null or not loadout.has_hook("peek_top") or current.size() != order.size():
		return false
	for card in order:
		if not current.has(card):
			return false
	var pile: Array[PlayingCard] = decks[PLAYER_ID].cards
	for index in range(order.size()):
		pile[pile.size() - 1 - index] = order[index]
	manipulated = true
	return true


# Lucky Dealer relic: the two candidates for the starter card (top of the dealer's deck).
func lucky_options() -> Array[PlayingCard]:
	var options: Array[PlayingCard] = []
	if loadout == null or not loadout.has_hook("lucky_dealer"):
		return options
	var pile: Array[PlayingCard] = decks[dealer_id].cards
	for index in range(mini(2, pile.size())):
		options.append(pile[pile.size() - 1 - index])
	return options


func ready_to_cut() -> bool:
	return phase == Phase.DISCARD and crib.is_complete()


func cut_options() -> int:
	return decks[dealer_id].size()


# The nondealer cuts, but the cut card comes from the dealer's deck. A cut_index picks a
# specific card from the spread deck; otherwise the top card is used.
func cut(_rng: RandomNumberGenerator = null, cut_index: int = -1) -> PlayingCard:
	if not ready_to_cut():
		return null
	var dealer_deck: CardDeck = decks[dealer_id]
	var lucky := lucky_options()
	if lucky.size() == 2 and cut_index < 0:
		# The unchosen card goes to the bottom of the pile.
		var chosen: PlayingCard = lucky[clampi(lucky_pick, 0, 1)]
		var other: PlayingCard = lucky[1 - clampi(lucky_pick, 0, 1)]
		dealer_deck.cards.erase(chosen)
		dealer_deck.cards.erase(other)
		dealer_deck.cards.push_front(other)
		cut_card = chosen
	else:
		cut_card = dealer_deck.draw_at(cut_index) if cut_index >= 0 else dealer_deck.draw(1)[0]
	if cut_card == null:
		cut_card = dealer_deck.draw(1)[0]
	phase = Phase.PEGGING
	_start_pegging()
	for event in Scoring.his_heels(cut_card):
		_bank(dealer_id, event["points"])
		show_results.append({"label": "His Heels (dealer)", "owner_id": dealer_id, "result": {"total": event["points"], "events": [event]}})
	return cut_card


var _peg_banked: Dictionary = {PLAYER_ID: 0, OPPONENT_ID: 0}
var _peg_log: Array[Dictionary] = []


func _start_pegging() -> void:
	pegging = Pegging.new({PLAYER_ID: hands[PLAYER_ID].cards, OPPONENT_ID: hands[OPPONENT_ID].cards}, nondealer_id())
	pegging.perks = perks
	pegging.loadout = loadout
	pegging.deck_id = deck_id
	_peg_banked = {PLAYER_ID: 0, OPPONENT_ID: 0}
	_peg_log.clear()
	if loadout != null:
		loadout.begin_hand()
	pegging.points_scored.connect(func(id: String, event: Dictionary) -> void:
		event_scope = "pegging"
		events_scored.emit(id, [event])
		var before := int(scores[id])
		var log_size := score_log.size()
		_bank(id, event["points"])
		_peg_banked[id] += int(scores[id]) - before
		if score_log.size() > log_size:
			_peg_log.append(score_log.back())
		event_scope = "")
	if winner_id != "":
		pegging.finished = true


# Time Reversal: restarts pegging from its first card with the same hands and cut, undoing the points it scored.
func time_reverse() -> bool:
	if phase != Phase.PEGGING or pegging == null or winner_id != "":
		return false
	for id in _peg_banked:
		scores[id] -= int(_peg_banked[id])
		if loadout != null and id == loadout.owner_id:
			loadout.encounter_points -= int(_peg_banked[id])
	for entry in _peg_log:
		score_log.erase(entry)
	_start_pegging()
	return true


# The Cheat: swaps one card of the player's hand for a chosen card from the player's deck, before discarding.
func cheat(card: PlayingCard, replacement: PlayingCard) -> bool:
	var hand: CardHand = hands[PLAYER_ID]
	var deck: CardDeck = decks[PLAYER_ID]
	if phase != Phase.DISCARD or not hand.cards.has(card) or not deck.cards.has(replacement):
		return false
	deck.cards.erase(replacement)
	hand.remove_card(card)
	hand.add_cards([replacement] as Array[PlayingCard])
	burned.append(card)
	manipulated = true
	return true


var thats_mine_used := false


# PEG-028 That's Mine!: after pegging, a random opponent card is offered in trade for one of the player's.
func _has_thats_mine() -> bool:
	for peg in loadout.pegs:
		if peg.id == "PEG-028":
			return true
	return false


func thats_mine_offer(rng: RandomNumberGenerator = null) -> PlayingCard:
	if phase != Phase.SHOW or thats_mine_used or winner_id != "" or loadout == null or not _has_thats_mine():
		return null
	var theirs: Array[PlayingCard] = hands[OPPONENT_ID].cards
	if theirs.is_empty():
		return null
	var picker := rng if rng != null else RandomNumberGenerator.new()
	return theirs[picker.randi_range(0, theirs.size() - 1)]


func thats_mine(own_card: PlayingCard, their_card: PlayingCard) -> bool:
	if phase != Phase.SHOW or thats_mine_used or winner_id != "" or loadout == null or not _has_thats_mine():
		return false
	if not hands[PLAYER_ID].cards.has(own_card) or not hands[OPPONENT_ID].cards.has(their_card):
		return false
	hands[PLAYER_ID].remove_card(own_card)
	hands[OPPONENT_ID].remove_card(their_card)
	hands[PLAYER_ID].add_cards([their_card] as Array[PlayingCard])
	hands[OPPONENT_ID].add_cards([own_card] as Array[PlayingCard])
	thats_mine_used = true
	return true


var hands_swapped := false


# Mine Now: the player and opponent trade hands until the hand ends. Only before the show is scored.
func mine_now() -> bool:
	if phase != Phase.SHOW or hands_swapped or winner_id != "":
		return false
	_swap_hands()
	return true


func _swap_hands() -> void:
	var mine: Array[PlayingCard] = hands[PLAYER_ID].release_all()
	var theirs: Array[PlayingCard] = hands[OPPONENT_ID].release_all()
	hands[PLAYER_ID].add_cards(theirs)
	hands[OPPONENT_ID].add_cards(mine)
	hands_swapped = not hands_swapped


# Moves on from pegging (points were already banked live as they were scored). If someone reached
# the target during pegging the hand is over and the show is skipped.
func finish_pegging() -> bool:
	if phase != Phase.PEGGING or pegging == null or not pegging.finished:
		return false
	for id in [nondealer_id(), dealer_id]:
		show_results.append({"label": "Pegging (%s)" % id, "owner_id": id, "result": {"total": pegging.scores[id], "events": pegging.events_for(id)}})
	phase = Phase.DONE if winner_id != "" else Phase.SHOW
	return true


# Scores the nondealer's hand first, then the dealer's hand, then the crib.
func score_show() -> Array[Dictionary]:
	if phase != Phase.SHOW:
		return show_results
	var order: Array[String] = [nondealer_id(), dealer_id]
	for id in order:
		if winner_id != "":
			break
		_add_result("%s hand" % id.capitalize(), id, Scoring.score_hand(hands[id].cards, cut_card), "hand", hands[id].cards + [cut_card])
	if winner_id == "":
		_add_result("Crib (%s)" % dealer_id, dealer_id, Scoring.score_hand(crib.cards, cut_card, true), "crib", crib.cards + [cut_card])
	if winner_id == "":
		_score_end_of_hand()
	phase = Phase.DONE
	return show_results


# Pegs that pay out once the whole hand is finished.
func _score_end_of_hand() -> void:
	if loadout == null:
		return
	var id := loadout.owner_id
	var ran_run := false
	var scored: Array = show_events[id]["hand"] + show_events[id]["crib"] + (pegging.events_for(id) if pegging != null else [])
	for event in scored:
		if int(event.get("points", 0)) > 0 and ScoreTable.family(str(event.get("type", ""))) == "run":
			ran_run = true
	var earned := int(scores[id])
	for event in loadout.end_of_hand_events(earned, ran_run):
		_bank(id, event["points"])
		show_results.append({"label": event["description"], "owner_id": id, "result": {"total": event["points"], "events": [event]}})


# Returns every card to its owner's deck.
func cleanup() -> void:
	if hands_swapped:
		_swap_hands()
	pegging = null
	for card in temp_cards:
		card.restore()
	temp_cards.clear()
	for card in burned:
		decks[card.owner_id].return_cards([card] as Array[PlayingCard])
	burned.clear()
	for id in decks:
		for card in hands[id].release_all():
			decks[card.owner_id].return_cards([card] as Array[PlayingCard])
	for card in crib.release_all():
		decks[card.owner_id].return_cards([card] as Array[PlayingCard])
	if cut_card != null:
		decks[cut_card.owner_id].return_cards([cut_card] as Array[PlayingCard])
		cut_card = null


func _add_result(label: String, id: String, result: Dictionary, scope := "", hand_cards: Array = []) -> void:
	if perks != null and scope != "":
		var context := {"owner_id": id, "scope": scope, "events": result["events"].duplicate()}
		for event in perks.dispatch(PerkData.Trigger.SHOW_SCORED, context):
			result["events"].append(event)
			result["total"] += event["points"]
		var multiplied := perks.multiplier_event(id, result["total"])
		if not multiplied.is_empty():
			result["events"].append(multiplied)
			result["total"] += multiplied["points"]
		perks.grow_multipliers(PerkData.Trigger.SHOW_SCORED, context)
	if loadout != null and id == loadout.owner_id and scope != "":
		show_events[id][scope].append_array(result["events"])
		loadout.hand_cards = hand_cards
		loadout.held_cards = hand_cards.slice(0, maxi(hand_cards.size() - 1, 0))
		loadout.owns_crib = dealer_id == loadout.owner_id
		var bonus := loadout.bonus_event(result["events"], scope)
		if not bonus.is_empty():
			result["events"].append(bonus)
			result["total"] += bonus["points"]
	event_scope = scope
	events_scored.emit(id, result["events"])
	_bank(id, result["total"])
	event_scope = ""
	show_results.append({"label": label, "owner_id": id, "result": result})
	if scope != "" and (loadout == null or id != loadout.owner_id):
		show_events[id][scope].append_array(result["events"])


func _bank(id: String, points: int) -> void:
	if points > 0 and loadout != null and id != loadout.owner_id and loadout.wall_blocks(event_scope):
		return
	scores[id] += points
	if points > 0:
		if loadout != null and id == loadout.owner_id:
			loadout.encounter_points += points
		score_log.append({"id": id, "points": points})
		points_earned.emit(id, points)
		var can_win := loadout == null or id == loadout.owner_id
		if can_win and target > 0 and winner_id == "" and int(carried[id]) + scores[id] >= target:
			winner_id = id
			if pegging != null and phase == Phase.PEGGING:
				pegging.finished = true


# Who reached the target first, scanning this hand's scoring in order. "" if neither did.
func first_to_reach(target: int, carried: Dictionary) -> String:
	var running := carried.duplicate()
	for entry in score_log:
		running[entry["id"]] += entry["points"]
		if running[entry["id"]] >= target:
			return entry["id"]
	return ""
