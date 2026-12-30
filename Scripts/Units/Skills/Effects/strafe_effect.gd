@tool
class_name StrafeEffect
extends SkillEffect
## The unit can shoot, move and turn at the same time, as long as its main weapon is a gun or artillery.
## It moves in any direction while it faces its target, and picks targets by itself while it has no
## attack order in reach, like the guns that are not the main weapon (see BaseUnit.is_strafing()).
## Without a duration it lasts for the whole battle.

## What the movement speed is multiplied by from the start of an attack until its cooldown ends.
## 1 = shooting does not slow the unit. It replaces BaseUnit.ATTACKING_SPEED_MULTIPLIER, the one of the
## other units.
@export_range(0.0, 2.0, 0.05, "or_greater", "suffix:x") var speed_multiplier: float = 1.0

func stays_on_unit() -> bool:
	return true

# It is there the whole time, so there are no ticks.
func get_tick_interval() -> float:
	return 0.0

func _validate_property(property: Dictionary) -> void:
	if property.name in ["tick_interval", "max_stacks"]:
		property.usage = PROPERTY_USAGE_NO_EDITOR
