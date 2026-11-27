extends SceneTree

# Career telemetry: simulates full runs with AI-played hands and reports Career Points earned per run,
# to compare against the 12,500 points/run design target (250,000 over 20 runs).
# Run: godot --headless -s tools/simulate_career.gd [-- runs=20 stages=0]
# The simulated player buys affordable pegs and equips them; it accumulates one persistent career profile.

var runs := 20


func _init() -> void:
	for arg in OS.get_cmdline_user_args():
		var parts := arg.split("=")
		if parts.size() == 2 and parts[0] == "runs":
			runs = int(parts[1])
	var config: RunConfig = load("res://resources/run/run_default.tres")
	var career := CareerProgression.new()
	var rng := RandomNumberGenerator.new()
	rng.seed = 1234
	print("run | stages cleared | won | hands | points | career total | rank")
	var totals: Array[int] = []
	for index in range(runs):
		var setup := RunSetup.new(career, rng.randi())
		setup.select_deck("DECK-001")
		setup.select_relic("REL-011")
		setup.start()
		var before := career.total_points
		var run := RunFactory.create(setup, config, career)
		var hands := _play_run(run, config, rng)
		var earned := career.total_points - before
		totals.append(earned)
		print("%3d | %14d | %3s | %5d | %6d | %12d | %s" % [index + 1, run.stage_number() - (0 if run.phase == RunState.Phase.WON else 1), str(run.phase == RunState.Phase.WON), hands, earned, career.total_points, career.rank()])
	var sum := 0
	for value in totals:
		sum += value
	print("average points per run: %.0f (target 12500); projected runs to 250000: %.1f" % [float(sum) / maxi(runs, 1), 250000.0 / maxf(float(sum) / maxi(runs, 1), 1.0)])
	quit()


func _play_run(run: RunState, config: RunConfig, rng: RandomNumberGenerator) -> int:
	var hands := 0
	var guard := 0
	while not run.is_over() and guard < 400:
		guard += 1
		match run.phase:
			RunState.Phase.SELECTING:
				var options := run.available_encounters()
				if options.is_empty():
					break
				run.select_encounter(options[0])
			RunState.Phase.IN_ENCOUNTER:
				var encounter := run.current_encounter
				if not encounter.is_finished():
					var player_ai := OpponentAI.new(config.profiles[config.profiles.size() - 1] if not config.profiles.is_empty() else run.current_data.opponent_profile, rng)
					var opponent_ai := OpponentAI.new(run.current_data.opponent_profile, rng)
					while not encounter.is_finished():
						var round_state := encounter.start_hand()
						if round_state == null:
							break
						OpponentAI.play_round(round_state, {"player": player_ai, "opponent": opponent_ai})
						hands += 1
						encounter.finish_hand()
				var phase := run.finish_encounter()
				if phase == RunState.Phase.IN_ENCOUNTER:
					if not run.retry_encounter():
						run.abandon_run()
			RunState.Phase.SHOP:
				_shop(run)
				run.leave_shop()
			_:
				break
	return hands


func _shop(run: RunState) -> void:
	var shop := run.upgrade_shop
	if shop == null:
		return
	for item in shop.offers.duplicate():
		if shop.can_buy(item):
			shop.buy(item)
	for peg in run.loadout.stash.duplicate():
		if run.loadout.free_slots() > 0:
			run.loadout.equip_peg(peg)
