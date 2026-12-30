@tool
class_name TerrainArea
extends Path3D
## A part of a level with a special kind of terrain, inside a closed outline that is drawn in the editor
## like any other Path3D (only seen from above: the height of its points does not matter). The base of
## WaterArea and MudArea. Every kind is its own script.
##
## Add one with its scene (water_area.tscn, mud_area.tscn) and move its points. It works on any kind
## of ground, and nothing has to be baked again.

const GROUP: StringName = &"terrain_areas"
## The most corners an outline can have. The shaders have room for this many (terrain_outline.gdshaderinc).
const MAX_CORNERS: int = 64
## How far a curved outline may be from the drawn one, in degrees. Doubled until there are few enough corners.
const CURVE_TOLERANCE: float = 4.0

var _outline: PackedVector2Array
# A rectangle around the outline, to rule out most points quickly.
var _bounds: Rect2
var _material: ShaderMaterial = ShaderMaterial.new()


func _ready() -> void:
	add_to_group(GROUP)
	# It never moves, but physics interpolation would ask for its transform every frame.
	physics_interpolation_mode = PHYSICS_INTERPOLATION_MODE_OFF
	_update_outline()
	if Engine.is_editor_hint():
		curve_changed.connect(_update_outline)


## The corners of the outline from above (x and z), seen from this node.
func get_outline() -> PackedVector2Array:
	return _outline


## Whether a point is inside. Its height does not matter.
func has_point(point: Vector3) -> bool:
	var local := to_local(point)
	var flat := Vector2(local.x, local.z)
	return _bounds.has_point(flat) and Geometry2D.is_point_in_polygon(flat, _outline)


## The effect that is on `unit` for as long as it is here (see BaseUnit), or null. It must not have a
## duration.
func get_effect(_unit: BaseUnit) -> SkillEffect:
	return null


# Makes everything that has the shape of the area. The outline has at least three corners.
func _build() -> void:
	pass


func _update_outline() -> void:
	_outline = _get_corners()
	_bounds = Rect2()
	if _outline.size() < 3:
		return
	_bounds = Rect2(_outline[0], Vector2.ZERO)
	for corner in _outline:
		_bounds = _bounds.expand(corner)
	_material.set_shader_parameter("corners", _outline)
	_material.set_shader_parameter("corner_count", _outline.size())
	_build()


func _get_corners() -> PackedVector2Array:
	var corners: PackedVector2Array
	if curve == null:
		return corners
	var tolerance := CURVE_TOLERANCE
	while tolerance < 180.0:
		corners.clear()
		for point in curve.tessellate(5, tolerance):
			var corner := Vector2(point.x, point.z)
			if corners.is_empty() or not corner.is_equal_approx(corners[-1]):
				corners.append(corner)
		if corners.size() > 1 and corners[0].is_equal_approx(corners[-1]):
			corners.remove_at(corners.size() - 1)
		if corners.size() <= MAX_CORNERS:
			return corners
		tolerance *= 2.0
	push_warning("The outline of '%s' has too many points (%d at most)." % [name, MAX_CORNERS])
	return corners.slice(0, MAX_CORNERS)
