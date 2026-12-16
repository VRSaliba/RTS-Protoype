@tool
@abstract
class_name AmountEffect
extends SkillEffect
## Base of the effects whose strength is a number of health points (damage and healing).
## The three strengths below are added together.

@export_group("Strength")
## A fixed number.
@export var flat_amount: float = 0.0
## Multiplied by the caster's attack stat (2.0 = twice its attack).
@export var attack_multiplier: float = 0.0
## Passive skills triggered by damage only: multiplied by the damage that triggered it
## (0.2 = 20% of it).
@export var event_damage_multiplier: float = 0.0

func get_amount(caster: BaseUnit, event_damage: float) -> float:
	return flat_amount + caster.base_stats.attack * attack_multiplier \
			+ event_damage * event_damage_multiplier
