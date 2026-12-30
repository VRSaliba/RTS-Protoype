extends BaseUnit
class_name PlayerUnit

## What the player is currently ordering this unit to do.
enum ActionSelected {NONE, ATTACK, SKILL}

## Color of the circle on the ground where the unit is going. It shows while the unit is
## selected, until it gets there or does something else.
@export var move_marker_color: Color = Color(0.2, 0.9, 0.3, 0.95)
## Radius of that circle, in meters.
@export var move_marker_radius: float = 0.35

@onready var confirmed_mesh: MeshInstance3D = $"Confirmed Mesh"

var combat_action_selected: ActionSelected

var _move_marker: SkillAreaPreview

## Whether the player's units attack and use their skills by themselves, like AI units. It
## is one switch for the whole team: the Auto button.
static var auto_mode: bool = false

func _ready() -> void:
	# PlayerUnit is always the human's team. Set it before super() so the base
	# class registers the unit in the right team group.
	team = Teams.Id.PLAYER
	super()
	_move_marker = SkillAreaPreview.new()
	_move_marker.ring_color = move_marker_color
	# The same color, but as see-through as the other circles.
	_move_marker.fill_color = Color(move_marker_color, _move_marker.fill_color.a)
	add_child(_move_marker)

func _process(_delta: float) -> void:
	_move_marker.visible = selected and current_state == UnitState.MOVING and move_target != Vector3.ZERO
	# Also on Auto, when the unit decides by itself where it goes.
	if _move_marker.visible:
		_move_marker.update_circle(get_ground_below(move_target), move_marker_radius)

# Also fit the confirmed ring to the model's size.
func _fit_to_model(model: UnitModel) -> void:
	super(model)
	_fit_ring(confirmed_mesh, model)

func set_manual_move_target(ray: Dictionary) -> void:
	if ray:
		var route := get_route_to(ray["position"])
		# As close as the unit can get, for example on the shore when the player clicked on water.
		walk_to(route[-1] if route else ray["position"])

func _acts_by_itself() -> bool:
	return auto_mode

func reset_combat_action_selected() -> void:
	combat_action_selected = ActionSelected.NONE
