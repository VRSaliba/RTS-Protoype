class_name GunEffects
extends Node
## Bullets and muzzle flashes for a model with guns. Put this node in the model scene (next
## to ModelAnimator) and fill in `muzzles`. The unit calls shoot() for every ranged hit.
## It is only visual: the damage is dealt by the unit at the moment of the shot.

## The tips of the guns, usually a Marker3D inside a BoneAttachment3D. They take turns firing.
@export var muzzles: Array[Node3D] = []
## Color of the bullets and flashes.
@export var color: Color = Color(1.0, 0.72, 0.2)

@export_group("Bullet")
## Meters per second.
@export var bullet_speed: float = 45.0
## Length and thickness, in meters.
@export var bullet_length: float = 0.5
@export var bullet_width: float = 0.05

@export_group("Muzzle flash")
## Length and thickness, in meters.
@export var flash_length: float = 0.45
@export var flash_width: float = 0.25
## How long each flash is visible, in seconds.
@export var flash_time: float = 0.06

var _next_muzzle: int = 0
var _bullet_mesh: BoxMesh = BoxMesh.new()
var _flash_mesh: CylinderMesh = CylinderMesh.new()


func _ready() -> void:
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.albedo_color = color
	_bullet_mesh.size = Vector3(bullet_width, bullet_width, bullet_length)
	_bullet_mesh.material = material
	# A low-poly cone: wide at the muzzle, pointed at the far end.
	_flash_mesh.top_radius = 0.0
	_flash_mesh.bottom_radius = flash_width / 2.0
	_flash_mesh.height = flash_length
	_flash_mesh.radial_segments = 5
	_flash_mesh.rings = 0
	_flash_mesh.material = material


## Fires one bullet from the next muzzle to a point in the world.
func shoot(target: Vector3) -> void:
	if muzzles.is_empty():
		return
	# Where the gun is drawn this frame (see physics interpolation), so shots leave its tip.
	var start := muzzles[_next_muzzle].get_global_transform_interpolated().origin
	_next_muzzle = (_next_muzzle + 1) % muzzles.size()
	if start.is_equal_approx(target):
		return
	
	var flash := _add_mesh(_flash_mesh, start, target)
	# The cone points up by default: lay it down along the shot, with a random roll.
	flash.rotate_object_local(Vector3.RIGHT, -PI / 2.0)
	flash.rotate_object_local(Vector3.UP, randf() * TAU)
	flash.position += start.direction_to(target) * flash_length / 2.0
	create_tween().tween_callback(flash.queue_free).set_delay(flash_time)
	
	var bullet := _add_mesh(_bullet_mesh, start, target)
	var flight := create_tween()
	flight.tween_property(bullet, "position", target, start.distance_to(target) / bullet_speed)
	flight.tween_callback(bullet.queue_free)


## Freezes or resumes everything in flight (used for the game's pause).
func set_paused(is_paused: bool) -> void:
	# The tweens belong to this node, so they stop while it is disabled.
	process_mode = PROCESS_MODE_DISABLED if is_paused else PROCESS_MODE_INHERIT


# This node has no position of its own, so its children are placed in the world directly.
func _add_mesh(mesh: Mesh, from: Vector3, target: Vector3) -> MeshInstance3D:
	var instance := MeshInstance3D.new()
	instance.mesh = mesh
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# Moved by a tween every rendered frame, so physics interpolation must stay off.
	instance.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	add_child(instance)
	instance.look_at_from_position(from, target)
	return instance
