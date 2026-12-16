class_name CardUI
extends PanelContainer

const CARD_SIZE := Vector2(88, 124)
const MAX_BADGES := 3
const BACK_SHEET: Texture2D = preload("res://assets/cards/Card_Back-88x124.png")
const SUIT_SHEETS: Array[Texture2D] = [
	preload("res://assets/cards/Clubs-88x124.png"),
	preload("res://assets/cards/Diamonds-88x124.png"),
	preload("res://assets/cards/Hearts-88x124.png"),
	preload("res://assets/cards/Spades-88x124.png"),
]
static var _atlas_cache := {}

var art: TextureRect
var card_data: PlayingCard
var face_down := false
var selected := false
var compact := false
var _badge_box: VBoxContainer

signal card_clicked(card_ui: CardUI)


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	_refresh()


func set_compact(value: bool) -> void:
	compact = value
	custom_minimum_size = Vector2(56, 76) if compact else Vector2(96, 132)
	_refresh()


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		card_clicked.emit(self)


func set_selected(value: bool) -> void:
	selected = value
	modulate = Color(1.0, 0.95, 0.5) if selected else Color.WHITE


# Brief grow-and-glow used to show which cards made a scoring combination.
func pulse() -> void:
	pivot_offset = size / 2.0
	z_index = 10
	scale = Vector2(1.2, 1.2)
	modulate = Color(1.7, 1.5, 0.7)
	var tween := create_tween().set_parallel(true)
	tween.tween_property(self, "scale", Vector2.ONE, 0.55).set_ease(Tween.EASE_OUT)
	tween.tween_property(self, "modulate", Color.WHITE, 0.55)
	tween.chain().tween_callback(func() -> void: z_index = 0)


func set_card(value: PlayingCard) -> void:
	if card_data != null and card_data.modified.is_connected(_refresh):
		card_data.modified.disconnect(_refresh)
	card_data = value
	if card_data != null:
		card_data.modified.connect(_refresh)
	_refresh()


func set_face_down(value: bool) -> void:
	face_down = value
	_refresh()


func _ensure_art() -> TextureRect:
	if art == null:
		art = TextureRect.new()
		art.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		art.stretch_mode = TextureRect.STRETCH_SCALE
		art.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		art.mouse_filter = Control.MOUSE_FILTER_IGNORE
		art.set_anchors_preset(Control.PRESET_FULL_RECT)
		add_child(art)
	return art


func _card_texture() -> Texture2D:
	if face_down or card_data == null:
		return _atlas(BACK_SHEET, 0, 0)
	var index := card_data.rank - 1
	return _atlas(SUIT_SHEETS[card_data.suit], index % 5, index / 5)


func _atlas(sheet: Texture2D, col: int, row: int) -> AtlasTexture:
	var key := "%s:%d:%d" % [sheet.resource_path, col, row]
	if not _atlas_cache.has(key):
		var tex := AtlasTexture.new()
		tex.atlas = sheet
		tex.region = Rect2(col * CARD_SIZE.x, row * CARD_SIZE.y, CARD_SIZE.x, CARD_SIZE.y)
		_atlas_cache[key] = tex
	return _atlas_cache[key]


func _refresh() -> void:
	if not is_node_ready():
		return
	var empty := StyleBoxEmpty.new()
	add_theme_stylebox_override("panel", empty)
	$MarginContainer.visible = false
	_ensure_art().texture = _card_texture()

	_refresh_badges()


func _refresh_badges() -> void:
	if _badge_box == null:
		_badge_box = VBoxContainer.new()
		_badge_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_badge_box.add_theme_constant_override("separation", 1)
		_badge_box.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
		_badge_box.grow_vertical = Control.GROW_DIRECTION_BEGIN
		_badge_box.position = Vector2(2, -2)
		add_child(_badge_box)
	for child in _badge_box.get_children():
		_badge_box.remove_child(child)
		child.queue_free()
	var badges: Array[Dictionary] = []
	if not face_down:
		badges = CardBadges.for_card(card_data)
	tooltip_text = CardBadges.tooltip(badges)
	var shown := mini(badges.size(), MAX_BADGES)
	for i in range(shown):
		_badge_box.add_child(_badge_label(badges[i]["text"], badges[i]["color"]))
	if badges.size() > shown:
		_badge_box.add_child(_badge_label("+%d more" % (badges.size() - shown), Color.WHITE))


func _badge_label(text: String, color: Color) -> Label:
	var label := Label.new()
	label.text = text
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_size_override("font_size", 9 if compact else 11)
	label.add_theme_color_override("font_color", color)
	label.add_theme_color_override("font_outline_color", Color.BLACK)
	label.add_theme_constant_override("outline_size", 4)
	var back := StyleBoxFlat.new()
	back.bg_color = Color(0, 0, 0, 0.65)
	back.set_corner_radius_all(3)
	back.content_margin_left = 3
	back.content_margin_right = 3
	back.content_margin_top = 0
	back.content_margin_bottom = 0
	label.add_theme_stylebox_override("normal", back)
	return label
