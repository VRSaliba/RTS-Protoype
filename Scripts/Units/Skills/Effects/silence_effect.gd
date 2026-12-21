@tool
class_name SilenceEffect
extends ControlEffect
## The unit cannot use its active skill. A skill it was about to use is lost, but costs nothing.

func on_added(unit: BaseUnit) -> void:
	unit.cancel_skill()
