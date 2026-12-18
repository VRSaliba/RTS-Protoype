extends Node

## Autoload with the player's settings. They are loaded from FILE_PATH at startup and saved
## when the settings screen closes, so they last between sessions.
## Volumes live in the AudioServer buses themselves; this script only loads and saves them.
## Volumes are linear: 0 is silent, 1 is full volume.

const FILE_PATH: String = "user://settings.cfg"
## The buses the Sound settings control, from default_bus_layout.tres.
const VOLUME_BUSES: Array[StringName] = [&"Master", &"Music", &"SFX"]

## When on, battles start running with the Auto button already on, instead of paused.
var auto_start_battle: bool = false
## Units that act by themselves (any team) only heal units whose health is below this part
## of their maximum (0.7 = 70%).
var auto_heal_threshold: float = 0.7


func _ready() -> void:
	load_settings()


func get_volume(bus_name: StringName) -> float:
	return AudioServer.get_bus_volume_linear(AudioServer.get_bus_index(bus_name))


func set_volume(bus_name: StringName, volume: float) -> void:
	AudioServer.set_bus_volume_linear(AudioServer.get_bus_index(bus_name), volume)


func save_settings() -> void:
	var config := ConfigFile.new()
	for bus_name in VOLUME_BUSES:
		config.set_value("sound", bus_name, get_volume(bus_name))
	config.set_value("auto_ai", "auto_start_battle", auto_start_battle)
	config.set_value("auto_ai", "auto_heal_threshold", auto_heal_threshold)
	var error := config.save(FILE_PATH)
	if error != OK:
		push_error("Could not save settings to %s (error %d)." % [FILE_PATH, error])


func load_settings() -> void:
	var config := ConfigFile.new()
	# No file yet on the first run: keep the defaults.
	if config.load(FILE_PATH) != OK:
		return
	for bus_name in VOLUME_BUSES:
		set_volume(bus_name, config.get_value("sound", bus_name, 1.0))
	auto_start_battle = config.get_value("auto_ai", "auto_start_battle", auto_start_battle)
	auto_heal_threshold = config.get_value("auto_ai", "auto_heal_threshold", auto_heal_threshold)
