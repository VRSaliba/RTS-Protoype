@tool
class_name CleanseEffect
extends SkillEffect
## Takes everything harmful that enemies and neutrals put on the unit off it: debuffs, crowd control and
## damage over time. What comes from its own side, its items or the terrain stays.
## It happens at once: the Duration group is not used.

func apply_once(_caster: BaseUnit, unit: BaseUnit, _amount: float, _from_passive: bool,
		_credit: UnitBattleStats.Source) -> void:
	unit.statuses.cleanse()

func is_useful_for(unit: BaseUnit) -> bool:
	return unit.statuses.can_be_cleansed()

func stays_on_unit() -> bool:
	return false
