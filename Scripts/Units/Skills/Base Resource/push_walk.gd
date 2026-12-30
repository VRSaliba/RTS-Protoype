class_name PushWalk
extends RefCounted
## Walks a unit around an enemy before it uses a skill with a knockback, so that the push sends the
## enemy where it helps: out of the zone (see ZoneTactics), or away from its own goal zone (see
## BaseUnit.go_to_push_spot()). BaseUnit creates one for itself.

## The longest way a unit walks to push somebody, in meters.
const MAX_DISTANCE: float = 5.0
## It gives up when it is not there after this many seconds.
const MAX_TIME: float = 3.0
## After walking there it does not do it again for this many seconds, so it does not only walk.
const PAUSE: float = 4.0
## The space it leaves between its body and the enemy's, in meters. Less for skills that reach less.
const GAP: float = 0.5
## How many places around the enemy it considers.
const SPOTS_AROUND: int = 12

var _unit: BaseUnit
# Who it is walking around, or null. It may have been freed.
var _target: BaseUnit
# When the last walk started, in the unit's battle time.
var _start_time: float = -INF
var _matters: Callable
var _is_good_push: Callable

func _init(unit: BaseUnit) -> void:
	_unit = unit

func is_active() -> bool:
	return _target != null

## Starts walking to the closest free place from where the unit's knockback is a good push. Returns
## whether it is going: not when it can already push from here, or when no place has a short enough
## way to it. Call it when the skill is ready.
## `matters` says whether an enemy (BaseUnit) is worth it, `is_good_push` whether pushing it (BaseUnit)
## to a point (Vector3) helps, and `may_stand` whether the unit may go to a point (Vector3).
func try_start(matters: Callable, is_good_push: Callable, may_stand: Callable) -> bool:
	var knockback := _get_knockback()
	if knockback == null or _unit.is_rooted() or _unit.get_battle_time() < _start_time + MAX_TIME + PAUSE:
		return false
	_matters = matters
	_is_good_push = is_good_push
	var enemies := _unit.get_hostile_units().filter(matters)
	if enemies.any(_can_push_now):
		return false
	
	var targets: Dictionary[Vector3, BaseUnit] = {}
	var gap := minf(GAP, _get_skill_reach() * 0.5)
	for enemy: BaseUnit in enemies:
		var distance := _unit.get_body_radius() + enemy.get_body_radius() + gap
		for i in SPOTS_AROUND:
			var offset := Vector3.FORWARD.rotated(Vector3.UP, TAU * i / SPOTS_AROUND) * distance
			var spot := _unit.get_ground_below(enemy.global_position + offset)
			if may_stand.call(spot) and _is_good_from(knockback, enemy, spot):
				targets[spot] = enemy
	var here := _unit.global_position
	var spots := targets.keys()
	spots.sort_custom(func(a: Vector3, b: Vector3) -> bool:
		return a.distance_squared_to(here) < b.distance_squared_to(here))
	for spot: Vector3 in spots:
		if _unit.is_spot_free(spot) and _get_way_length(spot) <= MAX_DISTANCE:
			_target = targets[spot]
			_start_time = _unit.get_battle_time()
			_unit.walk_to(spot)
			return true
	return false

## Keeps the walk going, and uses the skill once the push is good. Call it often while it is active.
func update() -> void:
	var is_moving := _unit.current_state == BaseUnit.UnitState.MOVING
	var matters: bool = BaseUnit.is_alive(_target) and _matters.call(_target)
	if matters and is_moving and not _can_push_now(_target) and not _unit.is_way_blocked() \
			and _unit.get_battle_time() < _start_time + MAX_TIME:
		return
	var target := _target if matters else null
	_target = null
	# Something else, like a taunt, made the unit do another thing.
	if not is_moving and _unit.current_state != BaseUnit.UnitState.IDLE:
		return
	if target:
		_unit.set_attack_target(target)
		# Right away, before the target moves or the unit starts an attack.
		SkillAutoCast.try_cast(_unit)
	elif is_moving:
		_unit.clear_move_target()

# The knockback of the unit's active skill, or null.
func _get_knockback() -> KnockbackEffect:
	for entry in _unit.skills.active_skill.effects:
		if entry.effect is KnockbackEffect and entry.effect.affects_enemies:
			return entry.effect
	return null

# How far the unit's active skill reaches, from body edge to body edge.
func _get_skill_reach() -> float:
	var radius := SkillTargeting.range_radius(_unit.skills.active_skill, _unit)
	return radius - _unit.get_body_radius() if radius > 0.0 else _unit.skills.active_skill.get_range()

func _can_push_now(enemy: BaseUnit) -> bool:
	return _unit.edge_distance_to(enemy) <= _get_skill_reach() \
			and (_unit.skills.active_skill.is_area() or _unit.can_see(enemy)) \
			and _is_good_from(_get_knockback(), enemy, _unit.global_position)

# Whether `knockback` is a good push for `enemy` when the unit uses it from `spot`.
func _is_good_from(knockback: KnockbackEffect, enemy: BaseUnit, spot: Vector3) -> bool:
	return _is_good_push.call(enemy, knockback.get_end(_unit, enemy, spot))

# How long the way over the walkable ground to `spot` is, or INF when there is none.
func _get_way_length(spot: Vector3) -> float:
	var way := NavigationServer3D.map_get_path(_unit.nav_agent.get_navigation_map(),
			_unit.global_position, spot, true)
	if way.is_empty() or way[-1].distance_to(spot) > _unit.move_stop_distance:
		return INF
	var length := 0.0
	for i in range(1, way.size()):
		length += way[i - 1].distance_to(way[i])
	return length
