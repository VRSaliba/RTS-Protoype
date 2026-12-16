extends Control

@onready var pause_label: Label = $"MarginContainer/VBoxContainer/Pause Label"
@onready var time_label: Label = $"MarginContainer/VBoxContainer2/Time Label"

@onready var move_button: Button = $"MarginContainer/VBoxContainer/HBoxContainer/Move Button"
@onready var attack_button: Button = $"MarginContainer/VBoxContainer/HBoxContainer/Attack Button"
@onready var skill_button: Button = $"MarginContainer/VBoxContainer/HBoxContainer/Skill Button"
@onready var auto_button: Button = $"MarginContainer/VBoxContainer/HBoxContainer/Auto Button"
@onready var confirm_target_button: Button = $"MarginContainer/VBoxContainer/Confirm Target Button"

# The action button that is switched on (shown in green), or null.
var _active_button: Button

func update_time_label(new_text: String) -> void:
	time_label.text = new_text

func show_pause_label() -> void:
	pause_label.show()

func hide_pause_label() -> void:
	pause_label.hide()

func update_pause_label(new_text: String) -> void:
	pause_label.text = new_text

func reset_buttons_colors() -> void:
	_set_active_button(null)

func _set_active_button(active_button: Button) -> void:
	_active_button = active_button
	for button: Button in [move_button, attack_button, skill_button]:
		if auto_button.button_pressed:
			_set_button_color(button, Color.DIM_GRAY)
		else:
			_set_button_color(button, Color.GREEN if button == active_button else Color.WHITE)

func _set_button_color(button: Button, color: Color) -> void:
	for state: StringName in [&"font_color", &"font_hover_color", &"font_pressed_color", &"font_hover_pressed_color"]:
		button.add_theme_color_override(state, color)

# Pressing a button switches it on, pressing it again switches it off.
func _toggle_button(button: Button) -> void:
	_set_active_button(null if button == _active_button else button)

# In the three functions below the button changes first and the signal goes last, so
# the level can still switch the button off or show the confirm button.

func _on_move_button_pressed() -> void:
	_toggle_button(move_button)
	GlobalSignals.move_button_pressed.emit()

func _on_attack_button_pressed() -> void:
	_toggle_button(attack_button)
	GlobalSignals.attack_button_pressed.emit()

func _on_skill_button_pressed() -> void:
	_toggle_button(skill_button)
	GlobalSignals.skill_button_pressed.emit()

# While Auto is on, the player gives no orders, so the other buttons cannot be pressed.
# They ignore the mouse buttons instead of being disabled, because a disabled button does
# not react to the mouse hovering over it.
func _on_auto_button_toggled(is_on: bool) -> void:
	auto_button.text = "Auto: On" if is_on else "Auto: Off"
	_set_button_color(auto_button, Color.GREEN if is_on else Color.WHITE)
	for button: Button in [move_button, attack_button, skill_button]:
		button.button_mask = 0 if is_on else MOUSE_BUTTON_MASK_LEFT
	reset_buttons_colors()
	GlobalSignals.auto_button_toggled.emit(is_on)

func _on_confirm_target_button_pressed() -> void:
	GlobalSignals.confirm_target_pressed.emit()
