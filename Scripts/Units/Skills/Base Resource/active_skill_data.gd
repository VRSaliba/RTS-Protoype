@tool
class_name ActiveSkillData
extends SkillData
## A skill the player uses with the Skill button.
##
## To make a new skill: FileSystem > right click > Create New > Resource >
## ActiveSkillData. Name the file active_skill_ plus the skill's name. Choose how it is
## targeted, add effect files and their chances to its Effects list, and drop it in a
## UnitData's "Active Skill" slot. No code is needed. How to make an effect is explained in
## SkillEffect.
##
## "Ally" means any unit allied with the caster: its own team, and teams allied
## with it (for the player: the Ally team). "Enemy" in the targeting settings means any
## attackable unit, hostile or neutral. Each effect then decides who it really affects.

## How the skill gets its targets.
## CHOOSE_UNIT: the player picks one unit, like with the attack button.
## CHOOSE_AREA: the player aims an area on the ground with the mouse.
## AUTO_CAST:   targets are found automatically (self, or the allies or enemies
##              that come first in Auto Target Order). With Area Of Effect on, the
##              skill hits an area centered on the unit found instead.
## Automatic targets are picked at the moment the skill takes effect.
enum TargetMode { CHOOSE_UNIT, CHOOSE_AREA, AUTO_CAST }
## CHOOSE_UNIT: which kind of unit the player may pick.
enum ChooseSide { ENEMY, ALLY }
## Automatic modes: which units are looked for.
enum AutoTargetSide { SELF, ALLY, ENEMY }
enum AutoTargetOrder { CLOSEST, FURTHEST, CURRENT_TARGET, HIGHEST_HEALTH, LOWEST_HEALTH }
enum AreaShape { CIRCLE, CONE, RECTANGLE }

@export_group("Targeting")
@export var target_mode: TargetMode = TargetMode.AUTO_CAST:
	set(value):
		target_mode = value
		notify_property_list_changed()
## AUTO_CAST only. Off: the skill hits only the units it finds. On: it finds one unit and hits
## the area around it, or toward it for a CONE or RECTANGLE (see Area Properties).
@export var area_of_effect: bool = false:
	set(value):
		area_of_effect = value
		notify_property_list_changed()
## CHOOSE_UNIT only. Ally includes the caster itself.
@export var choose_side: ChooseSide = ChooseSide.ENEMY
## AUTO_CAST only: which units are looked for. Allies leave out the caster unless Include
## Caster is on; use "Self" for a skill only for the caster.
@export var auto_target_side: AutoTargetSide = AutoTargetSide.SELF:
	set(value):
		auto_target_side = value
		notify_property_list_changed()
## AUTO_CAST with Auto Target Side Ally only. On: the caster can be picked too, like any
## other ally of its team, and an area hits it when it is inside. With Closest it always
## comes first, because nobody is closer to the caster than itself.
@export var include_caster: bool = false
## Which of those units comes first. With Auto Target Side Ally, the caster's own team
## always comes before the teams allied with it.
## Current Target: the unit the caster is attacking. If that unit is out of range, the skill
## does nothing. If the caster attacks nobody, this works like Closest. It is meant for
## Auto Target Side Enemy: units never attack their allies, so with Ally it is always Closest.
## Highest Health and Lowest Health: compares the percentage of health left, not the points.
## Between equal percentages, the points left decide the same way (Lowest Health picks the unit
## with fewer points), then the closest unit is picked.
@export var auto_target_order: AutoTargetOrder = AutoTargetOrder.CLOSEST
## AUTO_CAST without Area Of Effect: how many units are picked (1 = a single target).
@export_range(1, 20, 1, "or_greater") var auto_target_count: int = 1

@export_group("Range")
## Off: the skill reaches any distance.
@export_custom(PROPERTY_HINT_GROUP_ENABLE, "") var has_range: bool = true
## How far the skill reaches, in meters. Height counts too.
## A skill that picks single units also needs to see them: no terrain or obstacle in between.
## CHOOSE_UNIT: measured between the edges of both bodies. Farther away or out of sight, the unit
## walks toward its target first.
## CHOOSE_AREA with a CIRCLE: the farthest the player can aim from the caster.
## Automatic modes: only units this close are picked (edge to edge).
@export_range(0.0, 50.0, 0.1, "or_greater", "suffix:m") var cast_range: float = 3.0

@export_group("Area Properties")
@export var area_shape: AreaShape = AreaShape.CIRCLE:
	set(value):
		area_shape = value
		notify_property_list_changed()
## CIRCLE: radius, centered on the aimed point (or the picked unit).
@export var area_radius: float = 3.0
## CONE and RECTANGLE: how far the area reaches from the caster toward the aimed
## point (or toward the picked unit).
@export var area_length: float = 5.0
## CONE: the full opening angle, in degrees.
@export_range(1.0, 180.0, 1.0) var area_angle: float = 60.0
## RECTANGLE: the full width.
@export var area_width: float = 2.0

@export_group("Cooldown")
## Off: the skill can be used again right away.
@export_custom(PROPERTY_HINT_GROUP_ENABLE, "") var has_cooldown: bool = true
## Seconds before the skill can be used again. It starts when the effects happen.
## The unit's skill_cooldown_reduction stat makes it shorter.
@export_range(0.0, 120.0, 0.1, "or_greater", "suffix:s") var cooldown: float = 5.0

@export_group("Cost")
## Off: the skill is free.
@export_custom(PROPERTY_HINT_GROUP_ENABLE, "") var has_cost: bool = false
## Mana the skill costs. It is taken from the unit's mana_points (a unit stat) when
## the skill takes effect, and the skill can only be used while the unit has at
## least this much.
@export var mana_cost: float = 10.0

@export_group("Animation")
## Animation state played on the model. It must be a key in that model's
## ModelAnimator animation_map (for example "special").
@export var animation_state: StringName = &"special"
## The effects happen when the animation fires an event named "cast". Models
## whose animation has no such event use this delay instead, in seconds after
## the animation starts. With no animation at all the effects are instant.
@export var effect_delay: float = 0.4
## If true, taking damage while casting cancels the skill (no effect, no cost,
## no cooldown). Otherwise the unit finishes casting and does not flinch.
@export var interruptible: bool = false
## Optional scene shown where the skill takes effect (the middle of its area, or the
## chosen unit), at the moment it does. Its root must use the SkillVisual script.
@export var visual: PackedScene

@export_group("")
## What the skill does, in this order. Every entry is an effect file, its chance to work and
## how long to wait before the next effects.
## The same file can be used more than once.
@export var effects: Array[SkillEffectEntry]

# --- Helpers -----------------------------------------------------------------

func is_area() -> bool:
	return target_mode == TargetMode.CHOOSE_AREA or (target_mode == TargetMode.AUTO_CAST and area_of_effect)

## Whether the skill deals damage that comes from the caster's melee attack.
func deals_melee_damage() -> bool:
	return effects.any(func(entry: SkillEffectEntry) -> bool:
		var damage := entry.effect as DamageEffect
		return damage != null and damage.attack_multiplier > 0.0 \
				and damage.attack_stat == UnitBaseStats.AttackStat.MELEE)

## Whether the area starts at the caster, so that the skill has no separate range: automatic areas on
## itself, and aimed cones and rectangles.
func is_area_on_caster() -> bool:
	if target_mode == TargetMode.AUTO_CAST:
		return area_of_effect and auto_target_side == AutoTargetSide.SELF
	return needs_area_aim() and area_shape != AreaShape.CIRCLE

## The player must pick a unit first.
func needs_unit_choice() -> bool:
	return target_mode == TargetMode.CHOOSE_UNIT

## The player must aim an area first.
func needs_area_aim() -> bool:
	return target_mode == TargetMode.CHOOSE_AREA

## Whether automatic targeting may pick the caster as one of its allies (see Include Caster).
func can_auto_target_caster() -> bool:
	return target_mode == TargetMode.AUTO_CAST and auto_target_side == AutoTargetSide.ALLY \
			and include_caster

## How far the skill reaches, in meters (infinite when its range is off).
func get_range() -> float:
	return cast_range if has_range else INF

# Adds the cooldown and the cost. The normal cooldown is next to the real one when they are not the same.
func get_full_description(stats: UnitBaseStats = null) -> String:
	var base := _format_number(get_cooldown())
	var real := _format_number(stats.get_skill_cooldown(get_cooldown())) if stats else base
	var base_text := "" if real == base else " (base %s s)" % base
	return "%s\nCooldown: %s s%s   Mana cost: %s" % [get_description(stats), real, base_text, _format_number(get_mana_cost())]

func _format_number(number: float) -> String:
	return String.num(number, 2).trim_suffix(".0")

func get_cooldown() -> float:
	return cooldown if has_cooldown else 0.0

func get_mana_cost() -> float:
	return mana_cost if has_cost else 0.0

## Whether any effect is for `unit` when the skill targets it.
func can_affect(caster: BaseUnit, unit: BaseUnit) -> bool:
	return effects.any(func(entry: SkillEffectEntry) -> bool: return entry.effect.is_for(caster, unit))

## Everyone the effects would be applied to if the skill hit `targets`.
func get_affected_units(caster: BaseUnit, targets: Array[BaseUnit]) -> Array[BaseUnit]:
	var result: Array[BaseUnit] = []
	for entry in effects:
		for unit in entry.effect.get_affected_units(caster, targets):
			if not result.has(unit):
				result.append(unit)
	return result

## Whether at least one effect would do something. An aimed area may hit nobody.
func is_useful(caster: BaseUnit, targets: Array[BaseUnit]) -> bool:
	if get_affected_units(caster, targets).is_empty():
		return needs_area_aim()
	for entry in effects:
		if entry.effect.get_affected_units(caster, targets).any(entry.effect.is_useful_for):
			return true
	return false

## Applies every effect to the units it is for, in order (see Wait After in each entry).
func execute(caster: BaseUnit, targets: Array[BaseUnit]) -> void:
	SkillEffectEntry.apply_all(effects, caster, targets, caster.battle_stats.get_source(self))

## Hides the settings that do not apply to the chosen target mode.
func _validate_property(property: Dictionary) -> void:
	super(property)
	var automatic: bool = target_mode == TargetMode.AUTO_CAST
	var hide: bool = false
	match String(property.name):
		"choose_side":
			hide = target_mode != TargetMode.CHOOSE_UNIT
		"area_of_effect", "auto_target_side":
			hide = not automatic
		"include_caster":
			hide = not automatic or auto_target_side != AutoTargetSide.ALLY
		"auto_target_order":
			hide = not automatic or auto_target_side == AutoTargetSide.SELF
		"auto_target_count":
			hide = not automatic or area_of_effect or auto_target_side == AutoTargetSide.SELF
		"has_range", "cast_range":
			# Cones and rectangles start at the caster, so only their size matters.
			hide = (automatic and auto_target_side == AutoTargetSide.SELF) \
					or (target_mode == TargetMode.CHOOSE_AREA and area_shape != AreaShape.CIRCLE)
		"area_shape":
			hide = not is_area()
		"area_radius":
			hide = not is_area() or area_shape != AreaShape.CIRCLE
		"area_length":
			hide = not is_area() or area_shape == AreaShape.CIRCLE
		"area_angle":
			hide = not is_area() or area_shape != AreaShape.CONE
		"area_width":
			hide = not is_area() or area_shape != AreaShape.RECTANGLE
	if hide:
		property.usage = PROPERTY_USAGE_NO_EDITOR
