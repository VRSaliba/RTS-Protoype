class_name SkillComponent
extends Node
## Runtime side of a unit's skills. BaseUnit creates one in _ready(), so there is
## nothing to add to the unit scenes. It owns the unit's own copy of each skill,
## the cooldown and the mana regeneration, and triggers the passives.
##
## Skills are Resources (data and code); everything that changes during the
## battle lives here or in the unit.

signal skill_used(skill: ActiveSkillData)
signal cooldown_started(total_time: float)
signal cooldown_finished

# Mana comes back in small steps, this many seconds apart.
const MANA_REGEN_INTERVAL: float = 0.25

var unit: BaseUnit
var active_skill: ActiveSkillData
# The unit's natural passive, and the ones its enhancer items give.
var passive_skill: PassiveSkillData
var item_passives: Array[PassiveSkillData] = []
var cooldown_left: float = 0.0
var cooldown_total: float = 0.0
# Every passive above, with the time until it applies its effects again (INTERVAL), or until
# it can (its cooldown).
var _passives: Dictionary[PassiveSkillData, float] = {}
# For passives with a cooldown per target: the battle time at which each target, by its instance id,
# can be affected again.
var _target_ready_at: Dictionary[PassiveSkillData, Dictionary] = {}
# Time until the next step of mana regeneration.
var _mana_regen_left: float = MANA_REGEN_INTERVAL

## Called by BaseUnit after it made its own copy of the stats.
func setup(owner_unit: BaseUnit) -> void:
	unit = owner_unit
	var stats: UnitBaseStats = unit.base_stats
	# mana_points is the CURRENT mana. Data made before max_mana_points existed
	# only has mana_points, so it is used as the maximum as well.
	if stats.max_mana_points <= 0.0:
		stats.max_mana_points = stats.mana_points
	
	var data: UnitData = unit.unit_data
	if data.active_skill:
		active_skill = data.active_skill.duplicate() as ActiveSkillData
		_warn_about_effects(active_skill, active_skill.effects)
	if data.passive_skill:
		passive_skill = _add_passive(data.passive_skill)
	for passive in data.get_item_passives():
		item_passives.append(_add_passive(passive))
	_trigger_passives(PassiveSkillData.Trigger.BATTLE_START)

# Makes this unit's own copy of a passive and returns it.
func _add_passive(passive: PassiveSkillData) -> PassiveSkillData:
	var copy := passive.duplicate() as PassiveSkillData
	_warn_about_effects(copy, copy.effects)
	_passives[copy] = copy.interval if copy.trigger == PassiveSkillData.Trigger.INTERVAL else 0.0
	return copy

# An effect for nobody, or an empty place in the list, is easy to miss in the inspector.
func _warn_about_effects(skill: SkillData, effects: Array[SkillEffectEntry]) -> void:
	for i in range(effects.size() - 1, -1, -1):
		if effects[i] == null or effects[i].effect == null:
			push_warning("Skill '%s' of %s has an empty place in its Effects." % [skill.name, unit.name])
			effects.remove_at(i)
	if effects.is_empty():
		push_warning("Skill '%s' of %s has no Effects." % [skill.name, unit.name])
	for entry in effects:
		var effect := entry.effect
		if not (effect.affects_caster or effect.affects_allies \
				or effect.affects_neutrals or effect.affects_enemies):
			push_warning("Skill '%s' of %s has an effect with nothing ticked in Who It Affects." \
					% [skill.name, unit.name])

func _physics_process(delta: float) -> void:
	# Time stands still while the battle is paused, and dead units do nothing.
	if unit == null or unit.paused or unit.current_state == BaseUnit.UnitState.DEAD:
		return
	
	if cooldown_left > 0.0:
		cooldown_left = maxf(cooldown_left - delta, 0.0)
		if cooldown_left == 0.0:
			cooldown_finished.emit()
	
	var stats: UnitBaseStats = unit.base_stats
	_mana_regen_left -= delta
	if _mana_regen_left <= 0.0:
		_mana_regen_left += MANA_REGEN_INTERVAL
		if stats.mana_regen > 0.0 and stats.mana_points < stats.max_mana_points:
			stats.mana_points = minf(stats.mana_points + stats.mana_regen * MANA_REGEN_INTERVAL, stats.max_mana_points)
	
	for passive in _passives:
		if passive.trigger != PassiveSkillData.Trigger.INTERVAL:
			_passives[passive] = maxf(_passives[passive] - delta, 0.0)
			continue
		_passives[passive] -= delta
		if _passives[passive] <= 0.0:
			_passives[passive] += passive.interval
			unit.number_source = passive
			passive.apply_effects(unit)
			unit.number_source = null

# --- Active skill ------------------------------------------------------------

## True when the active skill exists, is off cooldown and the unit has enough
## mana for it and is not silenced. The targets are not checked here.
func is_active_ready() -> bool:
	return active_skill != null \
			and cooldown_left <= 0.0 \
			and not unit.is_silenced() \
			and has_enough_mana()

## Whether the unit's current mana (a unit stat) covers the skill's mana_cost.
func has_enough_mana() -> bool:
	return active_skill != null and unit.base_stats.mana_points >= active_skill.get_mana_cost()

## Why the active skill cannot be used right now, or an empty name if it can:
## &"no_skill", &"silenced", &"cooldown", &"mana", &"no_target" (CHOOSE_UNIT without a valid
## unit), &"bad_target" (the wrong side), &"no_targets" (an automatic skill finds
## nobody) and &"useless" (no effect would do anything, like healing a healthy unit).
## UI can use the reason to explain itself.
## `target` is the unit chosen for CHOOSE_UNIT, `point` the aimed point for
## CHOOSE_AREA. AUTO_CAST ignores both.
func get_use_block_reason(target: BaseUnit = null, point: Vector3 = Vector3.ZERO) -> StringName:
	if active_skill == null:
		return &"no_skill"
	if unit.is_silenced():
		return &"silenced"
	if cooldown_left > 0.0:
		return &"cooldown"
	if not has_enough_mana():
		return &"mana"
	if active_skill.needs_unit_choice():
		if not BaseUnit.is_alive(target):
			return &"no_target"
		if not SkillTargeting.is_valid_choice(active_skill, unit, target):
			return &"bad_target"
	var result: SkillTargeting.Result = SkillTargeting.resolve(active_skill, unit, target, point)
	if result.units.is_empty() and not active_skill.needs_area_aim():
		return &"no_targets"
	if not active_skill.is_useful(unit, result.targets):
		return &"useless"
	return &""

func can_use_active(target: BaseUnit = null, point: Vector3 = Vector3.ZERO) -> bool:
	return get_use_block_reason(target, point) == &""

## The active skill's cooldown after the unit's skill_cooldown_reduction stat.
func get_effective_cooldown() -> float:
	if active_skill == null:
		return 0.0
	return unit.base_stats.get_skill_cooldown(active_skill.get_cooldown())

## 0 = ready, 1 = the cooldown just started. For cooldown displays.
func get_cooldown_ratio() -> float:
	if cooldown_total <= 0.0:
		return 0.0
	return clampf(cooldown_left / cooldown_total, 0.0, 1.0)

## The same for one of the unit's passives. Always 0 for a passive without a cooldown. With a cooldown
## per target, it is the one of the unit's attack target.
func get_passive_cooldown_ratio(passive: PassiveSkillData) -> float:
	if passive.cooldown <= 0.0 or not passive.trigger in \
			[PassiveSkillData.Trigger.DAMAGE_DEALT, PassiveSkillData.Trigger.DAMAGE_TAKEN]:
		return 0.0
	var target := unit.attack_target if is_instance_valid(unit.attack_target) else null
	return clampf(_get_passive_cooldown_left(passive, target) \
			/ unit.base_stats.get_skill_cooldown(passive.cooldown), 0.0, 1.0)

## Called by the unit at the moment the skill's effect happens: pays the mana,
## applies the skill's effects to `targets` and starts the cooldown.
func commit_active_use(targets: Array[BaseUnit]) -> void:
	if active_skill == null:
		return
	unit.base_stats.mana_points -= active_skill.get_mana_cost()
	unit.battle_stats.add_skill_use()
	active_skill.execute(unit, targets)
	cooldown_total = get_effective_cooldown()
	cooldown_left = cooldown_total
	if cooldown_total > 0.0:
		cooldown_started.emit(cooldown_total)
	skill_used.emit(active_skill)

# --- Passive skill events (called by the unit) -------------------------------

## `source` is the weapon (an ItemData) or skill that dealt the damage.
func notify_damage_dealt(victim: BaseUnit, amount: float, source: Resource) -> void:
	_trigger_passives(PassiveSkillData.Trigger.DAMAGE_DEALT, victim, amount, source)

func notify_damage_taken(attacker: BaseUnit, amount: float) -> void:
	_trigger_passives(PassiveSkillData.Trigger.DAMAGE_TAKEN, attacker, amount)

func _trigger_passives(trigger: PassiveSkillData.Trigger, target: BaseUnit = null,
		damage: float = 0.0, source: Resource = null) -> void:
	for passive in _passives:
		if passive.trigger != trigger or _get_passive_cooldown_left(passive, target) > 0.0:
			continue
		if trigger == PassiveSkillData.Trigger.DAMAGE_DEALT and not passive.reacts_to(source):
			continue
		var cooldown := unit.base_stats.get_skill_cooldown(passive.cooldown)
		if passive.cooldown_per_target and target:
			_target_ready_at.get_or_add(passive, {})[target.get_instance_id()] = unit.get_battle_time() + cooldown
		else:
			_passives[passive] = cooldown
		passive.apply_effects(unit, target, damage)

# How long until `passive` can happen again, to `target` if each target has its own cooldown.
func _get_passive_cooldown_left(passive: PassiveSkillData, target: BaseUnit) -> float:
	if not passive.cooldown_per_target:
		return _passives[passive]
	if target == null or not _target_ready_at.has(passive):
		return 0.0
	return maxf(_target_ready_at[passive].get(target.get_instance_id(), 0.0) - unit.get_battle_time(), 0.0)
