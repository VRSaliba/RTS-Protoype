class_name ProtectLeaderCondition
extends ExtraCondition
## The player loses when the leader of their squad dies. The leader has a star over it, and
## enemies go for it first. The
## player picks it in Squad Setup, which only asks for one when the level has this condition.

# The name stays here because the unit is gone some time after it dies.
var _leader_name: String

func start(level: BaseBattleLevel) -> void:
	super(level)
	if level.leader == null:
		push_error("A victory condition of '%s' needs a squad with a leader." % level.name)
		return
	_leader_name = level.leader.unit_data.display_name
	level.leader.is_objective = true
	level.leader.add_child(TargetMarker.new("★", Color(0.35, 0.85, 1.0)))

func get_failure() -> String:
	if _leader_name != "" and not BaseUnit.is_alive(_level.leader):
		return "Your leader, %s, was destroyed." % _leader_name
	return ""

func get_summary(_for_level: BaseBattleLevel) -> String:
	return "Keep your leader alive"

func get_focus() -> Node3D:
	return _level.leader

func get_text() -> String:
	return "Keep your leader alive: %s" % _leader_name

# How much of its health it has lost.
func get_completion() -> float:
	return 1.0 - _level.leader.get_health_ratio() if BaseUnit.is_alive(_level.leader) else 1.0
