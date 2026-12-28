class_name LimitLossesObjective
extends OptionalObjective
## The player has to win without losing too many of their units.

## The objective fails when the player has lost this many units: 1 = they cannot lose any.
@export_range(1, 10, 1, "or_greater") var losses_to_fail: int = 1

func is_completed() -> bool:
	return _level.get_units_lost(Teams.Id.PLAYER) < losses_to_fail

func get_text() -> String:
	if not is_completed():
		return "Optional: %s (failed)" % get_summary(_level)
	if losses_to_fail == 1:
		return "Optional: %s" % get_summary(_level)
	return "Optional: %s (%d lost)" % [get_summary(_level), _level.get_units_lost(Teams.Id.PLAYER)]

func get_summary(_for_level: BaseBattleLevel) -> String:
	if losses_to_fail == 1:
		return "Win without losing a unit"
	return "Win without losing %d or more units" % losses_to_fail
