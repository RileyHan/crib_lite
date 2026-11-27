extends SceneTree

# Capacity Track, lifetime counters, peg/token shop eligibility and the Stage 1 boss gate.

const DeckScript = preload("res://scripts/gameplay/deck.gd")

var failures := 0
var config: RunConfig = load("res://resources/run/run_default.tres")


func _check(actual: Variant, expected: Variant, label: String) -> void:
	if actual != expected:
		push_error("FAIL %s: expected %s, got %s" % [label, str(expected), str(actual)])
		failures += 1


func _ev(type: String, points := 2) -> Dictionary:
	return {"type": type, "points": points}


func _initialize() -> void:
	_test_track()
	_test_counters()
	_test_shop()
	_test_slots()
	_test_protection()
	print("test_capacity: %s" % ("PASS" if failures == 0 else "FAIL (%d)" % failures))
	quit(1 if failures > 0 else 0)


func _test_track() -> void:
	var career := CareerProgression.new()
	var standard := [3]
	var track := CapacityTrack.new(career, func() -> int: return standard[0])
	_check(track.slot_ids().size(), 7, "seven spaces")
	_check(track.standard_capacity(), 5, "five base slots")
	_check(track.max_possible_capacity(), 12, "max 12")
	_check(track.equip("CAP-01", "PEG-076"), false, "locked capacity peg cannot be equipped")
	career.add_points(50000)
	_check(track.equip("CAP-02", "PEG-076"), false, "peg must match its own space")
	_check(track.equip("CAP-01", "PEG-076"), true, "PEG-076 equips")
	_check(track.standard_capacity(), 6, "PEG-076 is immediate")
	track.equip("CAP-02", "PEG-077")
	_check(track.is_active("CAP-02"), false, "PEG-077 not active before 100 combinations")
	_check(track.standard_capacity(), 6, "inactive condition adds nothing")
	career.lifetime["combinations"] = 100
	_check(track.is_active("CAP-02"), true, "PEG-077 active at 100")
	career.lifetime["run_wins"] = 10
	career.lifetime["fifteens"] = 500
	career.lifetime["scoring_events"] = 250
	track.equip("CAP-03", "PEG-078")
	track.equip("CAP-04", "PEG-079")
	track.equip("CAP-05", "PEG-080")
	_check(track.standard_capacity(), 10, "five active bonuses stack")
	career.add_points(10000)
	track.equip("CAP-06", "PEG-081")
	career.add_points(190000)
	track.equip("CAP-07", "PEG-150")
	_check(track.standard_capacity(), 10, "81 and 150 inactive until triggered")
	for i in range(25):
		track.record_trigger("PEG-081")
	for i in range(50):
		track.record_trigger("PEG-150")
	_check(track.standard_capacity(), 12, "all seven stack to 12")
	# Unequipping removes the bonus, keeps progress and prompts when standard pegs no longer fit.
	standard[0] = 12
	var prompted := []
	track.over_capacity.connect(func(excess: int) -> void: prompted.append(excess))
	track.unequip("CAP-07")
	_check(track.standard_capacity(), 11, "unequip removes the bonus")
	_check(prompted, [1], "over-capacity prompt with the excess")
	_check(career.lifetime_count("triggers_PEG-150"), 50, "progress survives unequip")
	track.record_trigger("PEG-150")
	_check(career.lifetime_count("triggers_PEG-150"), 50, "unequipped peg stops counting its triggers")
	track.equip("CAP-07", "PEG-150")
	_check(track.standard_capacity(), 12, "re-equip restores the bonus without reset")
	var restored := CapacityTrack.new(career)
	restored.from_dict(track.to_dict())
	_check(restored.equipped.size(), 7, "equipped state round-trips")


func _test_counters() -> void:
	var career := CareerProgression.new()
	career.record_events([_ev("fifteen"), _ev("pair"), _ev("chips_mult", 5), _ev("run", 0)])
	_check(career.lifetime_count("combinations"), 2, "bonus and zero-point events are not combinations")
	_check(career.lifetime_count("fifteens"), 1, "fifteen counted")
	_check(career.lifetime_count("scoring_events"), 1, "one scoring event")
	career.record_run_win()
	var path := "user://test_capacity_profile.json"
	career.save(path)
	var loaded := CareerProgression.new()
	loaded.load_from(path)
	_check(loaded.lifetime_count("run_wins"), 1, "lifetime counters persist")
	_check(loaded.lifetime_count("fifteens"), 1, "fifteens persist")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))


func _test_shop() -> void:
	var career := CareerProgression.new()
	var run := RunState.new(config, DeckScript.new("player"), DeckScript.new("opponent"))
	run.career = career
	_check(career.unlocked_ids("peg").size(), 10, "ten pegs unlocked at 0 points")
	_check(career.unlocked_ids("token").size(), 0, "no tokens unlocked at 0 points")
	_check(run.shop_pegs().size(), 0, "no pegs before the Stage 1 boss")
	run.boss_defeated = true
	var unlocked := career.unlocked_ids("peg")
	for peg in run.shop_pegs():
		_check(unlocked.has(peg.id), true, "%s is unlocked" % peg.id)
	_check(run.shop_pegs().size() > 0, true, "pegs available after the boss")
	_check(run.shop_tokens().size(), 0, "locked tokens never stocked")
	career.add_points(1000)
	_check(run.shop_tokens().size(), 3, "milestone tokens join the pool")
	_check(run.loadout.pegs.size(), 0, "unlocking grants no pegs")

	var gated := RunState.new(config, DeckScript.new("player"), DeckScript.new("opponent"))
	gated.career = CareerProgression.new()
	_check(gated.boss_defeated, false, "gate is closed in a new run")
	for i in range(2):
		gated.select_encounter(gated.available_encounters()[0] if i == 0 else gated.boss_encounter)
		var encounter := gated.current_encounter
		while not encounter.is_finished():
			var round_state := encounter.start_hand()
			round_state.scores = {"player": 2000, "opponent": 1}
			round_state.phase = CribbageRound.Phase.DONE
			encounter.finish_hand()
		gated.finish_encounter()
	_check(gated.boss_defeated, true, "boss defeat opens the gate")
	_check(gated.phase, RunState.Phase.SHOP, "shop opens after the boss")
	for offer in gated.upgrade_shop.offers:
		_check(offer is RelicData, false, "relics never for sale")
		if offer is PegData:
			_check(gated.career.is_unlocked(offer.id), true, "offered peg is unlocked")
		if offer is TokenData:
			_check(gated.career.is_unlocked(offer.id), true, "offered token is unlocked")


func _peg(id: String) -> PegData:
	for peg in PegCatalog.all():
		if peg.id == id:
			return peg
	var made := PegData.new()
	made.id = id
	return made


func _test_slots() -> void:
	var career := CareerProgression.new()
	var run := RunState.new(config, DeckScript.new("player"), DeckScript.new("opponent"))
	run.career = career
	var loadout := run.loadout
	_check(loadout.slot_capacity(), 5, "five base slots")
	for i in range(1, 8):
		loadout.add_peg(_peg("PEG-%03d" % i))
	_check(loadout.pegs.size(), 5, "only five pegs equip")
	_check(loadout.stash.size(), 2, "extra pegs are owned, not equipped")
	_check(loadout.owned_pegs().size(), 7, "all seven owned")
	_check(loadout.equip_peg("PEG-006"), false, "cannot equip beyond capacity")

	# Capacity pegs are owned in the stash and equip in the track, not in standard slots.
	career.add_points(50000)
	loadout.add_peg(_peg("PEG-076"))
	_check(loadout.pegs.size(), 5, "capacity peg does not use a standard slot")
	_check(loadout.equip_peg("PEG-076"), false, "capacity peg cannot take a standard slot")
	var track := run.capacity_track()
	_check(track.equip("CAP-02", "PEG-077"), false, "unowned capacity peg cannot equip")
	_check(track.equip("CAP-01", "PEG-076"), true, "owned capacity peg equips")
	_check(loadout.slot_capacity(), 6, "capacity raises the standard limit")
	_check(loadout.equip_peg("PEG-006"), true, "new slot usable")
	_check(loadout.pegs.size(), 6, "six equipped")

	var prompts := []
	track.over_capacity.connect(func(excess: int) -> void: prompts.append(excess))
	track.unequip("CAP-01")
	_check(prompts, [1], "prompt when capacity drops below equipped pegs")
	_check(loadout.excess_pegs(), 1, "loadout reports the excess")
	_check(loadout.owned_pegs().size(), 8, "nothing deleted")
	_check(loadout.unequip_peg("PEG-006"), true, "player unequips a chosen peg")
	_check(loadout.excess_pegs(), 0, "loadout fits again")
	_check(loadout.owns_peg("PEG-006"), true, "unequipped peg stays owned")


func _test_protection() -> void:
	var loadout := ScoreLoadout.new()
	for relic in RelicCatalog.all():
		if relic.id == "REL-014":
			loadout.add_relic(relic)
	loadout.insurance_active = true
	_check(loadout.consume_protection(), true, "Insurance resolves first")
	_check(loadout.insurance_active, false, "Insurance consumed")
	_check(loadout.protection_used, false, "Safety Net untouched by the same loss")
	_check(loadout.consume_protection(), true, "Safety Net protects a later loss")
	_check(loadout.consume_protection(), false, "no protection left")
