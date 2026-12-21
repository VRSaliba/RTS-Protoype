@tool
class_name KnockbackEffect
extends SkillEffect
## Pushes units straight away from the caster, along the ground. The push stops at the edge
## of the walkable ground, so nobody is pushed off the map, up a cliff or down one. While
## pushed, a unit acts as if stunned: it can do nothing, and the attack or skill it was in the
## middle of is lost.
## It happens at once: the Duration group is not used.

## How far each unit is pushed, in meters.
@export_range(0.0, 20.0, 0.1, "or_greater", "suffix:m") var distance: float = 3.0
## How long the push takes, in seconds of battle time. The unit starts fast and slows to a stop.
@export_range(0.05, 3.0, 0.05, "or_greater", "suffix:s") var push_time: float = 0.4

func apply_once(caster: BaseUnit, unit: BaseUnit, _amount: float, _from_passive: bool) -> void:
	var away := unit.global_position - caster.global_position
	away.y = 0.0
	if away.length() < 0.01:
		# Standing on the same spot: push the way the caster faces.
		away = caster.global_transform.basis.z
		away.y = 0.0
	unit.knock_back(away.normalized() * distance, push_time)
	if unit != caster:
		Diplomacy.report_attack(caster.team, unit.team)

func stays_on_unit() -> bool:
	return false

func is_harmful() -> bool:
	return true
