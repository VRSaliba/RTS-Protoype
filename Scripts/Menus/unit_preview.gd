class_name UnitPreview
extends Control
## Shows a unit's model in a small 3D world of its own, for menus like Squad Setup. The model
## plays its idle animation and turns slowly by itself. Dragging it with the left mouse button
## turns it by hand; a few seconds after letting go, it slowly starts turning again.

## How fast the model turns by itself, in degrees per second.
@export var spin_speed: float = 20.0
## How far the model turns for each pixel the mouse is dragged, in degrees.
@export var drag_degrees_per_pixel: float = 0.5
## Seconds after a drag before the model starts turning by itself again.
@export var spin_resume_delay: float = 3.0
## Seconds it takes to get back to full speed after that.
@export var spin_ease_time: float = 1.5
## How far the camera is from the model, in model sizes (its height or width, whichever is
## bigger). Higher numbers leave more room around it.
@export var camera_distance_ratio: float = 2.0
## How far above the model's middle the camera is, in model heights. It looks down at it from there.
@export var camera_height_ratio: float = 0.5

@onready var _turntable: Node3D = %Turntable
@onready var _camera: Camera3D = %Camera

var _model: UnitModel
var _dragging: bool = false
# Seconds since the last drag ended. It starts past the delay, so the model spins at once.
var _time_since_drag: float = INF


func _process(delta: float) -> void:
	if _dragging:
		return
	_time_since_drag += delta
	var speed_ratio := clampf((_time_since_drag - spin_resume_delay) / spin_ease_time, 0.0, 1.0)
	_turntable.rotate_y(deg_to_rad(spin_speed * speed_ratio * delta))


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		_dragging = event.pressed
		if not event.pressed:
			_time_since_drag = 0.0
		accept_event()
	elif event is InputEventMouseMotion and _dragging:
		_turntable.rotate_y(deg_to_rad(event.relative.x * drag_degrees_per_pixel))
		accept_event()


## Shows the model of `data`, with the items it carries. Null shows nothing.
func show_unit(data: UnitData) -> void:
	if _model:
		_turntable.remove_child(_model)
		_model.queue_free()
		_model = null
	if data == null or data.model_scene == null:
		return
	var instance := data.model_scene.instantiate()
	if not instance is UnitModel:
		push_error("UnitPreview: the root of '%s' must use unit_model.gd" % data.model_scene.resource_path)
		instance.free()
		return
	# The legs only step while a unit walks, and they need a unit to walk with. Here the model
	# only stands, so they are left out.
	for legs in instance.find_children("*", "ProceduralLegs", true, false):
		legs.get_parent().remove_child(legs)
		legs.free()
	_model = instance
	_turntable.add_child(_model)
	show_items(data)
	_frame_model()

## Puts the items `data` carries on the model shown, after they changed.
func show_items(data: UnitData) -> void:
	if _model:
		_model.equip_items(data)

# Moves the camera so that the whole model fits, looking at its middle.
func _frame_model() -> void:
	var size := maxf(_model.height, _model.radius * 2.0)
	var middle := Vector3(0.0, _model.height / 2.0, 0.0)
	_camera.position = middle + Vector3(0.0, _model.height * camera_height_ratio,
			size * camera_distance_ratio)
	_camera.look_at(middle)
