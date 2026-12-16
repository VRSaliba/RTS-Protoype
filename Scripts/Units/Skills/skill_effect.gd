@tool
@abstract
class_name SkillEffect
extends Resource
## One thing a skill does (deal damage, heal, change a stat...). Skills hold a list of
## effects, and each effect says who it affects, how strong it is, how likely it is and
## how long it lasts.
##
## To make a new kind of effect: create a script that `extends SkillEffect` (or
## AmountEffect, if its strength is a number of health points), give it a class_name,
## put @tool on its first line and override apply_once(). It then shows up in the list
## when you add an effect to a skill in the inspector.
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

@export_group("Chance to apply")
## How likely the effect is to work, in percent. It is rolled separately for every unit
## it would affect.
@export_range(0.0, 100.0, 1.0, "suffix:%") var chance: float = 100.0

@export_group("Duration")
## Off: damage and healing happen once, and stat changes last for the whole battle.
## On: the effect stays on the unit for some time.
@export_custom(PROPERTY_HINT_GROUP_ENABLE, "") var has_duration: bool = false
## How long the effect stays on the unit, in seconds of battle time.
@export_range(0.1, 60.0, 0.1, "or_greater", "suffix:s") var duration: float = 3.0
## The whole strength is applied every time this many seconds pass.
@export_range(0.1, 10.0, 0.1, "or_greater", "suffix:s") var tick_interval: float = 1.0
## How many times the effect can pile up on one unit. Applying it again always restarts
## the duration, and adds a stack until this many are reached.
@export_range(1, 20, 1, "or_greater") var max_stacks: int = 1
## Name shown above the unit while the effect is on it. Leave empty to show nothing.
@export var status_name: String

## Applies the effect to everyone it affects among `targets`. `event_damage` is the damage
## that triggered a passive. `from_passive` damage does not trigger more passives, so two
## passives can never set each other off forever.
func apply(caster: BaseUnit, targets: Array[BaseUnit], event_damage: float = 0.0,
		from_passive: bool = false) -> void:
	for unit in get_affected_units(caster, targets):
		if not BaseUnit.is_alive(unit):
			continue
		if chance < 100.0 and randf() * 100.0 >= chance:
			continue
		if stays_on_unit():
			unit.statuses.add(self, get_amount(caster, event_damage))
			if is_harmful():
				Diplomacy.report_attack(caster.team, unit.team)
		else:
			apply_once(caster, unit, get_amount(caster, event_damage), from_passive)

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

# --- Override these in your effect -------------------------------------------

## OVERRIDE: what happens to `unit` when the effect has no duration.
func apply_once(_caster: BaseUnit, _unit: BaseUnit, _amount: float, _from_passive: bool) -> void:
	pass

## OVERRIDE: the strength of the effect when `caster` uses it.
func get_amount(_caster: BaseUnit, _event_damage: float) -> float:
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

## OVERRIDE: seconds between ticks while the effect is on a unit. 0 = it never ticks.
func get_tick_interval() -> float:
	return tick_interval

## OVERRIDE: what happens to `unit` at every tick.
func tick(_unit: BaseUnit, _amount: float) -> void:
	pass
