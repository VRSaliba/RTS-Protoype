extends BaseUnit
class_name PlayerUnit

## What the player is currently ordering this unit to do.
enum ActionSelected {NONE, MOVE, ATTACK, SKILL}

@onready var confirmed_mesh: MeshInstance3D = $"Confirmed Mesh"

var combat_action_selected: ActionSelected

## Whether the player's units attack and use their skills by themselves, like AI units. It
## is one switch for the whole team: the Auto button.
static var auto_mode: bool = false

func _ready() -> void:
	# PlayerUnit is always the human's team. Set it before super() so the base
	# class registers the unit in the right team group.
	team = Teams.Id.PLAYER
	super()

# Also fit the confirmed ring to the model's size.
func _fit_to_model(model: UnitModel) -> void:
	super(model)
	_fit_ring(confirmed_mesh, model)

func _mouse_screen_to_world(camera: Camera3D, ray_collision_mask: int = 0xFFFFFFFF) -> Dictionary:
	var mouse_position := camera.get_viewport().get_mouse_position()
	var ray_origin := camera.project_ray_origin(mouse_position)
	var ray_end := ray_origin + camera.project_ray_normal(mouse_position) * 100
	var query := PhysicsRayQueryParameters3D.create(ray_origin, ray_end, ray_collision_mask)
	return camera.get_world_3d().direct_space_state.intersect_ray(query)

func set_manual_move_target(ray: Dictionary) -> void:
	if ray:
		if attack_hit_pending:
			_interrupt_swing()
		nav_agent.target_position = ray["position"]
		move_target = nav_agent.target_position
		_reset_stuck_check()
		clear_attack_target()
		change_state(UnitState.MOVING)

func _acts_by_itself() -> bool:
	return auto_mode

func reset_combat_action_selected() -> void:
	combat_action_selected = ActionSelected.NONE
