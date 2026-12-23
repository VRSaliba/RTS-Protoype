@tool
class_name Reinforcements
extends Node3D
## Units that join the battle later, in one or more waves. Add this node to a level at the height
## of the ground, where the units should appear. They look the way its blue arrow (Z) points.
##
## When the Trigger happens, a circle on the map and a line under the objectives count down until
## the units arrive (see Warning Time). The next waves follow by themselves.
##
## A battle about destroying all enemies cannot be won while waves of the Enemy team that already
## started are still to come, unless they are unlimited.

const GROUP: StringName = &"reinforcements"
## The team colors of the circle and the texts.
const COLORS: Dictionary[Teams.Id, Color] = {
	Teams.Id.ALLY: Color(0.35, 0.75, 1.0),
	Teams.Id.NEUTRAL: Color(0.85, 0.85, 0.85),
	Teams.Id.ENEMY: Color(1.0, 0.25, 0.2),
}
const AI_UNIT = preload("uid://bwx4np8cy5ppf")
## How high the middle of a unit is above the ground, in meters.
const UNIT_HEIGHT: float = 0.8
## How high above the ground the countdown is, in meters.
const LABEL_HEIGHT: float = 2.2
## Size of the countdown on the screen.
const LABEL_PIXEL_SIZE: float = 0.0004
## Space between two places to put a unit, in meters, and how many circles of them it tries.
const SPOT_DISTANCE: float = 0.8
const SPOT_CIRCLES: int = 8

@export_group("Units")
## The team the units fight for. They are never the player's to command, but any unit can be used,
## also the ones the player can pick: K-buto can come as an Ally or as an Enemy.
@export_enum("Ally:1", "Neutral:2", "Enemy:3") var team: int = Teams.Id.ENEMY:
	set(value):
		team = value
		_update_look()
## The units of each wave. Add the same one more than once for more of them.
@export var units: Array[UnitData] = []
## The level of these units.
@export_range(1, LevelingRules.MAX_LEVEL) var unit_level: int = 1
## How far the units look for somebody to attack, in meters. 0 = the whole map.
@export var aggro_radius: float = 0.0

@export_group("Trigger")
## What makes the first wave come. Empty: the start of the battle.
@export var trigger: ReinforcementTrigger
## The zone for a trigger about a position. Empty: the level's own Zone. Hide the zone (the eye
## in the scene tree) for one the player should not see: it works the same.
@export var trigger_zone: BattleZone
## How long before a wave arrives the map shows where and when, in seconds of battle time.
@export_range(0.0, 60.0, 1.0, "or_greater", "suffix:s") var warning_time: float = 15.0

@export_group("Waves")
## On: waves keep coming until the battle ends.
@export var unlimited: bool = false:
	set(value):
		unlimited = value
		notify_property_list_changed()
## How many waves come.
@export_range(1, 20, 1, "or_greater") var wave_count: int = 1
## Seconds from the arrival of one wave to the next one. Never shorter than the Warning Time.
@export_range(1.0, 300.0, 1.0, "or_greater", "suffix:s") var wave_interval: float = 30.0
## The next wave waits while this many units of the earlier ones are alive. 0 = it never waits.
## Use it with unlimited waves, so the map does not fill up.
@export_range(0, 50, 1, "or_greater") var max_alive: int = 0

@export_group("Look")
## Size of the circle on the ground, in meters. Many units may stand outside it.
@export_range(0.5, 10.0, 0.1, "or_greater", "suffix:m") var radius: float = 2.0:
	set(value):
		radius = value
		_update_look()

var _level: BaseBattleLevel
var _has_started: bool = false
var _waves_sent: int = 0
# Until the next wave arrives. The map shows it once it is not longer than the warning time.
var _time_left: float = 0.0
var _is_announced: bool = false
# These may have died and been freed.
var _sent_units: Array = []
var _circle: GroundCircle = GroundCircle.new()
var _label: Label3D = Label3D.new()

func _ready() -> void:
	_label.position.y = LABEL_HEIGHT
	_label.font_size = 80
	_label.outline_size = 24
	_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	# The same size on the screen from any distance, over the health bars and never hidden.
	_label.fixed_size = true
	_label.pixel_size = LABEL_PIXEL_SIZE
	_label.no_depth_test = true
	_label.render_priority = 10
	_label.outline_render_priority = 9
	add_child(_circle)
	add_child(_label)
	_update_look()
	if Engine.is_editor_hint():
		_label.text = str(name)
		return
	hide()
	add_to_group(GROUP)
	set_physics_process(false)

## The level calls it when the battle is ready.
func start(level: BaseBattleLevel) -> void:
	_level = level
	set_physics_process(true)

## Called when the battle is decided: nobody else comes.
func stop() -> void:
	set_physics_process(false)
	_set_announced(false)

func _physics_process(delta: float) -> void:
	if Engine.is_editor_hint() or _level.game_paused:
		return
	if not _has_started:
		if trigger and not trigger.is_met(_level, self):
			return
		_has_started = true
		_time_left = warning_time
	else:
		_time_left -= delta
	if not _is_announced and _time_left <= warning_time:
		if max_alive > 0 and _count_alive() >= max_alive:
			_time_left = warning_time
			return
		_set_announced(true)
	_label.text = "%s\n%d" % [_get_title(), get_seconds_left()]
	if _time_left <= 0.0:
		_send_wave()

## Whether more waves are certain to come. Unlimited ones do not count, because they never end.
func is_coming() -> bool:
	return _has_started and not unlimited and _waves_sent < wave_count

## How long until the wave arrives, in whole seconds.
func get_seconds_left() -> int:
	return ceili(_time_left)

## What the battle screen shows while a wave is on its way.
func get_text() -> String:
	return "%s in %d s" % [_get_title(), get_seconds_left()]

func get_color() -> Color:
	return COLORS[team]

func _get_title() -> String:
	return "%s reinforcements (%d)" % [str(Teams.Id.find_key(team)).capitalize(), units.size()]

func _set_announced(is_announced: bool) -> void:
	_is_announced = is_announced
	visible = is_announced
	if is_announced:
		_level.battle_ui.show_reinforcements(self)
	else:
		_level.battle_ui.hide_reinforcements(self)

func _send_wave() -> void:
	_set_announced(false)
	for data in units:
		if data != null:
			_send_unit(data)
	_waves_sent += 1
	_time_left = maxf(wave_interval, warning_time)
	if not unlimited and _waves_sent >= wave_count:
		set_physics_process(false)

func _send_unit(data: UnitData) -> void:
	var unit: AIUnit = AI_UNIT.instantiate()
	unit.unit_data = data
	unit.level = unit_level
	unit.team = team as Teams.Id
	unit.aggro_radius = aggro_radius
	unit.name = data.display_name
	unit.transform = _level.global_transform.affine_inverse() * global_transform
	_level.add_unit(unit)
	# Its size is only known now.
	unit.global_position = _find_spot(unit)
	unit.reset_physics_interpolation()
	_sent_units.append(unit)

# The free place on the walkable ground that is closest to the middle.
func _find_spot(unit: BaseUnit) -> Vector3:
	for circle in SPOT_CIRCLES:
		for i in maxi(circle * 6, 1):
			var offset := Vector3.FORWARD.rotated(Vector3.UP, TAU * i / maxi(circle * 6, 1))
			var wanted := global_position + offset * circle * SPOT_DISTANCE
			var spot := unit.get_ground_below(wanted + Vector3.UP * UNIT_HEIGHT)
			if Vector2(spot.x - wanted.x, spot.z - wanted.z).length() < 0.1 and _is_free(spot, unit):
				return _get_unit_position(spot, unit)
	return _get_unit_position(global_position, unit)

func _get_unit_position(spot: Vector3, unit: BaseUnit) -> Vector3:
	return Vector3(spot.x, unit.get_ground_height(spot + Vector3.UP * UNIT_HEIGHT) + UNIT_HEIGHT, spot.z)

func _is_free(spot: Vector3, unit: BaseUnit) -> bool:
	for other: BaseUnit in get_tree().get_nodes_in_group("all_units"):
		if other != unit and Vector2(other.global_position.x - spot.x, other.global_position.z - spot.z).length() \
				< unit.get_body_radius() + other.get_body_radius():
			return false
	return true

func _count_alive() -> int:
	_sent_units = _sent_units.filter(BaseUnit.is_alive)
	return _sent_units.size()

func _update_look() -> void:
	_circle.set_radius(radius)
	_circle.set_color(get_color())
	_label.modulate = get_color()

func _validate_property(property: Dictionary) -> void:
	if property.name == "wave_count" and unlimited:
		property.usage = PROPERTY_USAGE_NO_EDITOR
