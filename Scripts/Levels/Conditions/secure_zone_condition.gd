class_name SecureZoneCondition
extends MainCondition
## The player wins by holding the level's Zone long enough: with more units inside than the enemies.
## The more they are ahead, the faster it goes. The progress stops while they are inside without being
## ahead, and drains slowly while none of them is inside (see the zone's settings).

## How long the player has to hold the zone, in seconds of battle time, when one unit ahead.
@export_range(1.0, 300.0, 1.0, "or_greater", "suffix:s") var hold_time: float = 30.0

var _progress: float = 0.0

func start(level: BaseBattleLevel) -> void:
	super(level)
	_require_zone()

func update(delta: float) -> void:
	if _level.zone:
		_progress = _level.zone.advance_hold(_progress, Teams.Id.PLAYER, delta)

func is_completed() -> bool:
	return _progress >= hold_time

func get_victory_text() -> String:
	return "The zone was secured."

func get_summary(_for_level: BaseBattleLevel) -> String:
	return "Secure the zone"

func get_focus() -> Node3D:
	return _level.zone

func get_text() -> String:
	var contested := " (contested)" if _level.zone and _level.zone.is_contested() else ""
	return "Secure the zone" + contested

func get_progress() -> float:
	return _progress / hold_time
