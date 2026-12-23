class_name TargetMarker
extends Label3D
## The symbol over a unit that a victory condition is about: an arrow over the level's Target
## Enemy, or a star over the player's leader. The condition adds it to that unit.

## Space between the unit's health bar and the symbol, in meters.
const GAP: float = 1.1

func _init(symbol: String = "▼", color: Color = Color(1.0, 0.75, 0.1)) -> void:
	text = symbol
	modulate = color

func _ready() -> void:
	font_size = 96
	outline_size = 24
	billboard = BaseMaterial3D.BILLBOARD_ENABLED
	# Visible even when something stands between the camera and the unit.
	no_depth_test = true
	position.y = (get_parent() as BaseUnit).health_bar.position.y + GAP

func _process(_delta: float) -> void:
	visible = BaseUnit.is_alive(get_parent())
