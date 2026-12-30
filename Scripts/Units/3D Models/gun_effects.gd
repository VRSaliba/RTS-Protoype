class_name GunEffects
extends Node
## Bullets and muzzle flashes for a model with guns. Put this node in the model scene (next
## to ModelAnimator). UnitWeapon calls shoot() for every instant shot of a gun or artillery
## weapon, and flash() when it fires a shell. It is only visual: the damage is dealt with or
## without this node.

const FLASH_SHADER: Shader = preload("uid://ch5ommerxvuls")
const BULLET_SHADER: Shader = preload("uid://lx2yqu77b8kh")

## The tips of the weapons, by slot (x) and side (y): the Marker3Ds named "Muzzle" in the items
## the model carries. UnitModel fills this in whenever it equips items.
var muzzles: Dictionary[Vector2i, Array] = {}

@export_group("Bullet")
## Thickness with the glow around it, in meters. The length and the color come from the weapon
## (ItemData).
@export var bullet_width: float = 0.22

@export_group("Muzzle flash")
## Length and thickness, in meters.
@export var flash_length: float = 0.85
@export var flash_width: float = 0.6
## How long each flash is visible, in seconds.
@export var flash_time: float = 0.09

# How many shots each weapon has fired (by slot and side), to take turns.
var _shots: Dictionary[Vector2i, int] = {}
# The shaders give both their size and turn them to the camera.
var _mesh: QuadMesh = QuadMesh.new()
var _flash_material: ShaderMaterial = ShaderMaterial.new()
var _bullet_material: ShaderMaterial = ShaderMaterial.new()


func _ready() -> void:
	_flash_material.shader = FLASH_SHADER
	_bullet_material.shader = BULLET_SHADER


## Whether the weapon in `slot` on `side` has a tip that shots can come out of.
func has_muzzle(slot: ItemData.Slot, side: ItemData.MountSide) -> bool:
	return not _get_muzzles(slot, side).is_empty()


## How far the tips of the weapon in `slot` on `side` are above the middle of `unit`, on average.
## 0 without any.
func get_tip_height(unit: Node3D, slot: ItemData.Slot, side: ItemData.MountSide) -> float:
	var tips := _get_muzzles(slot, side)
	var height: float = 0.0
	for tip: Node3D in tips:
		height += unit.to_local(tip.global_position).y / tips.size()
	return height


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
	var mesh := _add_mesh(_flash_material, start, start + direction, color)
	mesh.set_instance_shader_parameter(&"flash_size", Vector2(flash_length, flash_width))
	mesh.set_instance_shader_parameter(&"variation", randf() * 100.0)
	mesh.extra_cull_margin = flash_length
	var burn := create_tween()
	burn.tween_method(func(progress: float) -> void:
			mesh.set_instance_shader_parameter(&"progress", progress), 0.0, 1.0, flash_time)
	burn.tween_callback(mesh.queue_free)


## Fires one bullet from the next muzzle of the weapon `item` on `side` to a point in the world.
func shoot(target: Vector3, item: ItemData, side: ItemData.MountSide) -> void:
	if not has_muzzle(item.slot, side):
		return
	var start := next_muzzle(item.slot, side)
	if start.is_equal_approx(target):
		return
	flash(start, target - start, item.shot_color)
	var bullet := _add_mesh(_bullet_material, start, target, item.shot_color)
	bullet.set_instance_shader_parameter(&"bullet_size", Vector2(item.shot_length, bullet_width))
	bullet.extra_cull_margin = item.shot_length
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
func _add_mesh(material: ShaderMaterial, from: Vector3, target: Vector3, color: Color) -> MeshInstance3D:
	var instance := MeshInstance3D.new()
	instance.mesh = _mesh
	instance.material_override = material
	instance.set_instance_shader_parameter(&"shot_color", color)
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# Moved by a tween every rendered frame, so physics interpolation must stay off.
	instance.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	add_child(instance)
	instance.look_at_from_position(from, target)
	return instance
