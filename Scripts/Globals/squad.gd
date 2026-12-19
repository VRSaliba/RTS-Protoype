class_name Squad
extends RefCounted
## The units the player takes into the next battle, and what each roster unit carries.
## GameManager keeps one for as long as the game runs, so the choices made in Squad Setup
## stay when the player goes back to the title screen.
##
## A loadout is the unit's own UnitData copied, with the skills and items the player chose.
## Battles read it like any other UnitData. A roster unit keeps its loadout while it is out
## of the squad, so putting it back brings back what it carried.

## The roster units in the squad, in the order of the level's spawn points. Each one only once.
var members: Array[UnitData] = []

# Roster unit -> its loadout. Made when a unit's loadout is first needed.
var _loadouts: Dictionary[UnitData, UnitData] = {}

## What `roster_unit` carries. Change its skills and items to change the unit.
func get_loadout(roster_unit: UnitData) -> UnitData:
	if not _loadouts.has(roster_unit):
		# A shallow copy: the stats, skills and items stay the shared files, and only the
		# copy's choice of them changes.
		var loadout := roster_unit.duplicate() as UnitData
		# These hold choices of the player, so they cannot be shared with the file.
		loadout.enhancer_passives = loadout.enhancer_passives.duplicate()
		loadout.weapon_targeting = loadout.weapon_targeting.duplicate()
		_loadouts[roster_unit] = loadout
	return _loadouts[roster_unit]

func has_member(roster_unit: UnitData) -> bool:
	return members.has(roster_unit)

## Adds `roster_unit` at the end of the squad, unless it holds `max_size` units already.
func add_member(roster_unit: UnitData, max_size: int) -> void:
	if not members.has(roster_unit) and members.size() < max_size:
		members.append(roster_unit)

func remove_member(roster_unit: UnitData) -> void:
	members.erase(roster_unit)

## Makes the squad fit a level that takes `max_size` units: units past that number leave it,
## and an empty squad gets the first units of `roster`.
func fit_to(max_size: int, roster: Array[UnitData]) -> void:
	if members.size() > max_size:
		members.resize(max_size)
	if members.is_empty():
		for roster_unit in roster:
			add_member(roster_unit, max_size)

## The loadouts of the squad's units, in order, for the level to spawn.
func get_battle_units() -> Array[UnitData]:
	var result: Array[UnitData] = []
	for roster_unit in members:
		result.append(get_loadout(roster_unit))
	return result
