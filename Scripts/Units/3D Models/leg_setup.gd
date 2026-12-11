@tool
class_name LegSetup
extends Resource
## One leg of a model for ProceduralLegs: the bones it uses and ALL of its
## settings. Every leg in the `legs` array has its own copy of every value, so
## each leg can be tuned on its own. Give each one a name (Resource > Name) so it
## is easy to find in the list.
##
## Settings that belong to the whole unit and not to a single leg (the body
## wobble, the turning pace and pivot, the ground layers) stay on the
## ProceduralLegs node.

## In the editor, ProceduralLegs fills this with the bone names of its model, so
## the bone fields below offer a list. You can still type a name.
static var bone_names: PackedStringArray = PackedStringArray()

@export_group("Bones")
## The hip: the first bone of this leg's IK chain, where the leg joins the body. The
## leg is solved as hip > knee > ankle, so this bone must be the parent of the knee
## bone, which in turn is the parent of the ankle bone. Example: FrontLeg1.L.
@export var root_bone: String
## The ankle: the last bone of the IK chain, two bones below the hip. The IK moves the
## start of this bone to wherever the foot should be. The foot (the bone below the
## ankle) is kept flat on the ground separately, so the ankle bone follows the ground,
## not the leg. Example: FrontLeg2.L.001.
@export var end_bone: String
## The foot tip: the bone at the very end of the foot. This is the point that touches
## the ground when the foot is planted, and it is also the bone the finger lag tilts.
## Leave empty to use the first bone below the ankle. Example: FrontLeg2.L.003.
@export var tip_bone: String
## Optional. A bone from the rig whose rest position the knee bends toward, the 'pole'
## or 'elbow target'. The knee always stays on that side of the line from the hip to
## the foot, however the foot moves, so the leg can't flip around. If empty, the pole
## is worked out from the knee's own rest pose and lifted by Knee Push Ratio.
@export var pole_bone: String
## Which half of the walk this leg belongs to, 0 or 1. Legs in the same group lift and
## step together, and the two groups take turns, so a leg never steps while its
## neighbours are stepping. For six legs use the tripod pattern: front-left, middle-
## right and back-left in one group, the other three in the other. Two legs that are
## next to each other (same side, or across from each other) must be in different
## groups.
@export_range(0, 1) var gait_group: int = 0

@export_group("Rest position")
## Off: the leg's rest position (its 'home') comes from the modelled pose, adjusted by
## the automatic fit and the offsets below. On: the home is exactly Manual Home, and
## the automatic fit and the offsets are ignored for this leg. The home is where the
## foot returns to when standing still and the centre that all the limits below are
## measured from.
@export var use_manual_home: bool = false
## Where the foot tip rests, in the skeleton's own space and in model units, not world
## units: X is sideways (left side positive), Y is up, Z is forward. Only used when Use
## Manual Home is on. Turn on Debug Show Homes on the ProceduralLegs node to see where
## it is. If the model is scaled to 0.3, one unit here is 0.3 in the world.
@export var manual_home: Vector3 = Vector3.ZERO
## Slides this leg's rest position forward (positive) or backward (negative) along the
## body, as a fraction of the leg length (0.1 = a tenth of the leg). It is added on top
## of the automatic fit. Use it to change where this leg stands, for example to bring a
## back leg further under the body.
@export var home_forward_offset_ratio: float = 0.0
## Slides this leg's rest position away from the body's centre line (positive) or
## toward it (negative), as a fraction of the leg length. Positive spreads the leg
## wider; negative tucks it in. It is added on top of the automatic fit.
@export var home_outward_offset_ratio: float = 0.0
## When on, the rest position is adjusted automatically so this leg can always make the
## stride the unit needs without stretching past its reach. A leg whose rest pose is
## already stretched backward gets its foot moved forward, and a leg spread too wide
## gets its foot moved inward, by just enough. Without it, feet that run out of reach
## get dragged along the ground (sliding). Turn off to keep the modelled pose exactly.
## Ignored when Use Manual Home is on.
@export var auto_fit_homes: bool = true
## When on, the stride to make room for is worked out from the unit's movement speed
## and how long a swing takes: while one group swings the other is planted, so a
## planted foot moves (speed x swing time) relative to the body, and the leg needs room
## for half of that, plus 15%, on each side of its rest position. A faster unit
## therefore gets a bigger stride automatically. When off, Fit Half Stride Ratio is
## used instead.
@export var fit_from_speed: bool = true
## The stride to make room for when it is not taken from the speed: how far the foot
## must be able to travel ahead of and behind its rest position, as a fraction of the
## leg length. 0.27 suits about 1.4 units per second with a 0.3 second swing. Raise it
## for a faster unit or a longer swing.
@export var fit_half_stride_ratio: float = 0.27
## How much of the leg's full length the automatic fit and the automatic limits may
## use. 1.0 would let the foot go right to the limit of its reach; 0.93 keeps about 7%
## slack so the body wobble and uneven ground don't overstretch the leg. Lower values
## give shorter automatic limits and more slack. It only affects limits and rest
## positions that are set to automatic.
@export_range(0.5, 1.0) var reach_safety_ratio: float = 0.93

@export_group("Limits")
## How far AHEAD of its rest position this foot may go, and so how far ahead a step may
## land, measured along the body's forward axis as a fraction of the leg length. -1 =
## automatic: as far as the leg can reach, but never past the middle of the gap to the
## next leg on the same side, so neighbouring legs can't cross. Any value of 0 or more
## is used exactly as typed, with no protection from the neighbours. Bigger = longer
## steps.
@export var ahead_limit_ratio: float = -1.0
## How far BEHIND its rest position this foot may fall before it has to take a step,
## measured along the body's forward axis as a fraction of the leg length. -1 =
## automatic (same rule as Ahead Limit). Ahead plus Behind is the length of this leg's
## stride. Smaller = the foot steps sooner and stays closer to its rest position, so
## reduce it if the foot slides or stretches while walking. If the leg can't keep up
## with the unit's speed, raise it.
@export var behind_limit_ratio: float = -1.0
## How far this foot may end up to the SIDE of its rest position, toward or away from
## the body, before it has to take a step, as a fraction of the leg length. It matters
## mostly while turning, when feet are carried sideways around the body. Smaller =
## steps sooner when turning.
@export var sideways_limit_ratio: float = 0.25
## The furthest a foot target may ever be placed from the hip, as a fraction of the
## leg's full length. It stops the solver chasing a point the leg can't reach. If a
## planted foot ever gets past it, the target is pulled toward the hip, which shows up
## as the foot sliding toward the body, so the other limits are meant to keep feet well
## inside it. Lower = the leg never fully straightens.
@export_range(0.5, 1.0) var max_reach_ratio: float = 0.97
## How much of the gap to the next leg on the same side this leg may use on each side,
## for automatic limits. 1.0 = up to the middle of the gap, so two neighbouring legs
## can just touch at their extremes; 0.9 leaves a small gap between them; lower keeps
## neighbours further apart but shortens the stride.
@export_range(0.1, 1.0) var zone_ratio: float = 0.9
## The front and back legs only have a neighbour on one side. On the other side, this
## is how far the leg may roam beyond its rest position, as a fraction of the leg
## length. Only used by automatic limits.
@export var end_zone_ratio: float = 0.3
## The foot must stay at least this fraction of its normal sideways distance from the
## body's centre line, so it never ends up under the model. 0.55 means the foot can
## come in to 55% of its rest distance. A foot that goes inside this is forced to step,
## and as a last resort its target is pushed outward. 0 = no limit; 1 = it may never
## come closer than its rest position.
@export_range(0.0, 1.0) var min_lateral_ratio: float = 0.55
## The same limit while the unit is turning, usually higher (tighter), because turning
## carries the feet on the inside of the turn toward the body. It blends in smoothly as
## the turn rate approaches Turn Tighten Rate on the ProceduralLegs node. It is never
## lower than Min Lateral Ratio.
@export_range(0.0, 1.0) var min_lateral_ratio_turning: float = 0.8

@export_group("Step speed")
## Speed of the foot's forward swing, as a multiplier. 1 = automatic: the swing time is
## worked out from the unit's speed so the leg keeps up, between the minimum and
## maximum durations below. 2 = twice as fast; 0.5 = half as fast, a slower, heavier
## swing. Remember that a slower swing means the planted legs have to cover more ground
## meanwhile.
@export var horizontal_speed: float = 1.0
## How fast the foot goes UP during a step. At 1 the foot takes half of the swing to
## reach full height; 0.5 = the whole swing (slow, labouring); 2 = a quarter of the
## swing (snappy). Lifting and lowering are independent. The height follows whichever
## of the two is lower at that moment, so very slow settings may stop the foot reaching
## its full height.
@export var lift_speed: float = 1.0
## How fast the foot comes back DOWN. At 1 it takes the second half of the swing. Use a
## high value (3) for a quick, heavy stomp, or a low one for a gentle, careful
## placement. Lift Speed 0.6 with Lower Speed 3 gives a slow lift and a fast drop.
@export var lower_speed: float = 1.0
## How high the foot lifts at the top of a step, as a fraction of the leg length (0.25
## = a quarter of the leg). Raise it for high stepping, lower it for shuffling. If it
## is very high and the swing is short, the foot may not finish rising before it has to
## come down.
@export var step_height_ratio: float = 0.25
## The shortest a foot swing may take, in seconds. The automatic swing time shortens as
## the unit speeds up so the legs can keep pace; this stops it becoming snappier than
## you want. Set Min and Max to the same value to fix the swing time whatever the
## speed.
@export var min_step_duration: float = 0.08
## The longest a foot swing may take, in seconds. This is the swing time when the unit
## moves slowly, and the value used for the stride calculation. Together with the
## movement speed it decides how long each stride has to be: while one group swings the
## other is planted, so a planted foot moves about (speed x swing time) relative to the
## body.
@export var max_step_duration: float = 0.3

@export_group("Landing")
## How far AHEAD of its rest position the foot lands while the unit moves, as a
## multiplier of the automatic amount (half the distance the unit moves during the
## swing). 1 = automatic; 0 = land right on the rest position; 2 = land twice as far
## ahead. Landing ahead lets the foot trail behind the rest position while it is
## planted, instead of passing it straight away.
@export var landing_lead_scale: float = 1.0
## The most a landing spot may lead the rest position, as a fraction of the leg length,
## whatever Landing Lead Scale says. It is also never beyond the Ahead Limit.
@export var landing_lead_max_ratio: float = 0.27

@export_group("Turning")
## While the unit turns, this leg swings this many times faster than usual, blended in
## with the turn rate. It helps the legs keep up with a turn. 1 = no change.
@export var turn_step_speed: float = 1.6
## While turning, the stride of this leg when it is on the INSIDE of the turn (the side
## the unit is turning toward), as a fraction of normal. Real insects take shorter
## steps with their inner legs. 0.7 = 70% of a normal stride.
@export var turn_inner_stride_scale: float = 0.7
## While turning, the stride of this leg when it is on the OUTSIDE of the turn, as a
## fraction of normal. Insects take longer steps with their outer legs, which do most
## of the pushing. 1.2 = 120% of a normal stride.
@export var turn_outer_stride_scale: float = 1.2
## While turning, how much closer to the body this foot lands when it is on the inside
## of the turn, as a fraction of the leg length. Insects put their inner feet down
## closer to the body. Min Lateral Ratio Turning still stops it going under the body. 0
## = no pull.
@export var turn_inner_pull_ratio: float = 0.08

@export_group("Ground")
## To find the floor under a landing spot, a ray is cast straight down. It starts this
## far ABOVE the spot, as a fraction of the leg length. Raise it if feet need to step
## onto high ledges or steps.
@export var ground_ray_up_ratio: float = 0.6
## The ground ray ends this far BELOW the landing spot, as a fraction of the leg
## length. Raise it if feet need to reach down into holes or down steps. If the ray
## finds nothing, the foot lands at the height of its rest position.
@export var ground_ray_down_ratio: float = 1.0

@export_group("Knee")
## Only used when this leg has no Pole Bone. The knee then bends toward a pole worked
## out from the knee's rest pose and lifted along the leg's own bend direction by this
## fraction of the leg length. 0 = the exact rest pose; higher = the knee bent up
## further.
@export var knee_push_ratio: float = 0.3
## Keeps the knee bone's twist facing the pole, the way it does in the rest pose. Turn
## off if the leg's mesh looks twisted around its length.
@export var use_pole_twist: bool = true

@export_group("Finger lag")
## While walking, the finger (the foot tip bone) lags behind the foot's up and down
## movement on a single axis: it tilts down while the foot rises, up while the foot
## comes back down, then settles after landing. Turn off to keep the finger fixed to
## the foot.
@export var finger_lag_enabled: bool = true
## How far the finger tilts DOWN while the foot rises, in degrees. This is the full
## tilt, reached after Finger Down Time.
@export var finger_down_degrees: float = 12.0
## How far the finger tilts UP while the foot comes back down, in degrees. This is the
## full tilt, reached after Finger Up Time.
@export var finger_up_degrees: float = 12.0
## Seconds the finger takes to reach its full downward tilt once the foot starts
## rising. A step lasts only about 0.1 to 0.3 seconds, so a time longer than the rising
## half of the step means the finger never reaches the full angle.
@export var finger_down_time: float = 0.12
## Seconds the finger takes to reach its full upward tilt once the foot starts coming
## down. Going from fully down to fully up takes about twice this.
@export var finger_up_time: float = 0.12
## Seconds the finger takes to settle back to its normal angle once the foot has
## landed.
@export var finger_return_time: float = 0.15
## Flips the tilt direction (down becomes up). Turn on if the finger leads the foot
## instead of trailing behind it.
@export var finger_lag_invert: bool = false


# Settings that can never be negative. In an earlier version of this resource a
# negative number (-1) meant "not set, use the general value". A scene saved
# while that version was loaded can still hold those -1 values, which break the
# legs (for example a reach of -1 puts every foot target behind the hip).
const _NEVER_NEGATIVE: Array[String] = [
	"sideways_limit_ratio", "max_reach_ratio", "zone_ratio", "end_zone_ratio",
	"min_lateral_ratio", "min_lateral_ratio_turning", "fit_half_stride_ratio",
	"reach_safety_ratio", "horizontal_speed", "lift_speed", "lower_speed",
	"step_height_ratio", "min_step_duration", "max_step_duration",
	"landing_lead_scale", "landing_lead_max_ratio", "turn_step_speed",
	"turn_inner_stride_scale", "turn_outer_stride_scale", "turn_inner_pull_ratio",
	"ground_ray_up_ratio", "ground_ray_down_ratio", "knee_push_ratio",
	"finger_down_degrees", "finger_up_degrees", "finger_down_time",
	"finger_up_time", "finger_return_time",
]


## Puts any setting that holds an impossible negative value back to its normal
## default. Returns the names of the settings it had to reset.
func sanitize() -> PackedStringArray:
	var fixed := PackedStringArray()
	var own_script: Script = get_script()
	for setting in _NEVER_NEGATIVE:
		if float(get(setting)) < 0.0:
			set(setting, own_script.get_property_default_value(setting))
			fixed.append(setting)
	return fixed


# Offers the model's bones as a list for the bone fields (editor only).
func _validate_property(property: Dictionary) -> void:
	if property.name in ["root_bone", "end_bone", "tip_bone", "pole_bone"] and not bone_names.is_empty():
		property.hint = PROPERTY_HINT_ENUM_SUGGESTION
		property.hint_string = ",".join(bone_names)
