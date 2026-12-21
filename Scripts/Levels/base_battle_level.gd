extends Node3D
class_name BaseBattleLevel

const BATTLE_UI = preload("uid://tx46vr0ac1ho")
const PLAYER_UNIT = preload("uid://c7we3vpyp5kdn")
## The node whose children (Marker3Ds) are the spots where the player's squad starts, one unit
## each. How many there are is how many units the player can bring. A level without it keeps
## the player units placed in it.
const PLAYER_SPAWNS_NODE: String = "Player Spawns"

@onready var camera_origin: CameraControl = $"Camera Position"

## The squad used when the level is played on its own from the editor (F6), without going
## through Squad Setup.
@export var test_squad: Array[UnitData] = []

## The units the player brings, in the order of the spawn points. GameManager sets it from
## Squad Setup before the level is added. When it is empty, Test Squad is used.
var squad: Array[UnitData] = []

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

# Aiming an area skill (the shape follows the mouse on the ground), or waiting for the player
# to confirm an automatic skill.
var _aiming_skill: bool = false
var _area_preview: SkillAreaPreview
var _aim_point: Vector3 = Vector3.ZERO
var _aim_point_limited: Vector3 = Vector3.ZERO
# Units the aimed area currently marks with the selection ring.
var _aim_highlighted: Array[BaseUnit] = []
# The circle that shows how far the skill of the selected unit reaches.
var _range_preview: SkillAreaPreview
# The area the skill affects, shown with the range while the mouse is over the Skill button.
var _hover_area_preview: SkillAreaPreview
## The unit whose information is shown, of any team. Null when nobody is selected.
var selected_unit: BaseUnit
## The selected unit when it is one of the player's, so it can be given orders. Null otherwise.
var selected_player_unit: PlayerUnit

var game_paused: bool = false

var battle_ui: Node

var total_time_spent: float = 0

func _ready() -> void:
	# Autoloads survive scene changes, so start every battle with clean relations.
	Diplomacy.reset()
	Diplomacy.threat_detection_enabled = threat_detection_enabled
	PlayerUnit.auto_mode = false
	_spawn_squad()

	battle_ui = BATTLE_UI.instantiate()
	add_child(battle_ui)
	
	_range_preview = SkillAreaPreview.new_range_preview()
	add_child(_range_preview)
	_hover_area_preview = SkillAreaPreview.new()
	_hover_area_preview.visible = false
	add_child(_hover_area_preview)

	GlobalSignals.attack_button_pressed.connect(attack_button_signal_emitted)
	GlobalSignals.skill_button_pressed.connect(skill_button_signal_emitted)
	GlobalSignals.auto_button_toggled.connect(auto_button_signal_emitted)
	GlobalSignals.confirm_target_pressed.connect(confirm_target_signal_emitted)
	GlobalSignals.unit_died.connect(on_unit_died)
	
	update_player_units_array()
	update_target_units_array()
	camera_origin.current_unit_array = player_units_array
	
	select_unit(player_units_array.current_unit())
	
	move_camera_to_unit(selected_unit)

	# The "Auto start battle" setting skips the opening pause and turns Auto on. Pressing the
	# button sends the same signal as a click, so the UI and PlayerUnit.auto_mode stay in step.
	if Settings.auto_start_battle:
		battle_ui.auto_button.button_pressed = true
		unpause_game()
	else:
		pause_game()

## How many units the player can bring: the number of spawn points. It also works before the
## level is added to the scene tree, so Squad Setup can ask it.
func get_squad_size() -> int:
	var spawns := get_node_or_null(PLAYER_SPAWNS_NODE)
	return spawns.get_child_count() if spawns else 0

# Puts one player unit on each spawn point, until the squad runs out.
func _spawn_squad() -> void:
	var spawns := get_node_or_null(PLAYER_SPAWNS_NODE)
	if spawns == null:
		return
	var units := squad if not squad.is_empty() else test_squad
	for i in mini(units.size(), spawns.get_child_count()):
		var spawn: Node3D = spawns.get_child(i)
		var unit: PlayerUnit = PLAYER_UNIT.instantiate()
		unit.unit_data = units[i]
		unit.team = Teams.Id.PLAYER
		unit.name = units[i].display_name
		unit.transform = global_transform.affine_inverse() * spawn.global_transform
		add_child(unit)

func _process(delta: float) -> void:
	if _aiming_skill:
		_update_aim()
	_update_range_preview()
	
	if not game_paused:
		total_time_spent += delta
		battle_ui.update_time_label(format_time(total_time_spent))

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
	get_tree().call_group(SkillVisual.GROUP, "set_paused", true)
	battle_ui.update_pause_label("Paused")
	battle_ui.show_pause_label()

func unpause_game() -> void:
	if _is_aiming_with_mouse():
		_cancel_aiming()
		_reset_action()
	game_paused = false
	Diplomacy.paused = false
	get_tree().call_group("all_units", "resume")
	get_tree().call_group(SkillVisual.GROUP, "set_paused", false)
	battle_ui.hide_pause_label()

## Forgets the action the player was ordering and switches its button off.
func _reset_action() -> void:
	if selected_player_unit:
		selected_player_unit.reset_combat_action_selected()
	battle_ui.reset_buttons_colors()

func attack_button_signal_emitted() -> void:
	if not selected_player_unit:
		_reset_action()
		return
	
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

## Pressing an action button while still choosing a target, aiming an area or confirming an
## automatic skill cancels that first.
func _leave_attack_mode_if_active() -> void:
	if _aiming_skill:
		_cancel_aiming()
	elif camera_origin.current_unit_array == target_units_array:
		_cancel_target_selection()

func confirm_target_signal_emitted() -> void:
	if not selected_player_unit:
		return
	if _aiming_skill:
		_confirm_aim()
		return
	# With no target left (they all died meanwhile), this only stops the choosing.
	if BaseUnit.is_alive(selected_target_unit):
		if selected_player_unit.combat_action_selected == PlayerUnit.ActionSelected.SKILL:
			if not selected_player_unit.use_active_skill(selected_target_unit):
				_print_skill_refused(selected_target_unit, Vector3.ZERO)
		else:
			selected_player_unit.set_attack_target(selected_target_unit)
	_cancel_target_selection()
	_reset_action()

## The Skill button starts using the selected unit's active skill. The player always has to
## confirm it, and how depends on its target mode:
## - AUTO_CAST: shows who the skill would hit right now; confirm queues it. The targets are
##   picked again when the skill fires. The camera does not move.
## - CHOOSE_UNIT: starts choosing a unit, like Attack does; confirm queues it.
## - CHOOSE_AREA: the area follows the mouse; left click queues the skill.
## - Right click, or pressing Skill again, cancels it.
func skill_button_signal_emitted() -> void:
	if not selected_player_unit:
		_reset_action()
		return
	
	var was_choosing: bool = _is_choosing_skill_target()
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
				skill.name, ActiveSkillData.TargetMode.find_key(skill.target_mode)])
	match skill.target_mode:
		ActiveSkillData.TargetMode.CHOOSE_UNIT:
			if not _enter_target_selection(PlayerUnit.ActionSelected.SKILL, skill.choose_side):
				if print_skill_messages:
					print("[Skill] there is nobody to choose as a target")
				_reset_action()
		ActiveSkillData.TargetMode.CHOOSE_AREA:
			_start_aiming()
		ActiveSkillData.TargetMode.AUTO_CAST:
			var block_reason: StringName = skill_component.get_use_block_reason()
			if block_reason == &"":
				_start_aiming()
				battle_ui.confirm_target_button.show()
			else:
				if print_skill_messages:
					print("[Skill] it would do nothing right now (%s)" % block_reason)
				_reset_action()

# Whether the player pressed Skill and still has to choose the target or confirm.
func _is_choosing_skill_target() -> bool:
	return selected_player_unit != null \
			and selected_player_unit.combat_action_selected == PlayerUnit.ActionSelected.SKILL \
			and (_aiming_skill or camera_origin.current_unit_array == target_units_array)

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
	elif selected_player_unit.is_silenced():
		print("[Skill] %s is silenced" % unit_name)
	elif skill_component.cooldown_left > 0.0:
		print("[Skill] %s: '%s' is on cooldown (%.1f s left)" % [unit_name,
				skill_component.active_skill.name, skill_component.cooldown_left])
	elif not skill_component.has_enough_mana():
		print("[Skill] %s: not enough mana for '%s' (has %.1f, needs %.1f)" % [unit_name,
				skill_component.active_skill.name,
				selected_player_unit.base_stats.mana_points, skill_component.active_skill.get_mana_cost()])

# Says in the Output panel why the confirmed target or area was refused.
func _print_skill_refused(target: BaseUnit, point: Vector3) -> void:
	if not print_skill_messages:
		return
	var reason: StringName = selected_player_unit.skills.get_use_block_reason(target, point)
	var text: String = {
		&"silenced": "it is silenced",
		&"cooldown": "it is on cooldown",
		&"mana": "not enough mana",
		&"no_target": "the target is gone",
		&"bad_target": "it cannot be used on that unit",
		&"no_targets": "there is nobody for it to affect",
		&"useless": "it would do nothing there (heals need somebody who is hurt)",
	}.get(reason, "it cannot be used right now")
	print("[Skill] %s did not use '%s': %s" % [selected_player_unit.name,
			selected_player_unit.skills.active_skill.name, text])

# Shows the skill range of the selected unit, of any team, while the mouse is over the Skill
# button, and until the player confirms or cancels the skill. It runs every frame because the
# unit can be moving.
func _update_range_preview() -> void:
	var radius: float = 0.0
	if (battle_ui.skill_button.is_hovered() or _is_choosing_skill_target()) \
			and BaseUnit.is_alive(selected_unit) \
			and selected_unit.skills.active_skill:
		radius = SkillTargeting.range_radius(selected_unit.skills.active_skill, selected_unit)
	_range_preview.visible = radius > 0.0
	if _range_preview.visible:
		# Centered where the unit is drawn this frame (see physics interpolation).
		_range_preview.update_circle(selected_unit,
				selected_unit.get_global_transform_interpolated().origin, radius)
	_update_hover_area_preview()

# While the mouse is over the Skill button, also shows the area the skill affects, where it
# would land without aiming: an aimed circle on the unit, a cone or rectangle straight ahead,
# an automatic area where it would happen right now. Aiming shows its own area instead.
func _update_hover_area_preview() -> void:
	var skill: ActiveSkillData = null
	if battle_ui.skill_button.is_hovered() and not _aiming_skill and BaseUnit.is_alive(selected_unit):
		skill = selected_unit.skills.active_skill
	if skill == null or not skill.is_area():
		_hover_area_preview.visible = false
		return
	var unit_position := selected_unit.get_global_transform_interpolated().origin
	var point := unit_position
	if skill.needs_area_aim() and skill.area_shape != ActiveSkillData.AreaShape.CIRCLE:
		point += selected_unit.global_transform.basis.z * skill.area_length
	var result := SkillTargeting.resolve(skill, selected_unit, null, point)
	# An automatic area that affects nobody will not happen.
	_hover_area_preview.visible = skill.needs_area_aim() or not result.units.is_empty()
	if _hover_area_preview.visible:
		_hover_area_preview.update_area(skill, selected_unit, result.point)

# --- Aiming an area skill, or confirming an automatic one --------------------

# Whether the player is aiming an area with the mouse, so left click confirms it.
func _is_aiming_with_mouse() -> bool:
	return _aiming_skill and selected_player_unit != null \
			and selected_player_unit.skills.active_skill.needs_area_aim()

func _start_aiming() -> void:
	selected_player_unit.combat_action_selected = PlayerUnit.ActionSelected.SKILL
	_aiming_skill = true
	_aim_point = selected_player_unit.global_position
	if _area_preview == null:
		_area_preview = SkillAreaPreview.new()
		add_child(_area_preview)
	_update_aim()

func _cancel_aiming() -> void:
	_aiming_skill = false
	battle_ui.confirm_target_button.hide()
	if _area_preview:
		_area_preview.visible = false
	BaseUnit.update_highlights(_aim_highlighted, [])

# Runs every frame while aiming: follows the mouse (automatic skills find their place by
# themselves) and marks who would be hit.
func _update_aim() -> void:
	# Aiming ends if the player picked another unit or another action meanwhile.
	if not is_instance_valid(selected_player_unit) \
			or selected_player_unit.combat_action_selected != PlayerUnit.ActionSelected.SKILL \
			or selected_player_unit.skills.active_skill == null:
		_cancel_aiming()
		return
	var skill: ActiveSkillData = selected_player_unit.skills.active_skill
	var ray: Dictionary = _get_mouse_hit()
	if ray:
		_aim_point = ray["position"]
	_aim_point_limited = SkillTargeting.clamp_aim_point(skill, selected_player_unit, _aim_point)
	var result: SkillTargeting.Result = SkillTargeting.resolve(
			skill, selected_player_unit, null, _aim_point_limited)
	# An automatic area that affects nobody will not happen.
	_area_preview.visible = skill.needs_area_aim() or (skill.is_area() and not result.units.is_empty())
	if _area_preview.visible:
		_area_preview.update_area(skill, selected_player_unit, result.point)
	BaseUnit.update_highlights(_aim_highlighted, result.units)

# Left click while aiming, or the confirm button: queue the skill.
func _confirm_aim() -> void:
	_cancel_aiming()
	if not selected_player_unit.use_active_skill(null, _aim_point_limited):
		_print_skill_refused(null, _aim_point_limited)
	_reset_action()

func on_unit_died(dead_unit: BaseUnit) -> void:
	# BaseUnit already took itself out of its team group the moment it died, so
	# the lists below no longer include it.
	dead_unit.free_after_death()
	if dead_unit.team == Teams.Id.PLAYER:
		update_player_units_array()
		if dead_unit == selected_unit:
			# Drop the order being given, and look at a unit the player can pick next.
			_leave_attack_mode_if_active()
			_reset_action()
			if not player_units_array.array.is_empty():
				move_camera_to_unit(player_units_array.current_unit())
	else:
		update_target_units_array()
	if dead_unit == selected_unit:
		select_unit(null)

func swap_camera_unit_array(new_unit_array: UnitArray) -> void:
	camera_origin.current_unit_array = new_unit_array
	if not new_unit_array.array.is_empty():
		move_camera_to_unit(new_unit_array.current_unit())

func update_player_units_array() -> void:
	player_units_array.array = get_tree().get_nodes_in_group(player_group)
	# Stay on the selected unit, or go to the first one if it is gone.
	player_units_array.position = maxi(player_units_array.array.find(selected_player_unit), 0)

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

func _input(event: InputEvent) -> void:
	if event.is_action_pressed("toggle_threat_zones"):
		ThreatZone.set_zones_visible(get_tree(), not ThreatZone.zones_visible)
	if event.is_action_pressed("pause_unpause"):
		pause_pressed()
	if event.is_action_pressed("next unit"):
		_cycle_unit(1)
	if event.is_action_pressed("previous unit"):
		_cycle_unit(-1)
	if event.is_action_pressed("camera_follow_unit") and selected_unit:
		move_camera_to_unit(selected_unit)

## Left click selects the unit under the mouse (or nobody, when it hits the ground), or uses
## the area skill being aimed.
## Right click sends the selected unit to the clicked place, or cancels the action being
## ordered.
func _unhandled_input(event: InputEvent) -> void:
	var choosing_target: bool = camera_origin.current_unit_array == target_units_array
	if event.is_action_pressed("left click"):
		if _is_aiming_with_mouse():
			_confirm_aim()
		elif not choosing_target and not _aiming_skill:
			# Attacks and the other skills are queued by the confirm button, not by clicking.
			_select_unit_under_mouse()
	elif event.is_action_pressed("right click"):
		if _aiming_skill or choosing_target:
			_leave_attack_mode_if_active()
			GlobalSignals.cancel_action_pressed.emit()
			_reset_action()
		# While Auto is on, the player gives no orders.
		elif selected_player_unit and not PlayerUnit.auto_mode:
			selected_player_unit.set_manual_move_target(_get_mouse_hit())

## What the mouse points at in the battle: the result of a raycast, empty if it hit nothing.
func _get_mouse_hit() -> Dictionary:
	var camera: Camera3D = camera_origin.camera
	var mouse_position := get_viewport().get_mouse_position()
	var ray_origin := camera.project_ray_origin(mouse_position)
	var ray_end := ray_origin + camera.project_ray_normal(mouse_position) * 100
	var query := PhysicsRayQueryParameters3D.create(ray_origin, ray_end, 1)
	return get_world_3d().direct_space_state.intersect_ray(query)

# The camera stays where it is, because the clicked unit is already on the screen.
func _select_unit_under_mouse() -> void:
	var unit := _get_mouse_hit().get("collider") as BaseUnit
	if unit == selected_unit:
		return
	if unit is PlayerUnit:
		# Next and previous unit continue from the clicked one.
		player_units_array.position = player_units_array.array.find(unit)
	select_unit(unit if BaseUnit.is_alive(unit) else null)

func select_new_target_unit(new_selected_target_unit: BaseUnit) -> void:
	_deselect_target_unit()
	selected_target_unit = new_selected_target_unit
	selected_target_unit.set_selected_true()

## Selects a unit of any team and shows its information. Only the player's units take
## orders. Null selects nobody.
func select_unit(unit: BaseUnit) -> void:
	if selected_unit:
		selected_unit.set_selected_false()
	camera_origin.stop_following()
	selected_unit = unit
	selected_player_unit = unit as PlayerUnit
	if selected_unit:
		selected_unit.set_selected_true()
	battle_ui.show_unit(selected_unit)

## Selects the next (1) or previous (-1) unit of the list the camera is on,
## wrapping around at the ends.
func _cycle_unit(step: int) -> void:
	var list: UnitArray = camera_origin.current_unit_array
	if not list.array.is_empty():
		list.position = posmod(list.position + step, list.array.size())
		# Select first: selecting stops the camera following, and the camera should follow
		# the newly selected unit.
		if list == player_units_array:
			select_unit(list.current_unit())
		else:
			select_new_target_unit(list.current_unit())
		move_camera_to_unit(list.current_unit())
	
	if list == player_units_array:
		get_tree().call_group(player_group, "reset_combat_action_selected")
		_reset_action()

## Glides the camera to `unit`. It keeps following the selected unit while the camera is on
## the player's units; targets being chosen are only looked at.
func move_camera_to_unit(unit: BaseUnit) -> void:
	var follow: bool = camera_origin.current_unit_array == player_units_array and unit == selected_unit
	camera_origin.focus_on(unit, follow)
