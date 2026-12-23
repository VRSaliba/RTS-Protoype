class_name DestroyAllEnemiesCondition
extends MainCondition
## The player wins when no unit of the Enemy team is left. Neutral units do not count, not
## even the ones that were provoked. While limited waves of enemy reinforcements are on their way,
## the battle goes on.

var _first_count: int = 0

func start(level: BaseBattleLevel) -> void:
	super(level)
	_first_count = _count_enemies()

func is_completed() -> bool:
	return _count_enemies() == 0 and not _level.are_reinforcements_coming(Teams.Id.ENEMY)

func get_victory_text() -> String:
	return "All enemies were destroyed."

func get_summary(_for_level: BaseBattleLevel) -> String:
	return "Destroy all enemies"

func get_focus() -> Node3D:
	return _level.last_lost.get(Teams.Id.ENEMY)

func get_text() -> String:
	# "3+ left": more are on their way.
	var more := "+" if _level.are_reinforcements_coming(Teams.Id.ENEMY) else ""
	return "Destroy all enemies (%d%s left)" % [_count_enemies(), more]

# Compared to how many enemies there were at the start.
func get_completion() -> float:
	return 1.0 - float(_count_enemies()) / maxi(_first_count, 1)

# Units leave their team's group the moment they die.
func _count_enemies() -> int:
	return _level.get_tree().get_node_count_in_group(Teams.group_name(Teams.Id.ENEMY))
