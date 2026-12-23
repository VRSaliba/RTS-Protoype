class_name NoLossesObjective
extends OptionalObjective
## The player has to win without losing any of their units.

func is_completed() -> bool:
	return not _level.last_lost.has(Teams.Id.PLAYER)

func get_text() -> String:
	return "Optional: %s%s" % [get_summary(_level), "" if is_completed() else " (failed)"]

func get_summary(_for_level: BaseBattleLevel) -> String:
	return "Win without losing a unit"
