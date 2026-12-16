extends Node

# Other scripts emit these signals, so Godot would warn that they are unused here.
@warning_ignore_start("unused_signal")

signal camera_moved

signal move_button_pressed
signal attack_button_pressed
signal skill_button_pressed
signal auto_button_toggled(is_on: bool)
signal confirm_target_pressed
signal cancel_action_pressed
signal unit_died(dead_unit: BaseUnit)
