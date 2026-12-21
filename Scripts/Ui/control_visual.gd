class_name ControlVisual
extends Node3D
## What a unit shows while a crowd control effect is on it, like the stars of a stun. Every unit
## has one of each (they are in base_unit.tscn), and BaseUnit fits them to the model.
## Build the scene for a body with a radius of 1 meter: it is scaled to the unit.

## Shown while an effect of this kind is on the unit: the script of a ControlEffect.
@export var kind: Script
## How wide it is: 1 = as wide as the unit's body.
@export var width: float = 1.0
## On: it stands on the ground. Off: it circles the top of the unit's body.
@export var on_ground: bool = false
## Moved up by this many meters, or down with a negative number.
@export var height_offset: float = 0.0
## Full turns per second. Negative turns the other way.
@export var turn_speed: float = 0.0

@onready var _unit: BaseUnit = get_parent()

func _ready() -> void:
	hide()

func fit_to_model(model: UnitModel) -> void:
	var half_height := model.height / 2.0
	position.y = (-half_height if on_ground else half_height) + height_offset
	scale = Vector3.ONE * model.radius * width

# In physics steps, like the unit itself, so the engine smooths both the same way.
func _physics_process(delta: float) -> void:
	visible = BaseUnit.is_alive(_unit) and _unit.statuses.has_kind(kind)
	if visible and not _unit.paused:
		rotation.y += TAU * turn_speed * delta
