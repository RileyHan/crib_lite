class_name PegInventory
extends AcceptDialog

# Peg inventory: owned and equipped standard pegs, the seven-space Capacity Track with lifetime progress, and the
# over-capacity prompt. Removing a capacity peg can leave too many standard pegs equipped; the player must unequip
# the excess (pegs go back to inventory, never deleted) before the dialog can be closed.

var run: RunState
var _body: VBoxContainer


static func open(parent: Node, run_state: RunState) -> PegInventory:
	var dialog := PegInventory.new()
	dialog.run = run_state
	parent.add_child(dialog)
	dialog.popup_centered(Vector2i(760, 640))
	return dialog


func _ready() -> void:
	title = "Pegs"
	exclusive = true
	dialog_hide_on_ok = false
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(720, 520)
	_body = VBoxContainer.new()
	_body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_body.add_theme_constant_override("separation", 6)
	scroll.add_child(_body)
	add_child(scroll)
	confirmed.connect(_try_close)
	canceled.connect(_try_close)
	close_requested.connect(_try_close)
	_refresh()


func _try_close() -> void:
	if _excess() > 0:
		_refresh()
		return
	queue_free()


func _excess() -> int:
	return run.loadout.excess_pegs() if run != null and run.loadout != null else 0


func _refresh() -> void:
	for child in _body.get_children():
		child.queue_free()
	var loadout := run.loadout
	var track := run.capacity_track()
	if loadout == null or track == null:
		_label("No peg inventory in this mode.")
		return
	get_ok_button().disabled = _excess() > 0
	if _excess() > 0:
		var warning := _label("Over capacity! Unequip %d standard peg(s) to continue. Unequipped pegs stay in your inventory." % _excess())
		warning.add_theme_color_override("font_color", Color("ff5a4a"))
	_label(ProgressionView.capacity_summary(track, loadout.pegs.size()))
	_header("Equipped standard pegs")
	if loadout.pegs.is_empty():
		_label("  (none)")
	for peg in loadout.pegs:
		_peg_row(peg, "Unequip", func() -> void: _act(loadout.unequip_peg(peg.id)))
	_header("Owned pegs (not equipped)")
	var any := false
	for peg in loadout.stash:
		if ScoreLoadout.is_capacity_peg(peg.id):
			continue
		any = true
		var button_text := "Equip" if loadout.free_slots() > 0 else "No free slot"
		var row := _peg_row(peg, button_text, func() -> void: _act(loadout.equip_peg(peg.id)))
		row.disabled = loadout.free_slots() == 0
	if not any:
		_label("  (none)")
	_header("Capacity Track (does not use standard slots)")
	for row in ProgressionView.capacity_rows(track):
		_capacity_row(row, track, loadout)


func _capacity_row(row: Dictionary, track: CapacityTrack, loadout: ScoreLoadout) -> void:
	var line := HBoxContainer.new()
	var text := Label.new()
	text.text = "%s  %s  [%s]  %s" % [row["slot"], row["name"], row["status"], row["progress_text"]]
	text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	line.add_child(text)
	var button := Button.new()
	if row["equipped"]:
		button.text = "Unequip"
		button.pressed.connect(func() -> void: _act(track.unequip(row["slot"])))
	else:
		button.text = "Equip"
		button.disabled = not loadout.owns_peg(row["peg_id"])
		button.pressed.connect(func() -> void: _act(track.equip(row["slot"], row["peg_id"])))
	line.add_child(button)
	_body.add_child(line)


func _peg_row(peg: PegData, button_text: String, callback: Callable) -> Button:
	var line := HBoxContainer.new()
	var text := Label.new()
	text.text = "%s [%s]  -  %s" % [peg.display_name, ProgressionView.rarity_name(peg.id), peg.description]
	text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	line.add_child(text)
	var button := Button.new()
	button.text = button_text
	button.pressed.connect(callback)
	line.add_child(button)
	_body.add_child(line)
	return button


func _act(_ok: bool) -> void:
	_refresh()


func _header(text: String) -> void:
	var label := _label(text)
	label.add_theme_font_size_override("font_size", 18)
	label.add_theme_color_override("font_color", Color("ffd54a"))


func _label(text: String) -> Label:
	var label := Label.new()
	label.text = text
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_body.add_child(label)
	return label
