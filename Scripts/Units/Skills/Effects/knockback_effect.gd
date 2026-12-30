@tool
class_name KnockbackEffect
extends SkillEffect
## Pushes units straight away from the caster, along the ground. Units stay on the walkable
## ground, so nobody is pushed off the map, up a cliff or down one. They are
## stunned for the Push Time plus the Extra Stun Time, however far they could be pushed: they can do
## nothing, and the attack or skill they were in the middle of is lost.
## It happens at once: the Duration group is not used.

# The stun put on every pushed unit. Its own duration is not used.
const STUN: StunEffect = preload("res://Resources/Units/Skills/Effects/effect_knockback_stun.tres")

## How far each unit is pushed, in meters.
@export_range(0.0, 20.0, 0.1, "or_greater", "suffix:m") var distance: float = 3.0
## How long the push takes, in seconds of battle time. The unit starts fast and
## slows to a stop.
@export_range(0.05, 3.0, 0.05, "or_greater", "suffix:s") var push_time: float = 0.4
## How long the unit stays stunned after the push, in seconds of battle time.
@export_range(0.0, 3.0, 0.05, "or_greater", "suffix:s") var extra_stun_time: float = 0.3

# How long the unit is stunned in all.
var stun_time: float:
	get:
		return push_time + extra_stun_time

func apply_once(caster: BaseUnit, unit: BaseUnit, _amount: float, _from_passive: bool,
		credit: UnitBattleStats.Source) -> void:
	unit.knock_back(get_push(caster, unit), push_time)
	unit.statuses.add(STUN, 0.0, caster, credit, stun_time)
	if unit != caster:
		Diplomacy.report_attack(caster.team, unit.team)

## How far and to where `unit` would be pushed on open ground, with the caster standing at `from`.
func get_push(caster: BaseUnit, unit: BaseUnit, from: Vector3 = caster.global_position) -> Vector3:
	var away := unit.global_position - from
	away.y = 0.0
	if away.length() < 0.01:
		# Standing on the same spot: push the way the caster faces.
		away = caster.global_transform.basis.z
		away.y = 0.0
	return away.normalized() * distance

## Where on the ground `unit` would end up, with the caster standing at `from`.
func get_end(caster: BaseUnit, unit: BaseUnit, from: Vector3 = caster.global_position) -> Vector3:
	return unit.get_ground_below(unit.global_position + get_push(caster, unit, from))

func stays_on_unit() -> bool:
	return false

func is_harmful() -> bool:
	return true
