@tool
class_name DamageDealtEffect
extends SkillEffect
## Changes how much damage the unit deals with its weapons, skills and passives. Damage over time
## does not change.
## Without a duration it lasts for the whole battle.

## How much more damage it deals. Below 0 it deals less: -25 = 25% less damage.
@export_range(-100.0, 300.0, 1.0, "or_greater", "suffix:%") var percent: float = -25.0

func is_harmful() -> bool:
	return percent < 0.0

# A change always stays on the unit: it ends when its time is up.
func stays_on_unit() -> bool:
	return true

# The change is there the whole time, so there are no ticks.
func get_tick_interval() -> float:
	return 0.0

func _validate_property(property: Dictionary) -> void:
	if property.name == "tick_interval":
		property.usage = PROPERTY_USAGE_NO_EDITOR
