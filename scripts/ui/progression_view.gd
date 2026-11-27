class_name ProgressionView
extends RefCounted

# UI-independent view data for the Career, deck/relic selection, Capacity Track and unlock-notification screens.
# Keeps all wording and row-building testable without any scene.

const RARITY_NAMES := ["Common", "Uncommon", "Rare", "Legendary"]
const CATEGORY_LABELS := {"relic": "Relic", "peg": "Peg", "token": "Token"}


static func item_name(item_id: String) -> String:
	var def := ItemDefinitions.get_def(item_id)
	return str(def.get("name", item_id))


static func rarity_name(item_id: String) -> String:
	var def := ItemDefinitions.get_def(item_id)
	return RARITY_NAMES[clampi(int(def.get("rarity", 0)), 0, RARITY_NAMES.size() - 1)]


static func format_points(value: int) -> String:
	var text := str(absi(value))
	var out := ""
	while text.length() > 3:
		out = "," + text.substr(text.length() - 3) + out
		text = text.substr(0, text.length() - 3)
	return ("-" if value < 0 else "") + text + out


# Rank, points, and progress toward the next milestone.
static func career_summary(career: CareerProgression) -> Dictionary:
	var next := career.next_milestone()
	var summary := {
		"rank": career.rank(),
		"points": career.total_points,
		"points_text": format_points(career.total_points),
		"progress": career.progress_to_next(),
		"next_points": int(next.get("points", 0)),
		"next_rank": str(next.get("rank", "")),
		"complete": next.is_empty(),
	}
	if next.is_empty():
		summary["next_text"] = "All items unlocked"
	else:
		summary["next_text"] = "Next unlock at %s Career Points (%s to go)" % [format_points(int(next["points"])), format_points(int(next["points"]) - career.total_points)]
	return summary


# One row per reached milestone: threshold, rank and the items it permanently unlocked.
static func reached_milestones(career: CareerProgression) -> Array[Dictionary]:
	var rows: Array[Dictionary] = []
	for milestone in career.milestones:
		if career.total_points >= int(milestone["points"]):
			rows.append({"points": int(milestone["points"]), "rank": milestone["rank"], "text": milestone_text(milestone)})
	return rows


# "1,000 CP - Rookie: Relic Dealer Relic; Peg ...; Token ..." for an unlock notification or the history list.
static func milestone_text(milestone: Dictionary) -> String:
	var parts: Array[String] = []
	for category in ["relic", "peg", "token"]:
		var ids: Array = milestone.get(category + "s", [])
		if ids.is_empty():
			continue
		var names: Array[String] = []
		for id in ids:
			names.append(item_name(str(id)))
		parts.append("%s%s: %s" % [CATEGORY_LABELS[category], "" if ids.size() == 1 else "s", ", ".join(names)])
	if parts.is_empty():
		parts.append("No new items")
	return "%s Career Points - %s\n%s" % [format_points(int(milestone["points"])), milestone["rank"], "\n".join(parts)]


static func notification_text(milestone: Dictionary) -> String:
	return "Career milestone reached!\n\n%s\n\nThese items are now permanently unlocked for future runs. They are not added to your inventory." % milestone_text(milestone)


# Permanently available items per category as {id, name, rarity, effect}.
static func unlocked_items(career: CareerProgression, category: String) -> Array[Dictionary]:
	var rows: Array[Dictionary] = []
	for id in career.unlocked_ids(category):
		var def := ItemDefinitions.get_def(id)
		rows.append({"id": id, "name": str(def.get("name", id)), "rarity": rarity_name(id), "effect": str(def.get("effect", ""))})
	return rows


static func deck_rows(career: CareerProgression) -> Array[Dictionary]:
	var rows: Array[Dictionary] = []
	for deck in DeckCatalog.all():
		var unlocked := career.is_deck_unlocked(deck["id"])
		var row := {"id": deck["id"], "name": deck["name"], "unlocked": unlocked, "effect": deck["effect"], "unlock": deck["unlock"]}
		row["text"] = "%s - %s" % [deck["name"], deck["effect"]] if unlocked else "%s - Locked: %s" % [deck["name"], deck["unlock"]]
		rows.append(row)
	return rows


# Relic choices for the selection screen. For Gambler's Deck the single assigned relic is shown and manual choice is off.
static func relic_choices(setup: RunSetup) -> Dictionary:
	var rows: Array[Dictionary] = []
	var ids: Array[String] = []
	if setup.is_gambler() and setup.relic_id != "":
		ids.append(setup.relic_id)
	else:
		ids.assign(setup.available_relics())
	for id in ids:
		var def := ItemDefinitions.get_def(id)
		rows.append({"id": id, "name": str(def.get("name", id)), "rarity": rarity_name(id), "effect": str(def.get("effect", ""))})
	return {"rows": rows, "manual": not setup.is_gambler(), "selected": setup.relic_id}


static func capacity_rows(track: CapacityTrack) -> Array[Dictionary]:
	var rows: Array[Dictionary] = []
	for slot in track.slot_ids():
		var peg_id: String = CapacityTrack.SLOTS[slot]["peg"]
		var prog := track.progress(slot)
		var need := int(prog["need"])
		var status := "Active" if track.is_active(slot) else ("Equipped (condition not met)" if track.equipped.has(slot) else "Empty")
		rows.append({
			"slot": slot,
			"peg_id": peg_id,
			"name": item_name(peg_id),
			"equipped": track.equipped.has(slot),
			"active": track.is_active(slot),
			"progress_text": "Immediate" if need == 0 else "%s / %s" % [format_points(int(prog["progress"])), format_points(need)],
			"status": status,
		})
	return rows


static func capacity_summary(track: CapacityTrack, standard_equipped: int) -> String:
	return "Standard pegs %d / %d (max possible %d), active capacity bonuses +%d" % [standard_equipped, track.standard_capacity(), track.max_possible_capacity(), track.active_bonus()]


# Career Points at which an item permanently unlocks, or -1 if the timeline never lists it.
static func unlock_points(career: CareerProgression, item_id: String) -> int:
	var category := item_id.substr(0, 3)
	var key := {"REL": "relics", "PEG": "pegs", "TOK": "tokens"}.get(category, "") as String
	if key == "":
		return -1
	for milestone in career.milestones:
		if (milestone[key] as Array).has(item_id):
			return int(milestone["points"])
	return -1


# Every item of a category (locked ones included) for the Compendium, in ID order.
static func compendium_rows(career: CareerProgression, category: String) -> Array[Dictionary]:
	var rows: Array[Dictionary] = []
	for id in ItemDefinitions.ids(category):
		var def := ItemDefinitions.get_def(id)
		var unlocked := career.is_unlocked(id)
		var points := unlock_points(career, id)
		var price: Variant = def.get("price", null)
		var details: Array[String] = []
		for field in ["trigger", "points", "conditions", "timing", "synergies", "balance"]:
			var value := str(def.get(field, "")).strip_edges()
			if value != "" and value != "null":
				details.append("%s: %s" % [field.capitalize(), value])
		rows.append({
			"id": id,
			"name": str(def.get("name", id)),
			"rarity": rarity_name(id),
			"effect": str(def.get("effect", "")),
			"unlocked": unlocked,
			"unlock_points": points,
			"unlock_text": "Unlocked" if unlocked else ("Unlocks at %s Career Points" % format_points(points) if points >= 0 else "Locked"),
			"price_text": "" if price == null else "$%s" % str(price),
			"details": details,
		})
	return rows
