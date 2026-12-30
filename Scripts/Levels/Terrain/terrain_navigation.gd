class_name TerrainNavigation
extends RefCounted
## Makes the walkable ground of a level with water. It bakes the navigation mesh of every region twice
## when the level starts: without the water for ground units, which keep using the normal navigation
## map of the level, and with it for flying units, which get a map of their own. The level makes one, and
## only in levels with a WaterArea: in the others, all units use the baked navigation mesh.

## How far above and below its surface water keeps ground units out, in meters.
const WATER_REACH: float = 3.0

var _flying_map: RID
var _regions: Array[RID] = []


func _init(level: Node3D) -> void:
	var waters := level.get_tree().get_nodes_in_group(WaterArea.GROUP_WATER)
	_flying_map = NavigationServer3D.map_create()
	# From the project settings, because the map of the level does not have them yet in the first frame.
	NavigationServer3D.map_set_cell_size(_flying_map, ProjectSettings.get_setting("navigation/3d/default_cell_size"))
	NavigationServer3D.map_set_cell_height(_flying_map, ProjectSettings.get_setting("navigation/3d/default_cell_height"))
	NavigationServer3D.map_set_active(_flying_map, true)
	for region: NavigationRegion3D in level.find_children("*", "NavigationRegion3D", true, false):
		var ground := _get_ground(region)
		for water: WaterArea in waters:
			ground.add_faces(water.get_surface(), region.global_transform.affine_inverse() * water.global_transform)
		var flying_region := NavigationServer3D.region_create()
		NavigationServer3D.region_set_map(flying_region, _flying_map)
		NavigationServer3D.region_set_transform(flying_region, region.global_transform)
		NavigationServer3D.region_set_navigation_mesh(flying_region, _bake(region, ground))
		_regions.append(flying_region)
		# For ground units, the outlines cut the water out again.
		for water: WaterArea in waters:
			_cut_out(water, region, ground)
		region.navigation_mesh = _bake(region, ground)


## Gives a flying unit its own map. Ground units need nothing.
func add_unit(unit: BaseUnit) -> void:
	if unit.is_flying():
		unit.use_navigation_map(_flying_map)


## The server keeps them until they are freed, so the level calls this when it leaves.
func free_maps() -> void:
	for region in _regions:
		NavigationServer3D.free_rid(region)
	NavigationServer3D.free_rid(_flying_map)


# What the walkable ground of `region` is made of. Only what units collide with, because reading the
# models while the game runs is slow.
func _get_ground(region: NavigationRegion3D) -> NavigationMeshSourceGeometryData3D:
	var ground := NavigationMeshSourceGeometryData3D.new()
	var settings: NavigationMesh = region.navigation_mesh.duplicate()
	settings.geometry_parsed_geometry_type = NavigationMesh.PARSED_GEOMETRY_STATIC_COLLIDERS
	NavigationServer3D.parse_source_geometry_data(settings, ground, region)
	# Terrain3D does not add itself.
	var bounds := settings.filter_baking_aabb
	bounds.position += settings.filter_baking_aabb_offset
	for terrain: Node3D in region.find_children("*", "Terrain3D", true, false):
		var faces: PackedVector3Array = terrain.generate_nav_mesh_source_geometry(region.global_transform * bounds, false)
		ground.add_faces(faces, region.global_transform.affine_inverse())
	return ground


func _cut_out(water: WaterArea, region: NavigationRegion3D, ground: NavigationMeshSourceGeometryData3D) -> void:
	var to_region := region.global_transform.affine_inverse() * water.global_transform
	var corners: PackedVector3Array
	for corner in water.get_outline():
		corners.append(to_region * Vector3(corner.x, 0.0, corner.y))
	ground.add_projected_obstruction(corners, to_region.origin.y - WATER_REACH, WATER_REACH * 2.0, false)


# A navigation mesh with the settings of the region's own one.
func _bake(region: NavigationRegion3D, ground: NavigationMeshSourceGeometryData3D) -> NavigationMesh:
	var navigation_mesh: NavigationMesh = region.navigation_mesh.duplicate()
	NavigationServer3D.bake_from_source_geometry_data(navigation_mesh, ground)
	return navigation_mesh
