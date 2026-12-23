extends Control
class_name TitleScreen

## The first screen of the game. It only reports which button was pressed;
## GameManager decides what to load next.

signal play_pressed
signal tutorial_pressed
signal settings_pressed

@onready var play_button: Button = %PlayButton
@onready var tutorial_button: Button = %TutorialButton
@onready var settings_button: Button = %SettingsButton
@onready var quit_button: Button = %QuitButton


func _ready() -> void:
	play_button.pressed.connect(play_pressed.emit)
	tutorial_button.pressed.connect(tutorial_pressed.emit)
	settings_button.pressed.connect(settings_pressed.emit)
	quit_button.pressed.connect(get_tree().quit)
	play_button.grab_focus()
