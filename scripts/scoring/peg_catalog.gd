class_name PegCatalog
extends RefCounted

# The 30 pegs of docs/Skunked Item Tracker.xlsx (PEG-001..030), written to resources/pegs by tools/generate_items.gd.
# Names and effect text come from ItemDefinitions. Effects are data-driven ScoreEffectData built in _effects().
# Rarity and shop price come from the tracker; PRICES is only the fallback per rarity.

const PRICES := [4, 6, 9, 12, 15]
const COUNT := 30


static func all() -> Array[PegData]:
	var pegs: Array[PegData] = []
	for number in range(1, COUNT + 1):
		pegs.append(_peg(number))
	return pegs


static func _peg(number: int) -> PegData:
	var peg := PegData.new()
	peg.id = "PEG-%03d" % number
	var definition := ItemDefinitions.get_def(peg.id)
	peg.display_name = definition.get("name", peg.id)
	peg.description = definition.get("effect", "")
	peg.rarity = int(definition.get("rarity", 0))
	peg.base_price = int(definition.get("price", PRICES[peg.rarity]))
	var effects: Array[ScoreEffectData] = []
	effects.assign(_effects(number))
	peg.effects = effects
	return peg


const POINTS := ScoreEffectData.Kind.CHIPS
const MULT := ScoreEffectData.Kind.ADD_MULT
const TIMES := ScoreEffectData.Kind.TIMES_MULT
const RUN := ScoreEffectData.Duration.RUN


static func _fx(kind: int, value: float, category: String, extra := {}) -> ScoreEffectData:
	var effect := ScoreEffectData.new()
	effect.kind = kind
	effect.value = value
	effect.category = category
	for key in extra:
		effect.set(key, extra[key])
	return effect


# Effects per peg. Points bonuses join the event's points (so the event's Mult applies to them).
# Pegs not listed here need round-level rules (001 and 025 live in ScoreLoadout.end_of_hand_events) or a UI (028).
static func _effects(number: int) -> Array:
	match number:
		2: return [_fx(POINTS, 5, "fifteen")]
		3: return [_fx(POINTS, 5, "pair")]
		4: return [_fx(POINTS, 7, "run")]
		5: return [_fx(MULT, 1, "fifteen")]
		6: return [_fx(MULT, 1, "pair")]
		7: return [_fx(MULT, 1, "run")]
		8: return [_fx(MULT, 1, "fifteen", {"duration": RUN})]
		9: return [_fx(MULT, 1, "pair", {"duration": RUN})]
		10: return [_fx(MULT, 1, "run", {"duration": RUN})]
		11: return [_fx(POINTS, 10, "fifteen", {"exact_cards": 2})]
		12: return [_fx(POINTS, 1, "pair", {"scale_by_points": true})]
		13: return [_fx(MULT, 10, "any", {"timing": ScoreEffectData.Timing.ONCE, "hand_cond": "types", "hand_min": 3})]
		14: return [_fx(POINTS, 5, "run", {"per": ScoreEffectData.Per.EXTRA_RUN_CARDS})]
		15: return [_fx(MULT, 2, "any", {"once_per": ScoreEffectData.OncePer.ENCOUNTER, "duration": ScoreEffectData.Duration.TRIGGER})]
		16: return [_fx(MULT, 2, "pair", {"duration": RUN, "event_keys": PackedStringArray(["three_of_a_kind"])})]
		17: return [_fx(POINTS, 10, "any", {"prev_phase_combo": true, "once_per_phase": true})]
		18: return [_fx(MULT, 3, "any", {"last_event_only": true})]
		19: return [_fx(MULT, 6, "any", {"once_per_phase": true, "decay_per_match": 1.0})]
		20: return [_fx(MULT, 2, "any", {"timing": ScoreEffectData.Timing.ONCE, "scope_filter": "hand", "crib_cond": "other"})]
		21: return [_fx(POINTS, 0, "flush", {"timing": ScoreEffectData.Timing.ONCE, "min_cards": 4, "next_hand_cards": 1})]
		22: return [_fx(POINTS, 5, "pair", {"target": ScoreEffectData.Target.SUBSEQUENT, "duration": ScoreEffectData.Duration.TRIGGER})]
		23: return [_fx(POINTS, 10, "fifteen", {"require_rank": 5})]
		24: return [_fx(POINTS, 10, "pair")]
		26: return [_fx(TIMES, 2, "any", {"hand_cond": "one_each", "duration": ScoreEffectData.Duration.TRIGGER})]
		29: return [_fx(POINTS, 1, "any", {"scale_by_points": true}), _fx(TIMES, 0.5, "any", {"duration": ScoreEffectData.Duration.TRIGGER})]
		30: return [_fx(MULT, 2, "pair", {"duration": RUN, "event_keys": PackedStringArray(["four_of_a_kind"])})]
	return []