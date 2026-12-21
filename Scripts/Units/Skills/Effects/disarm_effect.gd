@tool
class_name DisarmEffect
extends ControlEffect
## The unit cannot attack with any of its weapons. It can still walk, turn and use its skill. An
## attack it was in the middle of is lost, but shells already in the air still land.

func on_added(unit: BaseUnit) -> void:
	unit.cancel_attack()
