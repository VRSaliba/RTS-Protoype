class_name SkillVisual
extends Node3D
## Root of a visual effect scene: the Visual of an ActiveSkillData or a SkillEffect, or the
## Impact Visual of a weapon with an area. It is placed where the skill takes effect (on the
## floor) or on the unit the effect lands on (at the middle of its body), and plays at once. Every
## CPUParticles3D under it fires once. Every MeshInstance3D under it is animated by its
## shader, which gets the instance uniforms "age" (seconds of battle time), "radius" (of the area,
## in meters) and "variation" (a random number). It freezes while the battle is paused and removes
## itself when its time is up.

## Group the battle level pauses and resumes. WeaponShell is in it too.
const GROUP: StringName = &"skill_visuals"

## Group of the nodes in a visual that are left out when the effects quality is Low (see Settings).
const DETAIL_GROUP: StringName = &"vfx_detail"

## Seconds of battle time before the visual removes itself. Make it a bit longer than the
## longest particle lifetime, so nothing vanishes early.
@export var lifetime: float = 2.0
## On: particles that emit from a ring are spread over the whole skill area (its radius).
## For a skill on one unit, the area is that unit's body. Off: they keep the radius set in the scene.
@export var fit_to_area: bool = true

var _time_left: float = 0.0
var _paused: bool = false
var _age: float = 0.0
var _meshes: Array[MeshInstance3D] = []


## Puts the effect `scene` under `parent` at `point` and plays it over an area of `radius` meters.
## With a `direction`, the +Z side of the scene is turned there, for skills that hit a cone or a rectangle.
static func spawn(scene: PackedScene, parent: Node, point: Vector3, radius: float,
		direction: Vector3 = Vector3.ZERO) -> void:
	var visual := scene.instantiate() as SkillVisual
	if visual == null:
		push_warning("'%s' needs the SkillVisual script on its root." % scene.resource_path)
		return
	parent.add_child(visual)
	visual.global_position = point
	if direction:
		visual.global_rotation.y = atan2(direction.x, direction.z)
	visual.play(radius)


func _ready() -> void:
	add_to_group(GROUP)
	# Placed once and never moved, so it is drawn where it is, not between physics steps.
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF


## Starts the effect. `radius` is the skill area's radius (or the chosen unit's body radius) in meters.
func play(radius: float) -> void:
	_time_left = lifetime
	for particles: CPUParticles3D in find_children("*", "CPUParticles3D", true, false):
		if fit_to_area and particles.emission_shape == CPUParticles3D.EMISSION_SHAPE_RING:
			# The inner edge keeps its share of the radius, so a thin ring stays thin.
			var inner_share: float = particles.emission_ring_inner_radius / particles.emission_ring_radius
			particles.emission_ring_radius = radius
			particles.emission_ring_inner_radius = radius * inner_share
		particles.amount = Settings.get_particle_amount(particles.amount)
		particles.restart()
	var variation: float = randf() * 100.0
	for mesh: MeshInstance3D in find_children("*", "MeshInstance3D", true, false):
		if Settings.effects == Settings.Effects.LOW and mesh.is_in_group(DETAIL_GROUP):
			mesh.hide()
			continue
		_meshes.append(mesh)
		mesh.set_instance_shader_parameter(&"radius", radius)
		mesh.set_instance_shader_parameter(&"variation", variation)
		mesh.set_instance_shader_parameter(&"age", 0.0)


## Freezes or resumes the effect (used for the game's pause).
func set_paused(is_paused: bool) -> void:
	_paused = is_paused
	for particles: CPUParticles3D in find_children("*", "CPUParticles3D", true, false):
		particles.speed_scale = 0.0 if is_paused else 1.0


func _process(delta: float) -> void:
	if _paused:
		return
	_time_left -= delta
	_age += delta
	for mesh in _meshes:
		mesh.set_instance_shader_parameter(&"age", _age)
	if _time_left <= 0.0:
		queue_free()
