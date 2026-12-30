extends Node

## Autoload with the player's settings. They are loaded from FILE_PATH at startup and saved
## when the settings screen closes, so they last between sessions.
## Volumes live in the AudioServer buses themselves; this script only loads and saves them.
## Volumes are linear: 0 is silent, 1 is full volume.

## Sent when a graphics setting changes, for the scenes that have to follow it.
signal graphics_changed

## How detailed the shadows and the visual effects are.
enum Shadows { OFF, LOW, HIGH }
enum Effects { LOW, MEDIUM, HIGH }
## Sets all the graphics settings at once. CUSTOM means they match none of the PRESETS.
enum Preset { LOW, MEDIUM, HIGH, CUSTOM }

const FILE_PATH: String = "user://settings.cfg"
## The buses the Sound settings control, from default_bus_layout.tres.
const VOLUME_BUSES: Array[StringName] = [&"Master", &"Music", &"SFX"]
## The part of an effect's particles that is shown, by effects quality.
const PARTICLE_SHARE: Dictionary[Effects, float] = {
	Effects.LOW: 0.35,
	Effects.MEDIUM: 0.65,
	Effects.HIGH: 1.0,
}
## The render scale, shadows and effects of each preset, in that order.
const PRESETS: Dictionary[Preset, Array] = {
	Preset.LOW: [0.5, Shadows.OFF, Effects.LOW],
	Preset.MEDIUM: [0.75, Shadows.LOW, Effects.MEDIUM],
	Preset.HIGH: [1.0, Shadows.HIGH, Effects.HIGH],
}
## Width of the shadow texture, in pixels. High is Godot's default.
const LOW_SHADOW_SIZE: int = 2048
const HIGH_SHADOW_SIZE: int = 4096

## When on, battles start running with the Auto button already on, instead of paused.
var auto_start_battle: bool = false
## Units that act by themselves (any team) only heal units whose health is below this part
## of their maximum (0.7 = 70%).
var auto_heal_threshold: float = 0.7
## The resolution of the 3D image, as a part of the screen's (0.5 = half the width and height).
## The UI is always sharp.
var render_scale: float = 1.0:
	set(value):
		render_scale = value
		_apply_render_scale()
## The level switches the shadows of its lights off (see BaseBattleLevel).
var shadows: Shadows = Shadows.HIGH:
	set(value):
		shadows = value
		_apply_shadows()
		graphics_changed.emit()
## Used by every effect that starts from then on.
var effects: Effects = Effects.HIGH


func _ready() -> void:
	load_settings()


func get_volume(bus_name: StringName) -> float:
	return AudioServer.get_bus_volume_linear(AudioServer.get_bus_index(bus_name))


func set_volume(bus_name: StringName, volume: float) -> void:
	AudioServer.set_bus_volume_linear(AudioServer.get_bus_index(bus_name), volume)


## How many particles to show for an effect made with `amount` of them. Never less than one.
func get_particle_amount(amount: int) -> int:
	return maxi(roundi(amount * PARTICLE_SHARE[effects]), 1)


func apply_preset(preset: Preset) -> void:
	var values := PRESETS[preset]
	render_scale = values[0]
	shadows = values[1]
	effects = values[2]


## The preset the graphics settings match now. It is worked out from them, so it is not saved.
func get_preset() -> Preset:
	for preset in PRESETS:
		var values := PRESETS[preset]
		if is_equal_approx(render_scale, values[0]) and shadows == values[1] and effects == values[2]:
			return preset
	return Preset.CUSTOM


func _apply_render_scale() -> void:
	var window := get_tree().root
	# FSR sharpens an image that is made bigger. At full size there is nothing to sharpen.
	window.scaling_3d_mode = Viewport.SCALING_3D_MODE_FSR if render_scale < 1.0 \
			else Viewport.SCALING_3D_MODE_BILINEAR
	window.scaling_3d_scale = render_scale


func _apply_shadows() -> void:
	var is_high := shadows == Shadows.HIGH
	RenderingServer.directional_shadow_atlas_set_size(HIGH_SHADOW_SIZE if is_high else LOW_SHADOW_SIZE, true)
	RenderingServer.directional_soft_shadow_filter_set_quality(
			RenderingServer.SHADOW_QUALITY_SOFT_LOW if is_high else RenderingServer.SHADOW_QUALITY_HARD)


func save_settings() -> void:
	var config := ConfigFile.new()
	for bus_name in VOLUME_BUSES:
		config.set_value("sound", bus_name, get_volume(bus_name))
	config.set_value("auto_ai", "auto_start_battle", auto_start_battle)
	config.set_value("auto_ai", "auto_heal_threshold", auto_heal_threshold)
	config.set_value("graphics", "render_scale", render_scale)
	config.set_value("graphics", "shadows", shadows)
	config.set_value("graphics", "effects", effects)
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
	render_scale = config.get_value("graphics", "render_scale", render_scale)
	shadows = config.get_value("graphics", "shadows", shadows)
	effects = config.get_value("graphics", "effects", effects)
