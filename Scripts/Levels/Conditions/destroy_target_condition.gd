class_name DestroyTargetCondition
extends MainCondition
## The player wins when the level's Target Enemy dies, even if other enemies are alive. The
## target has a marker over it. If the target escapes (see Escapes At Goal in AIUnit), the player
## loses, because it can no longer be destroyed.

# The name stays here because the unit is gone some time after it dies.
var _target_name: String
var _text: String
var _has_escaped: bool = false

func start(level: BaseBattleLevel) -> void:
	super(level)
	_target_name = _mark_target()
	_text = get_summary(level)
	GlobalSignals.unit_escaped.connect(_on_unit_escaped)

func get_failure() -> String:
	return "%s escaped." % _target_name if _has_escaped else ""

func is_completed() -> bool:
	# Without a name the level never had a target, so there is nothing to win.
	return _target_name != "" and not BaseUnit.is_alive(_level.target_enemy)

func get_victory_text() -> String:
	return "%s was destroyed." % _target_name

func get_focus() -> Node3D:
	return _level.target_enemy

func get_text() -> String:
	return _text

func get_summary(level: BaseBattleLevel) -> String:
	var target := level.target_enemy as AIUnit
	if target and target.goal_zone and target.escapes_at_goal:
		return "Destroy %s before it escapes" % _get_target_name(level)
	return "Destroy the target: %s" % _get_target_name(level)

func _on_unit_escaped(unit: BaseUnit) -> void:
	if unit == _level.target_enemy:
		_has_escaped = true

# How much of its health it has lost.
func get_completion() -> float:
	return 1.0 - _level.target_enemy.get_health_ratio() if BaseUnit.is_alive(_level.target_enemy) else 1.0
