class_name UnitData
extends Resource

@export var display_name: String
@export var icon: Texture2D
@export var model_scene: PackedScene
@export var base_stats: UnitBaseStats

@export_group("Types")
## What the unit does in a fight. Role and movement decide, together with the weapons the unit
## carries, which skills the player can equip on it (see Who Can Equip It in each skill). The
## role also decides what the unit does while it acts by itself (see ObjectiveTactics), and what earns it
## points for the MVP (see MvpRules).
## This is the natural role: the items, main weapon and skills the player gives the unit can change the
## role of its loadout (see RoleRules).
@export var role: UnitTypes.Role = UnitTypes.Role.FIGHTER
@export var movement: UnitTypes.Movement = UnitTypes.Movement.GROUND

@export_group("Skills")
## Used by pressing its icon.
@export var active_skill: ActiveSkillData
## Always on. This is the unit's natural passive; enhancer items can add more.
@export var passive_skill: PassiveSkillData

@export_group("Items")
## The item in each slot, or empty for none. An item only goes in the slot it fits. These are
## the unit's starting items: the player can change them in Squad Setup. A unit without any
## weapon does not attack.
@export var melee_item: ItemData
@export var gun_item: ItemData
@export var artillery_item: ItemData
## The items the player can give this unit in Squad Setup, in the slot they fit. List its
## starting items too, or the player cannot put them back after a swap. Empty: no items to
## choose from.
@export var item_choices: Array[ItemData] = []
## The passive skill in each enhancer that opens a passive slot, by the slot of the enhancer.
@export var enhancer_passives: Dictionary[ItemData.Slot, PassiveSkillData] = {}

@export_group("Weapon Use")
## The slot of the main weapon: the unit moves to where it can attack with it. Without a
## weapon there, the first weapon the unit carries is the main one.
@export var preferred_weapon: ItemData.Slot = ItemData.Slot.MELEE
## Who each of the other weapons attacks, by slot. Slots that are not listed use Closest.
@export var weapon_targeting: Dictionary[ItemData.Slot, ActiveSkillData.AutoTargetOrder] = {}

## The level and experience of a loadout (see Squad). They are not part of the unit's file: units
## placed in a level have their own Level instead.
var level: int = 1
## Towards the next level: it starts again from 0 at each one.
var experience: int = 0

## Which of these requirements of an item or skill the unit does not meet yet, for the player to
## read ("level 5, 120 melee attack"). Empty when it meets them all. Only its own stats count, so
## an item can never unlock another one.
func get_missing_requirements(required_level: int, required_stats: Dictionary[StatEffect.Stat, float]) -> String:
	var missing: PackedStringArray = []
	if level < required_level:
		missing.append("level %d" % required_level)
	var stats := base_stats.at_level(level)
	for stat in required_stats:
		if stats.get(StatEffect.Stat.find_key(stat).to_lower()) < required_stats[stat]:
			var needed := String.num(StatEffect.get_shown_value(stat, required_stats[stat]), 2).trim_suffix(".0")
			missing.append("%s%s %s" % [needed, "%" if StatEffect.is_percentage(stat) else "", StatEffect.get_stat_label(stat)])
	return ", ".join(missing)

## Whether the player can equip `skill` on this unit: the skill must allow the role of
## `loadout`, the unit's movement and one of the weapons `loadout` carries. An exclusive skill only allows its own
## unit instead. The skill's level and stats are checked apart (get_missing_requirements()).
## Ask the unit's own file and pass its loadout: the loadout is a copy, so it
## has no file to compare.
func can_equip_skill(skill: SkillData, loadout: UnitData) -> bool:
	if skill.exclusive:
		return not skill.exclusive_unit.is_empty() \
				and ResourceUID.ensure_path(skill.exclusive_unit) == resource_path
	return skill.allowed_roles & (1 << loadout.role) != 0 \
			and skill.allowed_movements & (1 << movement) != 0 \
			and (skill.allowed_weapons == SkillData.ANY_WEAPON
			or loadout.get_weapon_slots().any(func(slot: ItemData.Slot) -> bool:
				return skill.allowed_weapons & (1 << slot) != 0))

## Whether the player can give `item` to this unit (see Item Choices).
func can_carry(item: ItemData) -> bool:
	return item_choices.has(item)

func get_item(slot: ItemData.Slot) -> ItemData:
	match slot:
		ItemData.Slot.GUN: return gun_item
		ItemData.Slot.ARTILLERY: return artillery_item
	return melee_item

func set_item(slot: ItemData.Slot, item: ItemData) -> void:
	match slot:
		ItemData.Slot.MELEE: melee_item = item
		ItemData.Slot.GUN: gun_item = item
		ItemData.Slot.ARTILLERY: artillery_item = item

## Every item the unit carries, without the empty slots.
func get_items() -> Array[ItemData]:
	var result: Array[ItemData] = []
	for slot: ItemData.Slot in ItemData.Slot.values():
		if get_item(slot) != null:
			result.append(get_item(slot))
	return result

## The slots that hold a weapon.
func get_weapon_slots() -> Array[ItemData.Slot]:
	var result: Array[ItemData.Slot] = []
	for slot: ItemData.Slot in ItemData.Slot.values():
		if get_item(slot) != null and get_item(slot).is_weapon():
			result.append(slot)
	return result

## The slot of the main weapon (see Preferred Weapon), or -1 without any weapon.
func get_main_weapon_slot() -> int:
	var slots := get_weapon_slots()
	if slots.is_empty():
		return -1
	return preferred_weapon if slots.has(preferred_weapon) else slots[0]

## The weapons that the item in `slot` makes: a gun that is not the main weapon makes one for
## each side of the unit, any other weapon a single one.
func get_weapon_sides(slot: ItemData.Slot) -> Array[ItemData.MountSide]:
	if slot == ItemData.Slot.GUN and slot != get_main_weapon_slot() and get_item(slot) != null \
			and get_item(slot).is_weapon():
		return [ItemData.MountSide.LEFT, ItemData.MountSide.RIGHT]
	return [ItemData.MountSide.BOTH]

func get_weapon_targeting(slot: ItemData.Slot) -> ActiveSkillData.AutoTargetOrder:
	return weapon_targeting.get(slot, ActiveSkillData.AutoTargetOrder.CLOSEST)

## The passive skill the enhancer in `slot` gives: its own, or the one picked for it. Null
## without one.
func get_item_passive(slot: ItemData.Slot) -> PassiveSkillData:
	var item := get_item(slot)
	if item == null or item.is_weapon():
		return null
	return enhancer_passives.get(slot) if item.opens_passive_slot() else item.passive

## Every skill the unit has: the active one, the natural passive and those of its enhancers.
func get_skills() -> Array[SkillData]:
	var result: Array[SkillData] = []
	for skill: SkillData in [active_skill, passive_skill] + get_item_passives():
		if skill != null:
			result.append(skill)
	return result

## Every passive skill the unit's enhancers give. Each one counts only once, so it is left out
## when it is also the natural passive or another enhancer gives it.
func get_item_passives() -> Array[PassiveSkillData]:
	var result: Array[PassiveSkillData] = []
	for slot: ItemData.Slot in ItemData.Slot.values():
		var passive := get_item_passive(slot)
		if passive != null and passive != passive_skill and not result.has(passive):
			result.append(passive)
	return result
