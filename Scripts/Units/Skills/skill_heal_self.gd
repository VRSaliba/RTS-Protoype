@tool
class_name SkillHealSelf
extends ActiveSkillData
## EXAMPLE active skill: heals every unit it affects. As made it heals the caster
## (AUTO_UNITS + Self), but change the Target Mode in the inspector and the same
## script heals a chosen ally, the closest ally, everyone in an area...

@export var heal_amount: float = 30.0

func _init() -> void:
	target_mode = TargetMode.AUTO_UNITS
	auto_side = AutoSide.SELF

# Only worth using when somebody is hurt.
func can_use(_caster: BaseUnit, targets: Array[BaseUnit]) -> bool:
	for unit in targets:
		if unit.base_stats.current_health_points < unit.base_stats.max_health_points:
			return true
	return false

func execute(_caster: BaseUnit, targets: Array[BaseUnit], _point: Vector3) -> void:
	for unit in targets:
		unit.heal(heal_amount)
