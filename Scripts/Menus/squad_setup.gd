class_name SquadSetup
extends Control
## The screen before a battle. The player picks which roster units go into it (up to the
## level's number of spawn points, at least 1), and changes the skills and items of each, and
## how it uses its weapons. The unit picked in the roster is shown with its model, stats, skills
## and items.
## Changes go straight into the Squad, so they stay after leaving this screen. The Save button keeps
## them, and the levels, for the next time the game opens.
## It only reports which button was pressed; GameManager decides what to load next.

signal start_pressed
signal back_pressed
## The player wants to lose all progress and go back to a new game.
signal reset_confirmed

# The stats shown, in order: the name shown, the variable in UnitBaseStats, and the
# StatEffect stat an item or passive can change it with (-1 when they cannot change it).
const STAT_ROWS: Array = [
	["Health", "max_health_points", StatEffect.Stat.MAX_HEALTH_POINTS],
	["Mana", "max_mana_points", -1],
	["Mana regen /s", "mana_regen", StatEffect.Stat.MANA_REGEN],
	["Melee attack", "melee_attack", StatEffect.Stat.MELEE_ATTACK],
	["Gun attack", "gun_attack", StatEffect.Stat.GUN_ATTACK],
	["Artillery attack", "artillery_attack", StatEffect.Stat.ARTILLERY_ATTACK],
	["Attack speed %", "attack_speed", StatEffect.Stat.ATTACK_SPEED],
	["Crit chance %", "crit_chance", StatEffect.Stat.CRIT_CHANCE],
	["Crit damage %", "crit_damage", StatEffect.Stat.CRIT_DAMAGE],
	["Physical defense", "physical_defense", StatEffect.Stat.PHYSICAL_DEFENSE],
	["Magic defense", "magic_defense", StatEffect.Stat.MAGIC_DEFENSE],
	["Skill power", "skill_power", StatEffect.Stat.SKILL_POWER],
	["Skill cooldown reduction %", "skill_cooldown_reduction", StatEffect.Stat.SKILL_COOLDOWN_REDUCTION],
	["Movement speed", "movement_speed", StatEffect.Stat.MOVEMENT_SPEED],
	["Turn speed", "turn_speed", StatEffect.Stat.TURN_SPEED],
]
# Who a weapon that is not the main one attacks, for the player to read.
const TARGETING_NAMES: Dictionary[ActiveSkillData.AutoTargetOrder, String] = {
	ActiveSkillData.AutoTargetOrder.CLOSEST: "Closest enemy",
	ActiveSkillData.AutoTargetOrder.FURTHEST: "Furthest enemy",
	ActiveSkillData.AutoTargetOrder.CURRENT_TARGET: "Same as main weapon",
	ActiveSkillData.AutoTargetOrder.HIGHEST_HEALTH: "Highest health",
	ActiveSkillData.AutoTargetOrder.LOWEST_HEALTH: "Lowest health",
}
## Colors of a stat that an item or passive raises or lowers.
const RAISED_COLOR: Color = Color(0.45, 0.9, 0.45)
const LOWERED_COLOR: Color = Color(1.0, 0.45, 0.4)
## How long the Save button says whether it worked, in seconds.
const SAVE_MESSAGE_TIME: float = 1.5

@onready var squad_count_label: Label = %SquadCountLabel
@onready var roster_list: VBoxContainer = %RosterList
@onready var leader_row: HBoxContainer = %LeaderRow
@onready var leader_option: OptionButton = %LeaderOption
@onready var preview: UnitPreview = %Preview
@onready var unit_name_label: Label = %UnitNameLabel
@onready var types_label: Label = %TypesLabel
@onready var level_label: Label = %LevelLabel
@onready var experience_bar: ProgressBar = %ExperienceBar
@onready var experience_label: Label = %ExperienceLabel
@onready var stats_grid: GridContainer = %StatsGrid
@onready var active_skill_option: ChoiceButton = %ActiveSkillOption
@onready var active_skill_description: Label = %ActiveSkillDescription
@onready var passive_skill_option: ChoiceButton = %PassiveSkillOption
@onready var passive_skill_description: Label = %PassiveSkillDescription
@onready var main_weapon_option: ChoiceButton = %MainWeaponOption
@onready var items_list: VBoxContainer = %ItemsList
@onready var unequip_dialog: ConfirmationDialog = %UnequipDialog
@onready var back_button: Button = %BackButton
@onready var start_button: Button = %StartButton
@onready var save_button: Button = %SaveButton
@onready var reset_button: Button = %ResetButton
@onready var reset_dialog: ConfirmationDialog = %ResetDialog

var _squad: Squad
var _catalog: SquadCatalog
var _rules: LevelingRules
var _squad_size: int = 0
var _needs_leader: bool = false
# The roster unit whose details are shown.
var _shown: UnitData
# The change to the shown unit's setup that waits for the player's answer (see _change_setup()).
var _waiting_change: Callable
# One button and one "in squad" box per roster unit, in the roster's order.
var _roster_buttons: Array[Button] = []
var _squad_boxes: Array[CheckBox] = []
# The controls of one item slot.
class ItemRow:
	var item: ChoiceButton
	var description: Label
	# Who the weapon attacks. Only shown for weapons that are not the main one.
	var targeting: OptionButton
	# The passive skill in an enhancer that opens a slot. Only shown for those.
	var passive: ChoiceButton
	var passive_description: Label

var _item_rows: Dictionary[ItemData.Slot, ItemRow] = {}


## Call before adding the screen. `squad_size` is how many units the next level takes, and
## `needs_leader` whether the player picks one of them as leader.
func setup(squad: Squad, catalog: SquadCatalog, rules: LevelingRules, squad_size: int, needs_leader: bool) -> void:
	_squad = squad
	_catalog = catalog
	_rules = rules
	_squad_size = squad_size
	_needs_leader = needs_leader
	_squad.fit_to(_squad_size, _catalog.roster)


func _ready() -> void:
	back_button.pressed.connect(back_pressed.emit)
	start_button.pressed.connect(start_pressed.emit)
	save_button.pressed.connect(_on_save_pressed)
	reset_button.pressed.connect(reset_dialog.popup_centered)
	reset_dialog.confirmed.connect(reset_confirmed.emit)
	active_skill_option.item_selected.connect(_on_active_skill_selected)
	passive_skill_option.item_selected.connect(_on_passive_skill_selected)
	unequip_dialog.confirmed.connect(func() -> void: _apply_change(_waiting_change))
	# The lists still show what was picked.
	unequip_dialog.canceled.connect(_update_details)
	leader_row.visible = _needs_leader
	leader_option.item_selected.connect(_on_leader_selected)
	_build_roster()
	main_weapon_option.item_selected.connect(_on_main_weapon_selected)
	_build_item_rows()
	var first: UnitData = _squad.members.front() if not _squad.members.is_empty() \
			else _catalog.roster.front()
	_show_unit(first)
	_update_squad()
	start_button.grab_focus()


func _build_roster() -> void:
	var group := ButtonGroup.new()
	for roster_unit in _catalog.roster:
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 12)
		var button := Button.new()
		_update_roster_button(button, _squad.get_loadout(roster_unit))
		button.toggle_mode = true
		button.button_group = group
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		button.custom_minimum_size.y = 56
		button.pressed.connect(_show_unit.bind(roster_unit))
		var box := CheckBox.new()
		box.toggled.connect(_on_squad_box_toggled.bind(roster_unit))
		row.add_child(button)
		row.add_child(box)
		roster_list.add_child(row)
		_roster_buttons.append(button)
		_squad_boxes.append(box)


func _update_roster_button(button: Button, loadout: UnitData) -> void:
	button.text = "%s  Lv %d  %s" % [loadout.display_name, loadout.level, UnitTypes.get_role_name(loadout.role)]
	button.tooltip_text = UnitTypes.get_role_tooltip(loadout.role)


func _build_item_rows() -> void:
	for slot: ItemData.Slot in ItemData.Slot.values():
		var row := ItemRow.new()
		row.item = _add_option_row(ItemData.get_slot_name(slot), ChoiceButton.new())
		row.item.item_selected.connect(_on_item_selected.bind(slot))
		row.description = _new_description_label()
		items_list.add_child(row.description)
		row.targeting = _add_option_row("    Attacks", OptionButton.new())
		for order in TARGETING_NAMES:
			row.targeting.add_item(TARGETING_NAMES[order], order)
		row.targeting.item_selected.connect(_on_targeting_selected.bind(slot))
		row.passive = _add_option_row("    Extra passive", ChoiceButton.new())
		row.passive.item_selected.connect(_on_item_passive_selected.bind(slot))
		row.passive_description = _new_description_label()
		items_list.add_child(row.passive_description)
		_item_rows[slot] = row


# Adds a name with `option`, its list of options, next to it to the items.
func _add_option_row(title: String, option: Button) -> Button:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	var label := Label.new()
	label.text = title
	label.custom_minimum_size.x = 160
	option.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(label)
	row.add_child(option)
	items_list.add_child(row)
	return option


# Shows the model, stats, skills and items of `roster_unit`.
func _show_unit(roster_unit: UnitData) -> void:
	_shown = roster_unit
	_roster_buttons[_catalog.roster.find(roster_unit)].button_pressed = true
	var loadout := _squad.get_loadout(roster_unit)
	unit_name_label.text = loadout.display_name
	_show_level(loadout)
	preview.show_unit(loadout)
	_update_details()


func _show_level(loadout: UnitData) -> void:
	level_label.text = "Level %d" % loadout.level
	var is_max := loadout.level >= LevelingRules.MAX_LEVEL
	experience_bar.visible = not is_max
	experience_bar.max_value = _rules.get_needed(loadout.level)
	experience_bar.value = loadout.experience
	experience_label.text = "Max level" if is_max else "%d / %d exp" % [loadout.experience,
			_rules.get_needed(loadout.level)]


# Shows what the unit carries. What can be picked in one list depends on the others, so all of
# them are filled again after every change.
func _update_details() -> void:
	var loadout := _squad.get_loadout(_shown)
	types_label.text = _describe_types(loadout)
	types_label.tooltip_text = UnitTypes.get_role_tooltip(loadout.role)
	_update_roster_button(_roster_buttons[_catalog.roster.find(_shown)], loadout)
	var can_equip := _shown.can_equip_skill.bind(loadout)
	var passives := _catalog.passive_skills.filter(can_equip)
	var item_passives := loadout.get_item_passives()
	_fill_options(active_skill_option, _catalog.active_skills.filter(can_equip), loadout.active_skill, false)
	_fill_options(passive_skill_option, passives.filter(func(skill: PassiveSkillData) -> bool:
		return not item_passives.has(skill)), loadout.passive_skill, false)
	var stats := _get_full_stats(loadout)
	active_skill_description.text = loadout.active_skill.get_full_description(stats) \
			+ _describe_suits(loadout.active_skill.role_points) if loadout.active_skill else ""
	passive_skill_description.text = loadout.passive_skill.get_description(stats) \
			+ _describe_suits(loadout.passive_skill.role_points) if loadout.passive_skill else ""
	_update_main_weapon()
	for slot in _item_rows:
		var row := _item_rows[slot]
		var item := loadout.get_item(slot)
		_fill_options(row.item, _catalog.get_items_for(slot, loadout), item, true)
		row.description.text = _describe_item(item, loadout) if item else ""
		row.description.visible = not row.description.text.is_empty()
		var picks_target: bool = item != null and item.is_weapon() and slot != loadout.get_main_weapon_slot()
		row.targeting.get_parent().visible = picks_target
		row.targeting.select(row.targeting.get_item_index(loadout.get_weapon_targeting(slot)))
		var opens_slot: bool = item != null and item.opens_passive_slot()
		row.passive.get_parent().visible = opens_slot
		row.passive_description.visible = opens_slot
		if opens_slot:
			var picked := loadout.get_item_passive(slot)
			# The same passive twice does nothing, so the ones in use are left out.
			_fill_options(row.passive, passives.filter(func(skill: PassiveSkillData) -> bool:
				return skill != loadout.passive_skill and (skill == picked or not item_passives.has(skill))),
				picked, true)
			row.passive_description.text = picked.get_description(stats) + _describe_suits(picked.role_points) if picked else ""
	_update_stats()


# Lists the weapons the unit carries. With none or only one there is nothing to choose.
func _update_main_weapon() -> void:
	var loadout := _squad.get_loadout(_shown)
	var slots := loadout.get_weapon_slots()
	main_weapon_option.clear()
	for slot in slots:
		main_weapon_option.add_item(loadout.get_item(slot).name, slot, _catalog.is_exclusive(loadout.get_item(slot)))
	if slots.is_empty():
		main_weapon_option.add_item("None: this unit does not attack", null)
	main_weapon_option.select(maxi(slots.find(loadout.get_main_weapon_slot()), 0))
	main_weapon_option.disabled = slots.size() < 2


# Lists `choices` in `option` and selects `current`. The ones the unit does not meet the
# requirements of cannot be picked, and say what it needs. A unit can carry something the
# catalog does not offer (a test skill, for example): it is listed too, so it shows as it is.
# What only this unit can equip comes first, with its name highlighted.
func _fill_options(option: ChoiceButton, choices: Array, current: Resource, can_be_empty: bool) -> void:
	option.clear()
	# Untyped: skills and items both have a `name`, but Resource itself does not.
	var listed: Array = []
	if can_be_empty:
		listed.append(null)
	listed.append_array(choices.filter(_catalog.is_exclusive))
	listed.append_array(choices.filter(func(choice: Resource) -> bool: return not _catalog.is_exclusive(choice)))
	if current != null and not listed.has(current):
		listed.append(current)
	for choice in listed:
		if choice == null:
			option.add_item("None", null)
			continue
		var missing := _get_missing_requirements(choice)
		option.add_item(choice.name if missing == "" else "%s (needs %s)" % [choice.name, missing], choice,
				_catalog.is_exclusive(choice), missing != "")
	option.select(listed.find(current))


# What the unit still needs to equip an item or skill, or an empty text. What it starts with is
# always fine. Untyped, because items and skills share no class.
func _get_missing_requirements(choice: Resource) -> String:
	if choice == _shown.active_skill or choice == _shown.passive_skill \
			or (choice is ItemData and _shown.get_items().has(choice)):
		return ""
	return _squad.get_loadout(_shown).get_missing_requirements(choice.required_level, choice.required_stats)


# Changes the items, the main weapon or the skills of the shown unit with `change`, which gets the loadout to change.
# When the unit would lose skills because of it, it asks the player first.
func _change_setup(change: Callable) -> void:
	var loadout := _squad.get_loadout(_shown)
	# Tried on a copy, to know what would happen.
	var trial := loadout.duplicate() as UnitData
	trial.enhancer_passives = loadout.enhancer_passives.duplicate()
	change.call(trial)
	var notices := _update_role_and_skills(trial)
	if notices.is_empty():
		_apply_change(change)
		return
	if trial.role != loadout.role:
		notices.insert(0, "%s changes from %s to %s with this setup." % [_shown.display_name,
				UnitTypes.get_role_name(loadout.role), UnitTypes.get_role_name(trial.role)])
	_waiting_change = change
	unequip_dialog.dialog_text = "\n".join(notices)
	unequip_dialog.popup_centered()


func _apply_change(change: Callable) -> void:
	var loadout := _squad.get_loadout(_shown)
	change.call(loadout)
	_update_role_and_skills(loadout)
	# Guns point somewhere else when they are not the main weapon.
	preview.show_items(loadout)
	_update_details()


# Works out the role of `loadout` after its setup changed, and takes away the skills it can no longer use.
# Skills count for the role, so without one of them it can be another one: it goes on until all of them fit.
# Returns a text about each skill it took away, for the player.
func _update_role_and_skills(loadout: UnitData) -> PackedStringArray:
	var notices: PackedStringArray = []
	while true:
		loadout.role = Squad.ROLE_RULES.get_role(_shown, loadout)
		var removed := _remove_invalid_skills(loadout)
		if removed.is_empty():
			break
		notices.append_array(removed)
	return notices


# The unit's own skill comes back in place of each one. Returns a text about each.
func _remove_invalid_skills(loadout: UnitData) -> PackedStringArray:
	var notices: PackedStringArray = []
	if _is_invalid(loadout.active_skill, _shown.active_skill, loadout):
		notices.append(_describe_reset(loadout.active_skill, _shown.active_skill))
		loadout.active_skill = _shown.active_skill
	if _is_invalid(loadout.passive_skill, _shown.passive_skill, loadout):
		notices.append(_describe_reset(loadout.passive_skill, _shown.passive_skill))
		loadout.passive_skill = _shown.passive_skill
	for slot: ItemData.Slot in loadout.enhancer_passives.keys():
		var passive := loadout.enhancer_passives[slot]
		var in_use := loadout.get_item_passive(slot) == passive
		# The unit's own passive may have just come back, and it only counts once.
		if passive == loadout.passive_skill or _is_invalid(passive, null, loadout):
			loadout.enhancer_passives.erase(slot)
			if in_use:
				notices.append("%s will be taken out of %s." % [passive.name, loadout.get_item(slot).name])
	return notices


# Whether `loadout` carries `skill` but cannot equip it. The unit's own skill is always fine.
func _is_invalid(skill: SkillData, own_skill: SkillData, loadout: UnitData) -> bool:
	return skill != null and skill != own_skill and not _shown.can_equip_skill(skill, loadout)


func _describe_reset(skill: SkillData, own_skill: SkillData) -> String:
	return "%s will be unequipped." % skill.name + (" %s takes its place." % own_skill.name if own_skill else "")


# The roles an item or skill makes a unit more of, on a line of its own. Empty when there are none.
func _describe_suits(role_points: Dictionary[UnitTypes.Role, float]) -> String:
	if role_points.is_empty():
		return ""
	return "\nSuits: " + ", ".join(role_points.keys().map(UnitTypes.get_role_name))


# The unit's role and movement, like "Tank, Ground".
func _describe_types(unit: UnitData) -> String:
	return "%s, %s" % [UnitTypes.get_role_name(unit.role),
			UnitTypes.Movement.find_key(unit.movement).capitalize()]


# The item's description, what it does and how it changes the stats.
func _describe_item(item: ItemData, loadout: UnitData) -> String:
	var lines: PackedStringArray = []
	if not item.description.is_empty():
		lines.append(item.description)
	if item.is_weapon():
		lines.append(_describe_damage(item, loadout))
		lines.append(_describe_attack_rate(item, loadout))
		lines.append("Range: %s to %s m   %s" % [_format(item.min_range), _format(item.max_range),
				_describe_cooldown(item, loadout)])
		if item.attack_speed_ratio != 100.0:
			lines.append("Gets %d%% of attack speed bonuses" % roundi(item.attack_speed_ratio))
	elif item.opens_passive_slot():
		lines.append("Enhancer: holds one more passive skill.")
	else:
		lines.append("Enhancer: gives the passive %s. %s" % [item.passive.name,
				item.passive.get_description(_get_full_stats(loadout))])
	for effect in item.stat_effects:
		if effect == null:
			continue
		for stat: StatEffect.Stat in effect.flat_changes:
			lines.append("%s%s %s" % [_signed(StatEffect.get_shown_value(stat, effect.flat_changes[stat])),
					"%" if StatEffect.is_percentage(stat) else "", StatEffect.get_stat_label(stat)])
		for stat: StatEffect.Stat in effect.percent_changes:
			lines.append("%s%% %s" % [_signed(effect.percent_changes[stat]), StatEffect.get_stat_label(stat)])
	return "\n".join(lines) + _describe_suits(item.role_points)


# How many hits one attack lands and the damage of each, before the target's defense, with the attack
# the unit has with its items and passives. Then the multiplier and the stat it comes from.
# Side guns fire separately, so theirs is for each one.
func _describe_damage(item: ItemData, loadout: UnitData) -> String:
	var attack := _get_full_stats(loadout).get_attack(UnitWeapon.ATTACK_STATS[item.slot])
	var is_side_gun := loadout.get_weapon_sides(item.slot).size() > 1
	var hit_damage := item.get_hit_damage(attack, is_side_gun)
	var text := "Damage: %s in 1 hit" % _format(hit_damage)
	if item.hits > 1:
		text = "Damage: %d hits of %s (%s in total)" % [item.hits, _format(hit_damage), _format(hit_damage * item.hits)]
	if is_side_gun:
		text += " from each side"
	if item.physical_percent >= 100.0:
		text += ", physical"
	elif item.physical_percent <= 0.0:
		text += ", magic"
	else:
		text += ", %d%% physical and %d%% magic" % [roundi(item.physical_percent), roundi(100.0 - item.physical_percent)]
	return text + "\nEach hit: " + item.describe_hit_formula(is_side_gun)


# How often the weapon attacks, with the attack speed the unit has with its items and passives. Side
# guns fire separately, so theirs is for each one.
func _describe_attack_rate(item: ItemData, loadout: UnitData) -> String:
	var stats := _get_full_stats(loadout)
	var windup := preview.get_windup(item.slot, item.slot == loadout.get_main_weapon_slot(), stats)
	var text := "Attacks per second: %.2f" % item.get_attacks_per_second(_get_attack_speed(item, loadout), windup)
	return text + (" from each side" if loadout.get_weapon_sides(item.slot).size() > 1 else "")


# The time from the start of an attack to the start of the next, with the attack speed the unit has with
# its items and passives. The weapon's own cooldown is next to it when they are not the same.
func _describe_cooldown(item: ItemData, loadout: UnitData) -> String:
	var base := _format(item.cooldown)
	var real := _format(item.cooldown / _get_attack_speed(item, loadout))
	return "Cooldown: %s s" % real + ("" if real == base else " (base %s s)" % base)


# What the speed of the weapon's attacks is multiplied by, with the unit's items and passives.
func _get_attack_speed(item: ItemData, loadout: UnitData) -> float:
	return item.get_attack_speed_factor(_get_full_stats(loadout).get_attack_speed_factor(),
			StatusComponent.get_slow_factor(_get_permanent_effects(loadout)))


# The unit's stats at its level, with everything its items and passives change about them for the whole battle.
func _get_full_stats(loadout: UnitData) -> UnitBaseStats:
	var stats := loadout.base_stats.at_level(loadout.level)
	for row: Array in STAT_ROWS:
		if row[2] != -1:
			var normal: Variant = stats.get(row[1])
			var value := _get_changed_stat(loadout, row[2], normal)
			stats.set(row[1], roundi(value) if normal is int else value)
	return stats


# A stat whose normal value is `normal`, with what the unit's items and passives change about it.
func _get_changed_stat(loadout: UnitData, stat: StatEffect.Stat, normal: float) -> float:
	return StatusComponent.changed_value(stat, normal, _get_permanent_effects(loadout))


# The stat changes the unit has for the whole battle, from its items and passives. Like in battle, the same
# effect twice only counts again if it stacks.
func _get_permanent_effects(loadout: UnitData) -> Array[StatEffect]:
	var found: Array[StatEffect] = []
	for item in loadout.get_items():
		found.append_array(item.stat_effects)
	var passives := loadout.get_item_passives()
	if loadout.passive_skill:
		passives.append(loadout.passive_skill)
	for passive in passives:
		found.append_array(passive.get_permanent_stat_effects())
	var effects: Array[StatEffect] = []
	for effect in found:
		if effect != null and effects.count(effect) < effect.max_stacks:
			effects.append(effect)
	return effects


# Each stat with what the unit's items and passives change about it.
func _update_stats() -> void:
	for child in stats_grid.get_children():
		stats_grid.remove_child(child)
		child.queue_free()
	var loadout := _squad.get_loadout(_shown)
	var stats := loadout.base_stats.at_level(loadout.level)
	for row: Array in STAT_ROWS:
		var normal: float = stats.get(row[1])
		var value := normal if row[2] == -1 else _get_changed_stat(loadout, row[2], normal)
		var name_label := Label.new()
		name_label.text = row[0]
		name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var value_label := Label.new()
		value_label.text = _format(StatEffect.get_shown_value(row[2], value))
		value_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		var change_label := Label.new()
		change_label.custom_minimum_size.x = 90
		if not is_equal_approx(value, normal):
			change_label.text = "(%s)" % _signed(StatEffect.get_shown_value(row[2], value - normal))
			change_label.modulate = RAISED_COLOR if value > normal else LOWERED_COLOR
		stats_grid.add_child(name_label)
		stats_grid.add_child(value_label)
		stats_grid.add_child(change_label)


# Shows how many units are in the squad, ticks their boxes and numbers them in squad order.
func _update_squad() -> void:
	squad_count_label.text = "Squad: %d / %d" % [_squad.members.size(), _squad_size]
	var full := _squad.members.size() >= _squad_size
	for i in _catalog.roster.size():
		var roster_unit := _catalog.roster[i]
		var box := _squad_boxes[i]
		var squad_index := _squad.members.find(roster_unit)
		box.set_pressed_no_signal(squad_index != -1)
		box.text = "Slot %d" % (squad_index + 1) if squad_index != -1 else "Add"
		box.disabled = full and squad_index == -1
	start_button.disabled = _squad.members.is_empty()
	leader_option.clear()
	for member in _squad.members:
		leader_option.add_item(member.display_name)
	leader_option.select(_squad.members.find(_squad.get_leader()))


# The button shows for a moment whether it worked, and cannot be pressed meanwhile.
func _on_save_pressed() -> void:
	var normal_text := save_button.text
	save_button.text = "Saved" if _squad.save_to_file(_catalog.roster) else "Not saved"
	save_button.disabled = true
	# A tween of this node, so it ends with the screen.
	var tween := create_tween()
	tween.tween_property(save_button, "text", normal_text, 0.0).set_delay(SAVE_MESSAGE_TIME)
	tween.tween_property(save_button, "disabled", false, 0.0)


func _on_leader_selected(index: int) -> void:
	_squad.picked_leader = _squad.members[index]


func _on_squad_box_toggled(pressed: bool, roster_unit: UnitData) -> void:
	if pressed:
		_squad.add_member(roster_unit, _squad_size)
	else:
		_squad.remove_member(roster_unit)
	_update_squad()


func _on_active_skill_selected(index: int) -> void:
	var skill: ActiveSkillData = active_skill_option.get_item_metadata(index)
	_change_setup(func(loadout: UnitData) -> void: loadout.active_skill = skill)


func _on_passive_skill_selected(index: int) -> void:
	var skill: PassiveSkillData = passive_skill_option.get_item_metadata(index)
	_change_setup(func(loadout: UnitData) -> void: loadout.passive_skill = skill)


func _on_item_selected(index: int, slot: ItemData.Slot) -> void:
	var item: ItemData = _item_rows[slot].item.get_item_metadata(index)
	_change_setup(func(loadout: UnitData) -> void: loadout.set_item(slot, item))


func _on_main_weapon_selected(index: int) -> void:
	var weapon_slot := main_weapon_option.get_item_metadata(index) as ItemData.Slot
	_change_setup(func(loadout: UnitData) -> void: loadout.preferred_weapon = weapon_slot)


func _on_targeting_selected(index: int, slot: ItemData.Slot) -> void:
	_squad.get_loadout(_shown).weapon_targeting[slot] = \
			_item_rows[slot].targeting.get_item_id(index) as ActiveSkillData.AutoTargetOrder


func _on_item_passive_selected(index: int, slot: ItemData.Slot) -> void:
	var passive: PassiveSkillData = _item_rows[slot].passive.get_item_metadata(index)
	_change_setup(func(loadout: UnitData) -> void:
		if passive:
			loadout.enhancer_passives[slot] = passive
		else:
			loadout.enhancer_passives.erase(slot))


func _new_description_label() -> Label:
	var label := Label.new()
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.modulate = Color(1.0, 1.0, 1.0, 0.7)
	return label


func _signed(number: float) -> String:
	return ("+" if number > 0.0 else "") + _format(number)


func _format(number: float) -> String:
	return str(snappedf(number, 0.01))
