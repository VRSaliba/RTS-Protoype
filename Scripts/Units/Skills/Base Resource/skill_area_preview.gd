class_name SkillAreaPreview
extends Node3D
## The shape drawn on the ground to show the area of a skill. It uses the same kind of
## flat, see-through disc as the threat zones, drawn as a circle, a cone or a rectangle,
## and it is placed by update_area(). With update_circle() it is a plain circle instead: the
## range of a skill, or the place a unit was sent to.
##
## The battle level and the units create the ones they need, so nothing is added to scenes.

const SHADER_CODE: String = """
shader_type spatial;
render_mode unshaded, cull_disabled;

uniform int shape_id = 0;        // 0 circle, 1 cone, 2 rectangle
uniform float radius = 3.0;      // circle
uniform float length_m = 5.0;    // cone and rectangle
uniform float width = 2.0;       // rectangle
uniform float half_angle = 0.5;  // cone, in radians
uniform float ring_width = 0.15; // meters
uniform vec4 fill_color : source_color = vec4(1.0, 0.75, 0.2, 0.18);
uniform vec4 ring_color : source_color = vec4(1.0, 0.75, 0.2, 0.95);

varying vec2 local_xz;

void vertex() {
	local_xz = VERTEX.xz;
}

// Signed distance to the shape's edge: negative inside, positive outside.
// The shape faces local -Z (that is -y here).
float shape_distance(vec2 p) {
	if (shape_id == 0) {
		return length(p) - radius;
	} else if (shape_id == 1) {
		float forward = -p.y;
		float side = abs(p.x);
		float edge = side * cos(half_angle) - forward * sin(half_angle);
		return max(length(p) - length_m, edge);
	}
	vec2 q = abs(p) - vec2(width * 0.5, length_m * 0.5);
	return length(max(q, vec2(0.0))) + min(max(q.x, q.y), 0.0);
}

void fragment() {
	float sd = shape_distance(local_xz);
	float aa = fwidth(sd) * 1.5;
	if (sd > aa) {
		discard;
	}
	float ring = smoothstep(-ring_width - aa, -ring_width, sd);
	float edge_fade = 1.0 - smoothstep(-aa, aa, sd);
	vec4 c = mix(fill_color, ring_color, ring);
	ALBEDO = c.rgb;
	ALPHA = c.a * edge_fade;
}
"""

## Colors of a skill's range circle: blue, so it never looks like the area (yellow).
const RANGE_RING_COLOR := Color(0.25, 0.6, 1.0, 0.95)
const RANGE_FILL_COLOR := Color(0.25, 0.6, 1.0, 0.12)

static var _shader: Shader

## A new preview in the range colors, for showing how far a skill reaches.
static func new_range_preview() -> SkillAreaPreview:
	var preview := SkillAreaPreview.new()
	preview.ring_color = RANGE_RING_COLOR
	preview.fill_color = RANGE_FILL_COLOR
	return preview

## How far above the ground the shape floats, in meters.
var height_offset: float = 0.05
var fill_color: Color = Color(1.0, 0.75, 0.2, 0.18)
var ring_color: Color = Color(1.0, 0.75, 0.2, 0.95)
var ring_width: float = 0.15

var _mesh_instance: MeshInstance3D
var _plane: PlaneMesh
var _material: ShaderMaterial

func _init() -> void:
	# Ignore any parent transform: the shape is placed in world space.
	top_level = true
	# It is moved outside the physics steps (often every frame), so physics interpolation
	# would only make it trail behind.
	physics_interpolation_mode = PHYSICS_INTERPOLATION_MODE_OFF
	if _shader == null:
		_shader = Shader.new()
		_shader.code = SHADER_CODE
	_material = ShaderMaterial.new()
	_material.shader = _shader
	_plane = PlaneMesh.new()
	_mesh_instance = MeshInstance3D.new()
	_mesh_instance.mesh = _plane
	_mesh_instance.material_override = _material
	_mesh_instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_mesh_instance)
	visible = false

## Places and shapes the preview for `skill`.
## `point`: the aimed point (already limited to the cast range) or the position of the
## unit the area is centered on.
func update_area(skill: ActiveSkillData, caster: BaseUnit, point: Vector3) -> void:
	_update_colors()
	var margin: float = ring_width + 0.1
	var y: float = _get_ground_height(caster, point) + height_offset
	
	match skill.area_shape:
		ActiveSkillData.AreaShape.CIRCLE:
			_place_circle(skill.area_radius, margin, Vector3(point.x, y, point.z))
		ActiveSkillData.AreaShape.CONE:
			_material.set_shader_parameter("shape_id", 1)
			_material.set_shader_parameter("length_m", skill.area_length)
			_material.set_shader_parameter("half_angle", deg_to_rad(skill.area_angle * 0.5))
			_plane.size = Vector2.ONE * (skill.area_length + margin) * 2.0
			_mesh_instance.position = Vector3.ZERO
			_place_from_caster(caster, point, y)
		ActiveSkillData.AreaShape.RECTANGLE:
			_material.set_shader_parameter("shape_id", 2)
			_material.set_shader_parameter("length_m", skill.area_length)
			_material.set_shader_parameter("width", skill.area_width)
			_plane.size = Vector2(skill.area_width + margin * 2.0, skill.area_length + margin * 2.0)
			# The rectangle starts at the caster and reaches forward (-Z).
			_mesh_instance.position = Vector3(0.0, 0.0, -skill.area_length * 0.5)
			_place_from_caster(caster, point, y)

## Places a circle of `radius` meters on the ground at `center`, for `unit`.
func update_circle(unit: BaseUnit, center: Vector3, radius: float) -> void:
	_update_colors()
	center.y = _get_ground_height(unit, center) + height_offset
	_place_circle(radius, ring_width + 0.1, center)

func _update_colors() -> void:
	_material.set_shader_parameter("fill_color", fill_color)
	_material.set_shader_parameter("ring_color", ring_color)
	_material.set_shader_parameter("ring_width", ring_width)

func _place_circle(radius: float, margin: float, center: Vector3) -> void:
	_material.set_shader_parameter("shape_id", 0)
	_material.set_shader_parameter("radius", radius)
	_plane.size = Vector2.ONE * (radius + margin) * 2.0
	_mesh_instance.position = Vector3.ZERO
	global_position = center
	global_rotation = Vector3.ZERO

# How high the ground is at `point`, which can be at body height: the middle of a unit, or a
# unit under the mouse. (The navigation mesh floats too far above the ground for this.)
func _get_ground_height(caster: BaseUnit, point: Vector3) -> float:
	var query := PhysicsRayQueryParameters3D.create(point + Vector3.UP * 0.1, point + Vector3.DOWN * 10.0, 1)
	var bodies: Array[RID] = []
	for unit in SkillTargeting.living_units(caster):
		bodies.append(unit.get_rid())
	query.exclude = bodies
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	return hit["position"].y if hit else point.y

# Cones and rectangles start at the caster and point toward the aimed point.
func _place_from_caster(caster: BaseUnit, point: Vector3, y: float) -> void:
	# Where the caster is drawn this frame, so the shape stays attached to it.
	var caster_position := caster.get_global_transform_interpolated().origin
	var direction := SkillTargeting.area_direction(caster_position, point,
			caster.global_transform.basis.z)
	global_position = Vector3(caster_position.x, y, caster_position.z)
	# Turns local -Z toward `direction`.
	global_rotation = Vector3(0.0, atan2(-direction.x, -direction.y), 0.0)
