class_name ItemBar
extends VBoxContainer

# Thin bar of markers for the player's equipped items: a dot per peg on top, a square per token below.
# Markers flash when the loadout reports that item triggered. Hollow markers are free slots.

const RARITY_COLORS := [Color("c8c8c8"), Color("5fd16f"), Color("5c9ee0"), Color("b36ae0"), Color("f0b429")]
const MARKER_SIZE := 14.0
const MAX_SLOT_OUTLINES := 12

var loadout: ScoreLoadout
var _pegs_box: VBoxContainer
var _tokens_box: VBoxContainer
var _markers: Dictionary = {}


class Marker extends Control:
	var is_square := false
	var color := Color.WHITE
	var filled := true
	var flash := 0.0

	func _init(square: bool, marker_color: Color, is_filled: bool) -> void:
		is_square = square
		color = marker_color
		filled = is_filled
		custom_minimum_size = Vector2(ItemBar.MARKER_SIZE + 4, ItemBar.MARKER_SIZE + 4)
		mouse_filter = Control.MOUSE_FILTER_PASS

	func _draw() -> void:
		var center := size / 2.0
		var half := ItemBar.MARKER_SIZE / 2.0 * (1.0 + 0.5 * flash)
		var draw_color := color.lerp(Color.WHITE, flash)
		if not filled:
			draw_color.a = 0.45
		if is_square:
			var rect := Rect2(center - Vector2(half, half), Vector2(half, half) * 2.0)
			if filled:
				draw_rect(rect, draw_color)
			else:
				draw_rect(rect, draw_color, false, 1.5)
		elif filled:
			draw_circle(center, half, draw_color)
		else:
			draw_arc(center, half, 0.0, TAU, 24, draw_color, 1.5)

	func pulse(then_free := false) -> void:
		flash = 1.0
		queue_redraw()
		var tween := create_tween()
		tween.tween_method(func(value: float) -> void:
			flash = value
			queue_redraw(), 1.0, 0.0, 0.5)
		if then_free:
			tween.tween_callback(queue_free)


func setup(score_loadout: ScoreLoadout) -> void:
	loadout = score_loadout
	custom_minimum_size = Vector2(26, 0)
	add_theme_constant_override("separation", 10)
	_pegs_box = _make_box()
	_tokens_box = _make_box()
	loadout.changed.connect(refresh)
	loadout.item_triggered.connect(flash)
	tree_exiting.connect(func() -> void:
		loadout.changed.disconnect(refresh)
		loadout.item_triggered.disconnect(flash))
	refresh()


func _make_box() -> VBoxContainer:
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 4)
	box.alignment = BoxContainer.ALIGNMENT_BEGIN
	add_child(box)
	return box


func flash(item_id: String) -> void:
	for item in _markers:
		if item.id == item_id and is_instance_valid(_markers[item]):
			_markers[item].pulse()


func refresh() -> void:
	if loadout == null:
		return
	var owned := {}
	for item in loadout.pegs:
		owned[item] = true
	for item in loadout.tokens:
		owned[item] = true
	# An item that just left (a used token) plays its flash before disappearing.
	for item in _markers.keys():
		if not owned.has(item):
			var marker: Marker = _markers[item]
			if is_instance_valid(marker):
				marker.pulse(true)
			_markers.erase(item)
	_rebuild_slots(_pegs_box, loadout.pegs, loadout.slot_capacity(), false)
	_rebuild_slots(_tokens_box, loadout.tokens, loadout.tokens.size() + loadout.token_slots_free(), true)


func _rebuild_slots(box: VBoxContainer, items: Array, capacity: int, square: bool) -> void:
	for child in box.get_children():
		if child.has_meta("slot"):
			box.remove_child(child)
			child.queue_free()
	for item in items:
		if not _markers.has(item) or not is_instance_valid(_markers[item]):
			var marker := Marker.new(square, _color_for(item), true)
			marker.tooltip_text = "%s\n%s" % [item.display_name, item.description]
			box.add_child(marker)
			_markers[item] = marker
	var empty := (capacity if capacity <= MAX_SLOT_OUTLINES else items.size()) - items.size()
	for i in range(maxi(empty, 0)):
		var slot := Marker.new(square, Color("8a8f94"), false)
		slot.set_meta("slot", true)
		slot.tooltip_text = "Empty token slot" if square else "Empty peg slot"
		box.add_child(slot)


func _color_for(item: Resource) -> Color:
	return RARITY_COLORS[clampi(int(item.rarity), 0, RARITY_COLORS.size() - 1)]
