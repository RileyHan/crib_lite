extends Control

# Compendium: every relic, peg and token in the game. Locked items are shown dimmed with their unlock threshold.

const MENU_SCENE := "res://scenes/main/main_menu.tscn"
const RARITY_COLORS := {"Common": Color("b0b0b0"), "Uncommon": Color("5cc86a"), "Rare": Color("5c9ee0"), "Epic": Color("b36ae0"), "Legendary": Color("e0a43a")}


func _ready() -> void:
	var career: CareerProgression = Career.progression
	var margin := MarginContainer.new()
	margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	for side in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 24)
	add_child(margin)
	var root := VBoxContainer.new()
	root.add_theme_constant_override("separation", 8)
	margin.add_child(root)
	var title := Label.new()
	title.text = "Compendium"
	title.add_theme_font_size_override("font_size", 32)
	root.add_child(title)
	var tabs := TabContainer.new()
	tabs.size_flags_vertical = Control.SIZE_EXPAND_FILL
	root.add_child(tabs)
	for category in ["relic", "peg", "token"]:
		var rows := ProgressionView.compendium_rows(career, category)
		var unlocked := 0
		for row in rows:
			if row["unlocked"]:
				unlocked += 1
		var scroll := ScrollContainer.new()
		scroll.name = "%ss (%d/%d)" % [ProgressionView.CATEGORY_LABELS[category], unlocked, rows.size()]
		tabs.add_child(scroll)
		var box := VBoxContainer.new()
		box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		box.add_theme_constant_override("separation", 10)
		scroll.add_child(box)
		for row in rows:
			box.add_child(_entry(row))
	var back := Button.new()
	back.text = "Back"
	back.pressed.connect(func() -> void: get_tree().change_scene_to_file(MENU_SCENE))
	root.add_child(back)


func _entry(row: Dictionary) -> Control:
	var panel := PanelContainer.new()
	var box := VBoxContainer.new()
	var icon := ItemIcons.make_rect(row["id"], 1.5)
	if icon != null:
		var line := HBoxContainer.new()
		line.add_theme_constant_override("separation", 12)
		icon.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
		line.add_child(icon)
		box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		line.add_child(box)
		panel.add_child(line)
	else:
		panel.add_child(box)
	var head := Label.new()
	var price: String = row["price_text"]
	head.text = "%s  [%s]  %s%s" % [row["name"], row["rarity"], row["unlock_text"], "" if price == "" else "  -  " + price]
	head.add_theme_font_size_override("font_size", 18)
	head.add_theme_color_override("font_color", RARITY_COLORS.get(row["rarity"], Color.WHITE))
	box.add_child(head)
	box.add_child(_text(row["effect"], 14))
	for line in row["details"]:
		box.add_child(_text(line, 12))
	if not row["unlocked"]:
		panel.modulate = Color(1, 1, 1, 0.6)
	return panel


func _text(text: String, size: int) -> Label:
	var label := Label.new()
	label.text = text
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.add_theme_font_size_override("font_size", size)
	return label
