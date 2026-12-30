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
## Everything about the skill, for the player to read. Write its numbers as placeholders, which the
## game fills in with the real values:
##   {cast_range}: a value of the skill, by its name in the code.
##   {1.duration}: a value of the first effect in the list, or its chance or wait_after.
##   {2.movement_speed}: how much the second effect, a StatEffect, changes that stat.
##   {1.event_damage_multiplier%}: a fraction shown as a percent (0.2 = 20%).
## Effects also have tick_count, attack_multiplier_per_tick (damage and healing) and stun_time
## (knockbacks). Numbers never show a minus sign: say "less" or "slower" in the text.
##   {1.result}: what the damage or healing of the first effect comes to with the unit's stats, like
## " (= 216)". Write it right after the last word, without a space. It is one tick if the effect ticks,
## and it is before defense. Left out where no unit is shown.
## {cooldown} also shows the time after the unit's cooldown reduction: "7.5 (base 10)".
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
@export_flags("Tank", "Fighter", "Assassin", "Disrupter", "Support", "Gunner", "Bombardier") var allowed_roles: int = 127
@export_flags("Ground", "Flying") var allowed_movements: int = 3
@export_flags("Melee", "Gun", "Artillery") var allowed_weapons: int = ANY_WEAPON

@export_group("Requirements")
## The level a unit needs to equip this skill in Squad Setup.
@export_range(1, LevelingRules.MAX_LEVEL) var required_level: int = 1
## The stats a unit needs to equip it, one entry per stat: its own stats at its level, without
## what its items change. A unit's starting skills are not checked.
@export var required_stats: Dictionary[StatEffect.Stat, float] = {}

@export_group("Role")
## How much this skill makes a unit more of each role, in points, when it is not one of its starting
## skills (see RoleRules). Fighter and Assassin only count with a melee main weapon, Gunner with a gun and
## Bombardier with artillery. Exclusive skills have none: their unit starts with them.
@export var role_points: Dictionary[UnitTypes.Role, float] = {}
@export_group("")

## The description with its placeholders filled in. Always show this one to the player.
## `stats` are those of the unit that has the skill, if there is one.
func get_description(stats: UnitBaseStats = null) -> String:
	var text := description
	for found in RegEx.create_from_string("\\{(?:(\\d+)\\.)?(\\w+)(%?)\\}").search_all(description):
		var place := found.get_string(1)
		var value_name := found.get_string(2)
		var is_result := value_name == "result"
		if is_result and stats == null:
			text = text.replace(found.get_string(), "")
			continue
		var value: Variant
		if place.is_empty():
			value = get(value_name)
		elif is_result:
			value = _get_effect_result(place.to_int(), stats)
		else:
			value = _get_effect_value(place.to_int(), value_name)
		if not (value is float or value is int):
			push_error("The description of %s has an unknown number: %s" % [name, found.get_string()])
			continue
		var is_fraction := not found.get_string(3).is_empty()
		var number := absf(value) * (100.0 if is_fraction else 1.0)
		# 6 seconds, not 6.0.
		var shown := String.num(number, 2 if is_result else 3).trim_suffix(".0")
		if is_fraction:
			shown += "%"
		elif is_result:
			shown = " (= %s)" % shown
		elif stats and place.is_empty() and value_name == "cooldown":
			var real := String.num(stats.get_skill_cooldown(value), 2).trim_suffix(".0")
			if real != shown:
				shown = "%s (base %s)" % [real, shown]
		text = text.replace(found.get_string(), shown)
	return text

## OVERRIDE: the description with whatever else the player needs to know to use the skill. `stats` are
## those of the unit that has it, if there is one.
func get_full_description(stats: UnitBaseStats = null) -> String:
	return get_description(stats)

# Null when that effect is not damage or healing.
func _get_effect_result(place: int, stats: UnitBaseStats) -> Variant:
	var entries: Array[SkillEffectEntry] = get("effects")
	if place < 1 or place > entries.size():
		return null
	var effect := entries[place - 1].effect as AmountEffect
	return effect.get_result(stats) if effect else null

# A value of an effect in the skill's list, or of its entry there. `place` counts from 1.
func _get_effect_value(place: int, value_name: String) -> Variant:
	var entries: Array[SkillEffectEntry] = get("effects")
	if place < 1 or place > entries.size():
		return null
	var entry := entries[place - 1]
	var value: Variant = entry.get(value_name)
	return value if value != null else entry.effect.get_description_value(value_name)

## Shows either the exclusive unit or the types, whichever decides.
func _validate_property(property: Dictionary) -> void:
	var hide: bool = false
	match String(property.name):
		"exclusive_unit":
			hide = not exclusive
		"allowed_roles", "allowed_movements", "allowed_weapons", "role_points":
			hide = exclusive
	if hide:
		property.usage = PROPERTY_USAGE_NO_EDITOR
