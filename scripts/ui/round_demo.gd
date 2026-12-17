extends Control

const CardScene = preload("res://scenes/gameplay/card.tscn")
const DeckScript = preload("res://scripts/gameplay/deck.gd")
const ENCOUNTER_DATA = preload("res://resources/encounters/encounter_regular.tres")

const PLAYER_COLOR := "7fd1ff"
const OPPONENT_COLOR := "ff9f7f"

@onready var opponent_row: HBoxContainer = $Root/Margin/Layout/OpponentArea/OpponentRow
@onready var player_row: HBoxContainer = $Root/Margin/Layout/PlayerArea/PlayerRow
@onready var cut_row: HBoxContainer = $Root/Margin/Layout/MiddleRow/CutBox/CutRow
@onready var pile_label: Label = $Root/Margin/Layout/PileLabel
@onready var pile_row: HBoxContainer = $Root/Margin/Layout/PileRow
@onready var status_label: Label = $Root/Margin/Layout/StatusLabel
@onready var log_label: RichTextLabel = $Root/LogPanel/LogBox/LogLabel
var scoring_table: ScoringTablePanel
@onready var action_button: Button = $Root/Margin/Layout/Buttons/ActionButton
@onready var score_labels := {
	CribbageRound.PLAYER_ID: $Root/Margin/Layout/PlayerArea/PlayerScore,
	CribbageRound.OPPONENT_ID: $Root/Margin/Layout/OpponentArea/OpponentScore,
}
@onready var crib_rows := {
	CribbageRound.PLAYER_ID: $Root/Margin/Layout/PlayerArea/PlayerCribBox/PlayerCribRow,
	CribbageRound.OPPONENT_ID: $Root/Margin/Layout/OpponentArea/OpponentCribBox/OpponentCribRow,
}
@onready var crib_labels := {
	CribbageRound.PLAYER_ID: $Root/Margin/Layout/PlayerArea/PlayerCribBox/PlayerCribLabel,
	CribbageRound.OPPONENT_ID: $Root/Margin/Layout/OpponentArea/OpponentCribBox/OpponentCribLabel,
}

# Multiplier for every pause and banner; set to 0 to run the table without delays (tests).
var pace := 1.0
var player_deck: CardDeck
var opponent_deck: CardDeck
var encounter: Encounter
var round_state: CribbageRound
var ai: OpponentAI
var selected_cards: Array[PlayingCard] = []
var busy := false
var cutting := false
var round_banked := false
# The hand being played, captured when it is dealt; encounter.hands_played advances as soon as the hand ends.
var shown_hands_played := 0
var shown_sudden_death := false
# Crib / Hand recap for the player; -1 means "not scored this hand". Pegging comes from hand_pegging.
var hand_parts := {"crib": -1, "hand": -1}
# Game totals as of the start of the hand; the hand's combined score is only added once the player continues.
var shown_totals := {}
var show_started := false
var sb_parts: Label
var hand_pegging := {CribbageRound.PLAYER_ID: 0, CribbageRound.OPPONENT_ID: 0}
var banner: Label
var banner_tween: Tween
var sb_points: Label
var sb_multi: Label
var sb_total: Label
var sb_info: Label
var sb_winnings: Label
var sb_opp_points: Label
var sb_opp_multi: Label
# Token use: the tray, a token waiting for a card click, and the pre-show window (That's Mine! and Mine Now).
var token_tray: TokenTray
var item_bar: ItemBar
var pending_token: TokenData
var pending_hand_card: PlayingCard
var offer_card: PlayingCard
var awaiting_pre_show := false

signal pre_show_done
# Set by the run before adding the scene so the sidebar can show coins, ante and Run Info.
var run: RunState
# Set before adding the scene to the tree to play an encounter owned by a run.
var embedded := false

signal encounter_finished


func _ready() -> void:
	log_label.selection_enabled = true
	log_label.context_menu_enabled = true
	_build_banner()
	_build_scoreboard()
	_build_log_buttons()
	_build_scoring_table()
	GameLogWindow.open_window()
	if encounter != null:
		# Embedded in a run: the run owns the encounter and decides what happens when it ends.
		embedded = true
		var background := ColorRect.new()
		background.color = Color("2b2f33")
		background.set_anchors_preset(Control.PRESET_FULL_RECT)
		add_child(background)
		move_child(background, 0)
		ai = OpponentAI.new(encounter.data.opponent_profile)
	else:
		ai = OpponentAI.new(ENCOUNTER_DATA.opponent_profile)
		player_deck = DeckScript.new(CribbageRound.PLAYER_ID)
		opponent_deck = DeckScript.new(CribbageRound.OPPONENT_ID)
		encounter = Encounter.new(ENCOUNTER_DATA, player_deck, opponent_deck)
	_build_token_tray()
	_start_round()


# Balatro-style scoreboard: round score, a blue Points x red Multi box, and hand info.
func _build_scoreboard() -> void:
	var box: VBoxContainer = $Root/LogPanel/LogBox
	var board := VBoxContainer.new()
	board.add_theme_constant_override("separation", 6)
	board.add_child(_scoreboard_label(16, Color("c8d0d8")))
	(board.get_child(0) as Label).text = "Opponent"
	var opp_pm := HBoxContainer.new()
	opp_pm.add_theme_constant_override("separation", 6)
	sb_opp_points = _scoreboard_pill(Color("f2c230"))
	var opp_times := _scoreboard_label(28, Color("ff9a3c"))
	opp_times.text = "x"
	sb_opp_multi = _scoreboard_pill(Color("e8741c"))
	opp_pm.add_child(sb_opp_points)
	opp_pm.add_child(opp_times)
	opp_pm.add_child(sb_opp_multi)
	board.add_child(opp_pm)
	var player_title := _scoreboard_label(16, Color("c8d0d8"))
	player_title.text = "Player"
	board.add_child(player_title)
	sb_total = _scoreboard_label(18, Color("ffd54a"))
	sb_total.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	sb_total.custom_minimum_size = Vector2(0, 48)
	var pm := HBoxContainer.new()
	pm.add_theme_constant_override("separation", 6)
	sb_points = _scoreboard_pill(Color("1f7fe0"))
	var times := _scoreboard_label(28, Color("ff5a4a"))
	times.text = "x"
	sb_multi = _scoreboard_pill(Color("e04a3f"))
	pm.add_child(sb_points)
	pm.add_child(times)
	pm.add_child(sb_multi)
	sb_info = _scoreboard_label(16, Color("c8d0d8"))
	sb_winnings = _scoreboard_label(16, Color("ffd54a"))
	sb_parts = _scoreboard_label(14, Color("c8d0d8"))
	for item in [pm, sb_total, sb_parts, sb_info, sb_winnings]:
		board.add_child(item)
	if run != null:
		var info := Button.new()
		info.text = "Run Info"
		info.pressed.connect(func() -> void: RunInfo.show(self, run))
		board.add_child(info)
	box.add_child(board)
	box.move_child(board, 0)
	$Root/LogPanel/LogBox/LogTitle.visible = false
	_set_points_multi(0, 1.0)
	_set_opponent_points(0)
	sb_total.text = ""


func _set_opponent_points(points: int) -> void:
	sb_opp_points.text = str(points)
	sb_opp_multi.text = "1"


func _scoreboard_label(size: int, color: Color) -> Label:
	var label := Label.new()
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override("font_size", size)
	label.add_theme_color_override("font_color", color)
	return label


func _scoreboard_pill(color: Color, font_size := 34, height := 56) -> Label:
	var label := _scoreboard_label(font_size, Color.WHITE)
	label.custom_minimum_size = Vector2(120, height)
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	var style := StyleBoxFlat.new()
	style.bg_color = color
	style.set_corner_radius_all(8)
	label.add_theme_stylebox_override("normal", style)
	return label


func _set_points_multi(points: float, multi: float) -> void:
	_refresh_scoring_table()
	sb_points.text = ScoreLoadout._format(points)
	sb_multi.text = ScoreLoadout._format(multi)
	if pace <= 0.0:
		return
	for pill in [sb_points, sb_multi]:
		pill.pivot_offset = pill.size / 2.0
		pill.scale = Vector2(1.25, 1.25)
		create_tween().tween_property(pill, "scale", Vector2.ONE, 0.2)


# Counts the Points x Multi box up one peg or relic at a time, ending on the total.
func _animate_breakdown(breakdown: Dictionary) -> void:
	sb_total.text = ""
	for entry in breakdown["events"]:
		var points: float = entry["points_before"]
		var multi: float = entry["mult_before"]
		_set_points_multi(points, multi)
		sb_total.text = "%s %s x %s" % [entry["name"], ScoreLoadout._format(points), ScoreLoadout._format(multi)]
		await _pause(0.45)
		for effect in entry["effects"]:
			# Every activation pulses its peg, token or relic and shows what it changed.
			if encounter != null and encounter.loadout != null:
				encounter.loadout.item_triggered.emit(str(effect["source_id"]))
			var caption := str(effect["source_name"])
			if effect["applies_to"] == "current":
				match effect["kind_name"]:
					"points":
						points += effect["value"]
						caption += " +%s" % ScoreLoadout._format(effect["value"])
					"add_mult":
						multi += effect["value"]
						caption += " +%s mult" % ScoreLoadout._format(effect["value"])
					"times_mult":
						multi *= effect["value"]
						caption += " x%s mult" % ScoreLoadout._format(effect["value"])
				_set_points_multi(points, multi)
			else:
				caption += " (later)"
			sb_total.text = "%s: %s x %s" % [caption, ScoreLoadout._format(points), ScoreLoadout._format(multi)]
			await _pause(0.55)
		if not entry["effects"].is_empty():
			_set_points_multi(entry["points_after"], entry["mult_after"])
		sb_total.text = "%s: %d" % [entry["name"], entry["final_score"]]
		await _pause(0.4)
	sb_total.text = ""
	await _pause(0.7)


# Plain cribbage points (no peg or relic bonus) still show in the Points x Multi box.
func _show_plain_points(title: String, points: int, allow_zero := false) -> void:
	if points <= 0 and not allow_zero:
		return
	_set_points_multi(points, 1.0)
	sb_total.text = "%s: %d" % [title, points]
	await _pause(0.8)


func _build_banner() -> void:
	banner = Label.new()
	banner.set_anchors_preset(Control.PRESET_FULL_RECT)
	banner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	banner.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	banner.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	banner.add_theme_font_size_override("font_size", 56)
	banner.add_theme_color_override("font_color", Color("ffd54a"))
	banner.add_theme_color_override("font_outline_color", Color.BLACK)
	banner.add_theme_constant_override("outline_size", 14)
	banner.modulate.a = 0.0
	add_child(banner)


func _pause(seconds: float) -> void:
	if pace > 0.0:
		await get_tree().create_timer(seconds * pace).timeout


# Flashes a message in the middle of the screen, then fades it out.
func _show_banner(text: String, hold := 1.4, color := Color("ffd54a")) -> void:
	if pace <= 0.0:
		return
	banner.text = text
	banner.add_theme_color_override("font_color", color)
	if banner_tween != null:
		banner_tween.kill()
	banner.modulate.a = 1.0
	banner_tween = create_tween()
	banner_tween.tween_interval(hold * pace)
	banner_tween.tween_property(banner, "modulate:a", 0.0, 0.4)
	await _pause(hold)


func _start_round() -> void:
	round_state = encounter.start_hand()
	selected_cards.clear()
	round_banked = false
	cutting = false
	hand_pegging = {CribbageRound.PLAYER_ID: 0, CribbageRound.OPPONENT_ID: 0}
	shown_hands_played = encounter.hands_played
	shown_sudden_death = encounter.in_sudden_death
	shown_totals = encounter.totals.duplicate()
	show_started = false
	hand_parts = {"crib": 0 if round_state.dealer_id == CribbageRound.PLAYER_ID else -1, "hand": 0}
	sb_total.text = ""
	_set_points_multi(0, 1.0)
	var hand_text := _hand_text()
	_log("\n[b][color=gold]===== %s  |  Dealer: %s =====[/color][/b]" % [hand_text, _name(round_state.dealer_id)])
	_clear_cut_row()
	_refresh_table()
	action_button.text = "Discard to Crib"
	action_button.disabled = true
	_update_status("Select %d cards to discard (the first two go to the crib)." % round_state.discard_count(CribbageRound.PLAYER_ID))


# QA tools: copy the scoring log to the clipboard or save it (text + JSON) under user://.
func _build_log_buttons() -> void:
	var copy_button := Button.new()
	copy_button.text = "Copy Score Log"
	copy_button.pressed.connect(func() -> void:
		DisplayServer.clipboard_set(_score_log_text())
		_update_status("Score log copied to the clipboard."))
	action_button.get_parent().add_child(copy_button)
	var export_button := Button.new()
	export_button.text = "Export Score Log"
	export_button.pressed.connect(func() -> void:
		var path := export_score_log()
		_update_status("Score log saved to %s" % ProjectSettings.globalize_path(path) if path != "" else "Nothing to export yet."))
	action_button.get_parent().add_child(export_button)


# The log lives in the external console window; this panel shows the scoring table in its place.
func _build_scoring_table() -> void:
	scoring_table = ScoringTablePanel.new()
	scoring_table.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var box: VBoxContainer = $Root/LogPanel/LogBox
	box.add_child(scoring_table)
	box.move_child(scoring_table, box.get_child_count() - 2)
	log_label.visible = false
	if encounter != null and encounter.loadout != null and not encounter.loadout.changed.is_connected(_refresh_scoring_table):
		encounter.loadout.changed.connect(_refresh_scoring_table)
	_refresh_scoring_table()


func _pulse_cards(cards: Array) -> void:
	var rows: Array = [player_row, opponent_row, pile_row, cut_row]
	rows.append_array(crib_rows.values())
	for row in rows:
		for child in row.get_children():
			if child is CardUI and cards.has(child.card_data):
				child.pulse()


func _flash_combination(event: Dictionary) -> void:
	_pulse_cards(event.get("cards", []))
	if scoring_table == null:
		return
	if event.get("type", "") == "run" and not ScoreTable.TABLE.has(str(event.get("key", ""))):
		scoring_table.highlight(ScoreTable.run_key(event["cards"].size()))
		return
	for candidate in [str(event.get("key", "")), str(event.get("type", ""))]:
		if scoring_table.has_row(candidate):
			scoring_table.highlight(candidate)
			return


func _refresh_scoring_table() -> void:
	if scoring_table != null:
		scoring_table.refresh(encounter.loadout if encounter != null else null)


func _score_log_text() -> String:
	if not _chips_mult_mode():
		return log_label.get_parsed_text()
	return encounter.loadout.state.qa_log_text(true)


# Writes user://score_log.txt and user://score_log.json; returns the text path, or "" when there is no log.
func export_score_log() -> String:
	if not _chips_mult_mode() or encounter.loadout.state.log.is_empty():
		return ""
	var text_path := "user://score_log.txt"
	var file := FileAccess.open(text_path, FileAccess.WRITE)
	file.store_string(encounter.loadout.state.qa_log_text(true))
	file.close()
	var json_file := FileAccess.open("user://score_log.json", FileAccess.WRITE)
	json_file.store_string(encounter.loadout.state.qa_log_json())
	json_file.close()
	return text_path


func _on_action_button_pressed() -> void:
	if busy:
		return
	match round_state.phase:
		CribbageRound.Phase.DISCARD:
			_discard_and_cut()
		CribbageRound.Phase.SHOW:
			if awaiting_pre_show:
				pre_show_done.emit()
		CribbageRound.Phase.DONE:
			if encounter.is_finished():
				if embedded:
					action_button.disabled = true
					encounter_finished.emit()
					return
				encounter = Encounter.new(ENCOUNTER_DATA, player_deck, opponent_deck)
				_log("\n[b][color=gold]##### New game #####[/color][/b]")
			_start_round()


func _discard_and_cut() -> void:
	if cutting or selected_cards.size() != round_state.discard_count(CribbageRound.PLAYER_ID):
		return
	ai.take_discard(round_state, CribbageRound.OPPONENT_ID)
	round_state.discard(CribbageRound.PLAYER_ID, selected_cards.duplicate())
	selected_cards.clear()
	action_button.text = "Cutting..."
	action_button.disabled = true
	_log("[b]Discard:[/b] the crib is complete (%s's crib)." % _name(round_state.dealer_id))
	_begin_cut()


# The nondealer cuts: the deck is spread in a line and one card is picked.
func _begin_cut() -> void:
	cutting = true
	_refresh_table()
	_fill_cut_line()
	var cutter := round_state.nondealer_id()
	if cutter == CribbageRound.PLAYER_ID:
		_update_status("Click a card in the spread deck to cut.")
		return
	busy = true
	_update_status("Opponent is cutting the deck...")
	await _pause(1.0)
	var index := randi() % round_state.cut_options()
	cut_row.get_child(index).modulate = Color(1.0, 0.9, 0.3)
	cut_row.get_child(index).custom_minimum_size.y = 76
	await _pause(1.0)
	busy = false
	await _complete_cut(index)


func _on_cut_pressed(index: int) -> void:
	if not cutting or busy or round_state.nondealer_id() != CribbageRound.PLAYER_ID:
		return
	cut_row.get_child(index).modulate = Color(1.0, 0.9, 0.3)
	await _complete_cut(index)


func _complete_cut(index: int) -> void:
	busy = true
	cutting = false
	var cutter := round_state.nondealer_id()
	var cut_card := round_state.cut(null, index)
	_clear_cut_row()
	var card_ui := _make_card(cut_card, false, true)
	cut_row.add_child(card_ui)
	_log("[b]Cut:[/b] %s (cut by %s)" % [Scoring.card_text(cut_card), _name(cutter)])
	if cut_card.rank == 11:
		_log("   His Heels: %s +%d" % [_name(round_state.dealer_id), ScoreTable.POINTS_HIS_HEELS])
		_refresh_table()
		await _show_banner("His Heels! %s +%d" % [_name(round_state.dealer_id), ScoreTable.POINTS_HIS_HEELS], 1.6)
	else:
		await _pause(1.0)
	_log("[b]- Pegging -[/b]")
	if round_state.peek_before_pegging():
		var cards: Array[String] = []
		for card in round_state.hands[CribbageRound.OPPONENT_ID].cards:
			cards.append(Scoring.card_text(card))
		_log("[b]Peek-a-boo:[/b] opponent holds %s" % ", ".join(cards))
		_refresh_table()
		await _show_banner("Peek-a-boo! Opponent: %s" % ", ".join(cards), 2.2)
	await _continue_pegging()


func _on_card_clicked(card_ui: CardUI) -> void:
	if busy:
		return
	var card := card_ui.card_data
	if pending_token != null:
		await _card_for_token(card)
		return
	match round_state.phase:
		CribbageRound.Phase.SHOW:
			if awaiting_pre_show and offer_card != null and round_state.thats_mine(card, offer_card):
				_log("[b]That's Mine![/b] You trade %s for %s." % [Scoring.card_text(card), Scoring.card_text(offer_card)])
				offer_card = null
				_refresh_table()
				_update_status("Traded. Press Score the Show when ready.")
		CribbageRound.Phase.DISCARD:
			if cutting:
				return
			if selected_cards.has(card):
				selected_cards.erase(card)
				card_ui.set_selected(false)
			elif selected_cards.size() < round_state.discard_count(CribbageRound.PLAYER_ID):
				selected_cards.append(card)
				card_ui.set_selected(true)
			action_button.disabled = selected_cards.size() != round_state.discard_count(CribbageRound.PLAYER_ID)
		CribbageRound.Phase.PEGGING:
			var pegging := round_state.pegging
			if pegging.turn_id != CribbageRound.PLAYER_ID:
				return
			if not pegging.legal_cards(CribbageRound.PLAYER_ID).has(card):
				_update_status("That card would push the count over 31.")
				return
			busy = true
			await _play_card(CribbageRound.PLAYER_ID, card)
			await _continue_pegging()


func _play_card(id: String, card: PlayingCard) -> void:
	var pegging := round_state.pegging
	var shown_pile: Array[PlayingCard] = []
	shown_pile.assign(pegging.pile)
	shown_pile.append(card)
	var new_count := pegging.count + card.cribbage_value()
	var result := pegging.play(id, card)
	_log("%s plays %s (count %d)" % [_tag(id), Scoring.card_text(card), new_count])
	var banners: Array[String] = []
	var banner_events: Array[Dictionary] = []
	var breakdowns: Array[Dictionary] = []
	var breakdown_events: Array[Dictionary] = []
	var plain_points := 0
	var plain_title := ""
	var has_breakdown := false
	for event in result["events"]:
		if event["type"] == "chips_mult":
			has_breakdown = true
		elif event["points"] > 0 and event["type"] != "go_said":
			plain_points += event["points"]
			plain_title = event["description"] if plain_title == "" else "Pegging"
	for event in result["events"]:
		if event["type"] == "go_said":
			_log("   %s" % event["description"])
			banners.append("%s GO!" % ("You say" if event["owner_id"] == CribbageRound.PLAYER_ID else "Opponent says"))
			banner_events.append({})
		elif event["type"] == "chips_mult":
			_log_breakdown(event["breakdown"], "   ")
			breakdowns.append(event["breakdown"])
			breakdown_events.append(event)
		else:
			_log("   %s (+%d)" % [event["description"], event["points"]])
			match event["type"]:
				"go":
					banners.append("Go: %s +%d" % [_name(event["owner_id"]), event["points"]])
					banner_events.append(event)
				"thirty_one":
					banners.append("31!  %s +%d" % [_name(event["owner_id"]), event["points"]])
					banner_events.append(event)
				"last_card":
					banners.append("Last card: %s +%d" % [_name(event["owner_id"]), event["points"]])
					banner_events.append(event)
	if id == CribbageRound.PLAYER_ID and card.enhancements.has("pocket_change"):
		_log("   Pocket Change (+$%d)" % ScoreLoadout.POCKET_CHANGE_COINS)
		banners.append("Pocket Change: +$%d" % ScoreLoadout.POCKET_CHANGE_COINS)
		banner_events.append({})
		_update_scores()
	var count_reset := pegging.pile.is_empty()
	if count_reset:
		_log("   [i]Count resets to 0[/i]")
	for event in result["events"]:
		_hold_points(str(event.get("owner_id", id)), int(event["points"]))
	_refresh_table()
	if count_reset:
		# Keep the finished pile on screen so the player can see what just happened.
		_show_pile(shown_pile, new_count)
	# Plain scores post as soon as the card lands; banner and Chips x Mult events post as they are shown.
	for event in result["events"]:
		if event["type"] in ["chips_mult", "go", "thirty_one", "last_card"] or int(event["points"]) <= 0:
			continue
		_flash_combination(event)
		_reveal_points(str(event.get("owner_id", id)), int(event["points"]))
		await _pause(0.6)
	for i in banners.size():
		if not banner_events[i].is_empty():
			_flash_combination(banner_events[i])
			if _chips_mult_mode() and banner_events[i].get("owner_id", id) == CribbageRound.PLAYER_ID:
				_set_points_multi(int(banner_events[i]["points"]), 1.0)
				sb_total.text = "%s +%d" % [banner_events[i]["description"], banner_events[i]["points"]]
		await _show_banner(banners[i], 1.5)
		if not banner_events[i].is_empty():
			_reveal_points(str(banner_events[i].get("owner_id", id)), int(banner_events[i]["points"]))
	for i in breakdowns.size():
		await _animate_breakdown(breakdowns[i])
		_reveal_points(str(breakdown_events[i].get("owner_id", id)), int(breakdown_events[i]["points"]))
	if not has_breakdown and _chips_mult_mode() and id == CribbageRound.PLAYER_ID:
		await _show_plain_points(plain_title, plain_points)
	if banners.is_empty() and breakdowns.is_empty() and plain_points == 0:
		await _pause(0.5)
	elif count_reset:
		await _pause(0.4)
	_release_points()
	_refresh_table()


# The opponent plays automatically until it is the player's turn or pegging ends.
func _continue_pegging() -> void:
	busy = true
	var pegging := round_state.pegging
	while not pegging.finished and pegging.turn_id == CribbageRound.OPPONENT_ID:
		_refresh_table()
		_update_status("Opponent is thinking...")
		await _pause(1.0)
		await _play_card(CribbageRound.OPPONENT_ID, ai.choose_play(round_state, CribbageRound.OPPONENT_ID))
	if pegging.finished:
		await _finish_round()
		return
	_refresh_table()
	busy = false
	_update_status("Your turn. Click a card to play it.")


func _finish_round() -> void:
	busy = true
	round_state.finish_pegging()
	if round_state.winner_id == "" and round_state.phase == CribbageRound.Phase.SHOW:
		await _pre_show()
	var ended_early := round_state.winner_id != ""
	show_started = true
	var results := round_state.score_show()
	for entry in results:
		if not str(entry["label"]).begins_with("Pegging") and not str(entry["label"]).begins_with("His Heels"):
			_hold_points(str(entry["owner_id"]), int(entry["result"]["total"]))
	_refresh_table(true)
	if ended_early:
		_log("[b][color=gold]%s reached the target score of %d during pegging - the hand ends immediately.[/color][/b]" % [_name(round_state.winner_id), encounter.target_score()])
		await _show_banner("%s reached %d!" % [_name(round_state.winner_id), encounter.target_score()], 1.6)
	await _log_show(results)
	var hand_number := encounter.hands_played + 1
	encounter.finish_hand()
	round_banked = true
	if _chips_mult_mode():
		_log("[b]Hand %d result:[/b] %s +%d, %s +%d   |   Total: %d / %d  (opponent %d)" % [hand_number, _tag(CribbageRound.PLAYER_ID), round_state.scores[CribbageRound.PLAYER_ID], _tag(CribbageRound.OPPONENT_ID), round_state.scores[CribbageRound.OPPONENT_ID], encounter.totals[CribbageRound.PLAYER_ID], encounter.target_score(), encounter.totals[CribbageRound.OPPONENT_ID]])
	else:
		_log("[b]Hand %d result:[/b] %s +%d, %s +%d   |   Game: %d - %d" % [hand_number, _tag(CribbageRound.PLAYER_ID), round_state.scores[CribbageRound.PLAYER_ID], _tag(CribbageRound.OPPONENT_ID), round_state.scores[CribbageRound.OPPONENT_ID], encounter.totals[CribbageRound.PLAYER_ID], encounter.totals[CribbageRound.OPPONENT_ID]])
	match encounter.outcome:
		Encounter.Outcome.WON:
			action_button.text = "Continue" if embedded else "Play Again"
			_log("[b][color=lime]You won the encounter! Reward: %d[/color][/b]" % encounter.reward())
			_update_status("You won! Reward: %d." % encounter.reward())
		Encounter.Outcome.LOST:
			action_button.text = "Continue" if embedded else "New Game"
			_log("[b][color=red]You lost the encounter.[/color][/b]")
			_update_status("You lost the encounter.")
			await _show_banner("DEFEAT\n%s" % _loss_reason(), 2.4, Color("e5484d"))
		_:
			action_button.text = "Next Hand"
			_update_status("Hand complete. Dealer swaps next hand.")
	action_button.disabled = false
	busy = false


func _loss_reason() -> String:
	if encounter.totals[CribbageRound.OPPONENT_ID] >= encounter.target_score():
		return "Opponent reached the target"
	return "Out of hands"


func _refresh_table(reveal := false) -> void:
	var pegging := round_state.pegging
	var pegging_active := round_state.phase == CribbageRound.Phase.PEGGING and pegging != null
	var player_cards: Array[PlayingCard] = pegging.hands[CribbageRound.PLAYER_ID] if pegging_active else round_state.hands[CribbageRound.PLAYER_ID].cards
	var opponent_cards: Array[PlayingCard] = pegging.hands[CribbageRound.OPPONENT_ID] if pegging_active else round_state.hands[CribbageRound.OPPONENT_ID].cards
	_fill_row(opponent_row, opponent_cards, not (reveal or round_state.opponent_revealed), false)
	_fill_row(player_row, player_cards, false, true)
	if pegging != null:
		for id in hand_pegging:
			hand_pegging[id] = pegging.scores[id]
	_refresh_crib(reveal)
	if not cutting and round_state.cut_card != null and cut_row.get_child_count() == 0:
		cut_row.add_child(_make_card(round_state.cut_card, false, true))
	var pile: Array[PlayingCard] = []
	if pegging_active:
		pile = pegging.pile
	_show_pile(pile, pegging.count if pegging_active else 0)
	_update_scores()
	_refresh_tray()


# The crib is a single face-down pile beside the dealer's cards until the show.
func _refresh_crib(reveal: bool) -> void:
	for id in crib_rows:
		for child in crib_rows[id].get_children():
			child.queue_free()
		crib_labels[id].text = ""
	var dealer_id := round_state.dealer_id
	var cards := round_state.crib.cards
	crib_labels[dealer_id].text = "%s's Crib (%d)" % [_name(dealer_id), cards.size()]
	if reveal:
		for card in cards:
			crib_rows[dealer_id].add_child(_make_card(card, false, true))
	elif not cards.is_empty():
		crib_rows[dealer_id].add_child(_make_card(cards[0], true, true))


func _show_pile(cards: Array[PlayingCard], count: int) -> void:
	_fill_row(pile_row, cards, false, false, true)
	pile_label.text = "Pegging count: %d" % count if round_state.phase == CribbageRound.Phase.PEGGING else ""
	if offer_card != null:
		_fill_row(pile_row, [offer_card] as Array[PlayingCard], false, false, true)
		pile_label.text = "That's Mine! The opponent offers this card"


# Points the engine has already banked but the screen has not revealed yet, per owner.
var score_lag := {}


func _hold_points(id: String, points: int) -> void:
	score_lag[id] = int(score_lag.get(id, 0)) + points


func _reveal_points(id: String, points: int) -> void:
	score_lag[id] = maxi(0, int(score_lag.get(id, 0)) - points)
	_update_scores()


func _release_points() -> void:
	score_lag.clear()
	_update_scores()


func _part_text(key: String) -> String:
	return "-" if int(hand_parts[key]) < 0 else str(hand_parts[key])


func _update_scores() -> void:
	for id in score_labels:
		var lag := int(score_lag.get(id, 0))
		var live: int = 0 if round_banked else round_state.scores[id] - lag
		var peg_shown: int = hand_pegging[id] - (lag if round_state.phase == CribbageRound.Phase.PEGGING else 0)
		var game_total: int = int(shown_totals.get(id, encounter.totals[id])) + (hand_pegging[id] if show_started else live)
		var text := "%s\nGame: %d" % [_name(id), game_total]
		if id == CribbageRound.OPPONENT_ID:
			text = "%s\nPegging: %d\nGame: %d" % [_name(id), peg_shown, game_total]
			_set_opponent_points(live)
		else:
			var crib_text := "Crib: %s" % _part_text("crib") if int(hand_parts["crib"]) >= 0 else "Opponent's Crib"
			sb_parts.text = "Pegging: %d\nHand: %s\n%s" % [peg_shown, _part_text("hand"), crib_text]
		if _chips_mult_mode():
			if id == CribbageRound.PLAYER_ID:
				text += " / %d" % encounter.target_score()
				sb_info.text = "Hands left %d" % _hands_left()
				if run != null:
					sb_info.text += "   |   Round %d/%d" % [mini(run.stage_number(), run.config.stage_count), run.config.stage_count]
					sb_winnings.text = "Winnings $%d" % run.currency
		if id == CribbageRound.PLAYER_ID and encounter.perks != null and encounter.perks.multiplier() > 1:
			text += "\nMultiplier: x%d" % encounter.perks.multiplier()
		score_labels[id].text = text


const ROW_MAX_WIDTH := 540.0
const ROW_CARD_WIDTH := 96.0
const ROW_DEFAULT_SEPARATION := 8


func _fill_row(row: HBoxContainer, cards: Array[PlayingCard], face_down: bool, clickable: bool, compact := false) -> void:
	for child in row.get_children():
		row.remove_child(child)
		child.queue_free()
	if not compact and row.size_flags_horizontal & Control.SIZE_EXPAND != 0:
		# A full hand overlaps slightly so the row never pushes the side panels off screen.
		var fitted := (ROW_MAX_WIDTH - cards.size() * ROW_CARD_WIDTH) / maxf(cards.size() - 1, 1)
		row.add_theme_constant_override("separation", mini(ROW_DEFAULT_SEPARATION, int(floorf(fitted))))
	for card in cards:
		var card_ui := _make_card(card, face_down, compact)
		row.add_child(card_ui)
		if clickable:
			card_ui.card_clicked.connect(_on_card_clicked)


func _make_card(card: PlayingCard, face_down: bool, compact: bool) -> CardUI:
	var card_ui: CardUI = CardScene.instantiate()
	card_ui.set_card(card)
	card_ui.set_face_down(face_down)
	if compact:
		card_ui.set_compact(true)
	return card_ui


func _fill_cut_line() -> void:
	_clear_cut_row()
	for index in range(round_state.cut_options()):
		var button := Button.new()
		button.custom_minimum_size = Vector2(14, 64)
		button.focus_mode = Control.FOCUS_NONE
		button.tooltip_text = "Cut here"
		for state in ["normal", "hover", "pressed"]:
			var style := StyleBoxFlat.new()
			style.bg_color = {"normal": Color("3f9c86"), "hover": Color("ffe27a"), "pressed": Color("ffb300")}[state]
			style.set_border_width_all(1)
			style.border_color = Color("14332b")
			style.set_corner_radius_all(2)
			button.add_theme_stylebox_override(state, style)
		button.pressed.connect(_on_cut_pressed.bind(index))
		cut_row.add_child(button)


func _clear_cut_row() -> void:
	for child in cut_row.get_children():
		cut_row.remove_child(child)
		child.queue_free()


func _log_show(results: Array[Dictionary]) -> void:
	_log("[b]- Show -[/b]")
	var chips_mult := _chips_mult_mode()
	for entry in results:
		var label: String = entry["label"]
		if label.begins_with("His Heels"):
			continue
		var result: Dictionary = entry["result"]
		var mine: bool = entry["owner_id"] == CribbageRound.PLAYER_ID
		var who := "Your" if mine else "Opponent's"
		var title := "%s %s" % [who, "pegging" if label.begins_with("Pegging") else ("crib" if label.begins_with("Crib") else "hand")]
		var part_key := "crib" if label.begins_with("Crib") else "hand"
		if label.begins_with("Pegging"):
			# Pegging was already animated live and sits in the Pegging line of the recap.
			continue
		_log("[b]%s: %d[/b]" % [label, result["total"]])
		if chips_mult and mine:
			_set_hand_part(part_key, 0)
			if int(result["total"]) == 0:
				sb_total.text = "%s: 0" % title
				await _pause(0.5)
		for event in result["events"]:
			if event["type"] == "chips_mult":
				_log_breakdown(event["breakdown"], "   ")
				await _animate_breakdown(event["breakdown"])
				if chips_mult and mine:
					_set_hand_part(part_key, int(hand_parts[part_key]) + int(event["points"]))
				_reveal_points(str(entry["owner_id"]), int(event["points"]))
				continue
			_log("   %s (+%d): %s" % [event["description"], event["points"], Scoring.cards_text(event["cards"])])
			if int(event["points"]) > 0:
				_flash_combination(event)
				if chips_mult and mine:
					_set_points_multi(int(event["points"]), 1.0)
					sb_total.text = "%s +%d" % [event["description"], event["points"]]
					_set_hand_part(part_key, int(hand_parts[part_key]) + int(event["points"]))
				_reveal_points(str(entry["owner_id"]), int(event["points"]))
				await _pause(0.6)
	_release_points()


# Records one combination's points in the Crib / Hand / Pegging recap and refreshes it.
func _set_hand_part(key: String, value: int) -> void:
	hand_parts[key] = value
	_update_scores()


# Chips x Mult mode is on whenever the encounter carries a score loadout.
func _chips_mult_mode() -> bool:
	return encounter != null and encounter.loadout != null


func _breakdown_text(breakdown: Dictionary) -> String:
	return "%d events, Multi now %s = Total %d" % [breakdown["events"].size(), ScoreLoadout._format(breakdown["mult"]), breakdown["final_score"]]


func _log_breakdown(breakdown: Dictionary, indent: String) -> void:
	for entry in breakdown["events"]:
		_log("%s[color=skyblue]%s[/color]: %s" % [indent, entry["name"], ScoreState.player_breakdown(entry)])
	_log("%s[b]Total Score: [color=gold]%d[/color][/b]  (%s)" % [indent, breakdown["final_score"], _breakdown_text(breakdown)])


func _log(line: String) -> void:
	log_label.append_text(line + "\n")
	GameLogWindow.append(line)
	_refresh_scoring_table()


func _name(id: String) -> String:
	return "Player" if id == CribbageRound.PLAYER_ID else "Opponent"


func _tag(id: String) -> String:
	return "[color=%s]%s[/color]" % [PLAYER_COLOR if id == CribbageRound.PLAYER_ID else OPPONENT_COLOR, _name(id)]


func _hand_text() -> String:
	if shown_sudden_death:
		return "Sudden death"
	return "Hand %d/%d" % [mini(shown_hands_played + 1, encounter.hand_limit()), encounter.hand_limit()]


# Hands left including the one on the table, so it only drops when the next hand is dealt.
func _hands_left() -> int:
	return maxi(0, encounter.hand_limit() - shown_hands_played)


func _update_status(message: String) -> void:
	var hand_text := _hand_text()
	status_label.text = "%s: %s   |   Dealer: %s   |   Target %d\n%s" % [encounter.data.display_name, hand_text, _name(round_state.dealer_id), encounter.target_score(), message]


func _build_token_tray() -> void:
	if encounter.loadout == null:
		return
	token_tray = TokenTray.new()
	token_tray.setup(encounter.loadout)
	token_tray.token_pressed.connect(_on_token_pressed)
	var layout := $Root/Margin/Layout
	layout.add_child(token_tray)
	layout.move_child(token_tray, $Root/Margin/Layout/PlayerArea.get_index() + 1)
	item_bar = ItemBar.new()
	item_bar.setup(encounter.loadout)
	$Root.add_child(item_bar)


# Tokens that make no sense in the current phase are greyed out in the tray.
func _refresh_tray() -> void:
	if token_tray == null or round_state == null:
		return
	var phase := round_state.phase
	var blocked := {}
	var between := phase == CribbageRound.Phase.DONE
	for kind in TokenCatalog.KINDS:
		blocked[kind] = ""
	blocked["reaper"] = "" if between else "Use between hands"
	for kind in ["double_points", "double_mult", "wall", "pocket_change"]:
		blocked[kind] = "Not now" if between else ""
	blocked["time_reversal"] = "" if phase == CribbageRound.Phase.PEGGING else "Only during pegging"
	blocked["cheat"] = "" if phase == CribbageRound.Phase.DISCARD and not cutting else "Only while discarding"
	blocked["mine_now"] = "" if phase == CribbageRound.Phase.SHOW else "Only before the show"
	blocked["ace_sleeve"] = "Not now" if encounter.is_finished() else ""
	blocked["powered_up"] = ""
	token_tray.set_blocked(blocked)


func _on_token_pressed(token: TokenData) -> void:
	if busy and not awaiting_pre_show:
		return
	if pending_token == token:
		pending_token = null
		_update_status("Token cancelled.")
		return
	match token.kind:
		"pocket_change", "cheat":
			pending_token = token
			pending_hand_card = null
			if token.kind == "cheat":
				_update_status("The Cheat: click the card in your hand to give up.")
			else:
				_update_status("Pocket Change: click a card in your hand.")
		_:
			await _use_token(token, {})


func _card_for_token(card: PlayingCard) -> void:
	var token := pending_token
	if token.kind == "pocket_change":
		pending_token = null
		await _use_token(token, {"card": card})
		return
	pending_hand_card = card
	_pick_deck_card(token)


# The Cheat: a scrollable list of the cards still in the player's deck.
func _pick_deck_card(token: TokenData) -> void:
	var dialog := AcceptDialog.new()
	dialog.title = "The Cheat: pick a card from your deck"
	dialog.ok_button_text = "Take it"
	var list := ItemList.new()
	list.custom_minimum_size = Vector2(320, 360)
	var options: Array[PlayingCard] = []
	options.assign(round_state.decks[CribbageRound.PLAYER_ID].cards)
	for option in options:
		list.add_item(Scoring.card_text(option))
	dialog.add_child(list)
	dialog.confirmed.connect(func() -> void:
		var picked := list.get_selected_items()
		if picked.is_empty():
			_update_status("No card picked; token not used.")
		else:
			var context := {"card": pending_hand_card, "replacement": options[picked[0]]}
			pending_token = null
			_use_token(token, context)
		dialog.queue_free())
	dialog.canceled.connect(func() -> void:
		pending_token = null
		_update_status("Token cancelled.")
		dialog.queue_free())
	add_child(dialog)
	dialog.popup_centered()


func _use_token(token: TokenData, context: Dictionary) -> void:
	context["round"] = round_state
	context["encounter"] = encounter
	context["deck"] = encounter.player_deck
	var result := TokenEffects.use(token, encounter.loadout, context)
	pending_token = null
	if not result["ok"]:
		_update_status("%s: %s." % [token.display_name, result["message"]])
		return
	_log("[b]Token - %s:[/b] %s" % [token.display_name, result["message"]])
	_refresh_table(round_state.phase == CribbageRound.Phase.SHOW)
	_update_status("%s used." % token.display_name)
	if token.kind == "time_reversal" and round_state.pegging != null:
		await _continue_pegging()


# After pegging: tokens may be used, and That's Mine! offers a random opponent card in trade.
func _pre_show() -> void:
	offer_card = round_state.thats_mine_offer()
	var has_tokens := encounter.loadout != null and not encounter.loadout.tokens.is_empty()
	if offer_card == null and not has_tokens:
		return
	awaiting_pre_show = true
	_refresh_table()
	action_button.text = "Score the Show"
	action_button.disabled = false
	busy = false
	if offer_card != null:
		_log("[b]That's Mine![/b] The opponent offers %s - click one of your cards to trade, or skip." % Scoring.card_text(offer_card))
		_update_status("That's Mine! Click one of your cards to trade for the offered card, or score the show.")
	else:
		_update_status("Use a token, or score the show.")
	await pre_show_done
	awaiting_pre_show = false
	offer_card = null
	action_button.disabled = true
	busy = true
	_refresh_table()


func _on_back_button_pressed() -> void:
	get_tree().change_scene_to_file("res://scenes/main/main_menu.tscn")
