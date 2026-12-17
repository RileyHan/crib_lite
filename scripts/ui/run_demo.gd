extends Control

# Placeholder run map. Each encounter is played on the interactive round table.

const CONFIG = preload("res://resources/run/run_default.tres")
const TableScene = preload("res://scenes/gameplay/round_demo.tscn")
const DeckScript = preload("res://scripts/gameplay/deck.gd")

var run: RunState
var log_text := ""
var header: Label
var options_box: VBoxContainer
var log_label: RichTextLabel
var map_root: Control
var sidebar_prompt: Label
var sidebar_coins: Label
var sidebar_ante: Label
var sidebar_round: Label


func _ready() -> void:
	_build_layout()
	_new_run()


func _build_layout() -> void:
	var root := HBoxContainer.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_theme_constant_override("separation", 0)
	add_child(root)
	map_root = root
	root.add_child(_build_sidebar())
	var margin := MarginContainer.new()
	margin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for side in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 24)
	root.add_child(margin)
	var layout := VBoxContainer.new()
	layout.add_theme_constant_override("separation", 12)
	margin.add_child(layout)
	header = Label.new()
	header.add_theme_font_size_override("font_size", 24)
	layout.add_child(header)
	var options_scroll := ScrollContainer.new()
	options_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	options_scroll.size_flags_stretch_ratio = 4.0
	options_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	layout.add_child(options_scroll)
	options_box = VBoxContainer.new()
	options_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	options_box.add_theme_constant_override("separation", 8)
	options_scroll.add_child(options_box)
	log_label = RichTextLabel.new()
	log_label.bbcode_enabled = true
	log_label.selection_enabled = true
	log_label.context_menu_enabled = true
	log_label.size_flags_vertical = Control.SIZE_EXPAND_FILL
	layout.add_child(log_label)


# Balatro-style left sidebar: prompt, Run Info / Options buttons, coins, ante and round.
func _build_sidebar() -> Control:
	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(300, 0)
	var style := StyleBoxFlat.new()
	style.bg_color = Color("22282b")
	panel.add_theme_stylebox_override("panel", style)
	var pad := MarginContainer.new()
	for side in ["left", "right", "top", "bottom"]:
		pad.add_theme_constant_override("margin_" + side, 12)
	panel.add_child(pad)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 10)
	pad.add_child(box)
	sidebar_prompt = Label.new()
	sidebar_prompt.add_theme_font_size_override("font_size", 22)
	sidebar_prompt.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	sidebar_prompt.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	sidebar_prompt.custom_minimum_size = Vector2(0, 90)
	box.add_child(sidebar_prompt)
	var buttons := HBoxContainer.new()
	buttons.add_theme_constant_override("separation", 6)
	buttons.add_child(_sidebar_button("Run Info", Color("e04a3f"), func() -> void: RunInfo.show(self, run)))
	buttons.add_child(_sidebar_button("Pegs", Color("2e9e4f"), func() -> void: PegInventory.open(self, run)))
	buttons.add_child(_sidebar_button("Options", Color("f29a1f"), func() -> void: get_tree().change_scene_to_file("res://scenes/main/main_menu.tscn")))
	box.add_child(buttons)
	sidebar_coins = _sidebar_stat("Winnings", Color("ffd54a"), box)
	sidebar_ante = _sidebar_stat("Round", Color("f29a1f"), box)
	sidebar_round = _sidebar_stat("Match Counter", Color("f29a1f"), box)
	return panel


func _sidebar_button(text: String, color: Color, callback: Callable) -> Button:
	var button := Button.new()
	button.text = text
	button.custom_minimum_size = Vector2(100, 56)
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var style := StyleBoxFlat.new()
	style.bg_color = color
	style.set_corner_radius_all(8)
	for state in ["normal", "hover", "pressed"]:
		button.add_theme_stylebox_override(state, style)
	button.pressed.connect(callback)
	return button


func _sidebar_stat(title: String, color: Color, parent: Control) -> Label:
	var row := PanelContainer.new()
	var style := StyleBoxFlat.new()
	style.bg_color = Color("15191b")
	style.set_corner_radius_all(8)
	row.add_theme_stylebox_override("panel", style)
	var line := HBoxContainer.new()
	var name_label := Label.new()
	name_label.text = title
	name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var value := Label.new()
	value.add_theme_font_size_override("font_size", 26)
	value.add_theme_color_override("font_color", color)
	line.add_child(name_label)
	line.add_child(value)
	row.add_child(line)
	parent.add_child(row)
	return value


func _new_run() -> void:
	run = null
	if RunLaunch.take_resume():
		run = RunSave.restore(RunSave.read(), CONFIG, Career.progression)
	var setup := RunLaunch.take()
	if run == null and setup != null:
		run = RunFactory.create(setup, CONFIG, Career.progression)
	if run == null:
		run = RunState.new(CONFIG, DeckScript.new(CribbageRound.PLAYER_ID), DeckScript.new(CribbageRound.OPPONENT_ID))
		run.career = Career.progression
	run.deck_unlocked.connect(_on_deck_unlocked)
	if run.loadout != null:
		var item_bar := ItemBar.new()
		item_bar.setup(run.loadout)
		map_root.add_child(item_bar)
	if not Career.progression.milestone_reached.is_connected(_on_milestone):
		Career.progression.milestone_reached.connect(_on_milestone)
	log_text = "[b]New run started.[/b] Play each encounter at the table; clear a boss to visit the shop.\n"
	_refresh()


func _on_deck_unlocked(deck_id: String) -> void:
	_notice("Deck Unlocked", "New deck unlocked: %s. Choose it on the New Run screen." % str(DeckCatalog.get_deck(deck_id).get("name", deck_id)))


func _on_milestone(milestone: Dictionary) -> void:
	_notice("Career Milestone", ProgressionView.notification_text(milestone))


var _pending_notices: Array[Array] = []


# Career progression notices are held until the run ends.
func _notice(title: String, text: String) -> void:
	_pending_notices.append([title, text])
	_flush_notices()


func _flush_notices() -> void:
	if run == null or (run.phase != RunState.Phase.WON and run.phase != RunState.Phase.LOST):
		return
	for entry in _pending_notices:
		var dialog := AcceptDialog.new()
		dialog.title = entry[0]
		dialog.dialog_text = entry[1]
		dialog.confirmed.connect(dialog.queue_free)
		dialog.canceled.connect(dialog.queue_free)
		add_child(dialog)
		dialog.popup_centered(Vector2i(520, 320))
	_pending_notices.clear()


func _refresh() -> void:
	_flush_notices()
	header.text = "Round %d of %d   |   Winnings: $%d" % [mini(run.stage_number(), CONFIG.stage_count), CONFIG.stage_count, run.currency]
	sidebar_coins.text = "$%d" % run.currency
	sidebar_ante.text = "%d / %d" % [mini(run.stage_number(), CONFIG.stage_count), CONFIG.stage_count]
	sidebar_round.text = str(run.encounters_won)
	sidebar_prompt.text = _prompt_text()
	for child in options_box.get_children():
		child.queue_free()
	if run.loadout != null and run.loadout.has_modifiers():
		var owned: Array[String] = []
		for peg in run.loadout.pegs:
			owned.append("%s (%s)" % [peg.display_name, peg.description])
		for relic in run.loadout.relics:
			owned.append("%s (%s)" % [relic.display_name, relic.description])
		_add_label("Loadout: " + "; ".join(owned))
	match run.phase:
		RunState.Phase.STARTER_RELIC:
			_add_label("Choose your relic. You keep it for the whole run and cannot sell or replace it:")
			for relic in run.starter_relic_offer:
				_icon_button(_shop_button("%s [%s]\n%s" % [relic.display_name, _rarity_name(relic), relic.description], Color("8a5cc8"), _choose_starter_relic.bind(relic)), relic)
		RunState.Phase.STARTER_PEG:
			for peg in run.starter_peg_offer:
				_icon_button(_shop_button("%s [%s]\n%s" % [peg.display_name, _rarity_name(peg), peg.description], Color("2e9e4f"), _choose_starter_peg.bind(peg)), peg)
		RunState.Phase.SELECTING:
			_add_label("Beat The Skunk to clear the round. Skipping a deal pays a small bonus instead of the full reward.")
			_build_deals()
		RunState.Phase.IN_ENCOUNTER:
			_add_label("You lost %s." % run.current_data.display_name)
			_add_button("Retry (cost %d)" % run.current_encounter.retry_cost(), _retry)
			_add_button("Abandon run", _abandon)
		RunState.Phase.SHOP:
			_build_shop()
		RunState.Phase.WON:
			_add_label("You cleared all %d stages. Run won!" % CONFIG.stage_count)
			_add_button("New run (choose deck and relic)", _to_new_run_screen)
		RunState.Phase.LOST:
			_add_label("Run over at stage %d." % run.stage_number())
			_add_button("New run (choose deck and relic)", _to_new_run_screen)
	log_label.text = log_text
	_autosave()


# Saves at the points RunSave supports (deal select and shop); a finished run clears the save.
func _autosave() -> void:
	if DisplayServer.get_name() == "headless":
		return
	if RunSave.can_save(run):
		RunSave.write(run)
	elif run.phase == RunState.Phase.WON or run.phase == RunState.Phase.LOST:
		RunSave.clear()

func _prompt_text() -> String:
	match run.phase:
		RunState.Phase.SELECTING:
			return "Choose your next Deal"
		RunState.Phase.SHOP:
			return "Shop"
		RunState.Phase.STARTER_RELIC:
			return "Pick your relic"
		RunState.Phase.STARTER_PEG:
			return "Pick a starting peg"
		RunState.Phase.IN_ENCOUNTER:
			return "Deal failed"
		RunState.Phase.WON:
			return "Run won!"
		RunState.Phase.LOST:
			return "Run over"
	return "Skunked"


# One card per encounter in the stage: the small and big deals, then the boss.
func _build_deals() -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 16)
	options_box.add_child(row)
	var available := run.available_encounters()
	var colors := [Color("2a74c8"), Color("c8962a"), Color("a84aa8")]
	var titles := ["The Cut", "The Deal"]
	var stage_list: Array[EncounterData] = []
	stage_list.append_array(run.regular_encounters)
	stage_list.append(run.boss_encounter)
	for index in stage_list.size():
		var data := stage_list[index]
		var color: Color = colors[2] if run.is_boss(data) else colors[mini(index, 1)]
		var title: String = "The Skunk" if run.is_boss(data) else titles[mini(index, 1)]
		row.add_child(_deal_card(data, title, color, available.has(data)))


func _deal_card(data: EncounterData, title: String, color: Color, selectable: bool) -> Control:
	var cleared := run.completed_ids.has(data.id)
	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(230, 0)
	var style := StyleBoxFlat.new()
	style.bg_color = Color("2b3236")
	style.set_border_width_all(3)
	style.border_color = color if selectable else color.darkened(0.5)
	style.set_corner_radius_all(10)
	panel.add_theme_stylebox_override("panel", style)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 8)
	panel.add_child(box)
	var state := "Cleared" if cleared else ("Select" if selectable else "Upcoming")
	var select := Button.new()
	select.text = state
	select.disabled = not selectable
	var select_style := StyleBoxFlat.new()
	select_style.bg_color = Color("f29a1f") if selectable else Color("3a4246")
	select_style.set_corner_radius_all(8)
	for name in ["normal", "hover", "pressed", "disabled"]:
		select.add_theme_stylebox_override(name, select_style)
	select.pressed.connect(_play_encounter.bind(data))
	box.add_child(select)
	var name_label := Label.new()
	name_label.text = "%s\n%s" % [title, data.display_name]
	name_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	name_label.add_theme_color_override("font_color", color.lightened(0.3))
	box.add_child(name_label)
	var opponent := Label.new()
	opponent.text = "vs %s" % data.opponent_profile.display_name
	opponent.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(opponent)
	var target := Label.new()
	target.text = "Score at least\n%d" % data.target_score
	target.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	target.add_theme_font_size_override("font_size", 22)
	target.add_theme_color_override("font_color", Color("ff5a4a"))
	box.add_child(target)
	var reward := Label.new()
	reward.text = "Reward: $%d   |   %d hands" % [data.reward, data.hand_limit]
	reward.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	reward.add_theme_color_override("font_color", Color("ffd54a"))
	box.add_child(reward)
	if not run.is_boss(data):
		var skip := Button.new()
		skip.text = "Skip Deal (+$%d)" % CONFIG.skip_reward
		skip.disabled = not run.can_skip(data)
		skip.pressed.connect(_skip.bind(data))
		box.add_child(skip)
	return panel


func _skip(data: EncounterData) -> void:
	if run.skip_encounter(data):
		log_text += "Skipped [b]%s[/b] (+%d coins).\n" % [data.display_name, CONFIG.skip_reward]
	_refresh()


func _add_label(text: String) -> void:
	var label := Label.new()
	label.text = text
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	options_box.add_child(label)


func _build_shop() -> void:
	_add_label("Round %d cleared! Spend your $%d winnings on pegs and relics." % [run.stages_cleared, run.currency])
	var shop := run.upgrade_shop
	if shop == null:
		_shop_button("Leave shop", Color("c0392b"), _leave_shop)
		return
	var sections := [["Pegs", false], ["Tokens", true]]
	for section in sections:
		_add_label("-- %s --" % section[0])
		var shown := 0
		for item in shop.offers:
			if (item is TokenData) == section[1]:
				var text := "Buy %s: %s [%s]\n%s  -  $%d" % [UpgradeShop.kind_of(item), item.display_name, _rarity_name(item), item.description, shop.price_of(item)]
				var buy_button := _shop_button(text, Color("2e9e4f"), _buy.bind(item))
				ItemIcons.apply_to_button(buy_button, item.id)
				buy_button.disabled = not shop.can_buy(item)
				shown += 1
		if shown == 0:
			_add_label("Sold out.")
	_shop_button("Reroll offers ($%d)" % shop.reroll_cost(), Color("d4a017"), _reroll).disabled = not shop.can_reroll()
	var owned: Array[Resource] = []
	owned.append_array(run.loadout.pegs)
	for item in owned:
		var text := "Sell %s: %s  -  +$%d" % [UpgradeShop.kind_of(item), item.display_name, shop.sell_price_of(item)]
		var sell_button := _shop_button(text, Color("e07b1a"), _sell.bind(item))
		ItemIcons.apply_to_button(sell_button, item.id)
		sell_button.disabled = not shop.can_sell(item)
	_shop_button("Leave shop", Color("c0392b"), _leave_shop)


func _shop_button(text: String, color: Color, callback: Callable) -> Button:
	var button := _add_button(text, callback)
	button.custom_minimum_size = Vector2(640, 48)
	button.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	for state in ["normal", "hover", "pressed"]:
		var style := StyleBoxFlat.new()
		style.bg_color = color if state == "normal" else color.lightened(0.15)
		style.set_corner_radius_all(6)
		style.content_margin_left = 12
		style.content_margin_right = 12
		button.add_theme_stylebox_override(state, style)
	var off := StyleBoxFlat.new()
	off.bg_color = color.darkened(0.55)
	off.set_corner_radius_all(6)
	button.add_theme_stylebox_override("disabled", off)
	return button


func _icon_button(button: Button, item: Resource) -> Button:
	ItemIcons.apply_to_button(button, item.id)
	return button


func _rarity_name(item: Resource) -> String:
	var names: Array = PegData.Rarity.keys()
	return String(names[int(item.rarity)]).capitalize()


func _buy(item: Resource) -> void:
	if run.upgrade_shop.buy(item):
		log_text += "Bought [b]%s[/b].\n" % item.display_name
	_refresh()


func _sell(item: Resource) -> void:
	if run.upgrade_shop.sell(item):
		log_text += "Sold [b]%s[/b].\n" % item.display_name
	_refresh()


func _reroll() -> void:
	run.upgrade_shop.reroll()
	_refresh()


func _add_button(text: String, callback: Callable) -> Button:
	var button := Button.new()
	button.text = text
	button.pressed.connect(callback)
	options_box.add_child(button)
	return button


func _choose_starter_relic(relic: RelicData) -> void:
	if run.choose_starter_relic(relic):
		log_text += "Relic chosen: [b]%s[/b]\n" % relic.display_name
	_refresh()


func _choose_starter_peg(peg: PegData) -> void:
	if run.choose_starter_peg(peg):
		log_text += "Starting peg chosen: [b]%s[/b]\n" % peg.display_name
	_refresh()


func _play_encounter(data: EncounterData) -> void:
	var encounter := run.select_encounter(data)
	if encounter == null:
		return
	_play_view(encounter)


# Plays the encounter on the interactive table; the run resumes when the table reports it is done.
func _play_view(encounter: Encounter) -> void:
	var table: Control = TableScene.instantiate()
	table.encounter = encounter
	table.run = run
	table.encounter_finished.connect(_on_table_finished.bind(table, encounter))
	add_child(table)
	table.set_anchors_preset(Control.PRESET_FULL_RECT)
	map_root.visible = false


func _on_table_finished(table: Control, encounter: Encounter) -> void:
	table.queue_free()
	map_root.visible = true
	var won := encounter.outcome == Encounter.Outcome.WON
	var score_text := "you %d" % encounter.totals[CribbageRound.PLAYER_ID] if CONFIG.chips_mult else "you %d - %d opponent" % [encounter.totals[CribbageRound.PLAYER_ID], encounter.totals[CribbageRound.OPPONENT_ID]]
	log_text += "%s: %s (target %d) over %d hands. [b]%s[/b]\n" % [encounter.data.display_name, score_text, encounter.target_score(), encounter.hands_played, "WON +%d" % encounter.reward() if won else "LOST"]
	run.finish_encounter()
	_refresh()


func _retry() -> void:
	if run.retry_encounter():
		_play_view(run.current_encounter)
	else:
		_refresh()


func _abandon() -> void:
	run.abandon_run()
	_refresh()


func _to_new_run_screen() -> void:
	get_tree().change_scene_to_file("res://scenes/ui/new_run_screen.tscn")


func _leave_shop() -> void:
	run.leave_shop()
	_refresh()
