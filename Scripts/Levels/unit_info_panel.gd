class_name UnitInfoPanel
extends VBoxContainer
## Everything about the selected unit, in the bottom left corner: portrait, health, mana,
## stats and skills, with its buffs and debuffs above them. It reads the unit every frame,
## so nothing has to tell it about changes.

const ICON_SLOT: PackedScene = preload("uid://ctl1wopoqjkek")

@export var buff_color: Color = Color(0.2, 0.75, 0.35)
@export var debuff_color: Color = Color(0.85, 0.2, 0.2)

var _unit: BaseUnit

@onready var _buffs: Container = $Effects/Buffs
@onready var _debuffs: Container = $Effects/Debuffs
@onready var _portrait: IconSlot = $Panel/Margin/Content/Identity/Portrait
@onready var _name_label: Label = $"Panel/Margin/Content/Identity/Name"
@onready var _health_bar: ProgressBar = $"Panel/Margin/Content/Numbers/Health Bar"
@onready var _health_label: Label = $"Panel/Margin/Content/Numbers/Health Bar/Label"
@onready var _mana_bar: ProgressBar = $"Panel/Margin/Content/Numbers/Mana Bar"
@onready var _mana_label: Label = $"Panel/Margin/Content/Numbers/Mana Bar/Label"
@onready var _melee_attack: Label = $"Panel/Margin/Content/Numbers/Stats/Melee Attack"
@onready var _gun_attack: Label = $"Panel/Margin/Content/Numbers/Stats/Gun Attack"
@onready var _artillery_attack: Label = $"Panel/Margin/Content/Numbers/Stats/Artillery Attack"
@onready var _skill_power: Label = $"Panel/Margin/Content/Numbers/Stats/Skill Power"
@onready var _physical_defense: Label = $"Panel/Margin/Content/Numbers/Stats/Physical Defense"
@onready var _magic_defense: Label = $"Panel/Margin/Content/Numbers/Stats/Magic Defense"
@onready var _crit_chance: Label = $"Panel/Margin/Content/Numbers/Stats/Crit Chance"
@onready var _crit_damage: Label = $"Panel/Margin/Content/Numbers/Stats/Crit Damage"
@onready var _attack_speed: Label = $"Panel/Margin/Content/Numbers/Stats/Attack Speed"
@onready var _attack_cooldown_cut: Label = $"Panel/Margin/Content/Numbers/Stats/Attack Cooldown Cut"
@onready var _move_speed: Label = $"Panel/Margin/Content/Numbers/Stats/Move Speed"
@onready var _skill_cooldown_cut: Label = $"Panel/Margin/Content/Numbers/Stats/Skill Cooldown Cut"
@onready var _passive_box: Control = $Panel/Margin/Content/Skills/Passive
@onready var _passive: IconSlot = $Panel/Margin/Content/Skills/Passive/Slot
## The passives that the unit's enhancer items give, apart from its natural one.
@onready var _item_passives_box: Control = $"Panel/Margin/Content/Skills/Item Passives"
@onready var _item_passives: Container = $"Panel/Margin/Content/Skills/Item Passives/Slots"
@onready var _active_box: Control = $Panel/Margin/Content/Skills/Active
@onready var active_slot: IconSlot = $Panel/Margin/Content/Skills/Active/Slot
## Covers the slot of the active skill. The battle UI decides what pressing it does.
@onready var skill_button: Button = $Panel/Margin/Content/Skills/Active/Slot/Button

## Shows `unit`, or hides the panel when it is null.
func show_unit(unit: BaseUnit) -> void:
	_unit = unit
	visible = unit != null
	if unit == null:
		return
	_portrait.show_icon(unit.unit_data.icon, unit.unit_data.display_name)
	_name_label.text = unit.unit_data.display_name
	var passive: PassiveSkillData = unit.skills.passive_skill
	_passive_box.visible = passive != null
	if passive:
		_passive.show_icon(passive.icon, passive.name, passive.description)
	_item_passives_box.visible = not unit.skills.item_passives.is_empty()
	for slot in _item_passives.get_children():
		_item_passives.remove_child(slot)
		slot.queue_free()
	for item_passive in unit.skills.item_passives:
		var slot: IconSlot = ICON_SLOT.instantiate()
		slot.custom_minimum_size = _passive.custom_minimum_size
		_item_passives.add_child(slot)
		slot.show_icon(item_passive.icon, item_passive.name, item_passive.description)
	var active: ActiveSkillData = unit.skills.active_skill
	_active_box.visible = active != null
	if active:
		active_slot.show_icon(active.icon, active.name, active.description)
	_refresh()

func _process(_delta: float) -> void:
	if _unit:
		_refresh()

func _refresh() -> void:
	var stats: UnitBaseStats = _unit.base_stats
	_show_bar(_health_bar, _health_label, stats.current_health_points, stats.max_health_points)
	_show_bar(_mana_bar, _mana_label, stats.mana_points, stats.max_mana_points)
	_melee_attack.text = str(stats.melee_attack)
	_gun_attack.text = str(stats.gun_attack)
	_artillery_attack.text = str(stats.artillery_attack)
	_skill_power.text = str(stats.skill_power)
	_physical_defense.text = str(stats.physical_defense)
	_magic_defense.text = str(stats.magic_defense)
	_crit_chance.text = "%d%%" % roundi(stats.crit_chance)
	_crit_damage.text = "+%d%%" % roundi(stats.crit_damage)
	_attack_speed.text = "%.2f" % stats.attack_speed
	_attack_cooldown_cut.text = "%d%%" % roundi(minf(stats.attack_cooldown_reduction, UnitWeapon.MAX_COOLDOWN_REDUCTION) * 100.0)
	_move_speed.text = "%.1f" % stats.movement_speed
	_skill_cooldown_cut.text = "%d%%" % roundi(stats.skill_cooldown_reduction * 100.0)
	var skills: SkillComponent = _unit.skills
	active_slot.show_cooldown(skills.get_cooldown_ratio())
	if skills.passive_skill:
		_passive.show_cooldown(skills.get_passive_cooldown_ratio(skills.passive_skill))
	for i in skills.item_passives.size():
		var slot: IconSlot = _item_passives.get_child(i)
		slot.show_cooldown(skills.get_passive_cooldown_ratio(skills.item_passives[i]))
	_refresh_statuses()

# Health is rounded up, so a living unit never shows 0. A bar whose maximum is 0 would look
# full instead of empty, so the maximum is at least 1.
func _show_bar(bar: ProgressBar, label: Label, value: float, max_value: float) -> void:
	bar.max_value = maxf(max_value, 1.0)
	bar.value = value
	label.text = "%d / %d" % [ceili(value), ceili(max_value)]

func _refresh_statuses() -> void:
	var buffs: Array[StatusComponent.Status] = []
	var debuffs: Array[StatusComponent.Status] = []
	for status in _unit.statuses.statuses:
		if status.effect.status_name.is_empty() and status.effect.status_icon == null:
			continue
		if status.effect.is_harmful():
			debuffs.append(status)
		else:
			buffs.append(status)
	_fill_list(_buffs, buffs, buff_color)
	_fill_list(_debuffs, debuffs, debuff_color)

# One icon per effect. Icons that are not needed right now are hidden and used again later.
func _fill_list(list: Container, statuses: Array[StatusComponent.Status], color: Color) -> void:
	while list.get_child_count() < statuses.size():
		var slot: IconSlot = ICON_SLOT.instantiate()
		slot.self_modulate = color
		list.add_child(slot)
	for i in list.get_child_count():
		var slot: IconSlot = list.get_child(i)
		slot.visible = i < statuses.size()
		if slot.visible:
			slot.show_status(statuses[i])
