class_name WeaponRangePreview
extends Node3D
## Shows on the ground where each weapon of a unit can hit, in a color per slot. An area leaves out
## what is too close for the weapon (see Min Range in ItemData), and the one of a gun is the arc it can
## turn in. Like the range of a skill, an enemy is close enough when its body touches the outer edge.
##
## The battle level creates one for the selected unit, so nothing is added to scenes.

const SHADER_CODE: String = """
shader_type spatial;
render_mode unshaded, cull_disabled;

uniform float inner_radius = 0.0; // meters
uniform float outer_radius = 3.0; // meters
uniform float middle_angle = 0.0; // of the arc, in radians from the front (+Z), left is positive
uniform float half_angle = 3.15;  // PI or more = all the way around
uniform float ring_width = 0.08;  // meters
uniform vec4 color : source_color = vec4(1.0);
uniform float fill_alpha = 0.06;

varying vec2 local_xz;

void vertex() {
	local_xz = VERTEX.xz;
}

void fragment() {
	// Distance to the edge of the area: negative inside, positive outside.
	float r = length(local_xz);
	float sd = r - outer_radius;
	if (inner_radius > 0.0) {
		sd = max(sd, inner_radius - r);
	}
	if (half_angle < PI) {
		float angle = mod(atan(local_xz.x, local_xz.y) - middle_angle + PI, TAU) - PI;
		sd = max(sd, r * sin(clamp(abs(angle) - half_angle, -PI * 0.5, PI * 0.5)));
	}
	float aa = fwidth(r) * 1.5;
	if (sd > aa) {
		discard;
	}
	float ring = smoothstep(-ring_width - aa, -ring_width, sd);
	float edge_fade = 1.0 - smoothstep(-aa, aa, sd);
	ALBEDO = color.rgb;
	ALPHA = mix(fill_alpha, color.a, ring) * edge_fade;
}
"""

## The color of the weapons of each slot.
const COLORS: Dictionary[ItemData.Slot, Color] = {
	ItemData.Slot.MELEE: Color(1.0, 0.5, 0.25, 0.8),
	ItemData.Slot.GUN: Color(0.95, 0.95, 1.0, 0.8),
	ItemData.Slot.ARTILLERY: Color(0.75, 0.45, 1.0, 0.8),
}
## How far above the ground the areas float, in meters.
const HEIGHT_OFFSET: float = 0.05
## Space around an area for its soft edge, in meters.
const MARGIN: float = 0.25

static var _shader: Shader

var _unit: BaseUnit


func _init() -> void:
	# It is placed every rendered frame, where the unit is drawn.
	physics_interpolation_mode = PHYSICS_INTERPOLATION_MODE_OFF
	if _shader == null:
		_shader = Shader.new()
		_shader.code = SHADER_CODE


## Shows the weapons of `unit`, or nothing when it is null. Call it every frame, because the unit
## can walk and turn.
func show_unit(unit: BaseUnit) -> void:
	visible = unit != null
	if unit == null:
		return
	if unit != _unit:
		_unit = unit
		_make_areas()
	var unit_transform := unit.get_global_transform_interpolated()
	var center := unit_transform.origin
	center.y = unit.get_ground_height(center) + HEIGHT_OFFSET
	global_position = center
	global_rotation = Vector3(0.0, unit_transform.basis.get_euler().y, 0.0)


# One flat mesh per weapon. The guns on both sides of a unit are two weapons.
func _make_areas() -> void:
	for child in get_children():
		child.queue_free()
	for weapon in _unit.weapons:
		var item := weapon.item
		var body := _unit.get_body_radius()
		var outer := item.max_range + body
		var arc := weapon.get_arc()
		var material := ShaderMaterial.new()
		material.shader = _shader
		material.set_shader_parameter("inner_radius", item.min_range + body if item.min_range > 0.0 else 0.0)
		material.set_shader_parameter("outer_radius", outer)
		material.set_shader_parameter("middle_angle", (arc.x + arc.y) / 2.0)
		material.set_shader_parameter("half_angle", (arc.y - arc.x) / 2.0)
		material.set_shader_parameter("color", COLORS[item.slot])
		var plane := PlaneMesh.new()
		plane.size = Vector2.ONE * (outer + MARGIN) * 2.0
		var area := MeshInstance3D.new()
		area.mesh = plane
		area.material_override = material
		area.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(area)
