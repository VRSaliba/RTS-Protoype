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
	# Who put it there last, who may be gone by now, and their team. Null for the unit's own items.
	var caster: BaseUnit
	var caster_team: Teams.Id
	# The skill it came from, for the statistics.
	var credit: UnitBattleStats.Source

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
## stack (up to its max_stacks). `caster` is the unit whose skill did it, and
## `credit` that skill, for the statistics.
## `time` replaces the effect's own duration, in seconds.
func add(effect: SkillEffect, amount: float, caster: BaseUnit = null,
		credit: UnitBattleStats.Source = null, time: float = 0.0) -> void:
	var control_before := _get_time_left(effect.get_script()) if effect is ControlEffect else 0.0
	var is_debuff := effect is StatEffect and effect.is_harmful() and effect.has_duration
	var debuff_before := _get_debuff_time_left(effect, credit) if is_debuff else 0.0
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
	if caster:
		status.caster = caster
		status.caster_team = caster.team
		status.credit = credit
	status.time_left = effect.duration if effect.has_duration else INF
	if time > 0.0:
		status.time_left = time
	if effect is ControlEffect:
		# Only the time it adds to a control of the same kind that is already there.
		var added := _get_time_left(effect.get_script()) - control_before
		if added > 0.0:
			unit.record_control(effect.get_script().get_global_name().trim_suffix("Effect"), added, credit)
	if is_debuff:
		unit.battle_stats.add_debuff_taken(maxf(status.time_left - debuff_before, 0.0), credit)
	_update_stats_of(effect)
	effect.on_added(unit)

## Takes `effect` off the unit, with all its stacks.
func remove(effect: SkillEffect) -> void:
	statuses = statuses.filter(func(status: Status) -> bool: return status.effect != effect)
	_update_stats_of(effect)

## Takes off everything harmful that comes from units that are not allied with this one.
func cleanse() -> void:
	for status: Status in statuses.filter(_is_hostile_status):
		remove(status.effect)

## Whether cleanse() would take something off.
func can_be_cleansed() -> bool:
	return statuses.any(_is_hostile_status)

# Items and terrains have no credit.
func _is_hostile_status(status: Status) -> bool:
	return status.credit != null and status.effect.is_harmful() \
			and not Diplomacy.is_allied(unit.team, status.caster_team)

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
				unit.number_source = status.effect
				status.effect.tick(unit, status.amount * status.stacks * tick_interval, status.credit)
				unit.number_source = null
				if unit.current_state == BaseUnit.UnitState.DEAD:
					return
		if status.time_left <= 0.0:
			statuses.erase(status)
			_update_stats_of(status.effect)

## Whether adding `effect` again would only restart its time, because it cannot stack further.
func is_full(effect: SkillEffect) -> bool:
	return statuses.any(func(status: Status) -> bool:
		return status.effect == effect and status.stacks >= effect.max_stacks)

## Whether an effect of this kind is on the unit (for example StunEffect).
func has_kind(kind: Script) -> bool:
	return statuses.any(func(status: Status) -> bool: return is_instance_of(status.effect, kind))

## The effect that lets the unit shoot while it moves, or null.
func get_strafe() -> StrafeEffect:
	for status in statuses:
		if status.effect is StrafeEffect:
			return status.effect
	return null

# How long effects of this kind stay on the unit.
func _get_time_left(kind: Script) -> float:
	var longest := 0.0
	for status in statuses:
		if is_instance_of(status.effect, kind):
			longest = maxf(longest, status.time_left)
	return longest

# How long the unit's stats stay lowered by this effect, or by others from the same weapon or skill.
func _get_debuff_time_left(effect: SkillEffect, credit: UnitBattleStats.Source) -> float:
	var longest := 0.0
	for status in statuses:
		if status.effect == effect or (status.credit == credit and status.effect is StatEffect \
				and status.effect.is_harmful()):
			longest = maxf(longest, status.time_left)
	return longest

## Who the unit has to attack because of a taunt, or null.
func get_taunter() -> BaseUnit:
	for status in statuses:
		if status.effect is TauntEffect and BaseUnit.is_alive(status.caster) \
				and Diplomacy.is_hostile(unit.team, status.caster_team):
			return status.caster
	return null

## Whether units of `team` have to go for this unit because of a mark.
func is_marked_for(team: Teams.Id) -> bool:
	return statuses.any(func(status: Status) -> bool:
		return status.effect is MarkEffect and Diplomacy.is_allied(status.caster_team, team))

## What the damage the unit takes is multiplied by.
func get_damage_taken_factor() -> float:
	return _get_percent_factor(DamageTakenEffect)

## What the damage the unit deals is multiplied by.
func get_damage_dealt_factor() -> float:
	return _get_percent_factor(DamageDealtEffect)

func _get_percent_factor(kind: Script) -> float:
	var percent: float = 0.0
	for status in statuses:
		if is_instance_of(status.effect, kind):
			percent += status.effect.percent * status.stacks
	return maxf(1.0 + percent / 100.0, 0.0)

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

## A stat's value after `effects` change it: the flat changes are added first, then the percent
## changes are applied. An effect with several stacks is in the list once per stack. It never goes
## below 0, except the skill cooldown reduction: below 0 it makes cooldowns longer.
## Attack speed is different: its bonuses add up, but each slow (a negative change) takes its share
## of what is left, so it cuts a fast unit as much as a slow one. It stays between its limits.
static func changed_value(stat: StatEffect.Stat, normal: float, effects: Array[StatEffect]) -> float:
	var flat: float = 0.0
	var percent: float = 0.0
	for effect in effects:
		var change: float = effect.flat_changes.get(stat, 0.0)
		# Attack speed slows are applied at the end.
		if stat != StatEffect.Stat.ATTACK_SPEED or change > 0.0:
			flat += change
		percent += effect.percent_changes.get(stat, 0.0)
	var value := (normal + flat) * maxf(1.0 + percent / 100.0, 0.0)
	if stat == StatEffect.Stat.ATTACK_SPEED:
		# 0% is the normal speed, so the slows cut the 100% below it too.
		value = (100.0 + value) * get_slow_factor(effects) - 100.0
		return clampf(value, UnitBaseStats.MIN_ATTACK_SPEED, UnitBaseStats.MAX_ATTACK_SPEED)
	if stat == StatEffect.Stat.SKILL_COOLDOWN_REDUCTION:
		return value
	return maxf(value, 0.0)

## What the attack speed slows in `effects` leave of a unit's attack speed, all together: 1.0 without
## any, 0.75 with one of 25%.
static func get_slow_factor(effects: Array[StatEffect]) -> float:
	var factor: float = 1.0
	for effect in effects:
		var change: float = effect.flat_changes.get(StatEffect.Stat.ATTACK_SPEED, 0.0)
		if change < 0.0:
			factor *= maxf(1.0 + change / 100.0, 0.0)
	return factor

## The stat changes on the unit right now. One with several stacks is there once per stack.
func get_stat_effects() -> Array[StatEffect]:
	var effects: Array[StatEffect] = []
	for status in statuses:
		if status.effect is StatEffect:
			for i in status.stacks:
				effects.append(status.effect)
	return effects

# Works the stat out again from its normal value and every effect that changes it, so the
# order in which effects start and end does not matter.
func _update_stat(stat: StatEffect.Stat) -> void:
	var stat_name: String = StatEffect.Stat.find_key(stat).to_lower()
	var normal: Variant = _normal_stats.get(stat_name)
	var value: float = changed_value(stat, normal, get_stat_effects())
	if stat == StatEffect.Stat.MAX_HEALTH_POINTS:
		unit.set_max_health(value)
	elif normal is int:
		unit.base_stats.set(stat_name, roundi(value))
	else:
		unit.base_stats.set(stat_name, value)
