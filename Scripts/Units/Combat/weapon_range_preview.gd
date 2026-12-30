class_name WeaponRangePreview
extends Node3D
## Shows on the ground where each weapon of a unit can hit, in a color per slot. An area leaves out
## what is too close for the weapon (see Min Range in ItemData), and the one of a gun is the arc it can
## turn in. Like the range of a skill, an enemy is close enough when its body touches the outer edge.
## Height counts, but not whether something blocks the sight.
##
## The battle level creates one for the selected unit, so nothing is added to scenes.

## The color of the weapons of each slot.
const COLORS: Dictionary[ItemData.Slot, Color] = {
	ItemData.Slot.MELEE: Color(1.0, 0.5, 0.25, 0.8),
	ItemData.Slot.GUN: Color(0.95, 0.95, 1.0, 0.8),
	ItemData.Slot.ARTILLERY: Color(0.75, 0.45, 1.0, 0.8),
}
const FILL_ALPHA: float = 0.06
const RING_WIDTH: float = 0.08

var _unit: BaseUnit


func _init() -> void:
	# It is placed every rendered frame, where the unit is drawn.
	physics_interpolation_mode = PHYSICS_INTERPOLATION_MODE_OFF


## Shows the weapons of `unit`, or nothing when it is null. Call it every frame, because the unit
## can walk and turn.
func show_unit(unit: BaseUnit) -> void:
	visible = unit != null
	if unit == null:
		return
	if unit != _unit:
		_unit = unit
		_make_areas()
	var unit_transform := unit.get_global_transform_interpolated()
	global_position = unit_transform.origin
	global_rotation = Vector3(0.0, unit_transform.basis.get_euler().y, 0.0)


# One shape per weapon. The guns on both sides of a unit are two weapons.
func _make_areas() -> void:
	for child in get_children():
		child.queue_free()
	var half_height := _unit.get_body_height() / 2.0
	for weapon in _unit.weapons:
		var color := COLORS[weapon.item.slot]
		var arc := weapon.get_arc()
		var area := GroundShape.new()
		area.set_look(Color(color, FILL_ALPHA), color, RING_WIDTH)
		area.set_circle(weapon.item.max_range, weapon.item.min_range, _unit.get_body_radius())
		area.set_arc((arc.x + arc.y) / 2.0, (arc.y - arc.x) / 2.0)
		area.set_heights(-half_height - SkillAreaPreview.TARGET_HEIGHT, half_height)
		add_child(area)
