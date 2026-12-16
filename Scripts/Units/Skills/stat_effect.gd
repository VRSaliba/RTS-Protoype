@tool
class_name StatEffect
extends SkillEffect
## Changes one stat of a unit: a slow, weaker armor, more attack... Without a duration the
## change lasts for the whole battle.

@export_group("Strength")
## Which stat changes. These are the names of the variables in UnitBaseStats.
@export_enum("attack", "defense", "movement_speed", "turn_speed", "attack_cooldown",
		"attack_speed", "attack_range_margin", "max_health_points", "mana_regen",
		"skill_cooldown_reduction") var stat: String = "attack"
## Added to the stat first. Negative numbers lower it.
@export var flat_change: float = 0.0
## Then the stat goes up by this many percent. Negative numbers lower it (-40 = 40% less).
@export_range(-100.0, 200.0, 1.0, "or_greater", "suffix:%") var percent_change: float = 0.0

# A stat change always stays on the unit: StatusComponent undoes it when its time is up.
func stays_on_unit() -> bool:
	return true

# The change is there the whole time, so there are no ticks.
func get_tick_interval() -> float:
	return 0.0

func _validate_property(property: Dictionary) -> void:
	if property.name == "tick_interval":
		property.usage = PROPERTY_USAGE_NO_EDITOR

# A longer attack cooldown is the only higher stat that is bad for the unit.
func is_harmful() -> bool:
	var total := flat_change + percent_change
	return total > 0.0 if stat == "attack_cooldown" else total < 0.0
