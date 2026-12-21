extends Resource
class_name UnitBaseStats

## The two kinds of damage, each with its own defense.
enum DamageType { PHYSICAL, MAGIC }
## The stats that make attacks and skills stronger. Skill files store the position in this
## list, so only add new ones at the end.
enum AttackStat { MELEE, SKILL_POWER, GUN, ARTILLERY }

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
## Fraction taken off the cooldown of the unit's weapons (0.2 = 20% shorter, capped at 0.9).
## Below 0 they get longer.
@export var attack_cooldown_reduction: float = 0.0
## How fast attack animations and the hits of a burst play (1.0 = normal). Does not change the
## cooldown.
@export var attack_speed: float = 1.0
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
## Fraction taken off skill cooldowns (0.2 = 20% shorter, capped at 0.9). Below 0 they get longer.
@export var skill_cooldown_reduction: float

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

# Every point of defense counts for less than the one before: 0 takes full damage, 100 takes
# half, 300 a quarter. Damage is never negative.
func _after_defense(amount: float, defense: float) -> float:
	return maxf(amount * 100.0 / (maxf(defense, 0.0) + 100.0), 0.0)
