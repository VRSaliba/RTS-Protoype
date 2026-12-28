@abstract
class_name BattleCondition
extends Resource
## A rule that decides how a battle ends. There are three kinds: a MainCondition is what the
## player has to do to win, and an ExtraCondition is a rule that must not be broken meanwhile.
## An OptionalObjective only gives more experience.
##
## To make a new one: create a script that `extends MainCondition` or `extends ExtraCondition`,
## give it a class_name and override the functions below. It then shows up in the level's
## inspector.
##
## BattleObjectives copies the conditions when the battle starts, so they can keep track of
## things during it.

var _level: BaseBattleLevel

## Called once, when the battle starts. OVERRIDE to prepare something (call super first).
func start(level: BaseBattleLevel) -> void:
	_level = level

## OVERRIDE to keep track of something. Called every physics step while the battle is not paused.
func update(_delta: float) -> void:
	pass

## OVERRIDE: why the player has lost because of this condition, shown on the defeat screen.
## Empty while the player has not lost.
func get_failure() -> String:
	return ""

## OVERRIDE: the unit or place the camera moves to when this condition ends the battle. With null
## the camera stays where it is.
func get_focus() -> Node3D:
	return null

## OVERRIDE: what the battle screen shows for this condition.
@abstract func get_text() -> String

## OVERRIDE to show a progress bar under the text: how full it is, from 0 to 1. Below 0 there is no
## bar.
func get_progress() -> float:
	return -1.0

## OVERRIDE if the progress bar does not say it: how complete the condition is, from 0 to 1, for
## reinforcements that wait for it (see ObjectiveTrigger). Below 0 it cannot be told.
func get_completion() -> float:
	return get_progress()

## OVERRIDE to change how the player's units fight on Auto because of this condition. Null for no change.
func get_player_style() -> BattleStyle:
	return null

## OVERRIDE: the condition in a few words, for the level select screen. `level` is not being
## played: it is not in the scene tree and start() was not called.
@abstract func get_summary(level: BaseBattleLevel) -> String

# Minutes and seconds, rounded up, so it only shows 0:00 when the time is over.
func _format_seconds(time: float) -> String:
	var seconds := ceili(time)
	@warning_ignore("integer_division")
	return "%d:%02d" % [seconds / 60, seconds % 60]

# The name of the level's Target Enemy, or an empty text when it has none.
func _get_target_name(level: BaseBattleLevel) -> String:
	return level.target_enemy.unit_data.display_name if level.target_enemy else ""

# For conditions about the level's Target Enemy: puts the marker over it, makes the player's units
# on Auto go for it first and returns its name, or an empty text when the level has none.
func _mark_target() -> String:
	var target := _level.target_enemy
	if target == null:
		push_error("A victory condition of '%s' needs a Target Enemy." % _level.name)
		return ""
	target.is_objective = true
	# Two conditions can be about the same target.
	if not target.get_children().any(func(child: Node) -> bool: return child is TargetMarker):
		target.add_child(TargetMarker.new())
	return _get_target_name(_level)

# For conditions about the level's Zone.
func _require_zone() -> void:
	if _level.zone == null:
		push_error("A victory condition of '%s' needs a Zone." % _level.name)
