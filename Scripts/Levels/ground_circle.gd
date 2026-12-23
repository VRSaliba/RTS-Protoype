@tool
class_name GroundCircle
extends MeshInstance3D
## A flat see-through circle on the ground, for places in a level: a BattleZone, or where
## reinforcements will appear.

## How high above the ground the circle is drawn, in meters. A little lower than the skill
## previews, so those stay visible over it.
const HEIGHT_OFFSET: float = 0.04
const RING_WIDTH: float = 0.2
const FILL_ALPHA: float = 0.15

var _plane: PlaneMesh = PlaneMesh.new()
var _material: ShaderMaterial = ShaderMaterial.new()

func _init() -> void:
	# The same flat circle that shows the area of a skill.
	_material.shader = Shader.new()
	_material.shader.code = SkillAreaPreview.SHADER_CODE
	# Drawn before the other see-through circles, so they show on top of it.
	_material.render_priority = -1
	_material.set_shader_parameter("ring_width", RING_WIDTH)
	mesh = _plane
	material_override = _material
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	position.y = HEIGHT_OFFSET

func set_radius(radius: float) -> void:
	_plane.size = Vector2.ONE * (radius + 0.1) * 2.0
	_material.set_shader_parameter("radius", radius)

func set_color(color: Color) -> void:
	_material.set_shader_parameter("ring_color", color)
	_material.set_shader_parameter("fill_color", Color(color, FILL_ALPHA))
