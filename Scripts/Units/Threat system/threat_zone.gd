class_name ThreatZone
extends MeshInstance3D
## A flat "danger zone" disc on the ground showing the threat radius of an
## AIUnit: how close a foreign unit can get before the unit's team reacts.
## AIUnit creates one for itself, so there is nothing to add to the unit scenes.
##
## All zones are shown or hidden together with:
##     ThreatZone.set_zones_visible(get_tree(), true)
## (the battle level does this when the "toggle_threat_zones" input is pressed).
##
## Look: a faint fill (the same color as the warning icon) with a brighter ring
## along the edge. The ring color depends on the team (see AIUnit).

const SHADER_CODE: String = """
shader_type spatial;
render_mode unshaded, cull_disabled;

uniform vec4 fill_color : source_color = vec4(1.0, 0.8, 0.1, 0.15);
uniform vec4 ring_color : source_color = vec4(1.0, 0.3, 0.2, 0.9);
uniform float radius = 8.0;      // meters
uniform float ring_width = 0.15; // meters

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float d = length(p); // 0 in the center, 1 on the edge
	if (d > 1.0) {
		discard;
	}
	float aa = fwidth(d) * 1.5;
	float ring_inner = 1.0 - ring_width / max(radius, 0.001);
	float ring = smoothstep(ring_inner - aa, ring_inner, d);
	float edge_fade = 1.0 - smoothstep(1.0 - aa, 1.0, d);
	vec4 c = mix(fill_color, ring_color, ring);
	ALBEDO = c.rgb;
	ALPHA = c.a * edge_fade;
}
"""

## Whether the zones are currently switched on (shared by all of them).
static var zones_visible: bool = false
static var _shader: Shader

const REFRESH_INTERVAL: float = 0.25

var _unit: Node3D
var _should_show: Callable
var _get_radius: Callable
var _material: ShaderMaterial
var _get_height_offset: Callable
var _refresh_timer: float = 0.0

## Shows or hides every threat zone in the battle.
static func set_zones_visible(tree: SceneTree, value: bool) -> void:
	zones_visible = value
	tree.call_group("threat_zones", "refresh")

## Must be called before the zone is added to the scene tree.
## `unit` is the node the zone follows. `should_show` returns whether the zone
## should be drawn right now, `get_radius` returns its radius in meters and
## `get_height_offset` how far above the unit's origin the disc floats. They are
## read all the time, so changes made while the game runs take effect at once.
## (Callables are used so this script does not depend on AIUnit.)
func setup(unit: Node3D, should_show: Callable, get_radius: Callable, ring_color: Color,
		fill_color: Color, ring_width: float, get_height_offset: Callable) -> void:
	_unit = unit
	_should_show = should_show
	_get_radius = get_radius
	_get_height_offset = get_height_offset
	if _shader == null:
		_shader = Shader.new()
		_shader.code = SHADER_CODE
	_material = ShaderMaterial.new()
	_material.shader = _shader
	_material.set_shader_parameter("ring_color", ring_color)
	_material.set_shader_parameter("fill_color", fill_color)
	_material.set_shader_parameter("ring_width", ring_width)
	var plane := PlaneMesh.new()
	plane.size = Vector2(2.0, 2.0) # scaled to the radius in refresh()
	mesh = plane
	material_override = _material
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# Ignore the unit's own rotation and scale: the zone only follows its position.
	top_level = true
	# It is placed every rendered frame, on the spot where its unit is drawn, so physics
	# interpolation must not smooth it again.
	physics_interpolation_mode = PHYSICS_INTERPOLATION_MODE_OFF
	visible = false

func _ready() -> void:
	add_to_group("threat_zones")
	refresh()

func _process(delta: float) -> void:
	if not zones_visible:
		return
	_refresh_timer -= delta
	if _refresh_timer <= 0.0:
		refresh()
	if visible and is_instance_valid(_unit):
		global_position = _unit.get_global_transform_interpolated().origin + Vector3(0.0, _offset(), 0.0)

## Re-checks whether this zone should be shown, and updates its size.
func refresh() -> void:
	_refresh_timer = REFRESH_INTERVAL
	var should_show: bool = zones_visible \
			and is_instance_valid(_unit) \
			and bool(_should_show.call())
	visible = should_show
	if not should_show:
		return
	var radius := maxf(float(_get_radius.call()), 0.01)
	scale = Vector3(radius, 1.0, radius)
	_material.set_shader_parameter("radius", radius)
	global_position = _unit.get_global_transform_interpolated().origin + Vector3(0.0, _offset(), 0.0)

func _offset() -> float:
	return float(_get_height_offset.call())
