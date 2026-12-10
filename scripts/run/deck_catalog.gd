class_name DeckCatalog
extends RefCounted

# The deck roster (resources/progression/decks.json, from docs/Skunked Item Tracker.xlsx) plus the card composition
# of each deck. Decks unlock with Career Points via unlock_timeline.json.

const DECKS_PATH := "res://resources/progression/decks.json"
const STANDARD := "DECK-001"
const JOKER := "DECK-002"
const RED := "DECK-003"
const TRADE_OFF := "DECK-004"
const BEST_OF_LUCK := "DECK-005"

static var _decks: Array = []


static func all() -> Array:
	if _decks.is_empty():
		var text := FileAccess.get_file_as_string(DECKS_PATH)
		var data: Variant = JSON.parse_string(text)
		if data is Dictionary:
			_decks = data["decks"]
	return _decks


static func get_deck(deck_id: String) -> Dictionary:
	for deck in all():
		if deck["id"] == deck_id:
			return deck
	return {}


# Extra standard peg slots a deck grants (Trade Off: +2).
static func peg_slot_bonus(deck_id: String) -> int:
	return 2 if deck_id == TRADE_OFF else 0


# Whether the run may use tokens at all (Trade Off gives them up).
static func tokens_allowed(deck_id: String) -> bool:
	return deck_id != TRADE_OFF


# Builds the player's deck for a run. Random compositions (Best Of Luck) come only from `rng`, so the run seed
# reproduces them exactly.
static func build(deck_id: String, owner_id: String, rng: RandomNumberGenerator) -> CardDeck:
	var deck := CardDeck.new(owner_id)
	var cards: Array[PlayingCard] = []
	match deck_id:
		JOKER:
			cards = _filtered(deck, func(_card: PlayingCard) -> bool: return true)
			for i in 2:
				var joker := PlayingCard.new(1, PlayingCard.Suit.CLUBS, owner_id)
				joker.is_joker = true
				cards.append(joker)
		RED:
			for suit in [PlayingCard.Suit.HEARTS, PlayingCard.Suit.DIAMONDS]:
				for copy in 2:
					for rank in range(1, 14):
						cards.append(PlayingCard.new(rank, suit, owner_id))
		BEST_OF_LUCK:
			for i in 52:
				cards.append(PlayingCard.new(rng.randi_range(1, 13), rng.randi_range(0, 3) as PlayingCard.Suit, owner_id))
		_:
			return deck
	deck.cards = cards
	return deck


static func _filtered(deck: CardDeck, keep: Callable) -> Array[PlayingCard]:
	var out: Array[PlayingCard] = []
	for card in deck.cards:
		if keep.call(card):
			out.append(card)
	return out
