extends SceneTree

# Career Points, rank, milestones, unlock-once and persistence.

var failures := 0


func _check(actual: Variant, expected: Variant, label: String) -> void:
	if actual != expected:
		push_error("FAIL %s: expected %s, got %s" % [label, str(expected), str(actual)])
		failures += 1


func _init() -> void:
	var career := CareerProgression.new()
	_check(career.milestones.size(), 23, "23 milestones")
	_check(career.total_points, 0, "new profile 0 points")
	_check(career.rank(), "Rookie", "starts Rookie")
	_check(career.unlocked_ids("relic"), ["REL-011"] as Array[String], "only REL-011 at 0")
	_check(career.unlocked_ids("peg").size(), 10, "10 pegs at 0")
	_check(career.unlocked_ids("token").size(), 0, "0 tokens at 0")

	_check(career.add_points(-5).size(), 0, "negative ignored")
	_check(career.add_points(0).size(), 0, "zero ignored")
	_check(career.total_points, 0, "points unchanged by negatives")

	_check(career.add_points(999).size(), 0, "999 crosses nothing")
	var hit := career.add_points(1)
	_check(hit.size(), 1, "1,000 crossed")
	_check(career.is_unlocked("REL-001"), true, "REL-001 unlocked")
	_check(career.unlocked_ids("token"), ["TOK-001", "TOK-002", "TOK-003"] as Array[String], "3 tokens at 1000")
	_check(career.add_points(1).size(), 0, "no duplicate unlock")
	_check(career.progress_to_next() > 0.0 and career.progress_to_next() < 0.01, true, "progress fraction")

	# One award crossing several milestones unlocks them all.
	var multi := career.add_points(9000)
	_check(multi.size(), 4, "crosses 2500/5000/7500/10000")
	_check(career.rank(), "Competitor", "rank at 10,001")
	_check(career.unlocked_ids("relic").size(), 6, "6 relics")
	_check(career.unlocked_ids("peg").size(), 42, "42 pegs")
	_check(career.unlocked_ids("token").size(), 12, "12 tokens")

	# Persistence round trip, and a repeat load must not re-fire milestones.
	var path := "user://test_career.json"
	_check(career.save(path), true, "save")
	var loaded := CareerProgression.new()
	_check(loaded.load_from(path), true, "load")
	_check(loaded.total_points, career.total_points, "points persist")
	_check(loaded.unlocked.size(), career.unlocked.size(), "unlocks persist")
	_check(loaded.add_points(1).size(), 0, "no re-fire after load")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	_check(CareerProgression.new().load_from("user://missing_career.json"), false, "missing file")

	# Full table.
	var maxed := CareerProgression.new()
	_check(maxed.add_points(250000).size(), 22, "all remaining milestones at 250,000")
	_check(maxed.rank(), "Legend", "Legend")
	_check([maxed.unlocked_ids("relic").size(), maxed.unlocked_ids("peg").size(), maxed.unlocked_ids("token").size()], [20, 150, 50], "full pool")
	_check(maxed.progress_to_next(), 1.0, "complete progress")

	print("test_career: %s" % ("PASS" if failures == 0 else "FAIL (%d)" % failures))
	quit(1 if failures > 0 else 0)
