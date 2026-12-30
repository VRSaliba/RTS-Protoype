@tool
class_name ItemData
extends Resource
## An item a unit can carry in one of its three slots. Every item is a .tres file of its own
## (FileSystem > right click > Create New > Resource > ItemData) in Resources/Weapons. A
## unit's starting items are set in its UnitData, and the player can change them in Squad
## Setup. There are two types:
##   Weapon   - the unit can attack with it. Every weapon attacks on its own cooldown.
##   Enhancer - gives the unit one more passive skill.
## Both can also change the unit's stats.

enum Type { WEAPON, ENHANCER }
## The three item slots. Each one matches slot bones on every skeleton: Slot.Melee,
## Slot.MachineGun and Slot.Artillery, or a .L/.R pair of them. The order matters: the check
## boxes in SkillData follow it, and .tres files save the numbers.
enum Slot { MELEE, GUN, ARTILLERY }
## Which of the guns on a unit's sides a weapon fires. Guns that are not the unit's main weapon
## work apart, one on each side. Every other weapon is a single one, in the middle or on both sides.
enum MountSide { BOTH, LEFT, RIGHT }
## How a shot reaches its target.
##   Instant - it hits the target at once. The bullet is only drawn.
##   Shell   - it flies in an arc to where the target stood and lands there, so a unit that
##             moves away in time is not hit.
enum Shot { INSTANT, SHELL }

## The name shown to the player.
@export var name: String
## Shown in Squad Setup. Without one, the first letters of the name are used.
@export var icon: Texture2D
## Everything about the item, for the player to read.
@export_multiline var description: String
@export var type: Type = Type.WEAPON:
	set(value):
		type = value
		notify_property_list_changed()
## The slot this item fits in. For a weapon it also decides which attack stat it uses (melee,
## gun or artillery attack) and how the unit fights with it.
@export var slot: Slot = Slot.MELEE:
	set(value):
		slot = value
		notify_property_list_changed()
## The item's model (a scene in Scenes/Imported 3D Models/Weapons), modeled for the left
## side with its origin at the mount. On a .L/.R pair of slot bones it goes on both sides.
## A gun's tip is a Marker3D named "Muzzle" in this scene: bullets come out of it.
@export var scene: PackedScene

@export_group("Role")
## How much this item makes a unit more of each role, in points, when it is not one of its starting items
## (see RoleRules). Fighter and Assassin only count with a melee main weapon, Gunner with a gun and
## Bombardier with artillery.
@export var role_points: Dictionary[UnitTypes.Role, float] = {}

@export_group("Requirements")
## The level a unit needs to equip this item in Squad Setup.
@export_range(1, LevelingRules.MAX_LEVEL) var required_level: int = 1
## The stats a unit needs to equip it, one entry per stat: its own stats at its level, without
## what its items change. A unit's starting items are not checked.
@export var required_stats: Dictionary[StatEffect.Stat, float] = {}

@export_group("Weapon")
## The damage of one attack, compared to the unit's attack stat for this weapon: at 2.5, an
## attack stat of 80 hits like 200.
@export_range(0.0, 10.0, 0.05, "or_greater", "suffix:x") var damage_multiplier: float = 1.0
## How much of the damage is physical, and reduced by the target's physical defense. The rest
## is magic, and reduced by its magic defense.
@export_range(0.0, 100.0, 1.0, "suffix:%") var physical_percent: float = 100.0
## The weapon only attacks targets between these two distances, measured between the edges of
## both bodies. Height counts too. All weapons but the ones that fire shells also need to see the
## target: no terrain or obstacle in between. A melee weapon has no use for a minimum.
@export_range(0.0, 50.0, 0.1, "or_greater", "suffix:m") var min_range: float = 0.0
@export_range(0.0, 50.0, 0.1, "or_greater", "suffix:m") var max_range: float = 0.6
## Seconds from the start of an attack to the start of the next one. The swing before the first hit
## and the burst are part of it, so a number shorter than those makes no difference. The unit's
## Attack Speed stat makes it shorter: at +100%, half as long.
@export_range(0.0, 60.0, 0.01, "or_greater", "suffix:s") var cooldown: float = 1.0
## How much of the unit's attack speed bonuses this weapon gets: at 50, a unit with +40% attack speed
## attacks 20% more often with it. Slows are not affected: they always take their full share.
@export_range(0.0, 200.0, 1.0, "or_greater", "suffix:%") var attack_speed_ratio: float = 100.0
## How many hits one attack lands. They share the damage equally, and each one can be a
## critical hit on its own.
@export_range(1, 20) var hits: int = 1
## Seconds between those hits. The unit's Attack Speed stat makes it shorter.
@export_range(0.0, 5.0, 0.01, "or_greater", "suffix:s") var hit_interval: float = 0.1

@export_group("Aim")
## Where a gun that is not the main weapon points while it has no target, measured from the
## front of the body: 0 = forward, 90 = straight out to its side, 180 = backward. The gun on the
## right mirrors the one on the left. The guns of a main weapon always point forward.
@export_range(0.0, 180.0, 1.0, "suffix:°") var starting_angle: float = 90.0
## How far a gun can shoot to the left and to the right of its starting angle. It never shoots
## across the body to the other side. A main weapon measures it from the front of the body, so
## at 90 the unit cannot shoot at what is behind it.
@export_range(0.0, 180.0, 1.0, "suffix:°") var max_angle: float = 90.0
## How fast a gun or artillery weapon that is not the main one turns to its target, in degrees
## per second. It only fires once it points at the target.
@export_range(10.0, 1080.0, 10.0, "or_greater", "suffix:°/s") var aim_speed: float = 360.0

@export_group("Shot")
## Instant: hits the target at once. Shell: flies in an arc to where the target stood when it
## was fired, and can miss a unit that moves.
@export var shot: Shot = Shot.INSTANT:
	set(value):
		shot = value
		notify_property_list_changed()
## How fast the bullet or shell flies. For a shell it decides how long the target has to move
## away. For an instant shot it only changes how the bullet looks.
@export_range(1.0, 200.0, 0.5, "or_greater", "suffix:m/s") var shot_speed: float = 45.0
## Color of the bullet and of the flash at the gun's tip.
@export var shot_color: Color = Color(1.0, 0.72, 0.2)
## How long the bullet of an instant shot looks. A long one looks like a laser beam.
@export_range(0.1, 5.0, 0.1, "or_greater", "suffix:m") var shot_length: float = 0.5
## How high a shell flies, compared to the distance it travels: at 0.3, a shot of 10 m rises 3 m.
@export_range(0.0, 2.0, 0.05, "or_greater") var arc_height: float = 0.3
## The shell that flies (root: WeaponShell).
@export var shell_scene: PackedScene

@export_group("Area")
## On: every unit in an area around the place the shot hits takes the full damage, except the
## unit's own team and its allies. Neutral units are hit too, which can provoke them. Off: only
## the target is hit.
@export var area_of_effect: bool = false:
	set(value):
		area_of_effect = value
		notify_property_list_changed()
## A circle has its middle where the shot hits. Cones and rectangles start there and go on in
## the direction of the shot.
@export var area_shape: ActiveSkillData.AreaShape = ActiveSkillData.AreaShape.CIRCLE:
	set(value):
		area_shape = value
		notify_property_list_changed()
@export_range(0.1, 20.0, 0.1, "or_greater", "suffix:m") var area_radius: float = 1.5
@export_range(0.1, 30.0, 0.1, "or_greater", "suffix:m") var area_length: float = 3.0
@export_range(0.1, 20.0, 0.1, "or_greater", "suffix:m") var area_width: float = 1.5
@export_range(1.0, 180.0, 1.0, "suffix:°") var area_angle: float = 60.0
## The effect shown over the area when the shot hits (root: SkillVisual). Can be empty.
@export var impact_visual: PackedScene

@export_group("Enhancer")
## The passive skill this item gives. Empty: the item opens a passive slot instead, and the
## player picks the skill in Squad Setup.
@export var passive: PassiveSkillData

@export_group("Stats")
## Stat changes the unit has while it carries this item, for the whole battle. Leave their
## Duration off, and leave their name and icon empty, or they show on the unit as a buff.
## Who It Affects does not matter here.
@export var stat_effects: Array[StatEffect] = []

func is_weapon() -> bool:
	return type == Type.WEAPON

## Whether the weapon fires shots (guns and artillery).
func is_ranged() -> bool:
	return is_weapon() and slot != Slot.MELEE

## The damage of each hit of an attack, before the target's defense. `attack` is the unit's attack stat
## for this weapon. The guns on both sides (`is_side_gun`) share the damage.
func get_hit_damage(attack: float, is_side_gun: bool) -> float:
	return attack * damage_multiplier / hits / (2.0 if is_side_gun else 1.0)

## Where the damage of each hit comes from, for the player to read: "0.2x gun attack".
func describe_hit_formula(is_side_gun: bool) -> String:
	return "%sx %s attack" % [str(snappedf(get_hit_damage(1.0, is_side_gun), 0.001)), get_slot_name(slot).to_lower()]

## What the speed of this weapon's attacks is multiplied by. `unit_factor` is that of the unit (see
## UnitBaseStats.get_attack_speed_factor()), and `slow_factor` the part of it that comes from slows
## (see StatusComponent.get_slow_factor()).
func get_attack_speed_factor(unit_factor: float, slow_factor: float) -> float:
	var bonus := unit_factor - slow_factor
	return UnitBaseStats.clamp_attack_speed_factor(slow_factor + bonus * attack_speed_ratio / 100.0)

## How often the weapon attacks while nothing interrupts it. `attack_speed` is the factor
## from get_attack_speed_factor(). `windup` is the time from the start of
## the attack to its first hit, in seconds. The next attack waits for the cooldown,
## or for the last hit if that takes longer.
func get_attacks_per_second(attack_speed: float, windup: float) -> float:
	return attack_speed / maxf(maxf(cooldown, windup + hit_interval * (hits - 1)), 0.01)

## Where the weapon points on its `side` without a target: the angle from the front of the body,
## in radians. Left is positive.
func get_rest_angle(side: MountSide) -> float:
	match side:
		MountSide.LEFT: return deg_to_rad(starting_angle)
		MountSide.RIGHT: return -deg_to_rad(starting_angle)
	return 0.0

## Whether the player picks the passive skill this item gives.
func opens_passive_slot() -> bool:
	return type == Type.ENHANCER and passive == null

## The name of the slot bone an item of this slot goes on, without the .L/.R ending.
static func get_bone_name(item_slot: Slot) -> String:
	match item_slot:
		Slot.GUN: return "Slot.MachineGun"
		Slot.ARTILLERY: return "Slot.Artillery"
	return "Slot.Melee"

## The name of a slot, for the player to read.
static func get_slot_name(item_slot: Slot) -> String:
	return (Slot.find_key(item_slot) as String).capitalize()

## Hides the settings that the other choices make useless.
func _validate_property(property: Dictionary) -> void:
	var hide: bool = false
	match String(property.name):
		"damage_multiplier", "physical_percent", "min_range", "max_range", "cooldown", "attack_speed_ratio", "hits", "hit_interval":
			hide = type != Type.WEAPON
		"starting_angle", "max_angle":
			hide = type != Type.WEAPON or slot != Slot.GUN
		"aim_speed", "shot", "shot_speed", "shot_color", "area_of_effect":
			hide = not is_ranged()
		"shot_length":
			hide = not is_ranged() or shot != Shot.INSTANT
		"arc_height", "shell_scene":
			hide = not is_ranged() or shot != Shot.SHELL
		"area_shape", "impact_visual":
			hide = not is_ranged() or not area_of_effect
		"area_radius":
			hide = not is_ranged() or not area_of_effect \
					or area_shape != ActiveSkillData.AreaShape.CIRCLE
		"area_length":
			hide = not is_ranged() or not area_of_effect \
					or area_shape == ActiveSkillData.AreaShape.CIRCLE
		"area_width":
			hide = not is_ranged() or not area_of_effect \
					or area_shape != ActiveSkillData.AreaShape.RECTANGLE
		"area_angle":
			hide = not is_ranged() or not area_of_effect \
					or area_shape != ActiveSkillData.AreaShape.CONE
		"passive":
			hide = type != Type.ENHANCER
	if hide:
		property.usage = PROPERTY_USAGE_NO_EDITOR
