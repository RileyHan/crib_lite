extends SceneTree

# ProgressionView: wording and rows used by the Career, selection, capacity and notification screens.

var failures := 0


func _check(actual: Variant, expected: Variant, label: String) -> void:
	if actual != expected:
		push_error("FAIL %s: expected %s, got %s" % [label, str(expected), str(actual)])
		failures += 1


func _initialize() -> void:
	var career := CareerProgression.new()
	var summary := ProgressionView.career_summary(career)
	_check(summary["rank"], "Rookie", "starts as Rookie")
	_check(summary["points_text"], "0", "zero points")
	_check(summary["next_points"], 1000, "first threshold")
	_check(ProgressionView.format_points(250000), "250,000", "number format")
	_check(ProgressionView.reached_milestones(career).size(), 1, "only the 0-point milestone reached")
	_check(ProgressionView.unlocked_items(career, "relic").size(), 1, "one relic")
	_check(ProgressionView.unlocked_items(career, "peg").size(), 10, "ten pegs")
	_check(ProgressionView.unlocked_items(career, "token").size(), 0, "no tokens")
	_check(ProgressionView.compendium_rows(career, "relic").size(), 20, "compendium lists all 20 relics")
	_check(ProgressionView.compendium_rows(career, "peg").size(), 150, "compendium lists all 150 pegs")
	_check(ProgressionView.compendium_rows(career, "token").size(), 50, "compendium lists all 50 tokens")
	var relic_rows := ProgressionView.compendium_rows(career, "relic")
	var unlocked_relics := relic_rows.filter(func(r: Dictionary) -> bool: return r["unlocked"])
	_check(unlocked_relics.size(), 1, "only REL-011 unlocked at 0 CP")
	_check(ProgressionView.unlock_points(career, "REL-020"), 175000, "Thirty-One Club unlock threshold")
	_check(ProgressionView.unlock_points(career, "PEG-150"), 250000, "Capacity Catalyst unlock threshold")

	var milestones := career.add_points(1000)
	var text := ProgressionView.notification_text(milestones[0])
	_check(text.contains("permanently unlocked"), true, "notification explains permanence")
	_check(text.contains("Relic:"), true, "notification names the category")
	_check(text.contains("Tokens:"), true, "notification lists tokens")
	_check(text.contains("not added to your inventory"), true, "notification says nothing is granted")

	career.add_points(300000)
	var done := ProgressionView.career_summary(career)
	_check([done["rank"], done["complete"]], ["Legend", true], "Legend at the end")
	_check(done["progress"], 1.0, "full progress")

	var decks := ProgressionView.deck_rows(CareerProgression.new())
	_check(decks.size(), 16, "16 decks listed")
	_check(decks[0]["unlocked"], true, "standard unlocked")
	_check(decks[1]["unlocked"], false, "wild locked")
	_check(decks[1]["text"].contains("Score 30 points in a single hand"), true, "locked deck shows requirement")

	var fresh := CareerProgression.new()
	fresh.unlock_deck("DECK-010")
	var gambler := RunSetup.new(fresh, 3)
	gambler.select_deck("DECK-010")
	var gchoice := ProgressionView.relic_choices(gambler)
	_check([gchoice["manual"], gchoice["rows"].size(), gchoice["rows"][0]["id"]], [false, 1, "REL-011"], "gambler shows one assigned relic")
	var normal := RunSetup.new(fresh, 3)
	normal.select_deck("DECK-001")
	_check(ProgressionView.relic_choices(normal)["manual"], true, "normal deck chooses manually")

	var track := CapacityTrack.new(career)
	var rows := ProgressionView.capacity_rows(track)
	_check(rows.size(), 7, "seven capacity spaces")
	_check(rows[0]["progress_text"], "Immediate", "CAP-01 immediate")
	_check(rows[1]["progress_text"], "0 / 100", "CAP-02 progress")
	_check(rows[0]["status"], "Empty", "empty slot")
	track.equip("CAP-01", "PEG-076")
	_check(ProgressionView.capacity_rows(track)[0]["status"], "Active", "equipped immediate peg is active")
	_check(ProgressionView.capacity_summary(track, 3).contains("3 / 6"), true, "capacity summary")

	print("test_progression_view: ", "all passed" if failures == 0 else "%d FAILED" % failures)
	quit(1 if failures > 0 else 0)
