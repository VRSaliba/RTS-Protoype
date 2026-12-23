@abstract
class_name OptionalObjective
extends BattleCondition
## Something extra the player can do in a level for more experience. It never wins or loses the
## battle, and only counts when the battle is won.

## OVERRIDE: whether it would count if the battle was won right now.
@abstract func is_completed() -> bool
