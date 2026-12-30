class_name ZoneTactics
extends Node
## Makes the units that act by themselves fight for the level's Zone together: the enemies, and the
## player's units while Auto is on. The level creates it when a victory condition is about holding
## the zone. Allies and neutral units do not count for the zone, so they fight as always.
##
## Each side has holders, who stay in the zone, and at least enough of them to have one more inside than
## the other side. What the units do depends on how many enemies are close to the zone (see its Crowd
## Size):
## - Few: the ranged units hold it and shoot from inside. The melee units go a little way out
##   (see the zone's Melee Chase Distance) to fight whoever comes close, as long as a holder is
##   inside, and go back in while there is nobody to fight. They go further for enemies that hit a teammate
##   in the zone from there, so that nobody can shoot at it for free.
##   The last unit of a side does that too, although nobody holds the zone meanwhile.
## - Many: the ranged units retreat out of the zone and shoot from a distance. The melee units hold it, tanks
##   first, and fight for it. A side without melee units does not retreat, and when the melee units
##   alone could only tie, ranged units go in to break the tie.
## While a side is not ahead of the enemies in the zone, its holders go in without fighting outside first,
## and the ones inside do not leave.
##
## When a side's bar is almost full (see the zone's Urgent Progress), the other side sends everybody
## inside without stopping to fight on the way, and that side stops chasing and guards the zone.
##
## It also tells SkillAutoCast how much more a skill is worth because of the zone. A unit with a
## knockback ready first walks around an enemy in the zone, if it can, to push it out.
##
## Units with a Goal Zone of their own (see AIUnit) follow that one instead.

## Seconds between two decisions.
const THINK_INTERVAL: float = 0.25
## How long a holder may fight outside the zone before it goes back in, in seconds.
const FIGHT_OUTSIDE_TIME: float = 1.5
## How much closer to the zone another unit has to be, in meters, to replace a holder that is just
## as good at it.
const CHANGE_GAIN: float = 2.0
## How far from the middle of the zone the holders stand, as a part of its radius.
const SPOT_DISTANCE: float = 0.6
const SPOTS_AROUND: int = 6
## Where the ranged units try to retreat to, in degrees from straight away from the enemies.
const RETREAT_ANGLES: Array[float] = [0.0, 30.0, -30.0, 60.0, -60.0, 90.0, -90.0]
## How much further from the zone than its Retreat Distance a ranged unit may be, in meters, before it
## comes closer to find somebody to shoot.
const RETREAT_SLACK: float = 2.0

# What the zone adds to the score of a skill in SkillAutoCast, where each enemy hit is worth 1.
## For each enemy it hits in the zone.
const HIT_INSIDE_BONUS: float = 1.0
## For each enemy it pushes out of the zone. Pushing one into the zone costs as much.
const PUSH_OUT_BONUS: float = 2.0
## For each enemy it roots on its way to the zone.
const ROOT_OUTSIDE_BONUS: float = 1.0
## How much more healing somebody in the zone is worth.
const HEAL_INSIDE_FACTOR: float = 2.0

var _level: BaseBattleLevel
var _zone: BattleZone
# The condition with the progress of each side, for the sides that have one in this level.
var _conditions: Dictionary[Teams.Id, BattleCondition] = {}
var _think_timer: float = 0.0
# These use the units' instance ids, because units are freed during the battle.
var _holders: Array[int] = []
# Where the units on their way into the zone will stand.
var _spots: Dictionary[int, Vector3] = {}
# How long each holder has been fighting outside the zone.
var _fighting_outside: Dictionary[int, float] = {}
# The teams with many enemies close to the zone.
var _crowded_teams: Array[Teams.Id] = []
# The ranged units that were sent out of the zone because of that.
var _retreating: Array[int] = []

## Call after adding the node, when the level's units exist. `conditions` are the ones that
## BattleObjectives keeps track of.
func start(level: BaseBattleLevel, conditions: Array[BattleCondition]) -> void:
	_level = level
	_zone = level.zone
	for condition in conditions:
		if condition is SecureZoneCondition:
			_conditions[Teams.Id.PLAYER] = condition
		elif condition is EnemiesHoldZoneCondition:
			_conditions[Teams.Id.ENEMY] = condition
	for team: Teams.Id in [Teams.Id.PLAYER, Teams.Id.ENEMY]:
		for unit: BaseUnit in get_tree().get_nodes_in_group(Teams.group_name(team)):
			add_unit(unit)

## Makes `unit` fight for the zone. Also for units that join the battle later.
func add_unit(unit: BaseUnit) -> void:
	if _counts_for_zone(unit) and not (unit is AIUnit and unit.goal_zone):
		unit.zone_tactics = self

func _physics_process(delta: float) -> void:
	if _level.game_paused:
		return
	_think_timer -= delta
	if _think_timer > 0.0:
		return
	_think_timer = THINK_INTERVAL
	for team: Teams.Id in [Teams.Id.PLAYER, Teams.Id.ENEMY]:
		_command_team(team)

func _command_team(team: Teams.Id) -> void:
	_update_crowded(team)
	var units: Array[BaseUnit] = []
	var costs: Dictionary[BaseUnit, float] = {}
	for unit: BaseUnit in get_tree().get_nodes_in_group(Teams.group_name(team)):
		if unit.follows_zone_tactics():
			units.append(unit)
			costs[unit] = _get_holding_cost(unit)
	units.sort_custom(func(a: BaseUnit, b: BaseUnit) -> bool: return costs[a] < costs[b])
	var ranged_count := units.filter(_is_ranged).size()
	var retreats := _crowded_teams.has(team) and ranged_count < units.size() and not _is_about_to_lose(team)
	var rivals_inside := _zone.count_team(BattleZone.get_rival(team))
	var holders_needed := rivals_inside + 1
	if _is_about_to_lose(team):
		holders_needed = units.size()
	elif retreats:
		# The ranged units come last, and only go in when that breaks a tie.
		var melee_count := units.size() - ranged_count
		if rivals_inside == 0 or melee_count != rivals_inside:
			holders_needed = mini(holders_needed, melee_count)
	else:
		holders_needed = maxi(holders_needed, ranged_count)
	for i in units.size():
		var id := units[i].get_instance_id()
		_holders.erase(id)
		if i < holders_needed:
			_holders.append(id)
	for unit in units:
		if not _can_take_orders(unit):
			continue
		if retreats and _is_ranged(unit) and not _is_holder(unit):
			_command_retreat(unit)
		else:
			_command_unit(unit)

# Notes whether many enemies are close to the zone. It ends when there are two fewer than it takes to
# start, so that one enemy walking in and out does not make the units change their minds all the time.
func _update_crowded(team: Teams.Id) -> void:
	var close := get_tree().get_nodes_in_group(Teams.group_name(BattleZone.get_rival(team))).filter(
			func(unit: BaseUnit) -> bool:
				return BaseUnit.is_alive(unit) and _distance_to_zone(unit) <= _zone.chase_distance).size()
	if close >= _zone.crowd_size:
		if not _crowded_teams.has(team):
			_crowded_teams.append(team)
	elif close <= maxi(_zone.crowd_size - 2, 0):
		_crowded_teams.erase(team)

# Whether the bar of `team` is almost full.
func _is_about_to_win(team: Teams.Id) -> bool:
	return _conditions.has(team) and _conditions[team].get_progress() >= _zone.urgent_progress

# Without rivals inside, their bar drains by itself, so there is no hurry.
func _is_about_to_lose(team: Teams.Id) -> bool:
	var rival := BattleZone.get_rival(team)
	return _is_about_to_win(rival) and _zone.count_team(rival) > 0

# Whether there are enemies in the zone, and `team` does not have more units there than they do.
func _is_contesting(team: Teams.Id) -> bool:
	var rivals_inside := _zone.count_team(BattleZone.get_rival(team))
	return rivals_inside > 0 and _zone.count_team(team) <= rivals_inside

# The lower, the better the unit is as a holder.
func _get_holding_cost(unit: BaseUnit) -> float:
	var cost := _distance_to_zone(unit)
	if _is_holder(unit):
		cost -= CHANGE_GAIN
	if _is_ranged(unit):
		return cost + (2000.0 if _crowded_teams.has(unit.team) else -1000.0)
	if unit.unit_data.role == UnitTypes.Role.TANK:
		return cost
	return cost + 1000.0

# Whether the unit fights from a distance. One without any weapon stays away from the enemies too.
func _is_ranged(unit: BaseUnit) -> bool:
	return not unit.fights_in_melee()

# A skill that has started is not cut off, and an attack only when the unit has to hurry inside.
func _can_take_orders(unit: BaseUnit) -> bool:
	if unit.is_stunned() or unit.current_state == BaseUnit.UnitState.USING_SKILL:
		return false
	return not unit.is_attack_landing() or (_is_about_to_lose(unit.team) and not _zone.has_unit(unit))

func _command_unit(unit: BaseUnit) -> void:
	var id := unit.get_instance_id()
	if unit.push_walk.is_active():
		unit.push_walk.update()
		return
	if _retreating.has(id):
		_retreating.erase(id)
		if unit.current_state == BaseUnit.UnitState.MOVING:
			unit.clear_move_target()
	var is_inside := _zone.has_unit(unit)
	if is_inside or unit.current_state != BaseUnit.UnitState.ATTACKING:
		_fighting_outside.erase(id)
	var target := find_target(unit)
	if _is_holder(unit) and not is_inside \
			and not (target and _may_fight_back(unit) and _is_hitting(target, unit)):
		_send_inside(unit)
		return
	if target:
		_spots.erase(id)
		if target != unit.attack_target or unit.current_state != BaseUnit.UnitState.ATTACKING:
			unit.set_attack_target(target)
	elif not is_inside:
		_send_inside(unit)
	elif unit.current_state == BaseUnit.UnitState.ATTACKING:
		# Its target left. Stay in the zone instead of going after it.
		unit.clear_attack_target()

# Sends a ranged unit out of the zone once. After that it fights whoever is close to the zone, coming
# only as close as its weapon needs.
func _command_retreat(unit: BaseUnit) -> void:
	var id := unit.get_instance_id()
	if unit.push_walk.is_active():
		unit.push_walk.update()
		return
	_spots.erase(id)
	_fighting_outside.erase(id)
	if not _retreating.has(id):
		_retreating.append(id)
		if _zone.has_unit(unit) or unit.current_state == BaseUnit.UnitState.MOVING:
			unit.walk_to(_find_retreat_spot(unit))
			return
	# Once it is far enough from the zone, an enemy to shoot is a reason to stop walking.
	var is_moving := unit.current_state == BaseUnit.UnitState.MOVING
	if is_moving and _distance_to_zone(unit) < _zone.retreat_distance:
		return
	var target := find_target(unit)
	if target:
		if target != unit.attack_target or unit.current_state != BaseUnit.UnitState.ATTACKING:
			unit.set_attack_target(target)
	elif is_moving:
		return
	elif _distance_to_zone(unit) > _zone.retreat_distance + RETREAT_SLACK:
		unit.walk_to(_find_retreat_spot(unit))
	elif unit.current_state == BaseUnit.UnitState.ATTACKING:
		unit.clear_attack_target()

# A place outside the zone, on the side away from the enemies that are close to it.
func _find_retreat_spot(unit: BaseUnit) -> Vector3:
	var away := Vector3.ZERO
	for enemy: BaseUnit in get_tree().get_nodes_in_group(Teams.group_name(BattleZone.get_rival(unit.team))):
		if BaseUnit.is_alive(enemy) and _distance_to_zone(enemy) <= _zone.chase_distance:
			away += _zone.global_position - enemy.global_position
	away.y = 0.0
	if away.length() < 0.1:
		# The enemies are all around the zone.
		away = unit.global_position - _zone.global_position
		away.y = 0.0
	var step := away.normalized() * (_zone.radius + _zone.retreat_distance)
	for angle in RETREAT_ANGLES:
		var spot := unit.get_ground_below(
				_zone.global_position + step.rotated(Vector3.UP, deg_to_rad(angle)) + Vector3.UP)
		if not _zone.has_point(spot) and unit.is_spot_free(spot):
			return spot
	return unit.get_ground_below(_zone.global_position + step + Vector3.UP)

func _send_inside(unit: BaseUnit) -> void:
	var id := unit.get_instance_id()
	var hurries := _is_about_to_lose(unit.team) or _is_contesting(unit.team)
	var fight_time := 0.0 if hurries else FIGHT_OUTSIDE_TIME
	match unit.current_state:
		BaseUnit.UnitState.MOVING:
			return
		BaseUnit.UnitState.ATTACKING:
			# Fighting from just outside is fine for a moment, for example around a target at the edge.
			_fighting_outside[id] = _fighting_outside.get(id, 0.0) + THINK_INTERVAL
			if _fighting_outside[id] < fight_time:
				return
		BaseUnit.UnitState.IDLE:
			# It was walking there and stopped outside: something is in the way, so fight first.
			if _spots.has(id):
				_spots.erase(id)
				# Even in a hurry it needs some time to clear the way.
				_fighting_outside[id] = fight_time - FIGHT_OUTSIDE_TIME
				unit.set_attack_target(unit.find_closest_target())
				return
	_fighting_outside.erase(id)
	_spots[id] = _find_spot(unit)
	unit.walk_to(_spots[id])

## Who `unit` should fight, or null when nobody is worth it. Units in the
## zone go first, then the ones that attack somebody of its team in the zone, then the others that are
## close enough. Between those, the best score wins (see BaseUnit.get_target_score()). A unit that has to
## stay in the zone only fights who it can attack from there.
func find_target(unit: BaseUnit) -> BaseUnit:
	var costs: Dictionary[BaseUnit, float] = {}
	var chase_distance := _zone.chase_distance if _is_ranged(unit) else _zone.melee_chase_distance
	if _is_about_to_win(unit.team):
		chase_distance = 0.0
	var has_retreated := _retreating.has(unit.get_instance_id())
	var must_stay := not has_retreated and _must_stay_inside(unit)
	var may_fight_back := not must_stay or _may_fight_back(unit)
	var may_step_out := not (must_stay and _is_contesting(unit.team))
	for target in unit.get_hostile_units():
		var is_inside := _zone.has_unit(target)
		# A unit that retreated also fights who is too close for its weapon: it backs away from those.
		var is_too_close := has_retreated and unit.main_weapon \
				and unit.edge_distance_to(target) < unit.main_weapon.item.min_range
		if not is_inside and not is_too_close and not (unit.main_weapon and unit.main_weapon.can_reach(target)) \
				and not (may_step_out and _is_reachable_from_zone(unit, target)) \
				and not (may_fight_back and _is_hitting(target, unit)) \
				and (must_stay or _distance_to_zone(target) > chase_distance):
			continue
		var cost := unit.get_target_score(target)
		if not is_inside:
			cost += 1000.0 if _is_attacking_zone(target, unit.team) else 2000.0
		costs[target] = cost
	var targets := costs.keys()
	targets.sort_custom(func(a: BaseUnit, b: BaseUnit) -> bool: return costs[a] < costs[b])
	for target: BaseUnit in targets:
		# A melee unit needs room around its target.
		if not unit.fights_in_melee() or unit.melee_slot.has_free_spot(target):
			return target
	return null

## Sends `unit` to a place from where its knockback pushes an enemy out of the zone (see PushWalk).
## Returns whether it is going. Called when its skill is ready.
func go_to_push_spot(unit: BaseUnit) -> bool:
	return unit.push_walk.try_start(
			func(enemy: BaseUnit) -> bool: return _counts_for_zone(enemy) and _zone.has_unit(enemy),
			func(_enemy: BaseUnit, end: Vector3) -> bool: return not _zone.has_point(end),
			# From inside the zone, so it still counts for its side.
			_zone.has_point)

## What hitting `target` with a skill is worth because of where it stands.
func get_hit_bonus(target: BaseUnit) -> float:
	return HIT_INSIDE_BONUS if _counts_for_zone(target) and _zone.has_unit(target) else 0.0

## What a harmful `effect` of `caster` on `target` is worth because of the zone. Below 0 when it
## would help the other side.
func get_effect_bonus(effect: SkillEffect, caster: BaseUnit, target: BaseUnit) -> float:
	if not _counts_for_zone(target):
		return 0.0
	var is_inside := _zone.has_unit(target)
	if effect is KnockbackEffect:
		var end := (effect as KnockbackEffect).get_end(caster, target)
		if _zone.has_point(end) == is_inside:
			return 0.0
		return PUSH_OUT_BONUS if is_inside else -PUSH_OUT_BONUS
	if effect is RootEffect and not is_inside and target.current_state == BaseUnit.UnitState.MOVING:
		return ROOT_OUTSIDE_BONUS
	return 0.0

func get_heal_factor(ally: BaseUnit) -> float:
	return HEAL_INSIDE_FACTOR if _counts_for_zone(ally) and _zone.has_unit(ally) else 1.0

# Allies and neutral units do not count for holding the zone.
func _counts_for_zone(unit: BaseUnit) -> bool:
	return unit.team == Teams.Id.PLAYER or unit.team == Teams.Id.ENEMY

# Whether `unit` attacks somebody of `team` who is in the zone.
func _is_attacking_zone(unit: BaseUnit, team: Teams.Id) -> bool:
	return unit.current_state == BaseUnit.UnitState.ATTACKING \
			and _zone.has_unit(unit.attack_target) and unit.attack_target.team == team

# Whether `enemy` attacks `unit`, or a teammate of it in the zone, and is close enough to hit them.
# Using a skill in between does not change that, and neither does being too close for its weapon.
func _is_hitting(enemy: BaseUnit, unit: BaseUnit) -> bool:
	var target := enemy.attack_target
	if not BaseUnit.is_alive(target) or (enemy.current_state != BaseUnit.UnitState.ATTACKING \
			and enemy.current_state != BaseUnit.UnitState.USING_SKILL):
		return false
	return (target == unit or (target.team == unit.team and _zone.has_unit(target))) \
			and enemy.edge_distance_to(target) <= enemy.main_weapon.item.max_range

# Whether a unit that has to stay in the zone may leave it for enemies that hit it: only the last of
# its side, and not while the other side is about to win.
func _may_fight_back(unit: BaseUnit) -> bool:
	return unit.get_teammates().is_empty() and not _is_about_to_lose(unit.team)

# Holders stay, and so does everybody else while no holder is inside yet.
func _must_stay_inside(unit: BaseUnit) -> bool:
	if _is_holder(unit):
		return true
	return _zone.has_unit(unit) and not get_tree().get_nodes_in_group(Teams.group_name(unit.team)).any(
			func(other: BaseUnit) -> bool: return _is_holder(other) and _zone.has_unit(other))

# Whether a melee unit can stand in the zone and hit `target`, who is outside.
func _is_reachable_from_zone(unit: BaseUnit, target: BaseUnit) -> bool:
	return unit.fights_in_melee() and _distance_to_zone(target) <= unit.get_body_radius() \
			+ target.get_body_radius() + unit.main_weapon.item.max_range * MeleeSlot.RANGE_PART

func _is_holder(unit: BaseUnit) -> bool:
	return _holders.has(unit.get_instance_id())

# From the unit to the edge of the zone, on the ground. 0 inside.
func _distance_to_zone(unit: BaseUnit) -> float:
	var offset := unit.global_position - _zone.global_position
	offset.y = 0.0
	return maxf(offset.length() - _zone.radius, 0.0)

# The closest place in the zone where the unit fits: in the middle, or around it.
func _find_spot(unit: BaseUnit) -> Vector3:
	var center := unit.get_ground_below(_zone.global_position + Vector3.UP)
	var best := center
	var shortest := INF
	for i in SPOTS_AROUND + 1:
		var spot := center
		if i > 0:
			var offset := Vector3.FORWARD.rotated(Vector3.UP, TAU * i / SPOTS_AROUND)
			spot = unit.get_ground_below(center + offset * _zone.radius * SPOT_DISTANCE + Vector3.UP)
		var distance := spot.distance_to(unit.global_position)
		if distance < shortest and unit.is_spot_free(spot):
			best = spot
			shortest = distance
	return best
