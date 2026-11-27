class_name TokenRules
extends RefCounted

# Hand-end results of armed tokens (TOK-024, 029, 030, 033, 035, 037, 038, 039, 042, 043, 047, 049, 050).
# Uses the same context as PegRules plus "scores" ({player, opponent} running totals) and "round".
# A result is {"id", "points", "steal"} like PegRules; points may be negative.

const ARMED := ["double_agent", "late_fee", "threes_a_crowd", "crib_tax", "card_counting", "bounty", "point_guard",
	"panic_button", "point_bank", "cold_read", "backhand", "bonus_doubler", "last_laugh", "crib_guard"]


static func resolve(loadout: ScoreLoadout, context: Dictionary) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for kind in loadout.armed:
		var result := _resolve_one(kind, loadout, context)
		if not result.is_empty():
			result["id"] = loadout.armed[kind].get("armed_by", result["id"])
			out.append(result)
	return out


static func _r(kind: String, points: int, steal: int = 0) -> Dictionary:
	return {"id": "TOK-" + kind, "points": points, "steal": steal, "token": true}


static func _distinct(events: Array) -> int:
	var kinds := {}
	for event in PegRules.scoring_events(events):
		kinds[event["type"]] = true
	return kinds.size()


static func _resolve_one(kind: String, loadout: ScoreLoadout, ctx: Dictionary) -> Dictionary:
	var hand_events: Array = ctx.get("hand_events", [])
	var opp_events: Array = ctx.get("opp_events", [])
	match kind:
		"double_agent":
			if PegRules.count_type(hand_events, "run") > 0:
				return _r(kind, 0, 3)
			return _r(kind, -2)
		"late_fee":
			return _r(kind, 0, mini(_distinct(opp_events), 5))
		"threes_a_crowd":
			return _r(kind, 10 if _distinct(ctx.get("events", [])) >= 3 else -3)
		"crib_tax":
			if not ctx.get("is_dealer", false) and not PegRules.scoring_events(ctx.get("opp_crib_events", [])).is_empty():
				return _r(kind, 3)
		"card_counting":
			var ranks := {}
			for card in ctx.get("hand_cards", []):
				ranks[card.rank] = true
			return _r(kind, mini(ranks.size(), 5))
		"bounty":
			for event in PegRules.scoring_events(opp_events):
				for card in event.get("cards", []):
					if card.enhancements.has("marked"):
						return _r(kind, 0, 4)
		"panic_button":
			var base := 0
			for event in PegRules.scoring_events(hand_events):
				base += int(event["points"])
			if base > 0:
				return _r(kind, 3)
			var round_state: CribbageRound = ctx.get("round", null)
			if round_state != null:
				return _r(kind, round_state.panic_rescore(ctx["rng"]))
		"point_bank":
			var held := mini(10, maxi(0, int(ctx.get("hand_score", 0))))
			if held > 0:
				loadout.bank_amount = held
				loadout.bank_age = 0
				return _r(kind, -held)
		"cold_read":
			var seen := {}
			var repeated := false
			for card in ctx.get("hand_cards", []):
				if seen.has(card.rank):
					repeated = true
				seen[card.rank] = true
			return _r(kind, -2 if repeated else 8)
		"backhand":
			if PegRules.scoring_events(ctx.get("opp_peg_events", [])).is_empty():
				return _r(kind, 5)
			if PegRules.count_pairs(ctx.get("opp_peg_events", [])) > 0:
				return _r(kind, 2)
		"bonus_doubler":
			var bonus := 0
			for event in hand_events:
				if event["type"] == "chips_mult":
					bonus += int(event["points"])
			return _r(kind, bonus if bonus > 0 else -5)
		"last_laugh":
			var scores: Dictionary = ctx.get("scores", {})
			var mine := int(scores.get("player", 0))
			var theirs := int(scores.get("opponent", 0))
			if mine < theirs:
				return _r(kind, 6)
			if mine > theirs:
				return _r(kind, -2)
	return {}
