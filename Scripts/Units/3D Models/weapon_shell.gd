class_name WeaponShell
extends Node3D
## Root of a shell scene (the Shell Scene of an ItemData whose shot is a Shell). It flies in an
## arc from the weapon to a spot on the ground, tells the UnitWeapon that fired it when it lands,
## and removes itself. The speed and the height of the arc are set in the ItemData.
##
## The shell's model points along -Z. Every CPUParticles3D under it is its trail.

var _weapon: UnitWeapon
var _target: BaseUnit
var _amount: float
var _start: Vector3
var _end: Vector3
var _rise: float
var _flight_time: float
var _time: float = 0.0
var _paused: bool = false


func _ready() -> void:
	# The battle level pauses everything in this group.
	add_to_group(SkillVisual.GROUP)
	# Moved every rendered frame, so it is drawn where it is, not between physics steps.
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	for particles: CPUParticles3D in find_children("*", "CPUParticles3D", true, false):
		particles.amount = Settings.get_particle_amount(particles.amount)


## Starts the flight from `start` to the ground at `end`. `amount` is the attack value the shot
## was fired with.
func launch(weapon: UnitWeapon, target: BaseUnit, start: Vector3, end: Vector3, amount: float) -> void:
	_weapon = weapon
	_target = target
	_amount = amount
	_start = start
	_end = end
	var distance := start.distance_to(end)
	_rise = distance * weapon.item.arc_height
	_flight_time = maxf(distance / weapon.item.shot_speed, 0.01)
	_place()


## The direction and speed of the shell right now.
func get_velocity() -> Vector3:
	var progress := _time / _flight_time
	return (_end - _start + Vector3.UP * 4.0 * _rise * (1.0 - 2.0 * progress)) / _flight_time


## Freezes or resumes the flight (used for the game's pause).
func set_paused(is_paused: bool) -> void:
	_paused = is_paused
	for particles: CPUParticles3D in find_children("*", "CPUParticles3D", true, false):
		particles.speed_scale = 0.0 if is_paused else 1.0


func _process(delta: float) -> void:
	if _paused:
		return
	_time += delta
	if _time < _flight_time:
		_place()
		return
	# A target that is gone from the scene counts as none.
	_weapon.land_shell(_target if is_instance_valid(_target) else null, _end, _end - _start, _amount)
	queue_free()


func _place() -> void:
	var progress := _time / _flight_time
	global_position = _start.lerp(_end, progress) + Vector3.UP * 4.0 * _rise * progress * (1.0 - progress)
	var velocity := get_velocity()
	if Vector2(velocity.x, velocity.z).length() > 0.01:
		look_at(global_position + velocity)
