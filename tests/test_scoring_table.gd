extends SceneTree

var failures := 0


func _check(actual: Variant, expected: Variant, label: String) -> void:
	if actual != expected:
		failures += 1
		push_error("FAIL %s: expected %s, got %s" % [label, expected, actual])


func _initialize() -> void:
	_check(GameLogWindow.plain_text("[b][color=gold]===== Hand 1 =====[/color][/b] x[0]"), "===== Hand 1 ===== x[0]", "BBCode tags are stripped, other brackets kept")

	var loadout := ScoreLoadout.new()
	_check(loadout.combination_mult("run_3"), 1, "base mult is x1")
	loadout.power_up("run_3")
	loadout.power_up("run_3")
	_check(loadout.combination_mult("run_3"), 3, "Powered Up raises only that combination")
	_check(loadout.combination_mult("pair"), 1, "other combinations unchanged")

	var panel := ScoringTablePanel.new()
	root.add_child(panel)
	panel.refresh(loadout)
	_check((panel._mult_labels["run_3"] as Label).text, "x3", "table shows the upgraded mult")
	_check((panel._mult_labels["pair"] as Label).text, "x1", "table shows base mult for the rest")
	_check(panel._mult_labels.size(), ScoreTable.TABLE.size(), "one row per combination")

	if failures > 0:
		push_error("%d scoring table test(s) failed" % failures)
	else:
		print("Scoring table tests passed (0 failures)")
	quit(1 if failures > 0 else 0)
