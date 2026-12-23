@tool
class_name TeamHealthTrigger
extends ReinforcementTrigger
## Reinforcements come when the health of a whole team gets low: the health of all its living units
## together, compared to what the team had at the start of the battle. Units that joined later count
## too, so a wave that arrives raises it again. While other units are already on their way to the team,
## it waits for them, so two of these never come right after each other.

## The team whose health is measured.
@export var team: Teams.Id = Teams.Id.ENEMY
## They come when the team has this much of its starting health left, or less: 0.5 = half.
@export_range(0.0, 1.0, 0.05) var health_left: float = 0.5

func is_met(level: BaseBattleLevel, _reinforcements: Reinforcements) -> bool:
	return not level.are_reinforcements_coming(team) \
			and level.get_team_health(team) <= level.starting_health[team] * health_left
