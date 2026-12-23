class_name ObjectiveRow
extends VBoxContainer
## One condition in the battle's objectives panel: its text, and a progress bar for the conditions
## that have one. The main condition stands out, an extra one is colored as a danger, and an optional objective
## has its own color.

## Colors of the text and the bar of an extra condition.
@export var extra_text_color: Color = Color(1.0, 0.75, 0.45)
@export var extra_bar_color: Color = Color(1.0, 0.25, 0.2)
@export var extra_font_size: int = 20
## Color of the text of an optional objective.
@export var optional_text_color: Color = Color(0.55, 0.85, 1.0)

@onready var label: Label = $Label
@onready var bar: ProgressBar = $Bar

## Set it before adding the row.
var condition: BattleCondition


func _ready() -> void:
	if condition is ExtraCondition:
		label.add_theme_color_override("font_color", extra_text_color)
		label.add_theme_font_size_override("font_size", extra_font_size)
		var fill := bar.get_theme_stylebox("fill").duplicate() as StyleBoxFlat
		fill.bg_color = extra_bar_color
		bar.add_theme_stylebox_override("fill", fill)
	elif condition is OptionalObjective:
		label.add_theme_color_override("font_color", optional_text_color)
		label.add_theme_font_size_override("font_size", extra_font_size)
	bar.visible = condition.get_progress() >= 0.0
	_process(0.0)


func _process(_delta: float) -> void:
	label.text = condition.get_text()
	bar.value = condition.get_progress()
