extends Node3D
class_name BaseBattleLevel
 
const BATTLE_UI = preload("uid://tx46vr0ac1ho")
const ActionSelectedEnum = preload("uid://nf7pc7tlapya")

@onready var turn_timer: Timer = $Timer
var turn_duration: float = 5.0

@onready var player_units_node: Node = $"Player Units"
@onready var enemy_units_node: Node = $"Enemy Units"

@onready var camera_origin: Node3D = $"Camera Position"

@onready var tween_node: Tween

## Units of the Player team: the only ones the human can control.
var player_units_array: UnitArray = UnitArray.new([], 0)
## Units the player can pick as an attack target: every living unit whose team is
## not allied with the player's (so hostile AND neutral ones). Hitting a neutral
## on purpose is how the player provokes it.
var target_units_array: UnitArray = UnitArray.new([], 0)

## Scene-tree group holding every living unit of the player's team.
var player_group: StringName = Teams.group_name(Teams.Id.PLAYER)

var selected_target_unit: BaseUnit
var selected_player_unit: PlayerUnit
var camera_can_follow_unit: bool = false

var game_paused: bool = false

var battle_ui: Node

var total_time_spent: float = 0

func _ready() -> void:
	# Autoloads survive scene changes, so start every battle with clean relations.
	Diplomacy.reset()
	
	# make camera not copy the unit array, make it know which one it is looking at, but do not copy it!
	#print("fazer ataques")
	#print("fazer habilidades")
	battle_ui = BATTLE_UI.instantiate()
	add_child(battle_ui)
	
	GlobalSignals.camera_moved.connect(release_camera)
	
	GlobalSignals.move_button_pressed.connect(move_button_signal_emitted)
	GlobalSignals.attack_button_pressed.connect(attack_button_signal_emitted)
	GlobalSignals.skill_button_pressed.connect(skill_button_signal_emitted)
	GlobalSignals.confirm_target_pressed.connect(confirm_target_signal_emitted)
	GlobalSignals.unit_died.connect(on_unit_died)
	
	update_player_units_array()
	update_target_units_array()
	update_camera_unit_array(player_units_array)
	
	selected_player_unit = player_units_array.array[player_units_array.position]
	selected_player_unit.set_selected_true()
	
	move_camera_to_unit(selected_player_unit)
	
	pause_game()

func _process(delta: float) -> void:
	if not game_paused:
		total_time_spent += delta
		battle_ui.update_time_label(format_time(total_time_spent))
	
	if camera_can_follow_unit and selected_player_unit:
		camera_origin.position = selected_player_unit.position
		camera_origin.move_target = selected_player_unit.position

func format_time(time: float) -> String:
	@warning_ignore("integer_division")
	var mins := int(time) / 60
	var secs := int(time) % 60
	var ms := int((time - int(time)) * 1000)
	return "%02d:%02d.%03d" % [mins, secs, ms]   

func pause_pressed() -> void:
	if game_paused:
		unpause_game()
	else:
		pause_game()

func pause_game() -> void:
	game_paused = true
	Diplomacy.paused = true
	get_tree().call_group("all_units", "pause")
	get_tree().call_group(player_group, "turn_started")
	battle_ui.show_buttons_container()
	battle_ui.update_pause_label("Paused")
	battle_ui.show_pause_label()

func unpause_game() -> void:
	game_paused = false
	Diplomacy.paused = false
	get_tree().call_group("all_units", "resume")
	get_tree().call_group(player_group, "turn_started")
	battle_ui.show_buttons_container()
	battle_ui.hide_pause_label()

func move_button_signal_emitted() -> void:
	if selected_player_unit:
		if selected_player_unit.combat_action_selected != ActionSelectedEnum.ActionSelected.MOVE:
			selected_player_unit.combat_action_selected = ActionSelectedEnum.ActionSelected.MOVE
		else:
			selected_player_unit.combat_action_selected = ActionSelectedEnum.ActionSelected.NONE

func attack_button_signal_emitted() -> void:
	if not selected_player_unit:
		select_new_player_unit(player_units_array.array[player_units_array.position])
	if selected_player_unit.combat_action_selected != ActionSelectedEnum.ActionSelected.ATTACK:
		# Rebuild and re-sort the list now, so "nearest to this unit" reflects
		# where the units are at this moment.
		update_target_units_array()
		if target_units_array.array.size() <= 0:
			return
		selected_player_unit.combat_action_selected = ActionSelectedEnum.ActionSelected.ATTACK
		swap_camera_unit_array(target_units_array)
		camera_origin.can_move = false
	else:
		selected_player_unit.combat_action_selected = ActionSelectedEnum.ActionSelected.NONE
		if is_instance_valid(selected_target_unit):
			selected_target_unit.set_selected_false()
		swap_camera_unit_array(player_units_array)
		camera_origin.can_move = true

func confirm_target_signal_emitted() -> void:
	if not selected_player_unit:
		return
	if target_units_array.array.size() <= 0 or not is_instance_valid(selected_target_unit):
		battle_ui.confirm_target_button.hide()
		battle_ui.reset_buttons_colors()
		return
	selected_player_unit.set_attack_target(selected_target_unit)
	selected_target_unit.set_selected_false()
	swap_camera_unit_array(player_units_array)
	selected_player_unit.reset_combat_action_selected()
	battle_ui.confirm_target_button.hide()
	battle_ui.reset_buttons_colors()

func skill_button_signal_emitted() -> void:
	if not selected_player_unit:
		return
	if selected_player_unit.combat_action_selected != ActionSelectedEnum.ActionSelected.SKILL:
		selected_player_unit.combat_action_selected = ActionSelectedEnum.ActionSelected.SKILL
	else:
		selected_player_unit.combat_action_selected = ActionSelectedEnum.ActionSelected.NONE

func on_unit_died(dead_unit: BaseUnit) -> void:
	# BaseUnit already took itself out of its team group the moment it died, so
	# the queries below no longer see it. The two old groups are only kept for
	# scripts that may still use them; delete these lines once nothing does.
	dead_unit.remove_from_group("player_units")
	dead_unit.remove_from_group("enemy_units")
	dead_unit.free_after_death()
	
	if dead_unit.team == Teams.Id.PLAYER:
		update_player_units_array()
		if camera_origin.current_unit_array == player_units_array:
			update_camera_unit_array(player_units_array)
	else:
		if camera_origin.current_unit_array == target_units_array:
			update_camera_unit_array(target_units_array)
		update_target_units_array()

func swap_camera_unit_array(new_unit_array: UnitArray) -> void:
	camera_origin.current_unit_array = new_unit_array
	move_camera_to_unit(camera_origin.current_unit_array.array[camera_origin.current_unit_array.position])

func update_player_units_array() -> void:
	player_units_array.array = get_tree().get_nodes_in_group(player_group)
	player_units_array.position = 0
	if player_units_array.array.size() > 0:
		move_camera_to_unit(player_units_array.array[player_units_array.position])

func update_target_units_array() -> void:
	var targets: Array[Node] = []
	for team: Teams.Id in Teams.Id.values():
		# Skips the player's own team and its allies.
		if Diplomacy.is_allied(Teams.Id.PLAYER, team):
			continue
		targets.append_array(get_tree().get_nodes_in_group(Teams.group_name(team)))
	_sort_targets(targets)
	target_units_array.array = targets
	target_units_array.position = 0
	# With no targets left, do not keep pointing at a dead (soon freed) unit.
	selected_target_unit = targets[0] if targets.size() > 0 else null

## Hostile units first, then the others (neutrals). Inside each group, nearest
## to the selected player unit first.
func _sort_targets(targets: Array[Node]) -> void:
	var origin := Vector3.ZERO
	if is_instance_valid(selected_player_unit):
		origin = selected_player_unit.global_position
	targets.sort_custom(func(a: Node, b: Node) -> bool:
		var unit_a := a as BaseUnit
		var unit_b := b as BaseUnit
		var hostile_a := Diplomacy.is_hostile(Teams.Id.PLAYER, unit_a.team)
		var hostile_b := Diplomacy.is_hostile(Teams.Id.PLAYER, unit_b.team)
		if hostile_a != hostile_b:
			return hostile_a
		return _flat_distance_squared(origin, unit_a) < _flat_distance_squared(origin, unit_b))

func _flat_distance_squared(origin: Vector3, unit: BaseUnit) -> float:
	var offset := unit.global_position - origin
	offset.y = 0.0
	return offset.length_squared()

func release_camera() -> void:
	camera_can_follow_unit = false

func _input(event: InputEvent) -> void:
	if event.is_action_pressed("pause_unpause"):
		pause_pressed()
	
	if event.is_action_pressed("next unit"):
		if camera_origin.current_unit_array.position + 1 <= camera_origin.current_unit_array.array.size() - 1:
			camera_origin.current_unit_array.position += 1
		else:
			camera_origin.current_unit_array.position = 0
		move_camera_to_next_unit_in_array()
		if camera_origin.current_unit_array == player_units_array:
			get_tree().call_group(player_group, "reset_combat_action_selected")
			if selected_player_unit:
				selected_player_unit.reset_combat_action_selected()
			battle_ui.reset_buttons_colors()
		
	if event.is_action_pressed("previous unit"):
		if camera_origin.current_unit_array.position - 1 >= 0:
			camera_origin.current_unit_array.position -= 1
		else:
			camera_origin.current_unit_array.position = camera_origin.current_unit_array.array.size() - 1
		move_camera_to_previous_unit_in_array()
		if camera_origin.current_unit_array == player_units_array:
			get_tree().call_group(player_group, "reset_combat_action_selected")
			if selected_player_unit:
				selected_player_unit.reset_combat_action_selected()
			battle_ui.reset_buttons_colors()
		
	if event.is_action_pressed("camera_follow_unit"):
		move_camera_to_unit(selected_player_unit)

func _unhandled_input(event: InputEvent) -> void:
	if selected_player_unit:
		if event.is_action_pressed("left click") and selected_player_unit.selected:
			match selected_player_unit.combat_action_selected:
				# No action/inspection
				ActionSelectedEnum.ActionSelected.NONE: pass
				# Move
				ActionSelectedEnum.ActionSelected.MOVE: 
					var ray := selected_player_unit._mouse_screen_to_world(camera_origin.camera, 1)
					selected_player_unit.set_manual_move_target(ray)
					
				# Attack
				#ActionSelectedEnum.ActionSelected.ATTACK: print("attack")
				
				# Skill
				ActionSelectedEnum.ActionSelected.SKILL: print("skill")
		
		if event.is_action_pressed("right click") and selected_player_unit.selected and selected_player_unit.paused and selected_player_unit.combat_action_selected != 0:
			GlobalSignals.cancel_action_pressed.emit()
			battle_ui.reset_buttons_colors()
			battle_ui.confirm_target_button.hide()
			if selected_player_unit:
				selected_player_unit.reset_combat_action_selected()
			if is_instance_valid(selected_target_unit):
				selected_target_unit.set_selected_false()
			swap_camera_unit_array(player_units_array)

func select_new_target_unit(new_selected_target_unit: BaseUnit) -> void:
	if is_instance_valid(selected_target_unit):
		selected_target_unit.set_selected_false()
	selected_target_unit = new_selected_target_unit
	selected_target_unit.set_selected_true()

func select_new_player_unit(new_selected_player_unit: PlayerUnit) -> void:
	if selected_player_unit:
		selected_player_unit.set_selected_false()
	camera_can_follow_unit = false
	selected_player_unit = new_selected_player_unit
	selected_player_unit.set_selected_true()

func update_camera_unit_array(new_unit_array: UnitArray) -> void:
	camera_origin.current_unit_array = new_unit_array
	camera_origin.current_unit_array.position = 0

func move_camera_to_next_unit_in_array() -> void:
	if camera_origin.current_unit_array.array.size() <= 0:
		return
	move_camera_to_unit(camera_origin.current_unit_array.array[camera_origin.current_unit_array.position])
	if camera_origin.current_unit_array == player_units_array:
		select_new_player_unit(camera_origin.current_unit_array.array[camera_origin.current_unit_array.position])
	elif camera_origin.current_unit_array == target_units_array:
		select_new_target_unit(camera_origin.current_unit_array.array[camera_origin.current_unit_array.position])

func move_camera_to_previous_unit_in_array() -> void:
	if camera_origin.current_unit_array.array.size() <= 0:
		return
	move_camera_to_unit(camera_origin.current_unit_array.array[camera_origin.current_unit_array.position])
	if camera_origin.current_unit_array == player_units_array:
		select_new_player_unit(camera_origin.current_unit_array.array[camera_origin.current_unit_array.position])
	elif camera_origin.current_unit_array == target_units_array:
		select_new_target_unit(camera_origin.current_unit_array.array[camera_origin.current_unit_array.position])

func move_camera_to_unit(unit: BaseUnit) -> void:
	if camera_origin.current_unit_array == target_units_array:
		camera_can_follow_unit = false
	
	if tween_node:
		tween_node.kill()
	
	# Create a new tween
	var tween := create_tween()
	# Animate the 'position' property to the target over 0.4 seconds
	#camera_position.position = char_1.position
	
	tween.tween_property(camera_origin, "position", Vector3(unit.position.x, camera_origin.position.y, unit.position.z), 0.4)
	camera_origin.move_target = Vector3(unit.position.x, camera_origin.position.y, unit.position.z)
	await tween.finished
	
	if camera_origin.current_unit_array == player_units_array:
		camera_can_follow_unit = true
