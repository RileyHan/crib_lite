class_name PegRules
extends RefCounted

# Helpers for reading a hand's scoring events (used by the round and by pegs that look at a whole hand).
# The old id-keyed peg rules were removed with the old item set; new peg effects are rebuilt per milestone.
const EXCLUDED := ["chips_mult", "peg_rule", "go_said"]
const PAIR_TYPES := ["pair", "three_of_a_kind", "four_of_a_kind", "two_pairs", "three_pairs", "full_house"]
const COMBO_TYPES := ["fifteen", "pair", "run", "flush", "nobs"]


static func scoring_events(events: Array) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for event in events:
		if int(event["points"]) > 0 and not EXCLUDED.has(event["type"]):
			out.append(event)
	return out


static func count_type(events: Array, type: String) -> int:
	var n := 0
	for event in scoring_events(events):
		if event["type"] == type:
			n += 1
	return n


static func count_pairs(events: Array) -> int:
	var n := 0
	for event in scoring_events(events):
		if PAIR_TYPES.has(event["type"]):
			n += 1
	return n


