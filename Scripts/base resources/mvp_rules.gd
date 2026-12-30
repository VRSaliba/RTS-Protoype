class_name MvpRules
extends Resource
## Chooses the MVP of each team after a battle. In every category, what a unit did is compared with what its
## team did, which gives it a share from 0 to 1. How many points each share is worth depends on the
## unit's role. Edit Resources/mvp_rules.tres to change it.

enum Category { DAMAGE_DEALT, DAMAGE_TAKEN, HEALING, KILLS, ASSISTS, CONTROL, SURVIVAL }

## The score of a unit that did everything alone.
const MAX_SCORE: float = 10.0

## How much a second of lowering an enemy's stats is worth, next to a second of crowd control (1).
@export_range(0.0, 1.0, 0.05) var debuff_worth: float = 0.5
## How much of the survival points depends on the enemies a unit had to survive: how many had it as a target, and
## for how long, compared with its team. The rest depends on how much of the battle it was alive.
@export_range(0.0, 1.0, 0.05) var targeted_worth: float = 0.5

@export_group("Points")
## The points of each category, by role. Only how they compare with each other matters, but adding up to 10
## in every role keeps them easy to read.
@export var tank: Dictionary[Category, float]
@export var fighter: Dictionary[Category, float]
@export var assassin: Dictionary[Category, float]
@export var disrupter: Dictionary[Category, float]
@export var support: Dictionary[Category, float]
@export var gunner: Dictionary[Category, float]
@export var bombardier: Dictionary[Category, float]


## The score of each unit of a team, from 0 to 10. Empty when there is nobody to compare with, or when the
## team did nothing: then it has no MVP. `battle_time` is how long the battle was, in seconds.
func get_scores(members: Array[UnitBattleStats], battle_time: float) -> Dictionary[UnitBattleStats, float]:
	var scores: Dictionary[UnitBattleStats, float] = {}
	var team_targeted := 0.0
	for stats in members:
		team_targeted += stats.targeted_time
	var totals := _get_totals(members, battle_time, team_targeted)
	var did_something := members.any(func(stats: UnitBattleStats) -> bool:
		return stats.get_damage() > 0.0 or stats.get_total("healing") > 0.0 or _get_control(stats) > 0.0)
	if members.size() < 2 or not did_something:
		return scores
	for stats in members:
		var values := _get_values(stats, battle_time, team_targeted)
		var points := _get_points(stats.role)
		var score := 0.0
		var most_points := 0.0
		for category in points:
			# Nobody could do anything here, like healing a team that took no damage.
			if totals[category] <= 0.0:
				continue
			score += points[category] * minf(values[category] / totals[category], 1.0)
			most_points += points[category]
		scores[stats] = MAX_SCORE * score / most_points if most_points > 0.0 else 0.0
	return scores


## The unit with the highest score, or null without scores. In a tie, the one that dealt more damage.
func get_mvp(scores: Dictionary[UnitBattleStats, float]) -> UnitBattleStats:
	var best: UnitBattleStats = null
	for stats in scores:
		if best == null or scores[stats] > scores[best] \
				or (is_equal_approx(scores[stats], scores[best]) and stats.get_damage() > best.get_damage()):
			best = stats
	return best


func _get_values(stats: UnitBattleStats, battle_time: float,
		team_targeted: float) -> Dictionary[Category, float]:
	return {
		Category.DAMAGE_DEALT: stats.get_damage(),
		Category.DAMAGE_TAKEN: stats.physical_taken + stats.magic_taken,
		Category.HEALING: stats.get_total("healing"),
		Category.KILLS: stats.get_total("kills"),
		Category.ASSISTS: float(stats.assists),
		Category.CONTROL: _get_control(stats),
		Category.SURVIVAL: _get_survival(stats, battle_time, team_targeted),
	}


# What the values of each unit are compared with.
func _get_totals(members: Array[UnitBattleStats], battle_time: float,
		team_targeted: float) -> Dictionary[Category, float]:
	var totals: Dictionary[Category, float] = {}
	var most_assists := 0.0
	for stats in members:
		most_assists = maxf(most_assists, stats.assists)
		var values := _get_values(stats, battle_time, team_targeted)
		for category in values:
			totals[category] = totals.get(category, 0.0) + values[category]
	# Healing counts for how much of the lost health it gave back. Units can also heal and help another
	# team on their side, so both can be more than what their own team lost or killed.
	totals[Category.HEALING] = maxf(totals[Category.HEALING], totals[Category.DAMAGE_TAKEN])
	totals[Category.ASSISTS] = maxf(most_assists, totals[Category.KILLS])
	totals[Category.CONTROL] = battle_time
	totals[Category.SURVIVAL] = 1.0
	return totals


# From 0 to 1. `team_targeted` is how long the whole team was targeted. When nobody was, only the time alive counts.
func _get_survival(stats: UnitBattleStats, battle_time: float, team_targeted: float) -> float:
	var alive := stats.get_time_alive(battle_time) / battle_time
	if team_targeted <= 0.0:
		return alive
	return lerpf(alive, stats.targeted_time / team_targeted, targeted_worth)


func _get_control(stats: UnitBattleStats) -> float:
	return stats.get_control_time() + stats.get_total("debuff_time") * debuff_worth


func _get_points(role: UnitTypes.Role) -> Dictionary[Category, float]:
	match role:
		UnitTypes.Role.TANK: return tank
		UnitTypes.Role.ASSASSIN: return assassin
		UnitTypes.Role.DISRUPTER: return disrupter
		UnitTypes.Role.SUPPORT: return support
		UnitTypes.Role.GUNNER: return gunner
		UnitTypes.Role.BOMBARDIER: return bombardier
	return fighter
