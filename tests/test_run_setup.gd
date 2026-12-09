extends SceneTree

# Deck roster, deck-then-relic selection, relic locking, deck unlocks by career points, deck builds and setup save/load.

const RunDefault = preload("res://resources/run/run_default.tres")

var failures := 0


func _check(actual: Variant, expected: Variant, label: String) -> void:
	if actual != expected:
		push_error("FAIL %s: expected %s, got %s" % [label, str(expected), str(actual)])
		failures += 1


func _count(deck: CardDeck, ranks: Array, suits: Array = []) -> int:
	var n := 0
	for card in deck.cards:
		if ranks.has(card.rank) and (suits.is_empty() or suits.has(int(card.suit))):
			n += 1
	return n


func _keys(deck: CardDeck) -> String:
	var key := ""
	for card in deck.cards:
		key += card.rank_label() + card.suit_label()
	return key


func _initialize() -> void:
	_check(DeckCatalog.all().size(), 5, "5 decks")
	var career := CareerProgression.new()
	_check(career.is_deck_unlocked("DECK-001"), true, "Ole' Reliable unlocked by default")
	_check(career.is_deck_unlocked("DECK-002"), false, "Joker locked at start")
	career.add_points(250000)
	for id in ["DECK-001", "DECK-002", "DECK-003", "DECK-004", "DECK-005"]:
		_check(career.is_deck_unlocked(id), true, "%s unlocked by the timeline" % id)

	var setup := RunSetup.new(career, 42)
	_check(setup.select_relic("REL-001"), false, "no relic before a deck")
	_check(setup.select_deck("DECK-999"), false, "unknown deck refused")
	_check(setup.select_deck("DECK-001"), true, "standard deck")
	_check(setup.select_relic("REL-006"), true, "unlocked relic accepted")
	_check(setup.select_relic("REL-001"), true, "relic can change before the run starts")
	_check(setup.relic_id, "REL-001", "one relic held")
	var rookie := RunSetup.new(CareerProgression.new(), 1)
	_check(rookie.select_deck("DECK-002"), false, "locked deck refused")
	rookie.select_deck("DECK-001")
	_check(rookie.available_relics(), ["REL-001"] as Array[String], "REL-001 is the only relic at 0 points")
	_check(rookie.select_relic("REL-002"), false, "locked relic refused")
	_check(setup.start(), true, "start")
	_check(setup.select_relic("REL-002"), false, "relic locked after start")
	_check(setup.select_deck("DECK-001"), false, "deck locked after start")

	var restored := RunSetup.new(career, 0)
	restored.from_dict(JSON.parse_string(JSON.stringify(setup.to_dict())))
	_check([restored.deck_id, restored.relic_id, restored.run_seed, restored.started], ["DECK-001", "REL-001", 42, true], "setup survives save/load")

	var rng := RandomNumberGenerator.new()
	rng.seed = 9
	_check(DeckCatalog.build("DECK-001", "player", rng).cards.size(), 52, "standard 52")
	_check(DeckCatalog.build("DECK-002", "player", rng).cards.size(), 54, "Joker deck has 2 jokers")
	var red := DeckCatalog.build("DECK-003", "player", rng)
	_check(red.cards.size(), 52, "Red deck 52")
	_check(_count(red, range(1, 14), [PlayingCard.Suit.HEARTS]), 26, "Red 26 hearts")
	_check(_count(red, range(1, 14), [PlayingCard.Suit.DIAMONDS]), 26, "Red 26 diamonds")
	_check(DeckCatalog.build("DECK-005", "player", rng).cards.size(), 52, "Best Of Luck 52")
	var luck := RunSetup.new(career, 31)
	luck.select_deck("DECK-005")
	_check(_keys(luck.build_player_deck("p")), _keys(luck.build_player_deck("p")), "Best Of Luck reproducible from the seed")

	var config: RunConfig = RunDefault.duplicate()
	var applied := RunSetup.new(career, 777)
	applied.select_deck("DECK-001")
	applied.select_relic("REL-003")
	applied.start()
	_check(applied.apply_to(config), true, "applied to RunConfig")
	_check(config.starting_relics.size(), 1, "exactly one relic")
	_check(config.starting_relics[0].id, "REL-003", "the chosen relic")

	print("test_run_setup: %s" % ("PASS" if failures == 0 else "FAIL (%d)" % failures))
	quit(1 if failures > 0 else 0)
