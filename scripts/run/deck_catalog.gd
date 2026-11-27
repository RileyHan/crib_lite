class_name DeckCatalog
extends RefCounted

# The 16-deck roster (resources/progression/decks.json, exported from the Item Design Tracker) plus the card
# composition of each deck. Deck unlocks are challenge based (tracked on CareerProgression), never Career Points.

const DECKS_PATH := "res://resources/progression/decks.json"
const STANDARD := "DECK-001"
const GAMBLER := "DECK-010"
const CHAOS := "DECK-014"
const STRIPPED := "DECK-015"
const DEALERS_FAVOR := "DECK-016"

# Decks whose effect is not implemented yet (only composition and starting funds are).
const PENDING_EFFECTS: Array[String] = []
# Starting funds relative to the Standard Deck.
const STARTING_FUNDS_DELTA := {"DECK-009": 20, "DECK-010": -5, "DECK-011": 30}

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


static func starting_funds_delta(deck_id: String) -> int:
	return int(STARTING_FUNDS_DELTA.get(deck_id, 0))


# Builds the player's deck for a run. Random compositions (Chaos, Stripped) come only from `rng`, so the run seed
# reproduces them exactly.
static func build(deck_id: String, owner_id: String, rng: RandomNumberGenerator) -> CardDeck:
	var deck := CardDeck.new(owner_id)
	var cards: Array[PlayingCard] = []
	match deck_id:
		"DECK-002":
			cards = _filtered(deck, func(_card: PlayingCard) -> bool: return true)
			for i in 2:
				var joker := PlayingCard.new(1, PlayingCard.Suit.CLUBS, owner_id)
				joker.is_joker = true
				cards.append(joker)
		"DECK-003":
			cards = _filtered(deck, func(card: PlayingCard) -> bool: return not [1, 2, 12, 13].has(card.rank))
		"DECK-004":
			cards = _filtered(deck, func(card: PlayingCard) -> bool: return card.rank < 10)
		"DECK-013":
			for suit in [PlayingCard.Suit.HEARTS, PlayingCard.Suit.DIAMONDS]:
				for copy in 2:
					for rank in range(1, 14):
						cards.append(PlayingCard.new(rank, suit, owner_id))
		CHAOS:
			for suit in [PlayingCard.Suit.CLUBS, PlayingCard.Suit.DIAMONDS, PlayingCard.Suit.HEARTS, PlayingCard.Suit.SPADES]:
				for i in 13:
					cards.append(PlayingCard.new(rng.randi_range(1, 13), suit, owner_id))
		STRIPPED:
			var removed := {}
			for rank in range(1, 14):
				removed[rank] = rng.randi_range(0, 3)
			cards = _filtered(deck, func(card: PlayingCard) -> bool: return int(card.suit) != int(removed[card.rank]))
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
