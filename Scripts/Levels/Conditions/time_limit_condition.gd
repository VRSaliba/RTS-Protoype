class_name TimeLimitCondition
extends ExtraCondition
## The player loses when the time runs out. Time spent paused does not count.

const PLAYER_STYLE: BattleStyle = preload("res://Resources/battle_style_time_limit.tres")

## How long the player has to win, in seconds of battle time.
@export_range(1.0, 600.0, 1.0, "or_greater", "suffix:s") var time_limit: float = 180.0

func get_failure() -> String:
	return "Time ran out." if _get_time_left() <= 0.0 else ""

func get_text() -> String:
	return "Time left: %s" % _format_seconds(_get_time_left())

func get_summary(_for_level: BaseBattleLevel) -> String:
	return "Time limit: %s" % _format_seconds(time_limit)

func get_completion() -> float:
	return _level.total_time_spent / time_limit

func _get_time_left() -> float:
	return maxf(time_limit - _level.total_time_spent, 0.0)

func get_player_style() -> BattleStyle:
	return PLAYER_STYLE
