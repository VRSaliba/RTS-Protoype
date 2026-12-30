@tool
class_name GroundShape
extends MeshInstance3D
## A see-through shape painted on the ground around it: a circle, a ring, an arc or a rectangle. It
## follows hills, cliffs and obstacles, and leaves out the units (ground_shape.gdshader). The base of
## everything that shows a range, an area or a place on the ground.
##
## By default height does not matter. set_heights() makes it count like it does for ranges (see
## BaseUnit.edge_distance_to()), so the shape shows what is really in range on high and low ground.

const SHADER: Shader = preload("uid://dbxu0qa6dgfpw")
## How far up and down a shape reaches when height does not matter, in meters.
const COLUMN_HEIGHT: float = 40.0
## Space around the shape for its soft edge, in meters.
const MARGIN: float = 0.25

var _material: ShaderMaterial = ShaderMaterial.new()
var _box: BoxMesh = BoxMesh.new()
# How far the shape reaches from the node.
var _reach: float = 0.0
# The highest and lowest ground that is as near as it looks from above. INF = height does not matter.
var _level_height: float = INF

func _init() -> void:
	_material.shader = SHADER
	mesh = _box
	material_override = _material
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# Moved outside the physics steps (often every frame), so physics interpolation would only make it
	# trail behind.
	physics_interpolation_mode = PHYSICS_INTERPOLATION_MODE_OFF

func set_look(fill: Color, ring: Color, ring_width: float) -> void:
	_material.set_shader_parameter("fill_color", fill)
	_material.set_shader_parameter("ring_color", ring)
	_material.set_shader_parameter("ring_width", ring_width)

## A circle, or a ring with an `inner` radius. Both count from the edge of a body with `body_radius`
## in the middle.
func set_circle(outer: float, inner: float = 0.0, body_radius: float = 0.0) -> void:
	_material.set_shader_parameter("is_rectangle", false)
	_material.set_shader_parameter("outer_radius", outer)
	_material.set_shader_parameter("inner_radius", inner)
	_material.set_shader_parameter("body_radius", body_radius)
	set_arc(0.0, TAU)
	_reach = outer + body_radius
	_fit_box()

## Leaves only an arc of the circle, `half_angle` to both sides of `middle_angle`. In radians from the
## front (+Z), left is positive.
func set_arc(middle_angle: float, half_angle: float) -> void:
	_material.set_shader_parameter("middle_angle", middle_angle)
	_material.set_shader_parameter("half_angle", half_angle)

## A rectangle that starts at the node and goes on towards its -Z.
func set_rectangle(length: float, width: float) -> void:
	_material.set_shader_parameter("is_rectangle", true)
	_material.set_shader_parameter("rectangle_length", length)
	_material.set_shader_parameter("rectangle_width", width)
	_reach = maxf(length, width)
	_fit_box()

## Makes height count: ground above `high` or below `low` (compared to the node) is further away.
func set_heights(low: float, high: float) -> void:
	_material.set_shader_parameter("low", low)
	_material.set_shader_parameter("high", high)
	_level_height = maxf(absf(low), absf(high))
	_fit_box()

# The shader only paints what is inside the box.
func _fit_box() -> void:
	var height := minf(_level_height + _reach, COLUMN_HEIGHT) + MARGIN
	_box.size = Vector3(_reach + MARGIN, height, _reach + MARGIN) * 2.0
