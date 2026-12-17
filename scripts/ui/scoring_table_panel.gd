class_name ScoringTablePanel
extends VBoxContainer

# Live list of scoring combinations with their base Points and current Mult (base plus Powered Up upgrades),
# followed by the run's running Mult. Display only; the numbers come from ScoreTable and the loadout.

var _mult_labels := {}
var _rows := {}
var _run_label: Label


func _init() -> void:
	add_theme_constant_override("separation", 0)
	var title := Label.new()
	title.text = "Scoring Table"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 14)
	add_child(title)
	_run_label = Label.new()
	_run_label.add_theme_font_size_override("font_size", 11)
	_run_label.add_theme_color_override("font_color", Color("ffd54a"))
	add_child(_run_label)
	var halves := HBoxContainer.new()
	halves.add_theme_constant_override("separation", 14)
	add_child(halves)
	var grids: Array[GridContainer] = []
	for i in 2:
		var half := GridContainer.new()
		half.columns = 3
		half.add_theme_constant_override("h_separation", 6)
		half.add_theme_constant_override("v_separation", -3)
		halves.add_child(half)
		grids.append(half)
		for heading in ["Combination", "Pts", "Mult"]:
			half.add_child(_cell(heading, Color("c8d0d8")))
	var rows: Array = [["go", "Go", ScoreTable.POINTS_GO], ["last_card", "Last Card", ScoreTable.POINTS_LAST_CARD], ["thirty_one", "31", ScoreTable.POINTS_THIRTY_ONE]]
	for key in ScoreTable.TABLE:
		rows.append([key, ScoreTable.display_name(key), ScoreTable.points(key)])
	var split := ceili(rows.size() / 2.0)
	for index in rows.size():
		var row: Array = rows[index]
		var grid: GridContainer = grids[0 if index < split else 1]
		var key: String = row[0]
		var name_cell := _cell(row[1], Color.WHITE)
		var points_cell := _cell(str(row[2]), Color("6db3ff"))
		var mult := _cell("x1", Color("ff8a7a"))
		if ScoreTable.TABLE.has(key):
			_mult_labels[key] = mult
		_rows[key] = [name_cell, points_cell, mult]
		for cell in _rows[key]:
			grid.add_child(cell)
	var run_title := Label.new()
	run_title.text = "Run Multipliers"
	run_title.add_theme_font_size_override("font_size", 14)
	run_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	add_child(run_title)
	var run_grid := GridContainer.new()
	run_grid.columns = 4
	run_grid.add_theme_constant_override("h_separation", 10)
	run_grid.add_theme_constant_override("v_separation", -3)
	add_child(run_grid)
	for entry in ScoreTable.RUN_MULTIPLICITIES:
		run_grid.add_child(_cell(str(entry[0]).split(" ")[0], Color.WHITE))
		run_grid.add_child(_cell("x%d" % entry[1], Color("ff8a7a")))
	refresh(null)


const BASE_FONT := 11
const FLASH_FONT := 17


func has_row(key: String) -> bool:
	return _rows.has(key)


# Makes a scored combination's row grow and glow briefly so the player sees what just scored.
func highlight(key: String) -> void:
	if not _rows.has(key):
		return
	for cell in _rows[key]:
		var label: Label = cell
		var original: Color = label.get_theme_color("font_color")
		label.add_theme_font_size_override("font_size", FLASH_FONT)
		label.add_theme_color_override("font_color", Color("fff2a8"))
		var tween := label.create_tween()
		tween.tween_interval(0.5)
		tween.tween_callback(func() -> void:
			label.add_theme_font_size_override("font_size", BASE_FONT)
			label.add_theme_color_override("font_color", original))


func refresh(loadout: ScoreLoadout) -> void:
	for key in _mult_labels:
		var mult := ScoreTable.mult(key) if loadout == null else loadout.combination_mult(key)
		var label: Label = _mult_labels[key]
		label.text = "x%d" % mult
		label.add_theme_color_override("font_color", Color("ffd54a") if mult > ScoreTable.mult(key) else Color("ff8a7a"))
	_run_label.text = "" if loadout == null else "Run Mult: x%s" % ScoreLoadout._format(loadout.state.ledger_mult())


func _cell(text: String, color: Color) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size", 11)
	label.add_theme_color_override("font_color", color)
	return label
