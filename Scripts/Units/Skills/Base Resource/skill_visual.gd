class_name SkillVisual
extends Node3D
## Root of a skill's visual effect scene (the Visual slot of an ActiveSkillData). The unit
## places it where the skill takes effect, at that moment, and calls play(). Every
## CPUParticles3D under it fires once. It freezes while the battle is paused and removes
## itself when its time is up.

## Group the battle level pauses and resumes.
const GROUP: StringName = &"skill_visuals"

## Seconds of battle time before the visual removes itself. Make it a bit longer than the
## longest particle lifetime, so nothing vanishes early.
@export var lifetime: float = 2.0
## On: particles that emit from a ring are spread over the whole skill area (its radius).
## For a skill on one unit, the area is that unit's body. Off: they keep the radius set in the scene.
@export var fit_to_area: bool = true

var _time_left: float = 0.0
var _paused: bool = false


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
		particles.restart()


## Freezes or resumes the effect (used for the game's pause).
func set_paused(is_paused: bool) -> void:
	_paused = is_paused
	for particles: CPUParticles3D in find_children("*", "CPUParticles3D", true, false):
		particles.speed_scale = 0.0 if is_paused else 1.0


func _process(delta: float) -> void:
	if _paused:
		return
	_time_left -= delta
	if _time_left <= 0.0:
		queue_free()
