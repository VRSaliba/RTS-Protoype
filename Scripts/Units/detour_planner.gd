class_name DetourPlanner
extends RefCounted
## Helps one walking unit get around units that are STANDING in its way. Godot's
## navigation paths only know the level, not the units, so calculating the path again
## would give the same path. Instead this picks a point beside the blocker, and the
## unit walks there first. BaseUnit creates one for itself.
##
## When both sides are closed (on a narrow ramp, for example), it looks for a longer way
## around, and when there is none the unit waits.
##
## Units that are walking are left to the NavigationAgent3D avoidance: they will
## probably be gone by the time this unit gets there.

## How close the unit has to get to a point beside a blocker, in meters. Stopping further
## away could leave it where the path still leads back to the blocker.
const POINT_REACHED_DISTANCE: float = 0.4
## Seconds between two looks at the path ahead.
const CHECK_INTERVAL: float = 0.2
## How many units standing side by side it tries to walk around.
const MAX_BLOCKERS: int = 8
## How many points in a row it may need on one side to get all the way around a blocker.
const MAX_STEPS_AROUND: int = 3
## The other side of a blocker has to be this much shorter to change sides, in meters.
const CHANGE_SIDE_GAIN: float = 2.0
## The unit it is walking around stays in the way until it has moved this far, in meters.
const LEFT_DISTANCE: float = 1.0
## Units higher or lower than this are on another level of the terrain, in meters.
const MAX_HEIGHT_DIFFERENCE: float = 1.5
## A unit that tries to walk but stays on the same spot for this many seconds counts as
## standing. When two units block each other, one of them waits twice as long, so only
## the other one walks away.
const JAMMED_TIME: float = 0.5
## A longer way around goes through a point at one of these distances from the blocker,
## in meters.
const LONG_WAY_DISTANCES: Array[float] = [3.0, 6.0, 9.0]
## How many points it tries at each of those distances.
const LONG_WAY_DIRECTIONS: int = 12
## How many longer ways it tries for one order. After that the unit only waits.
const MAX_LONG_WAYS: int = 4
## Seconds to wait before looking for a way again when there was none.
const NO_WAY_INTERVAL: float = 1.0

## True while the unit is walking to a point beside a blocker.
var active: bool = false
## True while that point is part of a longer way around.
var long_way: bool = false
## The unit in the way when no way around it was found, or null.
var blocked_by: BaseUnit = null
## Length of the path to the destination at the last check, in meters, as if no units
## were in the way.
var way_left: float = INF
## The side (-1 or 1) to pass the next unit in the way on, or 0 to take the shorter one. Melee
## units set it to the way they already walk around their target, so they do not turn back.
var preferred_side: int = 0

var _unit: BaseUnit
var _point: Vector3
# The side it goes around: -1 or 1, or 0 when it is not passing close by. It is kept until
# the way is free, also when the next unit of a group is in the way, so the unit does not
# hesitate between both sides.
var _side: int = 0
var _long_ways_tried: int = 0
# The unit it is walking around, and where that one was standing.
var _avoided: BaseUnit = null
var _avoided_position: Vector3
var _destination: Vector3
var _check_timer: float = 0.0

func _init(unit: BaseUnit) -> void:
	_unit = unit

func reset() -> void:
	_clear()
	_long_ways_tried = 0
	_check_timer = 0.0
	way_left = INF

func _clear() -> void:
	active = false
	long_way = false
	blocked_by = null
	_avoided = null
	_side = 0

## Where the unit should walk right now to get to `destination`: a point beside a
## blocker, or the destination itself. `target` is the unit it is walking to, if any
## (it does not count as being in the way), and `reach` is how close it has to get.
func get_goal(destination: Vector3, target: BaseUnit, reach: float, delta: float) -> Vector3:
	# A new order, not just a target that walks.
	if destination.distance_to(_destination) > 1.0:
		reset()
	_destination = destination
	
	var point_reached: bool = active \
			and _flat(_unit.global_position).distance_to(_flat(_point)) < POINT_REACHED_DISTANCE
	_check_timer -= delta
	if _check_timer <= 0.0 or point_reached:
		_check_timer = CHECK_INTERVAL
		_update(target, reach, point_reached)
	return _point if active else destination

## The path to `destination`, as if no units were in the way.
func get_route_to(destination: Vector3, from: Vector3) -> PackedVector3Array:
	return _route_to(destination, from)

## Whether no standing unit is in the way to `destination`.
func is_way_free(destination: Vector3) -> bool:
	return _first_blocker(_route_to(destination), INF) == null

## The unit standing on the spot this unit wants to walk to, or null.
func get_unit_standing_on(spot: Vector3) -> BaseUnit:
	for other in _standing_units():
		var covered := _clearance(other) - _unit.arrive_distance
		if _flat(spot).distance_to(_flat(other.global_position)) < covered:
			return other
	return null

## `spot`, or the closest place beside it where the unit fits when a standing unit is too
## close to it. A spot that is right on another unit stays the same: this unit then stops as
## soon as it gets to the other one (see get_unit_standing_on()).
func get_free_spot(spot: Vector3) -> Vector3:
	if get_unit_standing_on(spot) != null:
		return spot
	for other in _standing_units():
		var center := _flat(other.global_position)
		var offset := _flat(spot) - center
		if offset.length() < _clearance(other):
			var free := center + offset.normalized() * _clearance(other)
			return Vector3(free.x, spot.y, free.y)
	return spot

func _update(target: BaseUnit, reach: float, point_reached: bool) -> void:
	var route := _route_to(_destination)
	way_left = _length(route)
	# Finish a longer way around, instead of turning back halfway for a shorter one.
	if long_way and not point_reached and BaseUnit.is_alive(_avoided) \
			and _is_standing(_avoided) \
			and _first_blocker(_route_to(_point), INF) == null:
		return
	var blocker := _first_blocker(route, _unit.detour_look_ahead, target, reach)
	# The unit it is walking around still matters when it is further away than that.
	# Forgetting it too early would make this unit turn back.
	if blocker == null and active:
		var next_blocker := _first_blocker(route, INF, target, reach)
		if next_blocker != null and next_blocker == _avoided:
			blocker = next_blocker
	if blocker == null or (target == null and blocker == get_unit_standing_on(_destination)):
		_clear()
		return
	# Already walking around it, and that way is still free.
	if active and not point_reached and _first_blocker(_route_to(_point), INF) == null:
		return
	
	var kept_side := _side if _side != 0 else preferred_side
	var shortest := INF
	var best_side := 0
	# The side it already chose comes first. When that one has closed, the unit looks for a
	# longer way instead of turning back to the other side.
	var sides: Array[int] = [-1, 1]
	if kept_side == 1:
		sides = [1, -1]
	for side in sides:
		if side == -kept_side and best_side == 0:
			break
		var point := _point_beside(blocker, side, _unit.global_position)
		if point == Vector3.INF or not _leads_past(blocker, side, point, target, reach):
			continue
		var length := _length(_route_to(point)) + _length(_route_to(_destination, point))
		if side == kept_side:
			length -= CHANGE_SIDE_GAIN
		if length < shortest:
			shortest = length
			best_side = side
			_point = point
	_side = best_side
	long_way = best_side == 0 and _find_long_way(blocker, target, reach)
	active = best_side != 0 or long_way
	_avoided = blocker
	if _is_standing(blocker):
		_avoided_position = blocker.global_position
	blocked_by = null if active else blocker
	if not active:
		_check_timer = NO_WAY_INTERVAL

# Looks for the shortest free way to the destination through a point further away from
# `blocker`, and sets _point to it. False when there is none.
func _find_long_way(blocker: BaseUnit, target: BaseUnit, reach: float) -> bool:
	var map := _unit.nav_agent.get_navigation_map()
	if _long_ways_tried >= MAX_LONG_WAYS:
		return false
	var shortest := INF
	for distance in LONG_WAY_DISTANCES:
		for i in LONG_WAY_DIRECTIONS:
			var direction := Vector3.FORWARD.rotated(Vector3.UP, TAU * i / LONG_WAY_DIRECTIONS)
			var point := NavigationServer3D.map_get_closest_point(map, blocker.global_position + direction * distance)
			var first_part := _route_to(point)
			if _length(first_part) <= POINT_REACHED_DISTANCE:
				continue
			var second_part := _route_to(_destination, point)
			var length := _length(first_part) + _length(second_part)
			if length >= shortest or _first_blocker(first_part, INF) != null:
				continue
			# Units further away are dealt with once this unit gets there.
			var next_blocker := _first_blocker(second_part, INF, target, reach)
			if next_blocker != null and next_blocker.ground_distance_to(blocker) <= LONG_WAY_DISTANCES.max():
				continue
			shortest = length
			_point = point
	if shortest == INF:
		return false
	_long_ways_tried += 1
	return true

# True when going on from `point`, on the same side, gets past `blocker`. The ground beside
# a ramp, for example, only leads back to the unit that blocks the ramp.
func _leads_past(blocker: BaseUnit, side: int, point: Vector3, target: BaseUnit, reach: float) -> bool:
	for step in MAX_STEPS_AROUND:
		if _first_blocker(_route_to(_destination, point), INF, target, reach) != blocker:
			return true
		point = _point_beside(blocker, side, point)
		if point == Vector3.INF:
			return false
	return false

# A point that leads past `blocker` on one side and can be reached from `start`, or
# Vector3.INF if that side is closed. When another unit stands in the way there, it goes
# around that one too.
func _point_beside(blocker: BaseUnit, side: int, start: Vector3) -> Vector3:
	var from := _flat(start)
	var map := _unit.nav_agent.get_navigation_map()
	var floor_height := _unit.get_ground_below(start).y
	var passed: Array[BaseUnit] = []
	while blocker != null:
		if passed.has(blocker) or passed.size() >= MAX_BLOCKERS:
			return Vector3.INF
		passed.append(blocker)
		# The straight line that just touches the circle to keep around the blocker.
		var offset := _flat(blocker.global_position) - from
		var clearance := _clearance(blocker)
		var distance := maxf(offset.length(), clearance)
		var angle := asin(clearance / distance)
		# Aim a little past the blocker, so the way onward is free from there.
		var length := sqrt(distance * distance - clearance * clearance) \
				+ _unit.arrive_distance + 0.5
		var point := from + offset.normalized().rotated(angle * side) * length
		
		var wanted := Vector3(point.x, floor_height, point.y)
		var reachable := NavigationServer3D.map_get_closest_point(map, wanted)
		if _flat(reachable).distance_to(point) > 0.5:
			return Vector3.INF  # inside a wall
		var route := _route_to(reachable, start)
		if _length(route) > length * 1.5:
			return Vector3.INF  # behind a wall
		blocker = _first_blocker(route, INF)
		if blocker == null:
			return reachable
	return Vector3.INF

# The first standing unit that `route` runs into within `look_ahead` meters, or null.
func _first_blocker(route: PackedVector3Array, look_ahead: float, target: BaseUnit = null,
		reach: float = 0.0) -> BaseUnit:
	var standing := _standing_units()
	standing.erase(target)
	var start := _flat(route[0]) if not route.is_empty() else Vector2.ZERO
	var walked := 0.0
	for i in range(1, route.size()):
		var from := _flat(route[i - 1])
		var to := _flat(route[i])
		var first: BaseUnit = null
		var first_distance := look_ahead - walked
		for other in standing:
			var center := _flat(other.global_position)
			var closest := Geometry2D.get_closest_point_to_segment(center, from, to)
			var distance := from.distance_to(closest)
			var sideways := center.distance_to(closest)
			# The route starts right next to it and only leads away from it.
			if sideways > center.distance_to(start) - 0.05:
				continue
			if sideways >= _clearance(other) - _unit.detour_gap * 0.5 or distance >= first_distance:
				continue
			# Where the two bodies would touch. Past the point where the unit stops
			# anyway (close enough to its target), it does not matter.
			var touching := _clearance(other) - _unit.detour_gap
			var contact := closest - from.direction_to(to) * sqrt(maxf(touching * touching - sideways * sideways, 0.0))
			if contact.distance_to(_flat(route[-1])) >= reach:
				first = other
				first_distance = distance
		if first != null:
			return first
		walked += from.distance_to(to)
		if walked > look_ahead:
			break
	return null

func _standing_units() -> Array[BaseUnit]:
	var result: Array[BaseUnit] = []
	for other: BaseUnit in _unit.get_tree().get_nodes_in_group("all_units"):
		if other != _unit and BaseUnit.is_alive(other) and _is_standing(other) \
				and absf(other.global_position.y - _unit.global_position.y) < MAX_HEIGHT_DIFFERENCE:
			result.append(other)
	return result

func _is_standing(other: BaseUnit) -> bool:
	# The one it is already walking around may still be shuffling on the spot.
	if other == _avoided and other.global_position.distance_to(_avoided_position) < LEFT_DISTANCE:
		return true
	var jammed_time := JAMMED_TIME
	if other.get_instance_id() < _unit.get_instance_id():
		jammed_time *= 2.0
	if other.stuck_seconds >= jammed_time:
		return true
	# A unit with a move order is going to walk, even if it has not taken a step yet.
	return not other.is_walking and other.current_state != BaseUnit.UnitState.MOVING

# How far this unit's center should stay from the center of `other`.
func _clearance(other: BaseUnit) -> float:
	return _unit.get_body_radius() + other.get_body_radius() + _unit.detour_gap

func _route_to(destination: Vector3, from: Vector3 = _unit.global_position) -> PackedVector3Array:
	from = _unit.get_ground_below(from)
	return NavigationServer3D.map_get_path(_unit.nav_agent.get_navigation_map(), from, destination,
			true, _unit.nav_agent.navigation_layers)

func _length(route: PackedVector3Array) -> float:
	var length := 0.0
	for i in range(1, route.size()):
		length += route[i - 1].distance_to(route[i])
	return length

func _flat(position: Vector3) -> Vector2:
	return Vector2(position.x, position.z)
