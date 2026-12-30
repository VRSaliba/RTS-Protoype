class_name SupportWalk
extends RefCounted
## Where a unit with the SUPPORT job walks to while it acts by itself, besides walking to its targets
## (see ObjectiveTactics). The most important first:
## - Into range of a hurt teammate, when its healing skill is ready.
## - A few steps away from an enemy that attacks it up close. Only with a gun or artillery as its main
##   weapon, and not again for a while, so that it does not only run.
## - To the closest teammate, when there is nobody to attack.
## Units with the RANGED job (gunners and bombardiers) only do the second one.
## BaseUnit creates one for itself.

## How close to its closest teammate it stays, in meters.
const FOLLOW_DISTANCE: float = 4.0
## It does not walk further than this to heal somebody, in meters.
const MAX_HEAL_WALK: float = 8.0
## It steps away from attackers this close, until they are Retreat Distance away, in meters.
const RETREAT_RANGE: float = 1.5
const RETREAT_DISTANCE: float = 4.0
## It gives up a walk that takes longer than this, in seconds.
const MAX_TIME: float = 3.0
## How long it does not heal or retreat this way again, in seconds from the start of the last time.
const HEAL_PAUSE: float = 4.0
const RETREAT_PAUSE: float = 8.0
## It stops a bit inside the range of the skill, in meters.
const RANGE_MARGIN: float = 0.3
## How far a teammate has to move before the unit changes its way, in meters.
const REPATH_DISTANCE: float = 1.0

enum Reason { NONE, HEAL, RETREAT, FOLLOW }

var _unit: BaseUnit
var _reason: Reason = Reason.NONE
# Who it walks to. It may have been freed.
var _target: BaseUnit
# Times are in the unit's battle time.
var _start_time: float = -INF
var _next_heal: float = 0.0
var _next_retreat: float = 0.0

func _init(unit: BaseUnit) -> void:
	_unit = unit

## Call it often. Returns whether the unit is walking for one of the reasons above, so it should not
## look for a target.
func update() -> bool:
	if _unit.is_target_forced() or _unit.is_rooted() or _unit.is_stunned() or _unit.is_using_skill() \
			or _unit.is_attack_landing():
		_reason = Reason.NONE
		return false
	if _reason != Reason.NONE and _keep_walking():
		return true
	return (_unit.job == BaseUnit.Job.SUPPORT and _try_heal()) or _try_retreat()

## Walks to the closest teammate when it is too far away.
func follow_team() -> void:
	var closest := _get_closest_teammate()
	if closest and not _unit.is_rooted() and _unit.edge_distance_to(closest) > FOLLOW_DISTANCE:
		_start(Reason.FOLLOW, closest, closest.global_position)

# False once the walk is over.
func _keep_walking() -> bool:
	var is_moving := _unit.current_state == BaseUnit.UnitState.MOVING
	var is_over := not is_moving or _unit.is_way_blocked() or _unit.get_battle_time() > _start_time + MAX_TIME
	match _reason:
		Reason.HEAL:
			var needs_heal := BaseUnit.is_alive(_target) and _unit.skills.is_active_ready() and _is_hurt(_target)
			if needs_heal and _is_in_heal_range(_target):
				_stop()
				SkillAutoCast.try_cast(_unit)
				return false
			is_over = is_over or not needs_heal
		Reason.FOLLOW:
			is_over = is_over or not BaseUnit.is_alive(_target) \
					or _unit.edge_distance_to(_target) <= FOLLOW_DISTANCE * 0.5 or _find_heal_target() != null
	if is_over:
		_stop()
		return false
	if _reason != Reason.RETREAT and _unit.move_target.distance_to(_target.global_position) > REPATH_DISTANCE:
		_unit.walk_to(_target.global_position)
	return true

func _start(reason: Reason, target: BaseUnit, point: Vector3) -> void:
	_reason = reason
	_target = target
	_start_time = _unit.get_battle_time()
	_unit.walk_to(point)

func _stop() -> void:
	_reason = Reason.NONE
	if _unit.current_state == BaseUnit.UnitState.MOVING:
		_unit.clear_move_target()

func _try_heal() -> bool:
	var target := _find_heal_target()
	if target == null:
		return false
	_next_heal = _unit.get_battle_time() + HEAL_PAUSE
	_start(Reason.HEAL, target, target.global_position)
	return true

# The most hurt teammate the unit has to walk to before it can heal it. Null when there is none, or
# when it can already heal somebody from here (SkillAutoCast does that).
func _find_heal_target() -> BaseUnit:
	if _unit.get_battle_time() < _next_heal or not _can_heal_others():
		return null
	var best: BaseUnit = null
	for unit in _unit.get_teammates():
		if not _is_hurt(unit):
			continue
		if _is_in_heal_range(unit):
			return null
		if _unit.edge_distance_to(unit) <= _get_heal_reach() + MAX_HEAL_WALK \
				and (best == null or unit.get_health_ratio() < best.get_health_ratio()):
			best = unit
	return best

func _can_heal_others() -> bool:
	return _unit.skills.is_active_ready() and _get_heal_reach() > 0.0 \
			and _unit.skills.active_skill.effects.any(func(entry: SkillEffectEntry) -> bool:
				return entry and entry.effect is HealEffect and entry.effect.affects_allies)

# How far the skill reaches from the middle of the unit, or 0 when walking does not matter for it.
func _get_heal_reach() -> float:
	return SkillTargeting.range_radius(_unit.skills.active_skill, _unit)

func _is_in_heal_range(target: BaseUnit) -> bool:
	return _unit.edge_distance_to(target) \
			<= _get_heal_reach() - RANGE_MARGIN - _unit.get_body_radius() - target.get_body_radius() \
			and (_unit.skills.active_skill.is_area() or _unit.can_see(target))

func _is_hurt(unit: BaseUnit) -> bool:
	return unit.get_health_ratio() < Settings.auto_heal_threshold

func _try_retreat() -> bool:
	if _unit.get_battle_time() < _next_retreat or _unit.main_weapon == null or _unit.fights_in_melee():
		return false
	for enemy in _unit.get_hostile_units():
		if enemy.is_attacking(_unit) and _unit.edge_distance_to(enemy) <= RETREAT_RANGE:
			var point := _unit.find_point_away_from(enemy, RETREAT_DISTANCE)
			if point != Vector3.INF:
				_next_retreat = _unit.get_battle_time() + RETREAT_PAUSE
				_start(Reason.RETREAT, enemy, point)
				return true
	return false

func _get_closest_teammate() -> BaseUnit:
	var closest: BaseUnit = null
	for unit in _unit.get_teammates():
		if closest == null or _unit.ground_distance_to(unit) < _unit.ground_distance_to(closest):
			closest = unit
	return closest
