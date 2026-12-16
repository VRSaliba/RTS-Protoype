@tool
class_name ActiveSkillData
extends SkillData
## A skill the player uses with the Skill button.
##
## To make a new skill: FileSystem > right click > Create New > Resource >
## ActiveSkillData. Choose how it is targeted, add what it does to its Effects list, and
## drop it in a UnitData's "Active Skill" slot. No code is needed. For something no effect
## can do yet, make a new kind of effect (see SkillEffect).
##
## "Ally" means any unit allied with the caster: its own team, and teams allied
## with it (for the player: the Ally team). "Enemy" in the targeting settings means any
## attackable unit, hostile or neutral. Each effect then decides who it really affects.

## How the skill gets its targets.
## CHOOSE_UNIT: the player picks one unit, like with the attack button.
## CHOOSE_AREA: the player aims an area on the ground with the mouse.
## AUTO_UNITS:  targets are found automatically (self, or the closest/furthest
##              allies or enemies).
## AUTO_AREA:   an area centered on a unit found automatically (self, or the
##              closest/furthest ally or enemy).
## Automatic targets are picked at the moment the skill takes effect.
enum TargetMode { CHOOSE_UNIT, CHOOSE_AREA, AUTO_UNITS, AUTO_AREA }
## CHOOSE_UNIT: which kind of unit the player may pick.
enum ChooseSide { ENEMY, ALLY }
## Automatic modes: which units are looked for.
enum AutoSide { SELF, ALLY, ENEMY }
enum AutoOrder { CLOSEST, FURTHEST }
enum AreaShape { CIRCLE, CONE, RECTANGLE }

@export_group("Targeting")
@export var target_mode: TargetMode = TargetMode.AUTO_UNITS:
	set(value):
		target_mode = value
		notify_property_list_changed()
## CHOOSE_UNIT only. Ally includes the caster itself.
@export var choose_side: ChooseSide = ChooseSide.ENEMY
## AUTO_UNITS and AUTO_AREA. For AUTO_AREA this picks the unit the area is
## centered on. (Allies picked automatically never include the caster, use
## "Self" for that.)
@export var auto_side: AutoSide = AutoSide.SELF:
	set(value):
		auto_side = value
		notify_property_list_changed()
@export var auto_order: AutoOrder = AutoOrder.CLOSEST
## AUTO_UNITS only: how many units are picked (1 = a single target).
@export_range(1, 20, 1, "or_greater") var auto_count: int = 1

@export_group("Range")
## Off: the skill reaches any distance.
@export_custom(PROPERTY_HINT_GROUP_ENABLE, "") var has_range: bool = true
## How far the skill reaches, in meters.
## CHOOSE_UNIT: measured between the edges of both bodies. Farther away, the unit walks
## toward its target first.
## CHOOSE_AREA with a CIRCLE: the farthest the player can aim from the caster.
## Automatic modes: only units this close are picked (edge to edge).
@export_range(0.0, 50.0, 0.1, "or_greater", "suffix:m") var cast_range: float = 3.0

@export_group("Size")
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

@export_group("")
## What the skill does, in this order. Every effect has its own strength, duration,
## chance, and choice of who it affects.
@export var effects: Array[SkillEffect]

# --- Helpers -----------------------------------------------------------------

func is_area() -> bool:
	return target_mode == TargetMode.CHOOSE_AREA or target_mode == TargetMode.AUTO_AREA

## The player must pick a unit first.
func needs_unit_choice() -> bool:
	return target_mode == TargetMode.CHOOSE_UNIT

## The player must aim an area first.
func needs_area_aim() -> bool:
	return target_mode == TargetMode.CHOOSE_AREA

## How far the skill reaches, in meters (infinite when its range is off).
func get_range() -> float:
	return cast_range if has_range else INF

func get_cooldown() -> float:
	return cooldown if has_cooldown else 0.0

func get_mana_cost() -> float:
	return mana_cost if has_cost else 0.0

## Whether any effect is for `unit` when the skill targets it.
func can_affect(caster: BaseUnit, unit: BaseUnit) -> bool:
	return effects.any(func(effect: SkillEffect) -> bool: return effect.is_for(caster, unit))

## Everyone the effects would be applied to if the skill hit `targets`.
func get_affected_units(caster: BaseUnit, targets: Array[BaseUnit]) -> Array[BaseUnit]:
	var result: Array[BaseUnit] = []
	for effect in effects:
		for unit in effect.get_affected_units(caster, targets):
			if not result.has(unit):
				result.append(unit)
	return result

## Whether at least one effect would do something. An aimed area may hit nobody.
func is_useful(caster: BaseUnit, targets: Array[BaseUnit]) -> bool:
	if get_affected_units(caster, targets).is_empty():
		return needs_area_aim()
	for effect in effects:
		if effect.get_affected_units(caster, targets).any(effect.is_useful_for):
			return true
	return false

## Applies every effect to the units it is for.
func execute(caster: BaseUnit, targets: Array[BaseUnit]) -> void:
	for effect in effects:
		effect.apply(caster, targets)

## Hides the settings that do not apply to the chosen target mode.
func _validate_property(property: Dictionary) -> void:
	var automatic: bool = target_mode == TargetMode.AUTO_UNITS or target_mode == TargetMode.AUTO_AREA
	var hide: bool = false
	match String(property.name):
		"choose_side":
			hide = target_mode != TargetMode.CHOOSE_UNIT
		"auto_side":
			hide = not automatic
		"auto_order":
			hide = not automatic or auto_side == AutoSide.SELF
		"auto_count":
			hide = target_mode != TargetMode.AUTO_UNITS or auto_side == AutoSide.SELF
		"has_range", "cast_range":
			# Cones and rectangles start at the caster, so only their size matters.
			hide = (automatic and auto_side == AutoSide.SELF) \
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
