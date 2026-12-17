extends SceneTree

var failures := 0


func _check(actual: Variant, expected: Variant, label: String) -> void:
	if actual != expected:
		failures += 1
		push_error("FAIL %s: expected %s, got %s" % [label, expected, actual])


func _initialize() -> void:
	var card := PlayingCard.new(5, PlayingCard.Suit.HEARTS, "player")
	_check(CardBadges.for_card(card).size(), 0, "plain card has no badges")

	var changes := [0]
	card.modified.connect(func() -> void: changes[0] += 1)
	card.add_enhancement("pocket_change")
	_check(changes[0], 1, "adding an enhancement signals the card view")
	var badges := CardBadges.for_card(card)
	_check(badges[0]["text"], "+3$", "pocket change shows currency")

	card.add_enhancement("reinforcement")
	card.add_enhancement("marked")
	card.add_enhancement("amplifier")
	card.value_bonus = 2
	_check(changes[0], 5, "value bonus changes signal too")
	var texts: Array = []
	for badge in CardBadges.for_card(card):
		texts.append(badge["text"])
	_check(texts, ["+15", "x+1", "+3$", "+2 val"], "multiple modifications are all listed")
	_check(CardBadges.tooltip(CardBadges.for_card(card)).count("\n"), 3, "tooltip has one line per badge")

	if failures > 0:
		push_error("%d card badge test(s) failed" % failures)
	else:
		print("Card badge tests passed (0 failures)")
	quit(1 if failures > 0 else 0)
