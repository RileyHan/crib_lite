extends SceneTree

# Headless balance sanity check: plays AI-vs-AI rounds with a single peg equipped for the player and
# reports the average player score against a no-peg baseline. Run:
#   godot --headless -s res://tools/sim_balance.gd

const ROUNDS := 40
const DeckScript = preload("res://scripts/gameplay/deck.gd")
const RoundScript = preload("res://scripts/gameplay/cribbage_round.gd")


func _initialize() -> void:
	var profile: AIProfile = load("res://resources/opponents/ai_normal.tres")
	var base := _average(null, profile)
	print("baseline: %.1f avg player score over %d rounds" % [base, ROUNDS])
	for peg in PegCatalog.all():
		var avg := _average(peg, profile)
		print("%s %-22s rarity %d price %2d  avg %5.1f  (%+.1f)" % [peg.id, peg.display_name, peg.rarity, peg.base_price, avg, avg - base])
	quit()


func _average(peg: PegData, profile: AIProfile) -> float:
	var rng := RandomNumberGenerator.new()
	rng.seed = 4242
	var decks := [DeckScript.new("player"), DeckScript.new("opponent")]
	var total := 0
	for i in range(ROUNDS):
		var round_state: CribbageRound = RoundScript.new(decks[0], decks[1], "player" if i % 2 == 0 else "opponent")
		var loadout := ScoreLoadout.new("player", rng)
		if peg != null:
			loadout.add_peg(peg)
			loadout.equip_peg(peg.id)
		round_state.loadout = loadout
		round_state.deal(rng)
		OpponentAI.play_round(round_state, {"player": OpponentAI.new(profile, rng), "opponent": OpponentAI.new(profile, rng)})
		total += int(round_state.scores["player"])
		round_state.cleanup()
	return float(total) / ROUNDS
