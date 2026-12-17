extends SceneTree

# The right-edge item bar: a dot per peg, a square per token, flashing on trigger.

var failures := 0


func _check(actual: Variant, expected: Variant, label: String) -> void:
	if actual != expected:
		push_error("FAIL %s: expected %s, got %s" % [label, str(expected), str(actual)])
		failures += 1


func _initialize() -> void:
	var loadout := ScoreLoadout.new()
	loadout.slot_limit = func() -> int: return 5
	var peg: PegData = PegCatalog.all()[1]
	loadout.add_peg(peg)
	var bar := ItemBar.new()
	root.add_child(bar)
	bar.setup(loadout)
	_check(bar._pegs_box.get_child_count() - 1, 5, "one dot per peg plus empty slots up to capacity")
	_check(bar._tokens_box.get_child_count() - 1, 2, "two empty token slots")
	var marker: Control = bar._markers[peg]
	loadout.item_triggered.emit(peg.id)
	await process_frame
	await process_frame
	_check(marker.flash > 0.0, true, "marker flashes when its peg triggers")

	var token: TokenData = TokenCatalog.all()[0]
	loadout.add_token(token)
	_check(bar._tokens_box.get_child_count() - 1, 2, "a token fills one of the slots")
	_check(bar._markers.has(token), true, "token has a square")
	loadout.remove_token(token)
	_check(bar._markers.has(token), false, "used token's marker is released")

	if failures > 0:
		push_error("%d item bar test(s) failed" % failures)
		quit(1)
		return
	print("Item bar tests passed")
	quit()
