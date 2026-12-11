class_name PassiveThickSkin
extends PassiveSkillData
## EXAMPLE passive: more defense for the whole battle.

@export var defense_bonus: int = 3

func on_equipped(unit: BaseUnit) -> void:
	# The unit has its own copy of its stats, so this only affects this unit.
	unit.base_stats.defense += defense_bonus
