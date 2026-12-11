@tool
class_name ActiveSkillData
extends SkillData
## A skill the player uses with the Skill button.
##
## To make a new skill: create a script that `extends ActiveSkillData`, give it a
## class_name, and override execute(). Then create a .tres of it (FileSystem >
## right click > New Resource), fill in the numbers and drop it in a UnitData's
## "Active Skill" slot. Put @tool on the first line of your script too, so the
## inspector can hide the settings that do not apply to the chosen target mode.
##
## Every unit works with its OWN COPY of its skill, so a skill script may keep
## its own variables (counters and so on) without affecting other units.
##
## "Ally" means any unit allied with the caster: its own team, and teams allied
## with it (for the player: the Ally team). "Enemy" means any attackable unit,
## hostile or neutral. Using a skill on a neutral can provoke it, like attacking.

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
## Only units within this distance of the caster are considered (measured from
## the edge of both bodies, in meters). 0 = no limit.
@export var auto_range: float = 0.0

@export_group("Area")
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

@export_group("Affects (areas)")
## Which units inside an area are affected.
@export var affects_self: bool = false
## Allied units other than the caster (own team and allied teams).
@export var affects_allies: bool = false
@export var affects_enemies: bool = true

@export_group("Use")
## Seconds before the skill can be used again. It starts when the effect happens.
## The unit's skill_cooldown_reduction stat makes it shorter.
@export var cooldown: float = 5.0
## Mana the skill costs. It is taken from the unit's mana_points (a unit stat) when
## the skill takes effect, and the skill can only be used while the unit has at
## least this much.
@export var mana_cost: float = 0.0
## CHOOSE_UNIT: how far the chosen unit may be, from the edge of both bodies, in
## meters. Farther away, the unit walks toward it first.
## CHOOSE_AREA with a CIRCLE: the farthest the player can aim from the caster.
@export var cast_range: float = 3.0

@export_group("Animation")
## Animation state played on the model. It must be a key in that model's
## ModelAnimator animation_map (for example "special").
@export var animation_state: StringName = &"special"
## The effect happens when the animation fires an event named "cast". Models
## whose animation has no such event use this delay instead, in seconds after
## the animation starts. With no animation at all the effect is instant.
@export var effect_delay: float = 0.4
## If true, taking damage while casting cancels the skill (no effect, no cost,
## no cooldown). Otherwise the unit finishes casting and does not flinch.
@export var interruptible: bool = false

# --- Helpers -----------------------------------------------------------------

func is_area() -> bool:
	return target_mode == TargetMode.CHOOSE_AREA or target_mode == TargetMode.AUTO_AREA

## The player must pick a unit first.
func needs_unit_choice() -> bool:
	return target_mode == TargetMode.CHOOSE_UNIT

## The player must aim an area first.
func needs_area_aim() -> bool:
	return target_mode == TargetMode.CHOOSE_AREA

## Hides the settings that do not apply to the chosen target mode. (Needs @tool
## on this script and on the skill scripts that extend it.)
func _validate_property(property: Dictionary) -> void:
	var automatic: bool = target_mode == TargetMode.AUTO_UNITS or target_mode == TargetMode.AUTO_AREA
	var hide: bool = false
	match String(property.name):
		"choose_side":
			hide = target_mode != TargetMode.CHOOSE_UNIT
		"auto_side":
			hide = not automatic
		"auto_order", "auto_range":
			hide = not automatic or auto_side == AutoSide.SELF
		"auto_count":
			hide = target_mode != TargetMode.AUTO_UNITS or auto_side == AutoSide.SELF
		"area_shape", "affects_self", "affects_allies", "affects_enemies":
			hide = not is_area()
		"area_radius":
			hide = not is_area() or area_shape != AreaShape.CIRCLE
		"area_length":
			hide = not is_area() or area_shape == AreaShape.CIRCLE
		"area_angle":
			hide = not is_area() or area_shape != AreaShape.CONE
		"area_width":
			hide = not is_area() or area_shape != AreaShape.RECTANGLE
		"cast_range":
			hide = not (target_mode == TargetMode.CHOOSE_UNIT \
					or (target_mode == TargetMode.CHOOSE_AREA and area_shape == AreaShape.CIRCLE))
	if hide:
		property.usage = PROPERTY_USAGE_NO_EDITOR

# --- Override these in your skill --------------------------------------------

## OVERRIDE for extra conditions (for example "only if someone is hurt").
## Cooldown, mana and having targets are already checked before this.
## `targets` are the units the skill would affect right now. It is empty before
## the player has chosen or aimed in the CHOOSE modes.
func can_use(_caster: BaseUnit, _targets: Array[BaseUnit]) -> bool:
	return true

## OVERRIDE: what the skill does, to every unit in `targets`. `point` is the
## center of the effect on the ground: the aimed point, the picked unit's
## position, or the caster's position.
## Useful helpers on the caster: caster.hit_unit(victim, damage) to hurt someone
## (it also counts as aggression, so it can provoke neutrals) and unit.heal(amount).
func execute(_caster: BaseUnit, _targets: Array[BaseUnit], _point: Vector3) -> void:
	pass
