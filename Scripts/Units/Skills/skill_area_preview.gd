class_name SkillAreaPreview
extends Node3D
## The shape drawn on the ground while the player aims an area skill. It uses the
## same kind of flat, see-through disc as the threat zones, drawn as a circle, a
## cone or a rectangle, and it is placed by update_area().
##
## It is created by the battle level when needed, so nothing is added to scenes.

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

static var _shader: Shader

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
## `caster_position`: where cones and rectangles start.
## `aim_point`: the ground point under the mouse (already limited to the cast range).
## `caster_forward`: used for the direction when the point is on top of the caster.
func update_area(skill: ActiveSkillData, caster_position: Vector3, aim_point: Vector3,
		caster_forward: Vector3) -> void:
	_material.set_shader_parameter("fill_color", fill_color)
	_material.set_shader_parameter("ring_color", ring_color)
	_material.set_shader_parameter("ring_width", ring_width)
	var margin: float = ring_width + 0.1
	var y: float = aim_point.y + height_offset
	
	match skill.area_shape:
		ActiveSkillData.AreaShape.CIRCLE:
			_material.set_shader_parameter("shape_id", 0)
			_material.set_shader_parameter("radius", skill.area_radius)
			_plane.size = Vector2.ONE * (skill.area_radius + margin) * 2.0
			_mesh_instance.position = Vector3.ZERO
			global_position = Vector3(aim_point.x, y, aim_point.z)
			global_rotation = Vector3.ZERO
		ActiveSkillData.AreaShape.CONE:
			_material.set_shader_parameter("shape_id", 1)
			_material.set_shader_parameter("length_m", skill.area_length)
			_material.set_shader_parameter("half_angle", deg_to_rad(skill.area_angle * 0.5))
			_plane.size = Vector2.ONE * (skill.area_length + margin) * 2.0
			_mesh_instance.position = Vector3.ZERO
			_place_from_caster(caster_position, aim_point, caster_forward, y)
		ActiveSkillData.AreaShape.RECTANGLE:
			_material.set_shader_parameter("shape_id", 2)
			_material.set_shader_parameter("length_m", skill.area_length)
			_material.set_shader_parameter("width", skill.area_width)
			_plane.size = Vector2(skill.area_width + margin * 2.0, skill.area_length + margin * 2.0)
			# The rectangle starts at the caster and reaches forward (-Z).
			_mesh_instance.position = Vector3(0.0, 0.0, -skill.area_length * 0.5)
			_place_from_caster(caster_position, aim_point, caster_forward, y)

# Cones and rectangles start at the caster and point toward the aimed point.
func _place_from_caster(caster_position: Vector3, aim_point: Vector3,
		caster_forward: Vector3, y: float) -> void:
	var direction := SkillTargeting.area_direction(caster_position, aim_point, caster_forward)
	global_position = Vector3(caster_position.x, y, caster_position.z)
	# Turns local -Z toward `direction`.
	global_rotation = Vector3(0.0, atan2(-direction.x, -direction.y), 0.0)
