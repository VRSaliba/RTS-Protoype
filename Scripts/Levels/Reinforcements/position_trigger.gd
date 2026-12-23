@tool
class_name PositionTrigger
extends ReinforcementTrigger
## Reinforcements come when units of a team are inside a zone: the Trigger Zone of the
## Reinforcements, or the level's Zone when that is empty.

## The team that has to be there.
@export var team: Teams.Id = Teams.Id.PLAYER
## How many of its units have to be inside at the same time.
@export_range(1, 10, 1, "or_greater") var units_needed: int = 1

func is_met(level: BaseBattleLevel, reinforcements: Reinforcements) -> bool:
	var zone := reinforcements.trigger_zone if reinforcements.trigger_zone else level.zone
	return zone != null and zone.count_team(team) >= units_needed
