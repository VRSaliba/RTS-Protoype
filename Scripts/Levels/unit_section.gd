@tool
class_name UnitSection
extends Node3D
## A group of AI units that wait where they stand until the battle starts for them. Put the units of
## the group under this node, and the node in the middle of them, at the height of the ground.
##
## Nobody in a section moves or attacks until the alarm. It goes off when the player or an ally comes
## within the Aggro Range of any section of enemies, or when any waiting unit is damaged. That section wakes up at once, and
## the others follow one by one, the closest to it first, each after its Wake Delay. A section that somebody
## comes close to or damages before its turn does not wait for it.
##
## With Starts After, a section comes for the player by itself, without an alarm. The others keep waiting
## until that one is damaged, somebody comes close to them, or their own Starts After is over.
##
## Allies can wait in a section too, so that they do not start the battle by themselves. Units outside of a section
## and reinforcements never wait.

const GROUP: StringName = &"unit_sections"
## Seconds between two looks for somebody in range.
const SCAN_INTERVAL: float = 0.25
const COLOR: Color = Color(1.0, 0.25, 0.2)

## How close to the middle of the section somebody they are hostile to has to come to set off the alarm, in
## meters. The threat zones key (Alt) shows it in battle. 0 = this section never sets it off, for allies.
@export_range(0.0, 60.0, 0.5, "or_greater", "suffix:m") var aggro_range: float = 14.0:
	set(value):
		aggro_range = value
		_circle.set_radius(aggro_range)
		_circle.visible = aggro_range > 0.0

## How long after the section before it this one wakes up, in seconds of battle time, once the alarm went off
## somewhere else. It keeps the fights apart. Sections with no Aggro Range wake up right away.
## -1 = an alarm somewhere else never wakes it up, for a group that only fights who finds it.
@export_range(-1.0, 60.0, 0.5, "or_greater", "suffix:s") var wake_delay: float = 8.0

## The section wakes up by itself after this much battle time, in seconds, if nothing else woke it up before.
## -1 = it only waits for the alarm.
@export_range(-1.0, 300.0, 0.5, "or_greater", "suffix:s") var starts_after: float = -1.0

var _circle: GroundCircle = GroundCircle.new()
var _units: Array[AIUnit] = []
var _scan_timer: float = 0.0
## Seconds left until it wakes up because of an alarm. INF = the alarm has not gone off yet.
var _time_to_wake: float = INF
var _battle_time: float = 0.0

func _ready() -> void:
	_circle.set_radius(aggro_range)
	_circle.set_color(COLOR)
	add_child(_circle)
	if Engine.is_editor_hint():
		return
	_circle.hide()
	add_to_group(GROUP)
	for child in get_children():
		if child is AIUnit:
			child.is_waiting = true
			child.damage_taken.connect(_sound_alarm)
			_units.append(child)

func _process(_delta: float) -> void:
	if not Engine.is_editor_hint():
		_circle.visible = ThreatZone.zones_visible and aggro_range > 0.0

func _physics_process(delta: float) -> void:
	if Engine.is_editor_hint() or Diplomacy.paused:
		return
	_time_to_wake -= delta
	if _time_to_wake <= 0.0:
		wake_up()
		return
	_battle_time += delta
	if starts_after >= 0.0 and _battle_time >= starts_after:
		# Its units still sound the alarm when they are damaged.
		_stop_waiting()
		return
	_scan_timer -= delta
	if _scan_timer <= 0.0:
		_scan_timer = SCAN_INTERVAL
		if _is_somebody_close():
			_sound_alarm()

func _is_somebody_close() -> bool:
	if _units.is_empty():
		return false
	for team in Diplomacy.teams_hostile_to(_units[0].team):
		for unit: BaseUnit in get_tree().get_nodes_in_group(Teams.group_name(team)):
			var offset := unit.global_position - global_position
			if Vector2(offset.x, offset.z).length() <= aggro_range:
				return true
	return false

func _sound_alarm() -> void:
	wake_up()
	var others := get_tree().get_nodes_in_group(GROUP)
	# It already went off before.
	if others.any(func(section: UnitSection) -> bool: return section._time_to_wake < INF):
		return
	others.sort_custom(func(a: UnitSection, b: UnitSection) -> bool:
		return global_position.distance_squared_to(a.global_position) \
				< global_position.distance_squared_to(b.global_position))
	var delay := 0.0
	for section: UnitSection in others:
		if section.wake_delay < 0.0:
			continue
		if section.aggro_range > 0.0:
			delay += section.wake_delay
			section.wake_up_in(delay)
		else:
			section.wake_up()

## The alarm went off in another section: this one wakes up in `seconds`.
func wake_up_in(seconds: float) -> void:
	_time_to_wake = seconds

## The units start fighting.
func wake_up() -> void:
	_stop_waiting()
	for unit in _units:
		unit.damage_taken.disconnect(_sound_alarm)
	# They may be freed from here on.
	_units.clear()

func _stop_waiting() -> void:
	if not is_in_group(GROUP):
		return
	remove_from_group(GROUP)
	set_process(false)
	set_physics_process(false)
	_circle.hide()
	for unit in _units:
		unit.wake_up()
