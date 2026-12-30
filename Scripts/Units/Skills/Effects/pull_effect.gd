@tool
class_name PullEffect
extends KnockbackEffect
## Drags units straight toward the caster, along the ground. It works like a knockback in everything
## else: they are stunned meanwhile, and never leave the walkable ground. Distance is the longest pull:
## a unit stops when it touches the caster.

func get_push(caster: BaseUnit, unit: BaseUnit, from: Vector3 = caster.global_position) -> Vector3:
	var toward := from - unit.global_position
	toward.y = 0.0
	var gap := toward.length() - caster.get_body_radius() - unit.get_body_radius()
	return toward.normalized() * clampf(gap, 0.0, distance)
