@tool
class_name StunEffect
extends ControlEffect
## The unit can do nothing: it does not walk, turn, attack or use its skill. The attack or
## skill it was in the middle of is lost. A skill cut short this way costs nothing. Orders given
## meanwhile are carried out when the stun ends.

func on_added(unit: BaseUnit) -> void:
	unit.interrupt()
