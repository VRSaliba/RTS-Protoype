class_name StatusComponent
extends Node
## The effects that are on a unit right now: damage and healing over time, and stat
## changes. BaseUnit creates one in _ready(), so there is nothing to add to the scenes.

## One effect that is on the unit.
class Status:
	var effect: SkillEffect
	var amount: float
	var stacks: int = 1
	var time_left: float
	var tick_left: float

# Frames never add up to exactly one tick, so a tick this close already counts. Without
# it, the last tick could come just after the effect has ended.
const TICK_TOLERANCE: float = 0.001

var unit: BaseUnit
var statuses: Array[Status] = []
# The unit's stats without any effects on them.
var _normal_stats: UnitBaseStats

## Called by BaseUnit after it made its own copy of the stats.
func setup(owner_unit: BaseUnit) -> void:
	unit = owner_unit
	_normal_stats = unit.base_stats.duplicate() as UnitBaseStats

## Puts `effect` on the unit. If it is already there, its duration restarts and it gains a
## stack (up to its max_stacks).
func add(effect: SkillEffect, amount: float) -> void:
	var status: Status = null
	for other in statuses:
		if other.effect == effect:
			status = other
	if status == null:
		status = Status.new()
		status.effect = effect
		status.tick_left = effect.get_tick_interval()
		statuses.append(status)
	else:
		status.stacks = mini(status.stacks + 1, effect.max_stacks)
	status.amount = amount
	status.time_left = effect.duration if effect.has_duration else INF
	_update_stat_of(effect)

func _physics_process(delta: float) -> void:
	# Time stands still while the battle is paused, and dead units do nothing.
	if unit == null or unit.paused or unit.current_state == BaseUnit.UnitState.DEAD:
		return
	# A copy, because effects that end are removed from the list on the way.
	for status: Status in statuses.duplicate():
		status.time_left -= delta
		if status.effect.get_tick_interval() > 0.0:
			status.tick_left -= delta
			if status.tick_left <= TICK_TOLERANCE:
				status.tick_left += status.effect.get_tick_interval()
				status.effect.tick(unit, status.amount * status.stacks)
				if unit.current_state == BaseUnit.UnitState.DEAD:
					return
		if status.time_left <= 0.0:
			statuses.erase(status)
			_update_stat_of(status.effect)

## The names of the effects on the unit, for example "Poison x2, Slow".
func get_names() -> String:
	var names: PackedStringArray = []
	for status in statuses:
		if status.effect.status_name.is_empty():
			continue
		var stacks_text := " x%d" % status.stacks if status.stacks > 1 else ""
		names.append(status.effect.status_name + stacks_text)
	return ", ".join(names)

# Works the stat out again from its normal value and every effect that changes it, so the
# order in which effects start and end does not matter.
func _update_stat_of(effect: SkillEffect) -> void:
	if not effect is StatEffect:
		return
	var stat: String = effect.stat
	var flat: float = 0.0
	var percent: float = 0.0
	for status in statuses:
		if status.effect is StatEffect and status.effect.stat == stat:
			flat += status.effect.flat_change * status.stacks
			percent += status.effect.percent_change * status.stacks
	var normal: Variant = _normal_stats.get(stat)
	var value: float = maxf((normal + flat) * maxf(1.0 + percent / 100.0, 0.0), 0.0)
	if stat == "max_health_points":
		unit.set_max_health(value)
	elif normal is int:
		unit.base_stats.set(stat, roundi(value))
	else:
		unit.base_stats.set(stat, value)
