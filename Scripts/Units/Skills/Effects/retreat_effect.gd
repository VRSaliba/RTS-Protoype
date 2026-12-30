@tool
class_name RetreatEffect
extends SkillEffect
## Carries the caster backward, away from where it faces, along the ground. It keeps facing the
## same way. Tick only Affects Caster: it moves the caster, never the targets. Like a push, it
## stops at the edge of the ground the caster can move on (see KnockbackEffect).
## It happens at once: the Duration group is not used.

## How far the caster moves, in meters.
@export_range(0.0, 20.0, 0.1, "or_greater", "suffix:m") var distance: float = 4.0
## How long the move takes, in seconds of battle time. It starts fast and slows to a stop.
@export_range(0.05, 3.0, 0.05, "or_greater", "suffix:s") var move_time: float = 0.4

func apply_once(caster: BaseUnit, unit: BaseUnit, _amount: float, _from_passive: bool,
		_credit: UnitBattleStats.Source) -> void:
	if unit != caster or caster.is_rooted() or caster.is_stunned():
		return
	var backward := -caster.global_transform.basis.z
	backward.y = 0.0
	if backward.length() < 0.01:
		return
	caster.push_along_ground(backward.normalized() * distance, move_time)

func stays_on_unit() -> bool:
	return false
