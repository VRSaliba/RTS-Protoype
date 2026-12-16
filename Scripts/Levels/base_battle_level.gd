extends Node3D
class_name BaseBattleLevel

const BATTLE_UI = preload("uid://tx46vr0ac1ho")

@onready var camera_origin: Node3D = $"Camera Position"

## Units of the Player team: the only ones the human can control.
var player_units_array: UnitArray = UnitArray.new([], 0)
## Units the player can pick as an attack target: every living unit whose team is
## not allied with the player's (so hostile AND neutral ones). Hitting a neutral
## on purpose is how the player provokes it.
var target_units_array: UnitArray = UnitArray.new([], 0)

## Scene-tree group holding every living unit of the player's team.
var player_group: StringName = Teams.group_name(Teams.Id.PLAYER)

var selected_target_unit: BaseUnit

## Master switch for threat detection: units reacting to others standing too close,
## and the threat zones shown with the toggle key. It is applied to Diplomacy when
## the battle starts (keep it on to play with the neutral threat behavior).
@export var threat_detection_enabled: bool = true
## Prints a message to the Output panel when the Skill button is used or why it did
## nothing (no skill, cooldown, not enough mana, no targets...).
@export var print_skill_messages: bool = true

## Which kind of unit the target list holds while the player chooses a unit:
## enemies (attack, enemy skills) or allies (ally skills).
var _choice_side: ActiveSkillData.ChooseSide = ActiveSkillData.ChooseSide.ENEMY

# Aiming an area skill (the shape follows the mouse on the ground).
var _aiming_area: bool = false
var _area_preview: SkillAreaPreview
var _aim_point: Vector3 = Vector3.ZERO
var _aim_point_limited: Vector3 = Vector3.ZERO
# Units the aimed area currently marks with the selection ring.
var _aim_highlighted: Array[BaseUnit] = []
var selected_player_unit: PlayerUnit
var camera_can_follow_unit: bool = false

var game_paused: bool = false

var battle_ui: Node

var total_time_spent: float = 0

func _ready() -> void:
	# Autoloads survive scene changes, so start every battle with clean relations.
	Diplomacy.reset()
	Diplomacy.threat_detection_enabled = threat_detection_enabled
	PlayerUnit.auto_mode = false
	
	battle_ui = BATTLE_UI.instantiate()
	add_child(battle_ui)
	
	GlobalSignals.camera_moved.connect(release_camera)
	
	GlobalSignals.move_button_pressed.connect(move_button_signal_emitted)
	GlobalSignals.attack_button_pressed.connect(attack_button_signal_emitted)
	GlobalSignals.skill_button_pressed.connect(skill_button_signal_emitted)
	GlobalSignals.auto_button_toggled.connect(auto_button_signal_emitted)
	GlobalSignals.confirm_target_pressed.connect(confirm_target_signal_emitted)
	GlobalSignals.unit_died.connect(on_unit_died)
	
	update_player_units_array()
	update_target_units_array()
	camera_origin.current_unit_array = player_units_array
	
	selected_player_unit = player_units_array.current_unit()
	selected_player_unit.set_selected_true()
	
	move_camera_to_unit(selected_player_unit)
	
	pause_game()

func _process(delta: float) -> void:
	if _aiming_area:
		_update_area_aim()
	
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
	battle_ui.update_pause_label("Paused")
	battle_ui.show_pause_label()

func unpause_game() -> void:
	if _aiming_area:
		_cancel_area_aiming()
		_reset_action()
	game_paused = false
	Diplomacy.paused = false
	get_tree().call_group("all_units", "resume")
	battle_ui.hide_pause_label()

## Forgets the action the player was ordering and switches its button off.
func _reset_action() -> void:
	if selected_player_unit:
		selected_player_unit.reset_combat_action_selected()
	battle_ui.reset_buttons_colors()

func move_button_signal_emitted() -> void:
	if not selected_player_unit:
		_reset_action()
		return
	_leave_attack_mode_if_active()
	if selected_player_unit.combat_action_selected != PlayerUnit.ActionSelected.MOVE:
		selected_player_unit.combat_action_selected = PlayerUnit.ActionSelected.MOVE
	else:
		selected_player_unit.combat_action_selected = PlayerUnit.ActionSelected.NONE

func attack_button_signal_emitted() -> void:
	if not selected_player_unit:
		if player_units_array.array.is_empty():
			_reset_action()
			return
		select_new_player_unit(player_units_array.current_unit())
	
	var was_attacking := selected_player_unit.combat_action_selected == PlayerUnit.ActionSelected.ATTACK
	_leave_attack_mode_if_active()
	if was_attacking or not _enter_target_selection(PlayerUnit.ActionSelected.ATTACK):
		_reset_action()

## Starts choosing a target (for an attack, or for a skill that needs one): the
## camera switches to the target list, the first target gets its ring and the
## confirm button appears.
## Returns false when there is nobody to target.
func _enter_target_selection(action: PlayerUnit.ActionSelected,
		side: ActiveSkillData.ChooseSide = ActiveSkillData.ChooseSide.ENEMY) -> bool:
	_choice_side = side
	# Rebuild and re-sort the list now, so "nearest to this unit" reflects
	# where the units are at this moment.
	update_target_units_array()
	if target_units_array.array.is_empty():
		return false
	selected_player_unit.combat_action_selected = action
	swap_camera_unit_array(target_units_array)
	select_new_target_unit(target_units_array.current_unit())
	battle_ui.confirm_target_button.show()
	return true

## Stops choosing a target: the ring and the confirm button go away and the camera
## goes back to the player units.
func _cancel_target_selection() -> void:
	battle_ui.confirm_target_button.hide()
	_deselect_target_unit()
	swap_camera_unit_array(player_units_array)

## Takes the selection ring off the chosen target. When an ally skill chose the
## caster itself, the ring stays: it belongs to the selected player unit.
func _deselect_target_unit() -> void:
	if is_instance_valid(selected_target_unit) and selected_target_unit != selected_player_unit:
		selected_target_unit.set_selected_false()

## Pressing an action button while still choosing a target or aiming an area (for
## an attack or a skill) cancels that choice first.
func _leave_attack_mode_if_active() -> void:
	if _aiming_area:
		_cancel_area_aiming()
	elif camera_origin.current_unit_array == target_units_array:
		_cancel_target_selection()

func confirm_target_signal_emitted() -> void:
	if not selected_player_unit:
		return
	# With no target left (they all died meanwhile), this only stops the choosing.
	if BaseUnit.is_alive(selected_target_unit):
		if selected_player_unit.combat_action_selected == PlayerUnit.ActionSelected.SKILL:
			selected_player_unit.use_active_skill(selected_target_unit)
		else:
			selected_player_unit.set_attack_target(selected_target_unit)
	_cancel_target_selection()
	_reset_action()

## The Skill button uses the selected unit's active skill, depending on its
## target mode:
## - AUTO_UNITS / AUTO_AREA: queued at once, like an order (it happens when the
##   battle is unpaused). The camera does not move.
## - CHOOSE_UNIT: starts choosing a unit, like Attack does; confirm queues it.
## - CHOOSE_AREA: the area follows the mouse; left click queues the skill, right
##   click cancels.
## - Pressing Skill again while choosing or aiming cancels it.
func skill_button_signal_emitted() -> void:
	if not selected_player_unit:
		_reset_action()
		return
	
	var was_choosing: bool = selected_player_unit.combat_action_selected == PlayerUnit.ActionSelected.SKILL \
			and (_aiming_area or camera_origin.current_unit_array == target_units_array)
	_leave_attack_mode_if_active()
	if was_choosing:
		_reset_action()
		return
	
	var skill_component: SkillComponent = selected_player_unit.skills
	if skill_component == null or not skill_component.is_active_ready():
		# No skill, on cooldown or not enough mana.
		_print_skill_blocked(skill_component)
		_reset_action()
		return
	
	var skill: ActiveSkillData = skill_component.active_skill
	if print_skill_messages:
		print("[Skill] %s uses '%s' (target mode: %s)" % [selected_player_unit.name,
				skill.display_name, ActiveSkillData.TargetMode.find_key(skill.target_mode)])
	match skill.target_mode:
		ActiveSkillData.TargetMode.CHOOSE_UNIT:
			if not _enter_target_selection(PlayerUnit.ActionSelected.SKILL, skill.choose_side):
				if print_skill_messages:
					print("[Skill] there is nobody to choose as a target")
				_reset_action()
		ActiveSkillData.TargetMode.CHOOSE_AREA:
			_start_area_aiming()
		_:
			# Automatic: the targets are picked when the skill fires.
			selected_player_unit.use_active_skill()
			_reset_action()

## The Auto button makes every unit of the player's team act by itself, like AI units. An
## order the player was still choosing is cancelled. Units that are already moving get where
## they were sent first.
func auto_button_signal_emitted(is_on: bool) -> void:
	PlayerUnit.auto_mode = is_on
	_leave_attack_mode_if_active()
	_reset_action()

# Says in the Output panel why the Skill button did nothing.
func _print_skill_blocked(skill_component: SkillComponent) -> void:
	if not print_skill_messages:
		return
	var unit_name: String = selected_player_unit.name
	if skill_component == null:
		print("[Skill] %s has no skill component (does it have unit_data?)" % unit_name)
	elif skill_component.active_skill == null:
		print("[Skill] %s has no active skill (set one in its UnitData)" % unit_name)
	elif skill_component.cooldown_left > 0.0:
		print("[Skill] %s: '%s' is on cooldown (%.1f s left)" % [unit_name,
				skill_component.active_skill.display_name, skill_component.cooldown_left])
	elif not skill_component.has_enough_mana():
		print("[Skill] %s: not enough mana for '%s' (has %.1f, needs %.1f)" % [unit_name,
				skill_component.active_skill.display_name,
				selected_player_unit.base_stats.mana_points, skill_component.active_skill.get_mana_cost()])

# --- Aiming an area skill ----------------------------------------------------

func _start_area_aiming() -> void:
	selected_player_unit.combat_action_selected = PlayerUnit.ActionSelected.SKILL
	_aiming_area = true
	_aim_point = selected_player_unit.global_position
	if _area_preview == null:
		_area_preview = SkillAreaPreview.new()
		add_child(_area_preview)
	_area_preview.visible = true
	_update_area_aim()

func _cancel_area_aiming() -> void:
	_aiming_area = false
	if _area_preview:
		_area_preview.visible = false
	BaseUnit.update_highlights(_aim_highlighted, [])

# Runs every frame while aiming: follows the mouse and marks who would be hit.
func _update_area_aim() -> void:
	# Aiming ends if the player picked another unit or another action meanwhile.
	if not is_instance_valid(selected_player_unit) \
			or selected_player_unit.combat_action_selected != PlayerUnit.ActionSelected.SKILL \
			or selected_player_unit.skills.active_skill == null:
		_cancel_area_aiming()
		return
	var skill: ActiveSkillData = selected_player_unit.skills.active_skill
	var ray: Dictionary = selected_player_unit._mouse_screen_to_world(camera_origin.camera, 1)
	if ray:
		_aim_point = ray["position"]
	_aim_point_limited = SkillTargeting.clamp_aim_point(skill, selected_player_unit, _aim_point)
	_area_preview.update_area(skill, selected_player_unit.global_position, _aim_point_limited,
			selected_player_unit.global_transform.basis.z)
	var result: SkillTargeting.Result = SkillTargeting.resolve(
			skill, selected_player_unit, null, _aim_point_limited)
	BaseUnit.update_highlights(_aim_highlighted, result.units)

# Left click while aiming: queue the skill at the aimed point.
func _confirm_area_aim() -> void:
	_cancel_area_aiming()
	selected_player_unit.use_active_skill(null, _aim_point_limited)
	_reset_action()

func on_unit_died(dead_unit: BaseUnit) -> void:
	# BaseUnit already took itself out of its team group the moment it died, so
	# the lists below no longer include it.
	dead_unit.free_after_death()
	if dead_unit.team == Teams.Id.PLAYER:
		update_player_units_array()
		if dead_unit == selected_player_unit:
			# Drop the order being given. The player picks another unit next.
			_leave_attack_mode_if_active()
			_reset_action()
			selected_player_unit = null
	else:
		update_target_units_array()

func swap_camera_unit_array(new_unit_array: UnitArray) -> void:
	camera_origin.current_unit_array = new_unit_array
	if not new_unit_array.array.is_empty():
		move_camera_to_unit(new_unit_array.current_unit())

func update_player_units_array() -> void:
	player_units_array.array = get_tree().get_nodes_in_group(player_group)
	player_units_array.position = 0
	if not player_units_array.array.is_empty():
		move_camera_to_unit(player_units_array.current_unit())

func update_target_units_array() -> void:
	var targets: Array[Node] = []
	var want_allies: bool = _choice_side == ActiveSkillData.ChooseSide.ALLY
	for team: Teams.Id in Teams.Id.values():
		# Enemy side: every team that is not allied with the player's.
		# Ally side: the player's team and the teams allied with it.
		if Diplomacy.is_allied(Teams.Id.PLAYER, team) != want_allies:
			continue
		targets.append_array(get_tree().get_nodes_in_group(Teams.group_name(team)))
	_sort_targets(targets)
	target_units_array.array = targets
	target_units_array.position = 0
	# With no targets left, do not keep pointing at a dead (soon freed) unit.
	selected_target_unit = null if targets.is_empty() else targets[0]

## The units that come first in the list, then the rest. Inside each group,
## nearest to the selected player unit first.
## Enemy side: hostile units first, then neutrals.
## Ally side: the player's own team first (the unit itself leads), then the
## teams allied with it.
func _sort_targets(targets: Array[Node]) -> void:
	var origin := Vector3.ZERO
	if is_instance_valid(selected_player_unit):
		origin = selected_player_unit.global_position
	targets.sort_custom(func(a: Node, b: Node) -> bool:
		var unit_a := a as BaseUnit
		var unit_b := b as BaseUnit
		var first_a := _comes_first_in_choice(unit_a)
		var first_b := _comes_first_in_choice(unit_b)
		if first_a != first_b:
			return first_a
		return _flat_distance_squared(origin, unit_a) < _flat_distance_squared(origin, unit_b))

func _comes_first_in_choice(unit: BaseUnit) -> bool:
	if _choice_side == ActiveSkillData.ChooseSide.ALLY:
		return unit.team == Teams.Id.PLAYER
	return Diplomacy.is_hostile(Teams.Id.PLAYER, unit.team)

func _flat_distance_squared(origin: Vector3, unit: BaseUnit) -> float:
	var offset := unit.global_position - origin
	offset.y = 0.0
	return offset.length_squared()

func release_camera() -> void:
	camera_can_follow_unit = false

func _input(event: InputEvent) -> void:
	if event.is_action_pressed("toggle_threat_zones"):
		ThreatZone.set_zones_visible(get_tree(), not ThreatZone.zones_visible)
	if event.is_action_pressed("pause_unpause"):
		pause_pressed()
	if event.is_action_pressed("next unit"):
		_cycle_unit(1)
	if event.is_action_pressed("previous unit"):
		_cycle_unit(-1)
	if event.is_action_pressed("camera_follow_unit") and selected_player_unit:
		move_camera_to_unit(selected_player_unit)

func _unhandled_input(event: InputEvent) -> void:
	if not selected_player_unit:
		return
	
	if event.is_action_pressed("left click") and selected_player_unit.selected:
		# Attacks and CHOOSE_UNIT skills are queued by the confirm button, not by clicking.
		if selected_player_unit.combat_action_selected == PlayerUnit.ActionSelected.MOVE:
			var ray := selected_player_unit._mouse_screen_to_world(camera_origin.camera, 1)
			selected_player_unit.set_manual_move_target(ray)
		elif selected_player_unit.combat_action_selected == PlayerUnit.ActionSelected.SKILL and _aiming_area:
			_confirm_area_aim()
	
	# Right click cancels the action being ordered.
	if event.is_action_pressed("right click"):
		if _aiming_area:
			_cancel_area_aiming()
		elif selected_player_unit.selected and selected_player_unit.paused \
				and selected_player_unit.combat_action_selected != PlayerUnit.ActionSelected.NONE:
			_cancel_target_selection()
		else:
			return
		GlobalSignals.cancel_action_pressed.emit()
		_reset_action()

func select_new_target_unit(new_selected_target_unit: BaseUnit) -> void:
	_deselect_target_unit()
	selected_target_unit = new_selected_target_unit
	selected_target_unit.set_selected_true()

func select_new_player_unit(new_selected_player_unit: PlayerUnit) -> void:
	if selected_player_unit:
		selected_player_unit.set_selected_false()
	camera_can_follow_unit = false
	selected_player_unit = new_selected_player_unit
	selected_player_unit.set_selected_true()

## Selects the next (1) or previous (-1) unit of the list the camera is on,
## wrapping around at the ends.
func _cycle_unit(step: int) -> void:
	var list: UnitArray = camera_origin.current_unit_array
	if not list.array.is_empty():
		list.position = posmod(list.position + step, list.array.size())
		move_camera_to_unit(list.current_unit())
		if list == player_units_array:
			select_new_player_unit(list.current_unit())
		else:
			select_new_target_unit(list.current_unit())
	
	if list == player_units_array:
		get_tree().call_group(player_group, "reset_combat_action_selected")
		_reset_action()

func move_camera_to_unit(unit: BaseUnit) -> void:
	if camera_origin.current_unit_array == target_units_array:
		camera_can_follow_unit = false
	
	var destination := Vector3(unit.position.x, camera_origin.position.y, unit.position.z)
	camera_origin.move_target = destination
	var tween := create_tween()
	tween.tween_property(camera_origin, "position", destination, 0.4)
	await tween.finished
	
	if camera_origin.current_unit_array == player_units_array:
		camera_can_follow_unit = true
