@tool
class_name WaterArea
extends TerrainArea
## Water that only flying units can cross. Its surface is at the height of this node: put it level with
## the ground around it, or a little higher, or lower when the ground slopes down to it. Flying units
## cannot get over a steep bank.
##
## Ground units walk around it, because TerrainNavigation leaves it out of their walkable ground. For
## flying units, the surface is like any other ground.

const GROUP_WATER: StringName = &"water_areas"
const SHADER: Shader = preload("uid://b2lg0r5od1vcx")
## How far the solid part goes down from the surface, in meters.
const DEPTH: float = 2.0

@export var deep_color: Color = Color(0.03, 0.2, 0.32):
	set(value):
		deep_color = value
		_material.set_shader_parameter("deep_color", value)
@export var shallow_color: Color = Color(0.12, 0.45, 0.5):
	set(value):
		shallow_color = value
		_material.set_shader_parameter("shallow_color", value)

var _surface: MeshInstance3D = MeshInstance3D.new()
var _collision: CollisionPolygon3D = CollisionPolygon3D.new()
var _paused: bool = false
# Seconds the water has moved. It stands still during the pause.
var _age: float = 0.0


func _init() -> void:
	_material.shader = SHADER
	_material.set_shader_parameter("deep_color", deep_color)
	_material.set_shader_parameter("shallow_color", shallow_color)
	_surface.material_override = _material
	_surface.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_surface, false, INTERNAL_MODE_BACK)
	# Flying units stand on it, and it is ground for everything that looks for the ground.
	var body := StaticBody3D.new()
	body.collision_layer = BaseUnit.TERRAIN_LAYER
	body.collision_mask = 0
	_collision.depth = DEPTH
	# It is drawn standing up, so this lays it down with its top at the surface.
	_collision.rotation_degrees.x = 90.0
	_collision.position.y = -DEPTH / 2.0
	body.add_child(_collision)
	add_child(body, false, INTERNAL_MODE_BACK)


func _ready() -> void:
	add_to_group(GROUP_WATER)
	super()


func _process(delta: float) -> void:
	if not _paused:
		_age += delta
		_material.set_shader_parameter("age", _age)


## The level stops the water during the pause.
func set_paused(value: bool) -> void:
	_paused = value


## The triangles of the surface, seen from this node.
func get_surface() -> PackedVector3Array:
	var triangles: PackedVector3Array
	for index in Geometry2D.triangulate_polygon(_outline):
		triangles.append(Vector3(_outline[index].x, 0.0, _outline[index].y))
	return triangles


func _build() -> void:
	_collision.polygon = _outline
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	tool.set_normal(Vector3.UP)
	for corner in get_surface():
		tool.add_vertex(corner)
	_surface.mesh = tool.commit()
