@tool
class_name PassiveSkillData
extends SkillData
## A skill that is always on: when its trigger happens, it applies its effects.
##
## To make a new passive: FileSystem > right click > Create New > Resource >
## PassiveSkillData. Choose the trigger, add effect files and their chances to its Effects
## list, and drop it in a UnitData's "Passive Skill" slot. No code is needed.

## When the effects are applied.
## BATTLE_START: once. Use a stat effect without a duration for a permanent bonus.
## DAMAGE_DEALT: the unit damaged someone, who becomes the target.
## DAMAGE_TAKEN: the unit was damaged. The attacker becomes the target.
## INTERVAL:     again and again, every few seconds.
## BATTLE_START and INTERVAL have no target, so only effects on the caster work with them.
## Damage over time and damage from passives trigger nothing.
enum Trigger { BATTLE_START, DAMAGE_DEALT, DAMAGE_TAKEN, INTERVAL }

@export_group("Trigger")
@export var trigger: Trigger = Trigger.BATTLE_START:
	set(value):
		trigger = value
		notify_property_list_changed()
## INTERVAL only: seconds of battle time between one time and the next.
## It is not a cooldown, so the unit's skill_cooldown_reduction stat does not change it.
@export_range(0.1, 60.0, 0.1, "or_greater", "suffix:s") var interval: float = 1.0
## DAMAGE_DEALT and DAMAGE_TAKEN only: seconds of battle time before the passive can happen
## again. Hits during that time do nothing. 0 = every hit counts.
## The unit's skill_cooldown_reduction stat makes it shorter.
@export_range(0.0, 60.0, 0.1, "or_greater", "suffix:s") var cooldown: float = 0.0
## DAMAGE_DEALT and DAMAGE_TAKEN only. On: every target has its own cooldown, so the passive can
## happen to another unit right away. Off: one cooldown for all of them.
@export var cooldown_per_target: bool = false
## DAMAGE_DEALT only. On: only the melee weapon triggers the passive, and active skills whose damage
## comes from the melee attack. Skills that hit an area never do.
@export var melee_only: bool = false

@export_group("")
## What the skill does, in this order. Every entry is an effect file, its chance to work and
## how long to wait before the next effects.
## The same file can be used more than once.
@export var effects: Array[SkillEffectEntry]

## Applies every effect. `target` is the other unit involved, if there is one, and
## `event_damage` the damage that triggered the passive.
func apply_effects(unit: BaseUnit, target: BaseUnit = null, event_damage: float = 0.0) -> void:
	var targets: Array[BaseUnit] = []
	if BaseUnit.is_alive(target):
		targets.append(target)
	SkillEffectEntry.apply_all(effects, unit, targets, unit.battle_stats.get_source(self), event_damage, true)

## Whether damage dealt with `source` (the ItemData of a weapon or an ActiveSkillData) triggers the passive.
func reacts_to(source: Resource) -> bool:
	if not melee_only:
		return true
	if source is ActiveSkillData:
		return source.deals_melee_damage() and not source.is_area()
	return source is ItemData and source.slot == ItemData.Slot.MELEE

## The stat changes the unit has from the start of the battle to its end because of this passive.
## The ones that need a hit, end or can fail are left out.
func get_permanent_stat_effects() -> Array[StatEffect]:
	var result: Array[StatEffect] = []
	if trigger != Trigger.BATTLE_START:
		return result
	for entry in effects:
		if entry != null and entry.effect is StatEffect and entry.effect.affects_caster \
				and not entry.effect.has_duration and entry.chance >= 100.0:
			result.append(entry.effect)
	return result

func _validate_property(property: Dictionary) -> void:
	super(property)
	var hide: bool = false
	match String(property.name):
		"interval":
			hide = trigger != Trigger.INTERVAL
		"cooldown", "cooldown_per_target":
			hide = trigger != Trigger.DAMAGE_DEALT and trigger != Trigger.DAMAGE_TAKEN
		"melee_only":
			hide = trigger != Trigger.DAMAGE_DEALT
	if hide:
		property.usage = PROPERTY_USAGE_NO_EDITOR
