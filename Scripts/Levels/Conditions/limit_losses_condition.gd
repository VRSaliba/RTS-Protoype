class_name LimitLossesCondition
extends ExtraCondition
## The player loses the battle when too many of their units die. Without this condition, they only
## lose when all of them are dead.

const PLAYER_STYLE: BattleStyle = preload("res://Resources/battle_style_limit_losses.tres")

## The battle is lost when the player has lost this many units: 1 = as soon as any unit dies.
@export_range(1, 10, 1, "or_greater") var losses_to_fail: int = 1

func get_failure() -> String:
	if _level.get_units_lost(Teams.Id.PLAYER) < losses_to_fail:
		return ""
	return "You lost a unit." if losses_to_fail == 1 else "You lost %d units." % losses_to_fail

func get_focus() -> Node3D:
	return _level.last_lost.get(Teams.Id.PLAYER)

func get_text() -> String:
	if losses_to_fail == 1:
		return get_summary(_level)
	return "%s (%d lost)" % [get_summary(_level), _level.get_units_lost(Teams.Id.PLAYER)]

func get_summary(_for_level: BaseBattleLevel) -> String:
	if losses_to_fail == 1:
		return "Don't lose any unit"
	return "Don't lose %d or more units" % losses_to_fail

func get_completion() -> float:
	return float(_level.get_units_lost(Teams.Id.PLAYER)) / losses_to_fail

func get_player_style() -> BattleStyle:
	return PLAYER_STYLE
