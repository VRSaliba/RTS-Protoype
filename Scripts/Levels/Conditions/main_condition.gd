@abstract
class_name MainCondition
extends BattleCondition
## What the player has to do to win a level. Every level has one, picked in its inspector.

## Rules that belong to this condition: breaking any of them loses the battle.
@export var extra_conditions: Array[ExtraCondition] = []

## OVERRIDE: whether the player has done it. BattleObjectives checks the defeats first, so
## winning and losing at the same moment is a defeat.
@abstract func is_completed() -> bool

## OVERRIDE: what the victory screen says.
@abstract func get_victory_text() -> String
