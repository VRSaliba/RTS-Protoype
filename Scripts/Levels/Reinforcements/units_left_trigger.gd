@tool
class_name UnitsLeftTrigger
extends ReinforcementTrigger
## Reinforcements come when a team has only a few units left.

## The team whose units are counted.
@export var team: Teams.Id = Teams.Id.ENEMY
## They come when it has this many units left, or fewer.
@export_range(0, 20, 1, "or_greater") var units_left: int = 1

func is_met(level: BaseBattleLevel, _reinforcements: Reinforcements) -> bool:
	return level.get_tree().get_node_count_in_group(Teams.group_name(team)) <= units_left
