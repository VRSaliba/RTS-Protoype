extends Node
class_name GameManager

## Root of the main scene. Shows one screen at a time (title screen, level select, Squad Setup, a level...)
## as its child, and swaps it when that screen asks to move on.
## Also opens the pause menu with Esc on every screen but the title screen, and the settings
## screen from the title screen or the pause menu.
## It keeps the player's Squad for as long as the game runs, starting from the saved one, and gives it
## to the level.

const TITLE_SCREEN = preload("uid://bbudprmwigfqp")
const PAUSE_MENU = preload("uid://crt02g2sygat5")
const SETTINGS_MENU = preload("uid://bvk2niv6dcyri")

## The screen where the player picks a level, shown after the title screen.
@export var level_select_scene: PackedScene
## The Squad Setup screen, shown between the level select screen and the battle.
@export var squad_setup_scene: PackedScene
## The tutorial, opened from the title screen. It uses its own squad.
@export var tutorial_scene: PackedScene
## The units, items and skills the player can choose from in Squad Setup.
@export var squad_catalog: SquadCatalog
## How the player's units level up.
@export var leveling_rules: LevelingRules
## The levels the player can pick, in the order they are listed.
@export var levels: Array[PackedScene] = []

## The units the player takes into battle, and what each roster unit carries.
var squad: Squad = Squad.new()
## The level the player picked.
var level_scene: PackedScene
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
	squad.load_from_file(squad_catalog)
	add_child(VfxWarmup.new())
	show_title_screen()


# This node stops while the tree is paused, so it only opens the menu; the menu closes itself.
func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel") and not (current_screen is TitleScreen):
		pause_menu.open()
		get_viewport().set_input_as_handled()


func show_title_screen() -> void:
	var title_screen: TitleScreen = TITLE_SCREEN.instantiate()
	title_screen.play_pressed.connect(show_level_select)
	title_screen.tutorial_pressed.connect(show_tutorial)
	title_screen.settings_pressed.connect(settings_menu.open)
	_change_screen(title_screen)


func show_tutorial() -> void:
	var tutorial: TutorialLevel = tutorial_scene.instantiate()
	tutorial.choose_level_pressed.connect(show_level_select)
	_change_screen(tutorial)


func show_level_select() -> void:
	var level_select: LevelSelect = level_select_scene.instantiate()
	level_select.setup(levels)
	level_select.level_picked.connect(_on_level_picked)
	level_select.back_pressed.connect(show_title_screen)
	_change_screen(level_select)


func _on_level_picked(level: PackedScene) -> void:
	level_scene = level
	show_squad_setup()


func show_squad_setup() -> void:
	# The level is only made to ask what it needs from the squad, and is never added.
	var level: BaseBattleLevel = level_scene.instantiate()
	var squad_size := level.get_squad_size()
	var needs_leader := level.needs_leader()
	level.free()
	var squad_setup: SquadSetup = squad_setup_scene.instantiate()
	squad_setup.setup(squad, squad_catalog, leveling_rules, squad_size, needs_leader)
	squad_setup.start_pressed.connect(start_battle)
	squad_setup.back_pressed.connect(show_level_select)
	squad_setup.reset_confirmed.connect(_on_reset_confirmed)
	_change_screen(squad_setup)


# The screen is made again, so it shows the squad a new game starts with.
func _on_reset_confirmed() -> void:
	squad.reset()
	show_squad_setup()


## Starts the level from the beginning with the current squad. Retry uses it too.
func start_battle() -> void:
	var level: BaseBattleLevel = level_scene.instantiate()
	level.squad = squad.get_battle_units()
	level.leader_index = squad.members.find(squad.get_leader())
	level.battle_won.connect(_on_battle_won.bind(level))
	level.retry_pressed.connect(start_battle)
	level.squad_setup_pressed.connect(show_squad_setup)
	level.choose_level_pressed.connect(show_level_select)
	level.title_screen_pressed.connect(show_title_screen)
	_change_screen(level)


func _on_battle_won(optional_completed: bool, level: BaseBattleLevel) -> void:
	level.experience_gains = squad.give_experience(level.get_kill_experience(leveling_rules),
			optional_completed, squad_catalog.roster, leveling_rules)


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
		# Out of the tree at once: a new battle must not find the units of the old one.
		remove_child(current_screen)
		current_screen.queue_free()
	current_screen = new_screen
	add_child(new_screen)
