extends Control

# Career Progression screen: rank, Career Points, progress to the next milestone, reached milestones, and every
# permanently unlocked relic, peg and token.

const MENU_SCENE := "res://scenes/main/main_menu.tscn"


func _ready() -> void:
	var career: CareerProgression = Career.progression
	var margin := MarginContainer.new()
	margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	for side in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 24)
	add_child(margin)
	var scroll := ScrollContainer.new()
	margin.add_child(scroll)
	var box := VBoxContainer.new()
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	box.add_theme_constant_override("separation", 8)
	scroll.add_child(box)
	var summary := ProgressionView.career_summary(career)
	_label(box, "Career: %s" % summary["rank"], 32)
	_label(box, "%s Career Points" % summary["points_text"], 22)
	var bar := ProgressBar.new()
	bar.max_value = 1.0
	bar.value = summary["progress"]
	bar.show_percentage = false
	bar.custom_minimum_size = Vector2(0, 24)
	box.add_child(bar)
	_label(box, summary["next_text"], 16)
	_label(box, "Reached milestones", 22)
	for row in ProgressionView.reached_milestones(career):
		_label(box, row["text"], 14)
	for category in ["relic", "peg", "token"]:
		var items := ProgressionView.unlocked_items(career, category)
		_label(box, "Unlocked %ss (%d)" % [ProgressionView.CATEGORY_LABELS[category], items.size()], 22)
		for item in items:
			_label(box, "%s [%s] - %s" % [item["name"], item["rarity"], item["effect"]], 13)
	var back := Button.new()
	back.text = "Back"
	back.pressed.connect(func() -> void: get_tree().change_scene_to_file(MENU_SCENE))
	box.add_child(back)


func _label(parent: Control, text: String, size: int) -> void:
	var label := Label.new()
	label.text = text
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.add_theme_font_size_override("font_size", size)
	parent.add_child(label)
