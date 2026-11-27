extends SceneTree

# Career Points are awarded once per positive player score, through CribbageRound's single _bank choke point.

const DeckScript = preload("res://scripts/gameplay/deck.gd")

var failures := 0


func _check(actual: Variant, expected: Variant, label: String) -> void:
	if actual != expected:
		push_error("FAIL %s: expected %s, got %s" % [label, str(expected), str(actual)])
		failures += 1


func _encounter(career: CareerProgression, target: int) -> Encounter:
	var data := EncounterData.new()
	data.target_score = target
	data.hand_limit = 2
	data.sudden_death_enabled = false
	var encounter := Encounter.new(data, DeckScript.new("player"), DeckScript.new("opponent"), "opponent")
	encounter.career = career
	return encounter


func _initialize() -> void:
	var career := CareerProgression.new()
	var encounter := _encounter(career, 1000)
	var round_state := encounter.start_hand()

	round_state._bank("player", 7)
	round_state._bank("player", 3)
	_check(career.total_points, 10, "each player score counted once")
	round_state._bank("opponent", 50)
	_check(career.total_points, 10, "opponent points are not Career Points")
	round_state._bank("player", -5)
	round_state._bank("player", 0)
	_check(career.total_points, 10, "negative and zero scores never reduce or add")

	# A failed encounter keeps its points, and the retry adds more.
	round_state.phase = CribbageRound.Phase.DONE
	encounter.finish_hand()
	var retry := _encounter(career, 1000)
	retry.start_hand()._bank("player", 4)
	_check(career.total_points, 14, "retry points add to the same total")

	# Crossing a milestone mid-score unlocks it once.
	var milestones: Array = []
	career.milestone_reached.connect(func(m: Dictionary) -> void: milestones.append(int(m["points"])))
	retry.current_round._bank("player", 990)
	_check(milestones, [1000], "milestone reached by scoring")
	retry.current_round._bank("player", 1)
	_check(milestones, [1000], "milestone not repeated")
	_check(career.is_unlocked("REL-001"), true, "unlock applied")

	# Without a profile the encounter simply does not track.
	var untracked := _encounter(null, 1000)
	untracked.start_hand()._bank("player", 5)
	_check(career.total_points, 1005, "untracked encounter leaves profile alone")

	print("test_career_scoring: %s" % ("PASS" if failures == 0 else "FAIL (%d)" % failures))
	quit(1 if failures > 0 else 0)
