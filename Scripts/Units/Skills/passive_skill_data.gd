class_name PassiveSkillData
extends SkillData
## A skill that is always on. It does nothing by itself: the unit calls the
## functions below when the matching thing happens. Override only what you need.
##
## Every unit works with its OWN COPY of its skill, so a passive may keep its own
## variables (for example a stack counter). Set them up in on_equipped().

## Once, when the battle starts. The unit's stats are already its own copy, so
## changing them here (unit.base_stats.defense += 3) affects only this unit.
func on_equipped(_unit: BaseUnit) -> void:
	pass

## Every physics frame, but not while the battle is paused.
func on_tick(_unit: BaseUnit, _delta: float) -> void:
	pass

## The unit damaged someone (a normal attack or a skill). `amount` is the
## attack value sent to the victim, before the victim's defense.
func on_damage_dealt(_unit: BaseUnit, _victim: BaseUnit, _amount: int) -> void:
	pass

## The unit was damaged. `attacker` can be null. `amount` is the damage taken
## after defense.
func on_damage_taken(_unit: BaseUnit, _attacker: BaseUnit, _amount: float) -> void:
	pass

## The unit just died.
func on_death(_unit: BaseUnit) -> void:
	pass
