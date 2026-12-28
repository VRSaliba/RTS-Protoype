class_name SurviveCondition
extends MainCondition
## The player wins by lasting long enough. Time spent paused does not count. They lose when all of
## their units are dead, or sooner with extra conditions like LimitLossesCondition.

const PLAYER_STYLE: BattleStyle = preload("res://Resources/battle_style_survive.tres")

## How long the player has to last, in seconds of battle time.
@export_range(1.0, 1800.0, 1.0, "or_greater", "suffix:s") var survive_time: float = 180.0

func is_completed() -> bool:
	return _level.total_time_spent >= survive_time

func get_victory_text() -> String:
	return "Your squad survived."

func get_text() -> String:
	return "Survive: %s" % _format_seconds(maxf(survive_time - _level.total_time_spent, 0.0))

func get_summary(_for_level: BaseBattleLevel) -> String:
	return "Survive for %s" % _format_seconds(survive_time)

# How much of the time is over.
func get_completion() -> float:
	return _level.total_time_spent / survive_time

func get_player_style() -> BattleStyle:
	return PLAYER_STYLE
