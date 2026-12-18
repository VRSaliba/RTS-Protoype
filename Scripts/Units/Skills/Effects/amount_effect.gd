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
## Multiplied by the attack stat chosen in Attack Type (2.0 = twice that attack).
@export var attack_multiplier: float = 0.0
## Which attack stat of the caster Attack Multiplier uses.
@export var attack_type: UnitBaseStats.DamageType = UnitBaseStats.DamageType.PHYSICAL
## Passive skills triggered by damage only: multiplied by the damage that triggered it
## (0.2 = 20% of it).
@export var event_damage_multiplier: float = 0.0

func get_amount(caster: BaseUnit, _unit: BaseUnit, event_damage: float) -> float:
	return flat_amount + caster.base_stats.get_attack(attack_type) * attack_multiplier \
			+ event_damage * event_damage_multiplier
