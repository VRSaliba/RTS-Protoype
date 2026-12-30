class_name SkillAreaPreview
extends GroundShape
## The shape drawn on the ground to show the area of a skill: a circle, a cone or a rectangle,
## placed by update_area(). With update_range() it shows how far a skill reaches instead, and with
## update_circle() the place a unit was sent to.
##
## The battle level and the units create the ones they need, so nothing is added to scenes.

## Colors of a skill's range circle: blue, so it never looks like the area (yellow).
const RANGE_RING_COLOR := Color(0.25, 0.6, 1.0, 0.95)
const RANGE_FILL_COLOR := Color(0.25, 0.6, 1.0, 0.12)
## A unit this tall that stands below an area or range still reaches up to it. The shortest units, so
## that nothing is shown in range that is not.
const TARGET_HEIGHT: float = 1.0
## How uneven the ground under a small circle can be, in meters.
const CIRCLE_HEIGHT: float = 0.5

var fill_color: Color = Color(1.0, 0.75, 0.2, 0.18)
var ring_color: Color = Color(1.0, 0.75, 0.2, 0.95)
var ring_width: float = 0.15

func _init() -> void:
	super()
	# Ignore any parent transform: the shape is placed in world space.
	top_level = true
	visible = false

## A new preview in the range colors, for showing how far a skill reaches.
static func new_range_preview() -> SkillAreaPreview:
	var preview := SkillAreaPreview.new()
	preview.ring_color = RANGE_RING_COLOR
	preview.fill_color = RANGE_FILL_COLOR
	return preview

## Places and shapes the preview for `skill`.
## `point`: the aimed point (already limited to the cast range) or the position of the
## unit the area is centered on.
func update_area(skill: ActiveSkillData, caster: BaseUnit, point: Vector3) -> void:
	set_look(fill_color, ring_color, ring_width)
	set_heights(-TARGET_HEIGHT, 0.0)
	match skill.area_shape:
		ActiveSkillData.AreaShape.CIRCLE:
			set_circle(skill.area_radius)
			global_position = point
		ActiveSkillData.AreaShape.CONE:
			set_circle(skill.area_length)
			set_arc(PI, deg_to_rad(skill.area_angle * 0.5))
			_place_from_caster(caster, point)
		ActiveSkillData.AreaShape.RECTANGLE:
			set_rectangle(skill.area_length, skill.area_width)
			_place_from_caster(caster, point)

## Shows how far `skill` reaches from its caster, wherever that one is drawn this frame. `radius` is
## SkillTargeting.range_radius().
func update_range(skill: ActiveSkillData, caster: BaseUnit, radius: float) -> void:
	set_look(fill_color, ring_color, ring_width)
	global_position = caster.get_global_transform_interpolated().origin
	var half_height := caster.get_body_height() / 2.0
	if skill.is_area_on_caster():
		set_circle(radius)
		set_heights(-TARGET_HEIGHT, 0.0)
	elif skill.needs_area_aim():
		# Aimed points are measured from the caster's feet.
		set_circle(radius)
		set_heights(-half_height, -half_height)
	else:
		set_circle(radius - caster.get_body_radius(), 0.0, caster.get_body_radius())
		set_heights(-half_height - TARGET_HEIGHT, half_height)

## Places a small circle of `radius` meters on the ground at `center`.
func update_circle(center: Vector3, radius: float) -> void:
	set_look(fill_color, ring_color, ring_width)
	set_circle(radius)
	set_heights(-CIRCLE_HEIGHT, CIRCLE_HEIGHT)
	global_position = center

# Cones and rectangles start at the caster and point toward the aimed point.
func _place_from_caster(caster: BaseUnit, point: Vector3) -> void:
	# Where the caster is drawn this frame, so the shape stays attached to it.
	global_position = caster.get_global_transform_interpolated().origin
	var direction := SkillTargeting.area_direction(global_position, point, caster.global_transform.basis.z)
	# Turns local -Z toward `direction`.
	global_rotation = Vector3(0.0, atan2(-direction.x, -direction.y), 0.0)
