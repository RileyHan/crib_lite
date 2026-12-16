class_name ScoreTable
extends RefCounted

# Centralized, authoritative base scoring table. Every base Points value and combination rarity lives
# here; nothing else in the game hardcodes them. "prob" is the tracker's chance of the combination with 5, 6 and 7 scoring cards (-1.0 = not possible); it is reference data only and never used to score.
# Combination rarity is separate from Peg rarity.
# phases: "pegging" and/or "counting" - a combination is only valid in the phases listed.

const TABLE := {
	"fifteen": {"name": "Fifteen", "points": 10, "rarity": "Common", "prob": [0.6768, 0.8095, 0.8923], "phases": ["pegging", "counting"]},
	"pair": {"name": "Pair", "points": 15, "rarity": "Common", "prob": [0.4226, 0.4855, 0.4728], "phases": ["pegging", "counting"]},
	"run_3": {"name": "Run of 3", "points": 20, "rarity": "Common", "prob": [0.1835, 0.2721, 0.3465], "phases": ["pegging", "counting"]},
	"nobs": {"name": "Nobs", "points": 20, "rarity": "Uncommon", "prob": [0.0769, 0.0962, 0.1154], "phases": ["counting"]},
	"two_pairs": {"name": "Two Pairs", "points": 35, "rarity": "Uncommon", "prob": [0.0475, 0.1244, 0.2401], "phases": ["counting"]},
	"three_pairs": {"name": "Three Pairs", "points": 60, "rarity": "Rare", "prob": [-1.0, 0.0036, 0.013], "phases": ["counting"]},
	"four_flush": {"name": "Four-card flush", "points": 40, "rarity": "Uncommon", "prob": [0.0429, 0.1041, 0.1954], "phases": ["counting"]},
	"three_of_a_kind": {"name": "Three of a kind", "points": 50, "rarity": "Uncommon", "prob": [0.0211, 0.036, 0.0493], "phases": ["pegging", "counting"]},
	"run_4": {"name": "Run of 4", "points": 60, "rarity": "Uncommon", "prob": [0.0343, 0.0744, 0.1255], "phases": ["pegging", "counting"]},
	"five_flush": {"name": "Five-card flush", "points": 70, "rarity": "Rare", "prob": [0.00198, 0.00986, 0.02851], "phases": ["counting"]},
	"run_5": {"name": "Run of 5", "points": 85, "rarity": "Epic", "prob": [0.00355, 0.01466, 0.03533], "phases": ["pegging", "counting"]},
	"full_house": {"name": "Full house", "points": 100, "rarity": "Epic", "prob": [0.00144, 0.00815, 0.02596], "phases": ["counting"]},
	"run_6": {"name": "Run of 6", "points": 130, "rarity": "Epic", "prob": [-1.0, 0.00161, 0.00735], "phases": ["pegging", "counting"]},
	"six_flush": {"name": "Six-card flush", "points": 150, "rarity": "Epic", "prob": [-1.0, 0.000337, 0.002], "phases": ["counting"]},
	"four_of_a_kind": {"name": "Four of a kind", "points": 175, "rarity": "Legendary", "prob": [0.00024, 0.00067, 0.00137], "phases": ["pegging", "counting"]},
	"run_7": {"name": "Run of 7", "points": 200, "rarity": "Legendary", "prob": [-1.0, -1.0, 0.000857], "phases": ["pegging", "counting"]},
	"seven_flush": {"name": "Seven-card flush", "points": 300, "rarity": "Legendary", "prob": [-1.0, -1.0, 0.000051], "phases": ["counting"]},
}

# Pegging-only events that are not part of the combination table.
const POINTS_THIRTY_ONE := 10
const POINTS_GO := 5
const POINTS_LAST_CARD := 5
const POINTS_HIS_HEELS := 10
# A hand scores at most this many cards: up to 6 held cards plus the cut.
const MAX_SCORING_CARDS := 7
const MIN_RUN := 3
const MAX_RUN := 7

# Run multiplicity, from the tracker's Multiplicity sheet: a run's Points are multiplied by how many cards
# duplicate its ranks (Single 3-4-5, Double 3-3-4-5, Triple 3-3-3-4-5, Quadruple 3-3-3-3-4-5).
const RUN_MULTIPLICITIES := [
	["Single", 1],
	["Double", 2],
	["Triple", 3],
	["Quadruple", 4],
]

# Every combination has a base Mult of 1 in the item tracker's scoring table.
const BASE_MULT := 1


static func points(key: String) -> int:
	return int(TABLE[key]["points"])


static func mult(_key: String) -> int:
	return BASE_MULT


static func rarity(key: String) -> String:
	return TABLE[key]["rarity"]


static func display_name(key: String) -> String:
	return TABLE[key]["name"]


static func is_valid_in(key: String, phase: String) -> bool:
	return TABLE.has(key) and TABLE[key]["phases"].has(phase)


static func flush_key(card_count: int) -> String:
	return ["four_flush", "five_flush", "six_flush", "seven_flush"][clampi(card_count, 4, 7) - 4]


# Distinct cribbage combinations one event stands for: a trio is three pairs, and so on. A run event is always one
# unit; its multiplicity multiplies the run's base Points and is carried on the event itself.
static func units(key: String) -> int:
	match key:
		"two_pairs":
			return 2
		"three_pairs", "three_of_a_kind":
			return 3
		"full_house":
			return 4
		"four_of_a_kind":
			return 6
	return 1


# The combination family an event belongs to, used for "different combination types" effects.
static func family(type: String) -> String:
	match type:
		"pair", "two_pairs", "three_pairs", "three_of_a_kind", "four_of_a_kind", "full_house":
			return "pair"
	return type


# Royal Flush bonus per card rank: 2-5 +2, 6-9 +4, 10-K +6, Ace +8.
static func rank_bonus(rank: int) -> int:
	if rank == 1:
		return 8
	if rank <= 5:
		return 2
	if rank <= 9:
		return 4
	return 6


static func run_key(length: int) -> String:
	return "run_%d" % clampi(length, MIN_RUN, MAX_RUN)


static func run_points(length: int) -> int:
	return points(run_key(length))
