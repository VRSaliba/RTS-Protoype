@tool
@abstract
class_name SkillData
extends Resource
## Base of every skill. It only holds what the player sees. The two kinds of
## skill extend it:
##   ActiveSkillData  - used on purpose (by pressing its icon), has a cooldown and a cost.
##   PassiveSkillData - always on, reacts to things that happen to the unit.
##
## Every skill is a .tres file made in the inspector. What it does is its list of
## SkillEffects, each one a .tres file of its own. See Resources/Units/Skills for samples.

## The name shown to the player.
@export var name: String
## Shown in the information of the unit. Without one, the first letters of the name are used.
@export var icon: Texture2D
## Everything about the skill, for the player to read.
@export_multiline var description: String

## The value of Allowed Weapons with everything ticked.
const ANY_WEAPON: int = 7

@export_group("Who Can Equip It")
## On: only the unit in Exclusive Unit can equip this skill, whatever its types.
## Off: every unit with the types ticked below can.
@export var exclusive: bool = false:
	set(value):
		exclusive = value
		notify_property_list_changed()
## The UnitData file of the only unit that can equip this skill. Empty: no unit can.
## It is a file path, not the UnitData itself, because a unit's data already names its skills
## and the two files would load each other.
@export_file("*unit_data.tres") var exclusive_unit: String = ""
## Which units can equip this skill in Squad Setup. A unit needs its role and its movement
## ticked, and to carry at least one of the weapons ticked. With every weapon ticked it needs none.
## A category with nothing ticked lets no unit equip the skill.
## A unit's starting skills, set in its UnitData, are not checked.
@export_flags("Tank", "Fighter", "Assassin", "Disrupter", "Support") var allowed_roles: int = 31
@export_flags("Ground", "Flying") var allowed_movements: int = 3
@export_flags("Melee", "Gun", "Artillery") var allowed_weapons: int = ANY_WEAPON
@export_group("")

## Shows either the exclusive unit or the types, whichever decides.
func _validate_property(property: Dictionary) -> void:
	var hide: bool = false
	match String(property.name):
		"exclusive_unit":
			hide = not exclusive
		"allowed_roles", "allowed_movements", "allowed_weapons":
			hide = exclusive
	if hide:
		property.usage = PROPERTY_USAGE_NO_EDITOR
