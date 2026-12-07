@tool
class_name ProceduralLegs
extends Node
## Procedural leg stepping for a model, driven by TwoBoneIK3D (Godot 4.6+).
##
## Each leg is solved as hip -> knee -> ankle with a pole target, so the knee
## always bends toward the pole (the rig's "elbow target" bone). The foot bone
## below the ankle is kept flat on the ground by FootAligner.
##
## Put this node in the MODEL scene (next to ModelAnimator) and fill in `legs`.
## At runtime it creates one TwoBoneIK3D and one FootAligner under the
## Skeleton3D, plus an ankle target and a pole marker per leg. While the unit
## walks, feet stay planted on the ground and step in an alternating (tripod)
## pattern as the body moves away from them. In every other state the IK fades
## out and the normal animation takes over again.
##
## All step sizes are fractions of each leg's own length, so they keep working
## if you rescale the model.
##
## Every leg has its own settings: open a leg in the `legs` list (see LegSetup).
## The settings here belong to the whole unit: the body wobble, the turning pace
## and pivot, and the ground layers.

## The legs of this model. Each entry holds one leg's bones and every one of its
## settings (see LegSetup). Give each entry a name (Resource > Name) so it is easy to
## find. Legs that are next to each other must be in different gait groups.
@export var legs: Array[LegSetup] = []
## The Skeleton3D to drive. Leave empty to find the one inside this model
## automatically.
@export var skeleton: Skeleton3D
## The ModelAnimator of this model. Leave empty to find it automatically. It tells the
## legs when to switch on (see Active States).
@export var animator: ModelAnimator
## The animation states during which the legs are driven procedurally. The IK fades in
## when the unit enters one of these states (by default 'walk') and fades out in any
## other (idle, attack, hurt...), where the normal animation takes over again.
@export var active_states: PackedStringArray = ["walk"]

@export_group("Pace")
## Turning only. How far a planted foot may be from its rest position (or outside its
## zone) before the unit starts to slow its turn so the legs can catch up, as a
## fraction of the leg length. The turn starts to slow once the worst foot reaches Lag
## Slow Start times this value. Smaller = the legs keep up more tightly but turns are
## slower; larger = faster turns, but feet can bunch up or stretch.
@export var lag_limit_ratio: float = 0.7
## Where the turn slowdown begins, as a fraction of the Lag Limit. 0.7 = once the most
## lagging foot reaches 70% of the limit the turn starts to slow, falling to Min Pace
## at 100%.
@export_range(0.0, 0.95) var lag_slow_start: float = 0.7
## The slowest the unit may turn because of its legs, as a fraction of its normal turn
## speed, so a turn can always finish. 0.35 = never below 35%.
@export_range(0.0, 1.0) var min_pace: float = 0.35

@export_group("Turning")
## On: the unit turns around the middle of its feet instead of around its own origin,
## as insects do, so the legs on both sides swing evenly. Off: it turns around its
## origin, and the legs behind it then sweep wider arcs than the ones in front.
@export var turn_around_feet: bool = true
## The turning rate, in radians per second, at which the per-leg turning settings (the
## tighter sideways limit, the faster swings, the inner and outer strides) are fully
## applied. Below it they blend in gradually. 1.0 is about 57 degrees per second.
@export var turn_tighten_rate: float = 1.0

@export_group("Ground")
## Which physics layers count as ground for the feet. Put the floor and terrain on
## these layers and keep units off them. A CharacterBody3D that a foot ray hits is
## ignored anyway, so feet don't try to stand on other units.
@export_flags_3d_physics var ground_mask: int = 1

@export_group("Body wobble")
## Makes the body sway while walking, like a beetle's alternating tripod gait: it leans
## and turns toward the side of the three legs holding it up, then toward the other
## side, and bobs with every step. It follows the real steps of the legs, so it speeds
## up and slows down with them and fades out when the unit stops.
@export var wobble_enabled: bool = true
## The skeleton bone that moves the whole body (the root of the body). The wobble is
## applied to this bone; the leg hips follow it, and the IK keeps planted feet fixed on
## the ground.
@export var body_bone: String = "HeadBase"
## Optional. The abdomen's bone. It turns the opposite way to the body for a looser,
## more natural feel. Leave empty for none.
@export var abdomen_bone: String = "BackLegsBase"
## Sideways lean in degrees, toward the side that has two supporting legs. Negative
## leans the other way. Larger = heavier rocking.
@export var wobble_roll_degrees: float = 4.0
## How much the body turns left and right with each step, in degrees. Positive turns
## the head away from the side of the front supporting leg. Flip the sign if it looks
## wrong.
@export var wobble_yaw_degrees: float = 3.0
## How much the abdomen turns the opposite way to the body, in degrees.
@export var wobble_abdomen_yaw_degrees: float = 4.0
## Sideways shift of the body toward the leaning side, as a fraction of the average leg
## length.
@export var wobble_sway_ratio: float = 0.03
## Up and down bob with every step, as a fraction of the average leg length. Positive =
## the body rises as a leg swings; negative = it dips, which looks heavier.
@export var wobble_bob_ratio: float = 0.02
## How quickly the wobble follows the legs. Higher = snappier; lower = smoother, with
## more inertia.
@export var wobble_smoothing: float = 20.0

@export_group("Blend")
## How fast the IK, the foot alignment, the finger lag and the wobble fade in and out
## when the unit starts or stops walking, in 1/seconds. 8 means roughly 0.12 seconds to
## switch.
@export var blend_speed: float = 8.0

@export_group("Debug")
## On: prints the skeleton's bone names and, for every leg, the bones it found and how
## far the automatic fit moved it and what limits it ended up with (in model units),
## once when the legs first switch on.
@export var debug_print: bool = false
## On: shows a big sphere on every ankle target (where the IK is sending the ankle) and
## a small sphere on every pole (where each knee points to).
@export var debug_show_targets: bool = false
## On: shows a small sphere on every foot's rest position (its home), including any
## automatic fit, offsets or manual home. It is the centre that the limits are measured
## from.
@export var debug_show_homes: bool = false


class Foot:
	var target: Node3D          # where the ankle should go (world)
	var pole: Node3D            # the pole the knee bends toward (world)
	var root_bone: int          # hip
	var end_bone: int           # ankle: last bone of the IK
	var home_skel: Vector3      # rest position of the foot tip, skeleton space
	var foot_vec_skel: Vector3  # rest vector ankle -> foot tip, skeleton space
	var ankle_basis_skel: Basis # rest orientation of the ankle bone, skeleton space
	var pole_skel: Vector3      # pole position, skeleton space
	var reach: float            # hip -> knee -> ankle length, world units
	var group: int = 0
	var side: float = 1.0       # +1 or -1: which side of the body the leg is on
	var leg_skel: float = 1.0   # leg length in skeleton units
	var z_back_room: float = 1.0   # how far behind its home spot the foot may go (skeleton units)
	var z_front_room: float = 1.0  # ...and how far ahead
	var side_room: float = 1.0     # how far to the side (skeleton units)
	var hip_skel: Vector3          # the hip at rest, skeleton space
	var ankle_rest_skel: Vector3   # the ankle at rest, skeleton space
	var setup: LegSetup            # this leg's own settings
	var lateral_ratio: float = 0.55  # the sideways limit in use right now
	var home_marker: Node3D        # debug sphere
	var fit_z: float = 0.0         # how far the automatic fit moved the home spot forward (skeleton units)
	var fit_out: float = 0.0       # ...and outward
	var planted: Vector3        # world position of the foot tip on the ground
	var normal: Vector3 = Vector3.UP
	var tip_bone: int = -1          # the finger bone
	var finger_phase: float = 0.0   # -1 foot rising (fingers go down), +1 foot falling (fingers go up), 0 planted
	var finger_pos: float = 0.0     # -1 fully down ... +1 fully up
	var tip: Vector3            # current foot tip position (planted or mid-step)
	var step_from: Vector3
	var step_to: Vector3
	var step_from_normal: Vector3 = Vector3.UP
	var step_to_normal: Vector3 = Vector3.UP
	var step_time: float = 0.0
	var step_duration: float = 0.2  # horizontal swing time
	var lift_time: float = 0.1
	var lower_time: float = 0.1
	var stepping: bool = false
	var needs_step: bool = false          # far enough from home (or out of its zone) to step
	var stepped_this_round: bool = false  # already had its step in the current round


var _unit: CharacterBody3D
var _ik: TwoBoneIK3D
var _aligner: FootAligner
var _feet: Array[Foot] = []
var _blend: float = 0.0
var _was_active: bool = false
var _debug_printed: bool = false
var _debug_lines: Array[String] = []
var _angular_velocity: float = 0.0  # the unit's turning rate, rad/s
var _turn: int = 0                  # the gait group whose turn it is to step
var _wobble: BodyWobbleModifier
var _fingers: FingerLagModifier
var _body_bone: int = -1
var _abdomen_bone: int = -1
var _leg_skel_average: float = 1.0
var _wobble_lean: float = 0.0
var _wobble_bob: float = 0.0
var _prev_yaw: float = 0.0


func _ready() -> void:
	if Engine.is_editor_hint():
		# In the editor this node only lists the model's bones for the legs' bone fields.
		_register_bone_names()
		set_process(false)
		set_physics_process(false)
		return
	var root: Node = owner if owner != null else get_parent()
	if skeleton == null:
		skeleton = _find_skeleton(root)
	if animator == null:
		animator = _find_animator(root)
	_unit = _find_unit()
	if skeleton == null or _unit == null or legs.is_empty():
		push_warning("ProceduralLegs: needs a Skeleton3D, a CharacterBody3D parent and legs.")
		set_process(false)
		return
	if not ClassDB.class_exists("TwoBoneIK3D"):
		push_error("ProceduralLegs: this Godot version has no TwoBoneIK3D (it needs 4.6 or newer).")
		set_process(false)
		return
	_build()


func _register_bone_names() -> void:
	var found := skeleton if skeleton != null else _find_skeleton(owner if owner != null else get_parent())
	if found == null:
		return
	var names := PackedStringArray()
	for i in found.get_bone_count():
		names.append(found.get_bone_name(i))
	LegSetup.bone_names = names
	for leg in legs:
		if leg != null:
			var fixed := leg.sanitize()
			if not fixed.is_empty():
				print("[ProceduralLegs] '%s' had impossible values and was reset to the defaults for: %s. Save the scene to keep the fix." % [leg.resource_name, ", ".join(fixed)])
			leg.notify_property_list_changed()


func _build() -> void:
	var world_scale := skeleton.global_transform.basis.get_scale().x
	var valid_legs: Array[LegSetup] = []
	var middle_names: Array[String] = []
	var pole_twist: Array[Vector3] = []
	
	for leg in legs:
		var fixed := leg.sanitize()
		if not fixed.is_empty():
			push_warning("ProceduralLegs: leg '%s' had impossible values and was reset to the defaults for: %s." % [leg.resource_name, ", ".join(fixed)])
		var root_id := skeleton.find_bone(leg.root_bone)
		var end_id := skeleton.find_bone(leg.end_bone)
		if root_id < 0 or end_id < 0:
			push_error("ProceduralLegs: bone '%s' or '%s' not found in the skeleton." % [leg.root_bone, leg.end_bone])
			continue
		var middle_id := skeleton.get_bone_parent(end_id)
		if middle_id < 0 or skeleton.get_bone_parent(middle_id) != root_id:
			push_error("ProceduralLegs: '%s' must be the parent of the parent of '%s' (hip -> knee -> ankle)." % [leg.root_bone, leg.end_bone])
			continue
		var tip_id := skeleton.find_bone(leg.tip_bone) if leg.tip_bone != "" else -1
		if tip_id < 0:
			var kids := skeleton.get_bone_children(end_id)
			if kids.is_empty():
				push_error("ProceduralLegs: '%s' has no foot bone below it." % leg.end_bone)
				continue
			tip_id = kids[0]
		
		var hip_rest := skeleton.get_bone_global_rest(root_id)
		var knee_rest := skeleton.get_bone_global_rest(middle_id)
		var ankle_rest := skeleton.get_bone_global_rest(end_id)
		var tip_rest := skeleton.get_bone_global_rest(tip_id)
		var upper := (knee_rest.origin - hip_rest.origin).length()
		var lower := (ankle_rest.origin - knee_rest.origin).length()
		
		var foot := Foot.new()
		foot.group = leg.gait_group
		foot.setup = leg
		foot.root_bone = root_id
		foot.end_bone = end_id
		foot.tip_bone = tip_id
		foot.reach = (upper + lower) * world_scale
		foot.leg_skel = upper + lower
		foot.home_skel = tip_rest.origin
		foot.side = signf(tip_rest.origin.x) if absf(tip_rest.origin.x) > 0.001 else 1.0
		foot.hip_skel = hip_rest.origin
		foot.ankle_rest_skel = ankle_rest.origin
		foot.foot_vec_skel = tip_rest.origin - ankle_rest.origin
		foot.ankle_basis_skel = ankle_rest.basis.orthonormalized()
		
		# Where the knee should point: the rig's own pole bone if there is one.
		var pole_id := skeleton.find_bone(leg.pole_bone) if leg.pole_bone != "" else -1
		if leg.pole_bone != "" and pole_id < 0:
			push_warning("ProceduralLegs: pole bone '%s' not found, using the knee's rest position." % leg.pole_bone)
		if pole_id >= 0:
			foot.pole_skel = skeleton.get_bone_global_rest(pole_id).origin
		else:
			var chord := ankle_rest.origin - hip_rest.origin
			var along := clampf((knee_rest.origin - hip_rest.origin).dot(chord) / maxf(chord.length_squared(), 0.0001), 0.0, 1.0)
			var bend := knee_rest.origin - (hip_rest.origin + chord * along)
			var bend_dir := bend.normalized() if bend.length() > 0.001 else Vector3.UP
			foot.pole_skel = knee_rest.origin + bend_dir * (upper + lower) * foot.setup.knee_push_ratio
		
		# Which side of the knee bone faces the pole in the rest pose, in the knee
		# bone's own space. It is made perpendicular to the lower leg, so it never
		# lines up with the bone's own direction.
		var twist := Vector3.ZERO
		if foot.setup.use_pole_twist:
			var lower_dir := (ankle_rest.origin - knee_rest.origin).normalized()
			var toward_pole := foot.pole_skel - knee_rest.origin
			toward_pole -= lower_dir * toward_pole.dot(lower_dir)
			if toward_pole.length() > 0.001:
				twist = knee_rest.basis.orthonormalized().inverse() * toward_pole.normalized()
		
		valid_legs.append(leg)
		_feet.append(foot)
		middle_names.append(skeleton.get_bone_name(middle_id))
		pole_twist.append(twist)
		_debug_lines.append("%s -> %s -> %s (foot %s) | reach %.2f | pole (skeleton space) %s" % [
			leg.root_bone, skeleton.get_bone_name(middle_id), leg.end_bone,
			skeleton.get_bone_name(tip_id), foot.reach, foot.pole_skel])
	
	_compute_zones()
	
	# One TwoBoneIK3D handles every leg; the FootAligner is added after it so it
	# runs after the IK.
	var leg_total := 0.0
	for foot in _feet:
		leg_total += foot.leg_skel
	_leg_skel_average = leg_total / maxf(float(_feet.size()), 1.0)
	_setup_wobble()
	
	_ik = TwoBoneIK3D.new()
	_ik.name = "LegIK"
	skeleton.add_child(_ik)
	_aligner = FootAligner.new()
	_aligner.name = "FootAligner"
	skeleton.add_child(_aligner)
	_fingers = FingerLagModifier.new()
	_fingers.name = "FingerLag"
	skeleton.add_child(_fingers)  # after the IK and the aligner
	_fingers.influence = 0.0
	_fingers.active = false
	
	_ik.setting_count = valid_legs.size()
	for i in valid_legs.size():
		var foot := _feet[i]
		
		var target := Node3D.new()
		target.name = "AnkleTarget%d" % i
		target.top_level = true  # lives in world space, not carried by the unit
		add_child(target)
		foot.target = target
		var pole := Node3D.new()
		pole.name = "Pole%d" % i
		pole.top_level = true
		add_child(pole)
		foot.pole = pole
		if debug_show_targets:
			target.add_child(_make_debug_sphere(0.05))
			pole.add_child(_make_debug_sphere(0.025))
		
		_ik.set_root_bone_name(i, valid_legs[i].root_bone)
		_ik.set_middle_bone_name(i, middle_names[i])
		_ik.set_end_bone_name(i, valid_legs[i].end_bone)
		_ik.set_target_node(i, _ik.get_path_to(target))
		_ik.set_pole_node(i, _ik.get_path_to(pole))
		if pole_twist[i] != Vector3.ZERO and _ik.has_method("set_pole_direction_vector"):
			_ik.set_pole_direction_vector(i, pole_twist[i])
	
	_ik.influence = 0.0
	_aligner.influence = 0.0
	_replant()


# Works out, for every leg, where its stance should be and how far it may go.
# Legs on the same side are ordered along the body (skeleton +Z is forward).
func _compute_zones() -> void:
	var world_scale := maxf(skeleton.global_transform.basis.get_scale().x, 0.0001)
	var speed := _nominal_speed()
	
	# 1) Fit each leg's rest position so it can make the stride the unit needs.
	for foot in _feet:
		var leg := foot.leg_skel
		var radius := foot.setup.reach_safety_ratio * leg
		var want := foot.setup.fit_half_stride_ratio * leg
		var swing := foot.setup.max_step_duration / maxf(foot.setup.horizontal_speed, 0.05)
		if foot.setup.fit_from_speed and speed > 0.0:
			# While one group swings the other is planted, so a planted foot moves
			# (speed x swing time) relative to the body: half on each side of home.
			want = speed * swing * 0.5 * 1.15 / world_scale
		var d := foot.ankle_rest_skel - foot.hip_skel
		var outward := _offset_outward(foot) * leg
		var forward := _offset_forward(foot) * leg
		foot.fit_out = 0.0
		foot.fit_z = 0.0
		if not foot.setup.auto_fit_homes or _has_manual_home(foot):
			continue
		
		var dx := absf(d.x) + outward
		var room := _stride_room(radius, dx, d.y)
		if room < want:
			# Spread too wide to take that stride: bring the foot inward.
			var needed := sqrt(maxf(radius * radius - d.y * d.y - want * want, 0.0))
			foot.fit_out = -minf(dx - needed, absf(d.x) * 0.35)
			room = _stride_room(radius, dx + foot.fit_out, d.y)
		var dz := d.z + forward
		var behind := room + dz
		var ahead := room - dz
		if behind < want and ahead < want:
			foot.fit_z = (ahead - behind) * 0.5
		elif behind < want:
			foot.fit_z = want - behind
		elif ahead < want:
			foot.fit_z = -(want - ahead)
	
	# 2) How far each leg may go ahead of / behind its rest position, and sideways.
	for foot in _feet:
		var leg := foot.leg_skel
		var radius := foot.setup.reach_safety_ratio * leg
		var d := foot.ankle_rest_skel - foot.hip_skel
		var moved := _home_skel(foot) - foot.home_skel
		var room := _stride_room(radius, d.x + moved.x, d.y)
		var reach_ahead := maxf(room - (d.z + moved.z), leg * 0.02)
		var reach_behind := maxf(room + (d.z + moved.z), leg * 0.02)
		
		# Never run into the neighbouring legs on the same side.
		var back_gap := INF
		var front_gap := INF
		for other in _feet:
			if other == foot or other.side != foot.side:
				continue
			var gap := _home_skel(other).z - _home_skel(foot).z
			if gap > 0.0:
				front_gap = minf(front_gap, gap)
			elif gap < 0.0:
				back_gap = minf(back_gap, -gap)
		var end_zone := foot.setup.end_zone_ratio
		var zone := foot.setup.zone_ratio
		var free_ahead := leg * end_zone if front_gap == INF else front_gap * 0.5 * zone
		var free_behind := leg * end_zone if back_gap == INF else back_gap * 0.5 * zone
		
		# Limits set on the leg are used exactly; otherwise they are worked out.
		var ahead_set := foot.setup.ahead_limit_ratio
		var behind_set := foot.setup.behind_limit_ratio
		foot.z_front_room = ahead_set * leg if ahead_set >= 0.0 else minf(free_ahead, reach_ahead)
		foot.z_back_room = behind_set * leg if behind_set >= 0.0 else minf(free_behind, reach_behind)
		foot.side_room = foot.setup.sideways_limit_ratio * leg


func _offset_forward(foot: Foot) -> float:
	return foot.setup.home_forward_offset_ratio if foot.setup != null else 0.0


func _offset_outward(foot: Foot) -> float:
	return foot.setup.home_outward_offset_ratio if foot.setup != null else 0.0


func _has_manual_home(foot: Foot) -> bool:
	return foot.setup != null and foot.setup.use_manual_home


# How far a foot can still move along the body's axis, either way, when the
# ankle is `across` away sideways and `down` below the hip, without the leg
# stretching past `radius`.
func _stride_room(radius: float, across: float, down: float) -> float:
	return sqrt(maxf(radius * radius - across * across - down * down, 0.0))


# The unit's normal walking speed (from its stats), or 0 if it has none.
func _nominal_speed() -> float:
	if _unit != null and "unit_data" in _unit and _unit.unit_data != null and _unit.unit_data.base_stats != null:
		return _unit.unit_data.base_stats.movement_speed
	return 0.0


# Half of a foot's usual stride, in world units. Sets how fast it must swing.
func _half_stride_world(foot: Foot) -> float:
	return (foot.z_front_room + foot.z_back_room) * 0.5 * skeleton.global_transform.basis.get_scale().x


# The fingers follow the two halves of a step: while the foot rises they tilt
# down, while it comes back down they tilt up, and once it has landed they settle
# back. Each tilt takes the time set in the inspector. One axis only.
func _update_fingers(delta: float) -> void:
	for foot in _feet:
		if not foot.setup.finger_lag_enabled:
			foot.finger_pos = 0.0
			_fingers.set_angle(foot.tip_bone, 0.0)
			continue
		if foot.stepping:
			var rise := clampf(foot.step_time / foot.lift_time, 0.0, 1.0)
			var fall := clampf((foot.step_duration - foot.step_time) / foot.lower_time, 0.0, 1.0)
			if rise < fall:
				foot.finger_phase = -1.0   # still rising
			elif fall < rise:
				foot.finger_phase = 1.0    # coming down
			# (equal = the top of the step: keep the current direction)
		else:
			foot.finger_phase = 0.0
		
		var time := foot.setup.finger_return_time
		if foot.finger_phase < 0.0:
			time = foot.setup.finger_down_time
		elif foot.finger_phase > 0.0:
			time = foot.setup.finger_up_time
		foot.finger_pos = move_toward(foot.finger_pos, foot.finger_phase, delta / maxf(time, 0.001))
		
		var amount := absf(foot.finger_pos)
		var eased := amount * amount * (3.0 - 2.0 * amount)
		var degrees := foot.setup.finger_up_degrees if foot.finger_pos > 0.0 else foot.setup.finger_down_degrees
		var angle := signf(foot.finger_pos) * eased * deg_to_rad(degrees)
		_fingers.set_angle(foot.tip_bone, -angle if foot.setup.finger_lag_invert else angle)


func _setup_wobble() -> void:
	_body_bone = skeleton.find_bone(body_bone)
	if _body_bone < 0:
		push_warning("ProceduralLegs: body bone '%s' not found, so there is no body wobble." % body_bone)
		return
	_abdomen_bone = skeleton.find_bone(abdomen_bone) if abdomen_bone != "" else -1
	_wobble = BodyWobbleModifier.new()
	_wobble.name = "BodyWobble"
	skeleton.add_child(_wobble)  # added before the IK, so it runs before it
	_wobble.influence = 0.0
	_wobble.active = false


# The wobble follows the gait: while one tripod swings, the other holds the body
# up and the body leans toward the side with two supporting legs.
func _update_wobble(delta: float) -> void:
	if _wobble == null:
		return
	var swing := [0.0, 0.0]
	var side_sum := [0.0, 0.0]
	for foot in _feet:
		side_sum[foot.group] += foot.side
		if foot.stepping:
			var t := clampf(foot.step_time / foot.step_duration, 0.0, 1.0)
			swing[foot.group] = maxf(swing[foot.group], sin(t * PI))
	
	var lean_target: float = swing[1] * signf(side_sum[0]) + swing[0] * signf(side_sum[1])
	var bob_target: float = maxf(swing[0], swing[1])
	var follow := 1.0 - exp(-wobble_smoothing * delta)
	_wobble_lean = lerpf(_wobble_lean, lean_target, follow)
	_wobble_bob = lerpf(_wobble_bob, bob_target, follow)
	
	# Skeleton space: +X is the left side, +Y up, +Z forward.
	var roll := -_wobble_lean * deg_to_rad(wobble_roll_degrees)
	var yaw := -_wobble_lean * deg_to_rad(wobble_yaw_degrees)
	var body_rotation := Basis(Vector3.UP, yaw) * Basis(Vector3(0.0, 0.0, 1.0), roll)
	var offset := Vector3(
		_wobble_lean * wobble_sway_ratio * _leg_skel_average,
		_wobble_bob * wobble_bob_ratio * _leg_skel_average,
		0.0)
	_wobble.set_bone(_body_bone, offset, body_rotation)
	if _abdomen_bone >= 0:
		_wobble.set_bone(_abdomen_bone, Vector3.ZERO,
			Basis(Vector3.UP, _wobble_lean * deg_to_rad(wobble_abdomen_yaw_degrees)))


## How fast the unit may turn right now, as a fraction of its normal turn speed:
## 1 while the legs keep up, falling to 0 as a planted foot lags too far behind.
## The unit uses this, so it never turns faster than its legs can follow.
func get_pace() -> float:
	if _feet.is_empty() or _blend <= 0.001:
		return 1.0
	var worst := 0.0
	for foot in _feet:
		if not foot.stepping:
			worst = maxf(worst, _foot_lag(foot))
	var pace := clampf(1.0 - (worst - lag_slow_start) / maxf(1.0 - lag_slow_start, 0.001), 0.0, 1.0)
	return maxf(pace, min_pace)


# 1.0 = the foot has reached the lag limit (too far from home or out of its zone).
func _foot_lag(foot: Foot) -> float:
	var offset := foot.planted - _home_world(foot)
	offset.y = 0.0
	var lag := offset.length() / maxf(foot.reach * lag_limit_ratio, 0.0001)
	
	var pos := skeleton.global_transform.affine_inverse() * foot.planted
	var inside := _constrain_skel(foot, pos)
	var over := Vector2(inside.x - pos.x, inside.z - pos.z).length()
	return maxf(lag, over / maxf(foot.leg_skel * 0.3, 0.0001))


## The point the unit should turn around, in the unit's own space: the middle
## of its feet (ground level).
func get_turn_pivot_local() -> Vector3:
	if not turn_around_feet or _feet.is_empty() or _unit == null:
		return Vector3.ZERO
	var sum := Vector3.ZERO
	for foot in _feet:
		sum += _unit.to_local(_home_world(foot))
	var pivot := sum / float(_feet.size())
	pivot.y = 0.0
	return pivot


func _physics_process(delta: float) -> void:
	if _unit == null:
		return
	var yaw := _unit.global_rotation.y
	var rate := angle_difference(_prev_yaw, yaw) / maxf(delta, 0.0001)
	_angular_velocity = lerpf(_angular_velocity, rate, 0.5)
	_prev_yaw = yaw
	var turning := clampf(absf(_angular_velocity) / maxf(turn_tighten_rate, 0.01), 0.0, 1.0)
	for foot in _feet:
		var normal_limit := foot.setup.min_lateral_ratio
		var turning_limit := foot.setup.min_lateral_ratio_turning
		foot.lateral_ratio = lerpf(normal_limit, maxf(normal_limit, turning_limit), turning)


# Debug view: a small sphere on every foot's rest position.
func _update_home_markers() -> void:
	for foot in _feet:
		if not debug_show_homes:
			if foot.home_marker != null:
				foot.home_marker.visible = false
			continue
		if foot.home_marker == null:
			foot.home_marker = Node3D.new()
			foot.home_marker.top_level = true
			foot.home_marker.add_child(_make_debug_sphere(0.04))
			add_child(foot.home_marker)
		foot.home_marker.visible = true
		foot.home_marker.global_position = _home_world(foot)


func _make_debug_sphere(radius: float) -> MeshInstance3D:
	var sphere := MeshInstance3D.new()
	var mesh := SphereMesh.new()
	mesh.radius = radius
	mesh.height = radius * 2.0
	sphere.mesh = mesh
	return sphere


func _process(delta: float) -> void:
	if _feet.is_empty():
		return
	_compute_zones()
	_update_home_markers()
	var active := _wants_active()
	_blend = move_toward(_blend, 1.0 if active else 0.0, delta * blend_speed)
	_ik.influence = _blend
	_aligner.influence = _blend
	if _wobble:
		_wobble.influence = _blend
		_wobble.active = wobble_enabled and _blend > 0.001
	_ik.active = _blend > 0.001
	_aligner.active = _blend > 0.001
	_fingers.influence = _blend
	_fingers.active = _blend > 0.001
	
	if active and not _was_active:
		_replant()  # start walking with every foot at its home position
		_print_debug()
	elif not active and _blend <= 0.001:
		_replant()  # idle: keep the targets at home so they are ready
	_was_active = active
	
	if active and not _unit_is_paused():
		_update_steps(delta)
	for foot in _feet:
		_apply_foot(foot)
	if not _unit_is_paused():
		_update_wobble(delta)
		_update_fingers(delta)


func _wants_active() -> bool:
	return animator != null and String(animator.current_state) in active_states


func _unit_is_paused() -> bool:
	return "paused" in _unit and _unit.paused


# Puts every foot back at its home position, standing still.
func _replant() -> void:
	_turn = 0
	for foot in _feet:
		var hit := _ground_hit(foot, _home_world(foot))
		foot.stepping = false
		foot.planted = hit["position"]
		foot.normal = hit["normal"]
		foot.tip = foot.planted
		foot.finger_phase = 0.0
		foot.finger_pos = 0.0
		foot.stepped_this_round = false
		_apply_foot(foot)


# The foot's home spot in skeleton space, with the home offsets applied.
func _home_skel(foot: Foot) -> Vector3:
	if _has_manual_home(foot):
		return foot.setup.manual_home
	var outward := _offset_outward(foot) * foot.leg_skel + foot.fit_out
	var forward := _offset_forward(foot) * foot.leg_skel + foot.fit_z
	return foot.home_skel + Vector3(foot.side * outward, 0.0, forward)


func _home_world(foot: Foot) -> Vector3:
	return skeleton.global_transform * _home_skel(foot)


# Keeps a spot (skeleton space) inside the foot's zone: not under the body and
# not past the middle of the gap to the neighbouring legs.
func _constrain_skel(foot: Foot, pos: Vector3) -> Vector3:
	var home := _home_skel(foot)
	var min_x := absf(home.x) * foot.lateral_ratio
	if foot.side * pos.x < min_x:
		pos.x = foot.side * min_x
	pos.z = clampf(pos.z, home.z - foot.z_back_room, home.z + foot.z_front_room)
	return pos


# True when a planted foot has been carried outside its zone by the body
# moving or turning, so it has to step now.
func _outside_zone(foot: Foot) -> bool:
	var pos := skeleton.global_transform.affine_inverse() * foot.planted
	var margin := foot.leg_skel * 0.02
	var constrained := _constrain_skel(foot, pos)
	return absf(constrained.x - pos.x) > margin or absf(constrained.z - pos.z) > margin


# Sends a foot's current state to the IK: the ankle target, the pole, and the
# orientation the foot bone should have.
func _apply_foot(foot: Foot) -> void:
	var skeleton_basis := skeleton.global_transform.basis
	var tilt := Basis(Quaternion(Vector3.UP, foot.normal))  # flat -> slope
	
	# The foot tip should touch the ground, so the ankle sits one foot-length
	# above it, in the direction the (tilted) foot points.
	var foot_world := tilt * (skeleton_basis * foot.foot_vec_skel)
	
	# Hard safety limit: a foot that is still waiting for its turn is dragged out
	# rather than left under the body.
	var tip := foot.tip
	var tip_skel := skeleton.global_transform.affine_inverse() * tip
	var min_x := absf(_home_skel(foot).x) * foot.lateral_ratio
	if foot.side * tip_skel.x < min_x:
		tip_skel.x = foot.side * min_x
		tip = skeleton.global_transform * tip_skel
	foot.target.global_position = _clamp_to_reach(foot, tip - foot_world)
	foot.pole.global_position = skeleton.global_transform * foot.pole_skel
	
	var ortho := skeleton_basis.orthonormalized()
	_aligner.set_foot(foot.end_bone, ortho.inverse() * tilt * ortho * foot.ankle_basis_skel)


# Keeps the ankle within the leg's reach so the solver never has to chase a
# point it can't get to (which makes legs flail and twist).
func _clamp_to_reach(foot: Foot, pos: Vector3) -> Vector3:
	var hip := skeleton.global_transform * skeleton.get_bone_global_pose(foot.root_bone).origin
	var offset := pos - hip
	var max_length := foot.reach * foot.setup.max_reach_ratio
	if offset.length() > max_length:
		return hip + offset.normalized() * max_length
	return pos


# Drops a ray straight down at this spot and returns the ground point and its
# surface normal (the spot itself, facing up, if nothing is there or it is
# only another unit).
func _ground_hit(foot: Foot, pos: Vector3) -> Dictionary:
	var exclude: Array[RID] = [_unit.get_rid()]
	var query := PhysicsRayQueryParameters3D.create(
		pos + Vector3.UP * foot.reach * foot.setup.ground_ray_up_ratio,
		pos - Vector3.UP * foot.reach * foot.setup.ground_ray_down_ratio,
		ground_mask, exclude)
	var hit := _unit.get_world_3d().direct_space_state.intersect_ray(query)
	if hit.is_empty() or hit["collider"] is CharacterBody3D:
		return {"position": pos, "normal": Vector3.UP}
	return {"position": hit["position"], "normal": hit["normal"]}


# Walking rules that can never be broken:
#  - Legs step in ROUNDS: only one gait group (a tripod) steps at a time, and the
#    other group, which holds the adjacent legs, stays planted until it has landed.
#  - Within a round a foot steps at most once. Its group has to wait for the
#    other group's round before it can step again, so a leg never double steps.
# A foot that has to wait is not forced: it just stretches (and is kept in reach
# and out from under the body) until its turn comes.
func _update_steps(delta: float) -> void:
	var velocity := Vector3(_unit.velocity.x, 0.0, _unit.velocity.z)
	
	# 1) Move the feet that are in the air.
	for foot in _feet:
		if not foot.stepping:
			continue
		foot.step_time += delta
		var t := clampf(foot.step_time / foot.step_duration, 0.0, 1.0)
		var eased := t * t * (3.0 - 2.0 * t)
		var pos := foot.step_from.lerp(foot.step_to, eased)
		# Height: rises for lift_time from the start and comes back down during
		# the last lower_time, so lifting and lowering have their own speeds.
		var rise := clampf(foot.step_time / foot.lift_time, 0.0, 1.0)
		var fall := clampf((foot.step_duration - foot.step_time) / foot.lower_time, 0.0, 1.0)
		var height := minf(rise, fall)
		pos.y += height * height * (3.0 - 2.0 * height) * foot.setup.step_height_ratio * foot.reach
		foot.tip = pos
		foot.normal = foot.step_from_normal.slerp(foot.step_to_normal, eased)
		if t >= 1.0:
			foot.stepping = false
			foot.planted = foot.step_to
			foot.normal = foot.step_to_normal
			foot.tip = foot.planted
	
	# 2) Which planted feet want to step?
	var stepping := [false, false]
	var pending := [false, false]  # wants to step and has not had its step this round
	var wants := [false, false]    # wants to step
	for foot in _feet:
		if foot.stepping:
			stepping[foot.group] = true
			continue
		foot.tip = foot.planted
		foot.needs_step = _needs_step(foot)
		if foot.needs_step:
			wants[foot.group] = true
			if not foot.stepped_this_round:
				pending[foot.group] = true
	
	# 3) The turn passes once the group whose turn it is has nothing left to do
	# and the other group needs to step.
	var other := 1 - _turn
	if not stepping[_turn] and not stepping[other] and not pending[_turn] and wants[other]:
		_turn = other
		for foot in _feet:
			foot.stepped_this_round = false
	
	# 4) Start steps, only for the group whose turn it is, and never while the
	# other group is in the air.
	if stepping[1 - _turn]:
		return
	for foot in _feet:
		if foot.group != _turn or foot.stepping or not foot.needs_step or foot.stepped_this_round:
			continue
		_begin_step(foot, _home_world(foot), velocity, _half_stride_world(foot))
		foot.stepped_this_round = true


# True when a planted foot has gone past one of its limits: too far ahead or
# behind its rest position (per leg), too far to the side, or under the body.
func _needs_step(foot: Foot) -> bool:
	if _outside_zone(foot):
		return true
	var pos := skeleton.global_transform.affine_inverse() * foot.planted
	var sideways := absf(pos.x - _home_skel(foot).x)
	return sideways > foot.side_room + foot.leg_skel * 0.02


func _begin_step(foot: Foot, home: Vector3, velocity: Vector3, trigger: float) -> void:
	# How fast this foot's home spot is travelling: the unit's own movement plus
	# the swing from turning. Turning moves feet sideways, along arcs around the
	# body, instead of back to front.
	var from_centre := home - _unit.global_position
	from_centre.y = 0.0
	var foot_velocity := velocity + Vector3.UP.cross(from_centre) * _angular_velocity
	var speed := foot_velocity.length()
	var max_duration := foot.setup.max_step_duration
	var duration := max_duration
	if speed > 0.01:
		# One group is planted while the other swings, so a swing should take
		# about as long as a planted foot needs to cover a stride.
		duration = clampf(2.0 * trigger / speed * 0.9, foot.setup.min_step_duration, max_duration)
	duration /= maxf(foot.setup.horizontal_speed, 0.05)
	var turning := clampf(absf(_angular_velocity) / maxf(turn_tighten_rate, 0.01), 0.0, 1.0)
	duration /= lerpf(1.0, maxf(foot.setup.turn_step_speed, 0.1), turning)
	
	# Land slightly ahead of the home spot along the foot's own direction of
	# travel, so the foot can trail behind it during the stance.
	# While turning, the legs on the inside of the turn take shorter steps and
	# land closer to the body; the outside legs take longer ones.
	var inner := foot.side * signf(_angular_velocity) > 0.0
	var inner_scale := foot.setup.turn_inner_stride_scale
	var outer_scale := foot.setup.turn_outer_stride_scale
	var stride_scale := lerpf(1.0, inner_scale if inner else outer_scale, turning)
	var lead_scale := foot.setup.landing_lead_scale
	var lead_max := foot.setup.landing_lead_max_ratio
	var lead := (foot_velocity * duration * 0.5 * lead_scale * stride_scale).limit_length(foot.reach * lead_max)
	
	# Where the body will be when the step ends (it moves and turns meanwhile).
	# The landing spot is worked out in that future skeleton space, and kept
	# inside this foot's zone there.
	var unit_now := _unit.global_transform
	var unit_after := Transform3D(
		Basis(Vector3.UP, _angular_velocity * duration) * unit_now.basis,
		unit_now.origin + velocity * duration)
	var skeleton_after := unit_after * unit_now.affine_inverse() * skeleton.global_transform
	var landing_skel := _home_skel(foot) + skeleton_after.basis.inverse() * lead
	if inner:
		landing_skel.x -= foot.side * foot.setup.turn_inner_pull_ratio * foot.leg_skel * turning
	landing_skel = _constrain_skel(foot, landing_skel)
	var landing := skeleton_after * landing_skel
	
	var hit := _ground_hit(foot, Vector3(landing.x, foot.planted.y, landing.z))
	foot.stepping = true
	foot.step_time = 0.0
	foot.step_duration = duration
	foot.lift_time = maxf(duration * 0.5 / maxf(foot.setup.lift_speed, 0.05), 0.001)
	foot.lower_time = maxf(duration * 0.5 / maxf(foot.setup.lower_speed, 0.05), 0.001)
	foot.step_from = foot.planted
	foot.step_to = hit["position"]
	foot.step_from_normal = foot.normal
	foot.step_to_normal = hit["normal"]


func _print_debug() -> void:
	if not debug_print or _debug_printed:
		return
	_debug_printed = true
	var bones: Array[String] = []
	for b in skeleton.get_bone_count():
		bones.append(skeleton.get_bone_name(b))
	print("[ProceduralLegs] skeleton bones: ", bones)
	for line in _debug_lines:
		print("[ProceduralLegs] ", line)
	for foot in _feet:
		print("[ProceduralLegs] side %+.0f home z %.2f | fit forward %.2f, outward %.2f | may go %.2f ahead, %.2f behind, %.2f sideways (skeleton units)" % [
			foot.side, _home_skel(foot).z, foot.fit_z, foot.fit_out, foot.z_front_room, foot.z_back_room, foot.side_room])


func _find_unit() -> CharacterBody3D:
	var node: Node = get_parent()
	while node != null:
		if node is CharacterBody3D:
			return node
		node = node.get_parent()
	return null


func _find_animator(node: Node) -> ModelAnimator:
	for child in node.get_children():
		if child is ModelAnimator:
			return child
		var found := _find_animator(child)
		if found:
			return found
	return null


func _find_skeleton(node: Node) -> Skeleton3D:
	if node is Skeleton3D:
		return node
	for child in node.get_children():
		var found := _find_skeleton(child)
		if found:
			return found
	return null
