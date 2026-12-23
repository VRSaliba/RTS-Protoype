@tool
class_name MarkEffect
extends SkillEffect
## Every unit on the caster's side goes for the unit while this is on it, before anybody else. The
## ones that cannot get to it attack somebody else. The player's units without Auto go for it once,
## unless they are walking somewhere, and then take orders as always.
## It always needs Has Duration on.

func is_harmful() -> bool:
	return true

# The mark is there the whole time, so there are no ticks.
func get_tick_interval() -> float:
	return 0.0

func _validate_property(property: Dictionary) -> void:
	if property.name in ["tick_interval", "max_stacks"]:
		property.usage = PROPERTY_USAGE_NO_EDITOR
