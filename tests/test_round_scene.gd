extends SceneTree


func _initialize() -> void:
	var scene: Control = load("res://scenes/gameplay/round_demo.tscn").instantiate()
	root.add_child(scene)
	await process_frame
	scene.pace = 0.0
	for card_ui in scene.player_row.get_children().slice(0, 2):
		scene._on_card_clicked(card_ui)
	assert(not scene.action_button.disabled, "Discard button should enable after two selections")
	scene._on_action_button_pressed()
	await process_frame
	if scene.cutting:
		assert(scene.cut_row.get_child_count() > 40, "Deck should be spread for the cut")
		scene._on_cut_pressed(7)
		await process_frame
	assert(scene.round_state.cut_card != null, "Cut card should be chosen")
	var guard := 0
	while scene.round_state.phase == CribbageRound.Phase.PEGGING and guard < 20:
		guard += 1
		var legal: Array[PlayingCard] = scene.round_state.pegging.legal_cards(CribbageRound.PLAYER_ID)
		for card_ui in scene.player_row.get_children():
			if not card_ui.is_queued_for_deletion() and legal.has(card_ui.card_data):
				scene._on_card_clicked(card_ui)
				break
		await process_frame
	assert(scene.round_state.phase == CribbageRound.Phase.DONE, "Round should reach the show after pegging")
	assert(scene.crib_rows[scene.round_state.dealer_id].get_child_count() > 0, "Crib should be displayed")
	assert(scene.encounter.hands_played == 1, "Encounter should bank the finished hand")
	assert(scene.score_lag.is_empty(), "All banked points should be revealed by the end of the hand")
	scene._on_action_button_pressed()
	await process_frame
	assert(scene.round_state.phase == CribbageRound.Phase.DISCARD, "Next hand should start")
	assert(scene.sb_total.text == "", "Previous hand's total must clear when the next hand starts")
	assert(scene.sb_parts.text.contains("Pegging: 0"), "Crib / Hand / Pegging recap resets for the new hand")
	assert(scene.shown_totals == scene.encounter.totals, "Game total only advances once the player continues")
	assert(scene._hand_text().begins_with("Hand %d/" % (scene.encounter.hands_played + 1)), "Counter shows the hand being played")
	assert(scene.scoring_table.has_row("thirty_one"), "Scoring table lists 31")
	assert(scene._loss_reason() == "Out of hands", "Falling short reports running out of hands")
	scene.encounter.totals[CribbageRound.OPPONENT_ID] = scene.encounter.target_score()
	assert(scene._loss_reason() == "Opponent reached the target", "Opponent reaching the target is reported")
	scene.encounter.totals[CribbageRound.OPPONENT_ID] = 0
	await process_frame
	assert(scene.player_row.get_child_count() >= 5, "Dealt hand should be shown")
	assert(scene.get_node("Root").get_combined_minimum_size().x <= 1280.0, "A full hand must not widen the layout past the window")
	scene.scoring_table.highlight("fifteen")
	scene._pulse_cards(scene.player_row.get_children().map(func(c: CardUI) -> PlayingCard: return c.card_data))
	assert(scene.player_row.get_child(0).scale.x > 1.0, "Cards in a scoring combination should pulse")
	assert(scene.scoring_table._rows["fifteen"][0].get_theme_font_size("font_size") == ScoringTablePanel.FLASH_FONT, "Scored combination row should grow")
	print("Round demo smoke test passed")
	quit()
