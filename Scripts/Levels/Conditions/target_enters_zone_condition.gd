class_name TargetEntersZoneCondition
extends ExtraCondition
## The player loses when the level's Target Enemy enters the level's Zone. The target has a
## marker over it.

# The name stays here because the unit is gone some time after it dies.
var _target_name: String

func start(level: BaseBattleLevel) -> void:
	super(level)
	_require_zone()
	_target_name = _mark_target()

func get_failure() -> String:
	if _level.zone and _level.zone.has_unit(_level.target_enemy):
		return "%s entered the zone." % _target_name
	return ""

func get_summary(level: BaseBattleLevel) -> String:
	return "Keep %s out of the zone" % _get_target_name(level)

func get_focus() -> Node3D:
	return _level.target_enemy

func get_text() -> String:
	return "Keep %s out of the zone" % _target_name
