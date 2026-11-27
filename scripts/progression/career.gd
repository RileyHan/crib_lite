extends Node

# Autoload "Career": owns the account profile (user://profile.json). Loads on startup and saves whenever progress
# changes (at most once per frame) and on exit, so Career Points survive restarts and failed runs.

const PROFILE_PATH := "user://profile.json"

var progression: CareerProgression
var profile_path := PROFILE_PATH
var _dirty := false


func _init() -> void:
	progression = CareerProgression.new()
	progression.load_from(profile_path)
	progression.points_added.connect(func(_amount: int) -> void: _dirty = true)


func _process(_delta: float) -> void:
	flush()


func flush() -> void:
	# Headless runs (tests, tools) never write the player's profile.
	if _dirty and DisplayServer.get_name() != "headless":
		_dirty = false
		progression.save(profile_path)


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST or what == NOTIFICATION_PREDELETE:
		flush()
