@tool
class_name DamageEffect
extends AmountEffect
## Damages units, and can be a critical hit. With a duration it is damage per second
## (poison, burning...), which never crits. The victim's defense reduces both.

## Which defense stat of the victim reduces the damage. It does not depend on Attack Stat.
@export var defense_type: UnitBaseStats.DamageType = UnitBaseStats.DamageType.PHYSICAL

func apply_once(caster: BaseUnit, unit: BaseUnit, amount: float, from_passive: bool,
		credit: UnitBattleStats.Source) -> void:
	caster.hit_unit(unit, amount, _get_physical_part(), credit, not from_passive)

# Ticks do not make the unit flinch, or poison would keep interrupting it.
func tick(unit: BaseUnit, amount: float, credit: UnitBattleStats.Source) -> void:
	unit.take_damage(amount, _get_physical_part(), credit, null, false)

# How much of the damage is physical: all of it or nothing.
func _get_physical_part() -> float:
	return 1.0 if defense_type == UnitBaseStats.DamageType.PHYSICAL else 0.0

func is_harmful() -> bool:
	return true
