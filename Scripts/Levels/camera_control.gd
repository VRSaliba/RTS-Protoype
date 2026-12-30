extends Node3D
class_name CameraControl

## The battle camera. W A S D or the arrows move it, Q / E or the middle mouse button rotate
## it, and the mouse wheel zooms. It can also glide to a unit and keep following it.
## Moving, gliding and following all use the same smoothing: the camera speeds up and slows
## down gently instead of starting or stopping at once. It updates every rendered frame, so
## it stays smooth on screens faster than 60 Hz.

@onready var camera_rotation: Node3D = $"Camera Rotation"
@onready var camera_zoom_pivot: Node3D = $"Camera Rotation/Camera Zoom Pivot"
@onready var camera: Camera3D = $"Camera Rotation/Camera Zoom Pivot/Camera3D"

@export_group("Movement")
## How fast the keys move the camera when it is zoomed all the way in, in meters per second.
@export var min_move_speed: float = 6.0
## How fast the keys move the camera when it is zoomed all the way out, in meters per second.
## In between, the speed grows with the zoom.
@export var max_move_speed: float = 48.0
## Roughly how many seconds the camera takes to catch up while moved with the keys. Lower is
## snappier, higher is floatier.
@export var key_smooth_time: float = 0.1
## Roughly how many seconds the camera takes to reach a unit it glides to, and how loosely it
## follows that unit afterwards. The glide eases in and out, whatever the distance.
@export var unit_smooth_time: float = 0.25

@export_group("Rotation")
## How fast Q and E rotate the camera, in degrees per second.
@export var rotate_keys_speed: float = 120.0
## Degrees of rotation per pixel the mouse moves while the middle button is held.
@export var mouse_sensitivity: float = 0.2
## How far the camera can tilt down (negative) and up, in degrees.
@export var min_pitch: float = -35.0
@export var max_pitch: float = 15.0
## Roughly how many seconds the rotation takes to catch up.
@export var rotate_smooth_time: float = 0.05

@export_group("Zoom")
## How far one wheel step zooms, in meters.
@export var zoom_step: float = 1.5
## The closest and farthest the camera can zoom, in meters along its view.
@export var min_zoom: float = -13.0
@export var max_zoom: float = 20.0
## Roughly how many seconds the zoom takes to catch up.
@export var zoom_smooth_time: float = 0.1

## The list of units Tab and Shift go through right now: the player's units, or the
## targets while the player chooses one. The battle level sets it.
var current_unit_array: UnitArray = UnitArray.new([], 0)
## Where the camera is heading.
var move_target: Vector3

# The unit the camera follows, or null. Moving the camera with the keys stops following.
var _followed_unit: Node3D
# True from a glide to a unit until the keys move the camera, so the slower unit smoothing
# is used until then.
var _focusing_unit: bool = false
# Speed of the camera, kept between frames by the smoothing.
var _velocity: Vector3 = Vector3.ZERO
# The yaw is kept here and only written to the node, never read back: Godot reports rotations
# between -180 and 180 degrees, so easing from the read value toward a target past 180 would
# go the long way round, over and over (the camera would spin).
var _yaw: float
var _yaw_target: float
var _zoom_target: float

## Off: the keys and the mouse do not move the camera. It still glides and follows its unit.
var takes_input: bool = true

func _ready() -> void:
	# The camera moves every rendered frame, not in physics steps, so physics interpolation
	# would only make it lag. Its children (the Camera3D) inherit this.
	physics_interpolation_mode = PHYSICS_INTERPOLATION_MODE_OFF
	move_target = global_position
	_yaw = rotation_degrees.y
	_yaw_target = _yaw
	_zoom_target = camera.position.z

func _unhandled_input(event: InputEvent) -> void:
	if not takes_input:
		return
	if event is InputEventMouseMotion and Input.is_action_pressed("rotate mouse"):
		_yaw_target -= event.relative.x * mouse_sensitivity
		camera_rotation.rotation_degrees.x = clampf(
				camera_rotation.rotation_degrees.x - event.relative.y * mouse_sensitivity,
				min_pitch, max_pitch)
	if event.is_action_released("camera zoom in"):
		_zoom_target = clampf(_zoom_target - zoom_step, min_zoom, max_zoom)
	if event.is_action_released("camera zoom out"):
		_zoom_target = clampf(_zoom_target + zoom_step, min_zoom, max_zoom)

## Glides to `unit`, which can also be a place, like a zone. With `follow` on, the camera keeps following it afterwards, until the
## keys move the camera or stop_following() is called.
func focus_on(unit: Node3D, follow: bool) -> void:
	_followed_unit = unit if follow else null
	_focusing_unit = true
	move_target = unit.global_position

func stop_following() -> void:
	_followed_unit = null

func _process(delta: float) -> void:
	# The camera keeps its normal speed whatever the game speed is.
	delta /= Engine.time_scale
	if takes_input and Input.is_action_just_pressed("rotate mouse"):
		Input.set_mouse_mode(Input.MOUSE_MODE_CAPTURED)
	if Input.is_action_just_released("rotate mouse"):
		Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)

	var input_direction := Input.get_vector("left", "right", "up", "down") if takes_input else Vector2.ZERO
	if input_direction != Vector2.ZERO:
		_followed_unit = null
		_focusing_unit = false
		# The further the camera is zoomed out, the faster it moves.
		var move_speed := remap(_zoom_target, min_zoom, max_zoom, min_move_speed, max_move_speed)
		var direction := (global_basis * Vector3(input_direction.x, 0.0, input_direction.y)).normalized()
		move_target += direction * move_speed * delta
	elif is_instance_valid(_followed_unit):
		# Where the unit is drawn this frame, between two physics steps.
		move_target = _followed_unit.get_global_transform_interpolated().origin

	var smooth_time := unit_smooth_time if _focusing_unit else key_smooth_time
	global_position = _smooth_damp(global_position, move_target, smooth_time, delta)

	if takes_input:
		_yaw_target += Input.get_axis("rotate left", "rotate right") * rotate_keys_speed * delta
	_yaw = lerpf(_yaw, _yaw_target, _smoothing_weight(rotate_smooth_time, delta))
	rotation_degrees.y = _yaw
	camera.position.z = lerpf(camera.position.z, _zoom_target, _smoothing_weight(zoom_smooth_time, delta))

# Moves `current` toward `target` like a critically damped spring: it speeds up gently,
# never overshoots and slows down as it arrives. A target that keeps moving (a followed
# unit, or the keys) is chased smoothly too. The same idea as Unity's SmoothDamp.
func _smooth_damp(current: Vector3, target: Vector3, smooth_time: float, delta: float) -> Vector3:
	var omega := 2.0 / maxf(smooth_time, 0.001)
	var x := omega * delta
	var decay := 1.0 / (1.0 + x + 0.48 * x * x + 0.235 * x * x * x)
	var offset := current - target
	var pull := (_velocity + omega * offset) * delta
	_velocity = (_velocity - omega * pull) * decay
	return target + (offset + pull) * decay

# The lerp weight that closes the same share of the gap every second, whatever the frame rate.
func _smoothing_weight(smooth_time: float, delta: float) -> float:
	return 1.0 - exp(-delta / maxf(smooth_time, 0.001))
