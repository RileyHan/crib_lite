class_name ScoreLoadout
extends RefCounted

# The scoring upgrades one seat owns (pegs and relics) plus the context the engine needs.
# Rounds and pegging call bonus_event() with the scoring events of one scoring moment and bank the
# returned "chips_mult" event, whose points are the extra score on top of the plain cribbage points.

signal scored(result: Dictionary, scope: String)
signal changed
# A peg, relic or token (by id) just applied an effect; the UI flashes its marker.
signal item_triggered(item_id: String)

var owner_id := "player"
var pegs: Array[PegData] = []
# Owned pegs that are not equipped; only equipped pegs apply their effects.
var stash: Array[PegData] = []
# Returns the current number of standard peg slots; leave invalid for no cap.
var slot_limit: Callable
var relics: Array[RelicData] = []
# Returns the owner's current coins; used by coin-scaling effects.
var coins_provider: Callable
var rng: RandomNumberGenerator
# Cards of the hand being counted (including the starter); set by the round before counting so suit and "every card" conditions work.
var hand_cards: Array = []
# The same cards without the starter, and whether the owner holds the crib; set with hand_cards.
var held_cards: Array = []
var owns_crib := false
# Persistent scoring state: active Points / Mult modifiers, lifecycle, and the scoring event log.
# Multi carries through the current hand (pegging, the hand, then the crib) while it is hand-scoped.
var state := ScoreState.new()
var hand_banked := 0
# Memory for pegs that look back: the previous hand's result ({lost, base, kinds, dealer}) and cards removed
# from the deck for good this run.
var last_hand: Dictionary = {}
var cards_removed := 0
# PEG-131's reserve, paid out when the encounter is won.
var reserve_bank := 0
# Positive points the owner scored this encounter (Compound Interest).
var encounter_points := 0
# Tokens armed for the current hand (kind -> payload); cleared when the hand ends.
var armed: Dictionary = {}
# Extra cards (Extra Pocket / Deep Pocket) and the dealer (Dealer's Choice) queued for the next hand.
var next_extra := 0
var next_dealer := ""
# Point Bank: points set aside, returned after the following hand.
var bank_amount := 0
var bank_age := 0

func _init(id: String = "player", random: RandomNumberGenerator = null) -> void:
	owner_id = id
	rng = random
	if rng == null:
		rng = RandomNumberGenerator.new()
		rng.randomize()


# Starts a fresh pool; called when the cut is made.
func begin_hand() -> void:
	_triggered.clear()
	state.begin_hand()
	hand_banked = 0


func end_hand() -> void:
	armed.clear()
	if bank_amount > 0:
		bank_age += 1
	state.end_hand()


func end_round() -> void:
	state.end_round()


func begin_encounter() -> void:
	last_hand = {}
	reserve_bank = 0
	encounter_points = 0
	armed.clear()
	bank_amount = 0
	bank_age = 0
	bonus_hands = 0
	pocket_coins = 0
	next_extra = 0
	next_dealer = ""
	state.begin_encounter()


func end_encounter() -> void:
	for peg in owned_pegs():
		state.peg_matches[peg.id] = int(state.peg_matches.get(peg.id, 0)) + 1
	state.end_encounter()


func end_run() -> void:
	state.end_run()


# The Multi currently in force.
func hand_mult() -> float:
	return state.ledger_mult()


func hand_total() -> int:
	return hand_banked


func add_peg(peg: PegData) -> void:
	# New pegs equip while a standard slot is free; capacity pegs wait for the Capacity Track.
	if is_capacity_peg(peg.id) or free_slots() == 0:
		stash.append(peg)
	else:
		pegs.append(peg)
	changed.emit()


static func is_capacity_peg(id: String) -> bool:
	for slot in CapacityTrack.SLOTS.values():
		if slot["peg"] == id:
			return true
	return false


# Returns the standard slot count; an invalid callable means no cap (legacy runs and tests).
func slot_capacity() -> int:
	return int(slot_limit.call()) if slot_limit.is_valid() else 1 << 30


func free_slots() -> int:
	return maxi(slot_capacity() - pegs.size(), 0)


func excess_pegs() -> int:
	return maxi(pegs.size() - slot_capacity(), 0)


func owned_pegs() -> Array[PegData]:
	var all: Array[PegData] = pegs.duplicate()
	all.append_array(stash)
	return all


func owns_peg(id: String) -> bool:
	for peg in owned_pegs():
		if peg.id == id:
			return true
	return false


func equip_peg(id: String) -> bool:
	if free_slots() == 0 or is_capacity_peg(id):
		return false
	for i in range(stash.size()):
		if stash[i].id == id:
			pegs.append(stash[i])
			stash.remove_at(i)
			changed.emit()
			return true
	return false


# Moves an equipped peg back to inventory; it is never deleted.
func unequip_peg(id: String) -> bool:
	for i in range(pegs.size()):
		if pegs[i].id == id:
			stash.append(pegs[i])
			pegs.remove_at(i)
			changed.emit()
			return true
	return false


func add_relic(relic: RelicData) -> void:
	relics.append(relic)
	if relic.hook == "deck_card" and deck_card_provider.is_valid():
		for _i in range(relic.amount):
			deck_card_provider.call()
	changed.emit()


func has_peg(id: String) -> bool:
	for peg in pegs:
		if peg.id == id:
			return true
	return false


func has_relic(id: String) -> bool:
	for relic in relics:
		if relic.id == id:
			return true
	return false


func remove_peg(id: String) -> void:
	for i in range(stash.size()):
		if stash[i].id == id:
			stash.remove_at(i)
			changed.emit()
			return
	for i in range(pegs.size()):
		if pegs[i].id == id:
			pegs.remove_at(i)
			changed.emit()
			return


func remove_relic(id: String) -> void:
	for i in range(relics.size()):
		if relics[i].id == id:
			relics.remove_at(i)
			changed.emit()
			return


func has_modifiers() -> bool:
	return not pegs.is_empty() or not relics.is_empty() or enhanced or not powered.is_empty()

# ---- Tokens and card enhancements ------------------------------------------------------------------------------
const ENHANCE_POINTS := {"reinforcement": 5, "golden_edge": 5, "marked": 10}
const LUCKY_CHANCE := 0.2
const LUCKY_POINTS := 10
const VOUCHER_PERCENT := 25

var tokens: Array[TokenData] = []
# True once any card carries a scoring enhancement.
var enhanced := false
var insurance_active := false
var voucher_active := false
var scavenger_active := false
# Cards whose enhancements already paid out this hand (once per physical card per hand).
var _triggered: Dictionary = {}
# Last enhancement outcomes, for the log: [{card, text, points}].
var enhancement_log: Array[Dictionary] = []


const TOKEN_CAPACITY := 2
# Extra hands granted to the current match (Ace Up The Sleeve) and Pocket Change coins earned this match.
var bonus_hands := 0
var pocket_coins := 0
const POCKET_CHANGE_COINS := 3
# Powered Up: scoring table key -> permanent +Mult for that combination this run.
var powered: Dictionary = {}


func token_slots_free() -> int:
	return maxi(0, TOKEN_CAPACITY - tokens.size())


# Returns false (and keeps nothing) when the token slots are full.
func add_token(token: TokenData) -> bool:
	if tokens.size() >= TOKEN_CAPACITY:
		return false
	tokens.append(token)
	changed.emit()
	return true


# Mult for one combination: the base plus Powered Up upgrades.
func combination_mult(key: String) -> int:
	return ScoreTable.mult(key) + int(powered.get(key, 0))


# Powered Up: +1 Mult for one combination, for the rest of the run.
func power_up(key: String) -> void:
	powered[key] = int(powered.get(key, 0)) + 1
	changed.emit()


func _powered_pegs() -> Array[PegData]:
	var list: Array[PegData] = []
	for key in powered:
		var peg := PegData.new()
		peg.id = "TOK-006:%s" % key
		peg.display_name = "Powered Up"
		var effect := ScoreEffectData.new()
		effect.kind = ScoreEffectData.Kind.ADD_MULT
		effect.value = float(powered[key])
		effect.duration = ScoreEffectData.Duration.TRIGGER
		effect.event_keys = PackedStringArray([key])
		effect.label = "Powered Up"
		peg.effects.append(effect)
		list.append(peg)
	return list


# Tokens that act on the next scoring phase. The phase doubler rolls once, on the first event of the phase, and
# lasts until a different phase starts. Returns true when the current event's score should be doubled.
func _phase_double(scope: String) -> bool:
	for kind in ["double_points", "double_mult"]:
		if not armed.has(kind):
			continue
		var entry: Dictionary = armed[kind]
		if entry["scope"] == "":
			entry["scope"] = scope
			entry["won"] = rng.randf() < 0.5
		if entry["scope"] != scope:
			armed.erase(kind)
			continue
		if entry["won"]:
			return true
	return false


# The Wall: true when the opponent's points in this phase are blocked. Lasts for exactly one phase.
func wall_blocks(scope: String) -> bool:
	if not armed.has("wall") or scope == "":
		return false
	var entry: Dictionary = armed["wall"]
	if entry["scope"] == "":
		entry["scope"] = scope
	if entry["scope"] != scope:
		armed.erase("wall")
		return false
	return true


func has_token(id: String) -> bool:
	for token in tokens:
		if token.id == id:
			return true
	return false


func remove_token(token: TokenData) -> void:
	var index := tokens.find(token)
	if index >= 0:
		tokens.remove_at(index)
		changed.emit()


# Applies one-per-hand card enhancements to a copy of the events. Returns {events, bonus}; bonus is the extra Points
# added on top of the table points. Enhancement Mult is temporary: it is added to this hand's ledger only.
func _apply_enhancements(events: Array) -> Dictionary:
	var out: Array = []
	var bonus := 0
	for event in events:
		var copy: Dictionary = event.duplicate()
		for card in event.get("cards", []):
			var id: int = card.get_instance_id()
			if card.enhancements.is_empty() or _triggered.has(id):
				continue
			_triggered[id] = true
			var points := 0
			for kind in ENHANCE_POINTS:
				if card.enhancements.has(kind):
					points += int(ENHANCE_POINTS[kind])
			if card.enhancements.has("lucky_charm"):
				var hit := rng.randf() < LUCKY_CHANCE
				enhancement_log.append({"card": card, "text": "Lucky Charm %s" % ("hit +%d" % LUCKY_POINTS if hit else "missed (20%)"), "points": LUCKY_POINTS if hit else 0})
				if hit:
					points += LUCKY_POINTS
			if card.enhancements.has("amplifier"):
				state.add_entry({"key": "amplifier_%d" % id, "source_id": "TOK-002", "kind": ScoreEffectData.Kind.ADD_MULT, "value": 1.0, "duration": ScoreState.HAND, "left": 0})
				enhancement_log.append({"card": card, "text": "Amplifier +1 Mult this hand", "points": 0})
			if points > 0:
				copy["points"] = int(copy["points"]) + points
				bonus += points
				enhancement_log.append({"card": card, "text": "Card enhancements +%d" % points, "points": points})
		out.append(copy)
	return {"events": out, "bonus": bonus}


# ---- Relic hooks -----------------------------------------------------------------------------------------------
var protection_used := false
# Please Play Again: the first lost match of the run is replayed.
var replay_used := false
# Full House relic: asks the run to add a card to the player deck.
var deck_card_provider: Callable
var _discount_used := false


# Sum of the amounts of every equipped relic with this hook.
func hook_amount(hook: String) -> int:
	var total := 0
	for relic in relics:
		if relic.hook == hook:
			total += relic.amount
	return total


func has_hook(hook: String) -> bool:
	for relic in relics:
		if relic.hook == hook:
			return true
	return false


# Marks the owner's first played card of the hand (Dealer Relic).
func note_play(card: PlayingCard) -> void:
	if card.enhancements.has("pocket_change"):
		pocket_coins += POCKET_CHANGE_COINS
	for relic in relics:
		for effect in relic.effects:
			if effect.require_mark != "" and not state.marks.has(effect.require_mark):
				state.marks[effect.require_mark] = card


func set_choice(item_id: String, category: String) -> void:
	state.choices[item_id] = category


func choice_for(item_id: String) -> String:
	return state.choices.get(item_id, "fifteen")


# Currency earned for winning the encounter that just ended: House Account plus the Accountant's variety bonus.
func encounter_payout() -> int:
	var total := hook_amount("win_bonus") + reserve_bank + pocket_coins
	if has_hook("compound_interest"):
		total += mini(encounter_points / 25, hook_amount("compound_interest"))
	if has_hook("accountant"):
		total += mini(state.types_seen.size(), hook_amount("accountant"))
	return total


func start_currency_bonus() -> int:
	return hook_amount("start_currency")


func begin_shop() -> void:
	_discount_used = false


# Applies First-Class Ticket to a price when it has not been used in this shop yet.
func discounted_price(price: int) -> int:
	var percent := 0 if _discount_used else hook_amount("first_discount")
	if voucher_active:
		percent = maxi(percent, VOUCHER_PERCENT)
	if percent <= 0:
		return price
	return maxi(floori(float(price) * (100 - percent) / 100.0), 1)


func discount_available() -> bool:
	return voucher_active or (hook_amount("first_discount") > 0 and not _discount_used)


# Called after a discounted purchase: the voucher is spent first, otherwise the First-Class Ticket.
func use_discount() -> void:
	if voucher_active:
		voucher_active = false
	elif hook_amount("first_discount") > 0:
		_discount_used = true


func protection_available(is_boss: bool = true) -> bool:
	if insurance_active or (not replay_used and has_hook("replay")):
		return true
	return is_boss and not protection_used and has_hook("protection")


# Insurance saves any lost encounter once; Safety Net only saves a lost boss, once per run.
func consume_protection(is_boss: bool = true) -> bool:
	if not protection_available(is_boss):
		return false
	if insurance_active:
		insurance_active = false
	elif not replay_used and has_hook("replay"):
		replay_used = true
	else:
		protection_used = true
	return true


# Insurance and Scavenger last until the encounter they were activated for resolves.
func resolve_encounter_tokens() -> void:
	insurance_active = false


func evaluate(events: Array, scope: String) -> Dictionary:
	var coins := 0
	if coins_provider.is_valid():
		coins = int(coins_provider.call())
	var enhanced_events := _apply_enhancements(events) if enhanced else {"events": events, "bonus": 0}
	var result := ScoringEngine.score(enhanced_events["events"], pegs + _powered_pegs(), relics, {"scope": scope, "coins": coins, "rng": rng, "state": state, "hand_cards": [] if scope == "pegging" else hand_cards, "held_cards": [] if scope == "pegging" else held_cards, "owns_crib": owns_crib})
	_announce_triggers(result)
	next_extra += int(result["next_hand_cards"])
	result["enhance_bonus"] = enhanced_events["bonus"]
	return result


const ZERO_TO_HUNDRED_BONUS := 100
const RUNAWAY_BONUS := 100
const RUNAWAY_PENALTY := -10


# Scoring events paid once the whole hand is finished (0-100 and Runaway). `earned` is everything the owner scored this hand.
func end_of_hand_events(earned: int, ran_run: bool) -> Array[Dictionary]:
	var events: Array[Dictionary] = []
	if owns_peg("PEG-001") and earned <= 0:
		events.append(_hand_event("0-100", ZERO_TO_HUNDRED_BONUS, "0-100: no points this hand"))
		item_triggered.emit("PEG-001")
	if owns_peg("PEG-025"):
		events.append(_hand_event("Runaway", RUNAWAY_BONUS if ran_run else RUNAWAY_PENALTY, "Runaway: a run scored" if ran_run else "Runaway: no run scored"))
		item_triggered.emit("PEG-025")
	return events


func _hand_event(source: String, points: int, description: String) -> Dictionary:
	return {"type": "peg_bonus", "points": points, "cards": [] as Array[PlayingCard], "description": description, "source": source}


# Tells listeners (the item bar) which pegs and relics applied an effect in this scoring pass.
func _announce_triggers(result: Dictionary) -> void:
	var seen := {}
	for event_result in result["events"]:
		for effect in event_result.get("effects", []):
			var id := String(effect.get("source_id", ""))
			if id != "" and not seen.has(id):
				seen[id] = true
				item_triggered.emit(id)


# Extra scoring event for the given events, or {} when the upgrades add nothing.
func bonus_event(events: Array, scope: String) -> Dictionary:
	state.enter_phase(scope)
	var scoring: Array[Dictionary] = []
	for event in events:
		if event["points"] > 0 and event["type"] != "chips_mult":
			scoring.append(event)
	if scoring.is_empty():
		return {}
	var doubled := _phase_double(scope)
	var result := evaluate(scoring, scope)
	if not has_modifiers() and not doubled:
		return {}
	if has_modifiers():
		scored.emit(result, scope)
	var table_points: int = result["base_points"] - int(result["enhance_bonus"])
	var extra: int = result["final_score"] - table_points
	var earned: int = table_points + maxi(extra, 0)
	hand_banked += earned
	if doubled:
		extra = maxi(extra, 0) + earned
		hand_banked += earned
	if extra <= 0:
		return {}
	var description := "Scoring bonus: %d points over %d events (Multi now %s)" % [extra, result["events"].size(), _format(result["mult"])]
	if doubled:
		description += " - 50/50 doubled"
	return {"type": "chips_mult", "points": extra, "cards": [] as Array[PlayingCard], "description": description, "breakdown": result}


static func _format(value: float) -> String:
	return str(int(value)) if is_equal_approx(value, roundf(value)) else "%.1f" % value
