@tool
class_name HealAuraEffect
extends HealEffect
## Heals the units around the caster, whoever the skill targets. It also works in passives without a
## target, like the ones that happen every few seconds. Tick Affects Allies for the allies inside,
## and Affects Caster for the caster itself.

@export_group("Area")
## How far from the caster it reaches, in meters, between the edges of both bodies.
@export_range(0.0, 20.0, 0.5, "or_greater", "suffix:m") var radius: float = 6.0

func get_affected_units(caster: BaseUnit, _targets: Array[BaseUnit]) -> Array[BaseUnit]:
	return super(caster, SkillTargeting.units_around(caster, radius))

# It heals a little very often, so each unit shows one running total.
func apply_once(caster: BaseUnit, unit: BaseUnit, amount: float, from_passive: bool,
		credit: UnitBattleStats.Source) -> void:
	unit.number_source = self
	super(caster, unit, amount, from_passive, credit)
	unit.number_source = null
