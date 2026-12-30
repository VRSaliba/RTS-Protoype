extends CanvasLayer
class_name SettingsMenu

## Settings screen, opened over the title screen or the pause menu. Changes apply at once and
## are saved to disk (through the Settings autoload) when the screen closes.
## It keeps running while the tree is paused (process_mode ALWAYS), like the pause menu.

signal closed

@onready var back_button: Button = %BackButton
# Which audio bus each volume slider controls.
@onready var volume_sliders: Dictionary[StringName, HSlider] = {
	&"Master": %MasterSlider,
	&"Music": %MusicSlider,
	&"SFX": %SFXSlider,
}
@onready var auto_start_check: CheckButton = %AutoStartCheck
@onready var heal_threshold_slider: HSlider = %HealThresholdSlider
# Its options are in the order of Settings.Preset. The player cannot pick Custom: it only shows
# that the options below match no preset.
@onready var preset_option: OptionButton = %PresetOption
@onready var render_scale_slider: HSlider = %RenderScaleSlider
# Their options are in the order of Settings.Shadows and Settings.Effects.
@onready var shadows_option: OptionButton = %ShadowsOption
@onready var effects_option: OptionButton = %EffectsOption
# The label next to each slider, which shows its value as a percentage.
@onready var percent_labels: Dictionary[HSlider, Label] = {
	%MasterSlider: %MasterPercent,
	%MusicSlider: %MusicPercent,
	%SFXSlider: %SFXPercent,
	%HealThresholdSlider: %HealThresholdPercent,
	%RenderScaleSlider: %RenderScalePercent,
}


func _ready() -> void:
	hide()
	back_button.pressed.connect(close)
	for bus_name in volume_sliders:
		volume_sliders[bus_name].value_changed.connect(
				func(volume: float) -> void: Settings.set_volume(bus_name, volume))
	auto_start_check.toggled.connect(
			func(is_on: bool) -> void: Settings.auto_start_battle = is_on)
	heal_threshold_slider.value_changed.connect(
			func(ratio: float) -> void: Settings.auto_heal_threshold = ratio)
	preset_option.set_item_disabled(Settings.Preset.CUSTOM, true)
	preset_option.item_selected.connect(_on_preset_selected)
	render_scale_slider.value_changed.connect(_on_render_scale_changed)
	shadows_option.item_selected.connect(_on_shadows_selected)
	effects_option.item_selected.connect(_on_effects_selected)
	for slider in percent_labels:
		slider.value_changed.connect(_show_percent.bind(slider))


# Esc closes this screen first, before the pause menu under it sees the key.
func _unhandled_input(event: InputEvent) -> void:
	if visible and event.is_action_pressed("ui_cancel"):
		close()
		get_viewport().set_input_as_handled()


func open() -> void:
	for bus_name in volume_sliders:
		volume_sliders[bus_name].set_value_no_signal(Settings.get_volume(bus_name))
	auto_start_check.set_pressed_no_signal(Settings.auto_start_battle)
	heal_threshold_slider.set_value_no_signal(Settings.auto_heal_threshold)
	_show_graphics()
	for slider in percent_labels:
		_show_percent(slider.value, slider)
	show()
	preset_option.grab_focus()


func close() -> void:
	Settings.save_settings()
	hide()
	closed.emit()


func _on_preset_selected(index: int) -> void:
	Settings.apply_preset(index as Settings.Preset)
	_show_graphics()


func _on_render_scale_changed(part: float) -> void:
	Settings.render_scale = part
	_show_graphics()


func _on_shadows_selected(index: int) -> void:
	Settings.shadows = index as Settings.Shadows
	_show_graphics()


func _on_effects_selected(index: int) -> void:
	Settings.effects = index as Settings.Effects
	_show_graphics()


func _show_graphics() -> void:
	preset_option.select(Settings.get_preset())
	render_scale_slider.set_value_no_signal(Settings.render_scale)
	_show_percent(Settings.render_scale, render_scale_slider)
	shadows_option.select(Settings.shadows)
	effects_option.select(Settings.effects)


func _show_percent(value: float, slider: HSlider) -> void:
	percent_labels[slider].text = "%d%%" % roundi(value * 100.0)
