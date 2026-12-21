class_name StatusComponent
extends Node
## The effects that are on a unit right now: damage and healing over time, stat changes and
## crowd control. BaseUnit creates one in _ready(), so there is nothing to add to the scenes.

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
	_update_stats_of(effect)
	effect.on_added(unit)

func _physics_process(delta: float) -> void:
	# Time stands still while the battle is paused, and dead units do nothing.
	if unit == null or unit.paused or unit.current_state == BaseUnit.UnitState.DEAD:
		return
	# A copy, because effects that end are removed from the list on the way.
	for status: Status in statuses.duplicate():
		status.time_left -= delta
		var tick_interval := status.effect.get_tick_interval()
		if tick_interval > 0.0:
			status.tick_left -= delta
			if status.tick_left <= TICK_TOLERANCE:
				status.tick_left += tick_interval
				# The amount is per second, so a tick only applies its own share of it.
				status.effect.tick(unit, status.amount * status.stacks * tick_interval)
				if unit.current_state == BaseUnit.UnitState.DEAD:
					return
		if status.time_left <= 0.0:
			statuses.erase(status)
			_update_stats_of(status.effect)

## Whether an effect of this kind is on the unit (for example StunEffect).
func has_kind(kind: Script) -> bool:
	return statuses.any(func(status: Status) -> bool: return is_instance_of(status.effect, kind))

## The names of the effects on the unit, for example "Poison x2, Slow".
func get_names() -> String:
	var names: PackedStringArray = []
	for status in statuses:
		if status.effect.status_name.is_empty():
			continue
		var stacks_text := " x%d" % status.stacks if status.stacks > 1 else ""
		names.append(status.effect.status_name + stacks_text)
	return ", ".join(names)

func _update_stats_of(effect: SkillEffect) -> void:
	if effect is StatEffect:
		for stat: StatEffect.Stat in effect.get_changed_stats():
			_update_stat(stat)

## A stat's value after its changes: the flat changes are added first, then the percent
## changes are applied. It never goes below 0, except the cooldown reductions: below 0 they
## make cooldowns longer.
static func changed_value(stat: StatEffect.Stat, normal: float, flat: float, percent: float) -> float:
	var value := (normal + flat) * maxf(1.0 + percent / 100.0, 0.0)
	if stat == StatEffect.Stat.ATTACK_COOLDOWN_REDUCTION or stat == StatEffect.Stat.SKILL_COOLDOWN_REDUCTION:
		return value
	return maxf(value, 0.0)

# Works the stat out again from its normal value and every effect that changes it, so the
# order in which effects start and end does not matter.
func _update_stat(stat: StatEffect.Stat) -> void:
	var stat_name: String = StatEffect.Stat.find_key(stat).to_lower()
	var flat: float = 0.0
	var percent: float = 0.0
	for status in statuses:
		if status.effect is StatEffect:
			flat += status.effect.flat_changes.get(stat, 0.0) * status.stacks
			percent += status.effect.percent_changes.get(stat, 0.0) * status.stacks
	var normal: Variant = _normal_stats.get(stat_name)
	var value: float = changed_value(stat, normal, flat, percent)
	if stat == StatEffect.Stat.MAX_HEALTH_POINTS:
		unit.set_max_health(value)
	elif normal is int:
		unit.base_stats.set(stat_name, roundi(value))
	else:
		unit.base_stats.set(stat_name, value)
