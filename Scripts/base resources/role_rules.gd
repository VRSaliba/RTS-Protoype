class_name RoleRules
extends Resource
## Works out the role of one of the player's units from how it is set up. Every role gets points, and the
## one with the most wins. A tie keeps the unit's natural role, the one in its file.
## Only what differs from the unit's starting setup counts, so with its own items it always has its
## natural role. The points of each item and skill are in its
## file (Role Points in ItemData and SkillData).
## Edit Resources/role_rules.tres to change it. Units placed in a level keep the role in their file.

## For the unit's natural role. The higher, the more it takes to change the role.
@export_range(0.0, 20.0, 0.5, "or_greater") var natural_points: float = 5.0
## For the role that suits the main weapon (see MAIN_WEAPON_ROLES), when it is of another kind than the
## one the unit starts with.
@export_range(0.0, 20.0, 0.5, "or_greater") var main_weapon_points: float = 6.0

## The role that suits each kind of main weapon.
const MAIN_WEAPON_ROLES: Dictionary[ItemData.Slot, UnitTypes.Role] = {
	ItemData.Slot.MELEE: UnitTypes.Role.FIGHTER,
	ItemData.Slot.GUN: UnitTypes.Role.GUNNER,
	ItemData.Slot.ARTILLERY: UnitTypes.Role.BOMBARDIER,
}
## The kind of main weapon a role needs for the points of items and skills to count. The others do not care: helping
## guns does not make a gunner of a unit that fights with something else.
const NEEDED_MAIN_WEAPONS: Dictionary[UnitTypes.Role, ItemData.Slot] = {
	UnitTypes.Role.FIGHTER: ItemData.Slot.MELEE,
	UnitTypes.Role.ASSASSIN: ItemData.Slot.MELEE,
	UnitTypes.Role.GUNNER: ItemData.Slot.GUN,
	UnitTypes.Role.BOMBARDIER: ItemData.Slot.ARTILLERY,
}

## The role of `roster_unit` with what `loadout` carries.
func get_role(roster_unit: UnitData, loadout: UnitData) -> UnitTypes.Role:
	var main_slot := loadout.get_main_weapon_slot()
	# A unit that cannot attack is not better at anything else.
	if main_slot == -1:
		return roster_unit.role
	var points: Dictionary[UnitTypes.Role, float] = {roster_unit.role: natural_points}
	if main_slot != roster_unit.get_main_weapon_slot():
		_add_points(points, MAIN_WEAPON_ROLES[main_slot], main_weapon_points)
	# Untyped, because items and skills share no class.
	var carried: Array = loadout.get_items() + loadout.get_skills()
	var starting: Array = roster_unit.get_items() + roster_unit.get_skills()
	for thing in carried:
		if starting.has(thing):
			continue
		for role: UnitTypes.Role in thing.role_points:
			if NEEDED_MAIN_WEAPONS.get(role, main_slot) == main_slot:
				_add_points(points, role, thing.role_points[role])
	var best := roster_unit.role
	# In the order of the list, so that a tie between other roles always ends the same way.
	for role: UnitTypes.Role in UnitTypes.Role.values():
		if points.get(role, 0.0) > points[best]:
			best = role
	return best

func _add_points(points: Dictionary[UnitTypes.Role, float], role: UnitTypes.Role, amount: float) -> void:
	points[role] = points.get(role, 0.0) + amount
