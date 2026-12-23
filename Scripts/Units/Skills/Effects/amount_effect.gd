@tool
@abstract
class_name AmountEffect
extends SkillEffect
## Base of the effects whose strength is a number of health points (damage and healing).
## The three strengths below are added together. With a duration, the result is the strength
## per second.

@export_group("Strength")
## A fixed number.
@export var flat_amount: float = 0.0
## Multiplied by the attack stat chosen in Attack Stat (2.0 = twice that attack).
@export var attack_multiplier: float = 0.0
## Which attack stat of the caster Attack Multiplier uses.
@export var attack_stat: UnitBaseStats.AttackStat = UnitBaseStats.AttackStat.MELEE
## Passive skills triggered by damage only: multiplied by the damage that triggered it
## (0.2 = 20% of it).
@export var event_damage_multiplier: float = 0.0

# Attack Multiplier shared between the ticks, for descriptions.
var attack_multiplier_per_tick: float:
	get:
		return attack_multiplier * tick_interval

func get_amount(caster: BaseUnit, _unit: BaseUnit, event_damage: float) -> float:
	return _get_own_amount(caster.base_stats) + event_damage * event_damage_multiplier

## What the strength comes to for a unit with `stats`, or each tick of it. Only the part that does not
## depend on the target or on the damage that triggered a passive.
func get_result(stats: UnitBaseStats) -> float:
	return _get_own_amount(stats) * (get_tick_interval() if stays_on_unit() else 1.0)

func _get_own_amount(stats: UnitBaseStats) -> float:
	return flat_amount + stats.get_attack(attack_stat) * attack_multiplier
