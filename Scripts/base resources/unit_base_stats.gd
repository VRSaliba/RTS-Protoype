extends Resource
class_name UnitBaseStats

## The stats that can grow with the unit's level. Each one has a "<name>_per_level" below.
const GROWING_STATS: Array[StringName] = [&"max_health_points", &"max_mana_points", &"mana_regen",
		&"melee_attack", &"gun_attack", &"artillery_attack", &"skill_power",
		&"physical_defense", &"magic_defense"]

## The two kinds of damage, each with its own defense.
enum DamageType { PHYSICAL, MAGIC }
## The stats that make attacks and skills stronger. Skill files store the position in this
## list, so only add new ones at the end.
enum AttackStat { MELEE, SKILL_POWER, GUN, ARTILLERY }

## The lowest and the highest attack speed can get, in percent, whatever its effects add up to.
const MIN_ATTACK_SPEED: float = -90.0
const MAX_ATTACK_SPEED: float = 150.0

@export var max_health_points: float
@export var current_health_points: float
## The unit's CURRENT mana. It is spent by skills and refilled by mana_regen.
@export var mana_points: float
## The most mana the unit can hold. Leave it at 0 to use the starting
## mana_points as the maximum.
@export var max_mana_points: float
## Mana regained per second. It comes in 4 equal steps, one every 0.25 seconds.
@export var mana_regen: float
@export var movement_speed: float
## Changes how often the unit attacks, for all its weapons: 0 = the normal speed and cooldown of each
## weapon, 20 = 20% more attacks, 100 = twice as many, -50 = half. The animation, the hits of a burst
## and the cooldown all get faster together. It stays between MIN_ATTACK_SPEED and MAX_ATTACK_SPEED.
@export_range(-90.0, 150.0, 1.0, "suffix:%") var attack_speed: float = 0.0
## The damage of the unit's weapon of each kind. Skill effects can use these too.
@export var melee_attack: int
@export var gun_attack: int
@export var artillery_attack: int
## Only used by skill effects.
@export var skill_power: int
## Reduces physical damage taken: damage = attack * 100 / (defense + 100).
## 0 = full damage, 100 = half, 300 = a quarter. Below 0 counts as 0.
@export var physical_defense: int
## Reduces magic damage taken, in the same way.
@export var magic_defense: int
## How likely a normal attack or a skill hit is to be a critical hit, in percent. Damage
## over time never crits.
@export_range(0.0, 100.0, 0.1, "suffix:%") var crit_chance: float = 0.0
## Extra damage of a critical hit, in percent (50 = one and a half times the damage).
@export_range(0.0, 500.0, 1.0, "or_greater", "suffix:%") var crit_damage: float = 50.0
## Fraction taken off the cooldowns of the active skill and of passives (0.2 = 20% shorter,
## capped at 0.9). Below 0 they get longer.
@export var skill_cooldown_reduction: float

@export_group("Per Level")
## What the unit gains with every level after the first. The stats above are the ones of level 1.
## Decimals add up: 0.5 gives one point every two levels.
@export var max_health_points_per_level: float = 0.0
@export var max_mana_points_per_level: float = 0.0
@export var mana_regen_per_level: float = 0.0
@export var melee_attack_per_level: float = 0.0
@export var gun_attack_per_level: float = 0.0
@export var artillery_attack_per_level: float = 0.0
@export var skill_power_per_level: float = 0.0
@export var physical_defense_per_level: float = 0.0
@export var magic_defense_per_level: float = 0.0

@export_group("Movement")
## How fast the unit turns toward where it is going, in radians per second.
@export var turn_speed: float = 6.0
## If the unit has to turn by this many degrees or more to face where it is
## going, it turns on the spot first. Below it, the unit moves while turning.
@export_range(0.0, 180.0) var turn_in_place_angle: float = 90.0
## Once it turns on the spot, the unit starts walking when its path is this close to
## straight ahead, in degrees. Keep it below Turn In Place Angle.
@export_range(0.0, 180.0) var turn_in_place_end_angle: float = 20.0
## Movement speed while turning, as a fraction of normal speed. It scales from
## 1.0 (facing the right way) down to this value (right at turn_in_place_angle).
@export_range(0.0, 1.0) var min_turn_move_ratio: float = 0.5

@export_group("Combat")
## FALLBACK only: used when a melee attack animation has no "hit" event.
## Seconds after the attack animation starts before damage is applied.
@export var attack_hit_delay: float = 0.6

## A copy of these stats for a unit of `level`.
func at_level(level: int) -> UnitBaseStats:
	var stats := duplicate() as UnitBaseStats
	# Data made before max_mana_points existed only has mana_points (see SkillComponent).
	if stats.max_mana_points <= 0.0:
		stats.max_mana_points = stats.mana_points
	for stat in GROWING_STATS:
		var value: float = stats.get(stat) + get(stat + "_per_level") * (level - 1)
		# Attacks and defenses are whole numbers.
		stats.set(stat, roundi(value) if stats.get(stat) is int else value)
	stats.current_health_points += max_health_points_per_level * (level - 1)
	stats.mana_points += max_mana_points_per_level * (level - 1)
	return stats

## What attack_speed multiplies the speed of attacks by: 1.0 at 0%, 1.2 at 20%.
func get_attack_speed_factor() -> float:
	return clamp_attack_speed_factor(1.0 + attack_speed / 100.0)

## How long a cooldown or timer of a skill really is for this unit, in seconds.
func get_skill_cooldown(normal_time: float) -> float:
	return normal_time * (1.0 - minf(skill_cooldown_reduction, 0.9))

static func clamp_attack_speed_factor(factor: float) -> float:
	return clampf(factor, 1.0 + MIN_ATTACK_SPEED / 100.0, 1.0 + MAX_ATTACK_SPEED / 100.0)

func get_attack(stat: AttackStat) -> int:
	match stat:
		AttackStat.SKILL_POWER: return skill_power
		AttackStat.GUN: return gun_attack
		AttackStat.ARTILLERY: return artillery_attack
	return melee_attack

## What is left of `amount` damage after the unit's defenses: physical damage in x and magic
## damage in y. `physical_part` of it (0 to 1)
## meets the physical defense, and the rest the magic defense.
func reduce_damage(amount: float, physical_part: float) -> Vector2:
	var physical := amount * physical_part
	return Vector2(_after_defense(physical, physical_defense), _after_defense(amount - physical, magic_defense))

## How much damage it takes to remove `health`, half of it physical and half magic. The lower, the
## more vulnerable.
func get_effective_health(health: float) -> float:
	var damage := reduce_damage(1.0, 0.5)
	return health / (damage.x + damage.y)

# Every point of defense counts for less than the one before: 0 takes full damage, 100 takes
# half, 300 a quarter. Damage is never negative.
func _after_defense(amount: float, defense: float) -> float:
	return maxf(amount * 100.0 / (maxf(defense, 0.0) + 100.0), 0.0)
