class_name ReinforcementRow
extends Button
## The countdown of a wave of reinforcements, under the battle's objectives. Pressing it moves the
## camera to where they will appear.

## Set it before adding the row.
var reinforcements: Reinforcements


func _ready() -> void:
	for color_name: String in ["font_color", "font_hover_color", "font_pressed_color"]:
		add_theme_color_override(color_name, reinforcements.get_color())
	_process(0.0)


func _process(_delta: float) -> void:
	text = reinforcements.get_text()
