## Player settings kept between sessions in user://settings.cfg: volumes,
## window mode and whether the first-time tips have been seen.
extends RefCounted

const PATH := "user://settings.cfg"
const WINDOW_MODES := ["Windowed", "Maximized", "Fullscreen"]

var music := 0.8 # 0..1 linear
var sfx := 1.0
var ambience := 0.8
var window_mode := 0 # index into WINDOW_MODES
var tutorial_done := false
## Save slot last used (1..), 0 for none.
var last_slot := 0


func load_file() -> void:
	var cf := ConfigFile.new()
	if cf.load(PATH) != OK:
		return
	music = clampf(float(cf.get_value("audio", "music", music)), 0.0, 1.0)
	sfx = clampf(float(cf.get_value("audio", "sfx", sfx)), 0.0, 1.0)
	ambience = clampf(float(cf.get_value("audio", "ambience", ambience)), 0.0, 1.0)
	window_mode = clampi(int(cf.get_value("display", "window_mode", window_mode)), 0, WINDOW_MODES.size() - 1)
	tutorial_done = bool(cf.get_value("game", "tutorial_done", tutorial_done))
	last_slot = int(cf.get_value("game", "last_slot", last_slot))


func save_file() -> void:
	var cf := ConfigFile.new()
	cf.set_value("audio", "music", music)
	cf.set_value("audio", "sfx", sfx)
	cf.set_value("audio", "ambience", ambience)
	cf.set_value("display", "window_mode", window_mode)
	cf.set_value("game", "tutorial_done", tutorial_done)
	cf.set_value("game", "last_slot", last_slot)
	cf.save(PATH)


func apply_window() -> void:
	if DisplayServer.get_name() == "headless":
		return
	match window_mode:
		1: DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_MAXIMIZED)
		2: DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN)
		_: DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
