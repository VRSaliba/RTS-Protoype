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
## Room left at the sides of a wide model, as a share of how far it reaches (0.25 = 25%). The
## camera moves further back than Camera Distance Ratio when a model needs it. The model is
## measured in one pose, so this also has to cover wings that spread wider while it idles.
@export var side_margin: float = 0.25

@onready var _turntable: Node3D = %Turntable
@onready var _camera: Camera3D = %Camera

var _model: UnitModel
# How far the model reaches from the middle of the turntable, with its legs, wings and items.
var _model_reach: float = 0.0
var _dragging: bool = false
# Seconds since the last drag ended. It starts past the delay, so the model spins at once.
var _time_since_drag: float = INF


func _ready() -> void:
	# How much fits at the sides depends on the shape of the preview.
	resized.connect(_frame_model)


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
	_model_reach = 0.0
	# Puts the model in its idle pose at once, so that pose is the one measured.
	if _model.animator and _model.animator.animation_player:
		_model.animator.animation_player.advance(0.0)
	show_items(data)

## Puts the items `data` carries on the model shown, after they changed.
func show_items(data: UnitData) -> void:
	if _model == null:
		return
	_model.equip_items(data)
	# The meshes and items only follow a new pose once the skeleton updates, later in this frame.
	var model := _model
	var skeleton: Skeleton3D = model.find_children("*", "Skeleton3D", true, false).pop_front()
	if skeleton:
		await skeleton.skeleton_updated
	if _model != model:
		return
	# It never shrinks for the same model, so the camera does not jump around as items change.
	_model_reach = maxf(_model_reach, _get_reach(model))
	_frame_model()

## Seconds from the start of an attack of the unit shown to its first hit, at normal attack speed.
## `slot` is the weapon's, and `is_main` whether it is the main one. It follows BaseUnit.attack():
## a gun without an animation, or that aims by itself, fires at once.
func get_windup(slot: ItemData.Slot, is_main: bool, stats: UnitBaseStats) -> float:
	var animator := _model.animator if _model else null
	var state := UnitWeapon.ANIMATION_STATES[slot]
	if slot != ItemData.Slot.MELEE and (not is_main or animator == null or not animator.has_state(state)):
		return 0.0
	var hit_time := animator.get_event_time(state, "hit") if animator else -1.0
	return hit_time if hit_time >= 0.0 else stats.attack_hit_delay

# Moves the camera so that the whole model fits at every angle, looking at its middle.
func _frame_model() -> void:
	if _model == null or size.y <= 0.0:
		return
	var model_size := maxf(_model.height, _model.radius * 2.0)
	# The camera's fov is the vertical one, so the horizontal one depends on the preview's shape.
	var half_side_angle := atan(tan(deg_to_rad(_camera.fov / 2.0)) * size.x / size.y)
	var side_distance := _model_reach * (1.0 + side_margin) / sin(half_side_angle)
	var middle := Vector3(0.0, _model.height / 2.0, 0.0)
	_camera.position = middle + Vector3(0.0, _model.height * camera_height_ratio,
			maxf(model_size * camera_distance_ratio, side_distance))
	_camera.look_at(middle)

# The distance on the ground from the middle of the turntable to the furthest point of the model,
# in the pose it has now.
func _get_reach(model: UnitModel) -> float:
	var reach := 0.0
	for mesh: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
		if not mesh.is_visible_in_tree():
			continue
		var to_turntable := _turntable.global_transform.affine_inverse() * mesh.global_transform
		var shape: Mesh = mesh.bake_mesh_from_current_skeleton_pose() if mesh.skin else mesh.mesh
		for point in shape.get_faces():
			var placed := to_turntable * point
			reach = maxf(reach, Vector2(placed.x, placed.z).length())
	return reach
