@tool
class_name DamageEffect
extends AmountEffect
## Damages units. With a duration it is damage over time (poison, burning...).
## The victim's defense reduces it, like it does for normal attacks.

func apply_once(caster: BaseUnit, unit: BaseUnit, amount: float, from_passive: bool) -> void:
	caster.hit_unit(unit, amount, not from_passive)

# Ticks do not make the unit flinch, or poison would keep interrupting it.
func tick(unit: BaseUnit, amount: float) -> void:
	unit.take_damage(amount, null, false)

func is_harmful() -> bool:
	return true
