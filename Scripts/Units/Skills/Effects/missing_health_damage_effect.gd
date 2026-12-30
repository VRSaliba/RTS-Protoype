@tool
class_name MissingHealthDamageEffect
extends DamageEffect
## Damage that grows with the health the victim has already lost. It is added to the strengths of a
## normal DamageEffect.

## Multiplied by the health the victim is missing (0.1 = 10% of it). Nothing at full health.
@export var missing_health_multiplier: float = 0.1

func get_amount(caster: BaseUnit, unit: BaseUnit, event_damage: float) -> float:
	var missing := unit.base_stats.max_health_points - unit.base_stats.current_health_points
	return super(caster, unit, event_damage) + missing * missing_health_multiplier
