class_name SquadCatalog
extends Resource
## Everything the player can choose from in Squad Setup: the units they can bring, and the
## items and skills those units can carry. A skill is only offered to the units it allows (see
## Who Can Equip It in SkillData). An item is only offered in the slot it fits, and to the units
## that list it in their Item Choices.
## Edit Resources/squad_catalog.tres to change what is offered.

## The units the player can put in the squad, in the order they are listed.
@export var roster: Array[UnitData] = []
## The items on offer, in the order they are listed. Each unit only sees those it can carry.
@export var items: Array[ItemData] = []
@export var active_skills: Array[ActiveSkillData] = []
@export var passive_skills: Array[PassiveSkillData] = []

## The items on offer that fit `slot` and that `unit` can carry, in the order they are listed.
func get_items_for(slot: ItemData.Slot, unit: UnitData) -> Array[ItemData]:
	var result: Array[ItemData] = []
	for item in items:
		if item != null and item.slot == slot and unit.can_carry(item):
			result.append(item)
	return result

## Whether only one unit of the roster can equip `choice`, an item or a skill.
func is_exclusive(choice: Resource) -> bool:
	if choice is SkillData:
		return choice.exclusive
	return roster.filter(func(unit: UnitData) -> bool: return unit.can_carry(choice)).size() == 1
