class_name ItemBar
extends VBoxContainer

# Thin bar of item art for the player's equipped items: pegs on top, tokens below.
# Markers flash when the loadout reports that item triggered. Hollow markers are free slots.

const RARITY_COLORS := [Color("c8c8c8"), Color("5fd16f"), Color("5c9ee0"), Color("b36ae0"), Color("f0b429")]
const MAX_SLOT_OUTLINES := 12
const PULSE_STAGGER_MS := 180

var _next_pulse_ms := 0

var loadout: ScoreLoadout
var _pegs_box: VBoxContainer
var _tokens_box: VBoxContainer
var _markers: Dictionary = {}


class Marker extends Control:
	var is_square := false
	var color := Color.WHITE
	var filled := true
	var flash := 0.0
	var texture: Texture2D

	func _init(square: bool, marker_color: Color, is_filled: bool, art: Texture2D = null) -> void:
		is_square = square
		color = marker_color
		filled = is_filled
		texture = art
		texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		if art != null:
			custom_minimum_size = art.get_size()
		else:
			custom_minimum_size = Vector2(32, 32) if square else Vector2(32, 64)
		mouse_filter = Control.MOUSE_FILTER_PASS
		# Keep the art at its native size; the bar's width comes from the labels, not the icons.
		size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		size_flags_vertical = Control.SIZE_SHRINK_BEGIN

	func _draw() -> void:
		if not filled:
			draw_rect(Rect2(Vector2(1, 1), size - Vector2(2, 2)), Color(color, 0.45), false, 1.5)
			return
		if texture == null:
			draw_rect(Rect2(Vector2.ZERO, size), color.lerp(Color.WHITE, flash))
			return
		var grow := 8.0 * flash
		var rect := Rect2(Vector2(-grow, -grow), size + Vector2(grow, grow) * 2.0)
		if flash > 0.0:
			draw_rect(rect.grow(3.0), Color(1.0, 0.85, 0.3, 0.8 * flash), false, 2.5)
		draw_texture_rect(texture, rect, false, Color.WHITE.lerp(Color(1.6, 1.6, 1.6), flash))

	func pulse(then_free := false, delay := 0.0) -> void:
		var tween := create_tween()
		if delay > 0.0:
			tween.tween_interval(delay)
		tween.tween_callback(func() -> void:
			flash = 1.0
			queue_redraw())
		tween.tween_method(func(value: float) -> void:
			flash = value
			queue_redraw(), 1.0, 0.0, 0.7).set_ease(Tween.EASE_OUT)
		if then_free:
			tween.tween_callback(queue_free)

func setup(score_loadout: ScoreLoadout) -> void:
	loadout = score_loadout
	custom_minimum_size = Vector2(56, 0)
	add_theme_constant_override("separation", 10)
	_pegs_box = _make_box("PEGS")
	_tokens_box = _make_box("TOKENS")
	loadout.changed.connect(refresh)
	loadout.item_triggered.connect(flash)
	tree_exiting.connect(func() -> void:
		loadout.changed.disconnect(refresh)
		loadout.item_triggered.disconnect(flash))
	refresh()


func _make_box(title: String) -> VBoxContainer:
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 4)
	box.alignment = BoxContainer.ALIGNMENT_BEGIN
	var label := Label.new()
	label.text = title
	label.add_theme_font_size_override("font_size", 11)
	label.add_theme_color_override("font_color", Color("8a8f94"))
	box.add_child(label)
	add_child(box)
	return box


func flash(item_id: String) -> void:
	# Pegs triggering together pulse one after another so each is identifiable.
	var now := Time.get_ticks_msec()
	_next_pulse_ms = maxi(_next_pulse_ms, now)
	var delay := float(_next_pulse_ms - now) / 1000.0
	for item in _markers:
		if item.id == item_id and is_instance_valid(_markers[item]):
			_markers[item].pulse(false, delay)
			_next_pulse_ms += PULSE_STAGGER_MS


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
			var marker := Marker.new(square, _color_for(item), true, ItemIcons.texture_for(item.id))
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
