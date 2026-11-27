extends SceneTree

# Deck roster, deck-then-relic selection, relic locking, Gambler's seeded relic, and save/load of the setup.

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


func _initialize() -> void:
	_check(DeckCatalog.all().size(), 16, "16 decks")
	var career := CareerProgression.new()
	_check(career.is_deck_unlocked("DECK-001"), true, "Standard unlocked by default")
	_check(career.is_deck_unlocked("DECK-010"), false, "Gambler locked at start")
	career.add_points(250000)
	_check(career.is_deck_unlocked("DECK-002"), false, "Career Points never unlock decks")

	# Deck first, then exactly one relic.
	var setup := RunSetup.new(career, 42)
	_check(setup.select_relic("REL-011"), false, "no relic before a deck")
	_check(setup.select_deck("DECK-010"), false, "locked deck refused")
	_check(setup.select_deck("DECK-001"), true, "standard deck")
	_check(setup.select_relic("REL-020"), true, "unlocked relic accepted")
	_check(setup.select_relic("REL-011"), true, "relic can change before the run starts")
	_check(setup.relic_id, "REL-011", "one relic held")
	var fresh := CareerProgression.new()
	var rookie := RunSetup.new(fresh, 1)
	rookie.select_deck("DECK-001")
	_check(rookie.available_relics(), ["REL-011"] as Array[String], "REL-011 is the only relic at 0 points")
	_check(rookie.select_relic("REL-001"), false, "locked relic refused")
	_check(setup.start(), true, "start")
	_check(setup.select_relic("REL-001"), false, "relic locked after start")
	_check(setup.select_deck("DECK-001"), false, "deck locked after start")

	# Gambler's Deck: random relic from the unlocked pool, seeded, no manual pick, $5 less.
	career.unlock_deck("DECK-010")
	var g1 := RunSetup.new(career, 777)
	g1.select_deck("DECK-010")
	_check(career.unlocked_ids("relic").has(g1.relic_id), true, "gambler relic is unlocked")
	_check(g1.select_relic("REL-011"), false, "gambler cannot pick manually")
	var g2 := RunSetup.new(career, 777)
	g2.select_deck("DECK-010")
	_check(g2.relic_id, g1.relic_id, "same seed, same relic")
	var seen := {}
	for s in range(40):
		var g := RunSetup.new(career, s)
		g.select_deck("DECK-010")
		seen[g.relic_id] = true
	_check(seen.size() > 3, true, "different seeds vary the relic")
	var g_rookie := RunSetup.new(fresh, 5)
	fresh.unlock_deck("DECK-010")
	g_rookie.select_deck("DECK-010")
	_check(g_rookie.relic_id, "REL-011", "gambler at 0 points gets REL-011")
	g1.start()
	_check(g1.starting_funds(10), 5, "gambler starts $5 lower")
	_check(setup.starting_funds(10), 10, "standard funds unchanged")

	# Save/load never rerolls.
	var restored := RunSetup.new(career, 0)
	restored.from_dict(JSON.parse_string(JSON.stringify(g1.to_dict())))
	_check(restored.relic_id, g1.relic_id, "relic survives save/load")
	_check([restored.deck_id, restored.run_seed, restored.started], ["DECK-010", 777, true], "setup survives save/load")

	# Chaos unlocks with 8 other decks; unlocks are idempotent.
	var c := CareerProgression.new()
	for id in ["DECK-002", "DECK-003", "DECK-004", "DECK-005", "DECK-006", "DECK-007", "DECK-008"]:
		c.unlock_deck(id)
	_check(c.is_deck_unlocked("DECK-014"), false, "7 others is not enough")
	_check(c.unlock_deck("DECK-009"), true, "8th other deck")
	_check(c.is_deck_unlocked("DECK-014"), true, "Chaos unlocked")
	_check(c.unlock_deck("DECK-009"), false, "no duplicate unlock")
	var c2 := CareerProgression.new()
	c2.from_dict(c.to_dict())
	_check(c2.is_deck_unlocked("DECK-014"), true, "deck unlocks persist")

	# Compositions.
	var rng := RandomNumberGenerator.new()
	rng.seed = 9
	_check(DeckCatalog.build("DECK-001", "player", rng).cards.size(), 52, "standard 52")
	_check(DeckCatalog.build("DECK-003", "player", rng).cards.size(), 36, "Gut Punch 36")
	_check(_count(DeckCatalog.build("DECK-003", "player", rng), [1, 2, 12, 13]), 0, "Gut Punch removes A,2,Q,K")
	_check(DeckCatalog.build("DECK-004", "player", rng).cards.size(), 36, "Short Stack 36")
	_check(_count(DeckCatalog.build("DECK-004", "player", rng), [10, 11, 12, 13]), 0, "Short Stack removes 10-K")
	var blood := DeckCatalog.build("DECK-013", "player", rng)
	_check(blood.cards.size(), 52, "Blood 52")
	_check(_count(blood, range(1, 14), [PlayingCard.Suit.HEARTS]), 26, "26 hearts")
	_check(_count(blood, range(1, 14), [PlayingCard.Suit.DIAMONDS]), 26, "26 diamonds")
	var stripped := DeckCatalog.build("DECK-015", "player", rng)
	_check(stripped.cards.size(), 39, "Stripped 39")
	for rank in range(1, 14):
		_check(_count(stripped, [rank]), 3, "3 of rank %d" % rank)
	var chaos := DeckCatalog.build("DECK-014", "player", rng)
	_check(chaos.cards.size(), 52, "Chaos 52")
	_check(_count(chaos, range(1, 14), [PlayingCard.Suit.CLUBS]), 13, "Chaos 13 per suit")
	var same_a := RunSetup.new(career, 31)
	same_a.select_deck("DECK-001")
	var key_a := ""
	for card in DeckCatalog.build("DECK-014", "p", same_a._rng("deck")).cards:
		key_a += card.rank_label() + card.suit_label()
	var key_b := ""
	for card in DeckCatalog.build("DECK-014", "p", same_a._rng("deck")).cards:
		key_b += card.rank_label() + card.suit_label()
	_check(key_a, key_b, "Chaos composition reproducible from the seed")

	# Applies to the real run config: exactly one relic, Gambler funds.
	var config: RunConfig = RunDefault.duplicate()
	config.starting_currency = 10
	var applied := RunSetup.new(career, 777)
	applied.select_deck("DECK-010")
	applied.start()
	_check(applied.apply_to(config), true, "applied to RunConfig")
	_check(config.starting_relics.size(), 1, "exactly one relic")
	_check(config.starting_relics[0].id, applied.relic_id.to_lower().replace("-", "_"), "the assigned relic")
	_check(config.starting_currency, 5, "funds reduced")

	print("test_run_setup: %s" % ("PASS" if failures == 0 else "FAIL (%d)" % failures))
	quit(1 if failures > 0 else 0)
