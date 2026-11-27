class_name RunFactory
extends RefCounted

# Turns a started RunSetup (deck + one relic, locked) into a fresh RunState. Nothing carries over from earlier runs:
# new decks, loadout, Capacity Track and Stage 1 gate. The run seed drives the run's RNG.


static func create(setup: RunSetup, base_config: RunConfig, career: CareerProgression) -> RunState:
	if setup == null or not setup.started:
		return null
	var config: RunConfig = base_config.duplicate()
	config.starting_pegs = [] as Array[PegData]
	config.starter_relic_choices = 0
	config.starter_peg_choices = 0
	if not setup.apply_to(config):
		return null
	var rng := RandomNumberGenerator.new()
	rng.seed = setup.run_seed
	var run := RunState.new(config, setup.build_player_deck(CribbageRound.PLAYER_ID), CardDeck.new(CribbageRound.OPPONENT_ID), rng)
	run.career = career
	run.setup = setup
	return run
