@tool
class_name TauntEffect
extends ControlEffect
## The unit has to attack the one that used the skill, whatever it was doing or ordered to do.
## While it cannot get to them, it attacks somebody else. A taunt goes before a mark (see
## MarkEffect) and before the objective unit, and ends early when the one who taunted dies.

func on_added(unit: BaseUnit) -> void:
	unit.check_forced_target()
