extends CanvasLayer
class_name PauseMenu

## Menu opened with Esc outside the title screen. It freezes the whole game with Godot's
## tree pause (get_tree().paused), which is separate from the battle pause on Space: closing
## the menu leaves the battle paused or running, as it was before.
## This node keeps running while the tree is paused (process_mode ALWAYS), so its buttons and
## Esc still work.

signal settings_pressed
signal title_screen_pressed

@onready var resume_button: Button = %ResumeButton
@onready var settings_button: Button = %SettingsButton
@onready var title_screen_button: Button = %TitleScreenButton
@onready var exit_button: Button = %ExitButton


func _ready() -> void:
	hide()
	resume_button.pressed.connect(close)
	settings_button.pressed.connect(settings_pressed.emit)
	title_screen_button.pressed.connect(title_screen_pressed.emit)
	exit_button.pressed.connect(get_tree().quit)


# Esc closes the menu again. GameManager opens it, because it knows when the title screen is up.
func _unhandled_input(event: InputEvent) -> void:
	if visible and event.is_action_pressed("ui_cancel"):
		close()
		get_viewport().set_input_as_handled()


func open() -> void:
	get_tree().paused = true
	show()
	resume_button.grab_focus()


func close() -> void:
	hide()
	get_tree().paused = false
