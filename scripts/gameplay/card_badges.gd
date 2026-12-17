class_name CardBadges
extends RefCounted

# Describes a card's permanent modifications as short badges ({text, color, tip}); the card view only draws them.

const POINT_COLOR := Color(1.0, 0.85, 0.3)
const MULT_COLOR := Color(1.0, 0.45, 0.4)
const COIN_COLOR := Color(0.55, 0.95, 0.55)
const OTHER_COLOR := Color(0.7, 0.85, 1.0)


static func for_card(card: PlayingCard) -> Array[Dictionary]:
	var badges: Array[Dictionary] = []
	if card == null:
		return badges
	var points := 0
	for kind in ScoreLoadout.ENHANCE_POINTS:
		if card.enhancements.has(kind):
			points += int(ScoreLoadout.ENHANCE_POINTS[kind])
	if points > 0:
		badges.append(_badge("+%d" % points, POINT_COLOR, "+%d points the first time this card scores each hand" % points))
	if card.enhancements.has("lucky_charm"):
		badges.append(_badge("+%d?" % ScoreLoadout.LUCKY_POINTS, POINT_COLOR, "%d%% chance of +%d points when scored" % [int(ScoreLoadout.LUCKY_CHANCE * 100), ScoreLoadout.LUCKY_POINTS]))
	if card.enhancements.has("amplifier"):
		badges.append(_badge("x+1", MULT_COLOR, "+1 Mult for the hand when this card scores"))
	if card.enhancements.has("pocket_change"):
		badges.append(_badge("+%d$" % ScoreLoadout.POCKET_CHANGE_COINS, COIN_COLOR, "+%d$ when played" % ScoreLoadout.POCKET_CHANGE_COINS))
	if card.value_bonus != 0:
		badges.append(_badge("%+d val" % card.value_bonus, OTHER_COLOR, "%+d to this card's counting value for the run" % card.value_bonus))
	if card.second_suit >= 0:
		badges.append(_badge("2 suits", OTHER_COLOR, "Also counts as %s for flushes" % PlayingCard.SUIT_LABELS[card.second_suit].capitalize()))
	return badges


static func tooltip(badges: Array[Dictionary]) -> String:
	var lines: PackedStringArray = []
	for badge in badges:
		lines.append("%s  %s" % [badge["text"], badge["tip"]])
	return "\n".join(lines)


static func _badge(text: String, color: Color, tip: String) -> Dictionary:
	return {"text": text, "color": color, "tip": tip}
