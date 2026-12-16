@tool
class_name HealEffect
extends AmountEffect
## Heals units. With a duration it is regeneration.

func apply_once(_caster: BaseUnit, unit: BaseUnit, amount: float, _from_passive: bool) -> void:
	unit.heal(amount)

func tick(unit: BaseUnit, amount: float) -> void:
	unit.heal(amount)

# Only worth using on somebody who is hurt.
func is_useful_for(unit: BaseUnit) -> bool:
	return unit.base_stats.current_health_points < unit.base_stats.max_health_points
