@tool
@abstract
class_name ReinforcementTrigger
extends Resource
## What makes Reinforcements come. The countdown on the map starts when it happens, so the units
## arrive after their Warning Time.
##
## To make a new one: create a script that `extends ReinforcementTrigger`, give it a class_name,
## put @tool on its first line and override is_met(). It then shows up in the inspector.
## Several Reinforcements can share a trigger, so it must not store anything about the battle.

## OVERRIDE: whether it happens right now. Asked every physics step of the battle until it does.
## `reinforcements` is who asks.
@abstract func is_met(level: BaseBattleLevel, reinforcements: Reinforcements) -> bool
