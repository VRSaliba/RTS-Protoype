class_name ObjectiveTactics
extends Node
## Gives the units of the Player and Enemy teams a job (BaseUnit.Job) in battles where a victory
## condition is about a unit: the target to destroy, or the squad's leader. Some units of the other
## side hunt it, some of its own side guard it, and the rest fight. The level creates it.
##
## It works the jobs out when the battle starts, and again only when a unit dies, escapes or joins.
## The player's units always have one too, but only act on it while Auto is on. What each job changes
## is in BaseUnit and in the files Resources/targeting_rules_<job>.tres.
##
## The best units for a job get it first. They are compared by role, then by how many of their skills
## suit the job, then by their stats at the start of the battle. When the hunted unit is on its way to a
## zone, the units fast enough to catch it go before all the others. Between equals, a unit keeps the
## job it has, and then the one closest to the objective unit gets it.
##
## Units with a Goal Zone of their own (see AIUnit) and the objective units have no job.

## The roles that suit each job, the best first. The others only fill in.
const ROLES: Dictionary[BaseUnit.Job, Array] = {
	BaseUnit.Job.GUARD: [UnitTypes.Role.TANK, UnitTypes.Role.SUPPORT],
	BaseUnit.Job.HUNTER: [UnitTypes.Role.ASSASSIN, UnitTypes.Role.FIGHTER],
}

# How good a unit is at a job, apart from where it stands.
class Rating:
	# Its place in ROLES: 0 is the best.
	var role: int
	var skills: int
	var stats: Array[float]
	var speed: float

var _level: BaseBattleLevel
# By instance id, because units are freed during the battle. Worked out once per unit, so changes
# that only last a moment do not move the jobs around.
var _ratings: Dictionary[int, Dictionary] = {}
var _is_update_waiting: bool = false

## Whether some unit of the battle is the objective of a victory condition.
static func is_needed(level: BaseBattleLevel) -> bool:
	return level.get_tree().get_nodes_in_group("all_units").any(
			func(unit: BaseUnit) -> bool: return unit.is_objective)

## Call after adding the node, when the level's units and conditions are ready.
func start(level: BaseBattleLevel) -> void:
	_level = level
	GlobalSignals.unit_died.connect(_on_unit_lost)
	GlobalSignals.unit_escaped.connect(_on_unit_lost)
	_assign_jobs()

func _on_unit_lost(unit: BaseUnit) -> void:
	_ratings.erase(unit.get_instance_id())
	update_jobs()

## Works the jobs out again at the end of the frame, once for all the units that joined or died in it.
func update_jobs() -> void:
	if not _is_update_waiting:
		_is_update_waiting = true
		_assign_jobs.call_deferred()

func _assign_jobs() -> void:
	_is_update_waiting = false
	for team: Teams.Id in [Teams.Id.PLAYER, Teams.Id.ENEMY]:
		_assign_team(team)

func _assign_team(team: Teams.Id) -> void:
	var units: Array[BaseUnit] = []
	for unit: BaseUnit in get_tree().get_nodes_in_group(Teams.group_name(team)):
		if not unit.is_objective and not (unit is AIUnit and unit.goal_zone):
			units.append(unit)
	var guarded := _get_objective(team)
	var hunted := _get_objective(BattleZone.get_rival(team))
	var needed := ceili(units.size() * _level.objective_job_share / 100.0)
	var hunters_needed := 0
	if hunted:
		hunters_needed = ceili(needed / 2.0) if guarded else needed
	
	var hunters := _pick(units, BaseUnit.Job.HUNTER, hunters_needed, hunted)
	var others: Array[BaseUnit] = units.filter(func(unit: BaseUnit) -> bool: return not hunters.has(unit))
	var guards := _pick(others, BaseUnit.Job.GUARD, needed - hunters_needed if guarded else 0, guarded)
	for unit in units:
		if hunters.has(unit):
			unit.job = BaseUnit.Job.HUNTER
		elif guards.has(unit):
			unit.job = BaseUnit.Job.GUARD
		else:
			unit.job = BaseUnit.Job.FIGHTER if hunted or guarded else BaseUnit.Job.NONE
		unit.guarded_unit = guarded if unit.job == BaseUnit.Job.GUARD else null

func _get_objective(team: Teams.Id) -> BaseUnit:
	for unit: BaseUnit in get_tree().get_nodes_in_group(Teams.group_name(team)):
		if unit.is_objective:
			return unit
	return null

# The best `count` units for `job`.
func _pick(units: Array[BaseUnit], job: BaseUnit.Job, count: int, objective: BaseUnit) -> Array[BaseUnit]:
	if count <= 0:
		return []
	var sorted := units.duplicate()
	sorted.sort_custom(_is_better.bind(job, objective))
	return sorted.slice(0, count)

func _is_better(a: BaseUnit, b: BaseUnit, job: BaseUnit.Job, objective: BaseUnit) -> bool:
	var rating_a := _get_rating(a, job)
	var rating_b := _get_rating(b, job)
	if job == BaseUnit.Job.HUNTER and objective.is_heading_for_goal():
		var speed := _get_rating(objective, job).speed
		if (rating_a.speed > speed) != (rating_b.speed > speed):
			return rating_a.speed > speed
	if rating_a.role != rating_b.role:
		return rating_a.role < rating_b.role
	if rating_a.skills != rating_b.skills:
		return rating_a.skills > rating_b.skills
	for i in rating_a.stats.size():
		if not is_equal_approx(rating_a.stats[i], rating_b.stats[i]):
			return rating_a.stats[i] > rating_b.stats[i]
	if (a.job == job) != (b.job == job):
		return a.job == job
	return a.ground_distance_to(objective) < b.ground_distance_to(objective)

func _get_rating(unit: BaseUnit, job: BaseUnit.Job) -> Rating:
	var id := unit.get_instance_id()
	if not _ratings.has(id):
		_ratings[id] = {}
	if not _ratings[id].has(job):
		_ratings[id][job] = _rate(unit, job)
	return _ratings[id][job]

func _rate(unit: BaseUnit, job: BaseUnit.Job) -> Rating:
	var rating := Rating.new()
	var roles := ROLES[job]
	rating.role = roles.find(unit.unit_data.role)
	if rating.role == -1:
		rating.role = roles.size()
	
	var lists: Array = [unit.skills.passive_skill, unit.skills.active_skill] + unit.skills.item_passives
	for skill: SkillData in lists:
		if skill and skill.effects.any(func(entry: SkillEffectEntry) -> bool:
				return entry and entry.effect and _suits(entry.effect, job)):
			rating.skills += 1
	
	var stats := unit.base_stats
	rating.speed = stats.movement_speed
	if job == BaseUnit.Job.GUARD:
		# How much damage it takes to destroy it, half of it physical and half magic.
		var damage := stats.reduce_damage(1.0, 0.5)
		rating.stats = [stats.max_health_points / (damage.x + damage.y)]
	else:
		rating.stats = [unit.main_weapon.get_damage_per_second() if unit.main_weapon else 0.0,
				rating.speed]
	return rating

# Whether a skill with this effect helps with the job. Guards control, protect and heal. Hunters deal
# damage, get close and mark.
func _suits(effect: SkillEffect, job: BaseUnit.Job) -> bool:
	if job == BaseUnit.Job.HUNTER:
		return effect is DamageEffect or effect is LungeEffect or effect is MarkEffect
	if effect is ControlEffect or effect is KnockbackEffect or effect is HealEffect:
		return true
	if effect is DamageTakenEffect:
		return not effect.is_harmful()
	if effect is StatEffect and not effect.is_harmful():
		var changed: Array[StatEffect.Stat] = effect.get_changed_stats()
		return changed.has(StatEffect.Stat.PHYSICAL_DEFENSE) or changed.has(StatEffect.Stat.MAGIC_DEFENSE)
	return false
