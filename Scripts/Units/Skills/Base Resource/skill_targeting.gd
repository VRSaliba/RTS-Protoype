class_name SkillTargeting
extends RefCounted
## Answers one question for every kind of skill: "which units does this skill
## affect right now?". The Skill button, the area preview, the highlights and
## the moment the effect happens all use it, so they always agree.
##
## Height counts for ranges and areas, so they are round to all sides, up and down too. Skills that
## pick single units also need to see them. Areas only need the range.

## How far apart the places are that clamp_aim_point() tries, in meters.
const AIM_STEP: float = 0.25

class Result:
	## The units the skill hits.
	var targets: Array[BaseUnit] = []
	## Everyone its effects are applied to. This can leave out targets that no effect is
	## for, and include the caster.
	var units: Array[BaseUnit] = []
	## The center of the skill on the ground.
	var point: Vector3 = Vector3.ZERO

## `chosen_unit` is used by CHOOSE_UNIT, `aim_point` by CHOOSE_AREA. AUTO_CAST
## ignores both.
static func resolve(skill: ActiveSkillData, caster: BaseUnit, chosen_unit: BaseUnit,
		aim_point: Vector3) -> Result:
	var result := Result.new()
	result.point = caster.global_position
	# Whether the skill has somebody to hit or somewhere to happen.
	var found: bool = true
	match skill.target_mode:
		ActiveSkillData.TargetMode.CHOOSE_UNIT:
			found = is_valid_choice(skill, caster, chosen_unit)
			if found:
				result.targets.append(chosen_unit)
				result.point = chosen_unit.global_position
		ActiveSkillData.TargetMode.CHOOSE_AREA:
			var point := clamp_aim_point(skill, caster, aim_point)
			result.point = point
			result.targets = units_in_area(skill, caster, point)
		ActiveSkillData.TargetMode.AUTO_CAST:
			# An area needs only the unit in its middle.
			var count: int = 1 if skill.area_of_effect else skill.auto_target_count
			var picked: Array[BaseUnit] = _pick_auto_units(skill, caster, count)
			found = not picked.is_empty()
			if found:
				result.point = picked[0].global_position
				result.targets = units_in_area(skill, caster, result.point) if skill.area_of_effect else picked
	if found:
		result.units = skill.get_affected_units(caster, result.targets)
	return result

## Whether `unit` is a valid pick for a CHOOSE_UNIT skill (alive, on the right side,
## and somebody the skill has an effect for).
static func is_valid_choice(skill: ActiveSkillData, caster: BaseUnit, unit: BaseUnit) -> bool:
	if not BaseUnit.is_alive(unit) or not skill.can_affect(caster, unit):
		return false
	var allied: bool = Diplomacy.is_allied(caster.team, unit.team)
	if skill.choose_side == ActiveSkillData.ChooseSide.ALLY:
		return allied
	return not allied

## Whether `unit` is in range of the caster's skill, and in sight if the skill targets single units.
static func can_reach(skill: ActiveSkillData, caster: BaseUnit, unit: BaseUnit) -> bool:
	return caster.edge_distance_to(unit) <= skill.get_range() and (skill.is_area() or caster.can_see(unit))

## For CHOOSE_AREA circles the aimed point cannot be farther than the skill's range from
## the caster's feet. A point too far away, or too high or low, becomes the last place on the ground
## in its direction that is in range. Other shapes start at the caster, so nothing is limited.
static func clamp_aim_point(skill: ActiveSkillData, caster: BaseUnit, point: Vector3) -> Vector3:
	if skill.target_mode != ActiveSkillData.TargetMode.CHOOSE_AREA \
			or skill.area_shape != ActiveSkillData.AreaShape.CIRCLE or not skill.has_range:
		return point
	# The point can be the middle of a unit's body.
	point.y = caster.get_ground_height(point)
	var reach := skill.get_range()
	var feet := caster.global_position + Vector3.DOWN * caster.get_body_height() / 2.0
	if feet.distance_to(point) <= reach:
		return point
	var offset := Vector3(point.x - feet.x, 0.0, point.z - feet.z)
	var distance := minf(offset.length(), reach)
	while distance > 0.0:
		var spot := caster.find_ground(feet + offset.normalized() * distance, reach, reach)
		# A little more than the range, because the feet are never exactly on the ground.
		if spot != Vector3.INF and feet.distance_to(spot) <= reach + 0.05:
			return spot
		distance -= AIM_STEP
	return feet

## The radius of the circle around the caster that shows how far the skill reaches. 0 when
## there is nothing to show: the skill only targets the caster, or it reaches any distance.
static func range_radius(skill: ActiveSkillData, caster: BaseUnit) -> float:
	var on_self: bool = skill.target_mode == ActiveSkillData.TargetMode.AUTO_CAST \
			and skill.auto_target_side == ActiveSkillData.AutoTargetSide.SELF
	if on_self and not skill.area_of_effect:
		return 0.0
	var is_circle: bool = skill.area_shape == ActiveSkillData.AreaShape.CIRCLE
	# These areas start at the caster, so only their size matters.
	if on_self or (skill.needs_area_aim() and not is_circle):
		return skill.area_radius if is_circle else skill.area_length
	if not skill.has_range:
		return 0.0
	if skill.needs_area_aim():
		return skill.cast_range
	# Measured from body edge to body edge: a unit is in range when its body touches the circle.
	return skill.cast_range + caster.get_body_radius()

## The direction cones and rectangles point in, on the ground. Falls back to the
## way the caster faces when the point is right on top of it.
static func area_direction(from: Vector3, point: Vector3, fallback_forward: Vector3) -> Vector2:
	var offset := _flat(point) - _flat(from)
	if offset.length() < 0.01:
		offset = _flat(fallback_forward)
	if offset.length() < 0.001:
		offset = Vector2(0.0, -1.0)
	return offset.normalized()

## Every living unit inside the skill's area that it has an effect for. The caster is left
## out, so effects reach it only through their "Affects Caster" setting, unless the skill
## may target the caster (Include Caster) or it is a circle the player aims (CHOOSE_AREA):
## standing inside that circle counts, as an ally. Cones and rectangles start at the caster,
## so they would always include it.
static func units_in_area(skill: ActiveSkillData, caster: BaseUnit, point: Vector3) -> Array[BaseUnit]:
	var result: Array[BaseUnit] = []
	var direction := area_direction(caster.global_position, point, caster.global_transform.basis.z)
	var caster_counts: bool = skill.can_auto_target_caster() \
			or (skill.needs_area_aim() and skill.area_shape == ActiveSkillData.AreaShape.CIRCLE)
	for unit in living_units(caster):
		if (unit != caster or caster_counts) and skill.can_affect(caster, unit) \
				and _inside_shape(skill, caster, point, direction, unit):
			result.append(unit)
	return result

## Every living unit within `radius` meters of `caster`, from body edge to body edge, without the caster.
static func units_around(caster: BaseUnit, radius: float) -> Array[BaseUnit]:
	var result: Array[BaseUnit] = []
	for unit in living_units(caster):
		if unit != caster and caster.edge_distance_to(unit) <= radius:
			result.append(unit)
	return result

## Every living unit a shot of `item` (a weapon with an area) hits when it lands at `point`,
## flying in `direction`: all except the shooter's own team and its allies.
static func units_in_weapon_area(item: ItemData, shooter: BaseUnit, point: Vector3,
		direction: Vector2) -> Array[BaseUnit]:
	var result: Array[BaseUnit] = []
	for unit in living_units(shooter):
		if not Diplomacy.is_allied(shooter.team, unit.team) \
				and _inside_area(unit, point, direction, item.area_shape, item.area_radius,
						item.area_length, item.area_width, item.area_angle):
			result.append(unit)
	return result

# --- Internals ---------------------------------------------------------------

static func _inside_shape(skill: ActiveSkillData, caster: BaseUnit, point: Vector3,
		direction: Vector2, unit: BaseUnit) -> bool:
	# Cones and rectangles start at the caster.
	if skill.area_shape != ActiveSkillData.AreaShape.CIRCLE:
		point = caster.global_position
	return _inside_area(unit, point, direction, skill.area_shape, skill.area_radius,
			skill.area_length, skill.area_width, skill.area_angle)

# Whether the body of `unit` touches an area. A circle has its middle at `origin`; cones and
# rectangles start there and point in `direction`.
static func _inside_area(unit: BaseUnit, origin: Vector3, direction: Vector2,
		shape: ActiveSkillData.AreaShape, area_radius: float, area_length: float,
		area_width: float, area_angle: float) -> bool:
	var radius: float = unit.get_body_radius()
	var offset := _flat(unit.global_position) - _flat(origin)
	var distance := offset.length()
	# How far the body is above or below the origin. 0 when the origin is as high as a part of it.
	var height_gap := maxf(absf(unit.global_position.y - origin.y) - unit.get_body_height() / 2.0, 0.0)
	match shape:
		ActiveSkillData.AreaShape.CIRCLE:
			return Vector2(maxf(distance - radius, 0.0), height_gap).length() <= area_radius
		ActiveSkillData.AreaShape.CONE:
			if Vector2(maxf(distance - radius, 0.0), height_gap).length() > area_length:
				return false
			if distance <= radius:
				return true
			var angle := acos(clampf(direction.dot(offset / distance), -1.0, 1.0))
			# A unit's size makes it count a little beyond the cone's edge.
			var slack := asin(clampf(radius / distance, 0.0, 1.0))
			return angle <= deg_to_rad(area_angle * 0.5) + slack
		ActiveSkillData.AreaShape.RECTANGLE:
			var forward := offset.dot(direction)
			var side := absf(offset.dot(Vector2(-direction.y, direction.x)))
			return forward >= -radius \
					and Vector2(maxf(forward - radius, 0.0), height_gap).length() <= area_length \
					and side <= area_width * 0.5 + radius
	return false

# Automatic picks for AUTO_CAST: the targets, or the unit in the middle of the area.
static func _pick_auto_units(skill: ActiveSkillData, caster: BaseUnit, count: int) -> Array[BaseUnit]:
	if skill.auto_target_side == ActiveSkillData.AutoTargetSide.SELF:
		return [caster]
	
	var candidates: Array[BaseUnit] = []
	var want_allies: bool = skill.auto_target_side == ActiveSkillData.AutoTargetSide.ALLY
	for unit in living_units(caster):
		if unit == caster and not skill.can_auto_target_caster():
			continue
		if Diplomacy.is_allied(caster.team, unit.team) != want_allies:
			continue
		if not can_reach(skill, caster, unit):
			continue
		# The middle of an area may be anyone, but single targets must be worth picking.
		if not skill.is_area() and not skill.can_affect(caster, unit):
			continue
		candidates.append(unit)
	
	candidates.sort_custom(func(a: BaseUnit, b: BaseUnit) -> bool:
		return comes_first(caster, a, b, skill.auto_target_order))
	
	if skill.auto_target_order == ActiveSkillData.AutoTargetOrder.CURRENT_TARGET and not want_allies \
			and BaseUnit.is_alive(caster.attack_target):
		# The skill is meant for this unit, so out of reach it goes to nobody else.
		if not candidates.has(caster.attack_target):
			return []
		candidates.erase(caster.attack_target)
		candidates.push_front(caster.attack_target)
	
	return candidates.slice(0, count)

## Whether `a` is a better pick than `b` for `caster`, in this order. Skills and weapons that
## pick their own targets both use it. CURRENT_TARGET counts as CLOSEST here.
static func comes_first(caster: BaseUnit, a: BaseUnit, b: BaseUnit,
		order: ActiveSkillData.AutoTargetOrder) -> bool:
	# Among allies, the caster's own team comes before the teams allied with it.
	if (a.team == caster.team) != (b.team == caster.team):
		return a.team == caster.team
	var highest_health: bool = order == ActiveSkillData.AutoTargetOrder.HIGHEST_HEALTH
	if highest_health or order == ActiveSkillData.AutoTargetOrder.LOWEST_HEALTH:
		var health_a := a.get_health_ratio()
		var health_b := b.get_health_ratio()
		if health_a != health_b:
			return health_a > health_b if highest_health else health_a < health_b
		var points_a := a.base_stats.current_health_points
		var points_b := b.base_stats.current_health_points
		if points_a != points_b:
			return points_a > points_b if highest_health else points_a < points_b
	var distance_a := caster.edge_distance_to(a)
	var distance_b := caster.edge_distance_to(b)
	if order == ActiveSkillData.AutoTargetOrder.FURTHEST:
		return distance_a > distance_b
	return distance_a < distance_b

## Every living unit of every team, the caster included.
static func living_units(caster: BaseUnit) -> Array[BaseUnit]:
	var result: Array[BaseUnit] = []
	for team: Teams.Id in Teams.Id.values():
		result.append_array(caster.get_living_units(team))
	return result

static func _flat(position: Vector3) -> Vector2:
	return Vector2(position.x, position.z)
