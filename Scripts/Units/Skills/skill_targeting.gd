class_name SkillTargeting
extends RefCounted
## Answers one question for every kind of skill: "which units does this skill
## affect right now?". The Skill button, the area preview, the highlights and
## the moment the effect happens all use it, so they always agree.
##
## Distances are measured on the ground (height is ignored).

## The affected units, and the center of the effect on the ground.
class Result:
	var units: Array[BaseUnit] = []
	var point: Vector3 = Vector3.ZERO

## `chosen_unit` is used by CHOOSE_UNIT, `aim_point` by CHOOSE_AREA. The other
## modes ignore both.
static func resolve(skill: ActiveSkillData, caster: BaseUnit, chosen_unit: BaseUnit,
		aim_point: Vector3) -> Result:
	var result := Result.new()
	result.point = caster.global_position
	match skill.target_mode:
		ActiveSkillData.TargetMode.CHOOSE_UNIT:
			if is_valid_choice(skill, caster, chosen_unit):
				result.units.append(chosen_unit)
				result.point = chosen_unit.global_position
		ActiveSkillData.TargetMode.CHOOSE_AREA:
			var point := clamp_aim_point(skill, caster, aim_point)
			result.point = point
			result.units = units_in_area(skill, caster, point)
		ActiveSkillData.TargetMode.AUTO_UNITS:
			result.units = _pick_auto_units(skill, caster, skill.auto_count)
			if not result.units.is_empty():
				result.point = result.units[0].global_position
		ActiveSkillData.TargetMode.AUTO_AREA:
			var centers: Array[BaseUnit] = _pick_auto_units(skill, caster, 1)
			if not centers.is_empty():
				result.point = centers[0].global_position
				result.units = units_in_area(skill, caster, result.point)
	return result

## Whether `unit` is a valid pick for a CHOOSE_UNIT skill (alive, on the right side).
static func is_valid_choice(skill: ActiveSkillData, caster: BaseUnit, unit: BaseUnit) -> bool:
	if not is_instance_valid(unit) or unit.current_state == BaseUnit.UnitState.DEAD:
		return false
	var allied: bool = Diplomacy.is_allied(caster.team, unit.team)
	if skill.choose_side == ActiveSkillData.ChooseSide.ALLY:
		return allied
	return not allied

## For CHOOSE_AREA circles the aimed point cannot be farther than cast_range from
## the caster. Other shapes start at the caster, so nothing is limited.
static func clamp_aim_point(skill: ActiveSkillData, caster: BaseUnit, point: Vector3) -> Vector3:
	if skill.target_mode != ActiveSkillData.TargetMode.CHOOSE_AREA \
			or skill.area_shape != ActiveSkillData.AreaShape.CIRCLE:
		return point
	var origin := _flat(caster.global_position)
	var offset := _flat(point) - origin
	if offset.length() <= skill.cast_range:
		return point
	var limited := origin + offset.normalized() * skill.cast_range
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

## Every living unit inside the skill's area that the "Affects" settings allow.
static func units_in_area(skill: ActiveSkillData, caster: BaseUnit, point: Vector3) -> Array[BaseUnit]:
	var result: Array[BaseUnit] = []
	var direction := area_direction(caster.global_position, point, -caster.global_transform.basis.z)
	for unit in _living_units(caster):
		if _affected_by_settings(skill, caster, unit) and _inside_shape(skill, caster, point, direction, unit):
			result.append(unit)
	return result

# --- Internals ---------------------------------------------------------------

static func _affected_by_settings(skill: ActiveSkillData, caster: BaseUnit, unit: BaseUnit) -> bool:
	if unit == caster:
		return skill.affects_self
	if Diplomacy.is_allied(caster.team, unit.team):
		return skill.affects_allies
	return skill.affects_enemies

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
	var picked: Array[BaseUnit] = []
	if skill.auto_side == ActiveSkillData.AutoSide.SELF:
		picked.append(caster)
		return picked
	
	var candidates: Array[BaseUnit] = []
	var want_allies: bool = skill.auto_side == ActiveSkillData.AutoSide.ALLY
	for unit in _living_units(caster):
		if unit == caster:
			continue
		if Diplomacy.is_allied(caster.team, unit.team) != want_allies:
			continue
		if skill.auto_range > 0.0 and _edge_distance(caster, unit) > skill.auto_range:
			continue
		candidates.append(unit)
	
	var furthest: bool = skill.auto_order == ActiveSkillData.AutoOrder.FURTHEST
	candidates.sort_custom(func(a: BaseUnit, b: BaseUnit) -> bool:
		var distance_a := _edge_distance(caster, a)
		var distance_b := _edge_distance(caster, b)
		return distance_a > distance_b if furthest else distance_a < distance_b)
	
	for unit in candidates:
		if picked.size() >= count:
			break
		picked.append(unit)
	return picked

static func _living_units(caster: BaseUnit) -> Array[BaseUnit]:
	var result: Array[BaseUnit] = []
	for team: Teams.Id in Teams.Id.values():
		for node in caster.get_tree().get_nodes_in_group(Teams.group_name(team)):
			var unit := node as BaseUnit
			if unit != null and unit.current_state != BaseUnit.UnitState.DEAD:
				result.append(unit)
	return result

# Ground distance from the edge of one body to the edge of the other.
static func _edge_distance(a: BaseUnit, b: BaseUnit) -> float:
	var distance := (_flat(a.global_position) - _flat(b.global_position)).length()
	return maxf(distance - a.get_body_radius() - b.get_body_radius(), 0.0)

static func _flat(position: Vector3) -> Vector2:
	return Vector2(position.x, position.z)
