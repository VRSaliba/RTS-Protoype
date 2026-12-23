class_name WinInTimeObjective
extends OptionalObjective
## The player has to win before the time runs out. Time spent paused does not count.

## How long the player has, in seconds of battle time.
@export_range(1.0, 600.0, 1.0, "or_greater", "suffix:s") var time_limit: float = 60.0

func is_completed() -> bool:
	return _level.total_time_spent < time_limit

func get_text() -> String:
	if not is_completed():
		return "Optional: %s (failed)" % get_summary(_level)
	return "Optional: %s (%s left)" % [get_summary(_level),
			_format_seconds(time_limit - _level.total_time_spent)]

func get_summary(_for_level: BaseBattleLevel) -> String:
	return "Win within %s" % _format_seconds(time_limit)
