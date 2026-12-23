class_name EnemiesHoldZoneCondition
extends ExtraCondition
## The player loses when enemies hold the level's Zone long enough: with more units inside than the
## player. The more they are ahead, the faster it goes. Their progress stops while they are inside
## without being ahead, and drains slowly while no enemy is inside (see the zone's settings).

## How long the enemies have to hold the zone, in seconds of battle time, when one unit ahead.
@export_range(1.0, 300.0, 1.0, "or_greater", "suffix:s") var hold_time: float = 30.0

var _progress: float = 0.0

func start(level: BaseBattleLevel) -> void:
	super(level)
	_require_zone()

func update(delta: float) -> void:
	if _level.zone:
		_progress = _level.zone.advance_hold(_progress, Teams.Id.ENEMY, delta)

func get_failure() -> String:
	return "The enemies took the zone." if _progress >= hold_time else ""

func get_summary(_for_level: BaseBattleLevel) -> String:
	return "Don't let enemies hold the zone"

func get_focus() -> Node3D:
	return _level.zone

func get_text() -> String:
	return "Don't let enemies hold the zone"

func get_progress() -> float:
	return _progress / hold_time
