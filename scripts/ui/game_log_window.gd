class_name GameLogWindow
extends RefCounted

# Mirrors the game log to a text file and, on Windows desktop builds, opens a console window that follows it.
# Other platforms and headless runs only get the file.

const PATH := "user://game_log.txt"

static var _started := false
static var _window_open := false
static var _tags: RegEx


static func plain_text(line: String) -> String:
	if _tags == null:
		_tags = RegEx.create_from_string("\\[/?[a-z_]+(=[^\\]]*)?\\]")
	return _tags.sub(line, "", true)


static func append(line: String) -> void:
	var file: FileAccess
	if not _started:
		_started = true
		file = FileAccess.open(PATH, FileAccess.WRITE)
	else:
		file = FileAccess.open(PATH, FileAccess.READ_WRITE)
		if file != null:
			file.seek_end()
	if file == null:
		return
	file.store_line(plain_text(line))
	file.close()


static func can_open_window() -> bool:
	return OS.get_name() == "Windows" and DisplayServer.get_name() != "headless"


# Opens the console window once; returns whether one is open.
static func open_window() -> bool:
	if _window_open:
		return true
	if not can_open_window():
		return false
	if not _started:
		append("Skunked game log")
	var path := ProjectSettings.globalize_path(PATH).replace("'", "''")
	var command := "[Console]::OutputEncoding=[Text.Encoding]::UTF8; Get-Content -LiteralPath '%s' -Wait -Tail 300 -Encoding UTF8" % path
	_window_open = OS.create_process("cmd.exe", ["/c", "start", "Skunked Log", "powershell", "-NoLogo", "-NoExit", "-Command", command]) > 0
	return _window_open
