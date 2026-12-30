class_name MeleeSlot
extends RefCounted
## The spot around its target that one melee unit attacks from. Every attacker takes a
## spot of its own, so they surround the target instead of all walking to its middle.
## BaseUnit creates one for itself. Only units whose main weapon is melee use it.
##
## There is no list of taken spots: each unit remembers its own, and the others look at
## the units that attack the same target. A spot is free again as soon as its unit dies
## or gets another order.
##
## To get to a spot behind the target, the unit walks along a circle just outside the
## other attackers. Spots it cannot get to that way do not count as free,
## but after waiting a moment it looks for a longer way to the target (see long_way).

## Seconds between two checks of the spot.
const CHECK_INTERVAL: float = 0.25
## How many spots around the target it looks at.
const DIRECTIONS: int = 36
## Free space to leave between two attackers, in meters.
const GAP: float = 0.05
## How far into the attack range the spots are: 0 is right against the target, 1 is as far
## away as the unit can still hit from. Further away there is room for more attackers.
const RANGE_PART: float = 0.7
## How close to its spot the unit has to get, in meters.
const REACHED_DISTANCE: float = 0.15
## Another spot has to be this much closer to walk to before the unit changes, in meters.
const CHANGE_GAIN: float = 2.0
## A unit takes a spot that another one is still walking to when it is this much closer to
## it, in meters.
const CLOSER_DISTANCE: float = 0.5
## How far ahead on the circle the unit aims while it walks around, in degrees.
const WALK_AROUND_STEP: float = 35.0

## Seconds without a spot before the unit looks for a longer way to the target.
const LONG_WAY_DELAY: float = 1.0
## Seconds to wait before trying again what did not work: a spot the unit could not get to,
## or a longer way.
const RETRY_DELAY: float = 5.0

## True while the unit has a spot.
var taken: bool = false
## True once the unit stands where it can attack from.
var reached: bool = false
## True while there is room around the target, but the unit cannot get to it along the
## circle. It then walks to the target itself, so that DetourPlanner looks for another way.
var long_way: bool = false
## True when the unit looked for a spot and found none that it can get to.
var is_full: bool = false

var _unit: BaseUnit
var _target: BaseUnit
# Where the spot is, seen from the target. It moves along with the target.
var _offset: Vector3
# Which way around the other attackers it walks: -1 or 1, or 0 when neither is open.
var _side: int = 0
# Where the unit gets to the circle, seen from the target, and how far along the circle it
# can walk from there to each side (-1 and 1), in radians.
var _entry: Vector2
# True when the unit is inside the circle already, and can stay inside on its way.
var _inside_circle: bool = false
var _open_angle: Dictionary[int, float] = {-1: 0.0, 1: 0.0}
var _check_timer: float = 0.0
# Whether any spot is free, also one that the unit cannot get to.
var _has_room: bool = false
var _long_way_timer: float = LONG_WAY_DELAY
# While this runs, the unit only takes a spot when nobody stands in the way to it.
var _blocked_timer: float = 0.0

func _init(unit: BaseUnit) -> void:
	_unit = unit

func release() -> void:
	taken = false
	reached = false
	long_way = false
	is_full = false
	_side = 0
	_check_timer = 0.0
	_long_way_timer = LONG_WAY_DELAY
	_blocked_timer = 0.0

## Where the spot is right now.
func get_position() -> Vector3:
	return _target.global_position + _offset

## The side on which to pass units in the way, so that the unit keeps walking the same way
## around the target. Seen from the unit instead of the target, the sides are swapped.
func get_detour_side() -> int:
	return -_side

## Keeps the spot around `target` up to date, and looks for one when the unit has none.
func update(target: BaseUnit, delta: float) -> void:
	if target != _target:
		release()
		_target = target
	var in_range := _can_hit_from(_unit.global_position)
	if reached and in_range:
		return
	if reached:
		release()  # the target walked away
	# In range and not in anyone's way: attack from here.
	if in_range and _is_free(_unit.global_position):
		_stay_here()
		return
	
	_check_timer -= delta
	_blocked_timer -= delta
	if not taken:
		_long_way_timer -= delta
	if _unit.is_way_blocked() or _unit.stuck_seconds >= _unit.stuck_time:
		if long_way:
			_long_way_timer = RETRY_DELAY
		elif taken:
			_blocked_timer = RETRY_DELAY
			_check_timer = 0.0
	if _check_timer <= 0.0:
		_check_timer = CHECK_INTERVAL
		var spot := _find_spot()
		taken = spot != Vector3.INF \
				and (not (long_way or _blocked_timer > 0.0) or _unit.is_way_free(spot))
		if taken:
			_offset = spot - _target.global_position
			_side = _choose_side(_entry.angle_to(_flat(_offset)))
			_long_way_timer = LONG_WAY_DELAY
		long_way = not taken and _has_room and _long_way_timer <= 0.0
		is_full = not taken and not long_way
	# Squeezed in between others: good enough when the unit cannot get any closer.
	if taken and in_range and (_flat_distance(_unit.global_position, get_position()) <= REACHED_DISTANCE
			or _unit.stuck_seconds >= DetourPlanner.JAMMED_TIME):
		_stay_here()

## Whether the unit could get a spot around `target`.
func has_free_spot(target: BaseUnit) -> bool:
	var other_slot := MeleeSlot.new(_unit)
	other_slot._target = target
	return other_slot._find_spot() != Vector3.INF

## Where to walk right now to get to the spot: straight to it, or along the circle when the
## target or other attackers are in between.
func get_walk_position() -> Vector3:
	var spot := get_position()
	if _side == 0 or _unit.is_way_free(spot):
		return spot
	var from := _entry
	if _inside_circle:
		from = _flat(_unit.global_position - _target.global_position)
	var angle := from.angle_to(_flat(_offset))
	if absf(angle) <= _step() * 0.5:
		return spot
	var step := minf(_step(), _angle_to_side(angle, _side))
	# As far ahead as it can walk without running into anyone. From inside the circle, that
	# may be straight out.
	var parts: Array[float] = [1.0, 0.7, 0.4]
	if from.length() < _circle_radius() - REACHED_DISTANCE:
		parts.append(0.0)
	for part in parts:
		var point := _point_on_circle(from.angle() + step * part * _side)
		if _unit.is_way_free(point):
			return point
	return _point_on_circle(from.angle() + step * _side)

func _stay_here() -> void:
	taken = true
	is_full = false
	reached = true
	_offset = _unit.global_position - _target.global_position

# The free spot that is the shortest walk away, or Vector3.INF. The unit only leaves the
# spot it already has for one that is clearly closer.
func _find_spot() -> Vector3:
	_look_around()
	# Around the target itself, also when it is over water and the closest ground is beside it.
	var ground := _target.global_position
	ground.y = _unit.get_ground_below(ground).y
	var distance := _unit.get_body_radius() + _target.get_body_radius() \
			+ _unit.main_weapon.item.max_range * RANGE_PART
	var best := Vector3.INF
	var shortest := INF
	_has_room = false
	if taken:
		var own_length := _walk_length(get_position())
		if own_length < INF and _is_walkable(get_position()) and _is_free(get_position()) \
				and _can_hit_from(_unit.get_center_at(_ground_at(get_position()))):
			best = get_position()
			shortest = own_length - CHANGE_GAIN
	for i in DIRECTIONS:
		var spot := ground + Vector3.FORWARD.rotated(Vector3.UP, TAU * i / DIRECTIONS) * distance
		if not _is_walkable(spot) or not _is_free(spot) \
				or not _can_hit_from(_unit.get_center_at(_ground_at(spot))):
			continue
		_has_room = true
		var length := _walk_length(spot)
		if length < shortest:
			shortest = length
			best = _ground_at(spot)
	return best

# Whether the target is in range and in sight with the middle of the unit's body at `center`.
func _can_hit_from(center: Vector3) -> bool:
	return _unit.edge_distance_to(_target, center) <= _unit.main_weapon.item.max_range \
			and _unit.main_weapon.has_sight(_target, center)

# How far the unit has to walk along the circle to get to `spot`, or INF if it cannot.
func _walk_length(spot: Vector3) -> float:
	var angle := _entry.angle_to(_flat(spot - _target.global_position))
	var side := _choose_side(angle)
	if side != 0:
		var length := _angle_to_side(angle, side)
		var end := _point_on_circle(_entry.angle() + minf(length, _open_angle[side]) * side)
		if _is_next_to(end, _ground_at(spot)):
			return length * _circle_radius()
	return _flat_distance(_unit.global_position, spot) if _unit.is_way_free(spot) else INF

# The side (-1 or 1) to walk to for something `angle` further on the circle: the one it
# already walks to if that still works, then the shorter one. 0 when both are closed.
func _choose_side(angle: float) -> int:
	var shorter := 1 if angle > 0.0 else -1
	for side: int in [_side, shorter, -shorter]:
		# From the end of the open part it is only a small step further to the spot.
		if side != 0 and _angle_to_side(angle, side) <= _open_angle[side] + _step() * 0.5:
			return side
	return 0

# How far `angle` is when walking to one side only, from 0 to a full circle.
func _angle_to_side(angle: float, side: int) -> float:
	return fposmod(angle * side, TAU)

# Works out where the unit gets to the circle, and how far it is open to both sides.
func _look_around() -> void:
	var center := _flat(_target.global_position)
	var radius := _circle_radius()
	_entry = _flat(_unit.global_position) - center
	_inside_circle = true
	var route := _unit.get_route_to(_target.global_position)
	for i in range(route.size() - 1, 0, -1):
		var from := _flat(route[i - 1])
		var part := Geometry2D.segment_intersects_circle(from, _flat(route[i]), center, radius)
		if part >= 0.0:
			_entry = from.lerp(_flat(route[i]), part) - center
			_inside_circle = false
			break
	
	var step := _step() * 0.5
	# On a ramp beside the target, for example, the circle leads nowhere.
	if not _is_next_to(_point_on_circle(_entry.angle()), _ground_at(_target.global_position)):
		_open_angle = {-1: -TAU, 1: -TAU}
		return
	for side: int in [-1, 1]:
		_open_angle[side] = 0.0
		var previous := _point_on_circle(_entry.angle())
		while _open_angle[side] < TAU:
			var angle := _entry.angle() + (_open_angle[side] + step) * side
			var point := _point_on_circle(angle)
			if _flat(point).distance_to(center + Vector2.from_angle(angle) * radius) > GAP \
					or not _is_free(point) or not _is_next_to(previous, point):
				break
			previous = point
			_open_angle[side] += step

func _step() -> float:
	return deg_to_rad(WALK_AROUND_STEP)

# Whether the walk between two points is about as short as it looks from above. It is not
# when one of them is on top of a ramp and the other on the ground beside it.
func _is_next_to(from: Vector3, to: Vector3) -> bool:
	var route := _unit.get_route_to(to, from)
	var length := 0.0
	for i in range(1, route.size()):
		length += route[i - 1].distance_to(route[i])
	return length <= from.distance_to(to) * 1.5

# Just outside the attackers that stand as far from the target as they can.
func _circle_radius() -> float:
	return _target.get_body_radius() + _unit.main_weapon.item.max_range \
			+ _unit.get_body_radius() * 3.0 + _unit.detour_gap

func _point_on_circle(angle: float) -> Vector3:
	var direction := Vector2.from_angle(angle) * _circle_radius()
	return _ground_at(_target.global_position + Vector3(direction.x, 0.0, direction.y))

func _is_walkable(spot: Vector3) -> bool:
	return _flat_distance(_ground_at(spot), spot) <= GAP

# The walkable point straight above or below `spot`, which on a slope may be higher than
# the target. The closest one when there is none.
func _ground_at(spot: Vector3) -> Vector3:
	var height := Vector3.UP * DetourPlanner.MAX_HEIGHT_DIFFERENCE
	return NavigationServer3D.map_get_closest_point_to_segment(
			_unit.nav_agent.get_navigation_map(), spot + height, spot - height)

# True when no other unit stands on `spot` or has taken it to attack the same target.
func _is_free(spot: Vector3) -> bool:
	for other: BaseUnit in _unit.get_tree().get_nodes_in_group("all_units"):
		if other == _unit or other == _target or not BaseUnit.is_alive(other):
			continue
		var other_position := other.global_position
		if other.current_state == BaseUnit.UnitState.ATTACKING and other.attack_target == _target \
				and other.fights_in_melee():
			if not other.melee_slot.taken:
				continue  # it is still waiting for a spot itself
			other_position = other.melee_slot.get_position()
			# Spots that are not reached yet go to the unit that is clearly closer.
			if not other.melee_slot.reached and _flat_distance(_unit.global_position, spot) \
					< _flat_distance(other.global_position, other_position) - CLOSER_DISTANCE:
				continue
		elif other.is_walking or other.current_state == BaseUnit.UnitState.MOVING:
			continue
		if absf(other_position.y - spot.y) < DetourPlanner.MAX_HEIGHT_DIFFERENCE \
				and _flat_distance(other_position, spot) < _unit.get_body_radius() + other.get_body_radius() + GAP:
			return false
	return true

func _flat(vector: Vector3) -> Vector2:
	return Vector2(vector.x, vector.z)

func _flat_distance(from: Vector3, to: Vector3) -> float:
	return _flat(from).distance_to(_flat(to))
