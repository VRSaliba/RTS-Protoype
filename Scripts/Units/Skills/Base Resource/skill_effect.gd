@tool
@abstract
class_name SkillEffect
extends Resource
## One thing a skill does (deal damage, heal, change a stat...). Skills hold a list of
## effects, and each effect says who it affects, how strong it is and how long it lasts. How
## likely it is to work is set in the skill (see SkillEffectEntry).
##
## Every effect is a .tres file of its own: FileSystem > right click > Create New >
## Resource > DamageEffect, HealEffect or StatEffect. Any number of skills can use the same
## file, so changing it changes all of them. Duplicate the file to change only one skill.
## On a unit it counts as one effect, whichever skill put it there: it gains a stack or
## starts its time again.
##
## To make a new kind of effect: create a script that `extends SkillEffect` (or
## AmountEffect, if its strength is a number of health points), give it a class_name,
## put @tool on its first line and override apply_once(). It then shows up in the Create New
## > Resource window.
##
## Units share effects, so an effect must never store anything that changes during a
## battle. StatusComponent keeps track of the effects that last.

@export_group("Who it affects")
## The unit that uses the skill, even when it is not one of the skill's targets.
@export var affects_caster: bool = false
## Targets on the caster's team and the teams allied with it.
@export var affects_allies: bool = false
## Targets that are neither allied nor hostile.
@export var affects_neutrals: bool = false
## Targets that are hostile to the caster.
@export var affects_enemies: bool = false

@export_group("Duration")
## Off: damage and healing happen once, and stat changes last for the whole battle.
## On: the effect stays on the unit for some time.
@export_custom(PROPERTY_HINT_GROUP_ENABLE, "") var has_duration: bool = false
## How long the effect stays on the unit, in seconds of battle time.
@export_range(0.1, 60.0, 0.1, "or_greater", "suffix:s") var duration: float = 3.0
## Damage and healing over time happen every time this many seconds pass. Their strength
## is per second: each tick applies the strength multiplied by this, so a shorter interval
## means smaller ticks more often, not more damage. With an interval longer than the
## duration it never ticks. Everything uses 0.2, so all damage and healing over time has the same rate.
@export_range(0.1, 10.0, 0.1, "or_greater", "suffix:s") var tick_interval: float = 0.2
## How many times the effect can pile up on one unit. Applying it again always restarts
## the duration, and adds a stack until this many are reached.
@export_range(1, 20, 1, "or_greater") var max_stacks: int = 1

# How many times it ticks in its whole duration, for descriptions.
var tick_count: int:
	get:
		return floori(duration / tick_interval + 0.001)

@export_group("Shown on the unit")
## Only for effects that stay on the unit. Name shown above the unit, and on its buffs or
## debuffs when it is selected. Without a name and an icon, nothing is shown.
@export var status_name: String
## Picture for the buffs and debuffs of the selected unit. Without one, the first letters
## of the name are used.
@export var status_icon: Texture2D
## For effects with a duration: the unit glows in this color while it is on it (see BuffGlow).
## The alpha is how strong it glows. Transparent = no glow.
@export var glow_color: Color = Color.TRANSPARENT

@export_group("")
## Optional scene played around every unit the effect lands on, at that moment. Mostly for
## passives, because an active skill has a Visual of its own. Its root must use the SkillVisual
## script. The ticks of an effect that lasts do not play it again, and neither does healing a
## unit that has full health.
@export var visual: PackedScene

## Applies the effect to everyone it affects among `targets`, with a separate roll of
## `chance` (in percent) for each of them. `event_damage` is the damage that triggered a
## passive. `from_passive` damage does not trigger more passives, so two passives can never
## set each other off forever. `credit` is the skill, for the statistics.
func apply(caster: BaseUnit, targets: Array[BaseUnit], chance: float,
		credit: UnitBattleStats.Source, event_damage: float = 0.0, from_passive: bool = false) -> void:
	for unit in get_affected_units(caster, targets):
		if not BaseUnit.is_alive(unit):
			continue
		if chance < 100.0 and randf() * 100.0 >= chance:
			continue
		_show_visual(unit)
		if stays_on_unit():
			unit.statuses.add(self, get_amount(caster, unit, event_damage), caster, credit)
			if is_harmful():
				Diplomacy.report_attack(caster.team, unit.team)
		else:
			apply_once(caster, unit, get_amount(caster, unit, event_damage), from_passive, credit)

# A passive that triggers at the start of the battle does it before the unit is ready: there is
# nothing to show yet.
func _show_visual(unit: BaseUnit) -> void:
	if visual != null and unit.is_node_ready() and is_useful_for(unit):
		SkillVisual.spawn(visual, unit.get_parent(), unit.global_position, unit.get_body_radius())

## The units among `targets` this effect is for, plus the caster if it affects it.
func get_affected_units(caster: BaseUnit, targets: Array[BaseUnit]) -> Array[BaseUnit]:
	var result: Array[BaseUnit] = []
	for unit in targets:
		if is_for(caster, unit):
			result.append(unit)
	if affects_caster and not result.has(caster):
		result.append(caster)
	return result

## Whether this effect is for `unit` when the skill targets it. A caster that targets
## itself counts as an ally.
func is_for(caster: BaseUnit, unit: BaseUnit) -> bool:
	if unit == caster and affects_caster:
		return true
	match Diplomacy.get_stance(caster.team, unit.team):
		Teams.Stance.ALLIED: return affects_allies
		Teams.Stance.NEUTRAL: return affects_neutrals
	return affects_enemies

## A number of the effect for the description of a skill, by its name (see SkillData). Null when there
## is none with that name.
func get_description_value(value_name: String) -> Variant:
	return get(value_name)

# --- Override these in your effect -------------------------------------------

## OVERRIDE: what happens to `unit` when the effect has no duration. Pass `credit` on to whatever
## damages, heals or controls the unit.
func apply_once(_caster: BaseUnit, _unit: BaseUnit, _amount: float, _from_passive: bool,
		_credit: UnitBattleStats.Source) -> void:
	pass

## OVERRIDE: the strength of the effect when `caster` uses it on `unit`.
func get_amount(_caster: BaseUnit, _unit: BaseUnit, _event_damage: float) -> float:
	return 0.0

## OVERRIDE: false when the effect would do nothing for `unit`. A skill cannot be used
## when none of its effects are useful.
func is_useful_for(_unit: BaseUnit) -> bool:
	return true

## OVERRIDE: whether putting this effect on a neutral unit counts as attacking it.
func is_harmful() -> bool:
	return false

## OVERRIDE: whether the effect stays on the unit instead of happening once.
func stays_on_unit() -> bool:
	return has_duration

## OVERRIDE: what happens to `unit` at the moment the effect is put on it, if it stays there.
func on_added(_unit: BaseUnit) -> void:
	pass

## OVERRIDE: seconds between ticks while the effect is on a unit. 0 = it never ticks.
func get_tick_interval() -> float:
	return tick_interval

## OVERRIDE: what happens to `unit` at every tick. `amount` is only this tick's share.
func tick(_unit: BaseUnit, _amount: float, _credit: UnitBattleStats.Source) -> void:
	pass
