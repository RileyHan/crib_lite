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
	_check(ProgressionView.unlocked_items(career, "peg").size(), 6, "six pegs")
	_check(ProgressionView.unlocked_items(career, "token").size(), 2, "two tokens")
	_check(ProgressionView.compendium_rows(career, "relic").size(), 6, "compendium lists all 6 relics")
	_check(ProgressionView.compendium_rows(career, "peg").size(), 30, "compendium lists all 30 pegs")
	_check(ProgressionView.compendium_rows(career, "token").size(), 10, "compendium lists all 10 tokens")
	var relic_rows := ProgressionView.compendium_rows(career, "relic")
	var unlocked_relics := relic_rows.filter(func(r: Dictionary) -> bool: return r["unlocked"])
	_check(unlocked_relics.size(), 1, "only REL-001 unlocked at 0 CP")
	_check(ProgressionView.unlock_points(career, "REL-006"), 10000, "Please Play Again unlock threshold")
	_check(ProgressionView.unlock_points(career, "PEG-030"), 30000, "last peg unlock threshold")

	var milestones := career.add_points(1000)
	var text := ProgressionView.notification_text(milestones[0])
	_check(text.contains("permanently unlocked"), true, "notification explains permanence")
	_check(text.contains("Relic:"), true, "notification names the category")
	_check(text.contains("Token"), true, "notification lists tokens")
	_check(text.contains("not added to your inventory"), true, "notification says nothing is granted")

	career.add_points(300000)
	var done := ProgressionView.career_summary(career)
	_check([done["rank"], done["complete"]], ["Regular", true], "final rank at the end")
	_check(done["progress"], 1.0, "full progress")

	var decks := ProgressionView.deck_rows(CareerProgression.new())
	_check(decks.size(), 5, "5 decks listed")
	_check(decks[0]["unlocked"], true, "standard unlocked")
	_check(decks[1]["unlocked"], false, "Joker locked")

	var fresh := CareerProgression.new()
	var normal := RunSetup.new(fresh, 3)
	normal.select_deck("DECK-001")
	_check(ProgressionView.relic_choices(normal)["manual"], true, "decks choose the relic manually")

	print("test_progression_view: ", "all passed" if failures == 0 else "%d FAILED" % failures)
	quit(1 if failures > 0 else 0)
