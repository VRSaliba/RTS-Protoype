@tool
class_name TimeTrigger
extends ReinforcementTrigger
## Reinforcements come after some time. Time spent paused does not count.

## When the countdown on the map starts, in seconds of battle time. The units arrive after it: 30
## with a Warning Time of 15 means they arrive at 45.
@export_range(0.0, 600.0, 1.0, "or_greater", "suffix:s") var time: float = 30.0

func is_met(level: BaseBattleLevel, _reinforcements: Reinforcements) -> bool:
	return level.total_time_spent >= time
