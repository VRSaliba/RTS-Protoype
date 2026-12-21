@tool
@abstract
class_name ControlEffect
extends SkillEffect
## Base of the crowd control effects: they stop a unit from doing something for a while.
## They always need Has Duration on. The unit asks its StatusComponent whether one is on it.

func is_harmful() -> bool:
	return true

# The unit is held the whole time, so there are no ticks.
func get_tick_interval() -> float:
	return 0.0

func _validate_property(property: Dictionary) -> void:
	if property.name in ["tick_interval", "max_stacks"]:
		property.usage = PROPERTY_USAGE_NO_EDITOR
