class_name SkillTargeting
extends RefCounted
## Answers one question for every kind of skill: "which units does this skill
## affect right now?". The Skill button, the area preview, the highlights and
## the moment the effect happens all use it, so they always agree.
##
## Distances are measured on the ground (height is ignored).

class Result:
	## The units the skill hits.
	var targets: Array[BaseUnit] = []
	## Everyone its effects are applied to. This can leave out targets that no effect is
	## for, and include the caster.
	var units: Array[BaseUnit] = []
	## The center of the skill on the ground.
	var point: Vector3 = Vector3.ZERO

## `chosen_unit` is used by CHOOSE_UNIT, `aim_point` by CHOOSE_AREA. The other
## modes ignore both.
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
		ActiveSkillData.TargetMode.AUTO_UNITS:
			result.targets = _pick_auto_units(skill, caster, skill.auto_count)
			found = not result.targets.is_empty()
			if found:
				result.point = result.targets[0].global_position
		ActiveSkillData.TargetMode.AUTO_AREA:
			var centers: Array[BaseUnit] = _pick_auto_units(skill, caster, 1)
			found = not centers.is_empty()
			if found:
				result.point = centers[0].global_position
				result.targets = units_in_area(skill, caster, result.point)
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

## For CHOOSE_AREA circles the aimed point cannot be farther than the skill's range from
## the caster. Other shapes start at the caster, so nothing is limited.
static func clamp_aim_point(skill: ActiveSkillData, caster: BaseUnit, point: Vector3) -> Vector3:
	if skill.target_mode != ActiveSkillData.TargetMode.CHOOSE_AREA \
			or skill.area_shape != ActiveSkillData.AreaShape.CIRCLE:
		return point
	var origin := _flat(caster.global_position)
	var offset := _flat(point) - origin
	if offset.length() <= skill.get_range():
		return point
	var limited := origin + offset.normalized() * skill.get_range()
	return Vector3(limited.x, point.y, limited.y)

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
## out: effects reach it through their "Affects Caster" setting.
static func units_in_area(skill: ActiveSkillData, caster: BaseUnit, point: Vector3) -> Array[BaseUnit]:
	var result: Array[BaseUnit] = []
	var direction := area_direction(caster.global_position, point, caster.global_transform.basis.z)
	for unit in living_units(caster):
		if unit != caster and skill.can_affect(caster, unit) \
				and _inside_shape(skill, caster, point, direction, unit):
			result.append(unit)
	return result

# --- Internals ---------------------------------------------------------------

static func _inside_shape(skill: ActiveSkillData, caster: BaseUnit, point: Vector3,
		direction: Vector2, unit: BaseUnit) -> bool:
	var radius: float = unit.get_body_radius()
	match skill.area_shape:
		ActiveSkillData.AreaShape.CIRCLE:
			return (_flat(unit.global_position) - _flat(point)).length() <= skill.area_radius + radius
		ActiveSkillData.AreaShape.CONE:
			var cone_offset := _flat(unit.global_position) - _flat(caster.global_position)
			var distance := cone_offset.length()
			if distance > skill.area_length + radius:
				return false
			if distance <= radius:
				return true
			var angle := acos(clampf(direction.dot(cone_offset / distance), -1.0, 1.0))
			# A unit's size makes it count a little beyond the cone's edge.
			var slack := asin(clampf(radius / distance, 0.0, 1.0))
			return angle <= deg_to_rad(skill.area_angle * 0.5) + slack
		ActiveSkillData.AreaShape.RECTANGLE:
			var rect_offset := _flat(unit.global_position) - _flat(caster.global_position)
			var forward := rect_offset.dot(direction)
			var side := absf(rect_offset.dot(Vector2(-direction.y, direction.x)))
			return forward >= -radius and forward <= skill.area_length + radius \
					and side <= skill.area_width * 0.5 + radius
	return false

# Automatic picks for AUTO_UNITS (and for the center unit of AUTO_AREA).
static func _pick_auto_units(skill: ActiveSkillData, caster: BaseUnit, count: int) -> Array[BaseUnit]:
	if skill.auto_side == ActiveSkillData.AutoSide.SELF:
		return [caster]
	
	var candidates: Array[BaseUnit] = []
	var want_allies: bool = skill.auto_side == ActiveSkillData.AutoSide.ALLY
	for unit in living_units(caster):
		if unit == caster:
			continue
		if Diplomacy.is_allied(caster.team, unit.team) != want_allies:
			continue
		if caster.edge_distance_to(unit) > skill.get_range():
			continue
		# The middle of an area may be anyone, but single targets must be worth picking.
		if not skill.is_area() and not skill.can_affect(caster, unit):
			continue
		candidates.append(unit)
	
	var furthest: bool = skill.auto_order == ActiveSkillData.AutoOrder.FURTHEST
	candidates.sort_custom(func(a: BaseUnit, b: BaseUnit) -> bool:
		var distance_a := caster.edge_distance_to(a)
		var distance_b := caster.edge_distance_to(b)
		return distance_a > distance_b if furthest else distance_a < distance_b)
	
	return candidates.slice(0, count)

## Every living unit of every team, the caster included.
static func living_units(caster: BaseUnit) -> Array[BaseUnit]:
	var result: Array[BaseUnit] = []
	for team: Teams.Id in Teams.Id.values():
		result.append_array(caster.get_living_units(team))
	return result

static func _flat(position: Vector3) -> Vector2:
	return Vector2(position.x, position.z)
