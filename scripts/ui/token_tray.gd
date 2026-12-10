class_name TokenTray
extends HBoxContainer

# Shows the player's tokens as buttons. It only reports clicks; whoever owns the screen decides what a token does.

signal token_pressed(token: TokenData)

var loadout: ScoreLoadout
# Token kinds that cannot be used right now, with the reason shown as a tooltip.
var blocked: Dictionary = {}


func setup(score_loadout: ScoreLoadout) -> void:
	loadout = score_loadout
	add_theme_constant_override("separation", 6)
	loadout.changed.connect(refresh)
	tree_exiting.connect(func() -> void: loadout.changed.disconnect(refresh))
	refresh()


func set_blocked(reasons: Dictionary) -> void:
	blocked = reasons
	refresh()


func refresh() -> void:
	for child in get_children():
		remove_child(child)
		child.queue_free()
	if loadout == null:
		return
	if loadout.tokens.is_empty():
		var empty := Label.new()
		empty.text = "No tokens"
		add_child(empty)
		return
	for token in loadout.tokens:
		var button := Button.new()
		button.text = token.display_name
		var reason: String = blocked.get(token.kind, "")
		button.tooltip_text = "%s\n%s" % [token.description, reason] if reason != "" else token.description
		button.disabled = reason != ""
		button.pressed.connect(func() -> void: token_pressed.emit(token))
		add_child(button)
