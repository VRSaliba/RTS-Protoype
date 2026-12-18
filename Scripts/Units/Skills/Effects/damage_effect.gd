@tool
class_name DamageEffect
extends AmountEffect
## Damages units, and can be a critical hit. With a duration it is damage per second
## (poison, burning...), which never crits. The victim's defense reduces both.

## Which defense stat of the victim reduces the damage. It does not have to match Attack
## Type.
@export var defense_type: UnitBaseStats.DamageType = UnitBaseStats.DamageType.PHYSICAL

func apply_once(caster: BaseUnit, unit: BaseUnit, amount: float, from_passive: bool) -> void:
	caster.hit_unit(unit, amount, defense_type, not from_passive)

# Ticks do not make the unit flinch, or poison would keep interrupting it.
func tick(unit: BaseUnit, amount: float) -> void:
	unit.take_damage(amount, defense_type, null, false)

func is_harmful() -> bool:
	return true
