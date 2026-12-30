@tool
class_name MaxHealthDamageEffect
extends DamageEffect
## Damage that grows with the maximum health of the victim, so it is best against units with a lot of
## it. It is added to the strengths of a normal DamageEffect.

## Multiplied by the maximum health of the victim (0.03 = 3% of it).
@export var max_health_multiplier: float = 0.03

func get_amount(caster: BaseUnit, unit: BaseUnit, event_damage: float) -> float:
	return super(caster, unit, event_damage) + unit.base_stats.max_health_points * max_health_multiplier
