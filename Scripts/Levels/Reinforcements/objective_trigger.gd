@tool
class_name ObjectiveTrigger
extends ReinforcementTrigger
## Reinforcements come when a victory condition is complete enough. What that means depends on the
## condition: how long a zone was held, how many of the first enemies are gone, how much health the
## target or the leader lost, or how much of the time is over.

enum Condition { MAIN, ANY_EXTRA }

## Which condition: what the player has to do, or any of the extra ones that would lose the battle.
@export var condition: Condition = Condition.MAIN
## How complete it has to be: 0.5 = half.
@export_range(0.0, 1.0, 0.05) var completion: float = 0.5

func is_met(level: BaseBattleLevel, _reinforcements: Reinforcements) -> bool:
	return level.get_conditions().any(func(other: BattleCondition) -> bool:
		return (other is MainCondition) == (condition == Condition.MAIN) and other.get_completion() >= completion)
