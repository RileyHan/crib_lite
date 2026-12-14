class_name ItemIcons
extends RefCounted

# Item art lives in res://assets/items/<ITEM-ID>.png (pegs 32x64, relics 48x48, tokens 32x32).

const DIR := "res://assets/items/"

static var _cache: Dictionary = {}


static func texture_for(item_id: String) -> Texture2D:
	if _cache.has(item_id):
		return _cache[item_id]
	var path := "%s%s.png" % [DIR, item_id]
	var texture: Texture2D = load(path) if ResourceLoader.exists(path) else null
	_cache[item_id] = texture
	return texture


# Makes a pixel-art icon control for an item, or null when there is no art for it.
static func make_rect(item_id: String, scale_factor: float = 1.0) -> TextureRect:
	var texture := texture_for(item_id)
	if texture == null:
		return null
	var rect := TextureRect.new()
	rect.texture = texture
	rect.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	rect.stretch_mode = TextureRect.STRETCH_SCALE
	rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	rect.custom_minimum_size = texture.get_size() * scale_factor
	rect.mouse_filter = Control.MOUSE_FILTER_PASS
	return rect


# Puts the item's art on a button; the icon stays at its native size.
static func apply_to_button(button: Button, item_id: String) -> void:
	var texture := texture_for(item_id)
	if texture == null:
		return
	button.icon = texture
	button.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	button.icon_alignment = HORIZONTAL_ALIGNMENT_LEFT
