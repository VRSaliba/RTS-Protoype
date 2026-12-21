class_name SquadSetup
extends Control
## The screen before a battle. The player picks which roster units go into it (up to the
## level's number of spawn points, at least 1), and changes the skills and items of each, and
## how it uses its weapons. The unit picked in the roster is shown with its model, stats, skills
## and items.
## Changes go straight into the Squad, so they stay after leaving this screen.
## It only reports which button was pressed; GameManager decides what to load next.

signal start_pressed
signal back_pressed

# The stats shown, in order: the name shown, the variable in UnitBaseStats, and the
# StatEffect stat an item can change it with (-1 when items cannot change it).
const STAT_ROWS: Array = [
	["Health", "max_health_points", StatEffect.Stat.MAX_HEALTH_POINTS],
	["Mana", "max_mana_points", -1],
	["Mana regen /s", "mana_regen", StatEffect.Stat.MANA_REGEN],
	["Melee attack", "melee_attack", StatEffect.Stat.MELEE_ATTACK],
	["Gun attack", "gun_attack", StatEffect.Stat.GUN_ATTACK],
	["Artillery attack", "artillery_attack", StatEffect.Stat.ARTILLERY_ATTACK],
	["Skill power", "skill_power", StatEffect.Stat.SKILL_POWER],
	["Physical defense", "physical_defense", StatEffect.Stat.PHYSICAL_DEFENSE],
	["Magic defense", "magic_defense", StatEffect.Stat.MAGIC_DEFENSE],
	["Attack cooldown reduction", "attack_cooldown_reduction", StatEffect.Stat.ATTACK_COOLDOWN_REDUCTION],
	["Attack speed", "attack_speed", StatEffect.Stat.ATTACK_SPEED],
	["Crit chance %", "crit_chance", StatEffect.Stat.CRIT_CHANCE],
	["Crit damage %", "crit_damage", StatEffect.Stat.CRIT_DAMAGE],
	["Skill cooldown reduction", "skill_cooldown_reduction", StatEffect.Stat.SKILL_COOLDOWN_REDUCTION],
	["Movement speed", "movement_speed", StatEffect.Stat.MOVEMENT_SPEED],
]
# Who a weapon that is not the main one attacks, for the player to read.
const TARGETING_NAMES: Dictionary[ActiveSkillData.AutoTargetOrder, String] = {
	ActiveSkillData.AutoTargetOrder.CLOSEST: "Closest enemy",
	ActiveSkillData.AutoTargetOrder.FURTHEST: "Furthest enemy",
	ActiveSkillData.AutoTargetOrder.CURRENT_TARGET: "Same as main weapon",
	ActiveSkillData.AutoTargetOrder.HIGHEST_HEALTH: "Highest health",
	ActiveSkillData.AutoTargetOrder.LOWEST_HEALTH: "Lowest health",
}
## Colors of a stat an item raises or lowers.
const RAISED_COLOR: Color = Color(0.45, 0.9, 0.45)
const LOWERED_COLOR: Color = Color(1.0, 0.45, 0.4)

@onready var squad_count_label: Label = %SquadCountLabel
@onready var roster_list: VBoxContainer = %RosterList
@onready var preview: UnitPreview = %Preview
@onready var unit_name_label: Label = %UnitNameLabel
@onready var types_label: Label = %TypesLabel
@onready var stats_grid: GridContainer = %StatsGrid
@onready var active_skill_option: OptionButton = %ActiveSkillOption
@onready var active_skill_description: Label = %ActiveSkillDescription
@onready var passive_skill_option: OptionButton = %PassiveSkillOption
@onready var passive_skill_description: Label = %PassiveSkillDescription
@onready var main_weapon_option: OptionButton = %MainWeaponOption
@onready var items_list: VBoxContainer = %ItemsList
@onready var notice_dialog: AcceptDialog = %NoticeDialog
@onready var back_button: Button = %BackButton
@onready var start_button: Button = %StartButton

var _squad: Squad
var _catalog: SquadCatalog
var _squad_size: int = 0
# The roster unit whose details are shown.
var _shown: UnitData
# One button and one "in squad" box per roster unit, in the roster's order.
var _roster_buttons: Array[Button] = []
var _squad_boxes: Array[CheckBox] = []
# The controls of one item slot.
class ItemRow:
	var item: OptionButton
	var description: Label
	# Who the weapon attacks. Only shown for weapons that are not the main one.
	var targeting: OptionButton
	# The passive skill in an enhancer that opens a slot. Only shown for those.
	var passive: OptionButton
	var passive_description: Label

var _item_rows: Dictionary[ItemData.Slot, ItemRow] = {}


## Call before adding the screen. `squad_size` is how many units the next level takes.
func setup(squad: Squad, catalog: SquadCatalog, squad_size: int) -> void:
	_squad = squad
	_catalog = catalog
	_squad_size = squad_size
	_squad.fit_to(_squad_size, _catalog.roster)


func _ready() -> void:
	back_button.pressed.connect(back_pressed.emit)
	start_button.pressed.connect(start_pressed.emit)
	active_skill_option.item_selected.connect(_on_active_skill_selected)
	passive_skill_option.item_selected.connect(_on_passive_skill_selected)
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
		button.text = roster_unit.display_name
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


func _build_item_rows() -> void:
	for slot: ItemData.Slot in ItemData.Slot.values():
		var row := ItemRow.new()
		row.item = _add_option_row(ItemData.get_slot_name(slot))
		row.item.item_selected.connect(_on_item_selected.bind(slot))
		row.description = _new_description_label()
		items_list.add_child(row.description)
		row.targeting = _add_option_row("    Attacks")
		for order in TARGETING_NAMES:
			row.targeting.add_item(TARGETING_NAMES[order], order)
		row.targeting.item_selected.connect(_on_targeting_selected.bind(slot))
		row.passive = _add_option_row("    Extra passive")
		row.passive.item_selected.connect(_on_item_passive_selected.bind(slot))
		row.passive_description = _new_description_label()
		items_list.add_child(row.passive_description)
		_item_rows[slot] = row


# Adds a name with a list of options next to it to the items.
func _add_option_row(title: String) -> OptionButton:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	var label := Label.new()
	label.text = title
	label.custom_minimum_size.x = 160
	var option := OptionButton.new()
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
	types_label.text = _describe_types(loadout)
	preview.show_unit(loadout)
	_update_details()


# Shows what the unit carries. What can be picked in one list depends on the others, so all of
# them are filled again after every change.
func _update_details() -> void:
	var loadout := _squad.get_loadout(_shown)
	var can_equip := _shown.can_equip_skill.bind(loadout)
	var passives := _catalog.passive_skills.filter(can_equip)
	var item_passives := loadout.get_item_passives()
	_fill_options(active_skill_option, _catalog.active_skills.filter(can_equip), loadout.active_skill, false)
	_fill_options(passive_skill_option, passives.filter(func(skill: PassiveSkillData) -> bool:
		return not item_passives.has(skill)), loadout.passive_skill, false)
	active_skill_description.text = loadout.active_skill.description if loadout.active_skill else ""
	passive_skill_description.text = loadout.passive_skill.description if loadout.passive_skill else ""
	_update_main_weapon()
	for slot in _item_rows:
		var row := _item_rows[slot]
		var item := loadout.get_item(slot)
		_fill_options(row.item, _catalog.get_items_for(slot, loadout), item, true)
		row.description.text = _describe_item(item) if item else ""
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
			row.passive_description.text = picked.description if picked else ""
	_update_stats()


# Lists the weapons the unit carries. With none or only one there is nothing to choose.
func _update_main_weapon() -> void:
	var loadout := _squad.get_loadout(_shown)
	var slots := loadout.get_weapon_slots()
	main_weapon_option.clear()
	for slot in slots:
		main_weapon_option.add_item(loadout.get_item(slot).name, slot)
	if slots.is_empty():
		main_weapon_option.add_item("None: this unit does not attack")
	else:
		main_weapon_option.select(slots.find(loadout.get_main_weapon_slot()))
	main_weapon_option.disabled = slots.size() < 2


# Lists `choices` in `option` and selects `current`. A unit can carry something the
# catalog does not offer (a test skill, for example): it is listed too, so it shows as it is.
func _fill_options(option: OptionButton, choices: Array, current: Resource, can_be_empty: bool) -> void:
	option.clear()
	# Untyped: skills and items both have a `name`, but Resource itself does not.
	var listed: Array = []
	if can_be_empty:
		listed.append(null)
	listed.append_array(choices)
	if current != null and not listed.has(current):
		listed.append(current)
	for choice in listed:
		option.add_item(choice.name if choice else "None")
		option.set_item_metadata(option.item_count - 1, choice)
	option.select(listed.find(current))


# Takes away the skills the unit can no longer use after its items changed: the unit's own
# skill comes back in place of them. Tells the player about each one.
func _remove_invalid_skills() -> void:
	var loadout := _squad.get_loadout(_shown)
	var notices: PackedStringArray = []
	if _is_invalid(loadout.active_skill, _shown.active_skill):
		notices.append(_describe_reset(loadout.active_skill, _shown.active_skill))
		loadout.active_skill = _shown.active_skill
	if _is_invalid(loadout.passive_skill, _shown.passive_skill):
		notices.append(_describe_reset(loadout.passive_skill, _shown.passive_skill))
		loadout.passive_skill = _shown.passive_skill
	for slot: ItemData.Slot in loadout.enhancer_passives.keys():
		var passive := loadout.enhancer_passives[slot]
		var in_use := loadout.get_item_passive(slot) == passive
		# The unit's own passive may have just come back, and it only counts once.
		if passive == loadout.passive_skill or _is_invalid(passive, null):
			loadout.enhancer_passives.erase(slot)
			if in_use:
				notices.append("%s was taken out of %s." % [passive.name, loadout.get_item(slot).name])
	if not notices.is_empty():
		notice_dialog.dialog_text = "\n".join(notices)
		notice_dialog.popup_centered()


# Whether the unit carries `skill` but cannot equip it. Its own skill is always fine.
func _is_invalid(skill: SkillData, own_skill: SkillData) -> bool:
	return skill != null and skill != own_skill \
			and not _shown.can_equip_skill(skill, _squad.get_loadout(_shown))


func _describe_reset(skill: SkillData, own_skill: SkillData) -> String:
	var text := "%s can no longer use %s with these items." % [_shown.display_name, skill.name]
	return text + (" It is back to %s." % own_skill.name if own_skill else "")


# The unit's role and movement, like "Tank, Ground".
func _describe_types(unit: UnitData) -> String:
	return "%s, %s" % [UnitTypes.Role.find_key(unit.role).capitalize(),
			UnitTypes.Movement.find_key(unit.movement).capitalize()]


# The item's description, what it does and how it changes the stats.
func _describe_item(item: ItemData) -> String:
	var lines: PackedStringArray = []
	if not item.description.is_empty():
		lines.append(item.description)
	if item.is_weapon():
		lines.append("Damage: %d%% physical, %d%% magic" % [roundi(item.physical_percent),
				roundi(100.0 - item.physical_percent)])
		lines.append("Range: %s to %s m   Cooldown: %s s   Hits: %d" % [_format(item.min_range),
				_format(item.max_range), _format(item.cooldown), item.hits])
	elif item.opens_passive_slot():
		lines.append("Enhancer: holds one more passive skill.")
	else:
		lines.append("Enhancer: gives the passive %s. %s" % [item.passive.name, item.passive.description])
	for effect in item.stat_effects:
		if effect == null:
			continue
		for stat: StatEffect.Stat in effect.flat_changes:
			lines.append("%s %s" % [_signed(effect.flat_changes[stat]), _stat_label(stat)])
		for stat: StatEffect.Stat in effect.percent_changes:
			lines.append("%s%% %s" % [_signed(effect.percent_changes[stat]), _stat_label(stat)])
	return "\n".join(lines)


# Each stat with what the unit's items change about it.
func _update_stats() -> void:
	for child in stats_grid.get_children():
		stats_grid.remove_child(child)
		child.queue_free()
	var loadout := _squad.get_loadout(_shown)
	var stats := loadout.base_stats
	for row: Array in STAT_ROWS:
		var normal: float = stats.get(row[1])
		# Data made before max_mana_points existed only has mana_points (see SkillComponent).
		if row[1] == "max_mana_points" and normal <= 0.0:
			normal = stats.mana_points
		var flat: float = 0.0
		var percent: float = 0.0
		if row[2] != -1:
			for item in loadout.get_items():
				for effect in item.stat_effects:
					if effect != null:
						flat += effect.flat_changes.get(row[2], 0.0)
						percent += effect.percent_changes.get(row[2], 0.0)
		var value := StatusComponent.changed_value(row[2], normal, flat, percent)
		var name_label := Label.new()
		name_label.text = row[0]
		name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var value_label := Label.new()
		value_label.text = _format(value)
		value_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		var change_label := Label.new()
		change_label.custom_minimum_size.x = 90
		if not is_equal_approx(value, normal):
			change_label.text = "(%s)" % _signed(value - normal)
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


func _on_squad_box_toggled(pressed: bool, roster_unit: UnitData) -> void:
	if pressed:
		_squad.add_member(roster_unit, _squad_size)
	else:
		_squad.remove_member(roster_unit)
	_update_squad()


func _on_active_skill_selected(index: int) -> void:
	_squad.get_loadout(_shown).active_skill = active_skill_option.get_item_metadata(index)
	_update_details()


func _on_passive_skill_selected(index: int) -> void:
	_squad.get_loadout(_shown).passive_skill = passive_skill_option.get_item_metadata(index)
	_update_details()


func _on_item_selected(index: int, slot: ItemData.Slot) -> void:
	var loadout := _squad.get_loadout(_shown)
	loadout.set_item(slot, _item_rows[slot].item.get_item_metadata(index))
	_remove_invalid_skills()
	preview.show_items(loadout)
	_update_details()


func _on_main_weapon_selected(index: int) -> void:
	var loadout := _squad.get_loadout(_shown)
	loadout.preferred_weapon = main_weapon_option.get_item_id(index) as ItemData.Slot
	# Guns point somewhere else when they are not the main weapon.
	preview.show_items(loadout)
	_update_details()


func _on_targeting_selected(index: int, slot: ItemData.Slot) -> void:
	_squad.get_loadout(_shown).weapon_targeting[slot] = \
			_item_rows[slot].targeting.get_item_id(index) as ActiveSkillData.AutoTargetOrder


func _on_item_passive_selected(index: int, slot: ItemData.Slot) -> void:
	var loadout := _squad.get_loadout(_shown)
	var passive: PassiveSkillData = _item_rows[slot].passive.get_item_metadata(index)
	if passive:
		loadout.enhancer_passives[slot] = passive
	else:
		loadout.enhancer_passives.erase(slot)
	_update_details()


func _new_description_label() -> Label:
	var label := Label.new()
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.modulate = Color(1.0, 1.0, 1.0, 0.7)
	return label


func _stat_label(stat: StatEffect.Stat) -> String:
	return StatEffect.Stat.find_key(stat).capitalize().to_lower()


func _signed(number: float) -> String:
	return ("+" if number > 0.0 else "") + _format(number)


func _format(number: float) -> String:
	return str(snappedf(number, 0.01))
