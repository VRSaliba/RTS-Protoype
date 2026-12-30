@tool
class_name MudArea
extends TerrainArea
## Mud that slows ground units down while they walk in it. Flying units do not touch it. It is painted on
## the ground below and above this node, whatever its shape.

const SHADER: Shader = preload("uid://c1iktlg8xtlwx")
## How far up and down from this node it is painted, in meters.
const PAINT_HEIGHT: float = 3.0
## What is on ground units while they are in it: the slow, and how it shows.
const EFFECT: StatEffect = preload("uid://bkpneh03ebrs8")

@export var mud_color: Color = Color(0.27, 0.165, 0.09):
	set(value):
		mud_color = value
		_material.set_shader_parameter("mud_color", value)

var _painter: MeshInstance3D = MeshInstance3D.new()
var _box: BoxMesh = BoxMesh.new()


func _init() -> void:
	_material.shader = SHADER
	_material.set_shader_parameter("mud_color", mud_color)
	# Under the circles and other shapes on the ground.
	_material.render_priority = -2
	_painter.mesh = _box
	_painter.material_override = _material
	_painter.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_painter, false, INTERNAL_MODE_BACK)


func get_effect(unit: BaseUnit) -> SkillEffect:
	return null if unit.is_flying() else EFFECT


# The shader only paints what is inside the box.
func _build() -> void:
	var center := _bounds.get_center()
	_box.size = Vector3(_bounds.size.x, PAINT_HEIGHT * 2.0, _bounds.size.y)
	_painter.position = Vector3(center.x, 0.0, center.y)
	_material.set_shader_parameter("box_center", center)
