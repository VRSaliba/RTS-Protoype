@tool
class_name StatAuraEffect
extends StatEffect
## Changes the stats of the units around the caster, whoever the skill targets. Meant for passives that
## happen every few seconds: with a duration a bit longer than their interval, it stays on whoever is
## inside and ends soon after they leave. Tick Affects Allies for the allies inside, and Affects Caster
## for the caster itself.

@export_group("Area")
## How far from the caster it reaches, in meters, between the edges of both bodies.
@export_range(0.0, 20.0, 0.5, "or_greater", "suffix:m") var radius: float = 6.0

func get_affected_units(caster: BaseUnit, _targets: Array[BaseUnit]) -> Array[BaseUnit]:
	return super(caster, SkillTargeting.units_around(caster, radius))
