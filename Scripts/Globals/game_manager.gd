extends Node
class_name GameManager

## Root of the main scene. Shows one screen at a time (title screen, a level...)
## as its child, and swaps it when that screen asks to move on.
## Also opens the pause menu with Esc on every screen but the title screen, and the settings
## screen from the title screen or the pause menu.

const TITLE_SCREEN = preload("uid://bbudprmwigfqp")
const PAUSE_MENU = preload("uid://crt02g2sygat5")
const SETTINGS_MENU = preload("uid://bvk2niv6dcyri")
const LEVEL_1 = preload("uid://b63f3b4bu2vdi")

var current_screen: Node
var pause_menu: PauseMenu
var settings_menu: SettingsMenu


func _ready() -> void:
	pause_menu = PAUSE_MENU.instantiate()
	pause_menu.settings_pressed.connect(_on_pause_menu_settings_pressed)
	pause_menu.title_screen_pressed.connect(_on_pause_menu_title_screen_pressed)
	add_child(pause_menu)
	# Added after the pause menu so it gets Esc first.
	settings_menu = SETTINGS_MENU.instantiate()
	settings_menu.closed.connect(_on_settings_menu_closed)
	add_child(settings_menu)
	show_title_screen()


# This node stops while the tree is paused, so it only opens the menu; the menu closes itself.
func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel") and not (current_screen is TitleScreen):
		pause_menu.open()
		get_viewport().set_input_as_handled()


func show_title_screen() -> void:
	var title_screen: TitleScreen = TITLE_SCREEN.instantiate()
	title_screen.play_pressed.connect(_on_play_pressed)
	title_screen.settings_pressed.connect(settings_menu.open)
	_change_screen(title_screen)


func _on_play_pressed() -> void:
	_change_screen(LEVEL_1.instantiate())


# The pause menu hides while the settings screen is open, so their dark backgrounds don't stack.
func _on_pause_menu_settings_pressed() -> void:
	pause_menu.hide()
	settings_menu.open()


# The tree is only paused when the settings screen came from the pause menu.
func _on_settings_menu_closed() -> void:
	if get_tree().paused:
		pause_menu.open()


func _on_pause_menu_title_screen_pressed() -> void:
	pause_menu.close()
	show_title_screen()


func _change_screen(new_screen: Node) -> void:
	if current_screen != null:
		current_screen.queue_free()
	current_screen = new_screen
	add_child(new_screen)
