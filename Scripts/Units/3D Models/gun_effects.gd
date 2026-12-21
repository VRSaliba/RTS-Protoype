class_name GunEffects
extends Node
## Bullets and muzzle flashes for a model with guns. Put this node in the model scene (next
## to ModelAnimator). UnitWeapon calls shoot() for every instant shot of a gun or artillery
## weapon, and flash() when it fires a shell. It is only visual: the damage is dealt with or
## without this node.

## The tips of the weapons, by slot (x) and side (y): the Marker3Ds named "Muzzle" in the items
## the model carries. UnitModel fills this in whenever it equips items.
var muzzles: Dictionary[Vector2i, Array] = {}

@export_group("Bullet")
## Thickness, in meters. The length and the color come from the weapon (ItemData).
@export var bullet_width: float = 0.05

@export_group("Muzzle flash")
## Length and thickness, in meters.
@export var flash_length: float = 0.45
@export var flash_width: float = 0.25
## How long each flash is visible, in seconds.
@export var flash_time: float = 0.06

# How many shots each weapon has fired (by slot and side), to take turns.
var _shots: Dictionary[Vector2i, int] = {}
var _bullet_mesh: BoxMesh = BoxMesh.new()
var _flash_mesh: CylinderMesh = CylinderMesh.new()
# The materials made so far, by color.
var _materials: Dictionary[Color, StandardMaterial3D] = {}


func _ready() -> void:
	# 1 meter long: every bullet is stretched to the length of its weapon.
	_bullet_mesh.size = Vector3(bullet_width, bullet_width, 1.0)
	# A low-poly cone: wide at the muzzle, pointed at the far end.
	_flash_mesh.top_radius = 0.0
	_flash_mesh.bottom_radius = flash_width / 2.0
	_flash_mesh.height = flash_length
	_flash_mesh.radial_segments = 5
	_flash_mesh.rings = 0


## Whether the weapon in `slot` on `side` has a tip that shots can come out of.
func has_muzzle(slot: ItemData.Slot, side: ItemData.MountSide) -> bool:
	return not _get_muzzles(slot, side).is_empty()


## Where the next shot of the weapon in `slot` on `side` comes out. Its muzzles take turns, and
## BOTH uses those of every side. Only call it when has_muzzle() is true.
func next_muzzle(slot: ItemData.Slot, side: ItemData.MountSide) -> Vector3:
	var key := Vector2i(slot, side)
	var shot: int = _shots.get(key, 0)
	_shots[key] = shot + 1
	var tips := _get_muzzles(slot, side)
	var muzzle: Node3D = tips[shot % tips.size()]
	# Where the gun is drawn this frame (see physics interpolation), so shots leave its tip.
	return muzzle.get_global_transform_interpolated().origin


## Shows a muzzle flash at `start`, pointing in `direction` (not zero, and not straight up).
func flash(start: Vector3, direction: Vector3, color: Color) -> void:
	direction = direction.normalized()
	var mesh := _add_mesh(_flash_mesh, start, start + direction, color)
	# The cone points up by default: lay it down along the shot, with a random roll.
	mesh.rotate_object_local(Vector3.RIGHT, -PI / 2.0)
	mesh.rotate_object_local(Vector3.UP, randf() * TAU)
	mesh.position += direction * flash_length / 2.0
	create_tween().tween_callback(mesh.queue_free).set_delay(flash_time)


## Fires one bullet from the next muzzle of the weapon `item` on `side` to a point in the world.
func shoot(target: Vector3, item: ItemData, side: ItemData.MountSide) -> void:
	if not has_muzzle(item.slot, side):
		return
	var start := next_muzzle(item.slot, side)
	if start.is_equal_approx(target):
		return
	flash(start, target - start, item.shot_color)
	var bullet := _add_mesh(_bullet_mesh, start, target, item.shot_color)
	bullet.scale.z = item.shot_length
	var flight := create_tween()
	flight.tween_property(bullet, "position", target, start.distance_to(target) / item.shot_speed)
	flight.tween_callback(bullet.queue_free)


## Freezes or resumes everything in flight (used for the game's pause).
func set_paused(is_paused: bool) -> void:
	# The tweens belong to this node, so they stop while it is disabled.
	process_mode = PROCESS_MODE_DISABLED if is_paused else PROCESS_MODE_INHERIT


func _get_muzzles(slot: ItemData.Slot, side: ItemData.MountSide) -> Array:
	var result: Array = []
	for key in muzzles:
		if key.x == slot and (side == ItemData.MountSide.BOTH or key.y == side):
			result.append_array(muzzles[key])
	return result


# This node has no position of its own, so its children are placed in the world directly.
func _add_mesh(mesh: Mesh, from: Vector3, target: Vector3, color: Color) -> MeshInstance3D:
	var instance := MeshInstance3D.new()
	instance.mesh = mesh
	instance.material_override = _get_material(color)
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# Moved by a tween every rendered frame, so physics interpolation must stay off.
	instance.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	add_child(instance)
	instance.look_at_from_position(from, target)
	return instance


func _get_material(color: Color) -> StandardMaterial3D:
	if not _materials.has(color):
		var material := StandardMaterial3D.new()
		material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		material.albedo_color = color
		_materials[color] = material
	return _materials[color]
