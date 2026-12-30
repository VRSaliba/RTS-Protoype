class_name ObjectiveTactics
extends Node
## Gives the units of the Player and Enemy teams a job (BaseUnit.Job). The level creates it.
##
## When a victory condition is about a unit (the target to destroy, or the squad's leader), some units of
## the other side hunt it and some of its own side guard it. The units left over, which are all of them in
## the other battles, do what their role does by default, unless the battle is about holding a zone:
## - Tanks guard the teammate in danger that needs it most, and fight while nobody is in danger.
##   This is checked all the time (see Choosing Who To Guard in TargetingRules).
## - Assassins go for vulnerable enemies.
## - Disrupters fight like fighters, but use the skills that hinder enemies on those who threaten their
##   teammates most (see SkillAutoCast).
## - Supports stay close to the others, walk to hurt teammates to heal them and step away from enemies
##   that reach them (see SupportWalk).
## - Gunners and bombardiers fight from a distance, and step away from enemies that reach them (see SupportWalk).
## - Fighters fight, and prefer enemies that their teammates attack, like all the others but tanks and assassins.
## The victory conditions can change how the player's units do that (see BattleStyle).
##
## It works out who hunts and guards the objective units when the battle starts, and again only when a
## unit dies, escapes or joins.
## The player's units always have one too, but only act on it while Auto is on. What each job changes
## is in BaseUnit and in the files Resources/targeting_rules_<job>.tres.
##
## The best units for those jobs get them first. They are compared by role, then by how many of their skills
## suit the job, then by their stats at the start of the battle. When the hunted unit is on its way to a
## zone, the units fast enough to catch it go before all the others. Between equals, a unit keeps the
## job it has, and then the one closest to the objective unit gets it.
##
## Units with a Goal Zone of their own (see AIUnit) and the objective units have no job.

## The roles that suit each job, the best first. The others only fill in.
const ROLES: Dictionary[BaseUnit.Job, Array] = {
	BaseUnit.Job.GUARD: [UnitTypes.Role.TANK, UnitTypes.Role.SUPPORT],
	BaseUnit.Job.HUNTER: [UnitTypes.Role.ASSASSIN, UnitTypes.Role.FIGHTER, UnitTypes.Role.GUNNER,
			UnitTypes.Role.BOMBARDIER],
}

# How often tanks check who to guard, in seconds.
const GUARD_INTERVAL: float = 0.5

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
# Whether units without a job about an objective unit do what their role does by default.
var _uses_roles: bool = false
# The tanks that do that, of both teams.
var _tanks: Array[BaseUnit] = []
var _guard_timer: float = 0.0

## Whether some unit of the battle is the objective of a victory condition.
static func has_objective_unit(level: BaseBattleLevel) -> bool:
	return level.get_tree().get_nodes_in_group("all_units").any(
			func(unit: BaseUnit) -> bool: return unit.is_objective)

## Call after adding the node, when the level's units and conditions are ready. With `uses_roles` off,
## only the jobs about objective units are given.
func start(level: BaseBattleLevel, uses_roles: bool) -> void:
	_level = level
	_uses_roles = uses_roles
	GlobalSignals.unit_died.connect(_on_unit_lost)
	GlobalSignals.unit_escaped.connect(_on_unit_lost)
	_assign_jobs()

func _physics_process(delta: float) -> void:
	if _level.game_paused:
		return
	_guard_timer -= delta
	if _guard_timer <= 0.0:
		_guard_timer = GUARD_INTERVAL
		_update_tanks()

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
	_tanks.clear()
	for team: Teams.Id in [Teams.Id.PLAYER, Teams.Id.ENEMY]:
		_assign_team(team)
	_update_tanks()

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
		unit.battle_styles.clear()
		if hunters.has(unit):
			unit.job = BaseUnit.Job.HUNTER
		elif guards.has(unit):
			unit.job = BaseUnit.Job.GUARD
		elif _uses_roles:
			_assign_role(unit)
			continue
		else:
			unit.job = BaseUnit.Job.FIGHTER if hunted or guarded else BaseUnit.Job.NONE
		unit.guarded_unit = guarded if unit.job == BaseUnit.Job.GUARD else null

# The job each role has by default. Tanks are left out: _update_tanks() decides theirs.
const ROLE_JOBS: Dictionary[UnitTypes.Role, BaseUnit.Job] = {
	UnitTypes.Role.FIGHTER: BaseUnit.Job.FIGHTER,
	UnitTypes.Role.ASSASSIN: BaseUnit.Job.ASSASSIN,
	UnitTypes.Role.DISRUPTER: BaseUnit.Job.DISRUPTER,
	UnitTypes.Role.SUPPORT: BaseUnit.Job.SUPPORT,
	UnitTypes.Role.GUNNER: BaseUnit.Job.RANGED,
	UnitTypes.Role.BOMBARDIER: BaseUnit.Job.RANGED,
}

# What a unit does when no objective unit needs it.
func _assign_role(unit: BaseUnit) -> void:
	if unit.team == Teams.Id.PLAYER:
		for condition in _level.get_conditions():
			var style := condition.get_player_style()
			if style:
				unit.battle_styles.append(style)
	if unit.unit_data.role == UnitTypes.Role.TANK:
		_tanks.append(unit)
		return
	unit.guarded_unit = null
	unit.job = ROLE_JOBS[unit.unit_data.role]

# Every tank guards the teammate that needs it most, or fights while nobody is in danger.
func _update_tanks() -> void:
	for tank in _tanks:
		if BaseUnit.is_alive(tank):
			tank.guarded_unit = _find_ward(tank)
			tank.job = BaseUnit.Job.GUARD if tank.guarded_unit else BaseUnit.Job.FIGHTER

func _find_ward(tank: BaseUnit) -> BaseUnit:
	var rules := BaseUnit.TARGETING_RULES[BaseUnit.Job.GUARD]
	var team := tank.get_living_units(tank.team)
	var best: BaseUnit = null
	var best_score := INF
	for unit in team:
		if unit == tank:
			continue
		var attackers := _count_attackers(unit)
		if attackers == 0 and not _is_enemy_close(tank, unit):
			continue
		var score := tank.edge_distance_to(unit) - rules.ward_vulnerable_bonus * unit.get_vulnerability(team) \
				- rules.ward_attacker_bonus * attackers
		if unit == tank.guarded_unit:
			score -= rules.ward_change_margin
		if _tanks.any(func(other: BaseUnit) -> bool:
				return other != tank and BaseUnit.is_alive(other) and other.guarded_unit == unit):
			score += rules.ward_change_margin
		if score < best_score:
			best_score = score
			best = unit
	return best

func _count_attackers(unit: BaseUnit) -> int:
	return get_tree().get_nodes_in_group("all_units").filter(
			func(other: BaseUnit) -> bool: return other.is_attacking(unit)).size()

# Whether an enemy is so close to `unit` that `tank` guards it before it is attacked. Only some victory
# conditions ask for that.
func _is_enemy_close(tank: BaseUnit, unit: BaseUnit) -> bool:
	return tank.battle_styles.any(func(style: BattleStyle) -> bool:
		return style.early_guard_range > 0.0 and unit.get_hostile_units().any(
				func(enemy: BaseUnit) -> bool: return unit.edge_distance_to(enemy) <= style.early_guard_range))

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
		rating.stats = [stats.get_effective_health(stats.max_health_points)]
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
