extends Control

@onready var pause_label: Label = $"MarginContainer/VBoxContainer/Pause Label"
@onready var time_label: Label = $"MarginContainer/VBoxContainer2/Time Label"

@onready var attack_button: Button = $"MarginContainer/VBoxContainer/Actions/Margin/HBoxContainer/Attack Button"
@onready var auto_button: Button = $"MarginContainer/VBoxContainer/Actions/Margin/HBoxContainer/Auto Button"
@onready var unit_info_panel: UnitInfoPanel = $"Unit Info Panel"
@onready var skill_button: Button = unit_info_panel.skill_button
@onready var confirm_target_button: Button = $"MarginContainer/VBoxContainer/Confirm Target Button"

# The action button that is switched on (tinted green), or null.
var _active_button: Button
# Whether the selected unit takes orders from the player.
var _can_give_orders: bool = false
# Whether the selected unit has a weapon to attack with.
var _can_attack: bool = false

func _ready() -> void:
	skill_button.pressed.connect(_on_skill_button_pressed)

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

# The order buttons cannot be pressed while Auto is on, or while no unit of the player is
# selected. Attack also needs a unit with a weapon. They ignore the mouse buttons instead of being disabled, because a disabled
# button does not react to the mouse hovering over it.
func _set_active_button(active_button: Button) -> void:
	_active_button = active_button
	var enabled: bool = _can_give_orders and not auto_button.button_pressed
	for button: Button in [attack_button, skill_button]:
		var usable := enabled and (button != attack_button or _can_attack)
		button.button_mask = MOUSE_BUTTON_MASK_LEFT if usable else 0
		if usable:
			_set_button_color(button, Color.GREEN if button == active_button else Color.WHITE)
		else:
			_set_button_color(button, Color.DIM_GRAY)

## Shows everything about the selected unit (null = nobody is selected).
func show_unit(unit: BaseUnit) -> void:
	unit_info_panel.show_unit(unit)
	_can_give_orders = unit is PlayerUnit
	_can_attack = unit != null and unit.main_weapon != null
	reset_buttons_colors()

# Colors the text of the button. The skill button has none, so its whole icon is colored.
func _set_button_color(button: Button, color: Color) -> void:
	if button == skill_button:
		unit_info_panel.active_slot.modulate = color
		return
	for state: StringName in [&"font_color", &"font_hover_color", &"font_pressed_color", &"font_hover_pressed_color"]:
		button.add_theme_color_override(state, color)

# Pressing a button switches it on, pressing it again switches it off.
func _toggle_button(button: Button) -> void:
	_set_active_button(null if button == _active_button else button)

# In the two functions below the button changes first and the signal goes last, so
# the level can still switch the button off or show the confirm button.

func _on_attack_button_pressed() -> void:
	_toggle_button(attack_button)
	GlobalSignals.attack_button_pressed.emit()

func _on_skill_button_pressed() -> void:
	_toggle_button(skill_button)
	GlobalSignals.skill_button_pressed.emit()

func _on_auto_button_toggled(is_on: bool) -> void:
	auto_button.text = "Auto: On" if is_on else "Auto: Off"
	_set_button_color(auto_button, Color.GREEN if is_on else Color.WHITE)
	reset_buttons_colors()
	GlobalSignals.auto_button_toggled.emit(is_on)

func _on_confirm_target_button_pressed() -> void:
	GlobalSignals.confirm_target_pressed.emit()
