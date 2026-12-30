@tool
class_name HealEffect
extends AmountEffect
## Heals units. With a duration it is healing per second.

## Multiplied by the maximum health of the unit being healed (0.1 = 10% of it). Added to the
## other strengths.
@export var target_max_health_multiplier: float = 0.0

@export_group("Missing health bonus")
## Extra healing the lower the target's health is (0.5 = up to 50% more). It increases the
## whole heal, growing evenly from nothing at full health to this value at Max Bonus Health.
## With a duration, the target's health when the effect lands decides the bonus.
@export var max_missing_health_bonus: float = 0.0
## The share of health at which the bonus reaches its maximum (0.3 = at 30% health or less).
@export_range(0.0, 0.95, 0.01) var max_bonus_health: float = 0.3

func get_amount(caster: BaseUnit, unit: BaseUnit, event_damage: float) -> float:
	var amount := super(caster, unit, event_damage) \
			+ unit.base_stats.max_health_points * target_max_health_multiplier
	var health := unit.base_stats.current_health_points / unit.base_stats.max_health_points
	# 0 at full health, 1 at max_bonus_health or below.
	var bonus_share := clampf((1.0 - health) / (1.0 - max_bonus_health), 0.0, 1.0)
	return amount * (1.0 + max_missing_health_bonus * bonus_share)

func apply_once(_caster: BaseUnit, unit: BaseUnit, amount: float, _from_passive: bool,
		credit: UnitBattleStats.Source) -> void:
	unit.heal(amount, credit)

func tick(unit: BaseUnit, amount: float, credit: UnitBattleStats.Source) -> void:
	unit.heal(amount, credit)

# Only worth using on somebody who is hurt.
func is_useful_for(unit: BaseUnit) -> bool:
	return unit.base_stats.current_health_points < unit.base_stats.max_health_points
