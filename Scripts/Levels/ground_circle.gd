@tool
class_name GroundCircle
extends GroundShape
## A see-through circle on the ground, for places in a level: a BattleZone, or where
## reinforcements will appear.

const RING_WIDTH: float = 0.2
const FILL_ALPHA: float = 0.15

func _init() -> void:
	super()
	# Drawn before the other see-through shapes, so they show on top of it.
	_material.render_priority = -1

func set_radius(radius: float) -> void:
	set_circle(radius)

func set_color(color: Color) -> void:
	set_look(Color(color, FILL_ALPHA), color, RING_WIDTH)
