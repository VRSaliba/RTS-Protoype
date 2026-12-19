class_name SkillAutoCast
extends RefCounted
## Decides when a unit uses its active skill by itself, and on whom. AI units always do,
## the player's units do while Auto is on.
##
## The rules:
## - Skills that hurt are only used in a fight, and never when they would hit somebody who
##   is not hostile (so they cannot provoke a neutral team by accident).
## - A unit without any weapon is never in a fight, so it uses a skill that hurts as soon as
##   the skill hits somebody.
## - Units below the healing threshold from the settings screen (Settings.auto_heal_threshold)
##   are healed, also outside a fight.
## - Other helpful effects are only used in a fight.
## - The target (or the place to aim at) is the one with the most to gain: the most
##   enemies hit, or the most hurt allies.

# Between equally good targets, the unit's attack target wins.
const ATTACK_TARGET_BONUS: float = 0.5

## Uses the unit's active skill if this is a good moment. Returns whether it did.
static func try_cast(unit: BaseUnit) -> bool:
	if not unit.skills.is_active_ready():
		return false
	var skill: ActiveSkillData = unit.skills.active_skill
	if not skill.needs_unit_choice() and not skill.needs_area_aim():
		return _get_score(unit, null) > 0.0 and unit.use_active_skill()
	
	var best: BaseUnit = null
	var best_score: float = 0.0
	for candidate in SkillTargeting.living_units(unit):
		# The unit does not leave its fight to walk to somebody else.
		if skill.needs_unit_choice() and unit.edge_distance_to(candidate) > skill.get_range():
			continue
		var score := _get_score(unit, candidate)
		if score > best_score:
			best_score = score
			best = candidate
	return best != null and unit.use_active_skill(best, best.global_position)

# How good it is to use the skill on `target` right now (or to aim it there). 0 = don't.
static func _get_score(unit: BaseUnit, target: BaseUnit) -> float:
	var skill: ActiveSkillData = unit.skills.active_skill
	var point := target.global_position if target else unit.global_position
	var result := SkillTargeting.resolve(skill, unit, target, point)
	if result.units.is_empty():
		return 0.0
	
	var fighting: bool = unit.current_state == BaseUnit.UnitState.ATTACKING
	var is_attack: bool = false
	var enemies_hit: Array[BaseUnit] = []
	var help: float = 0.0
	for entry in skill.effects:
		var effect := entry.effect
		var hurts_others := effect.is_harmful() \
				and (effect.affects_enemies or effect.affects_neutrals or effect.affects_allies)
		is_attack = is_attack or hurts_others
		for affected in effect.get_affected_units(unit, result.targets):
			if hurts_others and affected != unit:
				if not Diplomacy.is_hostile(unit.team, affected.team):
					return 0.0
				if not enemies_hit.has(affected):
					enemies_hit.append(affected)
			elif effect is HealEffect:
				var health := affected.get_health_ratio()
				if health < Settings.auto_heal_threshold:
					help += 1.0 - health
			elif fighting and not effect.is_harmful():
				help += 1.0
	if not is_attack:
		return help
	if not (fighting or unit.main_weapon == null) or enemies_hit.is_empty():
		return 0.0
	return enemies_hit.size() + (ATTACK_TARGET_BONUS if enemies_hit.has(unit.attack_target) else 0.0)
