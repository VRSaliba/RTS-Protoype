class_name BattleObjectives
extends Node
## Decides when a battle ends. It checks the level's MainCondition and its extra conditions
## while the battle is running, and says once who won. The player also loses when all of their
## units are dead, whatever the conditions are.
## The level creates it, so there is nothing to add to the scenes.

## `reason` is the text for the end screen, and `focus` the unit or place that decided the battle
## (null when there is none, like when the time runs out).
signal battle_ended(is_victory: bool, reason: String, focus: Node3D)

var _level: BaseBattleLevel
var _main: MainCondition
## This battle's copy of the level's optional objective, or null. It never ends the battle.
var optional: OptionalObjective

## Call after adding the node, when the level's units exist.
func start(level: BaseBattleLevel) -> void:
	_level = level
	# Conditions keep track of the battle, so every battle works on its own copies.
	_main = level.main_condition.duplicate()
	var extras: Array[ExtraCondition] = []
	for extra in level.main_condition.extra_conditions:
		if extra != null:
			extras.append(extra.duplicate())
	_main.extra_conditions = extras
	for condition in get_conditions():
		condition.start(level)
	if level.optional_objective:
		optional = level.optional_objective.duplicate()
		optional.start(level)

func _physics_process(delta: float) -> void:
	if _level.game_paused:
		return
	for condition in get_conditions():
		condition.update(delta)
	if optional:
		optional.update(delta)
	# Defeats go first: winning and losing at the same moment is a defeat.
	if get_tree().get_node_count_in_group(_level.player_group) == 0:
		_end(false, "All your units were destroyed.", _level.last_lost.get(Teams.Id.PLAYER))
		return
	for condition in get_conditions():
		var failure := condition.get_failure()
		if failure != "":
			_end(false, failure, condition.get_focus())
			return
	if _main.is_completed():
		_end(true, _main.get_victory_text(), _main.get_focus())

func _end(is_victory: bool, reason: String, focus: Node3D) -> void:
	set_physics_process(false)
	battle_ended.emit(is_victory, reason, focus)

## This battle's copies of the conditions: the main one, then the extra ones.
func get_conditions() -> Array[BattleCondition]:
	var conditions: Array[BattleCondition] = [_main]
	conditions.append_array(_main.extra_conditions)
	return conditions
