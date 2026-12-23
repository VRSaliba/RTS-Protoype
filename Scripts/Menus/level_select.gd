class_name LevelSelect
extends Control
## The screen where the player picks the level to play: one button per level, with the name of
## the level scene's root node and its victory conditions on it. It only reports what was pressed;
## GameManager decides what to load next.

signal level_picked(level: PackedScene)
signal back_pressed

@onready var level_list: VBoxContainer = %LevelList
@onready var back_button: Button = %BackButton

var _levels: Array[PackedScene] = []


## Call before adding the screen.
func setup(levels: Array[PackedScene]) -> void:
	_levels = levels


func _ready() -> void:
	back_button.pressed.connect(back_pressed.emit)
	for level_scene in _levels:
		# The level is only made to read its conditions, and is never added.
		var level: BaseBattleLevel = level_scene.instantiate()
		var button := Button.new()
		button.text = ("%s\n%s" % [level.name, level.get_objectives_summary()]).strip_edges()
		level.free()
		button.custom_minimum_size.y = 64
		button.add_theme_font_size_override("font_size", 24)
		button.pressed.connect(level_picked.emit.bind(level_scene))
		level_list.add_child(button)
	if level_list.get_child_count() > 0:
		(level_list.get_child(0) as Button).grab_focus()
