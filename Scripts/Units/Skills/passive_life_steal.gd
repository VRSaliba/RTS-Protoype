class_name PassiveLifeSteal
extends PassiveSkillData
## EXAMPLE passive: heals the unit for a part of the damage it deals.

@export_range(0.0, 1.0, 0.01) var steal_fraction: float = 0.2

func on_damage_dealt(unit: BaseUnit, _victim: BaseUnit, amount: int) -> void:
	unit.heal(amount * steal_fraction)
