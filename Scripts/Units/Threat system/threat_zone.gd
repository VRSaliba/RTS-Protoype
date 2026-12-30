class_name ThreatZone
extends GroundShape
## A "danger zone" disc on the ground showing the threat radius of an
## AIUnit: how close a foreign unit can get before the unit's team reacts.
## AIUnit creates one for itself, so there is nothing to add to the unit scenes.
##
## All zones are shown or hidden together with:
##     ThreatZone.set_zones_visible(get_tree(), true)
## (the battle level does this when the "toggle_threat_zones" input is pressed).
##
## Look: a faint fill (the same color as the warning icon) with a brighter ring
## along the edge. The ring color depends on the team (see AIUnit).

## Whether the zones are currently switched on (shared by all of them).
static var zones_visible: bool = false

const REFRESH_INTERVAL: float = 0.25

var _unit: Node3D
var _should_show: Callable
var _get_radius: Callable
var _refresh_timer: float = 0.0

## Shows or hides every threat zone in the battle.
static func set_zones_visible(tree: SceneTree, value: bool) -> void:
	zones_visible = value
	tree.call_group("threat_zones", "refresh")

## Must be called before the zone is added to the scene tree.
## `unit` is the node the zone follows. `should_show` returns whether the zone
## should be drawn right now, and `get_radius` returns its radius in meters. They are
## read all the time, so changes made while the game runs take effect at once.
## (Callables are used so this script does not depend on AIUnit.)
func setup(unit: Node3D, should_show: Callable, get_radius: Callable, ring_color: Color,
		fill_color: Color, ring_width: float) -> void:
	_unit = unit
	_should_show = should_show
	_get_radius = get_radius
	set_look(fill_color, ring_color, ring_width)
	# Ignore the unit's own rotation and scale: the zone only follows its position.
	top_level = true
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
		global_position = _unit.get_global_transform_interpolated().origin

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
	set_circle(radius)
	global_position = _unit.get_global_transform_interpolated().origin
