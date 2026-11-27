extends SceneTree

# UI smoke test: the screens build without errors and the New Run flow produces a configured run.

const RunDefault = preload("res://resources/run/run_default.tres")

var failures := 0


func _check(actual: Variant, expected: Variant, label: String) -> void:
	if actual != expected:
		push_error("FAIL %s: expected %s, got %s" % [label, str(expected), str(actual)])
		failures += 1


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var career: CareerProgression = root.get_node("Career").progression
	var screen: Control = load("res://scenes/ui/new_run_screen.tscn").instantiate()
	root.add_child(screen)
	await process_frame
	_check(screen.setup.deck_id, "", "no deck chosen yet")
	screen._pick_deck("DECK-001")
	await process_frame
	_check(screen.setup.can_start(), false, "relic still needed")
	screen._pick_relic("REL-011")
	screen.setup.start()
	RunLaunch.pending_setup = screen.setup
	_check(RunLaunch.pending_setup != null and RunLaunch.pending_setup.started, true, "setup launched and locked")
	screen.queue_free()
	await process_frame

	var run_scene: Control = load("res://scenes/run/run_demo.tscn").instantiate()
	root.add_child(run_scene)
	await process_frame
	_check(run_scene.run.setup != null and run_scene.run.setup.relic_id == "REL-011", true, "run built from the chosen setup")
	_check(run_scene.run.loadout.relics.size(), 1, "one relic")
	_check(RunLaunch.pending_setup, null, "launch consumed")
	var inventory := PegInventory.open(run_scene, run_scene.run)
	await process_frame
	_check(inventory.visible, true, "peg inventory opens")
	inventory.queue_free()
	run_scene.queue_free()

	var career_screen: Control = load("res://scenes/ui/career_screen.tscn").instantiate()
	root.add_child(career_screen)
	await process_frame
	_check(career_screen.get_child_count() > 0, true, "career screen builds")
	career_screen.queue_free()
	var compendium: Control = load("res://scenes/ui/compendium_screen.tscn").instantiate()
	root.add_child(compendium)
	await process_frame
	_check(compendium.find_children("*", "TabContainer", true, false).size(), 1, "compendium builds its tabs")
	compendium.queue_free()
	_check(career.rank() != "", true, "career profile available")

	print("test_ui_smoke: ", "all passed" if failures == 0 else "%d FAILED" % failures)
	quit(1 if failures > 0 else 0)
