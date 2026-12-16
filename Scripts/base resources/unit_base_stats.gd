extends Resource
class_name UnitBaseStats

@export var max_health_points: float
@export var current_health_points: float
## The unit's CURRENT mana. It is spent by skills and refilled by mana_regen.
@export var mana_points: float
## The most mana the unit can hold. Leave it at 0 to use the starting
## mana_points as the maximum.
@export var max_mana_points: float
## Mana regained per second.
@export var mana_regen: float
@export var movement_speed: float
## Seconds the unit must wait after a hit connects before it can attack again.
@export var attack_cooldown: float = 1.0
## How fast the attack animation plays (1.0 = normal). Does not change the cooldown.
@export var attack_speed: float = 1.0
@export var attack: int
## Reduces damage taken: damage = attack * 100 / (defense + 100).
## 0 = full damage, 100 = half, 300 = a quarter. Below 0 counts as 0.
@export var defense: int
## Fraction taken off skill cooldowns (0.2 = 20% shorter, capped at 0.9).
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
## Ranged units stop and attack as soon as their target is in range. Melee units (off)
## each take a spot of their own around the target.
@export var is_ranged: bool = false
## How far past touching (the two body radii) the unit can still strike.
@export var attack_range_margin: float = 0.6
## FALLBACK only: used when the attack animation has no "hit" event.
## Seconds after the attack animation starts before damage is applied.
@export var attack_hit_delay: float = 0.6
