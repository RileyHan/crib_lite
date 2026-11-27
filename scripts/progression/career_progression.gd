class_name CareerProgression
extends RefCounted

# Account-wide Career Points, rank and permanent item unlocks. Data-driven from
# resources/progression/unlock_timeline.json (exported from the Master Unlock Timeline workbook).
# Career Points are cumulative, never spent and never reduced; unlocks only extend selection/shop pools and
# are never granted as owned items. Item ids are canonical (REL-/PEG-/TOK-).

signal milestone_reached(milestone: Dictionary)
signal points_added(amount: int)

const TIMELINE_PATH := "res://resources/progression/unlock_timeline.json"
const SAVE_VERSION := 1

var milestones: Array = []
var items: Dictionary = {}
var total_points := 0
var reached: Array[int] = []
var unlocked: Dictionary = {}
# Decks unlock through their own challenges (never Career Points); the Standard Deck is always available.
var unlocked_decks: Dictionary = {"DECK-001": true}
# Set when unlock_deck also unlocked the Chaos Deck; consumed by DeckChallenges to report it.
var just_unlocked_chaos := false
# Account-wide lifetime counters (combinations, fifteens, run_wins, scoring_events, triggers_<peg id>) for the Capacity Track.
var lifetime: Dictionary = {}

func _init(timeline_path: String = TIMELINE_PATH) -> void:
	var file := FileAccess.open(timeline_path, FileAccess.READ)
	if file == null:
		push_error("CareerProgression: cannot read %s" % timeline_path)
		return
	var data: Variant = JSON.parse_string(file.get_as_text())
	if data is Dictionary:
		milestones = data["milestones"]
		items = data["items"]
	_process_milestones()


# Awards positive points only; returns the milestones newly reached by this award (possibly several).
func add_points(amount: int) -> Array[Dictionary]:
	if amount <= 0:
		return []
	total_points += amount
	points_added.emit(amount)
	return _process_milestones()


func rank() -> String:
	var current := ""
	for milestone in milestones:
		if total_points >= int(milestone["points"]):
			current = milestone["rank"]
	return current


func next_milestone() -> Dictionary:
	for milestone in milestones:
		if total_points < int(milestone["points"]):
			return milestone
	return {}


# Fraction (0..1) of the way from the last reached milestone to the next; 1 once everything is unlocked.
func progress_to_next() -> float:
	var next := next_milestone()
	if next.is_empty():
		return 1.0
	var floor_points := 0
	for milestone in milestones:
		if int(milestone["points"]) <= total_points:
			floor_points = int(milestone["points"])
	return float(total_points - floor_points) / float(int(next["points"]) - floor_points)


func is_unlocked(item_id: String) -> bool:
	return unlocked.has(item_id)


# Unlocked ids for "relic", "peg" or "token", in timeline order.
func unlocked_ids(category: String) -> Array[String]:
	var out: Array[String] = []
	for milestone in milestones:
		if not reached.has(int(milestone["points"])):
			continue
		for id in milestone[category + "s"]:
			out.append(id)
	return out


func is_deck_unlocked(deck_id: String) -> bool:
	return unlocked_decks.has(deck_id)


# Records a challenge-based deck unlock; returns true only the first time. Unlocking 8 other decks unlocks the Chaos Deck.
func unlock_deck(deck_id: String) -> bool:
	if unlocked_decks.has(deck_id):
		return false
	unlocked_decks[deck_id] = true
	var others := 0
	for id in unlocked_decks:
		if id != DeckCatalog.CHAOS and id != DeckCatalog.STANDARD:
			others += 1
	if others >= 8 and not unlocked_decks.has(DeckCatalog.CHAOS):
		unlocked_decks[DeckCatalog.CHAOS] = true
		just_unlocked_chaos = true
	return true


func lifetime_count(key: String) -> int:
	return int(lifetime.get(key, 0))


func _bump(key: String, amount := 1) -> void:
	lifetime[key] = lifetime_count(key) + amount


# Counts one scoring moment for the Capacity Track conditions: every positive combination event, fifteens
# separately, and one "scoring event" per call that scored anything. Bonus (chips_mult) events are not combinations.
func record_events(events: Array) -> void:
	var counted := 0
	for event in events:
		if int(event.get("points", 0)) <= 0 or ["chips_mult", "peg_rule"].has(event.get("type", "")):
			continue
		counted += 1
		if event.get("type", "") == "fifteen":
			_bump("fifteens")
	if counted > 0:
		_bump("combinations", counted)
		_bump("scoring_events")


func record_run_win() -> void:
	_bump("run_wins")


# Triggers of a capacity peg that counts its own triggers (PEG-081, PEG-150); the caller only reports them while equipped.
func record_peg_trigger(peg_id: String) -> void:
	_bump("triggers_" + peg_id)


func to_dict() -> Dictionary:
	return {"version": SAVE_VERSION, "total_points": total_points, "reached": reached.duplicate(), "unlocked": unlocked.keys(), "unlocked_decks": unlocked_decks.keys(), "lifetime": lifetime.duplicate()}


func from_dict(data: Dictionary) -> void:
	total_points = maxi(0, int(data.get("total_points", 0)))
	reached.clear()
	unlocked.clear()
	unlocked_decks = {"DECK-001": true}
	lifetime.clear()
	var saved_lifetime: Variant = data.get("lifetime", {})
	if saved_lifetime is Dictionary:
		for key in saved_lifetime:
			lifetime[str(key)] = maxi(0, int(saved_lifetime[key]))
	for id in data.get("unlocked_decks", []):
		unlocked_decks[str(id)] = true
	for id in data.get("unlocked", []):
		unlocked[str(id)] = true
	for points in data.get("reached", []):
		reached.append(int(points))
	# Re-derive from the table so a profile saved before a table update still gains new unlocks.
	_process_milestones()


func save(path: String) -> bool:
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		return false
	file.store_string(JSON.stringify(to_dict()))
	return true


# Missing or corrupt file leaves a fresh profile.
func load_from(path: String) -> bool:
	if not FileAccess.file_exists(path):
		return false
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if not data is Dictionary:
		return false
	from_dict(data)
	return true


func _process_milestones() -> Array[Dictionary]:
	var newly: Array[Dictionary] = []
	for milestone in milestones:
		var points := int(milestone["points"])
		if total_points < points or reached.has(points):
			continue
		reached.append(points)
		for category in ["relics", "pegs", "tokens"]:
			for id in milestone[category]:
				unlocked[id] = true
		newly.append(milestone)
	for milestone in newly:
		milestone_reached.emit(milestone)
	return newly
