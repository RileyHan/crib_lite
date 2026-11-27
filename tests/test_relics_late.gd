extends SceneTree

# REL-016..020 and the Capacity Track trigger wiring.

var failures := 0


func _check(actual: Variant, expected: Variant, label: String) -> void:
	if actual != expected:
		push_error("FAIL %s: expected %s, got %s" % [label, str(expected), str(actual)])
		failures += 1


func _loadout(rel: String) -> ScoreLoadout:
	var rng := RandomNumberGenerator.new()
	rng.seed = 2
	var loadout := ScoreLoadout.new("player", rng)
	for relic in RelicCatalog.all():
		if relic.id == rel:
			loadout.add_relic(relic)
	return loadout


func _round(loadout: ScoreLoadout) -> CribbageRound:
	var rng := RandomNumberGenerator.new()
	rng.seed = 4
	var r := CribbageRound.new(CardDeck.new("player"), CardDeck.new("opponent"), "opponent")
	r.loadout = loadout
	r.deal(rng)
	return r


func _initialize() -> void:
	_check(RelicCatalog.all().size(), 20, "twenty relics")

	var tom := _round(_loadout("REL-016"))
	_check(tom.opponent_revealed, true, "Peeping Tom reveals at deal")
	_check(_round(_loadout("REL-011")).opponent_revealed, false, "no reveal without the relic")

	var pick := _loadout("REL-017")
	var r := _round(pick)
	var rng := RandomNumberGenerator.new()
	r.discard("player", r.hands["player"].cards.slice(0, 2) as Array[PlayingCard])
	r.discard("opponent", r.hands["opponent"].cards.slice(0, 2) as Array[PlayingCard])
	var theirs: PlayingCard = r.crib.cards.filter(func(c: PlayingCard) -> bool: return c.owner_id == "opponent")[0]
	var drawn := r.pickpocket(theirs, rng)
	_check(drawn != null and r.crib.cards.has(drawn) and not r.crib.cards.has(theirs), true, "Pickpocket swaps the card")
	_check(r.pickpocket(drawn, rng), null, "Pickpocket once per hand")

	var compound := _loadout("REL-018")
	compound.encounter_points = 130
	_check(compound.encounter_payout(), 5, "Compound Interest caps at 5")
	compound.encounter_points = 60
	_check(compound.encounter_payout(), 2, "Compound Interest 1 per 25")

	var spot := _loadout("REL-019")
	var r2 := _round(spot)
	r2.scores["opponent"] = 6
	r2.scores["player"] = 4
	r2._apply_peg_rules()
	_check(r2.scores["player"], 2, "Stolen Spotlight -2 with no run")

	var club := _loadout("REL-020")
	_check(club.hook_amount("thirty_one_club"), 4, "Thirty-One Club +4")

	var career := CareerProgression.new()
	var track := CapacityTrack.new(career)
	track.equipped["CAP-06"] = "PEG-081"
	for index in 25:
		track.record_trigger("PEG-081")
	_check(track.is_active("CAP-06"), true, "Open Slot active after 25 triggers")
	_check(track.is_active("CAP-07"), false, "Catalyst not equipped")

	if failures == 0:
		print("test_relics_late: passed (0 failures)")
	quit(failures)
