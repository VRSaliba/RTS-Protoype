@tool
class_name BattleZone
extends Node3D
## A circle on the ground that victory conditions can be about. Drag battle_zone.tscn into a
## level, put it at the height of the ground, and pick it as the level's Zone.
## In battle its color shows who has more units inside: the player, the enemies, or both the same
## (contested).
## A unit is inside when its center is.

## Size of the zone, in meters.
@export_range(0.5, 20.0, 0.1, "or_greater", "suffix:m") var radius: float = 3.0:
	set(value):
		radius = value
		_circle.set_radius(radius)
## How fast the progress of holding the zone is lost while nobody holds it, compared to how
## fast it is gained. 0.5 = half as fast, 0 = it is never lost.
@export_range(0.0, 2.0, 0.05) var drain_ratio: float = 0.5
## How much faster the zone is held with a second unit more than the other side: 0.2 = 20% faster.
## Each unit after that adds half as much as the one before.
@export_range(0.0, 1.0, 0.05) var extra_unit_bonus: float = 0.2
## Enemies up to this far from the zone's edge count as close to it, in meters. Units that fight for
## the zone by themselves do not go after anybody further away (see ZoneTactics).
@export_range(0.0, 30.0, 0.5, "suffix:m") var chase_distance: float = 5.0
## The same limit for melee units, which have to leave the zone to fight. Shorter, so they stay near it.
@export_range(0.0, 30.0, 0.5, "suffix:m") var melee_chase_distance: float = 3.0
## How full a side's bar has to be before those units change how they fight: the side about to lose
## sends everybody inside, and the side about to win stops chasing. 0.6 = 60%, 1 = never.
@export_range(0.0, 1.0, 0.05) var urgent_progress: float = 0.6
## How many enemies this close to the zone (see Chase Distance) are too many for the ranged units of
## the other side: they retreat, and their melee units fight for the zone. With fewer, the ranged units
## hold the zone and the melee units keep the enemies away from it.
@export_range(1, 20, 1, "or_greater") var crowd_size: int = 3
## How far from the edge of the zone the ranged units retreat to, in meters.
@export_range(0.0, 20.0, 0.5, "suffix:m") var retreat_distance: float = 3.0
@export_group("Colors")
@export var empty_color: Color = Color(0.9, 0.9, 0.9)
@export var player_color: Color = Color(0.3, 0.9, 0.4)
@export var enemy_color: Color = Color(1.0, 0.25, 0.2)
@export var contested_color: Color = Color(1.0, 0.8, 0.1)

var _circle: GroundCircle = GroundCircle.new()

func _ready() -> void:
	add_child(_circle)
	_circle.set_radius(radius)
	_circle.set_color(empty_color)

func _process(_delta: float) -> void:
	if Engine.is_editor_hint():
		return
	var lead := _get_lead(Teams.Id.PLAYER)
	if lead == 0:
		_circle.set_color(contested_color if is_contested() else empty_color)
	else:
		_circle.set_color(player_color if lead > 0 else enemy_color)

## Whether `unit` is inside. Dead units never are.
func has_unit(unit: Variant) -> bool:
	return BaseUnit.is_alive(unit) and has_point(unit.global_position)

## Whether a point is inside. Its height does not matter.
func has_point(point: Vector3) -> bool:
	var offset := point - global_position
	offset.y = 0.0
	return offset.length() <= radius

## How many living units of `team` are inside.
func count_team(team: Teams.Id) -> int:
	return get_tree().get_nodes_in_group(Teams.group_name(team)).filter(has_unit).size()

## Whether the player and the enemies have the same number of units inside, so nobody holds the
## zone.
func is_contested() -> bool:
	return count_team(Teams.Id.PLAYER) > 0 and _get_lead(Teams.Id.PLAYER) == 0

## The side `team` (the player or the enemies) holds the zone against.
static func get_rival(team: Teams.Id) -> Teams.Id:
	return Teams.Id.ENEMY if team == Teams.Id.PLAYER else Teams.Id.PLAYER

# How many more units `team` has inside than its rival.
func _get_lead(team: Teams.Id) -> int:
	return count_team(team) - count_team(get_rival(team))

## The new progress of `team` holding the zone, in seconds, `delta` seconds after it was
## `progress`. It grows while the team has more units inside than its rival, faster the more it is
## ahead (see extra_unit_bonus). It stops while the team is inside without being ahead, and drains
## (see drain_ratio) while the team is not inside.
func advance_hold(progress: float, team: Teams.Id, delta: float) -> float:
	if count_team(team) == 0:
		return maxf(progress - delta * drain_ratio, 0.0)
	var speed := 0.0
	var gain := 1.0
	for i in _get_lead(team):
		speed += gain
		gain = extra_unit_bonus if i == 0 else gain * 0.5
	return progress + delta * speed
