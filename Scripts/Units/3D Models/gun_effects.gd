class_name GunEffects
extends Node
## Bullets and muzzle flashes for a model with guns. Put this node in the model scene (next
## to ModelAnimator). UnitWeapon calls shoot() for every instant shot of a gun or artillery
## weapon, and flash() when it fires a shell. It is only visual: the damage is dealt with or
## without this node.

## The tips of the weapons in each slot: the Marker3Ds named "Muzzle" in the items the model
## carries. Those of one slot take turns firing. UnitModel fills this in whenever it equips
## items.
var muzzles: Dictionary[ItemData.Slot, Array] = {}
## Color of the bullets and flashes.
@export var color: Color = Color(1.0, 0.72, 0.2)

@export_group("Bullet")
## Length and thickness, in meters.
@export var bullet_length: float = 0.5
@export var bullet_width: float = 0.05

@export_group("Muzzle flash")
## Length and thickness, in meters.
@export var flash_length: float = 0.45
@export var flash_width: float = 0.25
## How long each flash is visible, in seconds.
@export var flash_time: float = 0.06

# How many shots each slot has fired, to take turns.
var _shots: Dictionary[ItemData.Slot, int] = {}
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


## Whether the weapon in `slot` has a tip that shots can come out of.
func has_muzzle(slot: ItemData.Slot) -> bool:
	return not muzzles.get(slot, []).is_empty()


## Where the next shot of the weapon in `slot` comes out. Its muzzles take turns. Only call it
## when has_muzzle() is true.
func next_muzzle(slot: ItemData.Slot) -> Vector3:
	var shot: int = _shots.get(slot, 0)
	_shots[slot] = shot + 1
	var muzzle: Node3D = muzzles[slot][shot % muzzles[slot].size()]
	# Where the gun is drawn this frame (see physics interpolation), so shots leave its tip.
	return muzzle.get_global_transform_interpolated().origin


## Shows a muzzle flash at `start`, pointing in `direction` (not zero, and not straight up).
func flash(start: Vector3, direction: Vector3) -> void:
	direction = direction.normalized()
	var mesh := _add_mesh(_flash_mesh, start, start + direction)
	# The cone points up by default: lay it down along the shot, with a random roll.
	mesh.rotate_object_local(Vector3.RIGHT, -PI / 2.0)
	mesh.rotate_object_local(Vector3.UP, randf() * TAU)
	mesh.position += direction * flash_length / 2.0
	create_tween().tween_callback(mesh.queue_free).set_delay(flash_time)


## Fires one bullet from the next muzzle of the weapon in `slot` to a point in the world, at
## `bullet_speed` meters per second.
func shoot(target: Vector3, slot: ItemData.Slot, bullet_speed: float) -> void:
	if not has_muzzle(slot):
		return
	var start := next_muzzle(slot)
	if start.is_equal_approx(target):
		return
	flash(start, target - start)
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
