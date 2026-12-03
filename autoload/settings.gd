extends Node
## Player settings (fullscreen, UI scale, volumes), saved to user://settings.cfg.
## Separate from game saves: settings survive starting a new adventurer.
## Owns the Music and SFX audio buses, so volumes work before any sound exists.

signal changed

const PATH := "user://settings.cfg"
const UI_SCALE_RANGE := Vector2(0.75, 1.5)
const MUSIC_BUS := "Music"
const SFX_BUS := "SFX"

var fullscreen := false
var ui_scale := 1.0
var master_volume := 0.8
var music_volume := 0.7
var sfx_volume := 0.9


func _ready() -> void:
	for bus: String in [MUSIC_BUS, SFX_BUS]:
		if AudioServer.get_bus_index(bus) < 0:
			AudioServer.add_bus()
			AudioServer.set_bus_name(AudioServer.bus_count - 1, bus)
			AudioServer.set_bus_send(AudioServer.bus_count - 1, "Master")
	var cfg := ConfigFile.new()
	if cfg.load(PATH) == OK:
		fullscreen = bool(cfg.get_value("display", "fullscreen", fullscreen))
		ui_scale = clampf(float(cfg.get_value("display", "ui_scale", ui_scale)), UI_SCALE_RANGE.x, UI_SCALE_RANGE.y)
		master_volume = clampf(float(cfg.get_value("audio", "master_volume", master_volume)), 0.0, 1.0)
		music_volume = clampf(float(cfg.get_value("audio", "music_volume", music_volume)), 0.0, 1.0)
		sfx_volume = clampf(float(cfg.get_value("audio", "sfx_volume", sfx_volume)), 0.0, 1.0)
	apply()


## Negative volumes leave that setting unchanged.
func set_values(p_fullscreen: bool, p_ui_scale: float, p_volume: float, p_music: float = -1.0, p_sfx: float = -1.0) -> void:
	fullscreen = p_fullscreen
	ui_scale = clampf(p_ui_scale, UI_SCALE_RANGE.x, UI_SCALE_RANGE.y)
	master_volume = clampf(p_volume, 0.0, 1.0)
	if p_music >= 0.0:
		music_volume = clampf(p_music, 0.0, 1.0)
	if p_sfx >= 0.0:
		sfx_volume = clampf(p_sfx, 0.0, 1.0)
	apply()
	save()
	changed.emit()


func apply() -> void:
	if DisplayServer.get_name() != "headless":
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN if fullscreen else DisplayServer.WINDOW_MODE_WINDOWED)
	get_tree().root.content_scale_factor = ui_scale
	_set_bus("Master", master_volume)
	_set_bus(MUSIC_BUS, music_volume)
	_set_bus(SFX_BUS, sfx_volume)


func _set_bus(bus: String, volume: float) -> void:
	var i := AudioServer.get_bus_index(bus)
	if i < 0:
		return
	AudioServer.set_bus_volume_db(i, linear_to_db(maxf(volume, 0.0001)))
	AudioServer.set_bus_mute(i, volume <= 0.0)


func save() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("display", "fullscreen", fullscreen)
	cfg.set_value("display", "ui_scale", ui_scale)
	cfg.set_value("audio", "master_volume", master_volume)
	cfg.set_value("audio", "music_volume", music_volume)
	cfg.set_value("audio", "sfx_volume", sfx_volume)
	cfg.save(PATH)
