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
##   enemies hit, or the most hurt allies. In battles about holding a zone, who is in the zone
##   matters too, and a unit may walk to a better spot before it uses a knockback (see PushWalk).
## - Guards prefer to hit who attacks the unit they protect, and to help that unit.
## - Disrupters prefer to hinder (control, push or weaken) the enemies that attack their teammates, most
##   of all vulnerable ones with many attackers. An effect that is already on an enemy and cannot stack
##   does not count for that, but never keeps the skill from being used.
## - Never a knockback that brings an enemy closer to a goal zone of its own. Away from it is better.
## - A unit that runs after an objective unit on its way to its zone only uses skills that hit it.

# Between equally good targets, the unit's attack target wins.
const ATTACK_TARGET_BONUS: float = 0.5
# Hitting the objective unit of the other side (see BaseUnit.prioritizes()) is worth another enemy.
const OBJECTIVE_BONUS: float = 1.0
# For a guard: hitting an enemy that attacks the unit it protects, and how much more helping that unit
# is worth.
const GUARD_BONUS: float = 0.5
const GUARD_HELP_FACTOR: float = 1.5
# For a disrupter that hinders an enemy who attacks a teammate, plus up to 1 for how vulnerable that
# teammate is, plus this much for each of its other attackers.
const THREAT_BONUS: float = 1.5
const OTHER_ATTACKER_BONUS: float = 0.25
# For pushing an enemy straight away from its own goal zone. Less for pushes to the side.
const PUSH_BACK_BONUS: float = 2.0

## Uses the unit's active skill if this is a good moment. Returns whether it did.
static func try_cast(unit: BaseUnit) -> bool:
	if not unit.skills.is_active_ready():
		return false
	var is_walking_around := unit.zone_tactics.go_to_push_spot(unit) if unit.follows_zone_tactics() \
			else unit.go_to_push_spot()
	if is_walking_around:
		return false
	var skill: ActiveSkillData = unit.skills.active_skill
	if not skill.needs_unit_choice() and not skill.needs_area_aim():
		return _get_score(unit, null) > 0.0 and unit.use_active_skill()
	
	var best: BaseUnit = null
	var best_score: float = 0.0
	for candidate in SkillTargeting.living_units(unit):
		# The unit does not leave its fight to walk to somebody else.
		if skill.needs_unit_choice() and not SkillTargeting.can_reach(skill, unit, candidate):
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
	var zone_tactics := unit.zone_tactics if unit.follows_zone_tactics() else null
	var zone_bonus: float = 0.0
	var objective_bonus: float = 0.0
	var goal_bonus: float = 0.0
	var guard_bonus: float = 0.0
	var hindered: Array[BaseUnit] = []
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
					if unit.prioritizes(affected):
						objective_bonus = OBJECTIVE_BONUS
					if unit.is_guarding() and affected.is_attacking(unit.guarded_unit):
						guard_bonus += GUARD_BONUS
					if zone_tactics:
						zone_bonus += zone_tactics.get_hit_bonus(affected)
				if _hinders(effect) and not affected.statuses.is_full(effect) and not hindered.has(affected):
					hindered.append(affected)
				if zone_tactics:
					zone_bonus += zone_tactics.get_effect_bonus(effect, unit, affected)
				if effect is KnockbackEffect and affected.is_heading_for_goal():
					var gained := affected.get_distance_to_goal(effect.get_end(unit, affected)) \
							- affected.get_distance_to_goal()
					if gained < 0.0:
						return 0.0
					goal_bonus += PUSH_BACK_BONUS * gained / maxf(effect.distance, 0.01)
				continue
			var help_factor := GUARD_HELP_FACTOR if unit.is_guarding() and affected == unit.guarded_unit else 1.0
			if effect is HealEffect:
				var health := affected.get_health_ratio()
				if health < Settings.auto_heal_threshold:
					help += help_factor * (1.0 - health) * (zone_tactics.get_heal_factor(affected) if zone_tactics else 1.0)
			elif fighting and not effect.is_harmful() and effect.is_useful_for(affected):
				help += help_factor
	# Stopping for any other skill would let the target get away.
	if unit.is_chasing() and not enemies_hit.has(unit.attack_target):
		return 0.0
	if not is_attack:
		return help
	if not (fighting or unit.main_weapon == null) or enemies_hit.is_empty():
		return 0.0
	var threat_bonus: float = 0.0
	if unit.job == BaseUnit.Job.DISRUPTER:
		for enemy in hindered:
			threat_bonus += _get_threat(unit, enemy)
	return enemies_hit.size() + threat_bonus + zone_bonus + objective_bonus + goal_bonus + guard_bonus \
			+ (ATTACK_TARGET_BONUS if enemies_hit.has(unit.attack_target) else 0.0)

# Whether `effect` keeps an enemy from fighting well for a while, and does not only hurt it.
static func _hinders(effect: SkillEffect) -> bool:
	return effect is ControlEffect or effect is KnockbackEffect \
			or (effect.has_duration and (effect is StatEffect or effect is DamageDealtEffect))

# How much `enemy` threatens the teammates of `unit` (see THREAT_BONUS). 0 when it attacks none of them.
static func _get_threat(unit: BaseUnit, enemy: BaseUnit) -> float:
	for teammate in unit.get_teammates():
		if enemy.is_attacking(teammate):
			var attackers := unit.get_hostile_units().filter(
					func(other: BaseUnit) -> bool: return other.is_attacking(teammate)).size()
			return THREAT_BONUS + teammate.get_vulnerability(unit.get_living_units(unit.team)) \
					+ OTHER_ATTACKER_BONUS * maxi(attackers - 1, 0)
	return 0.0
