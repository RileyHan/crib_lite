class_name CapacityTrack
extends RefCounted

# The dedicated Capacity Track spaces (none in the current item set). Capacity pegs are equipped here, not in the standard scoring-peg slots.
# Each equipped capacity peg whose lifetime condition is met adds one standard slot .
# Bonuses vanish when the peg is unequipped; lifetime progress (kept in CareerProgression.lifetime) never resets.

signal changed
# Emitted when a reduction leaves more standard pegs equipped than slots; the UI must ask which to unequip.
signal over_capacity(excess: int)

const BASE_SLOTS := 5
# slot -> {peg, counter (CareerProgression.lifetime key), need}; need 0 = active immediately while equipped.
const SLOTS := {}

var career: CareerProgression
# Returns how many standard pegs are currently equipped.
var standard_equipped: Callable
var equipped: Dictionary = {}
# Returns whether the player owns a peg; invalid means ownership isn't checked.
var owns_peg: Callable


func _init(profile: CareerProgression, standard_count: Callable = Callable()) -> void:
	career = profile
	standard_equipped = standard_count


func slot_ids() -> Array:
	return SLOTS.keys()


# Equips a capacity peg into its own space; it must be permanently unlocked.
func equip(slot: String, peg_id: String) -> bool:
	if not SLOTS.has(slot) or SLOTS[slot]["peg"] != peg_id or not career.is_unlocked(peg_id) or equipped.has(slot):
		return false
	if owns_peg.is_valid() and not owns_peg.call(peg_id):
		return false
	equipped[slot] = peg_id
	changed.emit()
	return true


# Unequips a capacity peg (the peg stays owned). Removes its bonus at once and reports any excess standard pegs.
func unequip(slot: String) -> bool:
	if not equipped.has(slot):
		return false
	equipped.erase(slot)
	changed.emit()
	var excess := excess_standard_pegs()
	if excess > 0:
		over_capacity.emit(excess)
	return true


func is_condition_met(slot: String) -> bool:
	var info: Dictionary = SLOTS[slot]
	return int(info["need"]) == 0 or career.lifetime_count(info["counter"]) >= int(info["need"])


func is_active(slot: String) -> bool:
	return equipped.has(slot) and is_condition_met(slot)


# {"progress", "need"} toward a slot's condition (progress is capped at need).
func progress(slot: String) -> Dictionary:
	var info: Dictionary = SLOTS[slot]
	var need := int(info["need"])
	return {"progress": need if need == 0 else mini(career.lifetime_count(info["counter"]), need), "need": need}


func active_bonus() -> int:
	var total := 0
	for slot in SLOTS:
		if is_active(slot):
			total += 1
	return total


func standard_capacity() -> int:
	return BASE_SLOTS + active_bonus()


func max_possible_capacity() -> int:
	return BASE_SLOTS + SLOTS.size()


func excess_standard_pegs() -> int:
	if not standard_equipped.is_valid():
		return 0
	return maxi(0, int(standard_equipped.call()) - standard_capacity())


# A capacity peg reports each of its own triggers; counted only while it is equipped here.
func record_trigger(peg_id: String) -> void:
	for slot in SLOTS:
		if SLOTS[slot]["peg"] == peg_id and equipped.has(slot) and SLOTS[slot]["counter"].begins_with("triggers_"):
			career.record_peg_trigger(peg_id)
			changed.emit()


func to_dict() -> Dictionary:
	return {"equipped": equipped.duplicate()}


func from_dict(data: Dictionary) -> void:
	equipped.clear()
	var saved: Variant = data.get("equipped", {})
	if saved is Dictionary:
		for slot in saved:
			if SLOTS.has(slot) and SLOTS[slot]["peg"] == str(saved[slot]):
				equipped[slot] = str(saved[slot])
