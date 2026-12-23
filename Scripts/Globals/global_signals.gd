extends Node

# Other scripts emit these signals, so Godot would warn that they are unused here.
@warning_ignore_start("unused_signal")

signal attack_button_pressed
signal skill_button_pressed
signal auto_button_toggled(is_on: bool)
signal confirm_target_pressed
signal cancel_action_pressed
signal unit_died(dead_unit: BaseUnit)
## A unit left the battle alive (see AIUnit.escapes_at_goal).
signal unit_escaped(unit: BaseUnit)
## The player pressed the countdown of a wave, to see where it will appear.
signal reinforcements_pressed(reinforcements: Reinforcements)
