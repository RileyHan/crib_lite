extends Control

# New Run: step 1 pick a deck (locked decks show their unlock challenge), step 2 pick exactly one relic
# (Gambler's Deck shows its randomly assigned relic instead), then start. The choice is locked for the run.

const RUN_SCENE := "res://scenes/run/run_demo.tscn"
const MENU_SCENE := "res://scenes/main/main_menu.tscn"

var setup: RunSetup
var _root: VBoxContainer


func _ready() -> void:
	var margin := MarginContainer.new()
	margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	for side in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 24)
	add_child(margin)
	var scroll := ScrollContainer.new()
	margin.add_child(scroll)
	_root = VBoxContainer.new()
	_root.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_root.add_theme_constant_override("separation", 8)
	scroll.add_child(_root)
	var seed_rng := RandomNumberGenerator.new()
	seed_rng.randomize()
	setup = RunSetup.new(Career.progression, seed_rng.randi())
	_refresh()


func _refresh() -> void:
	for child in _root.get_children():
		child.queue_free()
	_title("New Run")
	_title("1. Choose a deck", 20)
	for row in ProgressionView.deck_rows(Career.progression):
		var button := Button.new()
		button.text = ("> " if setup.deck_id == row["id"] else "") + row["text"]
		button.disabled = not row["unlocked"]
		button.alignment = HORIZONTAL_ALIGNMENT_LEFT
		button.pressed.connect(_pick_deck.bind(row["id"]))
		_root.add_child(button)
	if setup.deck_id != "":
		_title("2. Relic (one per run, locked once the run starts)", 20)
		_build_relics()
	var buttons := HBoxContainer.new()
	var start := Button.new()
	start.text = "Start Run"
	start.disabled = not setup.can_start()
	start.pressed.connect(_start)
	buttons.add_child(start)
	var back := Button.new()
	back.text = "Back"
	back.pressed.connect(func() -> void: get_tree().change_scene_to_file(MENU_SCENE))
	buttons.add_child(back)
	_root.add_child(buttons)


func _build_relics() -> void:
	var choices := ProgressionView.relic_choices(setup)
	if not choices["manual"]:
		var note := Label.new()
		note.text = "Gambler's Deck: a random unlocked relic was assigned and cannot be changed."
		note.add_theme_color_override("font_color", Color("ffd54a"))
		_root.add_child(note)
	for row in choices["rows"]:
		var button := Button.new()
		var marker := "> " if choices["selected"] == row["id"] else ""
		button.text = "%s%s [%s]\n%s" % [marker, row["name"], row["rarity"], row["effect"]]
		button.alignment = HORIZONTAL_ALIGNMENT_LEFT
		button.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		button.disabled = not choices["manual"]
		ItemIcons.apply_to_button(button, row["id"])
		button.pressed.connect(_pick_relic.bind(row["id"]))
		_root.add_child(button)


func _pick_deck(id: String) -> void:
	setup.select_deck(id)
	_refresh()


func _pick_relic(id: String) -> void:
	setup.select_relic(id)
	_refresh()


func _start() -> void:
	if setup.start():
		RunLaunch.pending_setup = setup
		get_tree().change_scene_to_file(RUN_SCENE)


func _title(text: String, size := 32) -> void:
	var label := Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size", size)
	_root.add_child(label)
