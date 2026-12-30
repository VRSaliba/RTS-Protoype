@tool
class_name SplashDamageEffect
extends DamageEffect
## Damage that also hits the units around each target. Who It Affects decides for all of them, the
## target included.

@export_group("Area")
## How far from the target it reaches, in meters, between the edges of both bodies.
@export_range(0.0, 20.0, 0.1, "or_greater", "suffix:m") var radius: float = 2.0

func get_affected_units(caster: BaseUnit, targets: Array[BaseUnit]) -> Array[BaseUnit]:
	var hit: Array[BaseUnit] = targets.duplicate()
	for target in targets:
		for unit in SkillTargeting.units_around(target, radius):
			if unit != caster and not hit.has(unit):
				hit.append(unit)
	return super(caster, hit)
